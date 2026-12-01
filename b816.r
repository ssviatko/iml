
; ******** Source: b816.a
     1                          ; IML BASIC for the 65816 (see docs/basic816.md): the same BASIC as the 68000 one (basic.s),
     2                          ; routine for routine. Part 2: the code, all of bank $1D. Part 1 (b816data.a) is in bank $1C
     3                          ; above the monitor.
     4                          ;
     5                          ; Assemble with: acme b816.a (after b816data.a: b816data.sym gives its labels)
     6                          
     7                          	!to "b816code.bin", plain
     8                          	!cpu 65816
     9                          

; ******** Source: b816equ.a
     1                          ; made by b816gen.py from basic.s: do not edit
     2                          
     3                          BPTR = $001000		; LOMEM of the BASIC in memory (for the warm start), a long
     4                          STACKTOP = $dfff		; the 65816 stack (shared with the monitor)
     5                          STKLIMIT = $2000		; expressions nested deeper than this: FORMULA TOO COMPLEX
     6                          MAGIC_LO = $4d49		; "IML6": the block's magic (the layout differs from the 68000's)
     7                          MAGIC_HI = $364c
     8                          
     9                          ; ---------------------------------------------------------------- hardware
    10                          
    11                          IO = $1bfc00
    12                          IO_KEYQ_SIZE = IO+$00
    13                          IO_KEYQ_WAITING = IO+$01
    14                          IO_KEYQ_DEQUEUE = IO+$02
    15                          IO_KEYQ_FIND = IO+$04	; write a key: take it out of the queue if it's there
    16                          IO_KEYQ_FOUND = IO+$05	; 1 if it was
    17                          IO_CON_CLS = IO+$10
    18                          IO_CON_COLOR = IO+$11
    19                          IO_CON_CHAROUT = IO+$12
    20                          IO_CON_REGISTER = IO+$13
    21                          IO_CON_CURSORH = IO+$14
    22                          IO_CON_CURSORV = IO+$15
    23                          IO_VIDMODE = IO+$20
    24                          IO_RANDBYTE = IO+$21
    25                          IO_CLOCK_EPOCH = IO+$a0	; 8 bytes, little endian: seconds since 1970 (UTC)
    26                          IO_CLOCK_MS = IO+$a8	; 2 bytes: milliseconds
    27                          IO_CLOCK_HOUR = IO+$aa
    28                          IO_CLOCK_MINUTE = IO+$ab
    29                          IO_CLOCK_SECOND = IO+$ac
    30                          IO_CLOCK_MONTH = IO+$ad	; 0-11
    31                          IO_CLOCK_DOM = IO+$ae
    32                          IO_CLOCK_YEAR = IO+$af	; 2 bytes
    33                          IO_CLOCK_DOW = IO+$b1	; 0-6, Sunday = 0
    34                          IO_CLOCK_UPDATE = IO+$b2	; write: read the clock into the above
    35                          
    36                          MLI_ENTRY = $1010	; the ProDOS 8 MLI in ROM (docs/mli.md): D6.B call, A6 table
    37                          MLI_FILER = $1018	; the ROM filer's command line (returns when it quits)
    38                          MLI_CATALOG = $1020	; print a catalog: A0 = counted path (0 = the prefix)
    39                          MLI_FBUFS = $178000	; the I/O buffers of files #1-#8, 1024 bytes each
    40                          MLI_LSBUF = $17a400	; the I/O buffer of LOAD and SAVE
    41                          BASTOP = MLI_FBUFS	; BASIC's memory (blocks, packs, listings) ends here: the
    42                          					; file, filer and LOAD/SAVE buffers are above it
    43                          
    44                          FP_INIT = IO+$40	; FP commands: bit 6 = 0 FACC / 1 FARG, $20 = 80 bit
    45                          FP_MUL = IO+$42
    46                          FP_DIV = IO+$43
    47                          FP_ADD = IO+$44
    48                          FP_SUB = IO+$45
    49                          FP_LN = IO+$46
    50                          FP_ILOAD = IO+$47
    51                          FP_EXP = IO+$49
    52                          FP_SIN = IO+$4a
    53                          FP_COS = IO+$4b
    54                          FP_TAN = IO+$4c
    55                          FP_ATN = IO+$4d
    56                          FP_POW = IO+$4e
    57                          FP_CMP = IO+$4f
    58                          FP_FROMA = IO+$50
    59                          FP_TOA = IO+$51
    60                          FP_FUNC = IO+$52	; low bits: 0 log10 1 sqrt 2 abs 3 neg 4 floor 5 ceil 6 trunc 7 round 8 asin 9 acos
    61                          FP_CLASS = IO+$53	; FPCOND: 1 zero, 2 negative, $10 NaN, $20 infinite
    62                          FP_ISAVEC = IO+$54	; to FPINT, FPCOND $20 if out of range
    63                          FP_TOAF = IO+$55	; fixed point text, low bits = decimals
    64                          FP_TOAE = IO+$56	; exponent text
    65                          FPCOND = $1bfcbf
    66                          FPASCII = $1bfcc0
    67                          FPINT = $1bfcd8
    68                          FPACC = $1bfce0
    69                          FPARG = $1bfcf0
    70                          X = $20	; extended (80 bit) operation on FACC
    71                          XA = $60	; extended operation on FARG
    72                          
    73                          BRKKEY = 26	; Ctrl-Z stops a program (Ctrl-C belongs to tconsole)
    74                          DEF_LOMEM = $10000
    75                          DEF_HIMEM = $16ffff
    76                          RAMTOP = $180000	; video memory starts here
    77                          X1CEND = $200000	; the end of memory (UNPACK can read the ROM too)
    78                          
    79                          ; ---------------------------------------------------------------- internal variables (at LOMEM, A6)
    80                          
    81                          D_MAGIC = 0
    82                          D_LOMEM = 4	; where this block was set up (checked by the warm start)
    83                          D_HIMEM = 8	; HIMEM as given (last usable byte)
    84                          D_MEMTOP = 12	; HIMEM+1, even: the variable table grows down from here
    85                          D_PRGEND = 16	; the zero word that ends the program
    86                          D_VARBOT = 20	; bottom of the variable table
    87                          D_STRBOT = 24	; string heap: start
    88                          D_STRTOP = 28	; string heap: next free byte
    89                          D_TMPPTR = 32	; temporary strings: grow down from VARBOT, reset every statement
    90                          D_GARBAGE = 36	; bytes of dead strings in the heap
    91                          D_CURLIN = 40	; line being run (D_DIRBUF for a direct command)
    92                          D_STMT = 44	; start of the statement being run
    93                          D_CSP = 48	; control stack pointer (grows down)
    94                          D_DATLIN = 52	; READ position: line,
    95                          D_DATPTR = 56	; and text pointer
    96                          D_CONTLIN = 60	; CONT: line,
    97                          D_CONTPTR = 64	; and text pointer (0 = can't continue)
    98                          D_GCROOT = 68	; garbage collection: one more string pointer to update
    99                          D_FORVAR = 72	; FOR: variable address
   100                          D_INSAVE = 76	; INPUT: start of the statement, to redo it
   101                          D_SWDEFP = 80	; SWITCH: DEFAULT text pointer (0 = none),
   102                          D_SWDEFL = 84	; and line
   103                          D_SLIF = 88	; .b running the THEN part of a one line IF
   104                          D_TRACE = 89	; .b TRON
   105                          D_DATIN = 90	; .b READ: 0 = find a DATA statement, 1 = at its first item, 2 = after an item
   106                          D_FORKIND = 92	; .w FOR: variable kind
   107                          D_NAMELEN = 94	; .w name just parsed
   108                          D_NAME = 96	; 32 bytes
   109                          D_VA = 128	; value accumulator (16 bytes)
   110                          D_VB = 144	; left operand
   111                          D_VC = 160	; scratch value
   112                          D_VZERO = 176	; 16 zero bytes: the value of a missing array element
   113                          D_SWVAL = 192	; SWITCH value
   114                          D_FORLIM = 208	; FOR limit
   115                          D_FORSTEP = 224	; FOR step
   116                          D_WORK = 240	; 8 bytes
   117                          D_NUMBUF = 256	; 64 bytes: number to text
   118                          D_SCRATCH = 320	; 64 bytes: text to number
   119                          D_WORD = 384	; 64 bytes: keyword being crunched
   120                          D_GARG = 448	; 8 longs: graphics statement arguments
   121                          D_GCNT = 480	; .w how many
   122                          D_GRCOLOR = 482	; .w GRCOLOR
   123                          D_GW = 484	; .w screen width in pixels
   124                          D_GH = 486	; .w height
   125                          D_GROW = 488	; .w bytes per row
   126                          D_GDEEP = 490	; .b 1 = 4096 colors (2 bytes per pixel)
   127                          D_INBUF = 512	; 256 bytes: input line
   128                          D_ONERR = 1800	; ON ERROR GOTO line
   129                          D_ERRLIN = 1804	; the line (pointer) of the last trapped error
   130                          D_ERRSTMT = 1808	; and its statement
   131                          D_FNFRAME = 1812	; the innermost FN call's parameters (0 = none)
   132                          D_UFMT = 1816	; PRINT USING: the format,
   133                          D_UFLEN = 1820	; its length,
   134                          D_UPOS = 1824	; where we are in it
   135                          D_ERRNUM = 1828	; ERR
   136                          D_ERRLINE = 1832	; ERL
   137                          D_ERRCODE = 1836	; .w the error (our number)
   138                          D_ONERRF = 1838	; .b ON ERROR is set
   139                          D_INERR = 1839	; .b running an error handler
   140                          D_UNL = 1840	; .b PRINT USING: no new line at the end
   141                          D_UTYPE = 1841	; .b field: 1 number, 2 !, 3 \ \, 4 &
   142                          D_UBEF = 1842	; .w positions before the point
   143                          D_UDIG = 1844	; .w # positions before the point
   144                          D_UDEC = 1846	; .w digits after the point
   145                          D_UPT = 1848	; .b there is a point
   146                          D_UCOMMA = 1849	; .b commas
   147                          D_UPLUS = 1850	; .b leading +
   148                          D_UTRAIL = 1851	; .b trailing sign: 1 -, 2 +
   149                          D_USTAR = 1852	; .b ** fill
   150                          D_UDOLLAR = 1853	; .b $
   151                          D_UEXP = 1854	; .b ^^^^
   152                          D_UWID = 1856	; .w \ \ width
   153                          D_RNEW = 1860	; RENUM: new first number,
   154                          D_RFROM = 1864	; from this old line,
   155                          D_RSTEP = 1868	; step
   156                          D_LBLCNT = 1872	; .w labels in the cache
   157                          D_LBLOK = 1874	; .b 0 = no cache, 1 = all labels in it, 2 = too many for it
   158                          D_STMTSP = 1876	; the stack pointer each statement starts with
   159                          D_TMPBASE = 1880	; temporary strings start here (0 = at VARBOT)
   160                          D_GCFLOOR = 1884	; garbage collection leaves the heap below this alone (0 = none)
   161                          D_CALLFR = 1888	; the innermost multi-line FN/PROC call's frame (0 = none)
   162                          D_PGROW = 1892	; .w HELP's pager: rows since the last pause
   163                          D_GRAD = 1894	; .b drawing a gradient: pset works out each pixel's color
   164                          D_GDX = 1896	; gradient: the change along x (fixed point, 4096 = 1)
   165                          D_GDY = 1898	; .w and along y
   166                          D_GMIN = 1924	; the value at the start color (64 bits)
   167                          D_GRANGE = 1932	; from there to the end color (64 bits)
   168                          D_ECX = 1940	; big ellipses: the middle x (a float, 10 bytes),
   169                          D_ECY = 1952	; the middle y,
   170                          D_EA = 1964	; half the width,
   171                          D_EB = 1976	; half the height,
   172                          D_ET = 1988	; and a scratch value
   173                          D_OUTPTR = 2000	; when not 0, putc writes here instead (MLIST)
   174                          D_INGP = 2004	; INGEST: where it is in the text,
   175                          D_INGN = 2008	; lines taken in,
   176                          D_INGL = 2012	; and the text line it's on
   177                          D_FREF = 2016	; 8 bytes: files #1-#8: the ProDOS ref_num (0 = not open)
   178                          D_FMODE = 2024	; 8 bytes: 0 closed, 1 INPUT, 2 OUTPUT or APPEND; bit 7 (INPUT):
   179                          					; the last line ended with a CR (a LF next is skipped)
   180                          D_FCOL = 2032	; 8 bytes: the column PRINT # is at in each file (stops at 255)
   181                          D_FOUT = 2040	; .b putc writes to this file (1-8; PRINT #, WRITE #), 0 = screen
   182                          					; (2041-2047 free)
   183                          D_GSHIFT = 1908	; .w shift that brings the range under 65536
   184                          D_GRNG16 = 1910	; .w the range shifted
   185                          D_GC1 = 1912	; 3 bytes: the start color's red, green, blue
   186                          D_GDR = 1916	; .w end - start: red
   187                          D_GDG = 1918	; .w green
   188                          D_GDB = 1920	; .w blue
   189                          D_NODITHER = 1922	; .b DITHER 0 (zero, the start: gradients are dithered)
   190                          D_CRUNCH = 768	; 512 bytes: crunched program line
   191                          D_DIRBUF = 1280	; a direct command as a line: length, $ffff, text, then a zero word
   192                          D_CSTBOT = 2048	; control stack
   193                          D_CSTTOP = 10240
   194                          D_LBLTAB = 10240	; label cache: LBLMAX entries of LB_SIZE
   195                          D_SIZE = 16384	; the program starts here
   196                          
   197                          ; label cache entries (built when a label is first looked up, dropped when the program
   198                          ; or the variables are cleared)
   199                          LB_NAME = 0	; the name, in the program text (after the *)
   200                          LB_LINE = 4	; the line it starts
   201                          LB_HASH = 8	; .w
   202                          LB_LEN = 10	; .w
   203                          LB_SIZE = 12
   204                          LBLMAX = (D_SIZE-D_LBLTAB)/LB_SIZE
   205                          
   206                          MAXLINE = 500	; crunched line length limit
   207                          
   208                          ; an FN call's parameters, on the stack: entries are laid out like variables
   209                          FN_PREV = 0	; the call outside this one
   210                          FN_CNT = 4	; .w parameters
   211                          FN_KIND = 6	; .w the function's kind
   212                          FN_CALLER = 8	; the caller's text pointer
   213                          FN_EXPR = 12	; the definition's expression
   214                          FN_ENT = 16
   215                          FN_ESIZE = 56	; size.l, kind.b, namelen.b, name (32), data (16)
   216                          FN_MAX = 8
   217                          FN_SIZE = FN_ENT+FN_MAX*FN_ESIZE
   218                          
   219                          ; a program line: length.w (whole line, even), number.l, the crunched text, a zero
   220                          LNUM = 2	; offset of the line number
   221                          LH = 6	; offset of the text
   222                          DIRECT = $ffffffff	; the line number of a direct command
   223                          
   224                          ; values: a 16 byte block. +0 type.w, +4 data: int64 (hi.l, lo.l), 80 bit float (Intel
   225                          ; byte order, 10 bytes), or string (pointer.l, length.l)
   226                          T_INT = 1
   227                          T_FLT = 2
   228                          T_STR = 3
   229                          
   230                          ; variable kinds (the suffix): %, &, none, $. Bit 7 set = array
   231                          K_INT = 1	; 32 bit integer (4 bytes)
   232                          K_LONG = 2	; 64 bit integer (8 bytes)
   233                          K_FLT = 3	; 80 bit float (10 bytes)
   234                          K_STR = 4	; string descriptor: pointer.l, length.l (8 bytes)
   235                          
   236                          ; variable table entry: size.l, kind.b, namelen.b, name (padded to even), data
   237                          ; array data: ndims.w, count.l * ndims, elements
   238                          ; string heap block: owner.l (the descriptor), length.l, the characters (padded to even)
   239                          
   240                          ; control stack frames
   241                          FRAME = 52
   242                          F_FOR = 1
   243                          F_GOSUB = 2
   244                          F_WHILE = 3
   245                          F_REPEAT = 4
   246                          F_CALL = 5	; a multi-line FN/PROC is running (RETURN, NEXT, FOR stop here)
   247                          FR_TYPE = 0	; .w
   248                          FR_KIND = 2	; .w FOR: variable kind
   249                          FR_VAR = 4	; FOR: variable address
   250                          FR_LINE = 8
   251                          FR_TEXT = 12
   252                          FR_LIMIT = 16	; FOR: limit value (16)
   253                          FR_STEP = 32	; FOR: step value (16)
   254                          FR_SLIF = 48	; .b
   255                          
   256                          ; operators for binop
   257                          OP_ADD = 1
   258                          OP_SUB = 2
   259                          OP_MUL = 3
   260                          OP_DIV = 4
   261                          OP_IDIV = 5
   262                          OP_MOD = 6
   263                          OP_POW = 7
   264                          OP_AND = 8
   265                          OP_OR = 9
   266                          OP_XOR = 10
   267                          OP_REL = 16	; relational: OP_REL + mask of 1 = equal, 2 = less, 4 = greater
   268                          OP_EQ = OP_REL+1
   269                          OP_LT = OP_REL+2
   270                          OP_LE = OP_REL+3
   271                          OP_GT = OP_REL+4
   272                          OP_GE = OP_REL+5
   273                          OP_NE = OP_REL+6
   274                          
   275                          ; error numbers (index into errmsgs)
   276                          E_SN = 0	; syntax
   277                          E_OM = 1	; out of memory
   278                          E_US = 2	; undefined statement (line)
   279                          E_TM = 3	; type mismatch
   280                          E_OV = 4	; overflow
   281                          E_DZ = 5	; division by zero
   282                          E_FC = 6	; illegal function call
   283                          E_NF = 7	; NEXT without FOR
   284                          E_RG = 8	; RETURN without GOSUB
   285                          E_OD = 9	; out of data
   286                          E_BS = 10	; bad subscript
   287                          E_DD = 11	; redimensioned array
   288                          E_LS = 12	; string too long
   289                          E_CN = 13	; can't continue
   290                          E_ST = 14	; formula too complex
   291                          E_WW = 15	; WEND without WHILE
   292                          E_UR = 16	; UNTIL without REPEAT
   293                          E_WH = 17	; WHILE without WEND
   294                          E_IF = 18	; IF without ENDIF
   295                          E_SW = 19	; SWITCH without ENDSWITCH
   296                          E_LL = 20	; line too long
   297                          E_UF = 21	; undefined function
   298                          E_RW = 22	; RESUME without error
   299                          E_UP = 23	; unprintable error (ERROR n with a number BASIC doesn't use)
   300                          E_ID = 24	; illegal direct
   301                          E_UL = 25	; undefined label
   302                          E_AN = 26	; array not dimensioned
   303                          E_DF = 27	; DEF without END FN/END PROC
   304                          E_EF = 28	; END FN without RETURN
   305                          E_EP = 29	; END PROC without PROC
   306                          E_NP = 30	; not a packed program (or a damaged one)
   307                          E_PV = 31	; packed by a different version of BASIC
   308                          E_BN = 32	; bad file number (not 1-8, or not open)
   309                          E_FNF = 33	; file not found
   310                          E_BM = 34	; bad file mode (INPUT # from an output file, ...)
   311                          E_AO = 35	; file already open
   312                          E_IO = 36	; device I/O error (and any other ProDOS error)
   313                          E_FE = 37	; file already exists
   314                          E_DK = 38	; disk full
   315                          E_IE = 39	; input past end
   316                          E_NM = 40	; bad file name
   317                          E_TF = 41	; too many files
   318                          E_DU = 42	; device unavailable
   319                          E_PD = 43	; permission denied
   320                          E_PN = 44	; path not found
   321                          E_LAST = 44	; the last error number
   322                          
   323                          ; ---------------------------------------------------------------- tokens
   324                          
   325                          TK_END = $80	; statements, in the order of stmttab
   326                          TK_FOR = $81
   327                          TK_NEXT = $82
   328                          TK_DATA = $83
   329                          TK_INPUT = $84
   330                          TK_DIM = $85
   331                          TK_READ = $86
   332                          TK_LET = $87
   333                          TK_GOTO = $88
   334                          TK_RUN = $89
   335                          TK_IF = $8a
   336                          TK_RESTORE = $8b
   337                          TK_GOSUB = $8c
   338                          TK_RETURN = $8d
   339                          TK_REM = $8e
   340                          TK_STOP = $8f
   341                          TK_ON = $90
   342                          TK_POKE = $91
   343                          TK_PRINT = $92
   344                          TK_CONT = $93
   345                          TK_LIST = $94
   346                          TK_CLEAR = $95
   347                          TK_NEW = $96
   348                          TK_CLS = $97
   349                          TK_LOCATE = $98
   350                          TK_COLOR = $99
   351                          TK_WHILE = $9a
   352                          TK_WEND = $9b
   353                          TK_REPEAT = $9c
   354                          TK_UNTIL = $9d
   355                          TK_SWITCH = $9e
   356                          TK_CASE = $9f
   357                          TK_DEFAULT = $a0
   358                          TK_ENDSWITCH = $a1
   359                          TK_ELSE = $a2
   360                          TK_ENDIF = $a3
   361                          TK_CALL = $a4
   362                          TK_MONITOR = $a5
   363                          TK_BYE = $a6
   364                          TK_DELETE = $a7
   365                          TK_RANDOMIZE = $a8
   366                          TK_TRON = $a9
   367                          TK_TROFF = $aa
   368                          TK_LINE = $ab
   369                          TK_APOS = $ac	; ' (a REM)
   370                          TK_LOMEM = $ad
   371                          TK_HIMEM = $ae
   372                          TK_GR = $af
   373                          TK_TEXT = $b0
   374                          TK_GRCLS = $b1
   375                          TK_PLOT = $b2
   376                          TK_GRCOLOR = $b3
   377                          TK_RECTANGLE = $b4
   378                          TK_CIRCLE = $b5
   379                          TK_FILLRECT = $b6
   380                          TK_FILLCIRCLE = $b7
   381                          TK_DEF = $b8
   382                          TK_SWAP = $b9
   383                          TK_RENUM = $ba
   384                          TK_RESUME = $bb
   385                          TK_ERROR = $bc
   386                          TK_ELSEIF = $bd
   387                          TK_LABELS = $be
   388                          TK_ARRAYS = $bf
   389                          TK_PROC = $c0
   390                          TK_LASTST = $c0	; last statement token
   391                          TK_THEN = $c1	; other keywords
   392                          TK_TO = $c2
   393                          TK_STEP = $c3
   394                          TK_AND = $c4
   395                          TK_OR = $c5
   396                          TK_XOR = $c6
   397                          TK_NOT = $c7
   398                          TK_MOD = $c8
   399                          TK_TAB = $c9
   400                          TK_SPC = $ca
   401                          TK_USING = $cb
   402                          TK_FN = $cc
   403                          TK_FIRSTFN = $cd	; functions, in the order of fntab
   404                          TK_EXT = $ff	; a two byte token: $ff, then TX_... (1-31, so it never
   405                          					; looks like another token, a quote, a colon or an end of line)
   406                          TX_TIMEGET = 1	; the statement
   407                          TX_FIRSTFN = 2	; then functions, in the order of fntab2
   408                          TX_LASTFN = 11
   409                          TX_HELP = 12	; a statement
   410                          TX_PACK = 13	; a statement
   411                          TX_UNPACK = 14	; a statement
   412                          TX_GRADRECT = 15	; a statement
   413                          TX_GRADCIRCLE = 16	; a statement
   414                          TX_DITHER = 17	; a statement
   415                          TX_DRAWTEXT = 18	; a statement
   416                          TX_TEXTWIDTH = 19	; a function
   417                          TX_MLIST = 20	; a statement
   418                          TX_INGEST = 21	; a statement
   419                          TX_OPEN = 22	; statements: files (OPEN ... RMDIR, in the order of fsttab)
   420                          TX_CLOSE = 23
   421                          TX_WRITE = 24
   422                          TX_KILL = 25
   423                          TX_NAME = 26
   424                          TX_PREFIX = 27
   425                          TX_CATALOG = 28
   426                          TX_FILER = 29
   427                          TX_MKDIR = 30
   428                          TX_RMDIR = 31
   429                          
   430                          ; PACK/UNPACK: a packed program starts with "IMLBPROG", then this (change it whenever
   431                          ; keywords are renumbered, so a pack from an older BASIC isn't misread), the length of
   432                          ; the lines and their checksum, then the lines as they are stored
   433                          PACKVER = 1
   434                          PK_HDR = 20	; header size
   435                          TK_MID = TK_FIRSTFN+27
   436                          TK_EOF = $f7
   437                          TK_LOF = $f8
   438                          TK_SAVE = $f9	; statements after the functions (newstmt checks for them)
   439                          TK_LOAD = $fa
   440                          TK_LASTFN = $f8
   441                          

; ******** Source: b816.a

; ******** Source: b816mac.a
     1                          ; IML BASIC for the 65816: direct page, macros and the conventions every module follows
     2                          ; (see docs/basic816.md for the full porting notes)
     3                          ;
     4                          ; The code runs in bank $1D (PBR = DB = $1D) in native mode with A, X and Y 16 bits wide
     5                          ; at every JSR/RTS boundary. Direct page is BDP while BASIC runs.
     6                          ;
     7                          ; The 68000 BASIC's registers are direct page "pseudo registers" of 4 bytes each, little
     8                          ; endian, with the same names: D0-D7 hold data, A0-A6 hold 24 bit addresses (the top byte
     9                          ; is 0). A5 is the text pointer and A6 is LOMEM (the internal variables, D_xxx), exactly as
    10                          ; on the 68000, and the same rules apply: a routine can change D0-D7/A0-A4 unless it says it
    11                          ; keeps them. The real A, X and Y are scratch and are never kept by a call.
    12                          ;
    13                          ; Values (16 bytes): type.w at +0, data at +4. A 64 bit integer is two little endian longs,
    14                          ; the HIGH long first (+4 high, +8 low), the same order as the 68000 version, so a pair of
    15                          ; long loads maps one to one. A float is the Intel 80 bit format (10 bytes at +4), a string
    16                          ; is pointer.l at +4, length.l at +8. Every other word and long in memory (line headers,
    17                          ; variable entries, pointers in the block) is little endian.
    18                          
    19                          CB		= $1d0000		; the code bank: CB+label is a label's long address
    20                          BDP		= $0200			; BASIC's direct page (bank 0)
    21                          
    22                          ; ---------------------------------------------------------------- direct page
    23                          
    24                          d0		= $00			; pseudo registers, 32 bits each
    25                          d1		= $04
    26                          d2		= $08
    27                          d3		= $0c
    28                          d4		= $10
    29                          d5		= $14
    30                          d6		= $18
    31                          d7		= $1c
    32                          a0		= $20
    33                          a1		= $24
    34                          a2		= $28
    35                          a3		= $2c
    36                          a4		= $30
    37                          a5		= $34			; text pointer
    38                          a6		= $38			; LOMEM: the internal variables
    39                          t0		= $40			; scratch: any JSR can change these
    40                          t1		= $44
    41                          t2		= $48
    42                          t3		= $4c
    43                          t4		= $50
    44                          t5		= $54
    45                          t6		= $58
    46                          t7		= $5c
    47                          ; $60-$7f: the runtime routines in b816rt.a (mul/div work space)
    48                          ; $80-$ff: module scratch (see docs/basic816.md for who owns what): like t0-t7, only good
    49                          ; until the module calls a routine in another module
    50                          
    51                          ; ---------------------------------------------------------------- width
    52                          
    53                          !macro A8 {
    54                          	sep #$20
    55                          	!as
    56                          }
    57                          !macro A16 {
    58                          	rep #$20
    59                          	!al
    60                          }
    61                          !macro XY8 {
    62                          	sep #$10
    63                          	!rs
    64                          }
    65                          !macro XY16 {
    66                          	rep #$10
    67                          	!rl
    68                          }
    69                          
    70                          ; ---------------------------------------------------------------- 32 bit pseudo register work
    71                          ; r, s: direct page addresses. All of these use A (16 bits) and keep X and Y
    72                          
    73                          !macro CLR32 .r {			; r = 0
    74                          	stz .r
    75                          	stz .r+2
    76                          }
    77                          !macro LDI32 .v, .r {			; r = constant (or a 24 bit address)
    78                          	lda #(.v) & $ffff
    79                          	sta .r
    80                          	lda #((.v) >> 16) & $ffff
    81                          	sta .r+2
    82                          }
    83                          !macro LEAC .l, .r {			; r = the long address of code bank label l
    84                          	lda #.l
    85                          	sta .r
    86                          	lda #CB >> 16
    87                          	sta .r+2
    88                          }
    89                          !macro MOV32 .s, .r {			; r = s
    90                          	lda .s
    91                          	sta .r
    92                          	lda .s+2
    93                          	sta .r+2
    94                          }
    95                          !macro ADD32 .s, .r {			; r = r + s (carry out as for adc)
    96                          	clc
    97                          	lda .r
    98                          	adc .s
    99                          	sta .r
   100                          	lda .r+2
   101                          	adc .s+2
   102                          	sta .r+2
   103                          }
   104                          !macro SUB32 .s, .r {			; r = r - s (carry clear if it borrowed)
   105                          	sec
   106                          	lda .r
   107                          	sbc .s
   108                          	sta .r
   109                          	lda .r+2
   110                          	sbc .s+2
   111                          	sta .r+2
   112                          }
   113                          !macro ADDI32 .v, .r {			; r = r + constant
   114                          	clc
   115                          	lda .r
   116                          	adc #(.v) & $ffff
   117                          	sta .r
   118                          	lda .r+2
   119                          	adc #((.v) >> 16) & $ffff
   120                          	sta .r+2
   121                          }
   122                          !macro SUBI32 .v, .r {			; r = r - constant
   123                          	sec
   124                          	lda .r
   125                          	sbc #(.v) & $ffff
   126                          	sta .r
   127                          	lda .r+2
   128                          	sbc #((.v) >> 16) & $ffff
   129                          	sta .r+2
   130                          }
   131                          !macro INC32 .r {			; r = r + 1
   132                          	inc .r
   133                          	bne +
   134                          	inc .r+2
   135                          +
   136                          }
   137                          !macro DEC32 .r {			; r = r - 1
   138                          	lda .r
   139                          	bne +
   140                          	dec .r+2
   141                          +	dec .r
   142                          }
   143                          !macro NEG32 .r {			; r = -r
   144                          	sec
   145                          	lda #0
   146                          	sbc .r
   147                          	sta .r
   148                          	lda #0
   149                          	sbc .r+2
   150                          	sta .r+2
   151                          }
   152                          !macro NOT32 .r {
   153                          	lda .r
   154                          	eor #$ffff
   155                          	sta .r
   156                          	lda .r+2
   157                          	eor #$ffff
   158                          	sta .r+2
   159                          }
   160                          !macro TST32 .r {			; Z set if r = 0 (N is meaningless)
   161                          	lda .r
   162                          	ora .r+2
   163                          }
   164                          !macro CMP32 .s, .r {			; compare r with s, unsigned: carry set if r >= s, Z if equal
   165                          	lda .r+2
   166                          	cmp .s+2
   167                          	bne +
   168                          	lda .r
   169                          	cmp .s
   170                          +
   171                          }
   172                          !macro CMPI32 .v, .r {			; compare r with a constant, unsigned (as CMP32)
   173                          	lda .r+2
   174                          	cmp #((.v) >> 16) & $ffff
   175                          	bne +
   176                          	lda .r
   177                          	cmp #(.v) & $ffff
   178                          +
   179                          }
   180                          !macro LSL32 .r {			; r = r << 1 (carry = the bit out)
   181                          	asl .r
   182                          	rol .r+2
   183                          }
   184                          !macro LSR32 .r {			; r = r >> 1, unsigned
   185                          	lsr .r+2
   186                          	ror .r
   187                          }
   188                          !macro ASR32 .r {			; r = r >> 1, signed
   189                          	lda .r+2
   190                          	cmp #$8000
   191                          	ror .r+2
   192                          	ror .r
   193                          }
   194                          !macro PUSH32 .r {			; push r (4 bytes). changes nothing but S
   195                          	pei (.r+2)
   196                          	pei (.r)
   197                          }
   198                          !macro POP32 .r {			; pull r (the reverse of PUSH32). changes A and N/Z
   199                          	pla
   200                          	sta .r
   201                          	pla
   202                          	sta .r+2
   203                          }
   204                          
   205                          ; ---------------------------------------------------------------- the block (D_xxx at A6)
   206                          
   207                          !macro LDD .o {				; A = the word at D_o(A6)
   208                          	ldy #.o
   209                          	lda [a6],y
   210                          }
   211                          !macro STD .o {				; the word at D_o(A6) = A
   212                          	ldy #.o
   213                          	sta [a6],y
   214                          }
   215                          !macro LDD32 .o, .r {			; r = the long at D_o(A6)
   216                          	ldy #.o
   217                          	lda [a6],y
   218                          	sta .r
   219                          	iny
   220                          	iny
   221                          	lda [a6],y
   222                          	sta .r+2
   223                          }
   224                          !macro STD32 .r, .o {			; the long at D_o(A6) = r
   225                          	ldy #.o
   226                          	lda .r
   227                          	sta [a6],y
   228                          	iny
   229                          	iny
   230                          	lda .r+2
   231                          	sta [a6],y
   232                          }
   233                          !macro CLRD32 .o {			; the long at D_o(A6) = 0
   234                          	ldy #.o
   235                          	lda #0
   236                          	sta [a6],y
   237                          	iny
   238                          	iny
   239                          	sta [a6],y
   240                          }
   241                          !macro TSTD32 .o {			; Z set if the long at D_o(A6) is 0
   242                          	ldy #.o
   243                          	lda [a6],y
   244                          	iny
   245                          	iny
   246                          	ora [a6],y
   247                          }
   248                          !macro LDDB .o {			; A = the byte at D_o(A6) (high byte 0, Z set if 0)
   249                          	ldy #.o
   250                          	lda [a6],y
   251                          	and #$00ff
   252                          }
   253                          !macro STDB .o {			; the byte at D_o(A6) = A (low byte)
   254                          	ldy #.o
   255                          	+A8
   256                          	sta [a6],y
   257                          	+A16
   258                          }
   259                          !macro CLRDB .o {			; the byte at D_o(A6) = 0
   260                          	ldy #.o
   261                          	+A8
   262                          	lda #0
   263                          	sta [a6],y
   264                          	+A16
   265                          }
   266                          !macro LEAD .o, .r {			; r = A6 + o (the address of D_o)
   267                          	clc
   268                          	lda a6
   269                          	adc #.o
   270                          	sta .r
   271                          	lda a6+2
   272                          	adc #0
   273                          	sta .r+2
   274                          }
   275                          
   276                          ; ---------------------------------------------------------------- text and errors
   277                          
   278                          !macro GETC .r {			; A = the byte at (r), high byte 0, Z set if it's 0
   279                          	lda [.r]
   280                          	and #$00ff
   281                          }
   282                          !macro ERROR .e {			; stop with error e
   283                          	lda #.e
   284                          	jmp error
   285                          }
   286                          ; print a string: write it after the call, ending with a zero ("pstr keeps all registers")
   287                          ;	jsr pstr
   288                          ;	!tx "Ready",13,0
   289                          
   290                          !macro EXPECT .c {			; the next character (after spaces) must be c: take it
   291                          	lda #.c
   292                          	sta d0
   293                          	jsr expect
   294                          }
   295                          
   296                          ; ---------------------------------------------------------------- values
   297                          
   298                          !macro PUSHVA {				; push the 16 bytes of D_VA (keeps the pseudo registers)
   299                          	ldy #D_VA+14
   300                          -	lda [a6],y
   301                          	pha
   302                          	dey
   303                          	dey
   304                          	cpy #D_VA-2
   305                          	bne -
   306                          }
   307                          !macro POPVB {				; pull them into D_VB
   308                          	ldy #D_VB
   309                          -	pla
   310                          	sta [a6],y
   311                          	iny
   312                          	iny
   313                          	cpy #D_VB+16
   314                          	bne -
   315                          }

; ******** Source: b816.a

; ******** Source: b816data.sym
     1                          manual = $1c0000 + $5404
     2                          font = $1c0000 + $ea00
     3                          fontend = $1c0000 + $edc0
     4                          helptab = $1c0000 + $1a16
     5                          dataend = $1c0000 + $edc0

; ******** Source: b816.a
    13                          
    14                          	* = $0000
    15                          	!al
    16                          	!rl
    17  0000 4c7401             	jmp cold			; $1D0000
    18  0003 ea                 	nop
    19  0004 4c9e01             	jmp warm			; $1D0004
    20  0007 ea                 	nop
    21                          

; ******** Source: b816rt.a
     1                          ; IML BASIC for the 65816: multiply and divide (the 68000's MULU/MULS/DIVU/DIVS, and 32 bit
     2                          ; versions). They work on their own direct page cells, rt_x, rt_y and rt_r, keep the pseudo
     3                          ; registers and t0-t7, and change A, X and Y.
     4                          
     5                          rt_x		= $60			; 4 bytes: first operand
     6                          rt_y		= $64			; 4 bytes: second operand
     7                          rt_r		= $68			; 8 bytes: result
     8                          rt_t		= $70			; 4 bytes: work
     9                          rt_s		= $74			; 2 bytes: signs
    10                          
    11                          ; rt_r (32 bits) = rt_x.w * rt_y.w, unsigned (MULU.W)
    12                          rt_mulu16:
    13  0008 6468               	stz rt_r
    14  000a 646a               	stz rt_r+2
    15  000c a560               	lda rt_x
    16  000e 8570               	sta rt_t
    17  0010 6472               	stz rt_t+2
    18  0012 a564               	lda rt_y
    19  0014 a21000             	ldx #16
    20                          @l:
    21  0017 4a                 	lsr
    22  0018 900f               	bcc @n
    23  001a 48                 	pha
    24  001b 18                 	clc
    25  001c a568               	lda rt_r
    26  001e 6570               	adc rt_t
    27  0020 8568               	sta rt_r
    28  0022 a56a               	lda rt_r+2
    29  0024 6572               	adc rt_t+2
    30  0026 856a               	sta rt_r+2
    31  0028 68                 	pla
    32                          @n:
    33  0029 0670               	asl rt_t
    34  002b 2672               	rol rt_t+2
    35  002d ca                 	dex
    36  002e d0e7               	bne @l
    37  0030 60                 	rts
    38                          
    39                          ; rt_r (32 bits) = rt_x.w * rt_y.w, signed (MULS.W)
    40                          rt_muls16:
    41  0031 6474               	stz rt_s
    42  0033 a560               	lda rt_x
    43  0035 1008               	bpl @a
    44  0037 49ffff             	eor #$ffff
    45  003a 1a                 	inc
    46  003b 8560               	sta rt_x
    47  003d e674               	inc rt_s
    48                          @a:
    49  003f a564               	lda rt_y
    50  0041 1008               	bpl @b
    51  0043 49ffff             	eor #$ffff
    52  0046 1a                 	inc
    53  0047 8564               	sta rt_y
    54  0049 e674               	inc rt_s
    55                          @b:
    56  004b 200800             	jsr rt_mulu16
    57  004e a574               	lda rt_s
    58  0050 4a                 	lsr
    59  0051 900f               	bcc @r
    60  0053 38                 	sec
    61  0054 a90000             	lda #0
    62  0057 e568               	sbc rt_r
    63  0059 8568               	sta rt_r
    64  005b a90000             	lda #0
    65  005e e56a               	sbc rt_r+2
    66  0060 856a               	sta rt_r+2
    67                          @r:
    68  0062 60                 	rts
    69                          
    70                          ; rt_x (32 bits) / rt_y.w, unsigned (DIVU.W): rt_r.w = the quotient, rt_r+2.w = the
    71                          ; remainder, as the 68000 leaves them in a long. carry set (and rt_r not changed) if the
    72                          ; quotient doesn't fit in 16 bits, or rt_y is 0
    73                          rt_divu16:
    74  0063 a564               	lda rt_y
    75  0065 f031               	beq @ov
    76  0067 a562               	lda rt_x+2
    77  0069 c564               	cmp rt_y
    78  006b b02b               	bcs @ov				; the high word must be below the divisor
    79  006d 8570               	sta rt_t			; remainder (the high word, already below rt_y)
    80  006f a560               	lda rt_x
    81  0071 8572               	sta rt_t+2			; the bits still to bring in
    82  0073 a21000             	ldx #16
    83                          @l:
    84  0076 0672               	asl rt_t+2
    85  0078 2670               	rol rt_t
    86  007a b006               	bcs @sub			; 17 bits: always bigger than the divisor
    87  007c a570               	lda rt_t
    88  007e c564               	cmp rt_y
    89  0080 9009               	bcc @z
    90                          @sub:
    91  0082 a570               	lda rt_t
    92  0084 38                 	sec
    93  0085 e564               	sbc rt_y
    94  0087 8570               	sta rt_t
    95  0089 e672               	inc rt_t+2			; a quotient bit
    96                          @z:
    97  008b ca                 	dex
    98  008c d0e8               	bne @l
    99  008e a572               	lda rt_t+2
   100  0090 8568               	sta rt_r
   101  0092 a570               	lda rt_t
   102  0094 856a               	sta rt_r+2
   103  0096 18                 	clc
   104  0097 60                 	rts
   105                          @ov:
   106  0098 38                 	sec
   107  0099 60                 	rts
   108                          
   109                          ; rt_x (32 bits) / rt_y.w, signed (DIVS.W): quotient and remainder as rt_divu16 (the
   110                          ; remainder has the dividend's sign). carry set if it doesn't fit, or rt_y is 0
   111                          rt_divs16:
   112  009a 6474               	stz rt_s
   113  009c a562               	lda rt_x+2
   114  009e 1014               	bpl @a
   115  00a0 38                 	sec
   116  00a1 a90000             	lda #0
   117  00a4 e560               	sbc rt_x
   118  00a6 8560               	sta rt_x
   119  00a8 a90000             	lda #0
   120  00ab e562               	sbc rt_x+2
   121  00ad 8562               	sta rt_x+2
   122  00af a90300             	lda #3				;bit 0: negate the quotient, bit 1: the remainder
   123  00b2 8574               	sta rt_s
   124                          @a:
   125  00b4 a564               	lda rt_y
   126  00b6 100d               	bpl @b
   127  00b8 49ffff             	eor #$ffff
   128  00bb 1a                 	inc
   129  00bc 8564               	sta rt_y
   130  00be a574               	lda rt_s
   131  00c0 490100             	eor #1
   132  00c3 8574               	sta rt_s
   133                          @b:
   134  00c5 206300             	jsr rt_divu16
   135  00c8 b028               	bcs @r
   136  00ca a574               	lda rt_s
   137  00cc 4a                 	lsr
   138  00cd 9011               	bcc @q
   139  00cf 48                 	pha
   140  00d0 a568               	lda rt_r
   141  00d2 c90180             	cmp #$8001
   142  00d5 b01c               	bcs @ovp			; more than 32768
   143  00d7 49ffff             	eor #$ffff
   144  00da 1a                 	inc
   145  00db 8568               	sta rt_r
   146  00dd 68                 	pla
   147  00de 8006               	bra @c
   148                          @q:
   149  00e0 48                 	pha
   150  00e1 a568               	lda rt_r
   151  00e3 300e               	bmi @ovp			; 32768 or more
   152  00e5 68                 	pla
   153                          @c:
   154  00e6 4a                 	lsr
   155  00e7 9008               	bcc @ok
   156  00e9 a56a               	lda rt_r+2
   157  00eb 49ffff             	eor #$ffff
   158  00ee 1a                 	inc
   159  00ef 856a               	sta rt_r+2
   160                          @ok:
   161  00f1 18                 	clc
   162                          @r:
   163  00f2 60                 	rts
   164                          @ovp:
   165  00f3 68                 	pla
   166  00f4 38                 	sec
   167  00f5 60                 	rts
   168                          
   169                          ; rt_r (64 bits) = rt_x * rt_y, unsigned 32 x 32
   170                          rt_mulu32:
   171  00f6 6468               	stz rt_r
   172  00f8 646a               	stz rt_r+2
   173  00fa 646c               	stz rt_r+4
   174  00fc 646e               	stz rt_r+6
   175  00fe a22000             	ldx #32
   176                          @l:
   177  0101 0668               	asl rt_r			; shift the product left, then add rt_x if the top bit of rt_y is set
   178  0103 266a               	rol rt_r+2
   179  0105 266c               	rol rt_r+4
   180  0107 266e               	rol rt_r+6
   181  0109 0664               	asl rt_y
   182  010b 2666               	rol rt_y+2
   183  010d 9015               	bcc @n
   184  010f 18                 	clc
   185  0110 a568               	lda rt_r
   186  0112 6560               	adc rt_x
   187  0114 8568               	sta rt_r
   188  0116 a56a               	lda rt_r+2
   189  0118 6562               	adc rt_x+2
   190  011a 856a               	sta rt_r+2
   191  011c 9006               	bcc @n
   192  011e e66c               	inc rt_r+4
   193  0120 d002               	bne @n
   194  0122 e66e               	inc rt_r+6
   195                          @n:
   196  0124 ca                 	dex
   197  0125 d0da               	bne @l
   198  0127 60                 	rts
   199                          
   200                          ; rt_x / rt_y, unsigned 32 bits: rt_r = the quotient, rt_r+4 = the remainder. carry set if
   201                          ; rt_y is 0
   202                          rt_divu32:
   203  0128 a564               	lda rt_y
   204  012a 0566               	ora rt_y+2
   205  012c d002               	bne @go
   206  012e 38                 	sec
   207  012f 60                 	rts
   208                          @go:
   209  0130 646c               	stz rt_r+4
   210  0132 646e               	stz rt_r+6
   211  0134 a560               	lda rt_x
   212  0136 8568               	sta rt_r
   213  0138 a562               	lda rt_x+2
   214  013a 856a               	sta rt_r+2
   215  013c a22000             	ldx #32
   216                          @l:
   217  013f 0668               	asl rt_r			; the dividend shifts into the remainder, quotient bits come in
   218  0141 266a               	rol rt_r+2
   219  0143 266c               	rol rt_r+4
   220  0145 266e               	rol rt_r+6
   221  0147 b00c               	bcs @sub			; 33 bits: always bigger
   222  0149 a56e               	lda rt_r+6
   223  014b c566               	cmp rt_y+2
   224  014d d004               	bne @c
   225  014f a56c               	lda rt_r+4
   226  0151 c564               	cmp rt_y
   227                          @c:
   228  0153 900f               	bcc @z
   229                          @sub:
   230  0155 a56c               	lda rt_r+4
   231  0157 38                 	sec
   232  0158 e564               	sbc rt_y
   233  015a 856c               	sta rt_r+4
   234  015c a56e               	lda rt_r+6
   235  015e e566               	sbc rt_y+2
   236  0160 856e               	sta rt_r+6
   237  0162 e668               	inc rt_r			; a quotient bit (bit 0 is clear after the shift)
   238                          @z:
   239  0164 ca                 	dex
   240  0165 d0d8               	bne @l
   241  0167 18                 	clc
   242  0168 60                 	rts

; ******** Source: b816.a

; ******** Source: b816core.a
     1                          ; IML BASIC 65816: module core (see docs/basic816.md)
     2                          ; basic.s sections: entry, command loop, program lines, console, text scanning
     3                          	!al
     4                          	!rl
     5                          
     6                          ; module scratch ($80-$ff): only good until a call to another module
     7                          cr_p		= $80			; 4: a label cache entry
     8                          cr_q		= $84			; 4: a label name
     9                          cr_h		= $88			; 2: a label hash
    10                          cr_c		= $8a			; 2: a count
    11                          cr_s		= $8c			; 2: an offset
    12                          cr_t		= $8e			; 2: work
    13                          cr_u		= $90			; 4: work
    14                          
    15                          ; ---------------------------------------------------------------- entry
    16                          
    17                          ; from the monitor (JML $1D0000/$1D0004): native mode, 16 bit, D and DB set (S isn't)
    18                          cr_enter:
    19  0169 18                 	clc
    20  016a fb                 	xce
    21  016b c230               	rep #$30
    22  016d a90002             	lda #BDP
    23  0170 5b                 	tcd
    24  0171 4b                 	phk
    25  0172 ab                 	plb
    26  0173 60                 	rts
    27                          
    28                          cold:
    29  0174 206901             	jsr cr_enter
    30  0177 a2ffdf             	ldx #STACKTOP
    31  017a 9a                 	txs
    32  017b a900008538a90100...	+LDI32 DEF_LOMEM, a6
    33  0185 a9ffff8500a91600...	+LDI32 DEF_HIMEM, d0
    34  018f 205d03             	jsr setup
    35  0192 208c8b             	jsr mliclose0			; (files left open before a reset)
    36  0195 20920c             	jsr do_new
    37  0198 20d203             	jsr banner
    38  019b 4c3704             	jmp ready
    39                          
    40                          warm:
    41  019e 206901             	jsr cr_enter
    42  01a1 a2ffdf             	ldx #STACKTOP
    43  01a4 9a                 	txs
    44  01a5 af001000           	lda+3 BPTR			; where BASIC was last
    45  01a9 8538               	sta a6
    46  01ab af021000           	lda+3 BPTR+2
    47  01af 853a               	sta a6+2
    48  01b1 206102             	jsr checkblock
    49  01b4 f00f               	beq @ok
    50  01b6 a900008538a90100...	+LDI32 DEF_LOMEM, a6		; or the default place (an image just loaded with bload)
    51  01c0 206102             	jsr checkblock
    52  01c3 d0af               	bne cold
    53                          @ok:
    54  01c5 201102             	jsr cr_setbptr
    55  01c8 20bc02             	jsr checkprog			; the program could have been changed from outside
    56  01cb f02a               	beq @same
    57  01cd 20f00d             	jsr pstr
    58  01d0 50726f6772616d20...	!tx "Program changed: variables cleared",13,0
    59  01f4 20b20c             	jsr clear_all
    60                          @same:
    61  01f7 a05207e220a90097...	+CLRDB D_LBLOK
    62  0202 a04000             	ldy #D_CONTPTR
    63  0205 204602             	jsr cr_sty0
    64  0208 201e02             	jsr cr_cspinit
    65  020b 20d203             	jsr banner
    66  020e 4c3704             	jmp ready
    67                          
    68                          ; BPTR = A6
    69                          cr_setbptr:
    70  0211 a538               	lda a6
    71  0213 8f001000           	sta+3 BPTR
    72  0217 a53a               	lda a6+2
    73  0219 8f021000           	sta+3 BPTR+2
    74  021d 60                 	rts
    75                          
    76                          ; D_CSP = the top of the control stack
    77                          cr_cspinit:
    78  021e 18a5386900288520...	+LEAD D_CSTTOP, a0
    79  022d a03000             	ldy #D_CSP
    80                          	; fall into cr_puta0
    81                          
    82                          ; the long at [A6],Y = A0
    83                          cr_puta0:
    84  0230 a520               	lda a0
    85  0232 9738               	sta [a6],y
    86  0234 c8                 	iny
    87  0235 c8                 	iny
    88  0236 a522               	lda a0+2
    89  0238 9738               	sta [a6],y
    90  023a 60                 	rts
    91                          
    92                          ; A0 = the long at [A6],Y
    93                          cr_geta0:
    94  023b b738               	lda [a6],y
    95  023d 8520               	sta a0
    96  023f c8                 	iny
    97  0240 c8                 	iny
    98  0241 b738               	lda [a6],y
    99  0243 8522               	sta a0+2
   100  0245 60                 	rts
   101                          
   102                          ; the long at [A6],Y = 0
   103                          cr_sty0:
   104  0246 a90000             	lda #0
   105  0249 9738               	sta [a6],y
   106  024b c8                 	iny
   107  024c c8                 	iny
   108  024d 9738               	sta [a6],y
   109  024f 60                 	rts
   110                          
   111                          ; compare the long at direct page X with D_MEMTOP: carry set if >=
   112                          cr_cmpmt:
   113  0250 a00e00             	ldy #D_MEMTOP+2
   114  0253 b502               	lda 2,x
   115  0255 d738               	cmp [a6],y
   116  0257 d007               	bne +
   117  0259 a00c00             	ldy #D_MEMTOP
   118  025c b500               	lda 0,x
   119  025e d738               	cmp [a6],y
   120  0260 60                 +	rts
   121                          
   122                          ; is there a BASIC block at A6? Z set if so
   123                          checkblock:
   124  0261 a538               	lda a6
   125  0263 4a                 	lsr
   126  0264 b052               	bcs @no
   127  0266 a53ac90100d005a5...	+CMPI32 DEF_LOMEM, a6
   128  0272 9044               	bcc @no
   129  0274 a53ac91700d005a5...	+CMPI32 BASTOP-D_SIZE, a6
   130  0280 b036               	bcs @no
   131  0282 a738               	lda [a6]
   132  0284 c9494d             	cmp #MAGIC_LO
   133  0287 d02e               	bne @r
   134  0289 a00200             	ldy #D_MAGIC+2
   135  028c b738               	lda [a6],y
   136  028e c94c36             	cmp #MAGIC_HI
   137  0291 d024               	bne @r
   138  0293 a00a00             	ldy #D_HIMEM+2			; (a block must stay below the file buffers)
   139  0296 b738               	lda [a6],y
   140  0298 c91700             	cmp #BASTOP >> 16
   141  029b 900b               	bcc @hok
   142  029d d019               	bne @no
   143  029f 88                 	dey
   144  02a0 88                 	dey
   145  02a1 b738               	lda [a6],y
   146  02a3 c90080             	cmp #BASTOP & $ffff
   147  02a6 b010               	bcs @no
   148                          @hok:
   149  02a8 a00400             	ldy #D_LOMEM
   150  02ab b738               	lda [a6],y
   151  02ad c538               	cmp a6
   152  02af d006               	bne @r
   153  02b1 c8                 	iny
   154  02b2 c8                 	iny
   155  02b3 b738               	lda [a6],y
   156  02b5 c53a               	cmp a6+2
   157                          @r:
   158  02b7 60                 	rts
   159                          @no:
   160  02b8 a90100             	lda #1				; clear Z
   161  02bb 60                 	rts
   162                          
   163                          ; walk the program: Z set if it's intact and ends at D_PRGEND. Otherwise it's cut off at
   164                          ; the first bad line (or emptied), D_PRGEND is updated and Z is clear
   165                          checkprog:
   166  02bc 18a5386900408520...	+LEAD D_SIZE, a0
   167  02cb 640c640e           	+CLR32 d3			; the next line number must be at least this
   168                          @l:
   169  02cf a720               	lda [a0]
   170  02d1 f05f               	beq @end
   171  02d3 858e               	sta cr_t
   172  02d5 4a                 	lsr
   173  02d6 b055               	bcs @bad
   174  02d8 a58e               	lda cr_t
   175  02da c90700             	cmp #LH+1
   176  02dd 904e               	bcc @bad
   177  02df a00200             	ldy #LNUM
   178  02e2 b720               	lda [a0],y
   179  02e4 8504               	sta d1
   180  02e6 c8                 	iny
   181  02e7 c8                 	iny
   182  02e8 b720               	lda [a0],y
   183  02ea 8506               	sta d1+2
   184  02ec 2504               	and d1
   185  02ee c9ffff             	cmp #$ffff			; DIRECT
   186  02f1 f03a               	beq @bad
   187  02f3 a506c50ed004a504...	+CMP32 d3, d1
   188  02fd 902e               	bcc @bad
   189  02ff a504850ca506850e   	+MOV32 d1, d3
   190  0307 e60cd002e60e       	+INC32 d3
   191  030d 18                 	clc
   192  030e a520               	lda a0
   193  0310 658e               	adc cr_t
   194  0312 8524               	sta a1
   195  0314 a522               	lda a0+2
   196  0316 690000             	adc #0
   197  0319 8526               	sta a1+2
   198  031b a22400             	ldx #a1
   199  031e 205002             	jsr cr_cmpmt
   200  0321 b00a               	bcs @bad
   201  0323 a5248520a5268522   	+MOV32 a1, a0
   202  032b 80a2               	bra @l
   203                          @bad:
   204  032d a90000             	lda #0
   205  0330 8720               	sta [a0]
   206                          @end:
   207  0332 a01000             	ldy #D_PRGEND
   208  0335 b738               	lda [a6],y
   209  0337 c520               	cmp a0
   210  0339 d008               	bne @ch
   211  033b c8                 	iny
   212  033c c8                 	iny
   213  033d b738               	lda [a6],y
   214  033f c522               	cmp a0+2
   215  0341 f009               	beq @r
   216                          @ch:
   217  0343 a01000             	ldy #D_PRGEND
   218  0346 203002             	jsr cr_puta0
   219  0349 a90100             	lda #1				; changed: clear Z
   220                          @r:
   221  034c 60                 	rts
   222                          
   223                          ; no files open in the block at A6 (D_FREF ... D_FOUT)
   224                          nofiles:
   225  034d a0e007             	ldy #D_FREF
   226  0350 a90000             	lda #0
   227  0353 9738               -	sta [a6],y
   228  0355 c8                 	iny
   229  0356 c8                 	iny
   230  0357 c00008             	cpy #D_FREF+32
   231  035a d0f7               	bne -
   232  035c 60                 	rts
   233                          
   234                          ; set up an empty block at A6 with HIMEM D0
   235                          setup:
   236  035d 201102             	jsr cr_setbptr
   237  0360 a9494d             	lda #MAGIC_LO
   238  0363 8738               	sta [a6]
   239  0365 a00200             	ldy #D_MAGIC+2
   240  0368 a94c36             	lda #MAGIC_HI
   241  036b 9738               	sta [a6],y
   242  036d a00400             	ldy #D_LOMEM
   243  0370 a538               	lda a6
   244  0372 9738               	sta [a6],y
   245  0374 c8                 	iny
   246  0375 c8                 	iny
   247  0376 a53a               	lda a6+2
   248  0378 9738               	sta [a6],y
   249  037a a00800a5009738c8...	+STD32 d0, D_HIMEM
   250  0387 e600d002e602       	+INC32 d0
   251  038d a500               	lda d0
   252  038f 29feff             	and #$fffe
   253  0392 8500               	sta d0
   254  0394 a00c00a5009738c8...	+STD32 d0, D_MEMTOP
   255  03a1 a05900e220a90097...	+CLRDB D_TRACE
   256  03ac a9ff0f             	lda #$fff			; white in every mode
   257  03af a0e2019738         	+STD D_GRCOLOR
   258  03b4 a08207e220a90097...	+CLRDB D_NODITHER		; gradients dithered
   259  03bf 204d03             	jsr nofiles
   260  03c2 a0b000             	ldy #D_VZERO
   261  03c5 a90000             	lda #0
   262  03c8 9738               -	sta [a6],y
   263  03ca c8                 	iny
   264  03cb c8                 	iny
   265  03cc c0c000             	cpy #D_VZERO+16
   266  03cf d0f7               	bne -
   267  03d1 60                 	rts
   268                          
   269                          banner:
   270  03d2 20f00d             	jsr pstr
   271  03d5 494d4c2042415349...	!tx "IML BASIC 65816 1.0",13,0
   272  03ea 200104             	jsr fre
   273  03ed 20c90e             	jsr pint
   274  03f0 20f00d             	jsr pstr
   275  03f3 2062797465732066...	!tx " bytes free",13,0
   276  0400 60                 	rts
   277                          
   278                          ; free bytes in D0:D1 (as an int64)
   279                          fre:
   280  0401 a02000             	ldy #D_TMPPTR
   281  0404 b738               	lda [a6],y
   282  0406 8504               	sta d1
   283  0408 c8                 	iny
   284  0409 c8                 	iny
   285  040a b738               	lda [a6],y
   286  040c 8506               	sta d1+2
   287  040e a01c00             	ldy #D_STRTOP
   288  0411 38                 	sec
   289  0412 a504               	lda d1
   290  0414 f738               	sbc [a6],y
   291  0416 8504               	sta d1
   292  0418 c8                 	iny
   293  0419 c8                 	iny
   294  041a a506               	lda d1+2
   295  041c f738               	sbc [a6],y
   296  041e 8506               	sta d1+2
   297  0420 a02400             	ldy #D_GARBAGE
   298  0423 18                 	clc
   299  0424 a504               	lda d1
   300  0426 7738               	adc [a6],y
   301  0428 8504               	sta d1
   302  042a c8                 	iny
   303  042b c8                 	iny
   304  042c a506               	lda d1+2
   305  042e 7738               	adc [a6],y
   306  0430 8506               	sta d1+2
   307  0432 64006402           	+CLR32 d0
   308  0436 60                 	rts
   309                          
   310                          ; ---------------------------------------------------------------- command loop
   311                          
   312                          ready:
   313  0437 a2ffdf             	ldx #STACKTOP
   314  043a 9a                 	txs
   315  043b 202305             	jsr toplevel
   316  043e 20e60d             	jsr col0
   317  0441 20f00d             	jsr pstr
   318  0444 52656164790d00     	!tx "Ready",13,0
   319                          main:
   320  044b a2ffdf             	ldx #STACKTOP
   321  044e 9a                 	txs
   322  044f 202305             	jsr toplevel
   323  0452 a01400             	ldy #D_VARBOT
   324  0455 203b02             	jsr cr_geta0
   325  0458 a02000             	ldy #D_TMPPTR
   326  045b 203002             	jsr cr_puta0
   327  045e 20ec0e             	jsr inputline
   328  0461 30e8               	bmi main			; Ctrl-Z
   329  0463 a5208534a5228536   	+MOV32 a0, a5
   330  046b 208d0f             	jsr peek
   331  046e f0db               	beq main
   332  0470 c93000             	cmp #'0'
   333  0473 9005               	bcc @direct
   334  0475 c93a00             	cmp #'9'+1
   335  0478 9065               	bcc @number
   336                          @direct:
   337  047a 18a5386906058524...	+LEAD D_DIRBUF+LH, a1
   338  0489 20f410             	jsr crunch
   339  048c 18a5386900058520...	+LEAD D_DIRBUF, a0
   340  049b a524               	lda a1
   341  049d 38                 	sec
   342  049e e520               	sbc a0
   343  04a0 1a                 	inc
   344  04a1 29feff             	and #$fffe
   345  04a4 8500               	sta d0
   346  04a6 6402               	stz d0+2
   347  04a8 8720               	sta [a0]
   348  04aa a8                 	tay
   349  04ab a90000             	lda #0
   350  04ae 9720               	sta [a0],y			; no line after it
   351  04b0 a00200             	ldy #LNUM
   352  04b3 a9ffff             	lda #$ffff			; DIRECT
   353  04b6 9720               	sta [a0],y
   354  04b8 c8                 	iny
   355  04b9 c8                 	iny
   356  04ba 9720               	sta [a0],y
   357  04bc a02800             	ldy #D_CURLIN
   358  04bf 203002             	jsr cr_puta0
   359  04c2 18                 	clc
   360  04c3 a520               	lda a0
   361  04c5 690600             	adc #LH
   362  04c8 8534               	sta a5
   363  04ca a522               	lda a0+2
   364  04cc 690000             	adc #0
   365  04cf 8536               	sta a5+2
   366  04d1 a05800e220a90097...	+CLRDB D_SLIF
   367  04dc 4cd419             	jmp newstmt
   368                          
   369                          @number:
   370  04df 205b05             	jsr linenum
   371  04e2 a500851ca502851e   	+MOV32 d0, d7
   372  04ea 207a0f             	jsr skipsp
   373  04ed 18a5386900038524...	+LEAD D_CRUNCH, a1
   374  04fc 20f410             	jsr crunch
   375  04ff a524               	lda a1				; length with the final zero
   376  0501 38                 	sec
   377  0502 e538               	sbc a6
   378  0504 38                 	sec
   379  0505 e90003             	sbc #D_CRUNCH
   380  0508 c90100             	cmp #1
   381  050b d003               	bne +
   382  050d a90000             	lda #0				; no text: delete the line
   383  0510 8518               +	sta d6
   384  0512 641a               	stz d6+2
   385  0514 20170b             	jsr edit_line
   386  0517 20b20c             	jsr clear_all
   387  051a a04000             	ldy #D_CONTPTR
   388  051d 204602             	jsr cr_sty0
   389  0520 8228ff             	brl main
   390                          
   391                          ; back at the top level: no FN/PROC is running
   392                          toplevel:
   393  0523 a06607e220a90097...	+CLRDB D_GRAD
   394  052e a0d007             	ldy #D_OUTPTR			; output back on the screen
   395  0531 204602             	jsr cr_sty0
   396  0534 a0f807e220a90097...	+CLRDB D_FOUT
   397  053f a05407             	ldy #D_STMTSP
   398  0542 a9ffdf             	lda #STACKTOP
   399  0545 9738               	sta [a6],y
   400  0547 a90000             	lda #0				; and D_TMPBASE, D_GCFLOOR, D_CALLFR = 0
   401  054a c8                 	iny
   402  054b c8                 	iny
   403  054c 9738               -	sta [a6],y
   404  054e c8                 	iny
   405  054f c8                 	iny
   406  0550 c06407             	cpy #D_CALLFR+4
   407  0553 d0f7               	bne -
   408  0555 a01407             	ldy #D_FNFRAME
   409  0558 4c4602             	jmp cr_sty0
   410                          
   411                          ; parse a line number at A5 into D0 (0-4294967294). keeps D2-D7
   412                          linenum:
   413  055b 208d0f             	jsr peek
   414  055e c93000             	cmp #'0'
   415  0561 906a               	bcc @sn
   416  0563 c93a00             	cmp #'9'+1
   417  0566 b065               	bcs @sn
   418  0568 64006402           	+CLR32 d0
   419                          @l:
   420  056c a73429ff00         	+GETC a5
   421  0571 38                 	sec
   422  0572 e93000             	sbc #'0'
   423  0575 905c               	bcc @e
   424  0577 c90a00             	cmp #10
   425  057a b057               	bcs @e
   426  057c 8504               	sta d1
   427  057e 6406               	stz d1+2
   428  0580 e634d002e636       	+INC32 a5
   429  0586 a502c99919d005a5...	+CMPI32 429496729, d0		; *10 would overflow
   430  0592 f002               	beq +
   431  0594 b037               	bcs @sn
   432  0596 a5008590a5028592   +	+MOV32 d0, cr_u
   433  059e 06002602           	+LSL32 d0
   434  05a2 06002602           	+LSL32 d0
   435  05a6 18a50065908500a5...	+ADD32 cr_u, d0
   436  05b3 06002602           	+LSL32 d0
   437  05b7 18a50065048500a5...	+ADD32 d1, d0
   438  05c4 b007               	bcs @sn
   439  05c6 2500               	and d0
   440  05c8 c9ffff             	cmp #$ffff			; DIRECT
   441  05cb d09f               	bne @l
   442                          @sn:
   443  05cd a900004c681c       	+ERROR E_SN
   444                          @e:
   445  05d3 60                 	rts
   446                          
   447                          ; a line number or a *label at A5 -> D0 = the line number. keeps D2-D7 (and A0-A2)
   448                          jumpline:
   449  05d4 208d0f             	jsr peek
   450  05d7 c92a00             	cmp #'*'
   451  05da f003               	beq +
   452  05dc 4c5b05             	jmp linenum
   453  05df d40ad408           +	+PUSH32 d2
   454  05e3 d422d420           	+PUSH32 a0
   455  05e7 d42ad428           	+PUSH32 a2
   456  05eb e634d002e636       	+INC32 a5
   457  05f1 a5348528a536852a   	+MOV32 a5, a2			; the name
   458                          @n:
   459  05f9 a73429ff00         	+GETC a5
   460  05fe 8500               	sta d0
   461  0600 20f20f             	jsr cr_islab
   462  0603 b008               	bcs @e
   463  0605 e634d002e636       	+INC32 a5
   464  060b 80ec               	bra @n
   465                          @e:
   466  060d a534               	lda a5
   467  060f 38                 	sec
   468  0610 e528               	sbc a2
   469  0612 8508               	sta d2				; its length
   470  0614 640a               	stz d2+2
   471  0616 f02f               	beq @sn
   472  0618 204d06             	jsr lblfind
   473  061b a5200522           	+TST32 a0
   474  061f f020               	beq @ul
   475  0621 a00200             	ldy #LNUM
   476  0624 b720               	lda [a0],y
   477  0626 8500               	sta d0
   478  0628 c8                 	iny
   479  0629 c8                 	iny
   480  062a b720               	lda [a0],y
   481  062c 8502               	sta d0+2
   482  062e 68852868852a       	+POP32 a2
   483  0634 688520688522       	+POP32 a0
   484  063a 68850868850a       	+POP32 d2
   485  0640 60                 	rts
   486                          @ul:
   487  0641 a919004c681c       	+ERROR E_UL
   488                          @sn:
   489  0647 a900004c681c       	+ERROR E_SN
   490                          
   491                          ; the line that label A2 (D2 characters) starts -> A0, or 0. keeps D2/A2 (and the rest)
   492                          lblfind:
   493  064d a05207b73829ff00   	+LDDB D_LBLOK
   494  0655 d003               	bne +
   495  0657 209207             	jsr lblbuild
   496  065a 20b306             +	jsr cr_hash
   497  065d 20d406             	jsr cr_lookup
   498  0660 b00e               	bcs @nf
   499  0662 a00400             	ldy #LB_LINE
   500  0665 b780               	lda [cr_p],y
   501  0667 8520               	sta a0
   502  0669 c8                 	iny
   503  066a c8                 	iny
   504  066b b780               	lda [cr_p],y
   505  066d 8522               	sta a0+2
   506  066f 60                 	rts
   507                          @nf:
   508  0670 64206422           	+CLR32 a0
   509  0674 a05207b73829ff00   	+LDDB D_LBLOK
   510  067c c90200             	cmp #2
   511  067f f001               	beq lblscan			; the cache is full: look through the program
   512  0681 60                 	rts
   513                          
   514                          ; look through the program for label A2 (D2 characters) -> A0 line, or 0. keeps D2/A2
   515                          lblscan:
   516  0682 18a5386900408520...	+LEAD D_SIZE, a0
   517                          @l:
   518  0691 a720               	lda [a0]
   519  0693 f011               	beq @no
   520  0695 204d07             	jsr cr_lblat
   521  0698 c508               	cmp d2
   522  069a d005               	bne @n
   523  069c 202907             	jsr cr_cmpn
   524  069f f009               	beq @r
   525                          @n:
   526  06a1 208607             	jsr cr_nextline
   527  06a4 80eb               	bra @l
   528                          @no:
   529  06a6 64206422           	+CLR32 a0
   530                          @r:
   531  06aa 60                 	rts
   532                          
   533                          ; hash of the label A2 (D2 characters) -> D3.W. keeps the rest
   534                          lblhash:
   535  06ab 20b306             	jsr cr_hash
   536  06ae 850c               	sta d3
   537  06b0 640e               	stz d3+2
   538  06b2 60                 	rts
   539                          
   540                          ; the hash of label A2 (D2 characters) -> A and cr_h. keeps the pseudo registers
   541                          cr_hash:
   542  06b3 6488               	stz cr_h
   543  06b5 a00000             	ldy #0
   544  06b8 b728               -	lda [a2],y
   545  06ba 29ff00             	and #$ff
   546  06bd 858e               	sta cr_t
   547  06bf a588               	lda cr_h
   548  06c1 0a                 	asl
   549  06c2 0a                 	asl
   550  06c3 0a                 	asl
   551  06c4 0a                 	asl
   552  06c5 0a                 	asl
   553  06c6 38                 	sec
   554  06c7 e588               	sbc cr_h			; * 31
   555  06c9 18                 	clc
   556  06ca 658e               	adc cr_t
   557  06cc 8588               	sta cr_h
   558  06ce c8                 	iny
   559  06cf c408               	cpy d2
   560  06d1 d0e5               	bne -
   561  06d3 60                 	rts
   562                          
   563                          ; look for label A2 (D2 characters, hash cr_h) in the cache: carry clear and cr_p = its
   564                          ; entry if it's there, else carry set and cr_p = the entry after the last one
   565                          cr_lookup:
   566  06d4 18a5386900288580...	+LEAD D_LBLTAB, cr_p
   567  06e3 a05007b738         	+LDD D_LBLCNT
   568  06e8 858a               	sta cr_c
   569                          @l:
   570  06ea a58a               	lda cr_c
   571  06ec f039               	beq @no
   572  06ee c68a               	dec cr_c
   573  06f0 a00800             	ldy #LB_HASH
   574  06f3 b780               	lda [cr_p],y
   575  06f5 c588               	cmp cr_h
   576  06f7 d01d               	bne @n
   577  06f9 a00a00             	ldy #LB_LEN
   578  06fc b780               	lda [cr_p],y
   579  06fe c508               	cmp d2
   580  0700 d014               	bne @n
   581  0702 a00000             	ldy #LB_NAME
   582  0705 b780               	lda [cr_p],y
   583  0707 8584               	sta cr_q
   584  0709 c8                 	iny
   585  070a c8                 	iny
   586  070b b780               	lda [cr_p],y
   587  070d 8586               	sta cr_q+2
   588  070f 202907             	jsr cr_cmpn
   589  0712 d002               	bne @n
   590  0714 18                 	clc
   591  0715 60                 	rts
   592                          @n:
   593  0716 18a580690c008580...	+ADDI32 LB_SIZE, cr_p
   594  0725 80c3               	bra @l
   595                          @no:
   596  0727 38                 	sec
   597  0728 60                 	rts
   598                          
   599                          ; compare the D2 characters at cr_q and A2: Z set if they're the same
   600                          cr_cmpn:
   601  0729 a00000             	ldy #0
   602  072c b784               -	lda [cr_q],y
   603  072e 5728               	eor [a2],y
   604  0730 29ff00             	and #$ff
   605  0733 d005               	bne +
   606  0735 c8                 	iny
   607  0736 c408               	cpy d2
   608  0738 d0f2               	bne -
   609  073a 60                 +	rts
   610                          
   611                          ; the label at the start of line A0 -> A1 = its name, D0 = its length (0 if none)
   612                          lblat:
   613  073b 204d07             	jsr cr_lblat
   614  073e 8500               	sta d0
   615  0740 6402               	stz d0+2
   616  0742 a5848524a5868526   	+MOV32 cr_q, a1
   617  074a a500               	lda d0
   618  074c 60                 	rts
   619                          
   620                          ; the same -> cr_q = the name, A = its length (Z set if none). keeps the pseudo registers
   621                          cr_lblat:
   622  074d a00600             	ldy #LH
   623  0750 b720               -	lda [a0],y
   624  0752 29ff00             	and #$ff
   625  0755 c8                 	iny
   626  0756 c92000             	cmp #' '
   627  0759 f0f5               	beq -
   628  075b c92a00             	cmp #'*'
   629  075e d022               	bne @none
   630  0760 848c               	sty cr_s
   631  0762 b720               -	lda [a0],y
   632  0764 29ff00             	and #$ff
   633  0767 20f20f             	jsr cr_islab
   634  076a b003               	bcs +
   635  076c c8                 	iny
   636  076d 80f3               	bra -
   637  076f 18                 +	clc
   638  0770 a520               	lda a0
   639  0772 658c               	adc cr_s
   640  0774 8584               	sta cr_q
   641  0776 a522               	lda a0+2
   642  0778 690000             	adc #0
   643  077b 8586               	sta cr_q+2
   644  077d 98                 	tya
   645  077e 38                 	sec
   646  077f e58c               	sbc cr_s
   647  0781 60                 	rts
   648                          @none:
   649  0782 a90000             	lda #0
   650  0785 60                 	rts
   651                          
   652                          ; A0 = the next line
   653                          cr_nextline:
   654  0786 a720               	lda [a0]
   655  0788 18                 	clc
   656  0789 6520               	adc a0
   657  078b 8520               	sta a0
   658  078d 9002               	bcc +
   659  078f e622               	inc a0+2
   660  0791 60                 +	rts
   661                          
   662                          ; build the label cache from the program (the first line with a label wins). keeps all
   663                          lblbuild:
   664  0792 d422d420           	+PUSH32 a0
   665  0796 d42ad428           	+PUSH32 a2
   666  079a d40ad408           	+PUSH32 d2
   667  079e a05007             	ldy #D_LBLCNT
   668  07a1 a90000             	lda #0
   669  07a4 9738               	sta [a6],y
   670  07a6 a90100             	lda #1
   671  07a9 a05207e2209738c2...	+STDB D_LBLOK
   672  07b2 18a5386900408520...	+LEAD D_SIZE, a0
   673                          @l:
   674  07c1 a720               	lda [a0]
   675  07c3 f066               	beq @done
   676  07c5 204d07             	jsr cr_lblat
   677  07c8 f05c               	beq @nx
   678  07ca 8508               	sta d2
   679  07cc 640a               	stz d2+2
   680  07ce a5848528a586852a   	+MOV32 cr_q, a2
   681  07d6 20b306             	jsr cr_hash
   682  07d9 20d406             	jsr cr_lookup			; already there?
   683  07dc 9048               	bcc @nx				; a duplicate: the first one counts
   684  07de a05007b738         	+LDD D_LBLCNT
   685  07e3 c90002             	cmp #LBLMAX
   686  07e6 900e               	bcc @add
   687  07e8 a90200             	lda #2				; full: the rest are found by looking
   688  07eb a05207e2209738c2...	+STDB D_LBLOK
   689  07f4 8030               	bra @nx
   690                          @add:
   691  07f6 a00000             	ldy #LB_NAME
   692  07f9 a528               	lda a2
   693  07fb 9780               	sta [cr_p],y
   694  07fd c8                 	iny
   695  07fe c8                 	iny
   696  07ff a52a               	lda a2+2
   697  0801 9780               	sta [cr_p],y
   698  0803 a00400             	ldy #LB_LINE
   699  0806 a520               	lda a0
   700  0808 9780               	sta [cr_p],y
   701  080a c8                 	iny
   702  080b c8                 	iny
   703  080c a522               	lda a0+2
   704  080e 9780               	sta [cr_p],y
   705  0810 a00800             	ldy #LB_HASH
   706  0813 a588               	lda cr_h
   707  0815 9780               	sta [cr_p],y
   708  0817 a00a00             	ldy #LB_LEN
   709  081a a508               	lda d2
   710  081c 9780               	sta [cr_p],y
   711  081e a05007b738         	+LDD D_LBLCNT
   712  0823 1a                 	inc
   713  0824 9738               	sta [a6],y
   714                          @nx:
   715  0826 208607             	jsr cr_nextline
   716  0829 8096               	bra @l
   717                          @done:
   718  082b 68850868850a       	+POP32 d2
   719  0831 68852868852a       	+POP32 a2
   720  0837 688520688522       	+POP32 a0
   721  083d 60                 	rts
   722                          
   723                          ; A0 = the next variable entry
   724                          cr_nextvar:
   725  083e a00200             	ldy #2
   726  0841 b720               	lda [a0],y
   727  0843 aa                 	tax
   728  0844 a720               	lda [a0]
   729  0846 18                 	clc
   730  0847 6520               	adc a0
   731  0849 8520               	sta a0
   732  084b 8a                 	txa
   733  084c 6522               	adc a0+2
   734  084e 8522               	sta a0+2
   735                          	; fall into cr_isarr
   736                          
   737                          ; Z clear if the variable entry at A0 is an array
   738                          cr_isarr:
   739  0850 a00400             	ldy #4
   740  0853 b720               	lda [a0],y
   741  0855 298000             	and #$80
   742  0858 60                 	rts
   743                          
   744                          ; A0 = D_VARBOT
   745                          cr_vbot:
   746  0859 a01400             	ldy #D_VARBOT
   747  085c 4c3b02             	jmp cr_geta0
   748                          
   749                          ; ARRAYS: list the arrays (in the order they were made): name(largest indexes),
   750                          ; elements, bytes
   751                          st_arrays:
   752                          	; count them first, then show the oldest (highest in memory) first
   753  085f 64146416           	+CLR32 d5
   754  0863 205908             	jsr cr_vbot
   755                          @c:
   756  0866 a22000             	ldx #a0
   757  0869 205002             	jsr cr_cmpmt
   758  086c b010               	bcs @show
   759  086e 205008             	jsr cr_isarr
   760  0871 f006               	beq @cn
   761  0873 e614d002e616       	+INC32 d5
   762                          @cn:
   763  0879 203e08             	jsr cr_nextvar
   764  087c 80e8               	bra @c
   765                          @show:
   766  087e a5140516           	+TST32 d5
   767  0882 d001               	bne +
   768  0884 60                 	rts
   769  0885 a514d002c616c614   +	+DEC32 d5			; the one to show: number D5 from the bottom
   770  088d 205908             	jsr cr_vbot
   771  0890 a5148510a5168512   	+MOV32 d5, d4
   772  0898 205008             	jsr cr_isarr
   773                          @f:
   774  089b f00e               	beq @fn
   775  089d a5100512           	+TST32 d4
   776  08a1 f00d               	beq @got
   777  08a3 a510d002c612c610   	+DEC32 d4
   778                          @fn:
   779  08ab 203e08             	jsr cr_nextvar
   780  08ae 80eb               	bra @f
   781                          @got:
   782  08b0 a520851ca522851e   	+MOV32 a0, d7			; the entry (A4 on the 68000)
   783                          	; the name and its suffix
   784  08b8 a00500             	ldy #5
   785  08bb b720               	lda [a0],y
   786  08bd 29ff00             	and #$ff
   787  08c0 8504               	sta d1
   788  08c2 6406               	stz d1+2
   789  08c4 18a5206906008520...	+ADDI32 6, a0
   790  08d3 206a0e             	jsr putn
   791  08d6 20100a             	jsr cr_kind
   792  08d9 bd220a             	lda cr_sfx,x
   793  08dc 29ff00             	and #$ff
   794  08df f003               	beq +
   795  08e1 20db0d             	jsr cr_putca
   796  08e4 a92800             +	lda #'('
   797  08e7 20db0d             	jsr cr_putca
   798  08ea a51c8520a51e8522   	+MOV32 d7, a0
   799  08f2 206e36             	jsr vardata			; A1 = ndims.w, counts
   800  08f5 a724               	lda [a1]
   801  08f7 3a                 	dec
   802  08f8 850c               	sta d3
   803  08fa 18                 	clc
   804  08fb a524               	lda a1
   805  08fd 690200             	adc #2
   806  0900 8508               	sta d2				; D2 = the counts
   807  0902 a526               	lda a1+2
   808  0904 690000             	adc #0
   809  0907 850a               	sta d2+2
   810  0909 a901008518a90000...	+LDI32 1, d6			; elements
   811                          @d:
   812  0913 a708               	lda [d2]
   813  0915 8504               	sta d1
   814  0917 a00200             	ldy #2
   815  091a b708               	lda [d2],y
   816  091c 8506               	sta d1+2
   817  091e 18a5086904008508...	+ADDI32 4, d2
   818  092d d406d404           	+PUSH32 d1
   819  0931 a504d002c606c604   	+DEC32 d1			; the largest index
   820  0939 64006402           	+CLR32 d0
   821  093d 20c90e             	jsr pint
   822  0940 688504688506       	+POP32 d1
   823  0946 a5188500a51a8502   	+MOV32 d6, d0
   824  094e 208f75             	jsr mul32lo
   825  0951 a5008518a502851a   	+MOV32 d0, d6
   826  0959 a50c               	lda d3
   827  095b f006               	beq +
   828  095d a92c00             	lda #','
   829  0960 20db0d             	jsr cr_putca
   830  0963 c60c               +	dec d3
   831  0965 10ac               	bpl @d
   832  0967 a92900             	lda #')'
   833  096a 20db0d             	jsr cr_putca
   834  096d 20d80d             -	jsr space
   835  0970 af14fc1b           	lda IO_CON_CURSORH
   836  0974 29ff00             	and #$ff
   837  0977 c91800             	cmp #24
   838  097a 90f1               	bcc -
   839  097c 64006402           	+CLR32 d0
   840  0980 a5188504a51a8506   	+MOV32 d6, d1
   841  0988 20c90e             	jsr pint
   842  098b 20f00d             	jsr pstr
   843  098e 20656c656d656e74...	!tx " elements, ",0
   844  099a 20100a             	jsr cr_kind			; bytes: elements * size + the header
   845  099d bd8e36             	lda ksize,x
   846  09a0 29ff00             	and #$ff
   847  09a3 8504               	sta d1
   848  09a5 6406               	stz d1+2
   849  09a7 a5188500a51a8502   	+MOV32 d6, d0
   850  09af 208f75             	jsr mul32lo
   851  09b2 d402d400           	+PUSH32 d0			; (vardata changes D0)
   852  09b6 a51c8520a51e8522   	+MOV32 d7, a0
   853  09be 206e36             	jsr vardata
   854  09c1 688500688502       	+POP32 d0
   855  09c7 a724               	lda [a1]
   856  09c9 0a                 	asl
   857  09ca 0a                 	asl
   858  09cb 18                 	clc
   859  09cc 690200             	adc #2
   860  09cf 18                 	clc
   861  09d0 6500               	adc d0
   862  09d2 8500               	sta d0
   863  09d4 a502               	lda d0+2
   864  09d6 690000             	adc #0
   865  09d9 8502               	sta d0+2
   866  09db 38                 	sec				; D1 = A1 - the entry + D0
   867  09dc a524               	lda a1
   868  09de e51c               	sbc d7
   869  09e0 8504               	sta d1
   870  09e2 a526               	lda a1+2
   871  09e4 e51e               	sbc d7+2
   872  09e6 8506               	sta d1+2
   873  09e8 18a50465008504a5...	+ADD32 d0, d1
   874  09f5 64006402           	+CLR32 d0
   875  09f9 20c90e             	jsr pint
   876  09fc 20f00d             	jsr pstr
   877  09ff 2062797465730d00   	!tx " bytes",13,0
   878  0a07 204919             	jsr brkkey
   879  0a0a d003               	bne +
   880  0a0c 826ffe             	brl @show
   881  0a0f 60                 +	rts
   882                          
   883                          ; X = the kind of the variable entry at D7 (without the array bit)
   884                          cr_kind:
   885  0a10 a51c8520a51e8522   	+MOV32 d7, a0
   886  0a18 a00400             	ldy #4
   887  0a1b b720               	lda [a0],y
   888  0a1d 297f00             	and #$7f
   889  0a20 aa                 	tax
   890  0a21 60                 	rts
   891                          
   892                          cr_sfx:
   893  0a22 0025260024         	!by 0,'%','&',0,'$'
   894                          
   895                          ; LABELS: list the labels and their lines
   896                          st_labels:
   897  0a27 18a5386900408520...	+LEAD D_SIZE, a0
   898                          @l:
   899  0a36 a720               	lda [a0]
   900  0a38 d001               	bne +
   901  0a3a 60                 	rts
   902  0a3b 204d07             +	jsr cr_lblat
   903  0a3e d003               	bne +
   904  0a40 829a00             	brl @nx
   905                          +
   906  0a43 8508               	sta d2				; D2 = the length, D6 = the name, D7 = the line
   907  0a45 640a               	stz d2+2
   908  0a47 a520851ca522851e   	+MOV32 a0, d7
   909  0a4f a5848518a586851a   	+MOV32 cr_q, d6
   910  0a57 a92a00             	lda #'*'
   911  0a5a 20db0d             	jsr cr_putca
   912  0a5d a5188520a51a8522   	+MOV32 d6, a0
   913  0a65 a5088504a50a8506   	+MOV32 d2, d1
   914  0a6d 206a0e             	jsr putn
   915  0a70 20d80d             -	jsr space			; the line number in column 20 (or after a space)
   916  0a73 af14fc1b           	lda IO_CON_CURSORH
   917  0a77 29ff00             	and #$ff
   918  0a7a c91400             	cmp #20
   919  0a7d 90f1               	bcc -
   920  0a7f a51c8520a51e8522   	+MOV32 d7, a0
   921  0a87 64006402           	+CLR32 d0
   922  0a8b a00200             	ldy #LNUM
   923  0a8e b720               	lda [a0],y
   924  0a90 8504               	sta d1
   925  0a92 c8                 	iny
   926  0a93 c8                 	iny
   927  0a94 b720               	lda [a0],y
   928  0a96 8506               	sta d1+2
   929  0a98 20c90e             	jsr pint
   930  0a9b a5188528a51a852a   	+MOV32 d6, a2
   931  0aa3 204d06             	jsr lblfind			; the one a jump would go to
   932  0aa6 a522c51ed004a520...	+CMP32 d7, a0
   933  0ab0 f01b               	beq +
   934  0ab2 20f00d             	jsr pstr
   935  0ab5 2020286475706c69...	!tx "  (duplicate: not used)",0
   936  0acd 20d30d             +	jsr crlf
   937  0ad0 204919             	jsr brkkey
   938  0ad3 d00e               	bne @r
   939  0ad5 a51c8520a51e8522   	+MOV32 d7, a0
   940                          @nx:
   941  0add 208607             	jsr cr_nextline
   942  0ae0 8253ff             	brl @l
   943                          @r:
   944  0ae3 60                 	rts
   945                          
   946                          ; ---------------------------------------------------------------- program lines
   947                          
   948                          ; line D0 -> A0 = the first line with that number or above (or the end of the program).
   949                          ; D1 = 1 if it's that line exactly. keeps D0
   950                          findline:
   951  0ae4 18a5386900408520...	+LEAD D_SIZE, a0
   952                          findfrom:
   953  0af3 64046406           	+CLR32 d1
   954                          @l:
   955  0af7 a720               	lda [a0]
   956  0af9 f01b               	beq @r
   957  0afb a00400             	ldy #LNUM+2
   958  0afe b720               	lda [a0],y
   959  0b00 c502               	cmp d0+2
   960  0b02 d007               	bne +
   961  0b04 a00200             	ldy #LNUM
   962  0b07 b720               	lda [a0],y
   963  0b09 c500               	cmp d0
   964  0b0b b005               +	bcs @f				; LNUM >= D0
   965  0b0d 208607             	jsr cr_nextline
   966  0b10 80e5               	bra @l
   967                          @f:
   968  0b12 d002               	bne @r
   969  0b14 e604               	inc d1
   970                          @r:
   971  0b16 60                 	rts
   972                          
   973                          ; replace, insert or delete line D7 with the D6 bytes at D_CRUNCH (D6 = 0: delete)
   974                          edit_line:
   975  0b17 a51c8500a51e8502   	+MOV32 d7, d0
   976  0b1f 20e40a             	jsr findline
   977  0b22 a504               	lda d1
   978  0b24 f049               	beq @ins
   979                          	; delete the old line
   980  0b26 a720               	lda [a0]
   981  0b28 8500               	sta d0
   982  0b2a 6402               	stz d0+2
   983  0b2c 201d0c             	jsr cr_pe2			; A1 = D_PRGEND + 2
   984  0b2f 18                 	clc				; cr_u = the end of the line
   985  0b30 a520               	lda a0
   986  0b32 6500               	adc d0
   987  0b34 8590               	sta cr_u
   988  0b36 a522               	lda a0+2
   989  0b38 690000             	adc #0
   990  0b3b 8592               	sta cr_u+2
   991  0b3d 38                 	sec				; bytes to move
   992  0b3e a524               	lda a1
   993  0b40 e590               	sbc cr_u
   994  0b42 8504               	sta d1
   995  0b44 a526               	lda a1+2
   996  0b46 e592               	sbc cr_u+2
   997  0b48 8506               	sta d1+2
   998  0b4a a5908524a5928526   	+MOV32 cr_u, a1			; from
   999  0b52 a5208528a522852a   	+MOV32 a0, a2
  1000  0b5a 20320c             	jsr movedown
  1001  0b5d a01000             	ldy #D_PRGEND
  1002  0b60 38                 	sec
  1003  0b61 b738               	lda [a6],y
  1004  0b63 e500               	sbc d0
  1005  0b65 9738               	sta [a6],y
  1006  0b67 c8                 	iny
  1007  0b68 c8                 	iny
  1008  0b69 b738               	lda [a6],y
  1009  0b6b e502               	sbc d0+2
  1010  0b6d 9738               	sta [a6],y
  1011                          @ins:
  1012  0b6f a518051a           	+TST32 d6
  1013  0b73 d001               	bne +
  1014  0b75 60                 	rts
  1015                          +
  1016  0b76 a518               	lda d6
  1017  0b78 18                 	clc
  1018  0b79 690700             	adc #LH+1
  1019  0b7c 29feff             	and #$fffe			; new line size
  1020  0b7f 8514               	sta d5
  1021  0b81 6416               	stz d5+2
  1022  0b83 201d0c             	jsr cr_pe2
  1023  0b86 18                 	clc
  1024  0b87 a524               	lda a1
  1025  0b89 6514               	adc d5
  1026  0b8b 8590               	sta cr_u
  1027  0b8d a526               	lda a1+2
  1028  0b8f 690000             	adc #0
  1029  0b92 8592               	sta cr_u+2
  1030  0b94 18a5906900048590...	+ADDI32 1024, cr_u
  1031  0ba3 a29000             	ldx #cr_u
  1032  0ba6 205002             	jsr cr_cmpmt
  1033  0ba9 b06c               	bcs @om
  1034                          	; open a gap
  1035  0bab 38                 	sec				; A1 = the end of the block to move
  1036  0bac a524               	lda a1
  1037  0bae e520               	sbc a0
  1038  0bb0 8504               	sta d1				; bytes
  1039  0bb2 a526               	lda a1+2
  1040  0bb4 e522               	sbc a0+2
  1041  0bb6 8506               	sta d1+2
  1042  0bb8 205a0c             	jsr moveup			; moves [A0, A1) up by D5
  1043  0bbb a01000             	ldy #D_PRGEND
  1044  0bbe 18                 	clc
  1045  0bbf b738               	lda [a6],y
  1046  0bc1 6514               	adc d5
  1047  0bc3 9738               	sta [a6],y
  1048  0bc5 c8                 	iny
  1049  0bc6 c8                 	iny
  1050  0bc7 b738               	lda [a6],y
  1051  0bc9 690000             	adc #0
  1052  0bcc 9738               	sta [a6],y
  1053  0bce a514               	lda d5
  1054  0bd0 8720               	sta [a0]
  1055  0bd2 a00200             	ldy #LNUM
  1056  0bd5 a51c               	lda d7
  1057  0bd7 9720               	sta [a0],y
  1058  0bd9 c8                 	iny
  1059  0bda c8                 	iny
  1060  0bdb a51e               	lda d7+2
  1061  0bdd 9720               	sta [a0],y
  1062  0bdf 18a5206906008520...	+ADDI32 LH, a0
  1063  0bee 18a5386900038524...	+LEAD D_CRUNCH, a1
  1064  0bfd a00000             	ldy #0
  1065  0c00 e220               	+A8
  1066  0c02 b724               -	lda [a1],y
  1067  0c04 9720               	sta [a0],y
  1068  0c06 c8                 	iny
  1069  0c07 c418               	cpy d6
  1070  0c09 d0f7               	bne -
  1071  0c0b a518               	lda d6				; LH + an odd length: there's a padding byte
  1072  0c0d 4a                 	lsr
  1073  0c0e 9004               	bcc +
  1074  0c10 a900               	lda #0
  1075  0c12 9720               	sta [a0],y
  1076  0c14 c220               +	+A16
  1077                          @r:
  1078  0c16 60                 	rts
  1079                          @om:
  1080  0c17 a901004c681c       	+ERROR E_OM
  1081                          
  1082                          ; A1 = D_PRGEND + 2
  1083                          cr_pe2:
  1084  0c1d a01000             	ldy #D_PRGEND
  1085  0c20 18                 	clc
  1086  0c21 b738               	lda [a6],y
  1087  0c23 690200             	adc #2
  1088  0c26 8524               	sta a1
  1089  0c28 c8                 	iny
  1090  0c29 c8                 	iny
  1091  0c2a b738               	lda [a6],y
  1092  0c2c 690000             	adc #0
  1093  0c2f 8526               	sta a1+2
  1094  0c31 60                 	rts
  1095                          
  1096                          ; copy D1 bytes from A1 down to A2 (A2 < A1), word aligned. keeps D0/D5
  1097                          movedown:
  1098  0c32 46066604           	+LSR32 d1
  1099  0c36 a5040506           	+TST32 d1
  1100  0c3a f01d               	beq @r
  1101  0c3c a00000             	ldy #0
  1102  0c3f b724               -	lda [a1],y
  1103  0c41 9728               	sta [a2],y
  1104  0c43 c8                 	iny
  1105  0c44 c8                 	iny
  1106  0c45 d004               	bne +
  1107  0c47 e626               	inc a1+2			; on to the next 64K
  1108  0c49 e62a               	inc a2+2
  1109  0c4b a504d002c606c604   +	+DEC32 d1
  1110  0c53 a5040506           	+TST32 d1
  1111  0c57 d0e6               	bne -
  1112                          @r:
  1113  0c59 60                 	rts
  1114                          
  1115                          ; move the D1 bytes ending at A1 up by D5 bytes (word aligned). keeps A0/D5
  1116                          moveup:
  1117  0c5a 18                 	clc
  1118  0c5b a524               	lda a1
  1119  0c5d 6514               	adc d5
  1120  0c5f 8528               	sta a2
  1121  0c61 a526               	lda a1+2
  1122  0c63 6516               	adc d5+2
  1123  0c65 852a               	sta a2+2
  1124  0c67 46066604           	+LSR32 d1
  1125  0c6b a5040506           	+TST32 d1
  1126  0c6f f020               	beq @r
  1127  0c71 a00000             	ldy #0
  1128  0c74 c00000             -	cpy #0
  1129  0c77 d004               	bne +
  1130  0c79 c626               	dec a1+2			; Y wraps: down to the 64K below
  1131  0c7b c62a               	dec a2+2
  1132  0c7d 88                 +	dey
  1133  0c7e 88                 	dey
  1134  0c7f b724               	lda [a1],y
  1135  0c81 9728               	sta [a2],y
  1136  0c83 a504d002c606c604   	+DEC32 d1
  1137  0c8b a5040506           	+TST32 d1
  1138  0c8f d0e3               	bne -
  1139                          @r:
  1140  0c91 60                 	rts
  1141                          
  1142                          ; NEW: no program, nothing else either
  1143                          do_new:
  1144  0c92 18a5386900408520...	+LEAD D_SIZE, a0
  1145  0ca1 a90000             	lda #0
  1146  0ca4 8720               	sta [a0]
  1147  0ca6 a01000             	ldy #D_PRGEND
  1148  0ca9 203002             	jsr cr_puta0
  1149  0cac a04000             	ldy #D_CONTPTR
  1150  0caf 204602             	jsr cr_sty0
  1151                          	; fall into clear_all
  1152                          
  1153                          ; CLEAR: forget the variables, strings, the control stack and the READ position, and
  1154                          ; close the files
  1155                          clear_all:
  1156  0cb2 20f88d             	jsr closeall
  1157  0cb5 a00c00             	ldy #D_MEMTOP
  1158  0cb8 203b02             	jsr cr_geta0
  1159  0cbb a01400             	ldy #D_VARBOT
  1160  0cbe 203002             	jsr cr_puta0
  1161  0cc1 a02000             	ldy #D_TMPPTR
  1162  0cc4 203002             	jsr cr_puta0
  1163  0cc7 201d0c             	jsr cr_pe2
  1164  0cca a5248520a5268522   	+MOV32 a1, a0
  1165  0cd2 a01800             	ldy #D_STRBOT
  1166  0cd5 203002             	jsr cr_puta0
  1167  0cd8 a01c00             	ldy #D_STRTOP
  1168  0cdb 203002             	jsr cr_puta0
  1169  0cde a02400             	ldy #D_GARBAGE
  1170  0ce1 204602             	jsr cr_sty0
  1171  0ce4 a04400             	ldy #D_GCROOT
  1172  0ce7 204602             	jsr cr_sty0
  1173  0cea a02e07             	ldy #D_ONERRF			; and D_INERR
  1174  0ced a90000             	lda #0
  1175  0cf0 9738               	sta [a6],y
  1176  0cf2 a05207e220a90097...	+CLRDB D_LBLOK
  1177  0cfd 201e02             	jsr cr_cspinit
  1178  0d00 18a5386900408520...	+LEAD D_SIZE, a0
  1179                          	; fall into restore_at
  1180                          
  1181                          ; RESTORE to the line at A0
  1182                          restore_at:
  1183  0d0f a03400             	ldy #D_DATLIN
  1184  0d12 203002             	jsr cr_puta0
  1185  0d15 18a5206906008520...	+ADDI32 LH, a0
  1186  0d24 a03800             	ldy #D_DATPTR
  1187  0d27 203002             	jsr cr_puta0
  1188  0d2a a05a00e220a90097...	+CLRDB D_DATIN
  1189  0d35 60                 	rts
  1190                          
  1191                          ; ---------------------------------------------------------------- console
  1192                          
  1193                          ; print D0.B. keeps all registers
  1194                          putc:
  1195  0d36 a0d007             	ldy #D_OUTPTR
  1196  0d39 b738               	lda [a6],y
  1197  0d3b c8                 	iny
  1198  0d3c c8                 	iny
  1199  0d3d 1738               	ora [a6],y
  1200  0d3f d067               	bne @mem
  1201  0d41 a0f807b73829ff00   	+LDDB D_FOUT
  1202  0d49 d00f               	bne @file
  1203  0d4b e220               	+A8
  1204  0d4d a500               	lda d0
  1205  0d4f 8f12fc1b           	sta IO_CON_CHAROUT
  1206  0d53 8f13fc1b           	sta IO_CON_REGISTER
  1207  0d57 c220               	+A16
  1208  0d59 60                 	rts
  1209                          @file:
  1210  0d5a da                 	phx
  1211  0d5b d402d400           	+PUSH32 d0
  1212  0d5f d40ad408           	+PUSH32 d2
  1213  0d63 d40ed40c           	+PUSH32 d3
  1214  0d67 d422d420           	+PUSH32 a0
  1215  0d6b 3a                 	dec
  1216  0d6c 850c               	sta d3
  1217  0d6e 640e               	stz d3+2
  1218  0d70 a500               	lda d0
  1219  0d72 e220               	+A8
  1220  0d74 8fe00f00           	sta+3 FBYTE
  1221  0d78 c220               	+A16
  1222  0d7a a9e00f8520a90000...	+LDI32 FBYTE, a0
  1223  0d84 a90100             	lda #1
  1224  0d87 8508               	sta d2
  1225  0d89 640a               	stz d2+2
  1226  0d8b 20268e             	jsr fwrite
  1227  0d8e 688520688522       	+POP32 a0
  1228  0d94 68850c68850e       	+POP32 d3
  1229  0d9a 68850868850a       	+POP32 d2
  1230  0da0 688500688502       	+POP32 d0
  1231  0da6 fa                 	plx
  1232  0da7 60                 	rts
  1233                          @mem:
  1234  0da8 d422d420           	+PUSH32 a0
  1235  0dac a0d007             	ldy #D_OUTPTR
  1236  0daf 203b02             	jsr cr_geta0
  1237  0db2 e220               	+A8
  1238  0db4 a500               	lda d0
  1239  0db6 c90d               	cmp #13
  1240  0db8 d002               	bne +
  1241  0dba a90a               	lda #10				; lines end with a line feed in memory
  1242  0dbc 8720               +	sta [a0]
  1243  0dbe c220               	+A16
  1244  0dc0 e620d002e622       	+INC32 a0
  1245  0dc6 a0d007             	ldy #D_OUTPTR
  1246  0dc9 203002             	jsr cr_puta0
  1247  0dcc 688520688522       	+POP32 a0
  1248  0dd2 60                 	rts
  1249                          
  1250                          crlf:
  1251  0dd3 a90d00             	lda #13
  1252  0dd6 8003               	bra cr_putca
  1253                          
  1254                          space:
  1255  0dd8 a92000             	lda #' '
  1256                          	; fall into cr_putca
  1257                          
  1258                          ; print A.B. keeps all the pseudo registers (and X)
  1259                          cr_putca:
  1260  0ddb d400               	pei (d0)
  1261  0ddd 8500               	sta d0
  1262  0ddf 20360d             	jsr putc
  1263  0de2 68                 	pla
  1264  0de3 8500               	sta d0
  1265  0de5 60                 	rts
  1266                          
  1267                          ; start a new line unless the cursor is at the left edge
  1268                          col0:
  1269  0de6 af14fc1b           	lda IO_CON_CURSORH
  1270  0dea 29ff00             	and #$ff
  1271  0ded d0e4               	bne crlf
  1272  0def 60                 	rts
  1273                          
  1274                          ; print the zero terminated string after the call. keeps all registers
  1275                          pstr:
  1276  0df0 a301               	lda 1,s				; the JSR's last byte
  1277  0df2 aa                 	tax
  1278  0df3 e8                 -	inx
  1279  0df4 bd0000             	lda+2 0,x			; (DB = the code bank)
  1280  0df7 29ff00             	and #$ff
  1281  0dfa f005               	beq +
  1282  0dfc 20db0d             	jsr cr_putca
  1283  0dff 80f2               	bra -
  1284  0e01 8a                 +	txa				; return after the zero
  1285  0e02 8301               	sta 1,s
  1286  0e04 60                 	rts
  1287                          
  1288                          ; is putc writing to a file (D_FOUT, and D_OUTPTR is 0)? carry set if so, A = the file
  1289                          ; index
  1290                          cr_tofile:
  1291  0e05 a0d007b738c8c817...	+TSTD32 D_OUTPTR
  1292  0e0e d00d               	bne @no
  1293  0e10 a0f807b73829ff00   	+LDDB D_FOUT
  1294  0e18 f003               	beq @no
  1295  0e1a 3a                 	dec
  1296  0e1b 38                 	sec
  1297  0e1c 60                 	rts
  1298                          @no:
  1299  0e1d 18                 	clc
  1300  0e1e 60                 	rts
  1301                          
  1302                          ; print the zero terminated string at A0. keeps all registers
  1303                          puts:
  1304  0e1f 20050e             	jsr cr_tofile			; to a file: in one WRITE
  1305  0e22 9033               	bcc @c
  1306  0e24 d402d400           	+PUSH32 d0
  1307  0e28 d406d404           	+PUSH32 d1
  1308  0e2c d422d420           	+PUSH32 a0
  1309  0e30 a00000             	ldy #0
  1310  0e33 b720               -	lda [a0],y
  1311  0e35 29ff00             	and #$ff
  1312  0e38 f003               	beq +
  1313  0e3a c8                 	iny
  1314  0e3b 80f6               	bra -
  1315  0e3d 8404               +	sty d1
  1316  0e3f 6406               	stz d1+2
  1317  0e41 206a0e             	jsr putn
  1318  0e44 688520688522       	+POP32 a0
  1319  0e4a 688504688506       	+POP32 d1
  1320  0e50 688500688502       	+POP32 d0
  1321  0e56 60                 	rts
  1322                          @c:
  1323  0e57 a00000             	ldy #0
  1324  0e5a b720               -	lda [a0],y
  1325  0e5c 29ff00             	and #$ff
  1326  0e5f f008               	beq +
  1327  0e61 5a                 	phy
  1328  0e62 20db0d             	jsr cr_putca
  1329  0e65 7a                 	ply
  1330  0e66 c8                 	iny
  1331  0e67 80f1               	bra -
  1332  0e69 60                 +	rts
  1333                          
  1334                          ; print D1 bytes at A0 (-> A0 after them, D1 = 0)
  1335                          putn:
  1336  0e6a a5040506           	+TST32 d1
  1337  0e6e f058               	beq @r
  1338  0e70 20050e             	jsr cr_tofile			; to a file: in one WRITE
  1339  0e73 9035               	bcc @l
  1340  0e75 d40ad408           	+PUSH32 d2
  1341  0e79 d40ed40c           	+PUSH32 d3
  1342  0e7d 850c               	sta d3
  1343  0e7f 640e               	stz d3+2
  1344  0e81 a5048508a506850a   	+MOV32 d1, d2
  1345  0e89 20268e             	jsr fwrite
  1346  0e8c 18a52065048520a5...	+ADD32 d1, a0
  1347  0e99 6404               	stz d1
  1348  0e9b 6406               	stz d1+2
  1349  0e9d 68850c68850e       	+POP32 d3
  1350  0ea3 68850868850a       	+POP32 d2
  1351  0ea9 60                 	rts
  1352                          @l:
  1353  0eaa a72029ff00         -	+GETC a0
  1354  0eaf 8500               	sta d0
  1355  0eb1 20360d             	jsr putc
  1356  0eb4 e620d002e622       	+INC32 a0
  1357  0eba a504d002c606c604   	+DEC32 d1
  1358  0ec2 a5040506           	+TST32 d1
  1359  0ec6 d0e2               	bne -
  1360                          @r:
  1361  0ec8 60                 	rts
  1362                          
  1363                          ; print D0:D1 as a signed decimal number
  1364                          pint:
  1365  0ec9 20ee76             	jsr itoa
  1366  0ecc 4c1f0e             	jmp puts
  1367                          
  1368                          ; wait for a key -> D0 (Z set if it's 0)
  1369                          getkey:
  1370  0ecf af00fc1b           	lda IO_KEYQ_SIZE
  1371  0ed3 29ff00             	and #$ff
  1372  0ed6 f0f7               	beq getkey
  1373  0ed8 e220               	+A8
  1374  0eda af01fc1b           	lda IO_KEYQ_WAITING
  1375  0ede 8f02fc1b           	sta IO_KEYQ_DEQUEUE
  1376  0ee2 c220               	+A16
  1377  0ee4 29ff00             	and #$ff
  1378  0ee7 8500               	sta d0
  1379  0ee9 6402               	stz d0+2
  1380  0eeb 60                 	rts
  1381                          
  1382                          ; read a line into D_INBUF -> A0. N set (D0 = -1) if Ctrl-Z was pressed
  1383                          inputline:
  1384  0eec 18a5386900028520...	+LEAD D_INBUF, a0
  1385  0efb 64046406           	+CLR32 d1
  1386                          @l:
  1387  0eff 20cf0e             	jsr getkey
  1388  0f02 c90d00             	cmp #13
  1389  0f05 f042               	beq @cr
  1390  0f07 c90800             	cmp #8
  1391  0f0a f026               	beq @bs
  1392  0f0c c91a00             	cmp #BRKKEY
  1393  0f0f f05a               	beq @brk
  1394  0f11 c92000             	cmp #' '
  1395  0f14 90e9               	bcc @l
  1396  0f16 a504               	lda d1
  1397  0f18 c9fa00             	cmp #250
  1398  0f1b b0e2               	bcs @l
  1399  0f1d e220               	+A8
  1400  0f1f a500               	lda d0
  1401  0f21 8720               	sta [a0]
  1402  0f23 c220               	+A16
  1403  0f25 e620d002e622       	+INC32 a0
  1404  0f2b e604               	inc d1
  1405  0f2d 20360d             	jsr putc
  1406  0f30 80cd               	bra @l
  1407                          @bs:
  1408  0f32 a504               	lda d1
  1409  0f34 f0c9               	beq @l
  1410  0f36 c604               	dec d1
  1411  0f38 a520d002c622c620   	+DEC32 a0
  1412  0f40 20f00d             	jsr pstr
  1413  0f43 08200800           	!by 8,' ',8,0
  1414  0f47 80b6               	bra @l
  1415                          @cr:
  1416  0f49 e220               	+A8
  1417  0f4b a900               	lda #0
  1418  0f4d 8720               	sta [a0]
  1419  0f4f c220               	+A16
  1420  0f51 20d30d             	jsr crlf
  1421  0f54 18a5386900028520...	+LEAD D_INBUF, a0
  1422  0f63 64006402           	+CLR32 d0
  1423  0f67 a90000             	lda #0				; Z set, N clear
  1424  0f6a 60                 	rts
  1425                          @brk:
  1426  0f6b 20f00d             	jsr pstr
  1427  0f6e 5e5a0d00           	!tx "^Z",13,0
  1428  0f72 a9ffff             	lda #$ffff
  1429  0f75 8500               	sta d0
  1430  0f77 8502               	sta d0+2			; N set
  1431  0f79 60                 	rts
  1432                          
  1433                          ; ---------------------------------------------------------------- text scanning
  1434                          
  1435                          ; skip spaces at A5 (A = the next character)
  1436                          skipsp:
  1437  0f7a a73429ff00         	+GETC a5
  1438  0f7f c92000             	cmp #' '
  1439  0f82 d008               	bne +
  1440  0f84 e634d002e636       	+INC32 a5
  1441  0f8a 80ee               	bra skipsp
  1442  0f8c 60                 +	rts
  1443                          
  1444                          ; skip spaces at A5, then D0 = the next character (not taken). Z set at the end of the line
  1445                          peek:
  1446  0f8d 207a0f             	jsr skipsp
  1447  0f90 c9ac00             	cmp #TK_APOS			; a ' comment counts as the end of the line (D0 = 0),
  1448  0f93 d003               	bne cr_setd0			; so it can follow any statement
  1449  0f95 a90000             	lda #0
  1450                          cr_setd0:
  1451  0f98 8500               	sta d0
  1452  0f9a 6402               	stz d0+2
  1453  0f9c aa                 	tax				; Z set if it's 0
  1454  0f9d 60                 	rts
  1455                          
  1456                          ; the next character must be D0, take it
  1457                          expect:
  1458  0f9e a500               	lda d0
  1459  0fa0 48                 	pha
  1460  0fa1 208d0f             	jsr peek
  1461  0fa4 68                 	pla
  1462  0fa5 4500               	eor d0
  1463  0fa7 29ff00             	and #$ff
  1464  0faa d007               	bne +
  1465  0fac e634d002e636       	+INC32 a5
  1466  0fb2 60                 	rts
  1467  0fb3 a900004c681c       +	+ERROR E_SN
  1468                          
  1469                          ; is D0.B a letter? carry clear if so
  1470                          isalpha:
  1471  0fb9 a500               	lda d0
  1472  0fbb 29ff00             	and #$ff
  1473                          ; the same for A (keeps A, X, Y)
  1474                          cr_isal:
  1475  0fbe c94100             	cmp #'A'
  1476  0fc1 900e               	bcc cr_no
  1477  0fc3 c95b00             	cmp #'Z'+1
  1478  0fc6 9008               	bcc +
  1479  0fc8 c96100             	cmp #'a'
  1480  0fcb 9004               	bcc cr_no
  1481  0fcd c97b00             	cmp #'z'+1			; carry clear if below
  1482  0fd0 60                 +	rts
  1483                          cr_no:
  1484  0fd1 38                 	sec
  1485  0fd2 60                 	rts
  1486                          
  1487                          ; is D0.B a digit? carry clear if so
  1488                          isdigit:
  1489  0fd3 a500               	lda d0
  1490  0fd5 29ff00             	and #$ff
  1491                          ; the same for A (keeps A, X, Y)
  1492                          cr_isdg:
  1493  0fd8 c93000             	cmp #'0'
  1494  0fdb 90f4               	bcc cr_no
  1495  0fdd c93a00             	cmp #'9'+1			; carry clear if below
  1496  0fe0 60                 	rts
  1497                          
  1498                          ; is D0.B the start of a jump target (a digit or the * of a label)? carry clear if so
  1499                          isjump:
  1500  0fe1 a500               	lda d0
  1501  0fe3 29ff00             	and #$ff
  1502  0fe6 c92a00             	cmp #'*'
  1503  0fe9 d0ed               	bne cr_isdg
  1504  0feb 18                 	clc
  1505  0fec 60                 	rts
  1506                          
  1507                          ; can D0.B be in a label (letters, digits, _)? carry clear if so
  1508                          islabel:
  1509  0fed a500               	lda d0
  1510  0fef 29ff00             	and #$ff
  1511                          ; the same for A (keeps A, X, Y)
  1512                          cr_islab:
  1513  0ff2 c95f00             	cmp #'_'
  1514  0ff5 f005               	beq +
  1515  0ff7 20be0f             	jsr cr_isal
  1516  0ffa b0dc               	bcs cr_isdg
  1517  0ffc 18                 +	clc
  1518  0ffd 60                 	rts
  1519                          
  1520                          ; A0 at a statement: move it to the ':' or the zero that ends it (keeps D1-D7/A1-A4)
  1521                          skipstmt:
  1522                          @l:
  1523  0ffe a72029ff00         	+GETC a0
  1524  1003 f036               	beq @e
  1525  1005 c93a00             	cmp #':'
  1526  1008 f031               	beq @e
  1527  100a c92200             	cmp #34
  1528  100d d01a               	bne @t
  1529  100f e620d002e622       	+INC32 a0
  1530                          @q:
  1531  1015 a72029ff00         	+GETC a0
  1532  101a f01f               	beq @e
  1533  101c e620d002e622       	+INC32 a0
  1534  1022 c92200             	cmp #34
  1535  1025 d0ee               	bne @q
  1536  1027 80d5               	bra @l
  1537                          @t:
  1538  1029 c98e00             	cmp #TK_REM
  1539  102c f012               	beq skipeol
  1540  102e c9ac00             	cmp #TK_APOS
  1541  1031 f00d               	beq skipeol
  1542  1033 e620d002e622       	+INC32 a0
  1543  1039 80c3               	bra @l
  1544                          @e:
  1545  103b 8500               	sta d0
  1546  103d 6402               	stz d0+2
  1547  103f 60                 	rts
  1548                          
  1549                          ; A0 to the zero at the end of the line
  1550                          skipeol:
  1551  1040 a72029ff00         	+GETC a0
  1552  1045 f008               	beq +
  1553  1047 e620d002e622       	+INC32 a0
  1554  104d 80f1               	bra skipeol
  1555  104f 60                 +	rts
  1556                          
  1557                          ; A0 at the ':' or zero after a statement in line A1: go to the start of the next statement
  1558                          ; (into the next line if need be). N set (D0 = -1) at the end of the program
  1559                          nextstmt:
  1560  1050 a72029ff00         	+GETC a0
  1561  1055 f008               	beq @nl
  1562  1057 e620d002e622       	+INC32 a0
  1563  105d 801e               	bra @ok
  1564                          @nl:
  1565  105f a724               	lda [a1]
  1566  1061 18                 	clc
  1567  1062 6524               	adc a1
  1568  1064 8524               	sta a1
  1569  1066 9002               	bcc +
  1570  1068 e626               	inc a1+2
  1571  106a a724               +	lda [a1]
  1572  106c f017               	beq @end
  1573  106e 18                 	clc
  1574  106f a524               	lda a1
  1575  1071 690600             	adc #LH
  1576  1074 8520               	sta a0
  1577  1076 a526               	lda a1+2
  1578  1078 690000             	adc #0
  1579  107b 8522               	sta a0+2
  1580                          @ok:
  1581  107d 64006402           	+CLR32 d0
  1582  1081 a90000             	lda #0
  1583  1084 60                 	rts
  1584                          @end:
  1585  1085 a9ffff             	lda #$ffff
  1586  1088 8500               	sta d0
  1587  108a 8502               	sta d0+2
  1588  108c 60                 	rts
  1589                          
  1590                          ; skip spaces at A0, D0 = the next byte (Z set if it's 0)
  1591                          peeka0:
  1592  108d a72029ff00         	+GETC a0
  1593  1092 c92000             	cmp #' '
  1594  1095 d008               	bne +
  1595  1097 e620d002e622       	+INC32 a0
  1596  109d 80ee               	bra peeka0
  1597  109f 4c980f             +	jmp cr_setd0

; ******** Source: b816.a
    23                          	; entry, command loop, program lines, console, text scanning

; ******** Source: b816tok.a
     1                          ; IML BASIC 65816: module tok (see docs/basic816.md)
     2                          	!al
     3                          	!rl
     4                          
     5                          ; ---------------------------------------------------------------- tokenizer
     6                          
     7                          ; crunch helpers (A, X, Y scratch; they keep the pseudo registers but d0)
     8                          tk_get5:				; A = d0 = the byte at A5 (taken), Z set if 0
     9  10a2 a734               	lda [a5]
    10  10a4 e634d002e636       	+INC32 a5
    11  10aa 29ff00             	and #$00ff
    12  10ad 8500               	sta d0
    13  10af 60                 	rts
    14                          tk_peek5:				; A = d0 = the byte at A5 (not taken), Z set if 0
    15  10b0 a734               	lda [a5]
    16  10b2 29ff00             	and #$00ff
    17  10b5 8500               	sta d0
    18  10b7 60                 	rts
    19                          tk_put:					; the byte at A1 = A, A1 + 1. keeps A
    20  10b8 e220               	+A8
    21  10ba 8724               	sta [a1]
    22  10bc c220               	+A16
    23  10be e624d002e626       	+INC32 a1
    24  10c4 60                 	rts
    25                          tk_g1:					; A = the byte at A1 (taken), Z set if 0
    26  10c5 a724               	lda [a1]
    27  10c7 e624d002e626       	+INC32 a1
    28  10cd 29ff00             	and #$00ff
    29  10d0 60                 	rts
    30                          tk_chk:					; Line too long unless A1 - A3 < MAXLINE
    31  10d1 a524               	lda a1
    32  10d3 38                 	sec
    33  10d4 e52c               	sbc a3
    34  10d6 c9f401             	cmp #MAXLINE
    35  10d9 b001               	bcs +
    36  10db 60                 	rts
    37  10dc a914004c681c       +	+ERROR E_LL
    38                          tk_wput:				; D_WORD(A6) + D2 = A (a byte), D2 + 1
    39  10e2 48                 	pha
    40  10e3 a508               	lda d2
    41  10e5 18                 	clc
    42  10e6 698001             	adc #D_WORD
    43  10e9 a8                 	tay
    44  10ea 68                 	pla
    45  10eb e220               	+A8
    46  10ed 9738               	sta [a6],y
    47  10ef c220               	+A16
    48  10f1 e608               	inc d2
    49  10f3 60                 	rts
    50                          
    51                          ; crunch the text at A5 into tokens at A1. Keywords are whole words, so they have to be
    52                          ; separated from names (FOR I=1 TO 10, not FORI=1TO10). Letters outside strings, REM and
    53                          ; DATA are made upper case. Returns A1 after the final zero
    54                          crunch:
    55  10f4 a524852ca526852e   	+MOV32 a1,a3			; start, for the length check
    56                          @l:
    57  10fc 20d110             	jsr tk_chk
    58  10ff 20a210             	jsr tk_get5
    59  1102 d003               	bne +
    60  1104 82d901             	brl @end
    61  1107 c92200             +	cmp #'"'
    62  110a f02f               	beq @str
    63  110c c93f00             	cmp #'?'
    64  110f f019               	beq @print
    65  1111 c92700             	cmp #$27
    66  1114 f01c               	beq @apos
    67  1116 c92a00             	cmp #'*'
    68  1119 f035               	beq @star
    69  111b 20b90f             	jsr isalpha
    70  111e b003               	bcs +
    71  1120 829100             	brl @word
    72  1123 a500               +	lda d0
    73  1125 20b810             	jsr tk_put
    74  1128 80d2               	bra @l
    75                          @print:
    76  112a a99200             	lda #TK_PRINT
    77  112d 20b810             	jsr tk_put
    78  1130 80ca               	bra @l
    79                          @apos:
    80  1132 a9ac00             	lda #TK_APOS
    81  1135 20b810             	jsr tk_put
    82  1138 826101             	brl @raw
    83                          @str:
    84  113b 20b810             	jsr tk_put
    85                          @sl:
    86  113e 20a210             	jsr tk_get5
    87  1141 d003               	bne +
    88  1143 829a01             	brl @end
    89  1146 20b810             +	jsr tk_put
    90  1149 c92200             	cmp #'"'
    91  114c d0f0               	bne @sl
    92  114e 80ac               	bra @l
    93                          @star:
    94                          	; *name is a label at the start of a statement or after GOTO, GOSUB, THEN, ELSE,
    95                          	; RESTORE, RUN, RESUME or a comma (ON ... GOTO); anywhere else * multiplies
    96  1150 20b810             	jsr tk_put
    97  1153 20b010             	jsr tk_peek5
    98  1156 20b90f             	jsr isalpha
    99  1159 b0a1               	bcs @l
   100  115b a524               	lda a1
   101  115d 18                 	clc				; Y = the offset of the * from the start, minus 1
   102  115e e52c               	sbc a3
   103  1160 a8                 	tay
   104                          @sb:
   105  1161 c00000             	cpy #0
   106  1164 f020               	beq @lab			; the start of the line
   107  1166 88                 	dey
   108  1167 b72c               	lda [a3],y
   109  1169 29ff00             	and #$00ff
   110  116c c92000             	cmp #' '
   111  116f f0f0               	beq @sb
   112  1171 8540               	sta t0
   113  1173 a20800             	ldx #@aftere-@after-1
   114  1176 bdab11             -	lda @after,x
   115  1179 29ff00             	and #$00ff
   116  117c c540               	cmp t0
   117  117e f006               	beq @lab
   118  1180 ca                 	dex
   119  1181 10f3               	bpl -
   120  1183 8276ff             	brl @l
   121                          @lab:
   122  1186 20b010             	jsr tk_peek5
   123  1189 20ed0f             	jsr islabel
   124  118c 9003               	bcc +
   125  118e 826bff             	brl @l
   126  1191 e634d002e636       +	+INC32 a5
   127  1197 a500               	lda d0
   128  1199 c96100             	cmp #'a'
   129  119c 9008               	bcc @lu
   130  119e c97b00             	cmp #'z'+1
   131  11a1 b003               	bcs @lu
   132  11a3 29df00             	and #$00df
   133                          @lu:
   134  11a6 20b810             	jsr tk_put
   135  11a9 80db               	bra @lab
   136                          @after:
   137  11ab 3a2c888cc1a28b89...	!byte ':',',',TK_GOTO,TK_GOSUB,TK_THEN,TK_ELSE,TK_RESTORE,TK_RUN,TK_RESUME
   138                          @aftere:
   139                          @word:
   140                          	; a name or a keyword: letters and digits, then maybe $ % &
   141  11b4 6408               	stz d2				; length
   142  11b6 a534d002c636c634   	+DEC32 a5
   143                          @wl:
   144  11be 20b010             	jsr tk_peek5
   145  11c1 20b90f             	jsr isalpha
   146  11c4 9005               	bcc @wc
   147  11c6 20d30f             	jsr isdigit
   148  11c9 b01c               	bcs @wsfx
   149                          @wc:
   150  11cb a500               	lda d0
   151  11cd c96100             	cmp #'a'
   152  11d0 9003               	bcc @wu
   153  11d2 e92000             	sbc #$20
   154                          @wu:
   155  11d5 e634d002e636       	+INC32 a5
   156  11db a608               	ldx d2
   157  11dd e02800             	cpx #40
   158  11e0 b0dc               	bcs @wl				; much too long to be anything; the name check catches it
   159  11e2 20e210             	jsr tk_wput
   160  11e5 80d7               	bra @wl
   161                          @wsfx:
   162  11e7 a500               	lda d0
   163  11e9 c92400             	cmp #'$'
   164  11ec f01c               	beq @ws
   165  11ee c92500             	cmp #'%'
   166  11f1 f017               	beq @ws
   167  11f3 c92600             	cmp #'&'
   168  11f6 d01d               	bne @we
   169  11f8 a00100             	ldy #1
   170  11fb b734               	lda [a5],y
   171  11fd 29ff00             	and #$00ff
   172  1200 c94800             	cmp #'H'			; A&H.. would be odd; &H after a name is not a suffix
   173  1203 f010               	beq @we
   174  1205 c96800             	cmp #'h'
   175  1208 f00b               	beq @we
   176                          @ws:
   177  120a e634d002e636       	+INC32 a5
   178  1210 a500               	lda d0
   179  1212 20e210             	jsr tk_wput
   180                          @we:
   181  1215 a90000             	lda #0
   182  1218 20e210             	jsr tk_wput
   183  121b 20f012             	jsr findkw
   184  121e a500               	lda d0
   185  1220 d03f               	bne @kw
   186                          	; FNname / PROCname: the FN or PROC keyword, then the name
   187  1222 a08001             	ldy #D_WORD
   188  1225 b738               	lda [a6],y
   189  1227 c9464e             	cmp #'F'+'N'*256
   190  122a d013               	bne @pr
   191  122c a08201             	ldy #D_WORD+2
   192  122f 20e612             	jsr tk_isal
   193  1232 b050               	bcs @name
   194  1234 a9cc00             	lda #TK_FN
   195  1237 20b810             	jsr tk_put
   196  123a a98201             	lda #D_WORD+2
   197  123d 8048               	bra @nl0
   198                          @pr:
   199  123f c95052             	cmp #'P'+'R'*256
   200  1242 d040               	bne @name
   201  1244 a08201             	ldy #D_WORD+2
   202  1247 b738               	lda [a6],y
   203  1249 c94f43             	cmp #'O'+'C'*256
   204  124c d036               	bne @name
   205  124e a08401             	ldy #D_WORD+4
   206  1251 20e612             	jsr tk_isal
   207  1254 b02e               	bcs @name
   208  1256 a9c000             	lda #TK_PROC
   209  1259 20b810             	jsr tk_put
   210  125c a98401             	lda #D_WORD+4
   211  125f 8026               	bra @nl0
   212                          @kw:
   213  1261 c900ff             	cmp #TK_EXT*256
   214  1264 900e               	bcc @k1
   215  1266 48                 	pha
   216  1267 a9ff00             	lda #TK_EXT			; a two byte token
   217  126a 20b810             	jsr tk_put
   218  126d 68                 	pla
   219  126e 20b810             	jsr tk_put
   220  1271 8288fe             	brl @l
   221                          @k1:
   222  1274 20b810             	jsr tk_put
   223  1277 c98e00             	cmp #TK_REM
   224  127a f020               	beq @raw
   225  127c c98300             	cmp #TK_DATA
   226  127f f028               	beq @data
   227  1281 8278fe             	brl @l
   228                          @name:
   229  1284 a98001             	lda #D_WORD
   230                          @nl0:
   231  1287 8508               	sta d2
   232                          @nl:
   233  1289 a408               	ldy d2
   234  128b b738               	lda [a6],y
   235  128d 29ff00             	and #$00ff
   236  1290 d003               	bne +
   237  1292 8267fe             	brl @l
   238  1295 20b810             +	jsr tk_put
   239  1298 e608               	inc d2
   240  129a 80ed               	bra @nl
   241                          @raw:
   242                          	; the rest of the line as it is
   243  129c 20d110             	jsr tk_chk
   244  129f 20a210             	jsr tk_get5
   245  12a2 f03c               	beq @end
   246  12a4 20b810             	jsr tk_put
   247  12a7 80f3               	bra @raw
   248                          @data:
   249                          	; as it is, up to a ':' outside quotes
   250  12a9 6404               	stz d1				; in quotes
   251                          @dl:
   252  12ab 20d110             	jsr tk_chk
   253  12ae 20b010             	jsr tk_peek5
   254  12b1 f027               	beq @end0
   255  12b3 c92200             	cmp #'"'
   256  12b6 d007               	bne @dq
   257  12b8 a504               	lda d1
   258  12ba 49ff00             	eor #$00ff
   259  12bd 8504               	sta d1
   260                          @dq:
   261  12bf a504               	lda d1
   262  12c1 d00a               	bne @dc
   263  12c3 a500               	lda d0
   264  12c5 c93a00             	cmp #':'
   265  12c8 d003               	bne @dc
   266  12ca 822ffe             	brl @l
   267                          @dc:
   268  12cd e634d002e636       	+INC32 a5
   269  12d3 a500               	lda d0
   270  12d5 20b810             	jsr tk_put
   271  12d8 80d1               	bra @dl
   272                          @end0:
   273  12da e634d002e636       	+INC32 a5
   274                          @end:
   275  12e0 a90000             	lda #0
   276  12e3 4cb810             	jmp tk_put
   277                          
   278                          ; is the byte at D_WORD+Y(A6) a letter? carry clear if so (d0 = it)
   279                          tk_isal:
   280  12e6 b738               	lda [a6],y
   281  12e8 29ff00             	and #$00ff
   282  12eb 8500               	sta d0
   283  12ed 4cb90f             	jmp isalpha
   284                          
   285                          ; look up the word at D_WORD. D0 = its token, or 0. keeps the pseudo registers but d0
   286                          findkw:
   287  12f0 a26b14             	ldx #kwtab
   288  12f3 a98000             	lda #$80
   289  12f6 200513             	jsr tk_find
   290  12f9 d009               	bne @r
   291  12fb a27c13             	ldx #kwtab2
   292  12fe a901ff             	lda #TK_EXT*256+1		; two byte tokens
   293  1301 200513             	jsr tk_find
   294                          @r:
   295  1304 60                 	rts
   296                          
   297                          ; look in table X (numbered from A): D0 = the token, Z clear if found
   298                          tk_find:
   299  1305 8540               	sta t0
   300                          @l:
   301  1307 bd0000             	lda+2 0,x
   302  130a 29ff00             	and #$00ff
   303  130d f02a               	beq @no				; end of the table
   304  130f a08001             	ldy #D_WORD
   305  1312 e220               	+A8
   306                          @c:
   307  1314 bd0000             	lda+2 0,x
   308  1317 d738               	cmp [a6],y
   309  1319 d00f               	bne @skip
   310  131b e8                 	inx
   311  131c c8                 	iny
   312  131d c900               	cmp #0
   313  131f d0f3               	bne @c
   314  1321 c220               	+A16
   315  1323 a540               	lda t0
   316  1325 8500               	sta d0
   317  1327 6402               	stz d0+2
   318  1329 60                 	rts
   319                          @skip:
   320  132a c220               	+A16
   321                          @s:
   322  132c bd0000             	lda+2 0,x
   323  132f e8                 	inx
   324  1330 29ff00             	and #$00ff
   325  1333 d0f7               	bne @s
   326  1335 e640               	inc t0
   327  1337 80ce               	bra @l
   328                          @no:
   329  1339 6400               	stz d0
   330  133b 6402               	stz d0+2
   331  133d a90000             	lda #0
   332  1340 60                 	rts
   333                          
   334                          ; X = the address of string A (0 = the first) of the zero separated table X. uses A, Y
   335                          tk_nth:
   336  1341 a8                 	tay
   337  1342 f00c               	beq @r
   338                          @s:
   339  1344 bd0000             	lda+2 0,x
   340  1347 e8                 	inx
   341  1348 29ff00             	and #$00ff
   342  134b d0f7               	bne @s
   343  134d 88                 	dey
   344  134e d0f4               	bne @s
   345                          @r:
   346  1350 60                 	rts
   347                          
   348                          ; print keyword D0 (a token). keeps the pseudo registers
   349                          putkw:
   350  1351 a500               	lda d0
   351  1353 297f00             	and #$007f
   352  1356 a26b14             	ldx #kwtab
   353  1359 8009               	bra tk_putn
   354                          
   355                          ; print two byte keyword D0 (the TX_ number). keeps the pseudo registers
   356                          putkwx:
   357  135b a500               	lda d0
   358  135d 291f00             	and #$001f
   359  1360 3a                 	dec
   360  1361 a27c13             	ldx #kwtab2
   361                          ; print string A of table X (code bank). keeps the pseudo registers
   362                          tk_putn:
   363  1364 204113             	jsr tk_nth
   364  1367 d422d420           	+PUSH32 a0
   365  136b 8620               	stx a0
   366  136d a91d00             	lda #CB>>16
   367  1370 8522               	sta a0+2
   368  1372 201f0e             	jsr puts
   369  1375 688520688522       	+POP32 a0
   370  137b 60                 	rts
   371                          
   372                          ; the keywords with two byte tokens ($ff, then 1, 2, ...)
   373                          kwtab2:
   374  137c 54494d4547455400...	!tx "TIMEGET",0,"TIME$",0,"TIMEYEAR",0,"TIMEMONTH",0,"TIMEDOM",0,"TIMEDOW",0
   375  13ad 54494d45484f5552...	!tx "TIMEHOUR",0,"TIMEMINUTE",0,"TIMESECOND",0,"TIMEMS",0,"TIMEEPOCH",0
   376  13dd 48454c5000504143...	!tx "HELP",0,"PACK",0,"UNPACK",0,"GRADRECTANGLE",0,"GRADCIRCLE",0,"DITHER",0,"DRAWTEXT",0,"TEXTWIDTH",0,"MLIST",0,"INGEST",0
   377  142e 4f50454e00434c4f...	!tx "OPEN",0,"CLOSE",0,"WRITE",0,"KILL",0,"NAME",0,"PREFIX",0,"CATALOG",0,"FILER",0
   378  145e 4d4b44495200524d...	!tx "MKDIR",0,"RMDIR",0
   379  146a 00                 	!byte 0
   380                          
   381                          ; the keywords in token order (from $80). A word is a keyword only if it matches exactly
   382                          kwtab:
   383  146b 454e4400464f5200...	!tx "END",0,"FOR",0,"NEXT",0,"DATA",0,"INPUT",0,"DIM",0,"READ",0,"LET",0
   384  1490 474f544f0052554e...	!tx "GOTO",0,"RUN",0,"IF",0,"RESTORE",0,"GOSUB",0,"RETURN",0,"REM",0,"STOP",0
   385  14ba 4f4e00504f4b4500...	!tx "ON",0,"POKE",0,"PRINT",0,"CONT",0,"LIST",0,"CLEAR",0,"NEW",0,"CLS",0
   386  14e0 4c4f434154450043...	!tx "LOCATE",0,"COLOR",0,"WHILE",0,"WEND",0,"REPEAT",0,"UNTIL",0,"SWITCH",0,"CASE",0
   387  1511 44454641554c5400...	!tx "DEFAULT",0,"ENDSWITCH",0,"ELSE",0,"ENDIF",0,"CALL",0,"MONITOR",0,"BYE",0,"DELETE",0
   388  1546 52414e444f4d495a...	!tx "RANDOMIZE",0,"TRON",0,"TROFF",0,"LINE",0,"'",0,"LOMEM",0,"HIMEM",0
   389  156e 4752005445585400...	!tx "GR",0,"TEXT",0,"GRCLS",0,"PLOT",0,"GRCOLOR",0,"RECTANGLE",0,"CIRCLE",0
   390  159a 46494c4c52454354...	!tx "FILLRECTANGLE",0,"FILLCIRCLE",0
   391  15b3 4445460053574150...	!tx "DEF",0,"SWAP",0,"RENUM",0,"RESUME",0,"ERROR",0,"ELSEIF",0,"LABELS",0,"ARRAYS",0,"PROC",0
   392                          	; $c1
   393  15e9 5448454e00544f00...	!tx "THEN",0,"TO",0,"STEP",0,"AND",0,"OR",0,"XOR",0,"NOT",0,"MOD",0,"TAB",0,"SPC",0
   394  1611 5553494e4700464e...	!tx "USING",0,"FN",0
   395                          	; $cd: functions
   396  161a 53474e00494e5400...	!tx "SGN",0,"INT",0,"FIX",0,"ABS",0,"SQR",0,"RND",0,"LOG",0,"LN",0
   397  1639 4c4f473130004558...	!tx "LOG10",0,"EXP",0,"SIN",0,"COS",0,"TAN",0,"ATN",0,"ASN",0,"ACS",0
   398  165b 504900524f4f5400...	!tx "PI",0,"ROOT",0,"PEEK",0,"FRE",0,"LEN",0,"ASC",0,"VAL",0,"CHR$",0
   399  167d 53545224004c4546...	!tx "STR$",0,"LEFT$",0,"RIGHT$",0,"MID$",0,"HEX$",0,"DEC",0,"INSTR",0
   400  16a3 535452494e472400...	!tx "STRING$",0,"SPACE$",0,"UCASE$",0,"LCASE$",0,"INKEY$",0,"POS",0,"CINT",0
   401  16d0 4552520045524c00...	!tx "ERR",0,"ERL",0,"RNDBYTE",0,"IRND",0,"EOF",0,"LOF",0,"SAVE",0,"LOAD",0
   402  16f7 00                 	!byte 0
   403                          
   404                          ; ---------------------------------------------------------------- LIST, DELETE
   405                          
   406                          ; parse a line range at A5: [n][-[m]] -> D6 = from, D7 = to. D5 = 1 if anything was given
   407                          range:
   408  16f8 6418641a           	+CLR32 d6
   409  16fc a9feff851ca9ffff...	+LDI32 DIRECT-1,d7
   410  1706 64146416           	+CLR32 d5
   411  170a 208d0f             	jsr peek
   412  170d 20d30f             	jsr isdigit
   413  1710 b01b               	bcs @dash
   414  1712 205b05             	jsr linenum
   415  1715 a5008518a502851a   	+MOV32 d0,d6
   416  171d a500851ca502851e   	+MOV32 d0,d7
   417  1725 a90100             	lda #1
   418  1728 8514               	sta d5
   419  172a 208d0f             	jsr peek
   420                          @dash:
   421  172d a500               	lda d0
   422  172f 29ff00             	and #$00ff
   423  1732 c92d00             	cmp #'-'
   424  1735 d028               	bne @r
   425  1737 e634d002e636       	+INC32 a5
   426  173d a90100             	lda #1
   427  1740 8514               	sta d5
   428  1742 a9feff851ca9ffff...	+LDI32 DIRECT-1,d7
   429  174c 208d0f             	jsr peek
   430  174f 20d30f             	jsr isdigit
   431  1752 b00b               	bcs @r
   432  1754 205b05             	jsr linenum
   433  1757 a500851ca502851e   	+MOV32 d0,d7
   434                          @r:
   435  175f 60                 	rts
   436                          
   437                          ; d0:d1 = 0:the number of line A0. Z set if it's DIRECT (a direct command)
   438                          tk_lnum:
   439  1760 6400               	stz d0
   440  1762 6402               	stz d0+2
   441  1764 a00200             	ldy #LNUM
   442  1767 b720               	lda [a0],y
   443  1769 8504               	sta d1
   444  176b c8                 	iny
   445  176c c8                 	iny
   446  176d b720               	lda [a0],y
   447  176f 8506               	sta d1+2
   448  1771 2504               	and d1
   449  1773 c9ffff             	cmp #$ffff
   450  1776 60                 	rts
   451                          
   452                          ; A0 = the next line (A0 + its length). A = the next line's length, Z set if it's the end
   453                          tk_nxl:
   454  1777 18                 	clc
   455  1778 a720               	lda [a0]
   456  177a 6520               	adc a0
   457  177c 8520               	sta a0
   458  177e a522               	lda a0+2
   459  1780 690000             	adc #0
   460  1783 8522               	sta a0+2
   461  1785 a720               	lda [a0]
   462  1787 60                 	rts
   463                          
   464                          st_list:
   465  1788 20f816             	jsr range
   466  178b a5188500a51a8502   	+MOV32 d6,d0
   467  1793 20e40a             	jsr findline
   468  1796 20de9c             	jsr pgstart
   469                          @l:
   470  1799 a720               	lda [a0]
   471  179b f054               	beq @done
   472  179d 206017             	jsr tk_lnum
   473  17a0 a51ec506d004a51c...	+CMP32 d1,d7			; past the end of the range?
   474  17aa 9045               	bcc @done
   475  17ac 20c518             	jsr listline
   476  17af 20f417             	jsr linelen			; the rows it took (a long line wraps)
   477  17b2 a25000             	ldx #80
   478  17b5 af20fc1b           	lda IO_VIDMODE
   479  17b9 29ff00             	and #$00ff
   480  17bc c90900             	cmp #9
   481  17bf f003               	beq +
   482  17c1 a22800             	ldx #40
   483  17c4 8640               +	stx t0
   484  17c6 a20100             	ldx #1
   485  17c9 a500               	lda d0
   486  17cb c540               -	cmp t0
   487  17cd 9005               	bcc +
   488  17cf e540               	sbc t0
   489  17d1 e8                 	inx
   490  17d2 80f7               	bra -
   491  17d4 8600               +	stx d0
   492  17d6 6402               	stz d0+2
   493  17d8 d422d420           	+PUSH32 a0
   494  17dc 20d39d             	jsr pgrows			; a full screen: wait for space
   495  17df 688520688522       	+POP32 a0
   496  17e5 a500               	lda d0				; (-1: stop)
   497  17e7 3008               	bmi @done
   498  17e9 207717             	jsr tk_nxl
   499  17ec 204919             	jsr brkkey
   500  17ef f0a8               	beq @l
   501                          @done:
   502  17f1 4c3704             	jmp ready
   503                          
   504                          ; how many characters LIST prints for line A0 -> D0. keeps everything else
   505                          linelen:
   506  17f4 d406d404           	+PUSH32 d1
   507  17f8 d40ad408           	+PUSH32 d2
   508  17fc d40ed40c           	+PUSH32 d3
   509  1800 d422d420           	+PUSH32 a0
   510  1804 d42ad428           	+PUSH32 a2
   511  1808 a5208528a522852a   	+MOV32 a0,a2
   512  1810 206017             	jsr tk_lnum
   513  1813 20ee76             	jsr itoa			; the number
   514  1816 a90100             	lda #1				; and the space after it
   515  1819 850c               	sta d3
   516  181b a00000             	ldy #0
   517                          @n:
   518  181e b720               	lda [a0],y
   519  1820 29ff00             	and #$00ff
   520  1823 f005               	beq @t
   521  1825 e60c               	inc d3
   522  1827 c8                 	iny
   523  1828 80f4               	bra @n
   524                          @t:
   525  182a a90600             	lda #LH
   526  182d 8544               	sta t1
   527  182f 6408               	stz d2				; in quotes
   528  1831 6404               	stz d1				; the last keyword
   529                          @l:
   530  1833 a444               	ldy t1
   531  1835 b728               	lda [a2],y
   532  1837 29ff00             	and #$00ff
   533  183a f064               	beq @e
   534  183c e644               	inc t1
   535  183e c92200             	cmp #'"'
   536  1841 d009               	bne @q
   537  1843 48                 	pha
   538  1844 a508               	lda d2
   539  1846 49ff00             	eor #$00ff
   540  1849 8508               	sta d2
   541  184b 68                 	pla
   542                          @q:
   543  184c a608               	ldx d2
   544  184e d04c               	bne @one
   545  1850 c98000             	cmp #$80
   546  1853 9047               	bcc @one
   547  1855 c9ff00             	cmp #TK_EXT
   548  1858 d00f               	bne @kw
   549  185a a444               	ldy t1
   550  185c b728               	lda [a2],y
   551  185e e644               	inc t1
   552  1860 291f00             	and #$001f
   553  1863 3a                 	dec
   554  1864 a27c13             	ldx #kwtab2
   555  1867 8008               	bra @kn
   556                          @kw:
   557  1869 8504               	sta d1
   558  186b 297f00             	and #$007f
   559  186e a26b14             	ldx #kwtab
   560                          @kn:
   561  1871 204113             	jsr tk_nth
   562                          @kl:
   563  1874 bd0000             	lda+2 0,x
   564  1877 e8                 	inx
   565  1878 29ff00             	and #$00ff
   566  187b f004               	beq @kd
   567  187d e60c               	inc d3
   568  187f 80f3               	bra @kl
   569                          @kd:
   570  1881 a504               	lda d1
   571  1883 c98e00             	cmp #TK_REM
   572  1886 f005               	beq @raw
   573  1888 c9ac00             	cmp #TK_APOS
   574  188b d0a6               	bne @l
   575                          @raw:
   576  188d a444               	ldy t1
   577  188f b728               	lda [a2],y
   578  1891 29ff00             	and #$00ff
   579  1894 f00a               	beq @e
   580  1896 e644               	inc t1
   581  1898 e60c               	inc d3
   582  189a 80f1               	bra @raw
   583                          @one:
   584  189c e60c               	inc d3
   585  189e 8093               	bra @l
   586                          @e:
   587  18a0 a50c               	lda d3
   588  18a2 8500               	sta d0
   589  18a4 6402               	stz d0+2
   590  18a6 68852868852a       	+POP32 a2
   591  18ac 688520688522       	+POP32 a0
   592  18b2 68850c68850e       	+POP32 d3
   593  18b8 68850868850a       	+POP32 d2
   594  18be 688504688506       	+POP32 d1
   595  18c4 60                 	rts
   596                          
   597                          ; print line A0 (number, a space, the text). keeps A0
   598                          listline:
   599  18c5 d422d420           	+PUSH32 a0
   600  18c9 d426d424           	+PUSH32 a1
   601  18cd 18                 	clc
   602  18ce a520               	lda a0
   603  18d0 690600             	adc #LH
   604  18d3 8524               	sta a1
   605  18d5 a522               	lda a0+2
   606  18d7 690000             	adc #0
   607  18da 8526               	sta a1+2
   608  18dc 206017             	jsr tk_lnum
   609  18df 20c90e             	jsr pint
   610  18e2 20d80d             	jsr space
   611  18e5 6404               	stz d1				; in quotes
   612                          @l:
   613  18e7 20c510             	jsr tk_g1
   614  18ea f048               	beq @e
   615  18ec c92200             	cmp #'"'
   616  18ef d009               	bne @t
   617  18f1 48                 	pha
   618  18f2 a504               	lda d1
   619  18f4 49ff00             	eor #$00ff
   620  18f7 8504               	sta d1
   621  18f9 68                 	pla
   622                          @t:
   623  18fa a604               	ldx d1
   624  18fc d027               	bne @c
   625  18fe c98000             	cmp #$80
   626  1901 9022               	bcc @c
   627  1903 c9ff00             	cmp #TK_EXT
   628  1906 d00a               	bne @k
   629  1908 20c510             	jsr tk_g1
   630  190b 8500               	sta d0
   631  190d 205b13             	jsr putkwx
   632  1910 80d5               	bra @l
   633                          @k:
   634  1912 8500               	sta d0
   635  1914 205113             	jsr putkw
   636  1917 a500               	lda d0
   637  1919 c98e00             	cmp #TK_REM
   638  191c f00c               	beq @raw
   639  191e c9ac00             	cmp #TK_APOS
   640  1921 f007               	beq @raw
   641  1923 80c2               	bra @l
   642                          @c:
   643  1925 204419             	jsr tk_putc
   644  1928 80bd               	bra @l
   645                          @raw:
   646  192a 20c510             	jsr tk_g1
   647  192d f005               	beq @e
   648  192f 204419             	jsr tk_putc
   649  1932 80f6               	bra @raw
   650                          @e:
   651  1934 20d30d             	jsr crlf
   652  1937 688524688526       	+POP32 a1
   653  193d 688520688522       	+POP32 a0
   654  1943 60                 	rts
   655                          
   656                          ; print the byte in A (d0 = it)
   657                          tk_putc:
   658  1944 8500               	sta d0
   659  1946 4c360d             	jmp putc
   660                          
   661                          ; Ctrl-Z (the break key) waiting? Z clear (and the key taken) if so
   662                          brkkey:
   663  1949 af00fc1b           	lda IO_KEYQ_SIZE
   664  194d 29ff00             	and #$00ff
   665  1950 f015               	beq @r
   666  1952 e220               	+A8
   667  1954 a91a               	lda #BRKKEY
   668  1956 8f04fc1b           	sta IO_KEYQ_FIND		; anywhere in the queue
   669  195a c220               	+A16
   670  195c 6402               	stz d0+2
   671  195e af05fc1b           	lda IO_KEYQ_FOUND
   672  1962 29ff00             	and #$00ff
   673  1965 8500               	sta d0
   674                          @r:
   675  1967 60                 	rts
   676                          
   677                          st_delete:
   678  1968 20f816             	jsr range
   679  196b a5140516           	+TST32 d5
   680  196f f05d               	beq @sn
   681                          @l:
   682  1971 a5188500a51a8502   	+MOV32 d6,d0
   683  1979 20e40a             	jsr findline
   684  197c a720               	lda [a0]
   685  197e f03c               	beq @done
   686  1980 206017             	jsr tk_lnum
   687  1983 a51ec506d004a51c...	+CMP32 d1,d7
   688  198d 902d               	bcc @done
   689  198f a5048518a506851a   	+MOV32 d1,d6			; delete this one
   690  1997 d41ad418           	+PUSH32 d6
   691  199b d41ed41c           	+PUSH32 d7
   692  199f a504851ca506851e   	+MOV32 d1,d7
   693  19a7 6418641a           	+CLR32 d6
   694  19ab 20170b             	jsr edit_line
   695  19ae 68851c68851e       	+POP32 d7
   696  19b4 68851868851a       	+POP32 d6
   697  19ba 80b5               	bra @l
   698                          @done:
   699  19bc 20b20c             	jsr clear_all
   700  19bf a04000a900009738...	+CLRD32 D_CONTPTR
   701  19cb 4c3704             	jmp ready
   702                          @sn:
   703  19ce a900004c681c       	+ERROR E_SN
   704                          
   705                          ; ---------------------------------------------------------------- running
   706                          
   707                          ; start the statement at A5 (or the ':' or end of line before it)
   708                          newstmt:
   709  19d4 a05407             	ldy #D_STMTSP			; (STACKTOP, or the base of an FN/PROC call)
   710  19d7 b738               	lda [a6],y
   711  19d9 1b                 	tcs
   712  19da 204919             	jsr brkkey			; Ctrl-Z? (even behind keys typed ahead)
   713  19dd f003               	beq @nb
   714  19df 4c0821             	jmp do_break
   715                          @nb:
   716  19e2 a01400b7388500c8...	+LDD32 D_VARBOT,d0		; temporaries start again (below the caller's, in a call)
   717  19ef a05807b7388504c8...	+LDD32 D_TMPBASE,d1
   718  19fc 0504               	ora d1
   719  19fe f014               	beq @tb
   720  1a00 a506c502d004a504...	+CMP32 d0,d1
   721  1a0a b008               	bcs @tb
   722  1a0c a5048500a5068502   	+MOV32 d1,d0
   723                          @tb:
   724  1a14 a02000a5009738c8...	+STD32 d0,D_TMPPTR
   725                          	; low on space and some of the heap is dead: compact it now, while no temporary
   726                          	; string can be pointing into it
   727  1a21 a02400b738c8c817...	+TSTD32 D_GARBAGE
   728  1a2a f023               	beq @s
   729  1a2c a01c00             	ldy #D_STRTOP
   730  1a2f 38                 	sec
   731  1a30 a500               	lda d0
   732  1a32 f738               	sbc [a6],y
   733  1a34 8500               	sta d0
   734  1a36 c8                 	iny
   735  1a37 c8                 	iny
   736  1a38 a502               	lda d0+2
   737  1a3a f738               	sbc [a6],y
   738  1a3c 8502               	sta d0+2
   739  1a3e a502c90200d005a5...	+CMPI32 $22000,d0
   740  1a4a b003               	bcs @s
   741  1a4c 20f37d             	jsr gc
   742                          @s:
   743  1a4f 20a210             	jsr tk_get5
   744  1a52 d003               	bne +
   745  1a54 4cce1b             	jmp nextline
   746  1a57 c92000             +	cmp #' '
   747  1a5a f0f3               	beq @s
   748  1a5c c93a00             	cmp #':'
   749  1a5f f0ee               	beq @s
   750  1a61 a02c00             	ldy #D_STMT
   751  1a64 a534               	lda a5
   752  1a66 38                 	sec
   753  1a67 e90100             	sbc #1
   754  1a6a 9738               	sta [a6],y
   755  1a6c c8                 	iny
   756  1a6d c8                 	iny
   757  1a6e a536               	lda a5+2
   758  1a70 e90000             	sbc #0
   759  1a73 9738               	sta [a6],y
   760  1a75 a500               	lda d0
   761  1a77 c98000             	cmp #$80
   762  1a7a 907d               	bcc ns_let
   763  1a7c c9e800             	cmp #TK_MID
   764  1a7f d005               	bne @nm
   765  1a81 205057             	jsr st_midset
   766  1a84 8056               	bra after_stmt
   767                          @nm:
   768  1a86 c9f900             	cmp #TK_SAVE
   769  1a89 d006               	bne @nl
   770  1a8b 202d96             	jsr st_save
   771  1a8e 824b00             	brl after_stmt
   772                          @nl:
   773  1a91 c9fa00             	cmp #TK_LOAD
   774  1a94 d006               	bne @nk
   775  1a96 20f897             	jsr st_load
   776  1a99 824000             	brl after_stmt
   777                          @nk:
   778  1a9c c9ff00             	cmp #TK_EXT
   779  1a9f d02e               	bne @nx
   780  1aa1 20a210             	jsr tk_get5			; a two byte token: TIMEGET, HELP... are statements
   781  1aa4 c91600             	cmp #TX_OPEN			; the file statements: from a table
   782  1aa7 900f               	bcc @xs
   783  1aa9 c92000             	cmp #TX_RMDIR+1
   784  1aac b045               	bcs ns_sn
   785  1aae e91500             	sbc #TX_OPEN-1			; (carry clear)
   786  1ab1 0a                 	asl
   787  1ab2 aa                 	tax
   788  1ab3 fc488b             	jsr (fsttab,x)
   789  1ab6 8024               	bra after_stmt
   790                          @xs:
   791  1ab8 a20000             	ldx #0
   792                          @xl:
   793  1abb bd221b             	lda tk_xst,x
   794  1abe f033               	beq ns_sn
   795  1ac0 c500               	cmp d0
   796  1ac2 f006               	beq @xf
   797  1ac4 e8                 	inx
   798  1ac5 e8                 	inx
   799  1ac6 e8                 	inx
   800  1ac7 e8                 	inx
   801  1ac8 80f1               	bra @xl
   802                          @xf:
   803  1aca fc241b             	jsr (tk_xst+2,x)
   804  1acd 800d               	bra after_stmt
   805                          @nx:
   806  1acf c9c100             	cmp #TK_LASTST+1
   807  1ad2 b01f               	bcs ns_sn
   808  1ad4 297f00             	and #$007f
   809  1ad7 0a                 	asl
   810  1ad8 aa                 	tax
   811  1ad9 fc4c1b             	jsr (stmttab,x)
   812                          after_stmt:
   813  1adc 208d0f             	jsr peek
   814  1adf f00f               	beq @ns
   815  1ae1 a500               	lda d0
   816  1ae3 29ff00             	and #$00ff
   817  1ae6 c93a00             	cmp #':'
   818  1ae9 f005               	beq @ns
   819  1aeb c9a200             	cmp #TK_ELSE
   820  1aee d003               	bne ns_sn
   821                          @ns:
   822  1af0 4cd419             	jmp newstmt
   823                          ns_sn:
   824  1af3 a900004c681c       	+ERROR E_SN
   825                          ns_let:
   826  1af9 a500               	lda d0
   827  1afb c92a00             	cmp #'*'			; *label: nothing to do
   828  1afe d010               	bne @nl
   829                          @lb:
   830  1b00 20b010             	jsr tk_peek5
   831  1b03 20ed0f             	jsr islabel
   832  1b06 b0d4               	bcs after_stmt
   833  1b08 e634d002e636       	+INC32 a5
   834  1b0e 80f0               	bra @lb
   835                          @nl:
   836  1b10 a534d002c636c634   	+DEC32 a5
   837  1b18 20b90f             	jsr isalpha
   838  1b1b b0d6               	bcs ns_sn
   839  1b1d 20d62d             	jsr st_let
   840  1b20 80ba               	bra after_stmt
   841                          
   842                          ; the two byte statements: TX_ number, routine
   843                          tk_xst:
   844  1b22 0c001f9a0d00cf6a...	!word TX_HELP,st_help,TX_PACK,st_pack,TX_UNPACK,st_unpack
   845  1b2e 0f003c4a1000424a...	!word TX_GRADRECT,st_gradrect,TX_GRADCIRCLE,st_gradcircle,TX_DITHER,st_dither
   846  1b3a 1200eb7114009e66...	!word TX_DRAWTEXT,st_drawtext,TX_MLIST,st_mlist,TX_INGEST,st_ingest
   847  1b46 0100d5820000       	!word TX_TIMEGET,st_timeget,0
   848                          
   849                          stmttab:
   850  1b4c 2f239c2adc2bfa23...	!word st_end,st_for,st_next,st_data,st_input,st_dim,st_read,st_let
   851  1b5c 9e256425db26d232...	!word st_goto,st_run,st_if,st_restore,st_gosub,st_return,st_rem,st_stop
   852  1b6c 4b263f25f62d9a23...	!word st_on,st_poke,st_print,st_cont,st_list,st_clear,st_new,st_cls
   853  1b7c 7524e7246f28ec28...	!word st_locate,st_color,st_while,st_wend,st_repeat,st_until,st_switch,st_case
   854  1b8c 742a6e2884276e28...	!word st_case,st_endsw,st_else,st_endif,st_call,st_monitor,st_monitor,st_delete
   855  1b9c 2b2412241f246d31...	!word st_randomize,st_tron,st_troff,st_line,st_rem,st_lomem,st_himem
   856  1baa 3d425942df426146...	!word st_gr,st_text,st_grcls,st_plot,st_grcolor,st_rect,st_circle,st_fillrect,st_fillcircle
   857  1bbc 7b4f9b56ec5f5059...	!word st_def,st_swap,st_renum,st_resume,st_error,st_elseif,st_labels,st_arrays,st_proc
   858                          
   859                          ; the end of a line: go on to the next one
   860                          nextline:
   861  1bce a02800b7388520c8...	+LDD32 D_CURLIN,a0
   862  1bdb 206017             	jsr tk_lnum
   863  1bde f01f               	beq @direct
   864  1be0 207717             	jsr tk_nxl
   865  1be3 f006               	beq @end
   866  1be5 20021c             	jsr enterline
   867  1be8 4cd419             	jmp newstmt
   868                          @end:
   869  1beb a06007b738c8c817...	+TSTD32 D_CALLFR		; the end of the program in an FN/PROC body
   870  1bf4 f006               	beq @pend
   871  1bf6 a91b004c681c       	+ERROR E_DF
   872                          @pend:
   873  1bfc 20f88d             	jsr closeall			; the program ended: as END
   874                          @direct:
   875  1bff 4c3704             	jmp ready
   876                          
   877                          ; make A0 the current line, A5 its start
   878                          enterline:
   879  1c02 a02800a5209738c8...	+STD32 a0,D_CURLIN
   880  1c0f 18                 	clc
   881  1c10 a520               	lda a0
   882  1c12 690600             	adc #LH
   883  1c15 8534               	sta a5
   884  1c17 a522               	lda a0+2
   885  1c19 690000             	adc #0
   886  1c1c 8536               	sta a5+2
   887  1c1e a05800e220a90097...	+CLRDB D_SLIF
   888  1c29 a05900b73829ff00   	+LDDB D_TRACE
   889  1c31 f01f               	beq @r
   890  1c33 a95b00             	lda #'['
   891  1c36 204419             	jsr tk_putc
   892  1c39 206017             	jsr tk_lnum
   893  1c3c 20c90e             	jsr pint
   894  1c3f a95d00             	lda #']'
   895  1c42 204419             	jsr tk_putc
   896  1c45 a02800b7388520c8...	+LDD32 D_CURLIN,a0
   897                          @r:
   898  1c52 60                 	rts
   899                          
   900                          ; go to line D0
   901                          goline:
   902  1c53 20e40a             	jsr findline
   903  1c56 a5040506           	+TST32 d1
   904  1c5a f006               	beq @us
   905  1c5c 20021c             	jsr enterline
   906  1c5f 4cd419             	jmp newstmt
   907                          @us:
   908  1c62 a902004c681c       	+ERROR E_US
   909                          
   910                          ; ---------------------------------------------------------------- errors and break
   911                          
   912                          ; error A (16 bits)
   913                          error:
   914  1c68 a2ffdf             	ldx #STACKTOP
   915  1c6b 9a                 	txs
   916  1c6c 48                 	pha				; the error
   917  1c6d a06007b738c8c817...	+TSTD32 D_CALLFR		; inside an FN/PROC body: not trapped
   918  1c76 48                 	pha
   919  1c77 202305             	jsr toplevel
   920  1c7a 68                 	pla
   921  1c7b 8508               	sta d2
   922  1c7d 68                 	pla
   923  1c7e 8500               	sta d0
   924  1c80 6402               	stz d0+2
   925  1c82 c91700             	cmp #E_UP
   926  1c85 f013               	beq @num
   927  1c87 aa                 	tax
   928  1c88 bddb20             	lda gwnum,x
   929  1c8b 29ff00             	and #$00ff
   930  1c8e a02407             	ldy #D_ERRNUM
   931  1c91 9738               	sta [a6],y
   932  1c93 c8                 	iny
   933  1c94 c8                 	iny
   934  1c95 a90000             	lda #0
   935  1c98 9738               	sta [a6],y
   936                          @num:
   937  1c9a a500               	lda d0
   938  1c9c a02c079738         	+STD D_ERRCODE
   939  1ca1 a02800b7388520c8...	+LDD32 D_CURLIN,a0
   940  1cae 206017             	jsr tk_lnum
   941  1cb1 08                 	php
   942  1cb2 a02807a5049738c8...	+STD32 d1,D_ERRLINE
   943  1cbf 28                 	plp
   944  1cc0 d00e               	bne @p
   945  1cc2 a02807a900009738...	+CLRD32 D_ERRLINE
   946  1cce 806f               	bra @show			; direct commands aren't trapped
   947                          @p:
   948  1cd0 a508               	lda d2
   949  1cd2 d06b               	bne @show
   950  1cd4 a02e07b73829ff00   	+LDDB D_ONERRF
   951  1cdc f061               	beq @show
   952  1cde a02f07b73829ff00   	+LDDB D_INERR
   953  1ce6 d057               	bne @show			; an error in the handler stops the program
   954  1ce8 a00c07a5209738c8...	+STD32 a0,D_ERRLIN
   955  1cf5 a02c00b7388540c8...	+LDD32 D_STMT,t0
   956  1d02 a01007a5409738c8...	+STD32 t0,D_ERRSTMT
   957  1d0f a500               	lda d0
   958  1d11 851c               	sta d7
   959  1d13 a00807b7388500c8...	+LDD32 D_ONERR,d0
   960  1d20 20e40a             	jsr findline
   961  1d23 a5040506           	+TST32 d1
   962  1d27 f012               	beq @nh
   963  1d29 a9ff00             	lda #$ff
   964  1d2c a02f07e2209738c2...	+STDB D_INERR
   965  1d35 20021c             	jsr enterline
   966  1d38 4cd419             	jmp newstmt
   967                          @nh:
   968  1d3b a51c               	lda d7
   969  1d3d 8500               	sta d0
   970                          @show:
   971  1d3f a02f07e220a90097...	+CLRDB D_INERR
   972  1d4a a02c07b738         	+LDD D_ERRCODE			; (d0 was changed by tk_lnum)
   973  1d4f 48                 	pha
   974  1d50 202742             	jsr textback
   975  1d53 20e60d             	jsr col0
   976  1d56 a93f00             	lda #'?'
   977  1d59 204419             	jsr tk_putc
   978  1d5c 68                 	pla
   979  1d5d a2dd1d             	ldx #errmsgs
   980  1d60 206413             	jsr tk_putn
   981  1d63 a02c07b738         	+LDD D_ERRCODE
   982  1d68 c91700             	cmp #E_UP
   983  1d6b d017               	bne @e
   984  1d6d 64006402           	+CLR32 d0
   985  1d71 a02407b7388504c8...	+LDD32 D_ERRNUM,d1
   986  1d7e 20d80d             	jsr space
   987  1d81 20c90e             	jsr pint
   988                          @e:
   989  1d84 20f00d             	jsr pstr
   990  1d87 206572726f7200     	!tx " error",0
   991                          ; " in <line>", a new line, no CONT, the control stack empty, and back to Ready
   992                          tk_stop:
   993  1d8e 20bf1d             	jsr inline
   994  1d91 20d30d             	jsr crlf
   995  1d94 a04000a900009738...	+CLRD32 D_CONTPTR
   996  1da0 18a5386900288540...	+LEAD D_CSTTOP,t0
   997  1daf a03000a5409738c8...	+STD32 t0,D_CSP
   998  1dbc 4c3704             	jmp ready
   999                          
  1000                          ; print " in <line>" unless it was a direct command
  1001                          inline:
  1002  1dbf a02800b7388520c8...	+LDD32 D_CURLIN,a0
  1003  1dcc 206017             	jsr tk_lnum
  1004  1dcf f00b               	beq @r
  1005  1dd1 20f00d             	jsr pstr
  1006  1dd4 20696e2000         	!tx " in ",0
  1007  1dd9 4cc90e             	jmp pint
  1008                          @r:
  1009  1ddc 60                 	rts
  1010                          
  1011                          errmsgs:
  1012  1ddd 53796e746178004f...	!tx "Syntax",0,"Out of memory",0,"Undefined line",0,"Type mismatch",0
  1013  1e0f 4f766572666c6f77...	!tx "Overflow",0,"Division by zero",0,"Illegal function call",0
  1014  1e3f 4e45585420776974...	!tx "NEXT without FOR",0,"RETURN without GOSUB",0,"Out of DATA",0
  1015  1e71 4261642073756273...	!tx "Bad subscript",0,"Redimensioned array",0,"String too long",0
  1016  1ea3 43616e277420636f...	!tx "Can't continue",0,"Formula too complex",0,"WEND without WHILE",0
  1017  1ed9 554e54494c207769...	!tx "UNTIL without REPEAT",0,"WHILE without WEND",0,"IF without ENDIF",0
  1018  1f12 5357495443482077...	!tx "SWITCH without ENDSWITCH",0,"Line too long",0,"Undefined function",0
  1019  1f4c 524553554d452077...	!tx "RESUME without",0,"Unprintable",0,"Illegal direct",0,"Undefined label",0,"Array not dimensioned",0
  1020  1f9c 4445462077697468...	!tx "DEF without END",0,"END FN without RETURN",0,"END PROC without PROC",0
  1021  1fd8 4e6f742061207061...	!tx "Not a packed program",0,"Packed by another BASIC version",0
  1022  200d 4261642066696c65...	!tx "Bad file number",0,"File not found",0,"Bad file mode",0,"File already open",0
  1023  204c 4465766963652049...	!tx "Device I/O error",0,"File already exists",0,"Disk full",0,"Input past end",0
  1024  208a 4261642066696c65...	!tx "Bad file name",0,"Too many files",0,"Device unavailable",0,"Permission denied",0
  1025  20cc 50617468206e6f74...	!tx "Path not found",0
  1026                          
  1027                          ; the error numbers ERR gives (the GW-BASIC numbers where there is one), by error
  1028                          gwnum:
  1029  20db 0207080d060b0501...	!byte 2,7,8,13,6,11,5,1,3,4,9,10,15,17,16,30,31,29,32,33,23,18,20,0,12,8,35,36,37,38
  1030  20f9 2728               	!byte 39,40
  1031  20fb 34353637393a3d3e...	!byte 52,53,54,55,57,58,61,62,64,67,68,70,76
  1032                          
  1033                          ; Ctrl-Z: stop, remembering where for CONT
  1034                          do_break:
  1035  2108 202742             	jsr textback
  1036  210b 20e60d             	jsr col0
  1037  210e a06007b738c8c817...	+TSTD32 D_CALLFR
  1038  2117 f009               	beq @top
  1039  2119 202305             	jsr toplevel			; stopped inside an FN/PROC: no CONT
  1040  211c 206621             	jsr tk_break
  1041  211f 4c8e1d             	jmp tk_stop
  1042                          @top:
  1043  2122 a04000a5349738c8...	+STD32 a5,D_CONTPTR
  1044  212f a02800b7388520c8...	+LDD32 D_CURLIN,a0
  1045  213c a03c00a5209738c8...	+STD32 a0,D_CONTLIN
  1046  2149 206017             	jsr tk_lnum
  1047  214c d00c               	bne @p
  1048  214e a04000a900009738...	+CLRD32 D_CONTPTR		; can't continue a direct command
  1049                          @p:
  1050  215a 206621             	jsr tk_break
  1051  215d 20bf1d             	jsr inline
  1052  2160 20d30d             	jsr crlf
  1053  2163 4c3704             	jmp ready
  1054                          
  1055                          tk_break:
  1056  2166 20f00d             	jsr pstr
  1057  2169 427265616b00       	!tx "Break",0
  1058  216f 60                 	rts

; ******** Source: b816.a
    24                          	; tokenizer, LIST, DELETE, running, errors

; ******** Source: b816flow.a
     1                          ; IML BASIC 65816: module flow (see docs/basic816.md)
     2                          	!al
     3                          	!rl
     4                          
     5                          ; simple statements, RUN/GOTO/GOSUB/ON, IF/ELSE/ENDIF, WHILE/REPEAT, SWITCH, FOR/NEXT
     6                          ; (basic.s: the sections of the same names)
     7                          
     8                          ; ---------------------------------------------------------------- helpers (fl_)
     9                          
    10                          ; A = the byte at A5 after spaces (high byte 0), Z set at the end of the line (peek; D0 too)
    11                          fl_peek:
    12  2170 208d0f             	jsr peek
    13  2173 a500               	lda d0
    14  2175 29ff00             	and #$00ff
    15  2178 60                 	rts
    16                          
    17                          ; A = the byte at A0, A0 + 1, Z set if it's 0
    18                          fl_getb:
    19  2179 a720               	lda [a0]
    20  217b e620d002e622       	+INC32 a0
    21  2181 29ff00             	and #$00ff
    22  2184 60                 	rts
    23                          
    24                          ; A0 to the next token outside strings: A = it, carry clear. carry set at the end of the
    25                          ; line, or at REM or '
    26                          fl_tok:
    27  2185 207921             	jsr fl_getb
    28  2188 f01d               	beq @no
    29  218a c92200             	cmp #34
    30  218d d00c               	bne @t
    31                          @q:
    32  218f 207921             	jsr fl_getb
    33  2192 f013               	beq @no
    34  2194 c92200             	cmp #34
    35  2197 d0f6               	bne @q
    36  2199 80ea               	bra fl_tok
    37                          @t:
    38  219b c98e00             	cmp #TK_REM
    39  219e f007               	beq @no
    40  21a0 c9ac00             	cmp #TK_APOS
    41  21a3 f002               	beq @no
    42  21a5 18                 	clc
    43  21a6 60                 	rts
    44                          @no:
    45  21a7 38                 	sec
    46  21a8 60                 	rts
    47                          
    48                          ; t0 = the long at [A0],Y
    49                          fl_ld0:
    50  21a9 b720               	lda [a0],y
    51  21ab 8540               	sta t0
    52  21ad c8                 	iny
    53  21ae c8                 	iny
    54  21af b720               	lda [a0],y
    55  21b1 8542               	sta t0+2
    56  21b3 60                 	rts
    57                          
    58                          ; the long at [A0],Y = t0
    59                          fl_st0:
    60  21b4 a540               	lda t0
    61  21b6 9720               	sta [a0],y
    62  21b8 c8                 	iny
    63  21b9 c8                 	iny
    64  21ba a542               	lda t0+2
    65  21bc 9720               	sta [a0],y
    66  21be 60                 	rts
    67                          
    68                          ; the long at [A2],Y to the pseudo register at X (a direct page address). Y + 4
    69                          fl_ldl:
    70  21bf b728               	lda [a2],y
    71  21c1 9500               	sta 0,x
    72  21c3 c8                 	iny
    73  21c4 c8                 	iny
    74  21c5 b728               	lda [a2],y
    75  21c7 9502               	sta 2,x
    76  21c9 c8                 	iny
    77  21ca c8                 	iny
    78  21cb 60                 	rts
    79                          
    80                          ; copy 16 bytes (fl_cpv) or A words (fl_cpn) in the block: from D_x (X) to D_y (Y)
    81                          fl_cpv:
    82  21cc a90800             	lda #8
    83                          fl_cpn:
    84  21cf 8540               	sta t0
    85                          @l:
    86  21d1 5a                 	phy
    87  21d2 9b                 	txy
    88  21d3 b738               	lda [a6],y
    89  21d5 7a                 	ply
    90  21d6 9738               	sta [a6],y
    91  21d8 e8                 	inx
    92  21d9 e8                 	inx
    93  21da c8                 	iny
    94  21db c8                 	iny
    95  21dc c640               	dec t0
    96  21de d0f1               	bne @l
    97  21e0 60                 	rts
    98                          
    99                          ; A = the type of the innermost multi-line FN/PROC call (FN_TYPE), 0 if none. -> A0 frame
   100                          fl_calltype:
   101  21e1 a06007b7388520c8...	+LDD32 D_CALLFR, a0
   102  21ee 0520               	ora a0
   103  21f0 f005               	beq @r
   104  21f2 a0d001             	ldy #FN_TYPE
   105  21f5 b720               	lda [a0],y
   106                          @r:
   107  21f7 60                 	rts
   108                          
   109                          ; A0 = D_CSP, A1 = the top of the control stack
   110                          fl_csp:
   111  21f8 a03000b7388520c8...	+LDD32 D_CSP, a0
   112  2205 18a5386900288524...	+LEAD D_CSTTOP, a1
   113  2214 60                 	rts
   114                          
   115                          ; A = the type of the frame on top of the control stack (A0), 0 (Z set) if it's empty
   116                          fl_toptype:
   117  2215 20f821             	jsr fl_csp
   118                          ; A = the type of the frame at A0, 0 (Z set) if A0 is at the top (A1)
   119                          fl_type:
   120  2218 a522c526d004a520...	+CMP32 a1, a0
   121  2222 b003               	bcs @e
   122  2224 a720               	lda [a0]			; FR_TYPE
   123  2226 60                 	rts
   124                          @e:
   125  2227 a90000             	lda #0
   126  222a 60                 	rts
   127                          
   128                          ; A0 to the next frame
   129                          fl_skip:
   130  222b 18a5206934008520...	+ADDI32 FRAME, a0
   131  223a 60                 	rts
   132                          
   133                          ; drop the frame at A0 and everything above it: D_CSP = A0 + FRAME
   134                          fl_pop:
   135  223b 202b22             	jsr fl_skip
   136  223e a03000a5209738c8...	+STD32 a0, D_CSP
   137  224b 60                 	rts
   138                          
   139                          ; the frame at A0 -> D_CURLIN, A5, D_SLIF
   140                          fl_resume:
   141  224c a00800             	ldy #FR_LINE
   142  224f 20a921             	jsr fl_ld0
   143  2252 a02800a5409738c8...	+STD32 t0, D_CURLIN
   144  225f a00c00             	ldy #FR_TEXT
   145  2262 b720               	lda [a0],y
   146  2264 8534               	sta a5
   147  2266 c8                 	iny
   148  2267 c8                 	iny
   149  2268 b720               	lda [a0],y
   150  226a 8536               	sta a5+2
   151  226c a03000             	ldy #FR_SLIF
   152  226f b720               	lda [a0],y
   153  2271 a05800e2209738c2...	+STDB D_SLIF
   154  227a 60                 	rts
   155                          
   156                          ; push a frame of type A that comes back to A5 in this line -> A0
   157                          fl_pushf:
   158  227b 48                 	pha
   159  227c 20bd25             	jsr pushframe
   160  227f 68                 	pla
   161  2280 8720               	sta [a0]			; FR_TYPE
   162  2282 a02800b7388540c8...	+LDD32 D_CURLIN, t0
   163  228f a00800             	ldy #FR_LINE
   164  2292 20b421             	jsr fl_st0
   165  2295 a5348540a5368542   	+MOV32 a5, t0
   166  229d a00c00             	ldy #FR_TEXT
   167  22a0 20b421             	jsr fl_st0
   168  22a3 a05800b73829ff00   	+LDDB D_SLIF
   169  22ab a03000             	ldy #FR_SLIF
   170  22ae e220               	+A8
   171  22b0 9720               	sta [a0],y
   172  22b2 c220               	+A16
   173  22b4 60                 	rts
   174                          
   175                          ; Z set if FR_VAR of the frame at A0 is D7
   176                          fl_isvar:
   177  22b5 a00400             	ldy #FR_VAR
   178  22b8 b720               	lda [a0],y
   179  22ba c51c               	cmp d7
   180  22bc d006               	bne @r
   181  22be c8                 	iny
   182  22bf c8                 	iny
   183  22c0 b720               	lda [a0],y
   184  22c2 c51e               	cmp d7+2
   185                          @r:
   186  22c4 60                 	rts
   187                          
   188                          ; start scanning statements: A0 = A5, A1 = D_CURLIN, D5 = 0 (nesting), past this statement
   189                          fl_scan0:
   190  22c5 a5348520a5368522   	+MOV32 a5, a0
   191  22cd a02800b7388524c8...	+LDD32 D_CURLIN, a1
   192  22da 6414               	stz d5
   193  22dc 6416               	stz d5+2
   194  22de 4cfe0f             	jmp skipstmt
   195                          
   196                          ; the next statement (nextstmt), then its first byte (peeka0): A = it, carry clear.
   197                          ; carry set at the end of the program
   198                          fl_nextpk:
   199  22e1 205010             	jsr nextstmt
   200  22e4 300a               	bmi @e
   201  22e6 208d10             	jsr peeka0
   202  22e9 a500               	lda d0
   203  22eb 29ff00             	and #$00ff
   204  22ee 18                 	clc
   205  22ef 60                 	rts
   206                          @e:
   207  22f0 38                 	sec
   208  22f1 60                 	rts
   209                          
   210                          ; carry on at A0 + 1 in line A1 (past the keyword found): after_stmt
   211                          fl_past:
   212  22f2 e620d002e622       	+INC32 a0
   213  22f8 20fe22             	jsr fl_go
   214  22fb 4cdc1a             	jmp after_stmt
   215                          
   216                          ; A5 = A0, D_CURLIN = A1, not in a one line IF
   217                          fl_go:
   218  22fe a5208534a5228536   	+MOV32 a0, a5
   219  2306 a02800a5249738c8...	+STD32 a1, D_CURLIN
   220  2313 a05800e220a90097...	+CLRDB D_SLIF
   221  231e 60                 	rts
   222                          
   223                          ; RUN: clear everything, no CONT
   224                          fl_clr:
   225  231f 20b20c             	jsr clear_all
   226  2322 a04000a900009738...	+CLRD32 D_CONTPTR
   227  232e 60                 	rts
   228                          
   229                          ; ---------------------------------------------------------------- simple statements
   230                          
   231                          st_end:
   232  232f 207021             	jsr fl_peek
   233  2332 c9c000             	cmp #TK_PROC
   234  2335 f017               	beq @proc
   235  2337 c9cc00             	cmp #TK_FN
   236  233a f026               	beq @fn
   237  233c a04000a900009738...	+CLRD32 D_CONTPTR
   238  2348 20f88d             	jsr closeall
   239  234b 4c3704             	jmp ready
   240                          @proc:
   241  234e e634d002e636       	+INC32 a5
   242  2354 20e121             	jsr fl_calltype
   243  2357 c90200             	cmp #2
   244  235a f00c               	beq endcall
   245  235c a91d004c681c       	+ERROR E_EP
   246                          @fn:
   247  2362 a91c004c681c       	+ERROR E_EF			; an FN has to end with RETURN value
   248                          
   249                          ; the end of a multi-line FN/PROC: drop its control stack, back to ucall
   250                          endcall:
   251  2368 20f821             	jsr fl_csp
   252                          @l:
   253  236b 201822             	jsr fl_type
   254  236e f017               	beq @r
   255  2370 c90500             	cmp #F_CALL
   256  2373 08                 	php
   257  2374 202b22             	jsr fl_skip
   258  2377 28                 	plp
   259  2378 d0f1               	bne @l
   260  237a a03000a5209738c8...	+STD32 a0, D_CSP
   261                          @r:
   262  2387 a05407             	ldy #D_STMTSP
   263  238a b738               	lda [a6],y
   264  238c 1b                 	tcs
   265  238d 60                 	rts
   266                          
   267                          st_stop:
   268  238e 4c0821             	jmp do_break
   269                          
   270                          st_new:
   271  2391 20920c             	jsr do_new
   272  2394 4c3704             	jmp ready
   273                          
   274                          st_clear:
   275  2397 4cb20c             	jmp clear_all
   276                          
   277                          st_cont:
   278  239a a04000b7388540c8...	+LDD32 D_CONTPTR, t0
   279  23a7 0540               	ora t0
   280  23a9 f03c               	beq @cn
   281  23ab a5408534a5428536   	+MOV32 t0, a5
   282  23b3 a04000a900009738...	+CLRD32 D_CONTPTR
   283  23bf a03c00b7388540c8...	+LDD32 D_CONTLIN, t0
   284  23cc a02800a5409738c8...	+STD32 t0, D_CURLIN
   285  23d9 a05800e220a90097...	+CLRDB D_SLIF
   286  23e4 4cd419             	jmp newstmt
   287                          @cn:
   288  23e7 a90d004c681c       	+ERROR E_CN
   289                          
   290                          st_rem:
   291  23ed a5348520a5368522   	+MOV32 a5, a0
   292  23f5 204010             	jsr skipeol
   293  23f8 800b               	bra fl_seta5
   294                          
   295                          st_data:
   296  23fa a5348520a5368522   	+MOV32 a5, a0
   297  2402 20fe0f             	jsr skipstmt
   298                          fl_seta5:
   299  2405 a5208534a5228536   	+MOV32 a0, a5
   300  240d 60                 	rts
   301                          
   302                          st_monitor:
   303  240e 5c03001c           	jml $1c0003
   304                          
   305                          st_tron:
   306  2412 a9ff00             	lda #$ff
   307  2415 a05900e2209738c2...	+STDB D_TRACE
   308  241e 60                 	rts
   309                          st_troff:
   310  241f a05900e220a90097...	+CLRDB D_TRACE
   311  242a 60                 	rts
   312                          
   313                          st_randomize:
   314  242b 207021             	jsr fl_peek			; the random numbers come from the machine: nothing to seed
   315  242e f008               	beq @r
   316  2430 c93a00             	cmp #':'
   317  2433 f003               	beq @r
   318  2435 4c683b             	jmp eval
   319                          @r:
   320  2438 60                 	rts
   321                          
   322                          st_cls:
   323  2439 e220               	+A8
   324  243b a920               	lda #' '
   325  243d 8f12fc1b           	sta IO_CON_CHAROUT
   326  2441 a500               	lda d0
   327  2443 8f10fc1b           	sta IO_CON_CLS
   328  2447 a900               	lda #0
   329  2449 8f14fc1b           	sta IO_CON_CURSORH
   330  244d 8f15fc1b           	sta IO_CON_CURSORV
   331  2451 c220               	+A16
   332  2453 60                 	rts
   333                          
   334                          ; D0 = 1, D1 = 2: gargs
   335                          fl_g12:
   336  2454 a90100             	lda #1
   337  2457 8500               	sta d0
   338  2459 6402               	stz d0+2
   339  245b 1a                 	inc
   340  245c 8504               	sta d1
   341  245e 6406               	stz d1+2
   342  2460 4c7241             	jmp gargs
   343                          
   344                          ; D1 must be below 16
   345                          fl_lt16:
   346  2463 a506               	lda d1+2
   347  2465 d008               	bne fl_fc
   348  2467 a504               	lda d1
   349  2469 c91000             	cmp #16
   350  246c b001               	bcs fl_fc
   351  246e 60                 	rts
   352                          
   353                          fl_fc:
   354  246f a906004c681c       	+ERROR E_FC
   355                          
   356                          ; LOCATE(column, row) or LOCATE(row): move the text cursor (0 based)
   357                          st_locate:
   358  2475 205424             	jsr fl_g12
   359  2478 a0c001b738850cc8...	+LDD32 D_GARG, d3		; column
   360  2485 a0c401b7388508c8...	+LDD32 D_GARG+4, d2		; row
   361  2492 a0e001b738         	+LDD D_GCNT
   362  2497 c90100             	cmp #1
   363  249a d00c               	bne @chk
   364  249c a50c8508a50e850a   	+MOV32 d3, d2			; just a row: column 0
   365  24a4 640c640e           	+CLR32 d3
   366                          @chk:
   367  24a8 a25000             	ldx #80
   368  24ab a02200             	ldy #34
   369  24ae e220               	+A8
   370  24b0 af20fc1b           	lda IO_VIDMODE
   371  24b4 c909               	cmp #9
   372  24b6 c220               	+A16
   373  24b8 f006               	beq @s
   374  24ba a22800             	ldx #40
   375  24bd a01100             	ldy #17
   376                          @s:
   377  24c0 8640               	stx t0
   378  24c2 8444               	sty t1
   379  24c4 a50e               	lda d3+2
   380  24c6 050a               	ora d2+2
   381  24c8 d0a5               	bne fl_fc
   382  24ca a50c               	lda d3
   383  24cc c540               	cmp t0
   384  24ce b09f               	bcs fl_fc
   385  24d0 a508               	lda d2
   386  24d2 c544               	cmp t1
   387  24d4 b099               	bcs fl_fc
   388  24d6 e220               	+A8
   389  24d8 a50c               	lda d3
   390  24da 8f14fc1b           	sta IO_CON_CURSORH
   391  24de a508               	lda d2
   392  24e0 8f15fc1b           	sta IO_CON_CURSORV
   393  24e4 c220               	+A16
   394  24e6 60                 	rts
   395                          
   396                          ; COLOR(foreground [, background]): text colors, 0-15
   397                          st_color:
   398  24e7 205424             	jsr fl_g12
   399  24ea a0c001b7388504c8...	+LDD32 D_GARG, d1
   400  24f7 206324             	jsr fl_lt16
   401  24fa e220               	+A8
   402  24fc af11fc1b           	lda IO_CON_COLOR
   403  2500 c220               	+A16
   404  2502 29f000             	and #$f0
   405  2505 0504               	ora d1
   406  2507 8508               	sta d2
   407  2509 a0e001b738         	+LDD D_GCNT
   408  250e c90200             	cmp #2
   409  2511 d021               	bne @set
   410  2513 a0c401b7388504c8...	+LDD32 D_GARG+4, d1
   411  2520 206324             	jsr fl_lt16
   412  2523 a504               	lda d1
   413  2525 0a                 	asl
   414  2526 0a                 	asl
   415  2527 0a                 	asl
   416  2528 0a                 	asl
   417  2529 8540               	sta t0
   418  252b a508               	lda d2
   419  252d 290f00             	and #$0f
   420  2530 0540               	ora t0
   421  2532 8508               	sta d2
   422                          @set:
   423  2534 e220               	+A8
   424  2536 a508               	lda d2
   425  2538 8f11fc1b           	sta IO_CON_COLOR
   426  253c c220               	+A16
   427  253e 60                 	rts
   428                          
   429                          ; POKE address, byte
   430                          st_poke:
   431  253f 209d7f             	jsr evaladdr
   432  2542 d406d404           	+PUSH32 d1
   433  2546 a92c008500209e0f   	+EXPECT ','
   434  254e 20a77f             	jsr evalbyte
   435  2551 688520688522       	+POP32 a0
   436  2557 e220               	+A8
   437  2559 a504               	lda d1
   438  255b 8720               	sta [a0]
   439  255d c220               	+A16
   440  255f 60                 	rts
   441                          
   442                          ; CALL address [, D0 [, D1 ...]]
   443                          st_call:
   444  2560 20a285             	jsr docall
   445  2563 60                 	rts
   446                          
   447                          ; ---------------------------------------------------------------- RUN, GOTO, GOSUB, ON
   448                          
   449                          st_run:
   450  2564 207021             	jsr fl_peek
   451  2567 20e10f             	jsr isjump
   452  256a b013               	bcs @top
   453  256c 20d405             	jsr jumpline
   454  256f d402d400           	+PUSH32 d0
   455  2573 201f23             	jsr fl_clr
   456  2576 688500688502       	+POP32 d0
   457  257c 4c531c             	jmp goline
   458                          @top:
   459  257f 201f23             	jsr fl_clr
   460  2582 18a5386900408520...	+LEAD D_SIZE, a0
   461  2591 a720               	lda [a0]
   462  2593 f006               	beq @r
   463  2595 20021c             	jsr enterline
   464  2598 4cd419             	jmp newstmt
   465                          @r:
   466  259b 4c3704             	jmp ready
   467                          
   468                          st_goto:
   469  259e 20d405             	jsr jumpline
   470  25a1 4c531c             	jmp goline
   471                          
   472                          st_gosub:
   473  25a4 20d405             	jsr jumpline
   474  25a7 d402d400           	+PUSH32 d0
   475  25ab 20b725             	jsr gosubframe
   476  25ae 688500688502       	+POP32 d0
   477  25b4 4c531c             	jmp goline
   478                          
   479                          ; push a GOSUB frame returning to A5
   480                          gosubframe:
   481  25b7 a90200             	lda #F_GOSUB
   482  25ba 4c7b22             	jmp fl_pushf
   483                          
   484                          ; make room for a frame on the control stack -> A0
   485                          pushframe:
   486  25bd a03000b7388520c8...	+LDD32 D_CSP, a0
   487  25ca 38a520e934008520...	+SUBI32 FRAME, a0
   488  25d9 18a5386900088524...	+LEAD D_CSTBOT, a1
   489  25e8 a522c526d004a520...	+CMP32 a1, a0
   490  25f2 900e               	bcc @om
   491  25f4 a03000a5209738c8...	+STD32 a0, D_CSP
   492  2601 60                 	rts
   493                          @om:
   494  2602 a901004c681c       	+ERROR E_OM
   495                          
   496                          st_return:
   497  2608 207021             	jsr fl_peek			; RETURN value: the end of an FN
   498  260b f018               	beq @g
   499  260d c93a00             	cmp #':'
   500  2610 f013               	beq @g
   501  2612 c9a200             	cmp #TK_ELSE
   502  2615 f00e               	beq @g
   503  2617 20e121             	jsr fl_calltype
   504  261a c90100             	cmp #1
   505  261d d026               	bne @rg
   506  261f 20683b             	jsr eval
   507  2622 4c6823             	jmp endcall
   508                          @g:
   509  2625 20f821             	jsr fl_csp
   510                          @l:
   511  2628 201822             	jsr fl_type
   512  262b f018               	beq @rg
   513  262d c90200             	cmp #F_GOSUB
   514  2630 f00a               	beq @f
   515  2632 c90500             	cmp #F_CALL
   516  2635 f00e               	beq @rg
   517  2637 202b22             	jsr fl_skip
   518  263a 80ec               	bra @l
   519                          @f:
   520  263c 204c22             	jsr fl_resume
   521  263f 203b22             	jsr fl_pop
   522  2642 4cdc1a             	jmp after_stmt
   523                          @rg:
   524  2645 a908004c681c       	+ERROR E_RG
   525                          
   526                          ; ON expr GOTO/GOSUB line, line, ...
   527                          st_on:
   528  264b 207021             	jsr fl_peek
   529  264e c9bc00             	cmp #TK_ERROR
   530  2651 d003               	bne @ne
   531  2653 4cd058             	jmp st_onerror
   532                          @ne:
   533  2656 20887f             	jsr evalint
   534  2659 a504851ca506851e   	+MOV32 d1, d7			; the choice (only the low long matters if the high is 0)
   535  2661 a5000502           	+TST32 d0
   536  2665 f004               	beq @k
   537  2667 641c641e           	+CLR32 d7			; way out of range: nothing chosen
   538                          @k:
   539  266b 207021             	jsr fl_peek
   540  266e 8518               	sta d6
   541  2670 c98800             	cmp #TK_GOTO
   542  2673 f00b               	beq @ok
   543  2675 c98c00             	cmp #TK_GOSUB
   544  2678 f006               	beq @ok
   545  267a a900004c681c       	+ERROR E_SN
   546                          @ok:
   547  2680 e634d002e636       	+INC32 a5
   548  2686 64146416           	+CLR32 d5			; the line chosen, if any
   549  268a 6410               	stz d4				; found one
   550                          @l:
   551  268c 20d405             	jsr jumpline
   552  268f a51cd002c61ec61c   	+DEC32 d7
   553  2697 a51c051e           	+TST32 d7
   554  269b d00a               	bne @n
   555  269d a5008514a5028516   	+MOV32 d0, d5
   556  26a5 e610               	inc d4
   557                          @n:
   558  26a7 207021             	jsr fl_peek
   559  26aa c92c00             	cmp #','
   560  26ad d008               	bne @e
   561  26af e634d002e636       	+INC32 a5
   562  26b5 80d5               	bra @l
   563                          @e:
   564  26b7 a510               	lda d4
   565  26b9 f01f               	beq @r
   566  26bb a518               	lda d6
   567  26bd c98c00             	cmp #TK_GOSUB
   568  26c0 d00d               	bne @g
   569  26c2 d416d414           	+PUSH32 d5
   570  26c6 20b725             	jsr gosubframe
   571  26c9 688514688516       	+POP32 d5
   572                          @g:
   573  26cf a5148500a5168502   	+MOV32 d5, d0
   574  26d7 4c531c             	jmp goline
   575                          @r:
   576  26da 60                 	rts
   577                          
   578                          ; ---------------------------------------------------------------- IF, ELSE, ENDIF
   579                          
   580                          ; IF cond THEN stmts [ELSE stmts]      on one line
   581                          ; IF cond THEN line [ELSE line]
   582                          ; IF cond GOTO line [ELSE ...]
   583                          ; IF cond THEN                         with nothing after THEN: a block, up to ENDIF,
   584                          ;   ... [ELSE ...] ENDIF               with an optional ELSE on a line of its own
   585                          st_if:
   586  26db 20bf7f             	jsr evaltruth
   587  26de a500               	lda d0
   588  26e0 0502               	ora d0+2
   589  26e2 851c               	sta d7				; not 0 if true
   590  26e4 207021             	jsr fl_peek
   591  26e7 c98800             	cmp #TK_GOTO
   592  26ea f038               	beq @goto
   593  26ec c9c100             	cmp #TK_THEN
   594  26ef f006               	beq @then
   595  26f1 a900004c681c       	+ERROR E_SN
   596                          @then:
   597  26f7 e634d002e636       	+INC32 a5
   598  26fd 207021             	jsr fl_peek
   599  2700 f032               	beq @block
   600  2702 c98e00             	cmp #TK_REM
   601  2705 f02d               	beq @block
   602  2707 c9ac00             	cmp #TK_APOS
   603  270a f028               	beq @block
   604  270c a51c               	lda d7
   605  270e f03d               	beq @false
   606  2710 20e10f             	jsr isjump
   607  2713 9019               	bcc @jl
   608  2715 a9ff00             	lda #$ff			; THEN statements
   609  2718 a05800e2209738c2...	+STDB D_SLIF
   610  2721 4cd419             	jmp newstmt
   611                          @goto:
   612  2724 e634d002e636       	+INC32 a5
   613  272a a51c               	lda d7
   614  272c f01f               	beq @false
   615                          @jl:
   616  272e 20d405             	jsr jumpline
   617  2731 4c531c             	jmp goline
   618                          @block:
   619  2734 a51c               	lda d7
   620  2736 f00e               	beq @bfalse
   621  2738 a5348520a5368522   	+MOV32 a5, a0			; true: on to the next line
   622  2740 204010             	jsr skipeol
   623  2743 4c0524             	jmp fl_seta5
   624                          @bfalse:
   625  2746 6418               	stz d6				; find ELSE or ENDIF
   626  2748 641a               	stz d6+2
   627  274a 4ca327             	jmp skipblock
   628                          @false:
   629                          	; find this IF's ELSE on the same line (IFs nested on the line have their own ELSEs)
   630  274d a5348520a5368522   	+MOV32 a5, a0
   631  2755 6404               	stz d1
   632                          @fl:
   633  2757 208521             	jsr fl_tok
   634  275a b025               	bcs @none
   635  275c c98a00             	cmp #TK_IF
   636  275f d004               	bne @fe
   637  2761 e604               	inc d1
   638  2763 80f2               	bra @fl
   639                          @fe:
   640  2765 c9a200             	cmp #TK_ELSE
   641  2768 d0ed               	bne @fl
   642  276a c604               	dec d1
   643  276c 10e9               	bpl @fl
   644  276e a5208534a5228536   	+MOV32 a0, a5			; after the ELSE
   645  2776 207021             	jsr fl_peek
   646  2779 20e10f             	jsr isjump
   647  277c 90b0               	bcc @jl
   648  277e 4cd419             	jmp newstmt
   649                          @none:
   650  2781 4cce1b             	jmp nextline
   651                          
   652                          ; ELSE reached by running: the end of a THEN part
   653                          st_else:
   654  2784 a05800b73829ff00   	+LDDB D_SLIF
   655  278c f00e               	beq @block
   656  278e a05800e220a90097...	+CLRDB D_SLIF
   657  2799 4cce1b             	jmp nextline
   658                          @block:
   659  279c a90100             	lda #1				; find ENDIF
   660  279f 8518               	sta d6
   661  27a1 641a               	stz d6+2
   662                          	; fall into skipblock
   663                          
   664                          ; skip the rest of an IF block from A5: D6 = 0 to stop after ELSE or ENDIF, 1 for ENDIF only
   665                          skipblock:
   666  27a3 20c522             	jsr fl_scan0
   667                          @l:
   668  27a6 20e122             	jsr fl_nextpk
   669  27a9 b078               	bcs @if
   670  27ab c98a00             	cmp #TK_IF
   671  27ae f04d               	beq @nif
   672  27b0 c9a300             	cmp #TK_ENDIF
   673  27b3 f054               	beq @end
   674  27b5 c9a200             	cmp #TK_ELSE
   675  27b8 f05d               	beq @else
   676  27ba c9bd00             	cmp #TK_ELSEIF
   677  27bd f005               	beq @elseif
   678                          @sk:
   679  27bf 20fe0f             	jsr skipstmt
   680  27c2 80e2               	bra @l
   681                          @elseif:
   682  27c4 a514               	lda d5
   683  27c6 0518               	ora d6
   684  27c8 d045               	bne @sk1
   685                          	; test it: true runs this part, false keeps looking
   686  27ca 202928             	jsr fl_past1
   687  27cd 20bf7f             	jsr evaltruth
   688  27d0 a500               	lda d0
   689  27d2 0502               	ora d0+2
   690  27d4 851c               	sta d7
   691  27d6 207021             	jsr fl_peek
   692  27d9 c9c100             	cmp #TK_THEN
   693  27dc d006               	bne @et
   694  27de e634d002e636       	+INC32 a5
   695                          @et:
   696  27e4 a05800e220a90097...	+CLRDB D_SLIF
   697  27ef a51c               	lda d7
   698  27f1 f003               	beq @ef
   699  27f3 4cd419             	jmp newstmt
   700                          @ef:
   701  27f6 6418               	stz d6
   702  27f8 20c522             	jsr fl_scan0			; (A0 = A5, A1 = the line, D5 = 0, skipstmt)
   703  27fb 80a9               	bra @l
   704                          @nif:
   705  27fd 203228             	jsr isblockif
   706  2800 d002               	bne @nb
   707  2802 e614               	inc d5
   708                          @nb:
   709  2804 204010             	jsr skipeol
   710  2807 809d               	bra @l
   711                          @end:
   712  2809 c614               	dec d5
   713  280b 1002               	bpl @sk1
   714  280d 800e               	bra @fd				; found: carry on after ENDIF
   715                          @sk1:
   716  280f e620d002e622       	+INC32 a0
   717  2815 80a8               	bra @sk
   718                          @else:
   719  2817 a514               	lda d5
   720  2819 0518               	ora d6
   721  281b d0f2               	bne @sk1
   722                          @fd:
   723  281d 202928             	jsr fl_past1
   724  2820 4cd419             	jmp newstmt
   725                          @if:
   726  2823 a912004c681c       	+ERROR E_IF
   727                          
   728                          ; A5 = A0 + 1, D_CURLIN = A1, not in a one line IF
   729                          fl_past1:
   730  2829 e620d002e622       	+INC32 a0
   731  282f 4cfe22             	jmp fl_go
   732                          
   733                          ; is the IF at A0 the start of a block (nothing after its THEN)? Z set if so. keeps A0
   734                          isblockif:
   735  2832 a5208528a522852a   	+MOV32 a0, a2
   736                          @l:
   737  283a 208521             	jsr fl_tok
   738  283d b019               	bcs @no
   739  283f c9c100             	cmp #TK_THEN
   740  2842 d0f6               	bne @l
   741                          @s:
   742  2844 207921             	jsr fl_getb
   743  2847 f014               	beq @yes
   744  2849 c92000             	cmp #' '
   745  284c f0f6               	beq @s
   746  284e c98e00             	cmp #TK_REM
   747  2851 f00a               	beq @yes
   748  2853 c9ac00             	cmp #TK_APOS
   749  2856 f005               	beq @yes
   750                          @no:
   751  2858 a20100             	ldx #1
   752  285b 8003               	bra @r
   753                          @yes:
   754  285d a20000             	ldx #0
   755                          @r:
   756  2860 a5288520a52a8522   	+MOV32 a2, a0
   757  2868 6402               	stz d0+2
   758  286a 8600               	stx d0
   759  286c 8a                 	txa
   760  286d 60                 	rts
   761                          
   762                          st_endif:
   763                          st_endsw:
   764  286e 60                 	rts
   765                          
   766                          ; ---------------------------------------------------------------- WHILE, REPEAT
   767                          
   768                          st_while:
   769  286f 20bf7f             	jsr evaltruth
   770  2872 a500               	lda d0
   771  2874 0502               	ora d0+2
   772  2876 f01f               	beq @skip
   773                          	; true: push a frame that comes back to this WHILE, unless it's already there
   774  2878 20c728             	jsr fl_topwh
   775  287b f019               	beq @r
   776  287d a90300             	lda #F_WHILE
   777  2880 207b22             	jsr fl_pushf
   778  2883 a02c00b7388540c8...	+LDD32 D_STMT, t0
   779  2890 a00c00             	ldy #FR_TEXT
   780  2893 4cb421             	jmp fl_st0
   781                          @r:
   782  2896 60                 	rts
   783                          @skip:
   784                          	; false: drop this WHILE's frame if it's on top, then go past the matching WEND
   785  2897 20c728             	jsr fl_topwh
   786  289a d003               	bne @s
   787  289c 203b22             	jsr fl_pop
   788                          @s:
   789  289f 20c522             	jsr fl_scan0
   790                          @l:
   791  28a2 20e122             	jsr fl_nextpk
   792  28a5 b01a               	bcs @wh
   793  28a7 c99a00             	cmp #TK_WHILE
   794  28aa d004               	bne @w
   795  28ac e614               	inc d5
   796  28ae 800c               	bra @n
   797                          @w:
   798  28b0 c99b00             	cmp #TK_WEND
   799  28b3 d007               	bne @n
   800  28b5 c614               	dec d5
   801  28b7 1003               	bpl @n
   802  28b9 4cf222             	jmp fl_past
   803                          @n:
   804  28bc 20fe0f             	jsr skipstmt
   805  28bf 80e1               	bra @l
   806                          @wh:
   807  28c1 a911004c681c       	+ERROR E_WH
   808                          
   809                          ; Z set if the frame on top of the control stack (A0) is this WHILE's (FR_TEXT = D_STMT)
   810                          fl_topwh:
   811  28c7 201522             	jsr fl_toptype
   812  28ca c90300             	cmp #F_WHILE
   813  28cd d01c               	bne @r
   814  28cf a02c00b7388540c8...	+LDD32 D_STMT, t0
   815  28dc a00c00             	ldy #FR_TEXT
   816  28df b720               	lda [a0],y
   817  28e1 c540               	cmp t0
   818  28e3 d006               	bne @r
   819  28e5 c8                 	iny
   820  28e6 c8                 	iny
   821  28e7 b720               	lda [a0],y
   822  28e9 c542               	cmp t0+2
   823                          @r:
   824  28eb 60                 	rts
   825                          
   826                          ; WEND: back to the WHILE, which tests again
   827                          st_wend:
   828  28ec 201522             	jsr fl_toptype
   829  28ef c90300             	cmp #F_WHILE
   830  28f2 d006               	bne @ww
   831  28f4 204c22             	jsr fl_resume
   832  28f7 4cd419             	jmp newstmt
   833                          @ww:
   834  28fa a90f004c681c       	+ERROR E_WW
   835                          
   836                          st_repeat:
   837  2900 a90400             	lda #F_REPEAT
   838  2903 4c7b22             	jmp fl_pushf
   839                          
   840                          st_until:
   841  2906 201522             	jsr fl_toptype
   842  2909 c90400             	cmp #F_REPEAT
   843  290c d01f               	bne @ur
   844  290e 20bf7f             	jsr evaltruth
   845  2911 a03000b7388520c8...	+LDD32 D_CSP, a0
   846  291e a500               	lda d0
   847  2920 0502               	ora d0+2
   848  2922 f003               	beq @again
   849  2924 4c3b22             	jmp fl_pop
   850                          @again:
   851  2927 204c22             	jsr fl_resume
   852  292a 4cd419             	jmp newstmt
   853                          @ur:
   854  292d a910004c681c       	+ERROR E_UR
   855                          
   856                          ; ---------------------------------------------------------------- SWITCH
   857                          
   858                          ; SWITCH expr
   859                          ; CASE value [, value ...]     (statements for the case; the next CASE/DEFAULT ends them)
   860                          ; DEFAULT                      (statements when no CASE matches)
   861                          ; ENDSWITCH
   862                          st_switch:
   863  2933 20683b             	jsr eval
   864  2936 a28000             	ldx #D_VA
   865  2939 a0c000             	ldy #D_SWVAL
   866  293c 20cc21             	jsr fl_cpv
   867  293f a05000a900009738...	+CLRD32 D_SWDEFP
   868  294b 20c522             	jsr fl_scan0
   869                          @l:
   870  294e 20e122             	jsr fl_nextpk
   871  2951 9006               	bcc @c
   872  2953 a913004c681c       	+ERROR E_SW
   873                          @c:
   874  2959 c99e00             	cmp #TK_SWITCH
   875  295c f018               	beq @nest
   876  295e c9a100             	cmp #TK_ENDSWITCH
   877  2961 f017               	beq @endsw
   878  2963 a614               	ldx d5
   879  2965 d00a               	bne @n
   880  2967 c9a000             	cmp #TK_DEFAULT
   881  296a f04c               	beq @def
   882  296c c99f00             	cmp #TK_CASE
   883  296f f07c               	beq @case
   884                          @n:
   885  2971 20fe0f             	jsr skipstmt
   886  2974 80d8               	bra @l
   887                          @nest:
   888  2976 e614               	inc d5
   889  2978 80f7               	bra @n
   890                          @endsw:
   891  297a c614               	dec d5
   892  297c 1032               	bpl @n1
   893                          	; no CASE matched
   894  297e a05000b7388540c8...	+LDD32 D_SWDEFP, t0
   895  298b 0540               	ora t0
   896  298d f01b               	beq @past
   897  298f a5408520a5428522   	+MOV32 t0, a0
   898  2997 a05400b7388524c8...	+LDD32 D_SWDEFL, a1
   899  29a4 20fe22             	jsr fl_go
   900  29a7 4cd419             	jmp newstmt
   901                          @past:
   902  29aa 202928             	jsr fl_past1
   903  29ad 4cd419             	jmp newstmt
   904                          @n1:
   905  29b0 e620d002e622       	+INC32 a0
   906  29b6 80b9               	bra @n
   907                          @def:
   908  29b8 a05000b738c8c817...	+TSTD32 D_SWDEFP
   909  29c1 d0ed               	bne @n1
   910  29c3 a5208540a5228542   	+MOV32 a0, t0
   911  29cb e640d002e642       	+INC32 t0
   912  29d1 a05000a5409738c8...	+STD32 t0, D_SWDEFP
   913  29de a05400a5249738c8...	+STD32 a1, D_SWDEFL
   914  29eb 80c3               	bra @n1
   915                          @case:
   916  29ed a5208534a5228536   	+MOV32 a0, a5
   917  29f5 e634d002e636       	+INC32 a5
   918  29fb a02800a5249738c8...	+STD32 a1, D_CURLIN		; for errors in the values
   919                          @cl:
   920  2a08 20683b             	jsr eval
   921  2a0b a2c000             	ldx #D_SWVAL
   922  2a0e a09000             	ldy #D_VB
   923  2a11 20cc21             	jsr fl_cpv
   924  2a14 a91100             	lda #OP_EQ
   925  2a17 8500               	sta d0
   926  2a19 6402               	stz d0+2
   927  2a1b 204b3f             	jsr binop
   928  2a1e a08800b738c8c817...	+TSTD32 D_VA+8
   929  2a27 d02a               	bne @match
   930  2a29 207021             	jsr fl_peek
   931  2a2c c92c00             	cmp #','
   932  2a2f d008               	bne @cn
   933  2a31 e634d002e636       	+INC32 a5
   934  2a37 80cf               	bra @cl
   935                          @cn:
   936  2a39 a5348520a5368522   	+MOV32 a5, a0
   937  2a41 a02800b7388524c8...	+LDD32 D_CURLIN, a1
   938  2a4e 6414               	stz d5
   939  2a50 821eff             	brl @n
   940                          @match:
   941  2a53 a5348520a5368522   	+MOV32 a5, a0
   942  2a5b 20fe0f             	jsr skipstmt			; past the rest of the values
   943  2a5e a5208534a5228536   	+MOV32 a0, a5
   944  2a66 a05800e220a90097...	+CLRDB D_SLIF
   945  2a71 4cd419             	jmp newstmt
   946                          
   947                          ; CASE or DEFAULT reached by running: the end of a case. Go past ENDSWITCH
   948                          st_case:
   949  2a74 20c522             	jsr fl_scan0
   950                          @l:
   951  2a77 20e122             	jsr fl_nextpk
   952  2a7a b01a               	bcs @sw
   953  2a7c c99e00             	cmp #TK_SWITCH
   954  2a7f d004               	bne @e
   955  2a81 e614               	inc d5
   956  2a83 800c               	bra @n
   957                          @e:
   958  2a85 c9a100             	cmp #TK_ENDSWITCH
   959  2a88 d007               	bne @n
   960  2a8a c614               	dec d5
   961  2a8c 1003               	bpl @n
   962  2a8e 4cf222             	jmp fl_past
   963                          @n:
   964  2a91 20fe0f             	jsr skipstmt
   965  2a94 80e1               	bra @l
   966                          @sw:
   967  2a96 a913004c681c       	+ERROR E_SW
   968                          
   969                          ; ---------------------------------------------------------------- FOR, NEXT
   970                          
   971                          st_for:
   972  2a9c 20e334             	jsr getname
   973  2a9f a73429ff00         	+GETC a5
   974  2aa4 c92800             	cmp #'('
   975  2aa7 f04e               	beq @sn
   976  2aa9 a51c               	lda d7
   977  2aab c90400             	cmp #K_STR
   978  2aae d006               	bne @nt
   979  2ab0 a903004c681c       	+ERROR E_TM
   980                          @nt:
   981  2ab6 209336             	jsr scalar			; -> A1
   982  2ab9 a04800a5249738c8...	+STD32 a1, D_FORVAR
   983  2ac6 a51c               	lda d7
   984  2ac8 a05c009738         	+STD D_FORKIND
   985  2acd a93d008500209e0f   	+EXPECT '='
   986  2ad5 20667f             	jsr evalnum
   987  2ad8 a04800b7388524c8...	+LDD32 D_FORVAR, a1
   988  2ae5 a05c00b738         	+LDD D_FORKIND
   989  2aea 851c               	sta d7
   990  2aec 206b3a             	jsr assign
   991  2aef 207021             	jsr fl_peek
   992  2af2 c9c200             	cmp #TK_TO
   993  2af5 f006               	beq @to
   994                          @sn:
   995  2af7 a900004c681c       	+ERROR E_SN
   996                          @to:
   997  2afd e634d002e636       	+INC32 a5
   998  2b03 20667f             	jsr evalnum
   999  2b06 20bd2b             	jsr forconv
  1000  2b09 a28000             	ldx #D_VA
  1001  2b0c a0d000             	ldy #D_FORLIM
  1002  2b0f 20cc21             	jsr fl_cpv
  1003  2b12 207021             	jsr fl_peek
  1004  2b15 c9c300             	cmp #TK_STEP
  1005  2b18 d00b               	bne @one
  1006  2b1a e634d002e636       	+INC32 a5
  1007  2b20 20667f             	jsr evalnum
  1008  2b23 8028               	bra @st
  1009                          @one:
  1010  2b25 a90100             	lda #T_INT
  1011  2b28 a080009738         	+STD D_VA
  1012  2b2d a08400a900009738...	+CLRD32 D_VA+4
  1013  2b39 a08800a900009738...	+CLRD32 D_VA+8
  1014  2b45 a90100             	lda #1
  1015  2b48 a088009738         	+STD D_VA+8
  1016                          @st:
  1017  2b4d 20bd2b             	jsr forconv
  1018  2b50 a28000             	ldx #D_VA
  1019  2b53 a0e000             	ldy #D_FORSTEP
  1020  2b56 20cc21             	jsr fl_cpv
  1021                          	; a FOR for the same variable that's still on the stack goes, with everything above it
  1022  2b59 20f821             	jsr fl_csp
  1023  2b5c a04800b738851cc8...	+LDD32 D_FORVAR, d7
  1024                          @fl:
  1025  2b69 201822             	jsr fl_type
  1026  2b6c f019               	beq @push
  1027  2b6e c90500             	cmp #F_CALL
  1028  2b71 f014               	beq @push
  1029  2b73 c90100             	cmp #F_FOR
  1030  2b76 d00a               	bne @fn
  1031  2b78 20b522             	jsr fl_isvar
  1032  2b7b d005               	bne @fn
  1033  2b7d 203b22             	jsr fl_pop
  1034  2b80 8005               	bra @push
  1035                          @fn:
  1036  2b82 202b22             	jsr fl_skip
  1037  2b85 80e2               	bra @fl
  1038                          @push:
  1039  2b87 a90100             	lda #F_FOR
  1040  2b8a 207b22             	jsr fl_pushf
  1041  2b8d a05c00b738         	+LDD D_FORKIND
  1042  2b92 a00200             	ldy #FR_KIND
  1043  2b95 9720               	sta [a0],y
  1044  2b97 a04800b7388540c8...	+LDD32 D_FORVAR, t0
  1045  2ba4 a00400             	ldy #FR_VAR
  1046  2ba7 20b421             	jsr fl_st0
  1047  2baa 38                 	sec				; limit and step (they're next to each other)
  1048  2bab a520               	lda a0
  1049  2bad e538               	sbc a6
  1050  2baf 18                 	clc
  1051  2bb0 691000             	adc #FR_LIMIT
  1052  2bb3 a8                 	tay
  1053  2bb4 a2d000             	ldx #D_FORLIM
  1054  2bb7 a91000             	lda #16
  1055  2bba 4ccf21             	jmp fl_cpn
  1056                          
  1057                          ; the FOR limit or step in VA to the type of the loop variable
  1058                          forconv:
  1059  2bbd 18a5386980008520...	+LEAD D_VA, a0
  1060  2bcc a05c00b738         	+LDD D_FORKIND
  1061  2bd1 c90300             	cmp #K_FLT
  1062  2bd4 d003               	bne @i
  1063  2bd6 4caa74             	jmp toflt
  1064                          @i:
  1065  2bd9 4c5274             	jmp toint
  1066                          
  1067                          st_next:
  1068  2bdc 641c641e           	+CLR32 d7			; variable address, 0 = any
  1069  2be0 207021             	jsr fl_peek
  1070  2be3 20b90f             	jsr isalpha
  1071  2be6 b017               	bcs @find
  1072  2be8 20e334             	jsr getname
  1073  2beb 20c035             	jsr findvar
  1074  2bee a5200522           	+TST32 a0
  1075  2bf2 f034               	beq @nf
  1076  2bf4 206e36             	jsr vardata
  1077  2bf7 a524851ca526851e   	+MOV32 a1, d7
  1078                          @find:
  1079  2bff 20f821             	jsr fl_csp
  1080                          @l:
  1081  2c02 201822             	jsr fl_type
  1082  2c05 f021               	beq @nf
  1083  2c07 c90100             	cmp #F_FOR
  1084  2c0a d00b               	bne @skip
  1085  2c0c a51c051e           	+TST32 d7
  1086  2c10 f01c               	beq @found
  1087  2c12 20b522             	jsr fl_isvar
  1088  2c15 f017               	beq @found
  1089                          @skip:
  1090  2c17 a720               	lda [a0]
  1091  2c19 c90200             	cmp #F_GOSUB
  1092  2c1c f00a               	beq @nf
  1093  2c1e c90500             	cmp #F_CALL
  1094  2c21 f005               	beq @nf
  1095  2c23 202b22             	jsr fl_skip
  1096  2c26 80da               	bra @l
  1097                          @nf:
  1098  2c28 a907004c681c       	+ERROR E_NF
  1099                          @found:
  1100  2c2e a03000a5209738c8...	+STD32 a0, D_CSP
  1101  2c3b a5208528a522852a   	+MOV32 a0, a2			; the frame
  1102  2c43 a00400             	ldy #FR_VAR
  1103  2c46 a22400             	ldx #a1
  1104  2c49 20bf21             	jsr fl_ldl
  1105  2c4c a00200             	ldy #FR_KIND
  1106  2c4f b728               	lda [a2],y
  1107  2c51 c90300             	cmp #K_FLT
  1108  2c54 d003               	bne @int
  1109  2c56 4ce12c             	jmp @flt
  1110                          @int:
  1111                          	; integer: var += step, compare with the limit
  1112  2c59 c90100             	cmp #K_INT
  1113  2c5c d010               	bne @long
  1114  2c5e a724               	lda [a1]
  1115  2c60 8504               	sta d1
  1116  2c62 a00200             	ldy #2
  1117  2c65 b724               	lda [a1],y
  1118  2c67 8506               	sta d1+2
  1119  2c69 20af2d             	jsr fl_sx
  1120  2c6c 800f               	bra @ia
  1121                          @long:
  1122  2c6e a00000             	ldy #0
  1123  2c71 a20000             	ldx #d0
  1124  2c74 20bc2d             	jsr fl_lda1
  1125  2c77 a20400             	ldx #d1
  1126  2c7a 20bc2d             	jsr fl_lda1
  1127                          @ia:
  1128  2c7d 18                 	clc
  1129  2c7e a02800             	ldy #FR_STEP+8
  1130  2c81 a504               	lda d1
  1131  2c83 7728               	adc [a2],y
  1132  2c85 8504               	sta d1
  1133  2c87 c8                 	iny
  1134  2c88 c8                 	iny
  1135  2c89 a506               	lda d1+2
  1136  2c8b 7728               	adc [a2],y
  1137  2c8d 8506               	sta d1+2
  1138  2c8f a02400             	ldy #FR_STEP+4
  1139  2c92 a500               	lda d0
  1140  2c94 7728               	adc [a2],y
  1141  2c96 8500               	sta d0
  1142  2c98 c8                 	iny
  1143  2c99 c8                 	iny
  1144  2c9a a502               	lda d0+2
  1145  2c9c 7728               	adc [a2],y
  1146  2c9e 8502               	sta d0+2
  1147  2ca0 a00200             	ldy #FR_KIND
  1148  2ca3 b728               	lda [a2],y
  1149  2ca5 c90100             	cmp #K_INT
  1150  2ca8 d010               	bne @sl
  1151  2caa a504               	lda d1
  1152  2cac 8724               	sta [a1]
  1153  2cae a00200             	ldy #2
  1154  2cb1 a506               	lda d1+2
  1155  2cb3 9724               	sta [a1],y
  1156  2cb5 20af2d             	jsr fl_sx			; compare the 32 bit value, sign extended
  1157  2cb8 800f               	bra @ic
  1158                          @sl:
  1159  2cba a00000             	ldy #0
  1160  2cbd a20000             	ldx #d0
  1161  2cc0 20c92d             	jsr fl_sta1
  1162  2cc3 a20400             	ldx #d1
  1163  2cc6 20c92d             	jsr fl_sta1
  1164                          @ic:
  1165  2cc9 a01400             	ldy #FR_LIMIT+4
  1166  2ccc a20800             	ldx #d2
  1167  2ccf 20bf21             	jsr fl_ldl
  1168  2cd2 a20c00             	ldx #d3
  1169  2cd5 20bf21             	jsr fl_ldl
  1170  2cd8 20ed74             	jsr cmp64			; D4 = 1 equal, 2 less, 4 greater (var vs limit)
  1171  2cdb a02600             	ldy #FR_STEP+6			; the sign of the step
  1172  2cde 829700             	brl @test
  1173                          @flt:
  1174  2ce1 a5248520a5268522   	+MOV32 a1, a0
  1175  2ce9 a9e0fc852ca91b00...	+LDI32 FPACC, a3
  1176  2cf3 208273             	jsr fcopy
  1177  2cf6 a5288520a52a8522   	+MOV32 a2, a0
  1178  2cfe 18a5206924008520...	+ADDI32 FR_STEP+4, a0
  1179  2d0d a9f0fc852ca91b00...	+LDI32 FPARG, a3
  1180  2d17 208273             	jsr fcopy
  1181  2d1a e220               	+A8
  1182  2d1c a920               	lda #X
  1183  2d1e 8f44fc1b           	sta FP_ADD
  1184  2d22 c220               	+A16
  1185  2d24 20f473             	jsr fcheck
  1186  2d27 a9e0fc8520a91b00...	+LDI32 FPACC, a0
  1187  2d31 a524852ca526852e   	+MOV32 a1, a3
  1188  2d39 208273             	jsr fcopy
  1189  2d3c a5288520a52a8522   	+MOV32 a2, a0
  1190  2d44 18a5206914008520...	+ADDI32 FR_LIMIT+4, a0
  1191  2d53 a9f0fc852ca91b00...	+LDI32 FPARG, a3
  1192  2d5d 208273             	jsr fcopy
  1193  2d60 e220               	+A8
  1194  2d62 a920               	lda #X
  1195  2d64 8f4ffc1b           	sta FP_CMP
  1196  2d68 afbffc1b           	lda FPCOND
  1197  2d6c c220               	+A16
  1198  2d6e 29ff00             	and #$00ff
  1199  2d71 8510               	sta d4
  1200  2d73 6412               	stz d4+2
  1201  2d75 a02c00             	ldy #FR_STEP+12			; the sign of the step (the byte at +13)
  1202                          @test:
  1203  2d78 b728               	lda [a2],y
  1204  2d7a 3007               	bmi @neg
  1205  2d7c a510               	lda d4
  1206  2d7e 290300             	and #3				; step >= 0: go on while var <= limit
  1207  2d81 8005               	bra @t
  1208                          @neg:
  1209  2d83 a510               	lda d4
  1210  2d85 290500             	and #5				; step < 0: go on while var >= limit
  1211                          @t:
  1212  2d88 aa                 	tax
  1213  2d89 a5288520a52a8522   	+MOV32 a2, a0
  1214  2d91 8a                 	txa
  1215  2d92 f006               	beq @done
  1216  2d94 204c22             	jsr fl_resume
  1217  2d97 4cd419             	jmp newstmt
  1218                          @done:
  1219  2d9a 203b22             	jsr fl_pop
  1220  2d9d 207021             	jsr fl_peek
  1221  2da0 c92c00             	cmp #','
  1222  2da3 d009               	bne @r
  1223  2da5 e634d002e636       	+INC32 a5
  1224  2dab 4cdc2b             	jmp st_next
  1225                          @r:
  1226  2dae 60                 	rts
  1227                          
  1228                          ; D0 = the sign of D1, extended
  1229                          fl_sx:
  1230  2daf a20000             	ldx #0
  1231  2db2 a506               	lda d1+2
  1232  2db4 1001               	bpl @p
  1233  2db6 ca                 	dex
  1234                          @p:
  1235  2db7 8600               	stx d0
  1236  2db9 8602               	stx d0+2
  1237  2dbb 60                 	rts
  1238                          
  1239                          ; the long at [A1],Y to the pseudo register at X (fl_lda1), or back (fl_sta1). Y + 4
  1240                          fl_lda1:
  1241  2dbc b724               	lda [a1],y
  1242  2dbe 9500               	sta 0,x
  1243  2dc0 c8                 	iny
  1244  2dc1 c8                 	iny
  1245  2dc2 b724               	lda [a1],y
  1246  2dc4 9502               	sta 2,x
  1247  2dc6 c8                 	iny
  1248  2dc7 c8                 	iny
  1249  2dc8 60                 	rts
  1250                          fl_sta1:
  1251  2dc9 b500               	lda 0,x
  1252  2dcb 9724               	sta [a1],y
  1253  2dcd c8                 	iny
  1254  2dce c8                 	iny
  1255  2dcf b502               	lda 2,x
  1256  2dd1 9724               	sta [a1],y
  1257  2dd3 c8                 	iny
  1258  2dd4 c8                 	iny
  1259  2dd5 60                 	rts

; ******** Source: b816.a
    25                          	; simple statements, RUN/GOTO/GOSUB/ON, IF, WHILE, SWITCH, FOR

; ******** Source: b816io.a
     1                          ; IML BASIC 65816: module io (see docs/basic816.md)
     2                          ; basic.s sections: LET, PRINT / INPUT, LINE INPUT / READ, DATA, RESTORE / DIM / LOMEM, HIMEM
     3                          	!al
     4                          	!rl
     5                          
     6                          io_stop		= $80			; io_scanu: the extra character that ends a field (word)
     7                          
     8                          ; ---------------------------------------------------------------- LET, PRINT
     9                          
    10                          st_let:
    11  2dd6 20d038             	jsr target			; -> A1, D7
    12  2dd9 d426d424           	+PUSH32 a1
    13  2ddd d41c               	pei (d7)
    14  2ddf a93d008500209e0f   	+EXPECT '='
    15  2de7 20683b             	jsr eval
    16  2dea 68                 	pla
    17  2deb 851c               	sta d7
    18  2ded 688524688526       	+POP32 a1
    19  2df3 4c6b3a             	jmp assign
    20                          
    21                          ; PRINT [#n,] items: to file n if there's a #n (D_FOUT, for putc), else to the screen
    22                          st_print:
    23  2df6 204c8c             	jsr pfile
    24  2df9 205d2f             	jsr io_peek
    25  2dfc c9cb00             	cmp #TK_USING
    26  2dff d005               	bne @p
    27  2e01 20ff59             	jsr st_using
    28  2e04 800f               	bra @r
    29                          @p:
    30  2e06 641c               	stz d7				; 1: the last item was ; or , (no new line)
    31  2e08 641e               	stz d7+2
    32  2e0a 8015               	bra @l
    33                          @end:
    34  2e0c a51c051e           	+TST32 d7
    35  2e10 d003               	bne @r
    36  2e12 20d30d             	jsr crlf
    37                          @r:
    38  2e15 a0f807e220a90097...	+CLRDB D_FOUT			; output back on the screen
    39  2e20 60                 	rts
    40                          @l:
    41  2e21 205d2f             	jsr io_peek
    42  2e24 f0e6               	beq @end
    43  2e26 c93a00             	cmp #':'
    44  2e29 f0e1               	beq @end
    45  2e2b c9a200             	cmp #TK_ELSE
    46  2e2e f0dc               	beq @end
    47  2e30 a20100             	ldx #1
    48  2e33 861c               	stx d7
    49  2e35 641e               	stz d7+2
    50  2e37 c93b00             	cmp #';'
    51  2e3a d008               	bne @c
    52  2e3c e634d002e636       	+INC32 a5
    53  2e42 80dd               	bra @l
    54                          @c:
    55  2e44 c92c00             	cmp #','
    56  2e47 d04a               	bne @t
    57  2e49 e634d002e636       	+INC32 a5
    58  2e4f a0f807b73829ff00   	+LDDB D_FOUT
    59  2e57 d019               	bne @fz
    60                          @z:
    61  2e59 20d80d             	jsr space			; to the next 14 column zone
    62  2e5c af14fc1b           	lda IO_CON_CURSORH
    63  2e60 29ff00             	and #$00ff
    64                          @m:
    65  2e63 c90e00             	cmp #14
    66  2e66 9005               	bcc @mz
    67  2e68 e90e00             	sbc #14
    68  2e6b 80f6               	bra @m
    69                          @mz:
    70  2e6d aa                 	tax
    71  2e6e d0e9               	bne @z
    72  2e70 80af               	bra @l
    73                          @fz:
    74  2e72 20898c             	jsr outcol			; a file: 14 - column MOD 14 spaces
    75  2e75 a500               	lda d0
    76                          @fm:
    77  2e77 c90e00             	cmp #14
    78  2e7a 9005               	bcc @fmz
    79  2e7c e90e00             	sbc #14
    80  2e7f 80f6               	bra @fm
    81                          @fmz:
    82  2e81 49ffff             	eor #$ffff
    83  2e84 38                 	sec
    84  2e85 690e00             	adc #14
    85  2e88 8504               	sta d1
    86                          @fzl:
    87  2e8a 20d80d             	jsr space
    88  2e8d c604               	dec d1
    89  2e8f d0f9               	bne @fzl
    90  2e91 808e               	bra @l
    91                          @t:
    92  2e93 c9c900             	cmp #TK_TAB
    93  2e96 d017               	bne @s
    94  2e98 e634d002e636       	+INC32 a5
    95  2e9e 20ef2e             	jsr parenbytep			; TAB(0) is the first column
    96                          @tl:
    97  2ea1 20898c             	jsr outcol
    98  2ea4 a500               	lda d0
    99  2ea6 c504               	cmp d1
   100  2ea8 b021               	bcs @gl
   101  2eaa 20d80d             	jsr space
   102  2ead 80f2               	bra @tl
   103                          @s:
   104  2eaf c9ca00             	cmp #TK_SPC
   105  2eb2 d01a               	bne @e
   106  2eb4 e634d002e636       	+INC32 a5
   107  2eba 20ef2e             	jsr parenbytep
   108                          @sl:
   109  2ebd a504               	lda d1
   110  2ebf 29ff00             	and #$00ff
   111  2ec2 f007               	beq @gl
   112  2ec4 20d80d             	jsr space
   113  2ec7 c604               	dec d1
   114  2ec9 80f2               	bra @sl
   115                          @gl:
   116  2ecb 8253ff             	brl @l
   117                          @e:
   118  2ece 20f72e             	jsr evalp
   119  2ed1 20202f             	jsr printva
   120  2ed4 641c               	stz d7
   121  2ed6 641e               	stz d7+2
   122  2ed8 8246ff             	brl @l
   123                          
   124                          ; ( byte expression ) -> D1
   125                          parenbyte:
   126  2edb a928008500209e0f   	+EXPECT '('
   127  2ee3 20a77f             	jsr evalbyte
   128  2ee6 a929008500209e0f   	+EXPECT ')'
   129  2eee 60                 	rts
   130                          
   131                          ; parenbyte while printing to a file: as evalp
   132                          parenbytep:
   133  2eef 20082f             	jsr io_fsave
   134  2ef2 20db2e             	jsr parenbyte
   135  2ef5 8006               	bra io_frest
   136                          
   137                          ; eval while printing (PRINT, WRITE): the expression could call a function that prints
   138                          ; (to the screen or another file), so D_FOUT is 0 while it runs and put back after it
   139                          evalp:
   140  2ef7 20082f             	jsr io_fsave
   141  2efa 20683b             	jsr eval
   142                          	; fall into io_frest
   143                          
   144                          ; (branch here) D_FOUT = what io_fsave kept on the stack, then return
   145                          io_frest:
   146  2efd 68                 	pla
   147  2efe a0f807e2209738c2...	+STDB D_FOUT
   148  2f07 60                 	rts
   149                          
   150                          ; D_FOUT on the stack (under the return address: the caller pulls it with io_frest), then 0
   151                          io_fsave:
   152  2f08 a0f807b73829ff00   	+LDDB D_FOUT
   153  2f10 aa                 	tax
   154  2f11 68                 	pla
   155  2f12 da                 	phx
   156  2f13 48                 	pha
   157  2f14 a0f807e220a90097...	+CLRDB D_FOUT
   158  2f1f 60                 	rts
   159                          
   160                          ; print VA: strings as they are, numbers with a space (or -) in front and a space after
   161                          printva:
   162  2f20 a08000b738         	+LDD D_VA
   163  2f25 c90300             	cmp #T_STR
   164  2f28 d01d               	bne @n
   165  2f2a a08400b7388520c8...	+LDD32 D_VA+4, a0
   166  2f37 a08800b7388504c8...	+LDD32 D_VA+8, d1
   167  2f44 4c6a0e             	jmp putn
   168                          @n:
   169  2f47 206a77             	jsr numtext			; -> A0
   170  2f4a a720               	lda [a0]
   171  2f4c 29ff00             	and #$00ff
   172  2f4f c92d00             	cmp #'-'
   173  2f52 f003               	beq @p
   174  2f54 20d80d             	jsr space
   175                          @p:
   176  2f57 201f0e             	jsr puts
   177  2f5a 4cd80d             	jmp space
   178                          
   179                          ; peek, -> A = the character (high byte 0), Z set at the end of the line
   180                          io_peek:
   181  2f5d 208d0f             	jsr peek
   182  2f60 a500               	lda d0
   183  2f62 29ff00             	and #$00ff
   184  2f65 60                 	rts
   185                          
   186                          ; peeka0 (skip spaces at A0) for the text at A3: A0 = A3 first
   187                          io_pka3:
   188  2f66 a52c8520a52e8522   	+MOV32 a3, a0
   189                          ; skip spaces at A0 -> A = the next byte (high byte 0), Z set if it's 0. keeps all but A0
   190                          io_pka0:
   191  2f6e a720               	lda [a0]
   192  2f70 29ff00             	and #$00ff
   193  2f73 c92000             	cmp #' '
   194  2f76 d008               	bne @r
   195  2f78 e620d002e622       	+INC32 a0
   196  2f7e 80ee               	bra io_pka0
   197                          @r:
   198  2f80 29ff00             	and #$00ff			; Z
   199  2f83 60                 	rts
   200                          
   201                          ; ---------------------------------------------------------------- INPUT, LINE INPUT
   202                          
   203                          ; an optional "prompt" followed by ; or , : print it. carry set if it ended with a comma
   204                          io_prompt:
   205  2f84 205d2f             	jsr io_peek
   206  2f87 c92200             	cmp #'"'
   207  2f8a d01e               	bne @n
   208  2f8c 20683b             	jsr eval			; the prompt
   209  2f8f 20202f             	jsr printva
   210  2f92 205d2f             	jsr io_peek
   211  2f95 c92c00             	cmp #','
   212  2f98 d008               	bne @s
   213  2f9a e634d002e636       	+INC32 a5
   214  2fa0 38                 	sec
   215  2fa1 60                 	rts
   216                          @s:
   217  2fa2 a93b008500209e0f   	+EXPECT ';'
   218                          @n:
   219  2faa 18                 	clc
   220  2fab 60                 	rts
   221                          
   222                          ; Ctrl-Z in INPUT / LINE INPUT
   223                          io_brk:
   224  2fac a02c00b7388534c8...	+LDD32 D_STMT, a5
   225  2fb9 4c0821             	jmp do_break
   226                          
   227                          st_input:
   228  2fbc 205d2f             	jsr io_peek
   229  2fbf c92300             	cmp #'#'
   230  2fc2 d003               	bne @nf
   231  2fc4 4cd692             	jmp st_finput
   232                          @nf:
   233  2fc7 a04c00a5349738c8...	+STD32 a5, D_INSAVE
   234                          @again:
   235  2fd4 20842f             	jsr io_prompt
   236  2fd7 b006               	bcs @read
   237  2fd9 20f00d             	jsr pstr
   238  2fdc 3f2000             	!tx "? ",0
   239                          @read:
   240  2fdf d436d434           	+PUSH32 a5
   241  2fe3 20ec0e             	jsr inputline
   242  2fe6 a500               	lda d0
   243  2fe8 30c2               	bmi io_brk
   244  2fea 688534688536       	+POP32 a5
   245  2ff0 a520852ca522852e   	+MOV32 a0, a3			; the typed line
   246                          @var:
   247  2ff8 d42ed42c           	+PUSH32 a3
   248  2ffc 20d038             	jsr target			; -> A1, D7
   249  2fff 68852c68852e       	+POP32 a3
   250  3005 a52c8520a52e8522   	+MOV32 a3, a0
   251  300d 20ca30             	jsr field			; -> A0 = text, D1 = length, A3 after the field (keeps A1, D7)
   252  3010 207530             	jsr io_val
   253  3013 d03b               	bne @redo
   254  3015 d42ed42c           	+PUSH32 a3
   255  3019 206b3a             	jsr assign
   256  301c 68852c68852e       	+POP32 a3
   257  3022 205d2f             	jsr io_peek
   258  3025 c92c00             	cmp #','
   259  3028 d00d               	bne @done
   260  302a e634d002e636       	+INC32 a5
   261  3030 20662f             	jsr io_pka3
   262  3033 f01b               	beq @redo			; not enough typed
   263  3035 80c1               	bra @var
   264                          @done:
   265  3037 20662f             	jsr io_pka3
   266  303a f013               	beq @r
   267  303c 20f00d             	jsr pstr
   268  303f 3f45787472612069...	!tx "?Extra ignored",13,0
   269                          @r:
   270  304f 60                 	rts
   271                          @redo:
   272  3050 20f00d             	jsr pstr
   273  3053 3f5265646f206672...	!tx "?Redo from start",13,0
   274  3065 a04c00b7388534c8...	+LDD32 D_INSAVE, a5
   275  3072 825fff             	brl @again
   276                          
   277                          ; the text at A0 (length D1) into VA for a variable of kind D7: a string as it is, or a
   278                          ; number (strnum). Z set if fine, clear if the text isn't a number. keeps A1, A3, D7
   279                          io_val:
   280  3075 a51c               	lda d7
   281  3077 c90400             	cmp #K_STR
   282  307a f029               	beq io_vstr
   283  307c a5048500a5068502   	+MOV32 d1, d0
   284  3084 d426d424           	+PUSH32 a1
   285  3088 d42ed42c           	+PUSH32 a3
   286  308c d41c               	pei (d7)
   287  308e 20127a             	jsr strnum
   288  3091 68                 	pla
   289  3092 851c               	sta d7
   290  3094 68852c68852e       	+POP32 a3
   291  309a 688524688526       	+POP32 a1
   292  30a0 a5000502           	+TST32 d0
   293  30a4 60                 	rts
   294                          ; VA = the string at A0, length D1. Z set
   295                          io_vstr:
   296  30a5 a08400             	ldy #D_VA+4
   297  30a8 a520               	lda a0
   298  30aa 9738               	sta [a6],y
   299  30ac c8                 	iny
   300  30ad c8                 	iny
   301  30ae a522               	lda a0+2
   302  30b0 9738               	sta [a6],y
   303  30b2 c8                 	iny
   304  30b3 c8                 	iny
   305  30b4 a504               	lda d1
   306  30b6 9738               	sta [a6],y
   307  30b8 c8                 	iny
   308  30b9 c8                 	iny
   309  30ba a506               	lda d1+2
   310  30bc 9738               	sta [a6],y
   311  30be a90300             	lda #T_STR
   312  30c1 a080009738         	+STD D_VA
   313  30c6 a90000             	lda #0
   314  30c9 60                 	rts
   315                          
   316                          ; the next field of an INPUT line at A0: a quoted string, or text up to a comma (spaces
   317                          ; around it removed). -> A0 = start, D1 = length, A3 = after it (and after its comma)
   318                          field:
   319  30ca 206e2f             	jsr io_pka0
   320  30cd c92200             	cmp #'"'
   321  30d0 d00e               	bne @u
   322  30d2 e620d002e622       	+INC32 a0
   323  30d8 200731             	jsr io_scanq
   324  30db 206e2f             	jsr io_pka0
   325  30de 8006               	bra @comma
   326                          @u:
   327  30e0 a92c00             	lda #','
   328  30e3 203631             	jsr io_scanu
   329                          @comma:
   330  30e6 a720               	lda [a0]
   331  30e8 29ff00             	and #$00ff
   332  30eb c92c00             	cmp #','
   333  30ee d006               	bne @r
   334  30f0 e620d002e622       	+INC32 a0
   335                          @r:
   336  30f6 a520852ca522852e   	+MOV32 a0, a3
   337  30fe a5288520a52a8522   	+MOV32 a2, a0
   338  3106 60                 	rts
   339                          
   340                          ; A0 just after an opening quote: A2 = A0, D1 = the length up to the closing quote (or the
   341                          ; end of the line), A0 after the closing quote (or at the zero)
   342                          io_scanq:
   343  3107 a5208528a522852a   	+MOV32 a0, a2
   344  310f a00000             	ldy #0
   345                          @l:
   346  3112 b728               	lda [a2],y
   347  3114 29ff00             	and #$00ff
   348  3117 f00a               	beq @e
   349  3119 c8                 	iny
   350  311a c92200             	cmp #'"'
   351  311d d0f3               	bne @l
   352  311f 98                 	tya
   353  3120 3a                 	dec
   354  3121 8001               	bra @s
   355                          @e:
   356  3123 98                 	tya
   357                          @s:
   358  3124 8504               	sta d1
   359  3126 6406               	stz d1+2
   360                          ; A0 = A2 + Y
   361                          io_a0y:
   362  3128 98                 	tya
   363  3129 18                 	clc
   364  312a 6528               	adc a2
   365  312c 8520               	sta a0
   366  312e a52a               	lda a2+2
   367  3130 690000             	adc #0
   368  3133 8522               	sta a0+2
   369  3135 60                 	rts
   370                          
   371                          ; text at A0 up to a zero, a comma or the character A: A2 = A0, A0 at the end, D1 = the
   372                          ; length without the spaces at the end
   373                          io_scanu:
   374  3136 8580               	sta io_stop
   375  3138 a5208528a522852a   	+MOV32 a0, a2
   376  3140 a00000             	ldy #0
   377                          @l:
   378  3143 b728               	lda [a2],y
   379  3145 29ff00             	and #$00ff
   380  3148 f00c               	beq @e
   381  314a c92c00             	cmp #','
   382  314d f007               	beq @e
   383  314f c580               	cmp io_stop
   384  3151 f003               	beq @e
   385  3153 c8                 	iny
   386  3154 80ed               	bra @l
   387                          @e:
   388  3156 202831             	jsr io_a0y
   389                          @t:
   390  3159 98                 	tya				; trim spaces off the end
   391  315a f00c               	beq @z
   392  315c 88                 	dey
   393  315d b728               	lda [a2],y
   394  315f 29ff00             	and #$00ff
   395  3162 c92000             	cmp #' '
   396  3165 f0f2               	beq @t
   397  3167 c8                 	iny
   398                          @z:
   399  3168 8404               	sty d1
   400  316a 6406               	stz d1+2
   401  316c 60                 	rts
   402                          
   403                          ; LINE INPUT ["prompt";] string variable: the whole line
   404                          st_line:
   405  316d 205d2f             	jsr io_peek
   406  3170 c98400             	cmp #TK_INPUT
   407  3173 f003               	beq @i
   408  3175 4c6d46             	jmp st_gline
   409                          @i:
   410  3178 e634d002e636       	+INC32 a5
   411  317e 205d2f             	jsr io_peek
   412  3181 c92300             	cmp #'#'
   413  3184 d003               	bne @nf
   414  3186 4cc993             	jmp st_flinput
   415                          @nf:
   416  3189 20842f             	jsr io_prompt
   417  318c 20d038             	jsr target
   418  318f a51c               	lda d7
   419  3191 c90400             	cmp #K_STR
   420  3194 d03c               	bne @tm
   421  3196 d426d424           	+PUSH32 a1
   422  319a d436d434           	+PUSH32 a5
   423  319e 20ec0e             	jsr inputline
   424  31a1 a500               	lda d0
   425  31a3 1003               	bpl @ok
   426  31a5 4cac2f             	jmp io_brk
   427                          @ok:
   428  31a8 688534688536       	+POP32 a5
   429  31ae 688524688526       	+POP32 a1
   430  31b4 a00000             	ldy #0
   431                          @len:
   432  31b7 b720               	lda [a0],y
   433  31b9 29ff00             	and #$00ff
   434  31bc f003               	beq @le
   435  31be c8                 	iny
   436  31bf 80f6               	bra @len
   437                          @le:
   438  31c1 8404               	sty d1
   439  31c3 6406               	stz d1+2
   440  31c5 20a530             	jsr io_vstr
   441  31c8 a90400             	lda #K_STR
   442  31cb 851c               	sta d7
   443  31cd 641e               	stz d7+2
   444  31cf 4c6b3a             	jmp assign
   445                          @tm:
   446  31d2 a903004c681c       	+ERROR E_TM
   447                          
   448                          ; ---------------------------------------------------------------- READ, DATA, RESTORE
   449                          
   450                          st_read:
   451                          @l:
   452  31d8 20d038             	jsr target			; -> A1, D7
   453  31db d426d424           	+PUSH32 a1
   454  31df d41c               	pei (d7)
   455  31e1 202632             	jsr dataitem			; -> A0, D1
   456  31e4 68                 	pla
   457  31e5 851c               	sta d7
   458  31e7 688524688526       	+POP32 a1
   459  31ed 207530             	jsr io_val
   460  31f0 d014               	bne @sn
   461  31f2 206b3a             	jsr assign
   462  31f5 205d2f             	jsr io_peek
   463  31f8 c92c00             	cmp #','
   464  31fb d008               	bne @r
   465  31fd e634d002e636       	+INC32 a5
   466  3203 80d3               	bra @l
   467                          @r:
   468  3205 60                 	rts
   469                          @sn:
   470  3206 a03400b7388540c8...	+LDD32 D_DATLIN, t0		; the error is in the DATA line
   471  3213 a02800a5409738c8...	+STD32 t0, D_CURLIN
   472  3220 a900004c681c       	+ERROR E_SN
   473                          
   474                          ; the next DATA item -> A0 = text, D1 = length
   475                          dataitem:
   476  3226 a03800b7388520c8...	+LDD32 D_DATPTR, a0
   477  3233 a03400b7388524c8...	+LDD32 D_DATLIN, a1
   478  3240 a05a00b73829ff00   	+LDDB D_DATIN
   479  3248 f015               	beq @search
   480  324a c90100             	cmp #1
   481  324d f035               	beq @item
   482  324f 206e2f             	jsr io_pka0			; after an item: a comma, or the end of the statement
   483  3252 c92c00             	cmp #','
   484  3255 d008               	bne @search
   485  3257 e620d002e622       	+INC32 a0
   486  325d 8025               	bra @item
   487                          @search:
   488  325f a724               	lda [a1]			; no program at all
   489  3261 f069               	beq @od
   490                          @sl:
   491  3263 206e2f             	jsr io_pka0
   492  3266 f00d               	beq @next
   493  3268 c93a00             	cmp #':'
   494  326b f008               	beq @next
   495  326d c98300             	cmp #TK_DATA
   496  3270 f00c               	beq @found
   497  3272 20fe0f             	jsr skipstmt
   498                          @next:
   499  3275 205010             	jsr nextstmt
   500  3278 a500               	lda d0
   501  327a 3050               	bmi @od
   502  327c 80e5               	bra @sl
   503                          @found:
   504  327e e620d002e622       	+INC32 a0
   505                          @item:
   506  3284 206e2f             	jsr io_pka0
   507  3287 c92200             	cmp #'"'
   508  328a d00b               	bne @u
   509  328c e620d002e622       	+INC32 a0
   510  3292 200731             	jsr io_scanq
   511  3295 8006               	bra @save
   512                          @u:
   513  3297 a93a00             	lda #':'
   514  329a 203631             	jsr io_scanu
   515                          @save:
   516  329d a03800a5209738c8...	+STD32 a0, D_DATPTR
   517  32aa a03400a5249738c8...	+STD32 a1, D_DATLIN
   518  32b7 a90200             	lda #2
   519  32ba a05a00e2209738c2...	+STDB D_DATIN
   520  32c3 a5288520a52a8522   	+MOV32 a2, a0
   521  32cb 60                 	rts
   522                          @od:
   523  32cc a909004c681c       	+ERROR E_OD
   524                          
   525                          ; RESTORE [line]
   526                          st_restore:
   527  32d2 208d0f             	jsr peek
   528  32d5 20e10f             	jsr isjump
   529  32d8 b00f               	bcs @top
   530  32da 20d405             	jsr jumpline
   531  32dd 20e40a             	jsr findline
   532  32e0 a5040506           	+TST32 d1
   533  32e4 f015               	beq @us
   534  32e6 4c0f0d             	jmp restore_at
   535                          @top:
   536  32e9 18a5386900408520...	+LEAD D_SIZE, a0
   537  32f8 4c0f0d             	jmp restore_at
   538                          @us:
   539  32fb a902004c681c       	+ERROR E_US
   540                          
   541                          ; ---------------------------------------------------------------- DIM
   542                          
   543                          ; the SUBBLK bytes on the stack (as the caller sees them at S+1) are at A2 (bank 0)
   544                          st_dim:
   545  3301 20e334             	jsr getname
   546  3304 a734               	lda [a5]
   547  3306 29ff00             	and #$00ff
   548  3309 c92800             	cmp #'('
   549  330c d054               	bne @sn
   550  330e 3b                 	tsc
   551  330f 38                 	sec
   552  3310 e94800             	sbc #SUBBLK
   553  3313 1b                 	tcs
   554  3314 20ed37             	jsr subscripts			; -> D6 = number of dimensions, the largest indexes at S+1
   555  3317 206e33             	jsr io_sub
   556  331a a618               	ldx d6
   557  331c a00000             	ldy #0
   558                          @c:
   559  331f 18                 	clc				; counts are one more than the largest index
   560  3320 b728               	lda [a2],y
   561  3322 690100             	adc #1
   562  3325 9728               	sta [a2],y
   563  3327 c8                 	iny
   564  3328 c8                 	iny
   565  3329 b728               	lda [a2],y
   566  332b 690000             	adc #0
   567  332e 9728               	sta [a2],y
   568  3330 c8                 	iny
   569  3331 c8                 	iny
   570  3332 ca                 	dex
   571  3333 d0ea               	bne @c
   572  3335 a51c               	lda d7
   573  3337 098000             	ora #$80
   574  333a 851c               	sta d7
   575  333c 20c035             	jsr findvar
   576  333f a5200522           	+TST32 a0
   577  3343 d023               	bne @dd
   578  3345 206e33             	jsr io_sub
   579  3348 20ac39             	jsr makearray
   580  334b 3b                 	tsc
   581  334c 18                 	clc
   582  334d 694800             	adc #SUBBLK
   583  3350 1b                 	tcs
   584  3351 205d2f             	jsr io_peek
   585  3354 c92c00             	cmp #','
   586  3357 d008               	bne @r
   587  3359 e634d002e636       	+INC32 a5
   588  335f 80a0               	bra st_dim
   589                          @r:
   590  3361 60                 	rts
   591                          @sn:
   592  3362 a900004c681c       	+ERROR E_SN
   593                          @dd:
   594  3368 a90b004c681c       	+ERROR E_DD
   595                          
   596                          ; A2 = the caller's S+1 (S+3 here)
   597                          io_sub:
   598  336e 3b                 	tsc
   599  336f 1a                 	inc
   600  3370 1a                 	inc
   601  3371 1a                 	inc
   602  3372 8528               	sta a2
   603  3374 642a               	stz a2+2
   604  3376 60                 	rts
   605                          
   606                          ; ---------------------------------------------------------------- LOMEM, HIMEM
   607                          
   608                          ; HIMEM address: the last byte the variables can use. Clears the variables
   609                          st_himem:
   610  3377 209d7f             	jsr evaladdr
   611  337a a5048500a5068502   	+MOV32 d1, d0
   612  3382 a502c91700d005a5...	+CMPI32 BASTOP, d0		; (below the file buffers)
   613  338e b052               	bcs io_fc
   614  3390 a01000b7388508c8...	+LDD32 D_PRGEND, d2
   615  339d 18a5086900048508...	+ADDI32 1024, d2
   616  33ac a502c50ad004a500...	+CMP32 d2, d0
   617  33b6 902a               	bcc io_fc
   618  33b8 a00800a5009738c8...	+STD32 d0, D_HIMEM
   619  33c5 e600d002e602       	+INC32 d0
   620  33cb a500               	lda d0
   621  33cd 29feff             	and #$fffe
   622  33d0 8500               	sta d0
   623  33d2 a00c00a5009738c8...	+STD32 d0, D_MEMTOP
   624  33df 4cb20c             	jmp clear_all
   625                          io_fc:
   626  33e2 a906004c681c       	+ERROR E_FC
   627                          
   628                          ; LOMEM address: use the BASIC buffer there, or start a new empty one there
   629                          st_lomem:
   630  33e8 209d7f             	jsr evaladdr
   631  33eb a5048500a5068502   	+MOV32 d1, d0
   632  33f3 a500               	lda d0
   633  33f5 4a                 	lsr
   634  33f6 b0ea               	bcs io_fc
   635  33f8 a502c90100d005a5...	+CMPI32 DEF_LOMEM, d0
   636  3404 90dc               	bcc io_fc
   637  3406 20f88d             	jsr closeall			; (the files belong to this block)
   638  3409 d43ad438           	+PUSH32 a6
   639  340d a5008538a502853a   	+MOV32 d0, a6
   640  3415 206102             	jsr checkblock
   641  3418 f07a               	beq @use
   642                          	; nothing there: a new buffer, up to the same HIMEM (or the default HIMEM if the
   643                          	; current one is below the new buffer)
   644  341a a301               	lda 1,s
   645  341c 8520               	sta a0
   646  341e a303               	lda 3,s
   647  3420 8522               	sta a0+2
   648  3422 a00800             	ldy #D_HIMEM
   649  3425 b720               	lda [a0],y
   650  3427 8500               	sta d0
   651  3429 c8                 	iny
   652  342a c8                 	iny
   653  342b b720               	lda [a0],y
   654  342d 8502               	sta d0+2
   655  342f a502c91700d005a5...	+CMPI32 BASTOP, d0
   656  343b 900a               	bcc @hb
   657  343d a9ffff8500a91600...	+LDI32 DEF_HIMEM, d0
   658                          @hb:
   659  3447 a5388504a53a8506   	+MOV32 a6, d1
   660  344f 18a5046900448504...	+ADDI32 D_SIZE+1024, d1
   661  345e a502c506d004a500...	+CMP32 d1, d0
   662  3468 b01f               	bcs @hm
   663  346a a9ffff8500a91600...	+LDI32 DEF_HIMEM, d0
   664  3474 a502c506d004a500...	+CMP32 d1, d0
   665  347e b009               	bcs @hm
   666  3480 68853868853a       	+POP32 a6
   667  3486 8259ff             	brl io_fc
   668                          @hm:
   669  3489 205d03             	jsr setup
   670  348c 20920c             	jsr do_new
   671  348f 68                 	pla
   672  3490 68                 	pla
   673  3491 4c3704             	jmp ready
   674                          @use:
   675  3494 68                 	pla
   676  3495 68                 	pla
   677  3496 a538               	lda a6
   678  3498 8f001000           	sta+3 BPTR
   679  349c a53a               	lda a6+2
   680  349e 8f021000           	sta+3 BPTR+2
   681  34a2 204d03             	jsr nofiles			; (closed with the old block: none of its files are open)
   682  34a5 a05207e220a90097...	+CLRDB D_LBLOK
   683  34b0 20bc02             	jsr checkprog
   684  34b3 f003               	beq @ok
   685  34b5 20b20c             	jsr clear_all
   686                          @ok:
   687  34b8 a04000a900009738...	+CLRD32 D_CONTPTR
   688  34c4 18a5386900288520...	+LEAD D_CSTTOP, a0
   689  34d3 a03000a5209738c8...	+STD32 a0, D_CSP
   690  34e0 4c3704             	jmp ready
   691                          

; ******** Source: b816.a
    26                          	; LET, PRINT, INPUT, READ/DATA, DIM, LOMEM/HIMEM

; ******** Source: b816expr.a
     1                          ; IML BASIC 65816: module expr (see docs/basic816.md)
     2                          	!al
     3                          	!rl
     4                          
     5                          ; module scratch (good only until a call into another module)
     6                          xp_key		= $80			; .w kind.b | namelen.b << 8: the word at +4 of an entry
     7                          xp_cnt		= $82			; .w
     8                          
     9                          ; ---------------------------------------------------------------- variables
    10                          
    11                          ; parse a name at A5 into D_NAME/D_NAMELEN. D7 = its kind from the suffix
    12                          getname:
    13  34e3 208d0f             	jsr peek
    14  34e6 a500               	lda d0
    15  34e8 29ff00             	and #$00ff
    16  34eb 206735             	jsr xp_alpha
    17  34ee b071               	bcs @sn
    18  34f0 a06000             	ldy #D_NAME
    19                          @l:
    20  34f3 a734               	lda [a5]
    21  34f5 29ff00             	and #$00ff
    22  34f8 206735             	jsr xp_alpha
    23  34fb 9005               	bcc @c
    24  34fd 207435             	jsr xp_digit
    25  3500 b01c               	bcs @sfx
    26                          @c:
    27  3502 c96100             	cmp #'a'			; (crunch made it upper case already, apart from DATA/INPUT text)
    28  3505 9003               	bcc @u
    29  3507 e92000             	sbc #$20
    30                          @u:
    31  350a e634d002e636       	+INC32 a5
    32  3510 c08000             	cpy #D_NAME+32
    33  3513 b04c               	bcs @sn
    34  3515 e220               	+A8
    35  3517 9738               	sta [a6],y
    36  3519 c220               	+A16
    37  351b c8                 	iny
    38  351c 80d5               	bra @l
    39                          @sfx:
    40  351e aa                 	tax				; the character after the name
    41  351f 98                 	tya
    42  3520 38                 	sec
    43  3521 e96000             	sbc #D_NAME
    44  3524 a05e009738         	+STD D_NAMELEN
    45  3529 8a                 	txa
    46  352a a20300             	ldx #K_FLT
    47  352d c92400             	cmp #'$'
    48  3530 d005               	bne @i
    49  3532 a20400             	ldx #K_STR
    50  3535 801f               	bra @t
    51                          @i:
    52  3537 c92500             	cmp #'%'
    53  353a d005               	bne @lg
    54  353c a20100             	ldx #K_INT
    55  353f 8015               	bra @t
    56                          @lg:
    57  3541 c92600             	cmp #'&'
    58  3544 d016               	bne @r
    59  3546 a00100             	ldy #1
    60  3549 b734               	lda [a5],y
    61  354b 29ff00             	and #$00ff
    62  354e c94800             	cmp #'H'			; &H after a name starts a number, not a suffix
    63  3551 f009               	beq @r
    64  3553 a20200             	ldx #K_LONG
    65                          @t:
    66  3556 e634d002e636       	+INC32 a5
    67                          @r:
    68  355c 861c               	stx d7
    69  355e 641e               	stz d7+2
    70  3560 60                 	rts
    71                          @sn:
    72  3561 a900004c681c       	+ERROR E_SN
    73                          
    74                          ; A = a character (high byte 0): carry clear if it's a letter. keeps A, X and Y
    75                          xp_alpha:
    76  3567 48                 	pha
    77  3568 29dfff             	and #$ffdf
    78  356b 38                 	sec
    79  356c e94100             	sbc #'A'
    80  356f c91a00             	cmp #26
    81  3572 68                 	pla
    82  3573 60                 	rts
    83                          
    84                          ; A = a character (high byte 0): carry clear if it's a digit. keeps A, X and Y
    85                          xp_digit:
    86  3574 48                 	pha
    87  3575 38                 	sec
    88  3576 e93000             	sbc #'0'
    89  3579 c90a00             	cmp #10
    90  357c 68                 	pla
    91  357d 60                 	rts
    92                          
    93                          ; xp_key = D7.b | D_NAMELEN.b << 8, t0 = A6+D_NAME-6 (so [t0],y lines up with [entry],y)
    94                          ; -> X = the name length
    95                          xp_mkkey:
    96  357e a05e00b738         	+LDD D_NAMELEN
    97  3583 aa                 	tax
    98  3584 eb                 	xba
    99  3585 8580               	sta xp_key
   100  3587 a51c               	lda d7
   101  3589 29ff00             	and #$00ff
   102  358c 0580               	ora xp_key
   103  358e 8580               	sta xp_key
   104  3590 18a538695a008540...	+LEAD D_NAME-6, t0
   105  359f 60                 	rts
   106                          
   107                          ; the entry at A0: Z set if it's D7/D_NAME (xp_mkkey made the key)
   108                          xp_match:
   109  35a0 a00400             	ldy #4
   110  35a3 b720               	lda [a0],y
   111  35a5 c580               	cmp xp_key
   112  35a7 d016               	bne @r
   113  35a9 eb                 	xba
   114  35aa 29ff00             	and #$00ff
   115  35ad aa                 	tax
   116  35ae a00600             	ldy #6
   117  35b1 e220               	+A8
   118                          @c:
   119  35b3 b720               	lda [a0],y
   120  35b5 d740               	cmp [t0],y
   121  35b7 d004               	bne @x
   122  35b9 c8                 	iny
   123  35ba ca                 	dex
   124  35bb d0f6               	bne @c
   125                          @x:
   126  35bd c220               	+A16
   127                          @r:
   128  35bf 60                 	rts
   129                          
   130                          ; find the variable D_NAME of kind D7 (bit 7 = array) -> A0 entry, or 0 (Z set if 0).
   131                          ; keeps D7
   132                          findvar:
   133  35c0 207e35             	jsr xp_mkkey
   134  35c3 a01407b738c8c817...	+TSTD32 D_FNFRAME
   135  35cc f059               	beq @vars
   136  35ce a51c               	lda d7
   137  35d0 29ff00             	and #$00ff
   138  35d3 c94000             	cmp #$40
   139  35d6 b04f               	bcs @vars
   140  35d8 a01407b7388528c8...	+LDD32 D_FNFRAME, a2
   141                          @fr:
   142  35e5 a00400             	ldy #FN_CNT
   143  35e8 b728               	lda [a2],y
   144  35ea 8582               	sta xp_cnt
   145  35ec 18                 	clc
   146  35ed a528               	lda a2
   147  35ef 691000             	adc #FN_ENT
   148  35f2 8520               	sta a0
   149  35f4 a52a               	lda a2+2
   150  35f6 690000             	adc #0
   151  35f9 8522               	sta a0+2
   152                          @fl:
   153  35fb a582               	lda xp_cnt
   154  35fd f018               	beq @fn
   155  35ff c682               	dec xp_cnt
   156  3601 20a035             	jsr xp_match
   157  3604 f063               	beq @ok				; a parameter: A0 is laid out like a variable
   158  3606 18a5206938008520...	+ADDI32 FN_ESIZE, a0
   159  3615 80e4               	bra @fl
   160                          @fn:
   161  3617 a00200             	ldy #FN_PREV+2			; the next call out
   162  361a b728               	lda [a2],y
   163  361c aa                 	tax
   164  361d a728               	lda [a2]
   165  361f 8528               	sta a2
   166  3621 862a               	stx a2+2
   167  3623 052a               	ora a2+2
   168  3625 d0be               	bne @fr
   169                          @vars:
   170  3627 a01400b7388520c8...	+LDD32 D_VARBOT, a0
   171  3634 a00c00b7388528c8...	+LDD32 D_MEMTOP, a2
   172                          @l:
   173  3641 a522c52ad004a520...	+CMP32 a2, a0
   174  364b b018               	bcs @nf
   175  364d 20a035             	jsr xp_match
   176  3650 f017               	beq @ok
   177  3652 18                 	clc
   178  3653 a520               	lda a0
   179  3655 6720               	adc [a0]
   180  3657 aa                 	tax
   181  3658 a00200             	ldy #2
   182  365b a522               	lda a0+2
   183  365d 7720               	adc [a0],y
   184  365f 8522               	sta a0+2
   185  3661 8620               	stx a0
   186  3663 80dc               	bra @l
   187                          @nf:
   188  3665 64206422           	+CLR32 a0
   189                          @ok:
   190  3669 a5200522           	+TST32 a0
   191  366d 60                 	rts
   192                          
   193                          ; A0 = a variable entry -> A1 = its data (D0 = the name length rounded up to even)
   194                          vardata:
   195  366e a00500             	ldy #5
   196  3671 b720               	lda [a0],y
   197  3673 29ff00             	and #$00ff
   198  3676 1a                 	inc
   199  3677 29feff             	and #$fffe
   200  367a 8500               	sta d0
   201  367c 6402               	stz d0+2
   202  367e 18                 	clc
   203  367f 690600             	adc #6
   204  3682 6520               	adc a0				; (no carry out of the add above)
   205  3684 8524               	sta a1
   206  3686 a522               	lda a0+2
   207  3688 690000             	adc #0
   208  368b 8526               	sta a1+2
   209  368d 60                 	rts
   210                          
   211                          ; sizes of the kinds
   212                          ksize:
   213  368e 0004080a08         	!byte 0,4,8,10,8
   214                          
   215                          ; the scalar D_NAME of kind D7: find it or make it -> A1 data. keeps D7
   216                          scalar:
   217  3693 20c035             	jsr findvar
   218  3696 f003               	beq @new
   219  3698 4c6e36             	jmp vardata
   220                          @new:
   221  369b a51c               	lda d7
   222  369d 29ff00             	and #$00ff
   223  36a0 aa                 	tax
   224  36a1 bd8e36             	lda ksize,x
   225  36a4 29ff00             	and #$00ff
   226  36a7 8518               	sta d6
   227  36a9 641a               	stz d6+2
   228                          	; fall into newvar
   229                          
   230                          ; make a variable D_NAME of kind D7 with D6 bytes of data (even) -> A0 entry, A1 data
   231                          ; (zeroed). Only done when no temporary strings are in use. keeps D7
   232                          newvar:
   233  36ab a05e00b738         	+LDD D_NAMELEN
   234  36b0 1a                 	inc
   235  36b1 29feff             	and #$fffe
   236  36b4 18                 	clc
   237  36b5 690600             	adc #6
   238  36b8 8500               	sta d0
   239  36ba 6402               	stz d0+2
   240  36bc 18a50065188500a5...	+ADD32 d6, d0			; entry size
   241  36c9 20ad37             	jsr @room
   242  36cc 9037               	bcc @ok
   243  36ce a02400b738c8c817...	+TSTD32 D_GARBAGE
   244  36d7 f026               	beq @om
   245  36d9 d402d400           	+PUSH32 d0
   246  36dd d41ad418           	+PUSH32 d6
   247  36e1 d41ed41c           	+PUSH32 d7
   248  36e5 20f37d             	jsr gc
   249  36e8 68851c68851e       	+POP32 d7
   250  36ee 68851868851a       	+POP32 d6
   251  36f4 688500688502       	+POP32 d0
   252  36fa 20ad37             	jsr @room
   253  36fd 9006               	bcc @ok
   254                          @om:
   255  36ff a901004c681c       	+ERROR E_OM
   256                          @ok:
   257                          	; the new entry goes below any temporary strings still in use (an FN body making a
   258                          	; variable while the caller is half way through an expression); its size then covers
   259                          	; them too, so the table can still be walked
   260  3705 a02000b7388520c8...	+LDD32 D_TMPPTR, a0
   261  3712 38a520e5008520a5...	+SUB32 d0, a0
   262  371f a01400b7388504c8...	+LDD32 D_VARBOT, d1
   263  372c 38a504e5208504a5...	+SUB32 a0, d1
   264  3739 a01400a5209738c8...	+STD32 a0, D_VARBOT
   265  3746 a02000a5209738c8...	+STD32 a0, D_TMPPTR
   266  3753 a504               	lda d1
   267  3755 8720               	sta [a0]
   268  3757 a00200             	ldy #2
   269  375a a506               	lda d1+2
   270  375c 9720               	sta [a0],y
   271  375e 207e35             	jsr xp_mkkey			; -> X = the name length
   272  3761 a00400             	ldy #4
   273  3764 a580               	lda xp_key
   274  3766 9720               	sta [a0],y			; kind, name length
   275  3768 a00600             	ldy #6
   276  376b e220               	+A8
   277                          @n:
   278  376d b740               	lda [t0],y
   279  376f 9720               	sta [a0],y
   280  3771 c8                 	iny
   281  3772 ca                 	dex
   282  3773 d0f8               	bne @n
   283  3775 c220               	+A16
   284  3777 206e36             	jsr vardata
   285  377a a5248540a5268542   	+MOV32 a1, t0
   286  3782 a5188544a51a8546   	+MOV32 d6, t1			; bytes to clear
   287  378a a00000             	ldy #0
   288                          @z:
   289  378d a90000             	lda #0
   290  3790 a646               	ldx t1+2
   291  3792 f00c               	beq @lo
   292                          @zk:					; 64K at a time
   293  3794 9740               	sta [t0],y
   294  3796 c8                 	iny
   295  3797 c8                 	iny
   296  3798 d0fa               	bne @zk
   297  379a e642               	inc t0+2
   298  379c c646               	dec t1+2
   299  379e 80ed               	bra @z
   300                          @lo:
   301  37a0 a644               	ldx t1
   302  37a2 f008               	beq @r
   303                          @zl:
   304  37a4 9740               	sta [t0],y
   305  37a6 c8                 	iny
   306  37a7 c8                 	iny
   307  37a8 ca                 	dex
   308  37a9 ca                 	dex
   309  37aa d0f8               	bne @zl
   310                          @r:
   311  37ac 60                 	rts
   312                          @room:					; carry set if D0 bytes don't fit below the variables
   313  37ad a02000b7388504c8...	+LDD32 D_TMPPTR, d1
   314  37ba a01c00             	ldy #D_STRTOP
   315  37bd 38                 	sec
   316  37be a504               	lda d1
   317  37c0 f738               	sbc [a6],y
   318  37c2 8504               	sta d1
   319  37c4 c8                 	iny
   320  37c5 c8                 	iny
   321  37c6 a506               	lda d1+2
   322  37c8 f738               	sbc [a6],y
   323  37ca 8506               	sta d1+2
   324  37cc 38a504e900018504...	+SUBI32 256, d1
   325  37db 900e               	bcc @no
   326  37dd a506c502d004a504...	+CMP32 d0, d1
   327  37e7 9002               	bcc @no
   328  37e9 18                 	clc
   329  37ea 60                 	rts
   330                          @no:
   331  37eb 38                 	sec
   332  37ec 60                 	rts
   333                          
   334                          ; subscripts in parentheses at A5, for the array D_NAME of kind D7. The caller makes
   335                          ; SUBBLK bytes on the stack: the values go there (up to 8, longs, at S+1 for the caller).
   336                          ; D6 = how many. Keeps the name and D7 (expressions in the subscripts can use other
   337                          ; variables). Block: +0 the values, +32 name length, +34 kind, +36 name, +68 count
   338                          SUBBLK		= 72
   339                          subscripts:
   340  37ed a05e00b738         	+LDD D_NAMELEN
   341  37f2 8323               	sta 3+32,s
   342  37f4 a51c               	lda d7
   343  37f6 8325               	sta 3+34,s
   344  37f8 209b38             	jsr xp_blk
   345  37fb a02400             	ldy #36
   346                          @sv:
   347  37fe b744               	lda [t1],y
   348  3800 9740               	sta [t0],y
   349  3802 c8                 	iny
   350  3803 c8                 	iny
   351  3804 c04400             	cpy #68
   352  3807 d0f5               	bne @sv
   353  3809 a90000             	lda #0
   354  380c 8347               	sta 3+68,s
   355  380e e634d002e636       	+INC32 a5			; the (
   356                          @l:
   357  3814 20683b             	jsr eval
   358  3817 18a5386980008520...	+LEAD D_VA, a0
   359  3826 205274             	jsr toint
   360  3829 a5000502           	+TST32 d0
   361  382d d00e               	bne @bs
   362  382f a506               	lda d1+2
   363  3831 c90001             	cmp #$0100
   364  3834 b007               	bcs @bs
   365  3836 a347               	lda 3+68,s
   366  3838 c90800             	cmp #8
   367  383b 9006               	bcc @k
   368                          @bs:
   369  383d a90a004c681c       	+ERROR E_BS
   370                          @k:
   371  3843 209b38             	jsr xp_blk
   372  3846 a347               	lda 3+68,s
   373  3848 0a                 	asl
   374  3849 0a                 	asl
   375  384a a8                 	tay
   376  384b a504               	lda d1
   377  384d 9740               	sta [t0],y
   378  384f c8                 	iny
   379  3850 c8                 	iny
   380  3851 a506               	lda d1+2
   381  3853 9740               	sta [t0],y
   382  3855 a347               	lda 3+68,s
   383  3857 1a                 	inc
   384  3858 8347               	sta 3+68,s
   385  385a 208d0f             	jsr peek
   386  385d e634d002e636       	+INC32 a5
   387  3863 a500               	lda d0
   388  3865 29ff00             	and #$00ff
   389  3868 c92c00             	cmp #','
   390  386b f0a7               	beq @l
   391  386d c92900             	cmp #')'
   392  3870 d023               	bne @sn
   393  3872 a323               	lda 3+32,s
   394  3874 a05e009738         	+STD D_NAMELEN
   395  3879 a325               	lda 3+34,s
   396  387b 851c               	sta d7
   397  387d 209b38             	jsr xp_blk
   398  3880 a02400             	ldy #36
   399                          @rs:
   400  3883 b740               	lda [t0],y
   401  3885 9744               	sta [t1],y
   402  3887 c8                 	iny
   403  3888 c8                 	iny
   404  3889 c04400             	cpy #68
   405  388c d0f5               	bne @rs
   406  388e a347               	lda 3+68,s
   407  3890 8518               	sta d6
   408  3892 641a               	stz d6+2
   409  3894 60                 	rts
   410                          @sn:
   411  3895 a900004c681c       	+ERROR E_SN
   412                          
   413                          ; (called by subscripts only) t0 = subscripts' block on the stack, t1 = A6+D_NAME-36
   414                          xp_blk:
   415  389b 3b                 	tsc
   416  389c 18                 	clc
   417  389d 690500             	adc #5
   418  38a0 8540               	sta t0
   419  38a2 6442               	stz t0+2
   420  38a4 18a538693c008544...	+LEAD D_NAME-36, t1
   421  38b3 60                 	rts
   422                          
   423                          ; D0 = D0 * D1 (the low 32 bits). keeps the other registers
   424                          xp_mullo:
   425  38b4 a5008560a5028562   	+MOV32 d0, rt_x
   426  38bc a5048564a5068566   	+MOV32 d1, rt_y
   427  38c4 20f600             	jsr rt_mulu32
   428  38c7 a5688500a56a8502   	+MOV32 rt_r, d0
   429  38cf 60                 	rts
   430                          
   431                          ; an assignment target at A5 (variable or array element) -> A1 data, D7 kind
   432                          target:
   433  38d0 20e334             	jsr getname
   434  38d3 a734               	lda [a5]
   435  38d5 29ff00             	and #$00ff
   436  38d8 c92800             	cmp #'('
   437  38db f003               	beq @a
   438  38dd 4c9336             	jmp scalar
   439                          @a:
   440  38e0 a90100             	lda #1				; make the array if it isn't there
   441  38e3 8514               	sta d5
   442  38e5 6416               	stz d5+2
   443                          	; fall into arrayref
   444                          
   445                          ; an array element: D_NAME, kind D7, A5 at the (. The array has to have been made with
   446                          ; DIM (D5 isn't used any more)
   447                          ; -> A1 element, D7 kind
   448                          arrayref:
   449  38e7 a514               	lda d5
   450  38e9 48                 	pha
   451  38ea 3b                 	tsc
   452  38eb 38                 	sec
   453  38ec e94800             	sbc #SUBBLK
   454  38ef 1b                 	tcs
   455  38f0 20ed37             	jsr subscripts
   456  38f3 a349               	lda SUBBLK+1,s
   457  38f5 8514               	sta d5
   458  38f7 a51c               	lda d7
   459  38f9 098000             	ora #$80
   460  38fc 851c               	sta d7
   461  38fe 20c035             	jsr findvar
   462  3901 d006               	bne @have
   463  3903 a91a004c681c       	+ERROR E_AN			; no DIM for it
   464                          @have:
   465  3909 206e36             	jsr vardata			; A1 = ndims.w, counts
   466  390c a724               	lda [a1]
   467  390e c518               	cmp d6
   468  3910 f006               	beq @nd
   469                          @bs:
   470  3912 a90a004c681c       	+ERROR E_BS
   471                          @nd:
   472  3918 18a5246902008524...	+ADDI32 2, a1
   473                          	; offset = ((i0 * c1 + i1) * c2 + i2) ...
   474  3927 64006402           	+CLR32 d0
   475  392b 3b                 	tsc
   476  392c 1a                 	inc
   477  392d 8548               	sta t2				; the indexes
   478  392f 644a               	stz t2+2
   479  3931 644c               	stz t3
   480                          @o:
   481  3933 a724               	lda [a1]			; count
   482  3935 8504               	sta d1
   483  3937 a00200             	ldy #2
   484  393a b724               	lda [a1],y
   485  393c 8506               	sta d1+2
   486  393e 18a5246904008524...	+ADDI32 4, a1
   487  394d a44c               	ldy t3				; index
   488  394f b748               	lda [t2],y
   489  3951 8508               	sta d2
   490  3953 c8                 	iny
   491  3954 c8                 	iny
   492  3955 b748               	lda [t2],y
   493  3957 850a               	sta d2+2
   494  3959 a50ac506d004a508...	+CMP32 d1, d2
   495  3963 b0ad               	bcs @bs
   496  3965 20b438             	jsr xp_mullo
   497  3968 18a50065088500a5...	+ADD32 d2, d0
   498  3975 a54c               	lda t3
   499  3977 18                 	clc
   500  3978 690400             	adc #4
   501  397b 854c               	sta t3
   502  397d 4a                 	lsr
   503  397e 4a                 	lsr
   504  397f c518               	cmp d6
   505  3981 d0b0               	bne @o
   506  3983 a51c               	lda d7
   507  3985 297f00             	and #$007f
   508  3988 851c               	sta d7
   509  398a aa                 	tax
   510  398b bd8e36             	lda ksize,x
   511  398e 29ff00             	and #$00ff
   512  3991 8504               	sta d1
   513  3993 6406               	stz d1+2
   514  3995 20b438             	jsr xp_mullo
   515  3998 18a52465008524a5...	+ADD32 d0, a1
   516  39a5 3b                 	tsc
   517  39a6 18                 	clc
   518  39a7 694a00             	adc #SUBBLK+2
   519  39aa 1b                 	tcs
   520  39ab 60                 	rts
   521                          
   522                          ; make array D_NAME of kind D7 (bit 7 set or not) with D6 dimensions, counts at A2
   523                          makearray:
   524  39ac a51c               	lda d7
   525  39ae 098000             	ora #$80
   526  39b1 851c               	sta d7
   527  39b3 a90100             	lda #1				; elements
   528  39b6 8510               	sta d4
   529  39b8 6412               	stz d4+2
   530  39ba 644c               	stz t3
   531                          @t:
   532  39bc a44c               	ldy t3
   533  39be b728               	lda [a2],y
   534  39c0 8564               	sta rt_y
   535  39c2 c8                 	iny
   536  39c3 c8                 	iny
   537  39c4 b728               	lda [a2],y
   538  39c6 8566               	sta rt_y+2
   539  39c8 0564               	ora rt_y
   540  39ca f018               	beq @fc
   541  39cc a5108560a5128562   	+MOV32 d4, rt_x
   542  39d4 20f600             	jsr rt_mulu32
   543  39d7 a56c               	lda rt_r+4
   544  39d9 056e               	ora rt_r+6
   545  39db d007               	bne @fc
   546  39dd a56a               	lda rt_r+2
   547  39df c90001             	cmp #$0100
   548  39e2 9006               	bcc @k
   549                          @fc:
   550  39e4 a906004c681c       	+ERROR E_FC
   551                          @k:
   552  39ea a5688510a56a8512   	+MOV32 rt_r, d4
   553  39f2 a54c               	lda t3
   554  39f4 18                 	clc
   555  39f5 690400             	adc #4
   556  39f8 854c               	sta t3
   557  39fa 4a                 	lsr
   558  39fb 4a                 	lsr
   559  39fc c518               	cmp d6
   560  39fe d0bc               	bne @t
   561  3a00 a51c               	lda d7
   562  3a02 297f00             	and #$007f
   563  3a05 aa                 	tax
   564  3a06 bd8e36             	lda ksize,x
   565  3a09 29ff00             	and #$00ff
   566  3a0c 8504               	sta d1
   567  3a0e 6406               	stz d1+2
   568  3a10 a5108500a5128502   	+MOV32 d4, d0
   569  3a18 20b438             	jsr xp_mullo			; bytes of elements
   570  3a1b d41ad418           	+PUSH32 d6
   571  3a1f d42ad428           	+PUSH32 a2
   572  3a23 a518               	lda d6
   573  3a25 0a                 	asl
   574  3a26 0a                 	asl
   575  3a27 1a                 	inc
   576  3a28 1a                 	inc
   577  3a29 18                 	clc
   578  3a2a 6500               	adc d0
   579  3a2c 8518               	sta d6				; data size
   580  3a2e a502               	lda d0+2
   581  3a30 690000             	adc #0
   582  3a33 851a               	sta d6+2
   583  3a35 20ab36             	jsr newvar
   584  3a38 68852868852a       	+POP32 a2
   585  3a3e 68851868851a       	+POP32 d6
   586  3a44 a518               	lda d6
   587  3a46 8724               	sta [a1]
   588  3a48 18a5246902008524...	+ADDI32 2, a1
   589  3a57 a518               	lda d6
   590  3a59 0a                 	asl
   591  3a5a 0a                 	asl
   592  3a5b 854c               	sta t3
   593  3a5d a00000             	ldy #0
   594                          @c:
   595  3a60 b728               	lda [a2],y
   596  3a62 9724               	sta [a1],y
   597  3a64 c8                 	iny
   598  3a65 c8                 	iny
   599  3a66 c44c               	cpy t3
   600  3a68 d0f6               	bne @c
   601  3a6a 60                 	rts
   602                          
   603                          ; store VA in the variable at A1 of kind D7
   604                          assign:
   605  3a6b a51c               	lda d7
   606  3a6d c90400             	cmp #K_STR
   607  3a70 f079               	beq @str
   608  3a72 a08000b738         	+LDD D_VA
   609  3a77 c90300             	cmp #T_STR
   610  3a7a f07c               	beq @tm
   611  3a7c 18a5386980008520...	+LEAD D_VA, a0
   612  3a8b a51c               	lda d7
   613  3a8d c90300             	cmp #K_FLT
   614  3a90 f03a               	beq @flt
   615  3a92 d426d424           	+PUSH32 a1
   616  3a96 d41ed41c           	+PUSH32 d7
   617  3a9a 205274             	jsr toint
   618  3a9d 68851c68851e       	+POP32 d7
   619  3aa3 688524688526       	+POP32 a1
   620  3aa9 a00000             	ldy #0
   621  3aac a51c               	lda d7
   622  3aae c90100             	cmp #K_INT
   623  3ab1 f00e               	beq @i32
   624  3ab3 a500               	lda d0
   625  3ab5 8724               	sta [a1]
   626  3ab7 a00200             	ldy #2
   627  3aba a502               	lda d0+2
   628  3abc 9724               	sta [a1],y
   629  3abe a00400             	ldy #4
   630                          @i32:
   631  3ac1 a504               	lda d1
   632  3ac3 9724               	sta [a1],y
   633  3ac5 c8                 	iny
   634  3ac6 c8                 	iny
   635  3ac7 a506               	lda d1+2
   636  3ac9 9724               	sta [a1],y
   637  3acb 60                 	rts
   638                          @flt:
   639  3acc d426d424           	+PUSH32 a1
   640  3ad0 20aa74             	jsr toflt
   641  3ad3 68852c68852e       	+POP32 a3
   642  3ad9 18a5386984008520...	+LEAD D_VA+4, a0
   643  3ae8 4c8273             	jmp fcopy
   644                          @str:
   645  3aeb a08000b738         	+LDD D_VA
   646  3af0 c90300             	cmp #T_STR
   647  3af3 d003               	bne @tm
   648  3af5 4c517c             	jmp strassign
   649                          @tm:
   650  3af8 a903004c681c       	+ERROR E_TM
   651                          
   652                          ; load the variable at A1 of kind D7 into VA
   653                          loadvar:
   654  3afe 18a5386980008520...	+LEAD D_VA, a0
   655  3b0d a51c               	lda d7
   656  3b0f c90100             	cmp #K_INT
   657  3b12 f039               	beq @i32
   658  3b14 a20800             	ldx #8
   659  3b17 a00100             	ldy #T_INT
   660  3b1a c90400             	cmp #K_STR
   661  3b1d d003               	bne @nf
   662  3b1f a00300             	ldy #T_STR
   663                          @nf:
   664  3b22 c90300             	cmp #K_FLT
   665  3b25 d006               	bne @cp
   666  3b27 a00200             	ldy #T_FLT
   667  3b2a a20a00             	ldx #10
   668                          @cp:
   669  3b2d 98                 	tya
   670  3b2e 8720               	sta [a0]			; the type
   671  3b30 18a5386984008540...	+LEAD D_VA+4, t0
   672  3b3f a00000             	ldy #0
   673                          @l:
   674  3b42 b724               	lda [a1],y
   675  3b44 9740               	sta [t0],y
   676  3b46 c8                 	iny
   677  3b47 c8                 	iny
   678  3b48 ca                 	dex
   679  3b49 ca                 	dex
   680  3b4a d0f6               	bne @l
   681  3b4c 60                 	rts
   682                          @i32:
   683  3b4d a724               	lda [a1]
   684  3b4f 8504               	sta d1
   685  3b51 a00200             	ldy #2
   686  3b54 b724               	lda [a1],y
   687  3b56 8506               	sta d1+2
   688  3b58 a20000             	ldx #0
   689  3b5b c90080             	cmp #$8000
   690  3b5e 9001               	bcc @p
   691  3b60 ca                 	dex
   692                          @p:
   693  3b61 8600               	stx d0
   694  3b63 8602               	stx d0+2
   695  3b65 4c1f80             	jmp setint
   696                          
   697                          ; ---------------------------------------------------------------- expressions
   698                          
   699                          ; evaluate the expression at A5 into VA
   700                          eval:
   701  3b68 3b                 	tsc
   702  3b69 c90020             	cmp #STKLIMIT
   703  3b6c b006               	bcs ex_xor
   704  3b6e a90e004c681c       	+ERROR E_ST
   705                          
   706                          ex_xor:
   707  3b74 a20000             	ldx #xp_dxor-xp_d
   708  3b77 8021               	bra xp_level
   709                          ex_or:
   710  3b79 a20800             	ldx #xp_dor-xp_d
   711  3b7c 801c               	bra xp_level
   712                          ex_and:
   713  3b7e a21000             	ldx #xp_dand-xp_d
   714  3b81 8017               	bra xp_level
   715                          ex_add:
   716  3b83 a21800             	ldx #xp_dadd-xp_d
   717  3b86 8012               	bra xp_level
   718                          ex_mod:
   719  3b88 a22000             	ldx #xp_dmod-xp_d
   720  3b8b 800d               	bra xp_level
   721                          ex_idiv:
   722  3b8d a22800             	ldx #xp_didiv-xp_d
   723  3b90 8008               	bra xp_level
   724                          ex_mul:
   725  3b92 a23000             	ldx #xp_dmul-xp_d
   726  3b95 8003               	bra xp_level
   727                          ex_pow:
   728  3b97 a23800             	ldx #xp_dpow-xp_d
   729                          	; fall into xp_level
   730                          
   731                          ; a level of binary operators: X = its descriptor in xp_d. left operand, then while one of
   732                          ; the level's operators follows: push VA, the right operand, VA = VB op VA
   733                          xp_level:
   734  3b9a da                 	phx
   735  3b9b fcfd3b             	jsr (xp_d,x)
   736                          @l:
   737  3b9e 208d0f             	jsr peek
   738  3ba1 a301               	lda 1,s
   739  3ba3 aa                 	tax
   740  3ba4 a500               	lda d0
   741  3ba6 29ff00             	and #$00ff
   742  3ba9 8540               	sta t0
   743  3bab bd013c             	lda xp_d+4,x
   744  3bae 29ff00             	and #$00ff
   745  3bb1 c540               	cmp t0
   746  3bb3 f00f               	beq @o1
   747  3bb5 bd033c             	lda xp_d+6,x
   748  3bb8 29ff00             	and #$00ff
   749  3bbb c540               	cmp t0
   750  3bbd d03c               	bne @r
   751  3bbf bd043c             	lda xp_d+7,x
   752  3bc2 8003               	bra @o
   753                          @o1:
   754  3bc4 bd023c             	lda xp_d+5,x
   755                          @o:
   756  3bc7 29ff00             	and #$00ff
   757  3bca 48                 	pha				; the operator
   758  3bcb e634d002e636       	+INC32 a5
   759  3bd1 a08e00b738488888...	+PUSHVA
   760  3bde a313               	lda 16+2+1,s			; the level (under VA and the operator)
   761  3be0 aa                 	tax
   762  3be1 fcff3b             	jsr (xp_d+2,x)
   763  3be4 a09000689738c8c8...	+POPVB
   764  3bf1 68                 	pla
   765  3bf2 8500               	sta d0
   766  3bf4 6402               	stz d0+2
   767  3bf6 204b3f             	jsr binop
   768  3bf9 80a3               	bra @l
   769                          @r:
   770  3bfb fa                 	plx
   771  3bfc 60                 	rts
   772                          
   773                          ; the levels: left operand, right operand, then two operator characters with their
   774                          ; OP_ codes (the same one twice when the level has one operator)
   775                          xp_d:
   776                          xp_dxor:
   777  3bfd 793b793b           	!word ex_or, ex_or
   778  3c01 c60ac60a           	!byte TK_XOR, OP_XOR, TK_XOR, OP_XOR
   779                          xp_dor:
   780  3c05 7e3b7e3b           	!word ex_and, ex_and
   781  3c09 c509c509           	!byte TK_OR, OP_OR, TK_OR, OP_OR
   782                          xp_dand:
   783  3c0d 3d3c3d3c           	!word ex_not, ex_not
   784  3c11 c408c408           	!byte TK_AND, OP_AND, TK_AND, OP_AND
   785                          xp_dadd:
   786  3c15 883b883b           	!word ex_mod, ex_mod
   787  3c19 2b012d02           	!byte '+', OP_ADD, '-', OP_SUB
   788                          xp_dmod:
   789  3c1d 8d3b8d3b           	!word ex_idiv, ex_idiv
   790  3c21 c806c806           	!byte TK_MOD, OP_MOD, TK_MOD, OP_MOD
   791                          xp_didiv:
   792  3c25 923b923b           	!word ex_mul, ex_mul
   793  3c29 5c055c05           	!byte 92, OP_IDIV, 92, OP_IDIV	; backslash
   794                          xp_dmul:
   795  3c2d f73cf73c           	!word ex_neg, ex_neg
   796  3c31 2a032f04           	!byte '*', OP_MUL, '/', OP_DIV
   797                          xp_dpow:
   798  3c35 7f3dfc3c           	!word primary, powarg		; the right side of ^ can have a sign (2^-1)
   799  3c39 5e075e07           	!byte '^', OP_POW, '^', OP_POW
   800                          
   801                          ex_not:
   802  3c3d 208d0f             	jsr peek
   803  3c40 a500               	lda d0
   804  3c42 29ff00             	and #$00ff
   805  3c45 c9c700             	cmp #TK_NOT
   806  3c48 d03a               	bne ex_rel
   807  3c4a e634d002e636       	+INC32 a5
   808  3c50 203d3c             	jsr ex_not
   809  3c53 18a5386980008520...	+LEAD D_VA, a0
   810  3c62 205274             	jsr toint
   811  3c65 a50049ffff8500a5...	+NOT32 d0
   812  3c73 a50449ffff8504a5...	+NOT32 d1
   813  3c81 4c1f80             	jmp setint
   814                          
   815                          ex_rel:
   816  3c84 20833b             	jsr ex_add
   817                          @l:
   818  3c87 208d0f             	jsr peek
   819  3c8a a20000             	ldx #0				; mask
   820  3c8d a500               	lda d0
   821                          @o:
   822  3c8f 29ff00             	and #$00ff
   823  3c92 c93d00             	cmp #'='
   824  3c95 d006               	bne @lt
   825  3c97 8a                 	txa
   826  3c98 090100             	ora #1
   827  3c9b 8014               	bra @n
   828                          @lt:
   829  3c9d c93c00             	cmp #'<'
   830  3ca0 d006               	bne @gt
   831  3ca2 8a                 	txa
   832  3ca3 090200             	ora #2
   833  3ca6 8009               	bra @n
   834                          @gt:
   835  3ca8 c93e00             	cmp #'>'
   836  3cab d00f               	bne @e
   837  3cad 8a                 	txa
   838  3cae 090400             	ora #4
   839                          @n:
   840  3cb1 aa                 	tax
   841  3cb2 e634d002e636       	+INC32 a5
   842  3cb8 a734               	lda [a5]
   843  3cba 80d3               	bra @o
   844                          @e:
   845  3cbc 8a                 	txa
   846  3cbd f031               	beq @r
   847  3cbf c90700             	cmp #7				; <=> isn't an operator
   848  3cc2 f02d               	beq @sn
   849  3cc4 48                 	pha
   850  3cc5 a08e00b738488888...	+PUSHVA
   851  3cd2 20833b             	jsr ex_add
   852  3cd5 a09000689738c8c8...	+POPVB
   853  3ce2 68                 	pla
   854  3ce3 18                 	clc
   855  3ce4 691000             	adc #OP_REL
   856  3ce7 8500               	sta d0
   857  3ce9 6402               	stz d0+2
   858  3ceb 204b3f             	jsr binop
   859  3cee 8097               	bra @l
   860                          @r:
   861  3cf0 60                 	rts
   862                          @sn:
   863  3cf1 a900004c681c       	+ERROR E_SN
   864                          
   865                          ; unary minus binds less tightly than ^ (-2^2 is -4)
   866                          ex_neg:
   867  3cf7 a2973b             	ldx #ex_pow
   868  3cfa 8003               	bra xp_sign
   869                          powarg:					; the right side of ^ can have a sign (2^-1)
   870  3cfc a27f3d             	ldx #primary
   871                          	; fall into xp_sign
   872                          
   873                          ; signs, then the operand: X = the routine for the operand without a sign
   874                          xp_sign:
   875  3cff ca                 	dex
   876  3d00 da                 	phx				; rts goes to it
   877                          @l:
   878  3d01 208d0f             	jsr peek
   879  3d04 a500               	lda d0
   880  3d06 29ff00             	and #$00ff
   881  3d09 c92b00             	cmp #'+'
   882  3d0c d008               	bne @m
   883  3d0e e634d002e636       	+INC32 a5
   884  3d14 80eb               	bra @l
   885                          @m:
   886  3d16 c92d00             	cmp #'-'
   887  3d19 f001               	beq @n
   888  3d1b 60                 	rts				; to the routine
   889                          @n:
   890  3d1c e634d002e636       	+INC32 a5
   891  3d22 a301               	lda 1,s
   892  3d24 aa                 	tax
   893  3d25 e8                 	inx
   894  3d26 20ff3c             	jsr xp_sign
   895  3d29 68                 	pla
   896                          	; fall into negva
   897                          
   898                          ; VA = -VA
   899                          negva:
   900  3d2a a08000b738         	+LDD D_VA
   901  3d2f c90100             	cmp #T_INT
   902  3d32 d032               	bne @f
   903  3d34 18a5386980008520...	+LEAD D_VA, a0
   904  3d43 205274             	jsr toint
   905  3d46 38                 	sec
   906  3d47 a90000             	lda #0
   907  3d4a e504               	sbc d1
   908  3d4c 8504               	sta d1
   909  3d4e a90000             	lda #0
   910  3d51 e506               	sbc d1+2
   911  3d53 8506               	sta d1+2
   912  3d55 a90000             	lda #0
   913  3d58 e500               	sbc d0
   914  3d5a 8500               	sta d0
   915  3d5c a90000             	lda #0
   916  3d5f e502               	sbc d0+2
   917  3d61 8502               	sta d0+2
   918  3d63 4c1f80             	jmp setint
   919                          @f:
   920  3d66 c90200             	cmp #T_FLT
   921  3d69 d00e               	bne @tm
   922  3d6b a08d00             	ldy #D_VA+13			; the sign is the top bit of the last byte
   923  3d6e e220               	+A8
   924  3d70 b738               	lda [a6],y
   925  3d72 4980               	eor #$80
   926  3d74 9738               	sta [a6],y
   927  3d76 c220               	+A16
   928  3d78 60                 	rts
   929                          @tm:
   930  3d79 a903004c681c       	+ERROR E_TM
   931                          
   932                          primary:
   933  3d7f 3b                 	tsc
   934  3d80 c90020             	cmp #STKLIMIT
   935  3d83 9029               	bcc @st
   936  3d85 208d0f             	jsr peek
   937  3d88 a500               	lda d0
   938  3d8a 29ff00             	and #$00ff
   939  3d8d 207435             	jsr xp_digit
   940  3d90 9028               	bcc @num
   941  3d92 c92e00             	cmp #'.'
   942  3d95 f023               	beq @num
   943  3d97 c92600             	cmp #'&'
   944  3d9a f01e               	beq @num
   945  3d9c c92200             	cmp #34
   946  3d9f f031               	beq @str
   947  3da1 c92800             	cmp #'('
   948  3da4 f067               	beq @par
   949  3da6 206735             	jsr xp_alpha
   950  3da9 9073               	bcc @var
   951  3dab 4c523e             	jmp xp_ptok
   952                          @st:
   953  3dae a90e004c681c       	+ERROR E_ST
   954                          @sn:
   955  3db4 a900004c681c       	+ERROR E_SN
   956                          @num:
   957  3dba a5348520a5368522   	+MOV32 a5, a0
   958  3dc2 205578             	jsr parsenum
   959  3dc5 a500               	lda d0
   960  3dc7 30eb               	bmi @sn				; D0 = -1: not a number
   961  3dc9 a5208534a5228536   	+MOV32 a0, a5
   962  3dd1 60                 	rts
   963                          @str:
   964  3dd2 e634d002e636       	+INC32 a5
   965  3dd8 a5348500a5368502   	+MOV32 a5, d0			; the pointer
   966  3de0 a00000             	ldy #0
   967                          @sl:
   968  3de3 b734               	lda [a5],y
   969  3de5 29ff00             	and #$00ff
   970  3de8 f00c               	beq @se
   971  3dea c8                 	iny
   972  3deb c92200             	cmp #34
   973  3dee d0f3               	bne @sl
   974  3df0 88                 	dey				; the closing quote isn't part of it
   975  3df1 8404               	sty d1
   976  3df3 c8                 	iny
   977  3df4 8002               	bra @sz
   978                          @se:
   979  3df6 8404               	sty d1
   980                          @sz:
   981  3df8 6406               	stz d1+2
   982  3dfa 98                 	tya
   983  3dfb 18                 	clc
   984  3dfc 6534               	adc a5
   985  3dfe 8534               	sta a5
   986  3e00 a536               	lda a5+2
   987  3e02 690000             	adc #0
   988  3e05 8536               	sta a5+2
   989  3e07 a90300             	lda #T_STR
   990  3e0a 4cc63e             	jmp xp_setv
   991                          @par:
   992  3e0d e634d002e636       	+INC32 a5
   993  3e13 20683b             	jsr eval
   994  3e16 a92900             	lda #')'
   995  3e19 8500               	sta d0
   996  3e1b 4c9e0f             	jmp expect
   997                          @var:
   998  3e1e 20e334             	jsr getname
   999  3e21 a734               	lda [a5]
  1000  3e23 29ff00             	and #$00ff
  1001  3e26 c92800             	cmp #'('
  1002  3e29 d00a               	bne @scalar
  1003  3e2b 6414               	stz d5
  1004  3e2d 6416               	stz d5+2
  1005  3e2f 20e738             	jsr arrayref
  1006  3e32 4cfe3a             	jmp loadvar
  1007                          @scalar:
  1008  3e35 20c035             	jsr findvar
  1009  3e38 f006               	beq @zero
  1010  3e3a 206e36             	jsr vardata
  1011  3e3d 4cfe3a             	jmp loadvar
  1012                          @zero:
  1013  3e40 18a53869b0008524...	+LEAD D_VZERO, a1		; a variable that doesn't exist yet reads as 0 or ""
  1014  3e4f 4cfe3a             	jmp loadvar
  1015                          
  1016                          ; primary: a token (a function, CALL, LOMEM, HIMEM, FN, a two byte token)
  1017                          xp_ptok:
  1018  3e52 c9cd00             	cmp #TK_FIRSTFN
  1019  3e55 9013               	bcc @kw
  1020  3e57 c9f900             	cmp #TK_LASTFN+1
  1021  3e5a b03a               	bcs @ext
  1022  3e5c e634d002e636       	+INC32 a5
  1023  3e62 e9cc00             	sbc #TK_FIRSTFN-1		; carry is clear
  1024  3e65 0a                 	asl
  1025  3e66 aa                 	tax
  1026  3e67 7cf33e             	jmp (fntab,x)
  1027                          @kw:
  1028  3e6a e634d002e636       	+INC32 a5
  1029  3e70 c9a400             	cmp #TK_CALL
  1030  3e73 d003               	bne @k1
  1031  3e75 4ca785             	jmp fn_call
  1032                          @k1:
  1033  3e78 c9ad00             	cmp #TK_LOMEM
  1034  3e7b d003               	bne @k2
  1035  3e7d 4c8785             	jmp fn_lomem
  1036                          @k2:
  1037  3e80 c9ae00             	cmp #TK_HIMEM
  1038  3e83 d003               	bne @k3
  1039  3e85 4c9285             	jmp fn_himem
  1040                          @k3:
  1041  3e88 c9cc00             	cmp #TK_FN
  1042  3e8b d003               	bne @sn
  1043  3e8d 4c5e52             	jmp fn_user
  1044                          @sn:
  1045  3e90 a900004c681c       	+ERROR E_SN
  1046                          ; a two byte token in an expression
  1047                          @ext:
  1048  3e96 c9ff00             	cmp #TK_EXT
  1049  3e99 d0f5               	bne @sn
  1050  3e9b e634d002e636       	+INC32 a5
  1051  3ea1 a734               	lda [a5]
  1052  3ea3 29ff00             	and #$00ff
  1053  3ea6 e634d002e636       	+INC32 a5
  1054  3eac c91300             	cmp #TX_TEXTWIDTH
  1055  3eaf d003               	bne @x1
  1056  3eb1 4c2273             	jmp fn_textwidth
  1057                          @x1:
  1058  3eb4 c90200             	cmp #TX_FIRSTFN
  1059  3eb7 90d7               	bcc @sn
  1060  3eb9 c90c00             	cmp #TX_LASTFN+1
  1061  3ebc b0d2               	bcs @sn
  1062  3ebe e90100             	sbc #TX_FIRSTFN-1		; carry is clear
  1063  3ec1 0a                 	asl
  1064  3ec2 aa                 	tax
  1065  3ec3 7cdf3e             	jmp (fntab2,x)
  1066                          
  1067                          
  1068                          ; VA = type A, data D0:D1 (8 bytes)
  1069                          xp_setv:
  1070  3ec6 a08000             	ldy #D_VA
  1071  3ec9 9738               	sta [a6],y
  1072  3ecb a20000             	ldx #0
  1073  3ece a08400             	ldy #D_VA+4
  1074                          @l:
  1075  3ed1 b500               	lda d0,x
  1076  3ed3 9738               	sta [a6],y
  1077  3ed5 c8                 	iny
  1078  3ed6 c8                 	iny
  1079  3ed7 e8                 	inx
  1080  3ed8 e8                 	inx
  1081  3ed9 e00800             	cpx #8
  1082  3edc d0f3               	bne @l
  1083  3ede 60                 	rts
  1084                          
  1085                          fntab2:
  1086  3edf 7883ea82f882ff82...	!word fn_time,fn_tyear,fn_tmonth,fn_tdom,fn_tdow,fn_thour,fn_tminute,fn_tsecond
  1087  3eef f1822283           	!word fn_tms,fn_tepoch
  1088                          
  1089                          fntab:
  1090  3ef3 2f817481c781d181...	!word fn_sgn,fn_int,fn_fix,fn_abs,fn_sqr,fn_rnd,fn_log,fn_log
  1091  3f03 14821f8227822f82...	!word fn_log10,fn_exp,fn_sin,fn_cos,fn_tan,fn_atn,fn_asn,fn_acs
  1092  3f13 5182658448856085...	!word fn_pi,fn_root,fn_peek,fn_fre,fn_len,fn_asc,fn_val,fn_chr
  1093  3f23 91862d873c876887...	!word fn_str,fn_left,fn_right,fn_mid,fn_hex,fn_dec,fn_instr
  1094  3f31 578ac78ad98ade8a...	!word fn_string,fn_space,fn_ucase,fn_lcase,fn_inkey,fn_pos,fn_cint,fn_err,fn_erl,fn_rndbyte,fn_irnd
  1095  3f47 0894b294           	!word fn_eof,fn_lof
  1096                          
  1097                          ; ---------------------------------------------------------------- operators
  1098                          
  1099                          ; VA = VB op VA, D0 = the operator (D7 = it too, as on the 68000). The operator stays on
  1100                          ; the stack (3,s in xp_bop) so no callee has to keep D7
  1101                          binop:
  1102  3f4b a500               	lda d0
  1103  3f4d 851c               	sta d7
  1104  3f4f 641e               	stz d7+2
  1105  3f51 48                 	pha
  1106  3f52 20573f             	jsr xp_bop
  1107  3f55 68                 	pla
  1108  3f56 60                 	rts
  1109                          
  1110                          xp_bop:
  1111  3f57 a08000b738         	+LDD D_VA
  1112  3f5c aa                 	tax
  1113  3f5d a09000b738         	+LDD D_VB
  1114  3f62 c90300             	cmp #T_STR
  1115  3f65 d003               	bne @ns
  1116  3f67 4ca140             	jmp @str
  1117                          @ns:
  1118  3f6a e00300             	cpx #T_STR
  1119  3f6d d003               	bne @nt
  1120  3f6f 4cc140             	jmp @tm
  1121                          @nt:
  1122  3f72 8544               	sta t1				; VB's type
  1123  3f74 8640               	stx t0				; VA's
  1124  3f76 a303               	lda 3,s
  1125  3f78 c91000             	cmp #OP_REL
  1126  3f7b b00e               	bcs @mixed
  1127  3f7d aa                 	tax
  1128  3f7e bdda40             	lda xp_cls-1,x
  1129  3f81 29ff00             	and #$00ff
  1130  3f84 f005               	beq @mixed
  1131  3f86 4a                 	lsr
  1132  3f87 b06d               	bcs @float
  1133  3f89 800e               	bra @int
  1134                          @mixed:
  1135  3f8b a540               	lda t0				; + - * and comparisons: integers if both are
  1136  3f8d c90100             	cmp #T_INT
  1137  3f90 d064               	bne @float
  1138  3f92 a544               	lda t1
  1139  3f94 c90100             	cmp #T_INT
  1140  3f97 d05d               	bne @float
  1141                          @int:
  1142  3f99 18a5386990008520...	+LEAD D_VB, a0
  1143  3fa8 205274             	jsr toint
  1144  3fab d402d400           	+PUSH32 d0
  1145  3faf d406d404           	+PUSH32 d1
  1146  3fb3 18a5386980008520...	+LEAD D_VA, a0
  1147  3fc2 205274             	jsr toint
  1148  3fc5 a5008508a502850a   	+MOV32 d0, d2
  1149  3fcd a504850ca506850e   	+MOV32 d1, d3
  1150  3fd5 688504688506       	+POP32 d1
  1151  3fdb 688500688502       	+POP32 d0
  1152                          	; D0:D1 = left, D2:D3 = right
  1153  3fe1 a303               	lda 3,s
  1154  3fe3 c91000             	cmp #OP_REL
  1155  3fe6 b008               	bcs @icmp
  1156  3fe8 0a                 	asl
  1157  3fe9 aa                 	tax
  1158  3fea fcea40             	jsr (xp_it-2,x)
  1159  3fed 4c1f80             	jmp setint
  1160                          @icmp:
  1161  3ff0 20ed74             	jsr cmp64
  1162  3ff3 829300             	brl @relres
  1163                          @float:
  1164  3ff6 18a5386990008520...	+LEAD D_VB, a0
  1165  4005 20aa74             	jsr toflt
  1166  4008 18a5386980008520...	+LEAD D_VA, a0
  1167  4017 20aa74             	jsr toflt
  1168  401a a09400             	ldy #D_VB+4
  1169  401d a20000             	ldx #0
  1170  4020 20c740             	jsr xp_tofp
  1171  4023 a08400             	ldy #D_VA+4
  1172  4026 a21000             	ldx #FPARG-FPACC
  1173  4029 20c740             	jsr xp_tofp
  1174  402c a303               	lda 3,s
  1175  402e c91000             	cmp #OP_REL
  1176  4031 b043               	bcs @fcmp
  1177  4033 aa                 	tax
  1178  4034 bde440             	lda xp_ft-1,x
  1179  4037 29ff00             	and #$00ff
  1180  403a aa                 	tax
  1181  403b e220               	+A8
  1182  403d a920               	lda #X
  1183  403f 9f00fc1b           	sta IO,x
  1184  4043 c220               	+A16
  1185  4045 a303               	lda 3,s
  1186  4047 c90400             	cmp #OP_DIV
  1187  404a d009               	bne @fk
  1188  404c afbffc1b           	lda FPCOND
  1189  4050 298000             	and #$0080
  1190  4053 d066               	bne @dz
  1191                          @fk:
  1192  4055 20f473             	jsr fcheck
  1193  4058 a20000             	ldx #0
  1194  405b a08400             	ldy #D_VA+4
  1195                          @fc:
  1196  405e bfe0fc1b           	lda FPACC,x
  1197  4062 9738               	sta [a6],y
  1198  4064 c8                 	iny
  1199  4065 c8                 	iny
  1200  4066 e8                 	inx
  1201  4067 e8                 	inx
  1202  4068 e00a00             	cpx #10
  1203  406b d0f1               	bne @fc
  1204  406d a90200             	lda #T_FLT
  1205  4070 a080009738         	+STD D_VA
  1206  4075 60                 	rts
  1207                          @fcmp:
  1208  4076 e220               	+A8
  1209  4078 a920               	lda #X
  1210  407a 8f4ffc1b           	sta FP_CMP
  1211  407e c220               	+A16
  1212  4080 afbffc1b           	lda FPCOND
  1213  4084 29ff00             	and #$00ff
  1214  4087 8510               	sta d4
  1215                          @relres:
  1216                          	; D4 = what was found (1 equal, 2 less, 4 greater); the operator wants op-OP_REL
  1217  4089 a303               	lda 3,s
  1218  408b 38                 	sec
  1219  408c e91000             	sbc #OP_REL
  1220  408f 2510               	and d4
  1221  4091 f003               	beq @z
  1222  4093 a9ffff             	lda #$ffff
  1223                          @z:
  1224  4096 8500               	sta d0
  1225  4098 8502               	sta d0+2
  1226  409a 8504               	sta d1
  1227  409c 8506               	sta d1+2
  1228  409e 4c1f80             	jmp setint
  1229                          @str:
  1230  40a1 e00300             	cpx #T_STR
  1231  40a4 d01b               	bne @tm
  1232  40a6 a303               	lda 3,s
  1233  40a8 c90100             	cmp #OP_ADD
  1234  40ab d003               	bne @s1
  1235  40ad 4c877b             	jmp concat
  1236                          @s1:
  1237  40b0 c91000             	cmp #OP_REL
  1238  40b3 900c               	bcc @tm
  1239  40b5 202375             	jsr strcmp
  1240  40b8 82ceff             	brl @relres
  1241                          @dz:
  1242  40bb a905004c681c       	+ERROR E_DZ
  1243                          @tm:
  1244  40c1 a903004c681c       	+ERROR E_TM
  1245                          
  1246                          ; 10 bytes from D_xx(A6) (Y) to FPACC+X (X = 0 or 16 for FPARG)
  1247                          xp_tofp:
  1248  40c7 b738               	lda [a6],y
  1249  40c9 9fe0fc1b           	sta FPACC,x
  1250  40cd c8                 	iny
  1251  40ce c8                 	iny
  1252  40cf e8                 	inx
  1253  40d0 e8                 	inx
  1254  40d1 8a                 	txa
  1255  40d2 290f00             	and #$000f
  1256  40d5 c90a00             	cmp #10
  1257  40d8 d0ed               	bne xp_tofp
  1258  40da 60                 	rts
  1259                          
  1260                          ; how each operator 1-10 is done: 0 integers if both are, 1 float, 2 integers
  1261                          xp_cls:
  1262  40db 0000000102020102...	!byte 0,0,0,1,2,2,1,2,2,2
  1263                          
  1264                          ; the FP command for + - * / and ^ (the low byte of its address)
  1265                          xp_ft:
  1266  40e5 4445424300004e     	!byte <FP_ADD,<FP_SUB,<FP_MUL,<FP_DIV,0,0,<FP_POW
  1267                          
  1268                          ; integer operations: D0:D1 = D0:D1 op D2:D3
  1269                          xp_it:
  1270  40ec 00411a41c2750000...	!word xp_iadd,xp_isub,mul64,0,divs64,xp_imod,0,xp_iand,xp_ior,xp_ixor
  1271                          
  1272                          xp_iadd:
  1273  4100 18                 	clc
  1274  4101 a504               	lda d1
  1275  4103 650c               	adc d3
  1276  4105 8504               	sta d1
  1277  4107 a506               	lda d1+2
  1278  4109 650e               	adc d3+2
  1279  410b 8506               	sta d1+2
  1280  410d a500               	lda d0
  1281  410f 6508               	adc d2
  1282  4111 8500               	sta d0
  1283  4113 a502               	lda d0+2
  1284  4115 650a               	adc d2+2
  1285  4117 8502               	sta d0+2
  1286  4119 60                 	rts
  1287                          xp_isub:
  1288  411a 38                 	sec
  1289  411b a504               	lda d1
  1290  411d e50c               	sbc d3
  1291  411f 8504               	sta d1
  1292  4121 a506               	lda d1+2
  1293  4123 e50e               	sbc d3+2
  1294  4125 8506               	sta d1+2
  1295  4127 a500               	lda d0
  1296  4129 e508               	sbc d2
  1297  412b 8500               	sta d0
  1298  412d a502               	lda d0+2
  1299  412f e50a               	sbc d2+2
  1300  4131 8502               	sta d0+2
  1301  4133 60                 	rts
  1302                          xp_imod:
  1303  4134 204676             	jsr divs64
  1304  4137 a5088500a50a8502   	+MOV32 d2, d0
  1305  413f a50c8504a50e8506   	+MOV32 d3, d1
  1306  4147 60                 	rts
  1307                          xp_iand:
  1308  4148 a20600             	ldx #6
  1309                          @l:
  1310  414b b500               	lda d0,x
  1311  414d 3508               	and d2,x
  1312  414f 9500               	sta d0,x
  1313  4151 ca                 	dex
  1314  4152 ca                 	dex
  1315  4153 10f6               	bpl @l
  1316  4155 60                 	rts
  1317                          xp_ior:
  1318  4156 a20600             	ldx #6
  1319                          @l:
  1320  4159 b500               	lda d0,x
  1321  415b 1508               	ora d2,x
  1322  415d 9500               	sta d0,x
  1323  415f ca                 	dex
  1324  4160 ca                 	dex
  1325  4161 10f6               	bpl @l
  1326  4163 60                 	rts
  1327                          xp_ixor:
  1328  4164 a20600             	ldx #6
  1329                          @l:
  1330  4167 b500               	lda d0,x
  1331  4169 5508               	eor d2,x
  1332  416b 9500               	sta d0,x
  1333  416d ca                 	dex
  1334  416e ca                 	dex
  1335  416f 10f6               	bpl @l
  1336  4171 60                 	rts

; ******** Source: b816.a
    27                          	; variables, expressions, operators

; ******** Source: b816gfx.a
     1                          ; IML BASIC 65816: module gfx (see docs/basic816.md)
     2                          	!al
     3                          	!rl
     4                          
     5                          ; graphics and gradients (basic.s "graphics" and "gradients"). bigellipse, DRAWTEXT and
     6                          ; TEXTWIDTH (in basic.s between UNPACK and the gradients) are in b816pack.a
     7                          ;
     8                          ; 4096 color pixels: video memory is low byte first. The 68000 keeps the color in D7 (and
     9                          ; gradpix returns it in D0) with its bytes swapped, so that its big endian word store puts
    10                          ; the low byte first; here D7/D0 hold the color as it is (not swapped), and a 16 bit
    11                          ; little endian store writes the same two bytes in the same order.
    12                          ;
    13                          ; D_GMIN and D_GRANGE (only used here) are plain little endian 64 bit numbers.
    14                          
    15                          VIDSTART	= $180000
    16                          
    17                          ; module scratch ($80-$ff)
    18                          gf_k		= $80			; 2: work
    19                          gf_m		= $82			; 2: pset's nibble mask
    20                          gf_sg		= $84			; 2: signs (gf_m64)
    21                          gf_f		= $86			; 2: gradpix: the fraction, 0-256
    22                          gf_dt		= $88			; 2: gradpix: the dither
    23                          gf_c0		= $92			; 2: grad: start color
    24                          gf_c1		= $94			; 2: end color
    25                          gf_mf		= $96			; 2: gf_mmq: 0 min, $8000 max
    26                          gf_p		= $98			; 4: a pointer (floats in the block)
    27                          gf_q		= $a0			; 8: 64 bit accumulator
    28                          gf_t		= $a8			; 8: 64 bit temporary
    29                          gf_p0		= $b0			; 8: grad: x0*dx
    30                          gf_p1		= $b8			; 8: x1*dx
    31                          gf_p2		= $c0			; 8: y0*dy
    32                          gf_p3		= $c8			; 8: y1*dy
    33                          gf_mn		= $d0			; 8: the min
    34                          gf_mx		= $d8			; 8: the max / the middle
    35                          ; the ellipse (E_xx on the 68000; overlaps gf_p0.. which are done with by then)
    36                          gf_ex0		= $b0			; x0, y0, x1, y1 in the order of d2-d5
    37                          gf_ey0		= $b4
    38                          gf_ex1		= $b8
    39                          gf_ey1		= $bc
    40                          gf_ea		= $c0
    41                          gf_eb		= $c4
    42                          gf_eb1		= $c8
    43                          gf_edx		= $cc
    44                          gf_edy		= $d0
    45                          gf_eerr		= $d4
    46                          gf_efill	= $d8
    47                          gf_eaa		= $dc
    48                          
    49                          ; N set if the long r < the long s (signed). changes A
    50                          !macro gf_slt .r, .s {
    51                          	lda .r
    52                          	cmp .s
    53                          	lda .r+2
    54                          	sbc .s+2
    55                          	bvc +
    56                          	eor #$8000
    57                          +
    58                          }
    59                          
    60                          ; ---------------------------------------------------------------- graphics
    61                          
    62                          ; arguments for a statement, with or without parentheses: D0 = fewest, D1 = most.
    63                          ; -> D_GARG (each a 32 bit integer), D_GCNT
    64                          gargs:
    65  4172 a504               	lda d1
    66  4174 48                 	pha
    67  4175 a500               	lda d0
    68  4177 48                 	pha
    69  4178 a90000             	lda #0
    70  417b a0e001             	ldy #D_GCNT
    71  417e 9738               	sta [a6],y
    72  4180 a92800             	lda #'('
    73  4183 20c541             	jsr gf_skip
    74  4186 48                 	pha				; S+1 parentheses?, S+3 fewest, S+5 most
    75                          @l:
    76  4187 20df41             	jsr gf_int32
    77  418a a0e001             	ldy #D_GCNT
    78  418d b738               	lda [a6],y
    79  418f c305               	cmp 5,s
    80  4191 b02c               	bcs @sn				; too many
    81  4193 1a                 	inc
    82  4194 9738               	sta [a6],y
    83  4196 3a                 	dec
    84  4197 0a                 	asl
    85  4198 0a                 	asl
    86  4199 69c001             	adc #D_GARG
    87  419c a8                 	tay
    88  419d 20f741             	jsr gf_std1
    89  41a0 a92c00             	lda #','
    90  41a3 20c541             	jsr gf_skip
    91  41a6 d0df               	bne @l
    92  41a8 68                 	pla
    93  41a9 f008               	beq @c
    94  41ab a929008500209e0f   	+EXPECT ')'
    95                          @c:
    96  41b3 a0e001             	ldy #D_GCNT
    97  41b6 b738               	lda [a6],y
    98  41b8 c301               	cmp 1,s
    99  41ba fa                 	plx
   100  41bb fa                 	plx
   101  41bc 9001               	bcc @sn
   102  41be 60                 	rts
   103                          @sn:
   104  41bf a900004c681c       	+ERROR E_SN
   105                          
   106                          ; A = a character: if it's next (after spaces), take it and return A = 1 (Z clear),
   107                          ; otherwise A = 0 (Z set)
   108                          gf_skip:
   109  41c5 48                 	pha
   110  41c6 208d0f             	jsr peek
   111  41c9 68                 	pla
   112  41ca 4500               	eor d0
   113  41cc 29ff00             	and #$00ff
   114  41cf d00a               	bne @n
   115  41d1 e634d002e636       	+INC32 a5
   116  41d7 a90100             	lda #1
   117  41da 60                 	rts
   118                          @n:
   119  41db a90000             	lda #0
   120  41de 60                 	rts
   121                          
   122                          ; a whole number that fits in 32 bits (signed) -> D1
   123                          gf_int32:
   124  41df 20887f             	jsr evalint
   125  41e2 a506               	lda d1+2
   126  41e4 0a                 	asl
   127  41e5 a90000             	lda #0
   128  41e8 9001               	bcc @p
   129  41ea 3a                 	dec
   130                          @p:
   131  41eb c500               	cmp d0
   132  41ed d005               	bne @fc
   133  41ef c502               	cmp d0+2
   134  41f1 d001               	bne @fc
   135  41f3 60                 	rts
   136                          @fc:
   137  41f4 4ca280             	jmp fcerr
   138                          
   139                          ; the long at D_xx(A6) (Y = xx) = D1
   140                          gf_std1:
   141  41f7 a504               	lda d1
   142  41f9 9738               	sta [a6],y
   143  41fb c8                 	iny
   144  41fc c8                 	iny
   145  41fd a506               	lda d1+2
   146  41ff 9738               	sta [a6],y
   147  4201 60                 	rts
   148                          
   149                          ; gargs with D0 = A, D1 = X
   150                          gf_ga:
   151  4202 8500               	sta d0
   152  4204 8604               	stx d1
   153  4206 4c7241             	jmp gargs
   154                          
   155                          ; one argument -> D0
   156                          gf_arg1:
   157  4209 a90100             	lda #1
   158  420c aa                 	tax
   159  420d 200242             	jsr gf_ga
   160  4210 a0c001b7388500c8...	+LDD32 D_GARG,d0
   161  421d 60                 	rts
   162                          
   163                          ; the video mode = A
   164                          gf_setmode:
   165  421e e220               	+A8
   166  4220 8f20fc1b           	sta IO_VIDMODE
   167  4224 c220               	+A16
   168  4226 60                 	rts
   169                          
   170                          ; after an error or Ctrl-Z in a graphics mode, go back to text so the message shows
   171                          textback:
   172  4227 af20fc1b           	lda IO_VIDMODE
   173  422b 29ff00             	and #$00ff
   174  422e c90800             	cmp #8
   175  4231 b009               	bcs @r
   176  4233 a90900             	lda #9
   177  4236 201e42             	jsr gf_setmode
   178  4239 4c3924             	jmp st_cls
   179                          @r:
   180  423c 60                 	rts
   181                          
   182                          ; GR(mode): 0, 1, 2 (16 colors) or 4, 5, 6 (4096 colors). Clears the screen
   183                          st_gr:
   184  423d 200942             	jsr gf_arg1
   185  4240 a502               	lda d0+2
   186  4242 d012               	bne @fc
   187  4244 a500               	lda d0
   188  4246 c90700             	cmp #7
   189  4249 b00b               	bcs @fc
   190  424b c90300             	cmp #3
   191  424e f006               	beq @fc
   192  4250 201e42             	jsr gf_setmode
   193  4253 4cdf42             	jmp st_grcls
   194                          @fc:
   195  4256 4ca280             	jmp fcerr
   196                          
   197                          ; TEXT(mode): 8 (40 columns) or 9 (80 columns). Clears the screen
   198                          st_text:
   199  4259 200942             	jsr gf_arg1
   200  425c a502               	lda d0+2
   201  425e d012               	bne @fc
   202  4260 a500               	lda d0
   203  4262 c90800             	cmp #8
   204  4265 f005               	beq @ok
   205  4267 c90900             	cmp #9
   206  426a d006               	bne @fc
   207                          @ok:
   208  426c 201e42             	jsr gf_setmode
   209  426f 4c3924             	jmp st_cls
   210                          @fc:
   211  4272 4ca280             	jmp fcerr
   212                          
   213                          ; the size of the graphics mode now in use -> D_GW, D_GH, D_GROW, D_GDEEP. Not a
   214                          ; graphics mode: Illegal function call
   215                          gsetup:
   216  4275 af20fc1b           	lda IO_VIDMODE
   217  4279 29ff00             	and #$00ff
   218  427c c90700             	cmp #7
   219  427f b023               	bcs @fc
   220  4281 c90300             	cmp #3
   221  4284 f01e               	beq @fc
   222  4286 0a                 	asl
   223  4287 0a                 	asl
   224  4288 0a                 	asl
   225  4289 aa                 	tax
   226  428a a0e401             	ldy #D_GW
   227                          @l:
   228  428d bda742             	lda gf_modes,x
   229  4290 c0ea01             	cpy #D_GDEEP
   230  4293 f008               	beq @b
   231  4295 9738               	sta [a6],y
   232  4297 e8                 	inx
   233  4298 e8                 	inx
   234  4299 c8                 	iny
   235  429a c8                 	iny
   236  429b 80f0               	bra @l
   237                          @b:
   238  429d e220               	+A8
   239  429f 9738               	sta [a6],y
   240  42a1 c220               	+A16
   241  42a3 60                 	rts
   242                          @fc:
   243  42a4 4ca280             	jmp fcerr
   244                          gf_modes:
   245  42a7 780044003c000000...	!word 120,68,60,0, 240,136,120,0, 480,272,240,0, 0,0,0,0
   246  42c7 78004400f0000100...	!word 120,68,240,1, 240,136,480,1, 480,272,960,1
   247                          
   248                          ; GRCLS: clear the graphics screen to black
   249                          st_grcls:
   250  42df 207542             	jsr gsetup
   251  42e2 a0e601             	ldy #D_GH
   252  42e5 b738               	lda [a6],y
   253  42e7 8560               	sta rt_x
   254  42e9 a0e801             	ldy #D_GROW
   255  42ec b738               	lda [a6],y
   256  42ee 8564               	sta rt_y
   257  42f0 200800             	jsr rt_mulu16
   258  42f3 a5688540a56a8542   	+MOV32 rt_r,t0
   259  42fb 46426640           	+LSR32 t0			; words
   260  42ff a900008520a91800...	+LDI32 VIDSTART,a0
   261  4309 a00000             	ldy #0
   262                          @c:
   263  430c a90000             	lda #0
   264  430f 9720               	sta [a0],y
   265  4311 c8                 	iny
   266  4312 c8                 	iny
   267  4313 d002               	bne @n
   268  4315 e622               	inc a0+2
   269                          @n:
   270  4317 a540d002c642c640   	+DEC32 t0
   271  431f a5400542           	+TST32 t0
   272  4323 d0e7               	bne @c
   273  4325 60                 	rts
   274                          
   275                          ; GRCOLOR(color): the color for drawing when none is given
   276                          st_grcolor:
   277  4326 200942             	jsr gf_arg1
   278  4329 a502               	lda d0+2
   279  432b d008               	bne @fc
   280  432d a500               	lda d0
   281  432f a0e201             	ldy #D_GRCOLOR
   282  4332 9738               	sta [a6],y
   283  4334 60                 	rts
   284                          @fc:
   285  4335 4ca280             	jmp fcerr
   286                          
   287                          ; D7 = the color to draw with: argument D0 if there are more than D0 arguments, otherwise
   288                          ; GRCOLOR. 16 color modes: 0-15 (GRCOLOR uses its low 4 bits), put in both nibbles.
   289                          ; 4096 color modes: 16 bits (not swapped here: see the top)
   290                          gcolor:
   291  4338 a500               	lda d0
   292  433a a0e001             	ldy #D_GCNT
   293  433d d738               	cmp [a6],y
   294  433f b025               	bcs @def
   295  4341 0a                 	asl
   296  4342 0a                 	asl
   297  4343 69c001             	adc #D_GARG
   298  4346 a8                 	tay
   299  4347 b738               	lda [a6],y
   300  4349 851c               	sta d7
   301  434b c8                 	iny
   302  434c c8                 	iny
   303  434d b738               	lda [a6],y
   304  434f 851e               	sta d7+2
   305  4351 d036               	bne @fc
   306  4353 a0ea01b73829ff00   	+LDDB D_GDEEP
   307  435b d02b               	bne @r
   308  435d a51c               	lda d7
   309  435f c91000             	cmp #16
   310  4362 b025               	bcs @fc
   311  4364 801a               	bra @nib
   312                          @def:
   313  4366 641e               	stz d7+2
   314  4368 a0e201             	ldy #D_GRCOLOR
   315  436b b738               	lda [a6],y
   316  436d 851c               	sta d7
   317  436f a0ea01b73829ff00   	+LDDB D_GDEEP
   318  4377 d00f               	bne @r
   319  4379 a51c               	lda d7
   320  437b 290f00             	and #15
   321  437e 851c               	sta d7
   322                          @nib:
   323  4380 0a                 	asl
   324  4381 0a                 	asl
   325  4382 0a                 	asl
   326  4383 0a                 	asl
   327  4384 051c               	ora d7
   328  4386 851c               	sta d7
   329                          @r:
   330  4388 60                 	rts
   331                          @fc:
   332  4389 4ca280             	jmp fcerr
   333                          
   334                          ; coordinates in D_GARG must be within -32768..32767
   335                          gcoords:
   336  438c a0e001             	ldy #D_GCNT
   337  438f b738               	lda [a6],y
   338  4391 aa                 	tax
   339  4392 a0c001             	ldy #D_GARG
   340                          @l:
   341  4395 b738               	lda [a6],y
   342  4397 0a                 	asl
   343  4398 a90000             	lda #0
   344  439b 9001               	bcc @p
   345  439d 3a                 	dec
   346                          @p:
   347  439e c8                 	iny
   348  439f c8                 	iny
   349  43a0 d738               	cmp [a6],y
   350  43a2 d006               	bne @fc
   351  43a4 c8                 	iny
   352  43a5 c8                 	iny
   353  43a6 ca                 	dex
   354  43a7 d0ec               	bne @l
   355  43a9 60                 	rts
   356                          @fc:
   357  43aa 4ca280             	jmp fcerr
   358                          
   359                          ; plot (D2, D3) in color D7 (off the screen: nothing). keeps everything but D0/D1/A0
   360                          pset:
   361  43ad a50a               	lda d2+2			; whole coordinates: anything off the screen (however
   362  43af d053               	bne @r				; far) is left out, never wrapped around onto it
   363  43b1 a50e               	lda d3+2
   364  43b3 d04f               	bne @r
   365  43b5 a0e401             	ldy #D_GW
   366  43b8 a508               	lda d2
   367  43ba d738               	cmp [a6],y
   368  43bc b046               	bcs @r
   369  43be a0e601             	ldy #D_GH
   370  43c1 a50c               	lda d3
   371  43c3 d738               	cmp [a6],y
   372  43c5 b03d               	bcs @r
   373  43c7 8560               	sta rt_x
   374  43c9 a0e801             	ldy #D_GROW
   375  43cc b738               	lda [a6],y
   376  43ce 8564               	sta rt_y
   377  43d0 200800             	jsr rt_mulu16
   378  43d3 a568               	lda rt_r
   379  43d5 8520               	sta a0
   380  43d7 a56a               	lda rt_r+2
   381  43d9 18                 	clc
   382  43da 691800             	adc #VIDSTART >> 16
   383  43dd 8522               	sta a0+2
   384  43df a0ea01b73829ff00   	+LDDB D_GDEEP
   385  43e7 f01c               	beq @n
   386  43e9 a06607b73829ff00   	+LDDB D_GRAD
   387  43f1 f007               	beq @p
   388  43f3 20354e             	jsr gradpix			; -> D0, the pixel
   389  43f6 a500               	lda d0
   390  43f8 8002               	bra @s
   391                          @p:
   392  43fa a51c               	lda d7
   393                          @s:
   394  43fc 48                 	pha
   395  43fd a508               	lda d2
   396  43ff 0a                 	asl
   397  4400 a8                 	tay
   398  4401 68                 	pla
   399  4402 9720               	sta [a0],y
   400                          @r:
   401  4404 60                 	rts
   402                          @n:
   403  4405 a508               	lda d2
   404  4407 4a                 	lsr
   405  4408 a8                 	tay				; carry: the odd pixel
   406  4409 e220               	+A8
   407  440b a9f0               	lda #$f0			; the even pixel is the high nibble
   408  440d 9002               	bcc @e
   409  440f a90f               	lda #$0f
   410                          @e:
   411  4411 8582               	sta gf_m
   412  4413 b720               	lda [a0],y
   413  4415 451c               	eor d7
   414  4417 2582               	and gf_m
   415  4419 5720               	eor [a0],y
   416  441b 9720               	sta [a0],y
   417  441d c220               	+A16
   418  441f 60                 	rts
   419                          
   420                          ; the long at X (d2 or d3) at least 0 and the one at X+8 (d4 or d5) at most the word at
   421                          ; D_xx(A6) - 1 (Y = xx: D_GW or D_GH)
   422                          gf_clip:
   423  4420 b502               	lda 2,x
   424  4422 1004               	bpl @a
   425  4424 7400               	stz 0,x
   426  4426 7402               	stz 2,x
   427                          @a:
   428  4428 b738               	lda [a6],y
   429  442a 3a                 	dec
   430  442b 8540               	sta t0
   431  442d d508               	cmp 8,x
   432  442f a90000             	lda #0
   433  4432 f50a               	sbc 10,x
   434  4434 5003               	bvc @v
   435  4436 490080             	eor #$8000
   436                          @v:
   437  4439 1006               	bpl @r
   438  443b a540               	lda t0
   439  443d 9508               	sta 8,x
   440  443f 740a               	stz 10,x
   441                          @r:
   442  4441 60                 	rts
   443                          
   444                          ; a horizontal line from D2 to D4 on row D3 (D2 <= D4). keeps D2-D7
   445                          hline:
   446  4442 a50e               	lda d3+2			; (unsigned: a row above the screen is huge)
   447  4444 d040               	bne @r
   448  4446 a0e601             	ldy #D_GH
   449  4449 a50c               	lda d3
   450  444b d738               	cmp [a6],y
   451  444d b037               	bcs @r
   452  444f d40ad408           	+PUSH32 d2
   453  4453 d412d410           	+PUSH32 d4
   454  4457 a20800             	ldx #d2
   455  445a a0e401             	ldy #D_GW
   456  445d 202044             	jsr gf_clip
   457                          @b:
   458  4460 a510c508a512e50a...	+gf_slt d4,d2
   459  446d 300b               	bmi @e
   460  446f 20ad43             	jsr pset
   461  4472 e608d002e60a       	+INC32 d2
   462  4478 80e6               	bra @b
   463                          @e:
   464  447a 688510688512       	+POP32 d4
   465  4480 68850868850a       	+POP32 d2
   466                          @r:
   467  4486 60                 	rts
   468                          
   469                          ; carry set if the longs at X and X+8 are both negative, or both at least the word at
   470                          ; D_xx(A6) (Y = xx)
   471                          gf_off:
   472  4487 b738               	lda [a6],y
   473  4489 8580               	sta gf_k
   474  448b b502               	lda 2,x
   475  448d 350a               	and 10,x
   476  448f 3016               	bmi @y
   477  4491 209c44             	jsr @ge
   478  4494 9014               	bcc @r
   479  4496 8a                 	txa
   480  4497 18                 	clc
   481  4498 690800             	adc #8
   482  449b aa                 	tax
   483                          @ge:
   484  449c b502               	lda 2,x
   485  449e 3009               	bmi @n
   486  44a0 d005               	bne @y
   487  44a2 b500               	lda 0,x
   488  44a4 c580               	cmp gf_k
   489  44a6 60                 	rts
   490                          @y:
   491  44a7 38                 	sec
   492  44a8 60                 	rts
   493                          @n:
   494  44a9 18                 	clc
   495                          @r:
   496  44aa 60                 	rts
   497                          
   498                          ; D0 = the middle of the longs at X and X+8, worked out without overflowing
   499                          gf_mid:
   500  44ab b502               	lda 2,x
   501  44ad c90080             	cmp #$8000
   502  44b0 6a                 	ror
   503  44b1 8502               	sta d0+2
   504  44b3 b500               	lda 0,x
   505  44b5 6a                 	ror
   506  44b6 8500               	sta d0
   507  44b8 b50a               	lda 10,x
   508  44ba c90080             	cmp #$8000
   509  44bd 6a                 	ror
   510  44be 8542               	sta t0+2
   511  44c0 b508               	lda 8,x
   512  44c2 6a                 	ror
   513  44c3 8540               	sta t0
   514  44c5 b500               	lda 0,x
   515  44c7 3508               	and 8,x
   516  44c9 290100             	and #1
   517  44cc 18                 	clc
   518  44cd 6540               	adc t0
   519  44cf 8540               	sta t0
   520  44d1 9002               	bcc @n
   521  44d3 e642               	inc t0+2
   522                          @n:
   523  44d5 18a50065408500a5...	+ADD32 t0,d0
   524  44e2 60                 	rts
   525                          
   526                          ; Z set if the longs at X and X+8 are equal
   527                          gf_eq:
   528  44e3 b500               	lda 0,x
   529  44e5 d508               	cmp 8,x
   530  44e7 d004               	bne @r
   531  44e9 b502               	lda 2,x
   532  44eb d50a               	cmp 10,x
   533                          @r:
   534  44ed 60                 	rts
   535                          
   536                          ; a line from (D2, D3) to (D4, D5) in color D7 (Bresenham)
   537                          dline:
   538                          	; wholly to one side of the screen: nothing to draw
   539  44ee a20800             	ldx #d2
   540  44f1 a0e401             	ldy #D_GW
   541  44f4 208744             	jsr gf_off
   542  44f7 b075               	bcs @r
   543  44f9 a20c00             	ldx #d3
   544  44fc a0e601             	ldy #D_GH
   545  44ff 208744             	jsr gf_off
   546  4502 b06a               	bcs @r
   547                          	; short enough to step along (every end within +-16384)?
   548  4504 a20800             	ldx #d2
   549                          @k:
   550  4507 b500               	lda 0,x
   551  4509 18                 	clc
   552  450a 690040             	adc #16384
   553  450d a8                 	tay
   554  450e b502               	lda 2,x
   555  4510 690000             	adc #0
   556  4513 d00f               	bne @split
   557  4515 98                 	tya
   558  4516 300c               	bmi @split
   559  4518 e8                 	inx
   560  4519 e8                 	inx
   561  451a e8                 	inx
   562  451b e8                 	inx
   563  451c e01800             	cpx #d5+4
   564  451f d0e6               	bne @k
   565  4521 4c9145             	jmp dline_raw
   566                          @split:
   567                          	; in two at the middle (worked out without overflowing)
   568  4524 d416d414           	+PUSH32 d5
   569  4528 d412d410           	+PUSH32 d4
   570  452c a20c00             	ldx #d3
   571  452f 20ab44             	jsr gf_mid
   572  4532 a5008514a5028516   	+MOV32 d0,d5			; the middle y
   573  453a d402d400           	+PUSH32 d0
   574  453e a20800             	ldx #d2
   575  4541 20ab44             	jsr gf_mid
   576  4544 a5008510a5028512   	+MOV32 d0,d4			; the middle x
   577  454c d402d400           	+PUSH32 d0
   578  4550 20ee44             	jsr dline			; (x0, y0) to the middle
   579  4553 68850868850a       	+POP32 d2
   580  4559 68850c68850e       	+POP32 d3
   581  455f 688510688512       	+POP32 d4
   582  4565 688514688516       	+POP32 d5
   583  456b 4cee44             	jmp dline			; the middle to (x1, y1)
   584                          @r:
   585  456e 60                 	rts
   586                          
   587                          ; the long at X = its absolute value, the long at X+8 = 1 or -1 (its sign)
   588                          gf_abss:
   589  456f a90100             	lda #1
   590  4572 9508               	sta 8,x
   591  4574 740a               	stz 10,x
   592  4576 b502               	lda 2,x
   593  4578 1016               	bpl @r
   594  457a a9ffff             	lda #$ffff
   595  457d 9508               	sta 8,x
   596  457f 950a               	sta 10,x
   597  4581 38                 	sec
   598  4582 a90000             	lda #0
   599  4585 f500               	sbc 0,x
   600  4587 9500               	sta 0,x
   601  4589 a90000             	lda #0
   602  458c f502               	sbc 2,x
   603  458e 9502               	sta 2,x
   604                          @r:
   605  4590 60                 	rts
   606                          
   607                          ; a line from (D2, D3) to (D4, D5), every end within +-16384 (Bresenham)
   608                          dline_raw:
   609  4591 38                 	sec
   610  4592 a510               	lda d4
   611  4594 e508               	sbc d2
   612  4596 8524               	sta a1
   613  4598 a512               	lda d4+2
   614  459a e50a               	sbc d2+2
   615  459c 8526               	sta a1+2
   616  459e a22400             	ldx #a1
   617  45a1 206f45             	jsr gf_abss			; a1 = dx, a3 = sx
   618  45a4 38                 	sec
   619  45a5 a514               	lda d5
   620  45a7 e50c               	sbc d3
   621  45a9 8528               	sta a2
   622  45ab a516               	lda d5+2
   623  45ad e50e               	sbc d3+2
   624  45af 852a               	sta a2+2
   625  45b1 a22800             	ldx #a2
   626  45b4 206f45             	jsr gf_abss			; a4 = sy
   627  45b7 38a90000e5288528...	+NEG32 a2			; -dy
   628  45c6 a5248518a526851a   	+MOV32 a1,d6
   629  45ce 18a51865288518a5...	+ADD32 a2,d6			; err
   630                          @l:
   631  45db 20ad43             	jsr pset
   632  45de a20800             	ldx #d2
   633  45e1 20e344             	jsr gf_eq
   634  45e4 d008               	bne @s
   635  45e6 a20c00             	ldx #d3
   636  45e9 20e344             	jsr gf_eq
   637  45ec f05e               	beq @r
   638                          @s:
   639  45ee a518               	lda d6
   640  45f0 0a                 	asl
   641  45f1 8500               	sta d0
   642  45f3 a51a               	lda d6+2
   643  45f5 2a                 	rol
   644  45f6 8502               	sta d0+2			; e2
   645  45f8 a500c528a502e52a...	+gf_slt d0,a2
   646  4605 301a               	bmi @n1
   647  4607 18a51865288518a5...	+ADD32 a2,d6
   648  4614 18a508652c8508a5...	+ADD32 a3,d2
   649                          @n1:
   650  4621 a524c500a526e502...	+gf_slt a1,d0
   651  462e 30ab               	bmi @l
   652  4630 18a51865248518a5...	+ADD32 a1,d6
   653  463d 18a50c6530850ca5...	+ADD32 a4,d3
   654  464a 808f               	bra @l
   655                          @r:
   656  464c 60                 	rts
   657                          
   658                          ; d2-d5 = the first four arguments
   659                          gf_ldargs:
   660  464d a20000             	ldx #0
   661  4650 a0c001             	ldy #D_GARG
   662                          @l:
   663  4653 b738               	lda [a6],y
   664  4655 9508               	sta d2,x
   665  4657 c8                 	iny
   666  4658 c8                 	iny
   667  4659 e8                 	inx
   668  465a e8                 	inx
   669  465b e01000             	cpx #16
   670  465e d0f3               	bne @l
   671  4660 60                 	rts
   672                          
   673                          ; PLOT(x, y [, color])
   674                          st_plot:
   675  4661 a90200             	lda #2
   676  4664 a20300             	ldx #3
   677  4667 207946             	jsr gf_gac
   678  466a 4cad43             	jmp pset
   679                          
   680                          ; LINE(x1, y1, x2, y2 [, color])
   681                          st_gline:
   682  466d 207346             	jsr gfour
   683  4670 4cee44             	jmp dline
   684                          
   685                          ; the four corners and the color of LINE, RECTANGLE and CIRCLE -> D2-D5, D7
   686                          gfour:
   687  4673 a90400             	lda #4
   688  4676 a20500             	ldx #5
   689                          ; A to X arguments, the last one the color: gsetup, D7 = the color, D2-D5 = the arguments
   690                          gf_gac:
   691  4679 48                 	pha
   692  467a 200242             	jsr gf_ga
   693  467d 207542             	jsr gsetup
   694  4680 68                 	pla
   695  4681 8500               	sta d0
   696  4683 203843             	jsr gcolor
   697  4686 4c4d46             	jmp gf_ldargs
   698                          
   699                          ; put the corners in order: D2 <= D4, D3 <= D5
   700                          gorder:
   701  4689 a20800             	ldx #d2
   702  468c 209246             	jsr gf_ord
   703  468f a20c00             	ldx #d3
   704                          ; swap the longs at X and X+8 if the one at X+8 is less (signed)
   705                          gf_ord:
   706  4692 b508               	lda 8,x
   707  4694 d500               	cmp 0,x
   708  4696 b50a               	lda 10,x
   709  4698 f502               	sbc 2,x
   710  469a 5003               	bvc @v
   711  469c 490080             	eor #$8000
   712                          @v:
   713  469f 3001               	bmi gf_swap
   714  46a1 60                 	rts
   715                          ; swap the longs at X and X+8
   716                          gf_swap:
   717  46a2 b500               	lda 0,x
   718  46a4 b408               	ldy 8,x
   719  46a6 9508               	sta 8,x
   720  46a8 9400               	sty 0,x
   721  46aa b502               	lda 2,x
   722  46ac b40a               	ldy 10,x
   723  46ae 950a               	sta 10,x
   724  46b0 9402               	sty 2,x
   725  46b2 60                 	rts
   726                          
   727                          ; RECTANGLE(x1, y1, x2, y2 [, color])
   728                          st_rect:
   729  46b3 207346             	jsr gfour
   730  46b6 208946             	jsr gorder
   731  46b9 204244             	jsr hline			; top
   732  46bc a20c00             	ldx #d3
   733  46bf 20a246             	jsr gf_swap
   734  46c2 204244             	jsr hline			; bottom
   735  46c5 a20c00             	ldx #d3
   736  46c8 20a246             	jsr gf_swap
   737  46cb d416d414           	+PUSH32 d5
   738  46cf d412d410           	+PUSH32 d4
   739  46d3 d40ed40c           	+PUSH32 d3
   740  46d7 d40ad408           	+PUSH32 d2
   741  46db a5088510a50a8512   	+MOV32 d2,d4
   742  46e3 20ee44             	jsr dline			; left
   743  46e6 68850868850a       	+POP32 d2
   744  46ec 68850c68850e       	+POP32 d3
   745  46f2 688510688512       	+POP32 d4
   746  46f8 688514688516       	+POP32 d5
   747  46fe a5108508a512850a   	+MOV32 d4,d2
   748  4706 4cee44             	jmp dline			; right
   749                          
   750                          ; FILLRECTANGLE(x1, y1, x2, y2 [, color])
   751                          st_fillrect:
   752  4709 207346             	jsr gfour
   753                          fillrect_core:
   754  470c 208946             	jsr gorder
   755  470f a20c00             	ldx #d3				; only the rows on the screen
   756  4712 a0e601             	ldy #D_GH
   757  4715 202044             	jsr gf_clip
   758                          @l:
   759  4718 a514c50ca516e50e...	+gf_slt d5,d3
   760  4725 300b               	bmi @r
   761  4727 204244             	jsr hline
   762  472a e60cd002e60e       	+INC32 d3
   763  4730 80e6               	bra @l
   764                          @r:
   765  4732 60                 	rts
   766                          
   767                          ; CIRCLE(x1, y1, x2, y2 [, color]): the circle (or ellipse) that fits in the rectangle
   768                          st_circle:
   769  4733 6418               	stz d6
   770  4735 641a               	stz d6+2
   771  4737 8007               	bra ellipse
   772                          ; FILLCIRCLE(x1, y1, x2, y2 [, color])
   773                          st_fillcircle:
   774  4739 a90100             	lda #1
   775  473c 8518               	sta d6
   776  473e 641a               	stz d6+2
   777                          
   778                          ; Alois Zingl's ellipse in a rectangle. D6 = 1 to fill. The rectangle can be at most 512
   779                          ; pixels wide and high (to keep the arithmetic in 32 bits)
   780                          ellipse:
   781  4740 d41ad418           	+PUSH32 d6
   782  4744 207346             	jsr gfour
   783  4747 68851868851a       	+POP32 d6
   784                          ellipse_core:
   785  474d 208946             	jsr gorder
   786  4750 a518               	lda d6
   787  4752 85d8               	sta gf_efill
   788  4754 38                 	sec
   789  4755 a510               	lda d4
   790  4757 e508               	sbc d2
   791  4759 85c0               	sta gf_ea			; a
   792  475b a512               	lda d4+2
   793  475d e50a               	sbc d2+2
   794  475f d01f               	bne @big
   795  4761 a5c0               	lda gf_ea
   796  4763 c90102             	cmp #513
   797  4766 b018               	bcs @big
   798  4768 38                 	sec
   799  4769 a514               	lda d5
   800  476b e50c               	sbc d3
   801  476d 85c4               	sta gf_eb			; b
   802  476f a516               	lda d5+2
   803  4771 e50e               	sbc d3+2
   804  4773 d00b               	bne @big
   805  4775 64c2               	stz gf_ea+2
   806  4777 64c6               	stz gf_eb+2
   807  4779 a5c4               	lda gf_eb
   808  477b c90102             	cmp #513
   809  477e 9003               	bcc @ok
   810                          @big:
   811  4780 4ca06e             	jmp bigellipse			; more than 512 across: row by row instead
   812                          @ok:
   813  4783 290100             	and #1
   814  4786 8518               	sta d6				; b1 = b & 1
   815  4788 641a               	stz d6+2
   816                          	; dx = 4*(1-a)*b*b
   817  478a a5c4               	lda gf_eb
   818  478c 8560               	sta rt_x
   819  478e 8564               	sta rt_y
   820  4790 200800             	jsr rt_mulu16			; b*b
   821  4793 a56885c8a56a85ca   	+MOV32 rt_r,gf_eb1
   822  479b a5688560a56a8562   	+MOV32 rt_r,rt_x
   823  47a3 a5c0               	lda gf_ea
   824  47a5 38                 	sec
   825  47a6 e90100             	sbc #1
   826  47a9 8564               	sta rt_y
   827  47ab a90000             	lda #0
   828  47ae e90000             	sbc #0
   829  47b1 8566               	sta rt_y+2			; a-1
   830  47b3 20f600             	jsr rt_mulu32			; (the low 32 bits)
   831  47b6 a56885cca56a85ce   	+MOV32 rt_r,gf_edx
   832  47be 06cc26ce           	+LSL32 gf_edx
   833  47c2 06cc26ce           	+LSL32 gf_edx
   834  47c6 38a90000e5cc85cc...	+NEG32 gf_edx
   835                          	; dy = 4*(b1+1)*a*a
   836  47d5 a5c0               	lda gf_ea
   837  47d7 8560               	sta rt_x
   838  47d9 8564               	sta rt_y
   839  47db 200800             	jsr rt_mulu16			; a*a
   840  47de a56885dca56a85de   	+MOV32 rt_r,gf_eaa
   841  47e6 a56885d0a56a85d2   	+MOV32 rt_r,gf_edy
   842  47ee 06d026d2           	+LSL32 gf_edy
   843  47f2 06d026d2           	+LSL32 gf_edy
   844  47f6 a518               	lda d6
   845  47f8 f004               	beq @d1
   846  47fa 06d026d2           	+LSL32 gf_edy
   847                          @d1:
   848                          	; err = dx + dy + b1*a*a
   849  47fe a5cc85d4a5ce85d6   	+MOV32 gf_edx,gf_eerr
   850  4806 18a5d465d085d4a5...	+ADD32 gf_edy,gf_eerr
   851  4813 a518               	lda d6
   852  4815 f00d               	beq @e1
   853  4817 18a5d465dc85d4a5...	+ADD32 gf_eaa,gf_eerr
   854                          @e1:
   855                          	; y0 += (b+1)/2, y1 = y0 - b1
   856  4824 a5c4               	lda gf_eb
   857  4826 1a                 	inc
   858  4827 4a                 	lsr
   859  4828 18                 	clc
   860  4829 650c               	adc d3
   861  482b 850c               	sta d3
   862  482d a50e               	lda d3+2
   863  482f 690000             	adc #0
   864  4832 850e               	sta d3+2
   865  4834 38                 	sec
   866  4835 a50c               	lda d3
   867  4837 e518               	sbc d6
   868  4839 8514               	sta d5
   869  483b a50e               	lda d3+2
   870  483d e90000             	sbc #0
   871  4840 8516               	sta d5+2
   872                          	; a = 8*a*a, b1 = 8*b*b
   873  4842 a5dc85c0a5de85c2   	+MOV32 gf_eaa,gf_ea
   874  484a a20300             	ldx #3
   875                          @sh:
   876  484d 06c026c2           	+LSL32 gf_ea
   877  4851 06c826ca           	+LSL32 gf_eb1
   878  4855 ca                 	dex
   879  4856 d0f5               	bne @sh
   880  4858 a20e00             	ldx #14
   881                          @c:
   882  485b b508               	lda d2,x
   883  485d 95b0               	sta gf_ex0,x
   884  485f ca                 	dex
   885  4860 ca                 	dex
   886  4861 10f8               	bpl @c
   887                          @loop:
   888  4863 206349             	jsr gf_eld			; d2 = x0, d3 = y0, d4 = x1
   889  4866 206f49             	jsr gf_row
   890  4869 a5bc850ca5be850e   	+MOV32 gf_ey1,d3
   891  4871 206f49             	jsr gf_row
   892  4874 a5d4               	lda gf_eerr
   893  4876 0a                 	asl
   894  4877 8500               	sta d0
   895  4879 a5d6               	lda gf_eerr+2
   896  487b 2a                 	rol
   897  487c 8502               	sta d0+2			; e2
   898  487e a5d0c500a5d2e502...	+gf_slt gf_edy,d0
   899  488b 3028               	bmi @nx
   900  488d e6b4d002e6b6       	+INC32 gf_ey0			; y step
   901  4893 a5bcd002c6bec6bc   	+DEC32 gf_ey1
   902  489b 18a5d065c085d0a5...	+ADD32 gf_ea,gf_edy
   903  48a8 18a5d465d085d4a5...	+ADD32 gf_edy,gf_eerr
   904                          @nx:
   905  48b5 a500c5cca502e5ce...	+gf_slt d0,gf_edx
   906  48c2 1019               	bpl @xs
   907  48c4 a5d4               	lda gf_eerr
   908  48c6 0a                 	asl
   909  48c7 8504               	sta d1
   910  48c9 a5d6               	lda gf_eerr+2
   911  48cb 2a                 	rol
   912  48cc 8506               	sta d1+2
   913  48ce a5d0c504a5d2e506...	+gf_slt gf_edy,d1
   914  48db 1028               	bpl @ny
   915                          @xs:
   916  48dd e6b0d002e6b2       	+INC32 gf_ex0			; x step
   917  48e3 a5b8d002c6bac6b8   	+DEC32 gf_ex1
   918  48eb 18a5cc65c885cca5...	+ADD32 gf_eb1,gf_edx
   919  48f8 18a5d465cc85d4a5...	+ADD32 gf_edx,gf_eerr
   920                          @ny:
   921  4905 a5b8c5b0a5bae5b2...	+gf_slt gf_ex1,gf_ex0
   922  4912 3003               	bmi @tip
   923  4914 4c6348             	jmp @loop
   924                          	; flat ellipses: finish the tips
   925                          @tip:
   926  4917 38                 	sec
   927  4918 a5b4               	lda gf_ey0
   928  491a e5bc               	sbc gf_ey1
   929  491c 8500               	sta d0
   930  491e a5b6               	lda gf_ey0+2
   931  4920 e5be               	sbc gf_ey1+2
   932  4922 8502               	sta d0+2
   933  4924 a500c5c4a502e5c6...	+gf_slt d0,gf_eb
   934  4931 102f               	bpl @done
   935  4933 206349             	jsr gf_eld
   936  4936 a508d002c60ac608   	+DEC32 d2
   937  493e e610d002e612       	+INC32 d4
   938  4944 206f49             	jsr gf_row
   939  4947 e6b4d002e6b6       	+INC32 gf_ey0
   940  494d a5bc850ca5be850e   	+MOV32 gf_ey1,d3
   941  4955 206f49             	jsr gf_row
   942  4958 a5bcd002c6bec6bc   	+DEC32 gf_ey1
   943  4960 80b5               	bra @tip
   944                          @done:
   945  4962 60                 	rts
   946                          
   947                          ; d2-d5 = the ellipse's x0, y0, x1, y1
   948                          gf_eld:
   949  4963 a20e00             	ldx #14
   950                          @l:
   951  4966 b5b0               	lda gf_ex0,x
   952  4968 9508               	sta d2,x
   953  496a ca                 	dex
   954  496b ca                 	dex
   955  496c 10f8               	bpl @l
   956  496e 60                 	rts
   957                          
   958                          ; row D3: the points D2 and D4, or everything between them
   959                          gf_row:
   960  496f a5d8               	lda gf_efill
   961  4971 f003               	beq @p
   962  4973 4c4244             	jmp hline
   963                          @p:
   964  4976 20ad43             	jsr pset
   965  4979 a20800             	ldx #d2
   966  497c 20a246             	jsr gf_swap
   967  497f 20ad43             	jsr pset
   968  4982 a20800             	ldx #d2
   969  4985 4ca246             	jmp gf_swap
   970                          
   971                          ; ---------------------------------------------------------------- FP unit helpers
   972                          
   973                          ; FARG = A (a positive integer)
   974                          gf_argn:
   975  4988 8504               	sta d1
   976  498a 6406               	stz d1+2
   977  498c 209749             	jsr gf_wri
   978  498f a96000             	lda #XA
   979  4992 a24700             	ldx #FP_ILOAD-IO
   980  4995 8021               	bra gf_fa
   981                          ; FPINT = D1, sign extended
   982                          gf_wri:
   983  4997 a504               	lda d1
   984  4999 8fd8fc1b           	sta FPINT
   985  499d a506               	lda d1+2
   986  499f 8fdafc1b           	sta FPINT+2
   987  49a3 c90080             	cmp #$8000
   988  49a6 a90000             	lda #0
   989  49a9 9001               	bcc @p
   990  49ab 3a                 	dec
   991                          @p:
   992  49ac 8fdcfc1b           	sta FPINT+4
   993  49b0 8fdefc1b           	sta FPINT+6
   994  49b4 60                 	rts
   995                          
   996                          ; FP command: X = the soft switch (FP_xxx - IO), the command X (gf_fx) or A (gf_fa)
   997                          gf_fx:
   998  49b5 a92000             	lda #X
   999                          gf_fa:
  1000  49b8 e220               	+A8
  1001  49ba 9f00fc1b           	sta IO,x
  1002  49be c220               	+A16
  1003  49c0 60                 	rts
  1004                          
  1005                          ; FARG (A = xx) = the float at D_xx(A6)
  1006                          gf_argD:
  1007  49c1 20f549             	jsr gf_ptr
  1008  49c4 a91000             	lda #FPARG-FPACC
  1009  49c7 8006               	bra gf_get
  1010                          ; FACC = the float at D_xx(A6) (A = xx)
  1011                          gf_accD:
  1012  49c9 20f549             	jsr gf_ptr
  1013  49cc a90000             	lda #0
  1014                          ; FACC (A = 0) or FARG (A = 16) = the float at (gf_p)
  1015                          gf_get:
  1016  49cf 8580               	sta gf_k
  1017  49d1 a00800             	ldy #8
  1018                          @l:
  1019  49d4 98                 	tya
  1020  49d5 0580               	ora gf_k
  1021  49d7 aa                 	tax
  1022  49d8 b798               	lda [gf_p],y
  1023  49da 9fe0fc1b           	sta FPACC,x
  1024  49de 88                 	dey
  1025  49df 88                 	dey
  1026  49e0 10f2               	bpl @l
  1027  49e2 60                 	rts
  1028                          
  1029                          ; the float at D_xx(A6) (A = xx) = FACC
  1030                          gf_stD:
  1031  49e3 20f549             	jsr gf_ptr
  1032  49e6 a00800             	ldy #8
  1033                          @l:
  1034  49e9 bb                 	tyx
  1035  49ea bfe0fc1b           	lda FPACC,x
  1036  49ee 9798               	sta [gf_p],y
  1037  49f0 88                 	dey
  1038  49f1 88                 	dey
  1039  49f2 10f5               	bpl @l
  1040  49f4 60                 	rts
  1041                          
  1042                          ; gf_p = the address of D_xx(A6) (A = xx)
  1043                          gf_ptr:
  1044  49f5 18                 	clc
  1045  49f6 6538               	adc a6
  1046  49f8 8598               	sta gf_p
  1047  49fa a53a               	lda a6+2
  1048  49fc 690000             	adc #0
  1049  49ff 859a               	sta gf_p+2
  1050  4a01 60                 	rts
  1051                          
  1052                          ; FARG = FACC
  1053                          gf_a2r:
  1054  4a02 a20800             	ldx #8
  1055                          @l:
  1056  4a05 bfe0fc1b           	lda FPACC,x
  1057  4a09 9ff0fc1b           	sta FPARG,x
  1058  4a0d ca                 	dex
  1059  4a0e ca                 	dex
  1060  4a0f 10f4               	bpl @l
  1061  4a11 60                 	rts
  1062                          
  1063                          ; Z clear if FACC is negative
  1064                          gf_neg:
  1065  4a12 a25300             	ldx #FP_CLASS-IO
  1066  4a15 20b549             	jsr gf_fx
  1067  4a18 afbffc1b           	lda FPCOND
  1068  4a1c 290200             	and #2
  1069  4a1f 60                 	rts
  1070                          
  1071                          ; ---------------------------------------------------------------- gradients
  1072                          
  1073                          ; DITHER(0 or 1): gradients dithered (1, the start) or in plain bands (0)
  1074                          st_dither:
  1075  4a20 200942             	jsr gf_arg1
  1076  4a23 a502               	lda d0+2
  1077  4a25 d012               	bne @fc
  1078  4a27 a500               	lda d0
  1079  4a29 c90200             	cmp #2
  1080  4a2c b00b               	bcs @fc
  1081  4a2e 3a                 	dec				; 0: $ff, no dither
  1082  4a2f a08207e2209738c2...	+STDB D_NODITHER
  1083  4a38 60                 	rts
  1084                          @fc:
  1085  4a39 4ca280             	jmp fcerr
  1086                          
  1087                          ; GRADRECTANGLE(x1, y1, x2, y2, start, end, angle)
  1088                          ; GRADCIRCLE(x1, y1, x2, y2, start, end, angle)
  1089                          ; Like FILLRECTANGLE / FILLCIRCLE, blending from the start color to the end color
  1090                          ; (12 bit $RGB, as in the 4096 color modes; the blend is worked out at 8 bits a channel
  1091                          ; and dithered, so it comes out smooth). The angle (0-360 degrees, clockwise like a
  1092                          ; compass) says where the start color is, seen from the middle: 0 = the top, 90 = the
  1093                          ; right edge, 180 = the bottom, 270 = the left; the end color is on the opposite side.
  1094                          ; Only in the 4096 color modes (4-6): in modes 0-2 nothing is drawn
  1095                          st_gradrect:
  1096  4a3c 6418               	stz d6
  1097  4a3e 641a               	stz d6+2
  1098  4a40 8007               	bra grad
  1099                          st_gradcircle:
  1100  4a42 a90100             	lda #1
  1101  4a45 8518               	sta d6
  1102  4a47 641a               	stz d6+2
  1103                          grad:
  1104  4a49 a518               	lda d6
  1105  4a4b 48                 	pha
  1106  4a4c a92800             	lda #'('
  1107  4a4f 20c541             	jsr gf_skip
  1108  4a52 48                 	pha				; parentheses?
  1109  4a53 a90000             	lda #0
  1110  4a56 48                 	pha				; the argument
  1111                          @al:
  1112  4a57 20df41             	jsr gf_int32
  1113  4a5a a301               	lda 1,s
  1114  4a5c c90400             	cmp #4
  1115  4a5f 900d               	bcc @st				; a coordinate
  1116  4a61 a506               	lda d1+2			; a color: 12 bits, $RGB
  1117  4a63 d076               	bne @fc
  1118  4a65 a504               	lda d1
  1119  4a67 c90010             	cmp #$1000
  1120  4a6a b06f               	bcs @fc
  1121  4a6c a301               	lda 1,s
  1122                          @st:
  1123  4a6e 0a                 	asl
  1124  4a6f 0a                 	asl
  1125  4a70 69c001             	adc #D_GARG
  1126  4a73 a8                 	tay
  1127  4a74 20f741             	jsr gf_std1
  1128  4a77 a92c008500209e0f   	+EXPECT ','
  1129  4a7f 68                 	pla
  1130  4a80 1a                 	inc
  1131  4a81 48                 	pha
  1132  4a82 c90600             	cmp #6
  1133  4a85 90d0               	bcc @al
  1134  4a87 68                 	pla
  1135                          	; the angle: 0-360
  1136  4a88 20667f             	jsr evalnum
  1137  4a8b 18a5386980008520...	+LEAD D_VA,a0
  1138  4a9a 20aa74             	jsr toflt
  1139  4a9d a98400             	lda #D_VA+4
  1140  4aa0 20c949             	jsr gf_accD
  1141  4aa3 20124a             	jsr gf_neg
  1142  4aa6 d033               	bne @fc				; negative
  1143  4aa8 a96801             	lda #360
  1144  4aab 208849             	jsr gf_argn
  1145  4aae a24f00             	ldx #FP_CMP-IO
  1146  4ab1 20b549             	jsr gf_fx
  1147  4ab4 afbffc1b           	lda FPCOND
  1148  4ab8 290400             	and #4
  1149  4abb d01e               	bne @fc				; over 360
  1150  4abd 68                 	pla
  1151  4abe f008               	beq @np
  1152  4ac0 a929008500209e0f   	+EXPECT ')'
  1153                          @np:
  1154  4ac8 207542             	jsr gsetup			; (not a graphics mode: Illegal function call)
  1155  4acb 68                 	pla
  1156  4acc 8518               	sta d6
  1157  4ace 641a               	stz d6+2
  1158  4ad0 a0ea01b73829ff00   	+LDDB D_GDEEP
  1159  4ad8 d004               	bne @go
  1160  4ada 60                 	rts				; modes 0-2: nothing to do
  1161                          @fc:
  1162  4adb 4ca280             	jmp fcerr
  1163                          @go:
  1164                          	; the direction: the start color at bearing a (0 = up, clockwise) means values grow
  1165                          	; toward the opposite side, along (-sin a, cos a) on the screen (y goes down). In
  1166                          	; fixed point, 4096 = 1
  1167  4ade a98400             	lda #D_VA+4
  1168  4ae1 20c949             	jsr gf_accD
  1169  4ae4 a97000             	lda #XA+16			; FARG = pi
  1170  4ae7 a24000             	ldx #FP_INIT-IO
  1171  4aea 20b849             	jsr gf_fa
  1172  4aed a24200             	ldx #FP_MUL-IO
  1173  4af0 20b549             	jsr gf_fx
  1174  4af3 a9b400             	lda #180
  1175  4af6 208849             	jsr gf_argn
  1176  4af9 a24300             	ldx #FP_DIV-IO
  1177  4afc 20b549             	jsr gf_fx			; radians
  1178  4aff a9a400             	lda #D_VC+4
  1179  4b02 20e349             	jsr gf_stD
  1180  4b05 a24a00             	ldx #FP_SIN-IO
  1181  4b08 20b549             	jsr gf_fx
  1182  4b0b 20c74c             	jsr @fix
  1183  4b0e a90000             	lda #0
  1184  4b11 38                 	sec
  1185  4b12 e504               	sbc d1
  1186  4b14 a06807             	ldy #D_GDX
  1187  4b17 9738               	sta [a6],y
  1188  4b19 a9a400             	lda #D_VC+4
  1189  4b1c 20c949             	jsr gf_accD
  1190  4b1f a24b00             	ldx #FP_COS-IO
  1191  4b22 20b549             	jsr gf_fx
  1192  4b25 20c74c             	jsr @fix
  1193  4b28 a504               	lda d1
  1194  4b2a a06a07             	ldy #D_GDY
  1195  4b2d 9738               	sta [a6],y
  1196                          	; the colors: $RGB, each channel 0-15 made 0-255 (so the blend can be dithered)
  1197  4b2f a0d001             	ldy #D_GARG+16
  1198  4b32 b738               	lda [a6],y
  1199  4b34 8592               	sta gf_c0			; start
  1200  4b36 a0d401             	ldy #D_GARG+20
  1201  4b39 b738               	lda [a6],y
  1202  4b3b 8594               	sta gf_c1			; end
  1203  4b3d a20000             	ldx #0				; red, then green, then blue
  1204                          @cl:
  1205  4b40 a592               	lda gf_c0
  1206  4b42 20ef4c             	jsr @n17
  1207  4b45 8580               	sta gf_k
  1208  4b47 8a                 	txa
  1209  4b48 18                 	clc
  1210  4b49 697807             	adc #D_GC1
  1211  4b4c a8                 	tay
  1212  4b4d a580               	lda gf_k
  1213  4b4f e220               	+A8
  1214  4b51 9738               	sta [a6],y
  1215  4b53 c220               	+A16
  1216  4b55 a594               	lda gf_c1
  1217  4b57 20ef4c             	jsr @n17
  1218  4b5a 38                 	sec
  1219  4b5b e580               	sbc gf_k
  1220  4b5d 48                 	pha
  1221  4b5e 8a                 	txa
  1222  4b5f 0a                 	asl
  1223  4b60 697c07             	adc #D_GDR
  1224  4b63 a8                 	tay
  1225  4b64 68                 	pla
  1226  4b65 9738               	sta [a6],y
  1227  4b67 a00400             	ldy #4
  1228                          @c4:
  1229  4b6a 0692               	asl gf_c0
  1230  4b6c 0694               	asl gf_c1
  1231  4b6e 88                 	dey
  1232  4b6f d0f9               	bne @c4
  1233  4b71 e8                 	inx
  1234  4b72 e00300             	cpx #3
  1235  4b75 d0c9               	bne @cl
  1236                          	; the corners, in order
  1237  4b77 204d46             	jsr gf_ldargs
  1238  4b7a 208946             	jsr gorder
  1239                          	; x and y parts of the value at the corners, 64 bits each: x0*dx x1*dx y0*dy y1*dy
  1240  4b7d a20800             	ldx #d2
  1241  4b80 a06807             	ldy #D_GDX
  1242  4b83 203c4d             	jsr gf_m64
  1243  4b86 a2b000             	ldx #gf_p0
  1244  4b89 20a74d             	jsr gf_stq
  1245  4b8c a21000             	ldx #d4
  1246  4b8f a06807             	ldy #D_GDX
  1247  4b92 203c4d             	jsr gf_m64
  1248  4b95 a2b800             	ldx #gf_p1
  1249  4b98 20a74d             	jsr gf_stq
  1250  4b9b a20c00             	ldx #d3
  1251  4b9e a06a07             	ldy #D_GDY
  1252  4ba1 203c4d             	jsr gf_m64
  1253  4ba4 a2c000             	ldx #gf_p2
  1254  4ba7 20a74d             	jsr gf_stq
  1255  4baa a21400             	ldx #d5
  1256  4bad a06a07             	ldy #D_GDY
  1257  4bb0 203c4d             	jsr gf_m64
  1258  4bb3 a2c800             	ldx #gf_p3
  1259  4bb6 20a74d             	jsr gf_stq
  1260  4bb9 a518               	lda d6
  1261  4bbb d016               	bne @ell
  1262                          	; a rectangle: the smallest and largest of the corners' sums
  1263  4bbd 6496               	stz gf_mf
  1264  4bbf 20fc4c             	jsr @mm
  1265  4bc2 a2d000             	ldx #gf_mn
  1266  4bc5 20a74d             	jsr gf_stq			; the min
  1267  4bc8 a90080             	lda #$8000
  1268  4bcb 8596               	sta gf_mf
  1269  4bcd 20fc4c             	jsr @mm				; the max
  1270  4bd0 829400             	brl @range
  1271                          @ell:
  1272                          	; an ellipse: the middle +- sqrt(A^2 + B^2), A and B half the x and y spans
  1273  4bd3 a2b800             	ldx #gf_p1
  1274  4bd6 20964d             	jsr gf_ldq
  1275  4bd9 a2b000             	ldx #gf_p0
  1276  4bdc 20d24d             	jsr gf_subq
  1277  4bdf 20034e             	jsr gf_asrq			; A
  1278  4be2 20204d             	jsr @sq
  1279  4be5 a9a400             	lda #D_VC+4
  1280  4be8 20e349             	jsr gf_stD
  1281  4beb a2c800             	ldx #gf_p3
  1282  4bee 20964d             	jsr gf_ldq
  1283  4bf1 a2c000             	ldx #gf_p2
  1284  4bf4 20d24d             	jsr gf_subq
  1285  4bf7 20034e             	jsr gf_asrq			; B
  1286  4bfa 20204d             	jsr @sq
  1287  4bfd a9a400             	lda #D_VC+4
  1288  4c00 20c149             	jsr gf_argD
  1289  4c03 a24400             	ldx #FP_ADD-IO
  1290  4c06 20b549             	jsr gf_fx
  1291  4c09 a92100             	lda #X+1			; sqrt
  1292  4c0c a25200             	ldx #FP_FUNC-IO
  1293  4c0f 20b849             	jsr gf_fa
  1294  4c12 a92700             	lda #X+7			; rounded
  1295  4c15 a25200             	ldx #FP_FUNC-IO
  1296  4c18 20b849             	jsr gf_fa
  1297  4c1b a25400             	ldx #FP_ISAVEC-IO
  1298  4c1e 20b549             	jsr gf_fx
  1299  4c21 a20600             	ldx #6
  1300                          @fq:
  1301  4c24 bfd8fc1b           	lda FPINT,x
  1302  4c28 95a8               	sta gf_t,x			; e
  1303  4c2a ca                 	dex
  1304  4c2b ca                 	dex
  1305  4c2c 10f6               	bpl @fq
  1306  4c2e a2b000             	ldx #gf_p0			; the middle: the sum of all four, halved
  1307  4c31 20964d             	jsr gf_ldq
  1308  4c34 a2b800             	ldx #gf_p1
  1309  4c37 20b84d             	jsr gf_addq
  1310  4c3a a2c000             	ldx #gf_p2
  1311  4c3d 20b84d             	jsr gf_addq
  1312  4c40 a2c800             	ldx #gf_p3
  1313  4c43 20b84d             	jsr gf_addq
  1314  4c46 20034e             	jsr gf_asrq
  1315  4c49 a2d800             	ldx #gf_mx
  1316  4c4c 20a74d             	jsr gf_stq
  1317  4c4f a2a800             	ldx #gf_t
  1318  4c52 20d24d             	jsr gf_subq			; middle - e
  1319  4c55 a2d000             	ldx #gf_mn
  1320  4c58 20a74d             	jsr gf_stq
  1321  4c5b a2d800             	ldx #gf_mx
  1322  4c5e 20964d             	jsr gf_ldq
  1323  4c61 a2a800             	ldx #gf_t
  1324  4c64 20b84d             	jsr gf_addq			; middle + e
  1325                          @range:
  1326                          	; Q = the max: the range is max - min
  1327  4c67 a2d000             	ldx #gf_mn
  1328  4c6a 20d24d             	jsr gf_subq
  1329  4c6d a08c07             	ldy #D_GRANGE
  1330  4c70 a2a000             	ldx #gf_q
  1331  4c73 20114e             	jsr gf_xput
  1332  4c76 a08407             	ldy #D_GMIN
  1333  4c79 a2d000             	ldx #gf_mn
  1334  4c7c 20114e             	jsr gf_xput
  1335  4c7f 6480               	stz gf_k			; the shift that brings it under 65536
  1336                          @sh:
  1337  4c81 a5a2               	lda gf_q+2
  1338  4c83 05a4               	ora gf_q+4
  1339  4c85 05a6               	ora gf_q+6
  1340  4c87 f00c               	beq @sd
  1341  4c89 46a6               	lsr gf_q+6
  1342  4c8b 66a4               	ror gf_q+4
  1343  4c8d 66a2               	ror gf_q+2
  1344  4c8f 66a0               	ror gf_q
  1345  4c91 e680               	inc gf_k
  1346  4c93 80ec               	bra @sh
  1347                          @sd:
  1348  4c95 a580               	lda gf_k
  1349  4c97 a07407             	ldy #D_GSHIFT
  1350  4c9a 9738               	sta [a6],y
  1351  4c9c a5a0               	lda gf_q
  1352  4c9e a07607             	ldy #D_GRNG16
  1353  4ca1 9738               	sta [a6],y
  1354  4ca3 a9ff00             	lda #$ff
  1355  4ca6 a06607e2209738c2...	+STDB D_GRAD
  1356  4caf a518               	lda d6
  1357  4cb1 d005               	bne @c
  1358  4cb3 200c47             	jsr fillrect_core
  1359  4cb6 8003               	bra @done
  1360                          @c:
  1361  4cb8 204d47             	jsr ellipse_core		; (D6 = 1: filled)
  1362                          @done:
  1363  4cbb a06607e220a90097...	+CLRDB D_GRAD
  1364  4cc6 60                 	rts
  1365                          ; FACC * 4096, rounded -> D1
  1366                          @fix:
  1367  4cc7 a90010             	lda #4096
  1368  4cca 208849             	jsr gf_argn
  1369  4ccd a24200             	ldx #FP_MUL-IO
  1370  4cd0 20b549             	jsr gf_fx
  1371  4cd3 a92700             	lda #X+7
  1372  4cd6 a25200             	ldx #FP_FUNC-IO
  1373  4cd9 20b849             	jsr gf_fa
  1374  4cdc a25400             	ldx #FP_ISAVEC-IO
  1375  4cdf 20b549             	jsr gf_fx
  1376  4ce2 afd8fc1b           	lda FPINT
  1377  4ce6 8504               	sta d1
  1378  4ce8 afdafc1b           	lda FPINT+2
  1379  4cec 8506               	sta d1+2
  1380  4cee 60                 	rts
  1381                          ; the channel in bits 8-11 of A, 0-15, made 0-255
  1382                          @n17:
  1383  4cef eb                 	xba
  1384  4cf0 290f00             	and #15
  1385  4cf3 8584               	sta gf_sg
  1386  4cf5 0a                 	asl
  1387  4cf6 0a                 	asl
  1388  4cf7 0a                 	asl
  1389  4cf8 0a                 	asl
  1390  4cf9 0584               	ora gf_sg
  1391  4cfb 60                 	rts
  1392                          ; Q = the min (gf_mf = 0) or max ($8000) of x0*dx and x1*dx, plus that of y0*dy and y1*dy
  1393                          @mm:
  1394  4cfc a2b000             	ldx #gf_p0
  1395  4cff 20964d             	jsr gf_ldq
  1396  4d02 a2b800             	ldx #gf_p1
  1397  4d05 208e4d             	jsr gf_mmq
  1398  4d08 a2a800             	ldx #gf_t
  1399  4d0b 20a74d             	jsr gf_stq
  1400  4d0e a2c000             	ldx #gf_p2
  1401  4d11 20964d             	jsr gf_ldq
  1402  4d14 a2c800             	ldx #gf_p3
  1403  4d17 208e4d             	jsr gf_mmq
  1404  4d1a a2a800             	ldx #gf_t
  1405  4d1d 4cb84d             	jmp gf_addq
  1406                          ; Q (a 64 bit integer) squared, as a float in FACC
  1407                          @sq:
  1408  4d20 a20600             	ldx #6
  1409                          @sl:
  1410  4d23 b5a0               	lda gf_q,x
  1411  4d25 9fd8fc1b           	sta FPINT,x
  1412  4d29 ca                 	dex
  1413  4d2a ca                 	dex
  1414  4d2b 10f6               	bpl @sl
  1415  4d2d a24700             	ldx #FP_ILOAD-IO
  1416  4d30 20b549             	jsr gf_fx
  1417  4d33 20024a             	jsr gf_a2r
  1418  4d36 a24200             	ldx #FP_MUL-IO
  1419  4d39 4cb549             	jmp gf_fx
  1420                          
  1421                          ; Q (gf_q, 64 bits) = the long at X (32 bits, signed) * the word at D_yy(A6) (Y = yy,
  1422                          ; signed)
  1423                          gf_m64:
  1424  4d3c 6484               	stz gf_sg
  1425  4d3e b500               	lda 0,x
  1426  4d40 8560               	sta rt_x
  1427  4d42 b502               	lda 2,x
  1428  4d44 8562               	sta rt_x+2
  1429  4d46 1011               	bpl @a
  1430  4d48 38a90000e5608560...	+NEG32 rt_x
  1431  4d57 e684               	inc gf_sg
  1432                          @a:
  1433  4d59 6466               	stz rt_y+2
  1434  4d5b b738               	lda [a6],y
  1435  4d5d 1006               	bpl @b
  1436  4d5f 49ffff             	eor #$ffff
  1437  4d62 1a                 	inc
  1438  4d63 e684               	inc gf_sg
  1439                          @b:
  1440  4d65 8564               	sta rt_y
  1441  4d67 20f600             	jsr rt_mulu32
  1442  4d6a a20600             	ldx #6
  1443                          @c:
  1444  4d6d b568               	lda rt_r,x
  1445  4d6f 95a0               	sta gf_q,x
  1446  4d71 ca                 	dex
  1447  4d72 ca                 	dex
  1448  4d73 10f8               	bpl @c
  1449  4d75 a584               	lda gf_sg
  1450  4d77 4a                 	lsr
  1451  4d78 9013               	bcc @r
  1452  4d7a a20000             	ldx #0				; Q = -Q
  1453  4d7d 38                 	sec
  1454                          @n:
  1455  4d7e a90000             	lda #0
  1456  4d81 f5a0               	sbc gf_q,x
  1457  4d83 95a0               	sta gf_q,x
  1458  4d85 e8                 	inx
  1459  4d86 e8                 	inx
  1460  4d87 8a                 	txa
  1461  4d88 290800             	and #8
  1462  4d8b f0f1               	beq @n
  1463                          @r:
  1464  4d8d 60                 	rts
  1465                          
  1466                          ; Q = the smaller (gf_mf = 0) or the larger (gf_mf = $8000) of Q and the 64 bits at X
  1467                          ; (signed)
  1468                          gf_mmq:
  1469  4d8e 20ec4d             	jsr gf_cmpq
  1470  4d91 4596               	eor gf_mf
  1471  4d93 1001               	bpl gf_ldq
  1472  4d95 60                 	rts
  1473                          ; Q = the 64 bits at X (direct page)
  1474                          gf_ldq:
  1475  4d96 b500               	lda 0,x
  1476  4d98 85a0               	sta gf_q
  1477  4d9a b502               	lda 2,x
  1478  4d9c 85a2               	sta gf_q+2
  1479  4d9e b504               	lda 4,x
  1480  4da0 85a4               	sta gf_q+4
  1481  4da2 b506               	lda 6,x
  1482  4da4 85a6               	sta gf_q+6
  1483  4da6 60                 	rts
  1484                          ; the 64 bits at X = Q
  1485                          gf_stq:
  1486  4da7 a5a0               	lda gf_q
  1487  4da9 9500               	sta 0,x
  1488  4dab a5a2               	lda gf_q+2
  1489  4dad 9502               	sta 2,x
  1490  4daf a5a4               	lda gf_q+4
  1491  4db1 9504               	sta 4,x
  1492  4db3 a5a6               	lda gf_q+6
  1493  4db5 9506               	sta 6,x
  1494  4db7 60                 	rts
  1495                          ; Q = Q + the 64 bits at X
  1496                          gf_addq:
  1497  4db8 18                 	clc
  1498  4db9 a5a0               	lda gf_q
  1499  4dbb 7500               	adc 0,x
  1500  4dbd 85a0               	sta gf_q
  1501  4dbf a5a2               	lda gf_q+2
  1502  4dc1 7502               	adc 2,x
  1503  4dc3 85a2               	sta gf_q+2
  1504  4dc5 a5a4               	lda gf_q+4
  1505  4dc7 7504               	adc 4,x
  1506  4dc9 85a4               	sta gf_q+4
  1507  4dcb a5a6               	lda gf_q+6
  1508  4dcd 7506               	adc 6,x
  1509  4dcf 85a6               	sta gf_q+6
  1510  4dd1 60                 	rts
  1511                          ; Q = Q - the 64 bits at X
  1512                          gf_subq:
  1513  4dd2 38                 	sec
  1514  4dd3 a5a0               	lda gf_q
  1515  4dd5 f500               	sbc 0,x
  1516  4dd7 85a0               	sta gf_q
  1517  4dd9 a5a2               	lda gf_q+2
  1518  4ddb f502               	sbc 2,x
  1519  4ddd 85a2               	sta gf_q+2
  1520  4ddf a5a4               	lda gf_q+4
  1521  4de1 f504               	sbc 4,x
  1522  4de3 85a4               	sta gf_q+4
  1523  4de5 a5a6               	lda gf_q+6
  1524  4de7 f506               	sbc 6,x
  1525  4de9 85a6               	sta gf_q+6
  1526  4deb 60                 	rts
  1527                          ; N set (and bit 15 of A) if Q < the 64 bits at X (signed)
  1528                          gf_cmpq:
  1529  4dec 38                 	sec
  1530  4ded a5a0               	lda gf_q
  1531  4def f500               	sbc 0,x
  1532  4df1 a5a2               	lda gf_q+2
  1533  4df3 f502               	sbc 2,x
  1534  4df5 a5a4               	lda gf_q+4
  1535  4df7 f504               	sbc 4,x
  1536  4df9 a5a6               	lda gf_q+6
  1537  4dfb f506               	sbc 6,x
  1538  4dfd 5003               	bvc @v
  1539  4dff 490080             	eor #$8000
  1540                          @v:
  1541  4e02 60                 	rts
  1542                          ; Q = Q / 2 (signed)
  1543                          gf_asrq:
  1544  4e03 a5a6               	lda gf_q+6
  1545  4e05 c90080             	cmp #$8000
  1546  4e08 66a6               	ror gf_q+6
  1547  4e0a 66a4               	ror gf_q+4
  1548  4e0c 66a2               	ror gf_q+2
  1549  4e0e 66a0               	ror gf_q
  1550  4e10 60                 	rts
  1551                          ; the 64 bits at D_yy(A6) (Y = yy) = the 64 bits at X (direct page)
  1552                          gf_xput:
  1553  4e11 a90400             	lda #4
  1554  4e14 8584               	sta gf_sg
  1555                          @l:
  1556  4e16 b500               	lda 0,x
  1557  4e18 9738               	sta [a6],y
  1558  4e1a e8                 	inx
  1559  4e1b e8                 	inx
  1560  4e1c c8                 	iny
  1561  4e1d c8                 	iny
  1562  4e1e c684               	dec gf_sg
  1563  4e20 d0f4               	bne @l
  1564  4e22 60                 	rts
  1565                          ; the 64 bits at X (direct page) = the 64 bits at D_yy(A6) (Y = yy)
  1566                          gf_xget:
  1567  4e23 a90400             	lda #4
  1568  4e26 8584               	sta gf_sg
  1569                          @l:
  1570  4e28 b738               	lda [a6],y
  1571  4e2a 9500               	sta 0,x
  1572  4e2c e8                 	inx
  1573  4e2d e8                 	inx
  1574  4e2e c8                 	iny
  1575  4e2f c8                 	iny
  1576  4e30 c684               	dec gf_sg
  1577  4e32 d0f4               	bne @l
  1578  4e34 60                 	rts
  1579                          
  1580                          ; the gradient's color at (D2, D3) -> D0 (a 4096 color pixel, not swapped: see the top).
  1581                          ; keeps everything else
  1582                          gradpix:
  1583  4e35 a508               	lda d2
  1584  4e37 8560               	sta rt_x
  1585  4e39 a06807             	ldy #D_GDX
  1586  4e3c b738               	lda [a6],y
  1587  4e3e 8564               	sta rt_y
  1588  4e40 203100             	jsr rt_muls16
  1589  4e43 a56885a0a56a85a2   	+MOV32 rt_r,gf_q
  1590  4e4b a50c               	lda d3
  1591  4e4d 8560               	sta rt_x
  1592  4e4f a06a07             	ldy #D_GDY
  1593  4e52 b738               	lda [a6],y
  1594  4e54 8564               	sta rt_y
  1595  4e56 203100             	jsr rt_muls16
  1596  4e59 18a5a0656885a0a5...	+ADD32 rt_r,gf_q		; the value here (64 bits)
  1597  4e66 a5a2               	lda gf_q+2
  1598  4e68 c90080             	cmp #$8000
  1599  4e6b a90000             	lda #0
  1600  4e6e 9001               	bcc @x
  1601  4e70 3a                 	dec
  1602                          @x:
  1603  4e71 85a4               	sta gf_q+4
  1604  4e73 85a6               	sta gf_q+6
  1605  4e75 a20000             	ldx #0				; how far along from the start
  1606  4e78 a08407             	ldy #D_GMIN
  1607  4e7b 38                 	sec
  1608                          @s:
  1609  4e7c b5a0               	lda gf_q,x
  1610  4e7e f738               	sbc [a6],y
  1611  4e80 95a0               	sta gf_q,x
  1612  4e82 c8                 	iny
  1613  4e83 c8                 	iny
  1614  4e84 e8                 	inx
  1615  4e85 e8                 	inx
  1616  4e86 8a                 	txa
  1617  4e87 290800             	and #8
  1618  4e8a f0f0               	beq @s
  1619  4e8c a5a6               	lda gf_q+6
  1620  4e8e 1008               	bpl @p
  1621  4e90 64a0               	stz gf_q
  1622  4e92 64a2               	stz gf_q+2
  1623  4e94 64a4               	stz gf_q+4
  1624  4e96 64a6               	stz gf_q+6
  1625                          @p:
  1626  4e98 a20000             	ldx #0				; no further than the end
  1627  4e9b a08c07             	ldy #D_GRANGE
  1628  4e9e 38                 	sec
  1629                          @c:
  1630  4e9f b738               	lda [a6],y
  1631  4ea1 f5a0               	sbc gf_q,x
  1632  4ea3 c8                 	iny
  1633  4ea4 c8                 	iny
  1634  4ea5 e8                 	inx
  1635  4ea6 e8                 	inx
  1636  4ea7 8a                 	txa
  1637  4ea8 290800             	and #8
  1638  4eab f0f2               	beq @c
  1639  4ead b009               	bcs @q
  1640  4eaf a08c07             	ldy #D_GRANGE
  1641  4eb2 a2a000             	ldx #gf_q
  1642  4eb5 20234e             	jsr gf_xget
  1643                          @q:
  1644  4eb8 6486               	stz gf_f			; the fraction, 0-256
  1645  4eba a07607             	ldy #D_GRNG16
  1646  4ebd b738               	lda [a6],y
  1647  4ebf f033               	beq @f
  1648  4ec1 8564               	sta rt_y
  1649  4ec3 a07407             	ldy #D_GSHIFT			; shift right: then it's under 65536
  1650  4ec6 b738               	lda [a6],y
  1651  4ec8 aa                 	tax
  1652                          @sl:
  1653  4ec9 ca                 	dex
  1654  4eca 300a               	bmi @sd
  1655  4ecc 46a6               	lsr gf_q+6
  1656  4ece 66a4               	ror gf_q+4
  1657  4ed0 66a2               	ror gf_q+2
  1658  4ed2 66a0               	ror gf_q
  1659  4ed4 80f3               	bra @sl
  1660                          @sd:
  1661  4ed6 a5a0               	lda gf_q			; (that, 16 bits) << 8 / the range
  1662  4ed8 eb                 	xba
  1663  4ed9 aa                 	tax
  1664  4eda 2900ff             	and #$ff00
  1665  4edd 8560               	sta rt_x
  1666  4edf 8a                 	txa
  1667  4ee0 29ff00             	and #$00ff
  1668  4ee3 8562               	sta rt_x+2
  1669  4ee5 206300             	jsr rt_divu16
  1670  4ee8 a568               	lda rt_r
  1671  4eea c90101             	cmp #257
  1672  4eed 9003               	bcc @fs
  1673  4eef a90001             	lda #256
  1674                          @fs:
  1675  4ef2 8586               	sta gf_f
  1676                          @f:
  1677                          	; the dither for this pixel
  1678  4ef4 a50c               	lda d3
  1679  4ef6 290300             	and #3
  1680  4ef9 0a                 	asl
  1681  4efa 0a                 	asl
  1682  4efb 8580               	sta gf_k
  1683  4efd a508               	lda d2
  1684  4eff 290300             	and #3
  1685  4f02 0580               	ora gf_k
  1686  4f04 aa                 	tax
  1687  4f05 a90800             	lda #8				; no dither: round to the nearest level
  1688  4f08 8588               	sta gf_dt
  1689  4f0a a08207b73829ff00   	+LDDB D_NODITHER
  1690  4f12 d008               	bne @nd
  1691  4f14 bd6b4f             	lda gf_bayer,x
  1692  4f17 29ff00             	and #$00ff
  1693  4f1a 8588               	sta gf_dt
  1694                          @nd:
  1695                          	; each channel: start + (end - start) * f / 256, then 8 bits -> 4
  1696  4f1c 6400               	stz d0				; the pixel
  1697  4f1e 6402               	stz d0+2
  1698  4f20 a20000             	ldx #0
  1699                          @ch:
  1700  4f23 da                 	phx
  1701  4f24 8a                 	txa
  1702  4f25 0a                 	asl
  1703  4f26 697c07             	adc #D_GDR
  1704  4f29 a8                 	tay
  1705  4f2a b738               	lda [a6],y
  1706  4f2c 8560               	sta rt_x
  1707  4f2e a586               	lda gf_f
  1708  4f30 8564               	sta rt_y
  1709  4f32 203100             	jsr rt_muls16
  1710  4f35 a569               	lda rt_r+1			; (asr 8, the low word)
  1711  4f37 8580               	sta gf_k
  1712  4f39 a301               	lda 1,s
  1713  4f3b 18                 	clc
  1714  4f3c 697807             	adc #D_GC1
  1715  4f3f a8                 	tay
  1716  4f40 b738               	lda [a6],y
  1717  4f42 29ff00             	and #$00ff
  1718  4f45 18                 	clc
  1719  4f46 6580               	adc gf_k
  1720  4f48 18                 	clc
  1721  4f49 6588               	adc gf_dt			; dither
  1722  4f4b 4a                 	lsr
  1723  4f4c 4a                 	lsr
  1724  4f4d 4a                 	lsr
  1725  4f4e 4a                 	lsr
  1726  4f4f c91000             	cmp #16
  1727  4f52 9003               	bcc @cc
  1728  4f54 a90f00             	lda #15
  1729                          @cc:
  1730  4f57 8580               	sta gf_k
  1731  4f59 a500               	lda d0
  1732  4f5b 0a                 	asl
  1733  4f5c 0a                 	asl
  1734  4f5d 0a                 	asl
  1735  4f5e 0a                 	asl
  1736  4f5f 0580               	ora gf_k
  1737  4f61 8500               	sta d0
  1738  4f63 fa                 	plx
  1739  4f64 e8                 	inx
  1740  4f65 e00300             	cpx #3
  1741  4f68 d0b9               	bne @ch
  1742  4f6a 60                 	rts
  1743                          gf_bayer:
  1744  4f6b 0008020a0c040e06...	!byte 0,8,2,10, 12,4,14,6, 3,11,1,9, 15,7,13,5

; ******** Source: b816.a
    28                          	; graphics, gradients

; ******** Source: b816fn.a
     1                          ; IML BASIC 65816: module fn (see docs/basic816.md)
     2                          	!al
     3                          	!rl
     4                          
     5                          ; ---------------------------------------------------------------- DEF FN, DEF PROC
     6                          
     7                          ; an FN/PROC call's frame on the stack (bank 0, at S+1 once reserved): the parameters (laid
     8                          ; out like variables), then what the call has to put back
     9                          FN_TYPE		= FN_SIZE+0	; .w 1 FN, 2 PROC
    10                          FN_MULTI	= FN_SIZE+2	; .w a multi-line body
    11                          FN_LINE		= FN_SIZE+4	; the DEF's line
    12                          FN_SCURL	= FN_SIZE+8	; saved: D_CURLIN
    13                          FN_SSTMT	= FN_SIZE+12	; D_STMT
    14                          FN_SSP		= FN_SIZE+16	; D_STMTSP
    15                          FN_STMPB	= FN_SIZE+20	; D_TMPBASE
    16                          FN_SGCF		= FN_SIZE+24	; D_GCFLOOR
    17                          FN_SCALL	= FN_SIZE+28	; D_CALLFR
    18                          FN_SSLIF	= FN_SIZE+32	; .b D_SLIF
    19                          FN_SAVE1	= FN_SIZE+36	; D_FORVAR..D_NAME (72-127)
    20                          FN_SAVE2	= FN_SAVE1+56	; D_SWVAL..D_FORSTEP (192-239)
    21                          FN_SAVE3	= FN_SAVE2+48	; PRINT USING (1816-1859)
    22                          FN_XSIZE	= FN_SAVE3+44
    23                          K_PROC		= 5		; the kind of a PROC definition ($40 + 5)
    24                          
    25                          ; module scratch (direct page $80-$ff)
    26                          df_fp		= $80		; 4: the frame of the call being set up (bank 0)
    27                          df_src		= $84		; 4: df_xfer
    28                          df_dst		= $88		; 4
    29                          df_dir		= $8c		; 2
    30                          df_t		= $8e		; 2
    31                          df_n		= $90		; 2
    32                          
    33                          ; DEF FNname[(param, ...)] = expression            one line
    34                          ; DEF FNname[(param, ...)] ... RETURN value ... END FN
    35                          ; DEF PROCname[(param, ...)] ... END PROC
    36                          st_def:
    37  4f7b a02800b7388520c8...	+LDD32 D_CURLIN,a0
    38  4f88 a00200             	ldy #LNUM
    39  4f8b b720               	lda [a0],y
    40  4f8d c8                 	iny
    41  4f8e c8                 	iny
    42  4f8f 3720               	and [a0],y
    43  4f91 1a                 	inc				; DIRECT ($ffffffff)?
    44  4f92 d006               	bne +
    45  4f94 a918004c681c       	+ERROR E_ID
    46  4f9a 208956             +	jsr df_peek
    47  4f9d a2cc00             	ldx #TK_FN
    48  4fa0 c9cc00             	cmp #TK_FN
    49  4fa3 f00e               	beq @ok
    50  4fa5 a2c000             	ldx #TK_PROC
    51  4fa8 c9c000             	cmp #TK_PROC
    52  4fab f006               	beq @ok
    53                          @sn:
    54  4fad a900004c681c       	+ERROR E_SN
    55                          @ok:
    56  4fb3 8618               	stx d6
    57  4fb5 641a               	stz d6+2
    58  4fb7 e634d002e636       	+INC32 a5
    59  4fbd d418               	pei (d6)
    60  4fbf 20e334             	jsr getname
    61  4fc2 68                 	pla
    62  4fc3 8518               	sta d6
    63  4fc5 641a               	stz d6+2
    64  4fc7 c9c000             	cmp #TK_PROC
    65  4fca d007               	bne @k
    66  4fcc a90500             	lda #K_PROC
    67  4fcf 851c               	sta d7
    68  4fd1 641e               	stz d7+2
    69                          @k:
    70  4fd3 a51c               	lda d7
    71  4fd5 094000             	ora #$40
    72  4fd8 851c               	sta d7
    73  4fda d418               	pei (d6)
    74  4fdc 20c035             	jsr findvar
    75  4fdf a5200522           	+TST32 a0
    76  4fe3 f005               	beq @new
    77  4fe5 206e36             	jsr vardata
    78  4fe8 800d               	bra @set
    79                          @new:
    80  4fea a908008518a90000...	+LDI32 8,d6
    81  4ff4 20ab36             	jsr newvar
    82                          @set:
    83  4ff7 68                 	pla
    84  4ff8 8518               	sta d6
    85  4ffa 641a               	stz d6+2
    86  4ffc a534               	lda a5				; the parameters, then = expression or the body
    87  4ffe 8724               	sta [a1]
    88  5000 a00200             	ldy #2
    89  5003 a536               	lda a5+2
    90  5005 9724               	sta [a1],y
    91  5007 a02800             	ldy #D_CURLIN
    92  500a b738               	lda [a6],y
    93  500c aa                 	tax
    94  500d c8                 	iny
    95  500e c8                 	iny
    96  500f b738               	lda [a6],y
    97  5011 a00600             	ldy #6
    98  5014 9724               	sta [a1],y
    99  5016 88                 	dey
   100  5017 88                 	dey
   101  5018 8a                 	txa
   102  5019 9724               	sta [a1],y
   103                          	; past the parameters
   104  501b 208956             	jsr df_peek
   105  501e c92800             	cmp #'('
   106  5021 d014               	bne @np
   107                          @pp:
   108  5023 a73429ff00         	+GETC a5
   109  5028 aa                 	tax
   110  5029 e634d002e636       	+INC32 a5
   111  502f 8a                 	txa
   112  5030 f028               	beq @sn1
   113  5032 c92900             	cmp #')'
   114  5035 d0ec               	bne @pp
   115                          @np:
   116  5037 208956             	jsr df_peek
   117  503a c93d00             	cmp #'='
   118  503d d021               	bne @multi
   119  503f a518               	lda d6
   120  5041 c9c000             	cmp #TK_PROC
   121  5044 f014               	beq @sn1
   122  5046 a5348520a5368522   	+MOV32 a5,a0			; one line: nothing to run here
   123  504e 20fe0f             	jsr skipstmt
   124  5051 a5208534a5228536   	+MOV32 a0,a5
   125  5059 60                 	rts
   126                          @sn1:
   127  505a a900004c681c       	+ERROR E_SN
   128                          @multi:
   129                          	; running into a multi-line definition: go past its END FN / END PROC
   130  5060 a5348520a5368522   	+MOV32 a5,a0
   131  5068 a02800b7388524c8...	+LDD32 D_CURLIN,a1
   132  5075 64146416           	+CLR32 d5			; block IF depth
   133  5079 20fe0f             	jsr skipstmt
   134                          @l:
   135  507c 205010             	jsr nextstmt
   136  507f a500               	lda d0
   137  5081 3077               	bmi @df
   138  5083 209256             	jsr df_pk0
   139  5086 c98a00             	cmp #TK_IF
   140  5089 f04a               	beq @if
   141  508b c9a300             	cmp #TK_ENDIF
   142  508e f057               	beq @endif
   143  5090 c98000             	cmp #TK_END
   144  5093 d060               	bne @n
   145  5095 a5140516           	+TST32 d5
   146  5099 d05a               	bne @n
   147  509b a00100             	ldy #1
   148                          @e:
   149  509e b720               	lda [a0],y
   150  50a0 29ff00             	and #$00ff
   151  50a3 c8                 	iny
   152  50a4 c92000             	cmp #' '
   153  50a7 f0f5               	beq @e
   154  50a9 c518               	cmp d6
   155  50ab d048               	bne @n
   156  50ad 98                 	tya				; found: carry on after it
   157  50ae 18                 	clc
   158  50af 6520               	adc a0
   159  50b1 8534               	sta a5
   160  50b3 a522               	lda a0+2
   161  50b5 690000             	adc #0
   162  50b8 8536               	sta a5+2
   163  50ba a02800a5249738c8...	+STD32 a1,D_CURLIN
   164  50c7 a05800e220a90097...	+CLRDB D_SLIF
   165  50d2 4cdc1a             	jmp after_stmt
   166                          @if:
   167  50d5 203228             	jsr isblockif
   168  50d8 a500               	lda d0
   169  50da d006               	bne @ie
   170  50dc e614d002e616       	+INC32 d5
   171                          @ie:
   172  50e2 204010             	jsr skipeol
   173  50e5 8095               	bra @l
   174                          @endif:
   175  50e7 a5140516           	+TST32 d5
   176  50eb f008               	beq @n
   177  50ed a514d002c616c614   	+DEC32 d5
   178                          @n:
   179  50f5 20fe0f             	jsr skipstmt
   180  50f8 8082               	bra @l
   181                          @df:
   182  50fa a91b004c681c       	+ERROR E_DF
   183                          
   184                          ; the definition of FN/PROC D_NAME of kind D7 ($40 set) -> A1 = its data (pointer to the
   185                          ; parameters, line). If it hasn't been DEFined yet, it's looked for in the program
   186                          udef:
   187  5100 20c035             	jsr findvar
   188  5103 a5200522           	+TST32 a0
   189  5107 f003               	beq +
   190  5109 4c6e36             	jmp vardata
   191  510c d41ad418           +	+PUSH32 d6
   192  5110 d41ed41c           	+PUSH32 d7
   193  5114 a9cc00             	lda #TK_FN
   194  5117 a61c               	ldx d7
   195  5119 e04500             	cpx #$40+K_PROC
   196  511c d003               	bne +
   197  511e a9c000             	lda #TK_PROC
   198  5121 8518               +	sta d6
   199  5123 641a               	stz d6+2
   200  5125 18a5386900408524...	+LEAD D_SIZE,a1
   201                          @l:
   202  5134 a724               	lda [a1]
   203  5136 d012               	bne +
   204  5138 68851c68851e       	+POP32 d7
   205  513e 68851868851a       	+POP32 d6
   206  5144 a915004c681c       	+ERROR E_UF
   207  514a 18                 +	clc
   208  514b a524               	lda a1
   209  514d 690600             	adc #LH
   210  5150 8520               	sta a0
   211  5152 a526               	lda a1+2
   212  5154 690000             	adc #0
   213  5157 8522               	sta a0+2
   214  5159 209256             	jsr df_pk0
   215  515c c9b800             	cmp #TK_DEF
   216  515f d018               	bne @nx
   217  5161 e620d002e622       	+INC32 a0
   218  5167 209256             	jsr df_pk0
   219  516a c518               	cmp d6
   220  516c d00b               	bne @nx
   221  516e e620d002e622       	+INC32 a0
   222  5174 209256             	jsr df_pk0
   223  5177 800e               	bra @nm
   224                          @nx:
   225  5179 a724               	lda [a1]
   226  517b 18                 	clc
   227  517c 6524               	adc a1
   228  517e 8524               	sta a1
   229  5180 9002               	bcc +
   230  5182 e626               	inc a1+2
   231  5184 4c3451             +	jmp @l
   232                          @nm:
   233                          	; the same name? (a3 = a0 - D_NAME, so [a3],y and [a6],y go side by side)
   234  5187 38                 	sec
   235  5188 a520               	lda a0
   236  518a e96000             	sbc #D_NAME
   237  518d 852c               	sta a3
   238  518f a522               	lda a0+2
   239  5191 e90000             	sbc #0
   240  5194 852e               	sta a3+2
   241  5196 a05e00b738         	+LDD D_NAMELEN
   242  519b 18                 	clc
   243  519c 696000             	adc #D_NAME
   244  519f 858e               	sta df_t
   245  51a1 a06000             	ldy #D_NAME
   246                          @c:
   247  51a4 b72c               	lda [a3],y
   248  51a6 5738               	eor [a6],y
   249  51a8 29ff00             	and #$00ff
   250  51ab d0cc               	bne @nx
   251  51ad c8                 	iny
   252  51ae c48e               	cpy df_t
   253  51b0 d0f2               	bne @c
   254  51b2 98                 	tya
   255  51b3 18                 	clc
   256  51b4 652c               	adc a3
   257  51b6 8520               	sta a0
   258  51b8 a52e               	lda a3+2
   259  51ba 690000             	adc #0
   260  51bd 8522               	sta a0+2
   261  51bf a72029ff00         	+GETC a0			; the name has to end here
   262  51c4 8500               	sta d0
   263  51c6 20b90f             	jsr isalpha
   264  51c9 90ae               	bcc @nx
   265  51cb a72029ff00         	+GETC a0
   266  51d0 8500               	sta d0
   267  51d2 20d30f             	jsr isdigit
   268  51d5 90a2               	bcc @nx
   269                          	; and have the same type
   270  51d7 a72029ff00         	+GETC a0
   271  51dc a20400             	ldx #K_STR
   272  51df c92400             	cmp #'$'
   273  51e2 f015               	beq @s3
   274  51e4 a20100             	ldx #K_INT
   275  51e7 c92500             	cmp #'%'
   276  51ea f00d               	beq @s3
   277  51ec a20200             	ldx #K_LONG
   278  51ef c92600             	cmp #'&'
   279  51f2 f005               	beq @s3
   280  51f4 a20300             	ldx #K_FLT
   281  51f7 8006               	bra @s4
   282                          @s3:
   283  51f9 e620d002e622       	+INC32 a0			; past the suffix
   284                          @s4:
   285  51ff a518               	lda d6
   286  5201 c9c000             	cmp #TK_PROC
   287  5204 d008               	bne @s5
   288  5206 e00300             	cpx #K_FLT			; a PROC name has no suffix
   289  5209 d00b               	bne @nx2
   290  520b a20500             	ldx #K_PROC
   291                          @s5:
   292  520e 8a                 	txa
   293  520f 094000             	ora #$40
   294  5212 c51c               	cmp d7
   295  5214 f003               	beq +
   296                          @nx2:
   297  5216 4c7951             	jmp @nx
   298                          +	; found: remember it
   299  5219 d422d420           	+PUSH32 a0
   300  521d d426d424           	+PUSH32 a1
   301  5221 a908008518a90000...	+LDI32 8,d6
   302  522b 20ab36             	jsr newvar
   303  522e 68852868852a       	+POP32 a2
   304  5234 688520688522       	+POP32 a0
   305  523a a520               	lda a0
   306  523c 8724               	sta [a1]
   307  523e a00200             	ldy #2
   308  5241 a522               	lda a0+2
   309  5243 9724               	sta [a1],y
   310  5245 c8                 	iny
   311  5246 c8                 	iny
   312  5247 a528               	lda a2
   313  5249 9724               	sta [a1],y
   314  524b c8                 	iny
   315  524c c8                 	iny
   316  524d a52a               	lda a2+2
   317  524f 9724               	sta [a1],y
   318  5251 68851c68851e       	+POP32 d7
   319  5257 68851868851a       	+POP32 d6
   320  525d 60                 	rts
   321                          
   322                          ; FNname[(arg, ...)]: a user function
   323                          fn_user:
   324  525e 20e334             	jsr getname
   325  5261 a51c               	lda d7
   326  5263 094000             	ora #$40
   327  5266 851c               	sta d7
   328  5268 a90100             	lda #1
   329  526b 801a               	bra df_uc
   330                          
   331                          ; PROCname[(arg, ...)]: run a procedure
   332                          st_proc:
   333  526d 20e334             	jsr getname
   334  5270 a51c               	lda d7
   335  5272 c90300             	cmp #K_FLT			; no suffix
   336  5275 f006               	beq +
   337  5277 a900004c681c       	+ERROR E_SN
   338  527d a94500             +	lda #$40+K_PROC
   339  5280 851c               	sta d7
   340  5282 641e               	stz d7+2
   341  5284 a90200             	lda #2
   342                          df_uc:
   343  5287 8514               	sta d5
   344  5289 6416               	stz d5+2
   345                          	; fall into ucall
   346                          
   347                          ; call FN/PROC D_NAME (kind D7, $40 set; D5 = 1 FN, 2 PROC), A5 at its arguments
   348                          ucall:
   349  528b d414               	pei (d5)
   350  528d 200051             	jsr udef			; -> A1
   351  5290 68                 	pla
   352  5291 8514               	sta d5
   353  5293 3b                 	tsc				; the frame
   354  5294 38                 	sec
   355  5295 e98802             	sbc #FN_XSIZE
   356  5298 1b                 	tcs
   357  5299 20c055             	jsr df_setfp
   358  529c a0d001             	ldy #FN_TYPE
   359  529f a514               	lda d5
   360  52a1 9780               	sta [df_fp],y
   361  52a3 a00400             	ldy #FN_CNT
   362  52a6 a90000             	lda #0
   363  52a9 9780               	sta [df_fp],y
   364  52ab a51c               	lda d7
   365  52ad 293f00             	and #$3f
   366  52b0 a00600             	ldy #FN_KIND
   367  52b3 9780               	sta [df_fp],y
   368  52b5 a23400             	ldx #a5
   369  52b8 a00800             	ldy #FN_CALLER
   370  52bb 20ea55             	jsr df_putl
   371  52be a00400             	ldy #4
   372  52c1 b724               	lda [a1],y
   373  52c3 8540               	sta t0
   374  52c5 c8                 	iny
   375  52c6 c8                 	iny
   376  52c7 b724               	lda [a1],y
   377  52c9 8542               	sta t0+2
   378  52cb a24000             	ldx #t0
   379  52ce a0d401             	ldy #FN_LINE
   380  52d1 20ea55             	jsr df_putl
   381  52d4 a724               	lda [a1]			; the definition
   382  52d6 8534               	sta a5
   383  52d8 a00200             	ldy #2
   384  52db b724               	lda [a1],y
   385  52dd 8536               	sta a5+2
   386                          	; the parameter names
   387  52df 208956             	jsr df_peek
   388  52e2 c92800             	cmp #'('
   389  52e5 d064               	bne @np
   390  52e7 e634d002e636       	+INC32 a5
   391                          @pl:
   392  52ed 20ce55             	jsr df_cnt
   393  52f0 c90800             	cmp #FN_MAX
   394  52f3 b078               	bcs @sn
   395  52f5 20e334             	jsr getname
   396  52f8 20c055             	jsr df_setfp
   397  52fb 20ce55             	jsr df_cnt
   398  52fe 20d455             	jsr df_ent			; A0 = the entry
   399  5301 a05e00b738         	+LDD D_NAMELEN
   400  5306 eb                 	xba				; kind.b, namelen.b
   401  5307 051c               	ora d7
   402  5309 a00400             	ldy #4
   403  530c 9720               	sta [a0],y
   404  530e a05e00b738         	+LDD D_NAMELEN			; the name (padded to even: the pad is before the data)
   405  5313 18                 	clc
   406  5314 696000             	adc #D_NAME
   407  5317 858e               	sta df_t
   408  5319 18                 	clc
   409  531a a520               	lda a0
   410  531c 69a6ff             	adc #6-D_NAME
   411  531f 852c               	sta a3
   412  5321 642e               	stz a3+2
   413  5323 a06000             	ldy #D_NAME
   414  5326 b738               -	lda [a6],y
   415  5328 972c               	sta [a3],y
   416  532a c8                 	iny
   417  532b c8                 	iny
   418  532c c48e               	cpy df_t
   419  532e 90f6               	bcc -
   420  5330 20ce55             	jsr df_cnt
   421  5333 1a                 	inc
   422  5334 9780               	sta [df_fp],y
   423  5336 208956             	jsr df_peek
   424  5339 aa                 	tax
   425  533a e634d002e636       	+INC32 a5
   426  5340 8a                 	txa
   427  5341 c92c00             	cmp #','
   428  5344 f0a7               	beq @pl
   429  5346 c92900             	cmp #')'
   430  5349 d022               	bne @sn
   431                          @np:
   432  534b a0d201             	ldy #FN_MULTI
   433  534e a90000             	lda #0
   434  5351 9780               	sta [df_fp],y
   435  5353 208956             	jsr df_peek
   436  5356 c93d00             	cmp #'='
   437  5359 d01e               	bne @mul
   438  535b a0d001             	ldy #FN_TYPE
   439  535e b780               	lda [df_fp],y
   440  5360 c90200             	cmp #2
   441  5363 f008               	beq @sn
   442  5365 e634d002e636       	+INC32 a5
   443  536b 8014               	bra @ex
   444                          @sn:
   445  536d a900004c681c       	+ERROR E_SN
   446                          @tm:
   447  5373 a903004c681c       	+ERROR E_TM
   448                          @mul:
   449  5379 a90100             	lda #1				; the body starts after the DEF statement
   450  537c a0d201             	ldy #FN_MULTI
   451  537f 9780               	sta [df_fp],y
   452                          @ex:
   453  5381 a23400             	ldx #a5
   454  5384 a00c00             	ldy #FN_EXPR
   455  5387 20ea55             	jsr df_putl
   456                          	; the arguments, worked out where the function is used
   457  538a a23400             	ldx #a5
   458  538d a00800             	ldy #FN_CALLER
   459  5390 20f555             	jsr df_getl
   460  5393 20ce55             	jsr df_cnt
   461  5396 d003               	bne +
   462  5398 4c2054             	jmp @go
   463  539b a928008500209e0f   +	+EXPECT '('
   464  53a3 a90000             	lda #0
   465                          @al:
   466  53a6 48                 	pha				; the argument's number
   467  53a7 20683b             	jsr eval
   468  53aa 20bb55             	jsr df_setfp2
   469  53ad a301               	lda 1,s
   470  53af 20d455             	jsr df_ent			; A0 = the parameter
   471  53b2 a00400             	ldy #4
   472  53b5 b720               	lda [a0],y
   473  53b7 29ff00             	and #$00ff
   474  53ba 851c               	sta d7
   475  53bc 641e               	stz d7+2
   476  53be 206e36             	jsr vardata			; A1 = the parameter's data
   477  53c1 a90000             	lda #0				; (a fresh parameter: nothing to free)
   478  53c4 a00600             	ldy #6
   479  53c7 9724               -	sta [a1],y
   480  53c9 88                 	dey
   481  53ca 88                 	dey
   482  53cb 10fa               	bpl -
   483  53cd a51c               	lda d7
   484  53cf c90400             	cmp #K_STR
   485  53d2 d029               	bne @an
   486  53d4 a08000b738         	+LDD D_VA
   487  53d9 c90300             	cmp #T_STR
   488  53dc d095               	bne @tm
   489  53de 38                 	sec				; strings are passed as they are
   490  53df a524               	lda a1
   491  53e1 e98400             	sbc #D_VA+4
   492  53e4 852c               	sta a3
   493  53e6 a526               	lda a1+2
   494  53e8 e90000             	sbc #0
   495  53eb 852e               	sta a3+2
   496  53ed a08400             	ldy #D_VA+4
   497  53f0 b738               -	lda [a6],y
   498  53f2 972c               	sta [a3],y
   499  53f4 c8                 	iny
   500  53f5 c8                 	iny
   501  53f6 c08c00             	cpy #D_VA+12
   502  53f9 d0f5               	bne -
   503  53fb 8003               	bra @ad
   504                          @an:
   505  53fd 206b3a             	jsr assign
   506                          @ad:
   507  5400 20bb55             	jsr df_setfp2
   508  5403 68                 	pla
   509  5404 1a                 	inc
   510  5405 a00400             	ldy #FN_CNT
   511  5408 d780               	cmp [df_fp],y
   512  540a f00c               	beq @ae
   513  540c 48                 	pha
   514  540d a92c008500209e0f   	+EXPECT ','
   515  5415 68                 	pla
   516  5416 808e               	bra @al
   517                          @ae:
   518  5418 a929008500209e0f   	+EXPECT ')'
   519                          @go:
   520  5420 20c055             	jsr df_setfp
   521  5423 a01407b7388540c8...	+LDD32 D_FNFRAME,t0
   522  5430 a24000             	ldx #t0
   523  5433 a00000             	ldy #FN_PREV
   524  5436 20ea55             	jsr df_putl
   525  5439 a01407a5809738c8...	+STD32 df_fp,D_FNFRAME
   526  5446 a23400             	ldx #a5
   527  5449 a00800             	ldy #FN_CALLER
   528  544c 20ea55             	jsr df_putl
   529  544f a0d201             	ldy #FN_MULTI
   530  5452 b780               	lda [df_fp],y
   531  5454 d01c               	bne @body
   532                          	; one line: the expression
   533  5456 a23400             	ldx #a5
   534  5459 a00c00             	ldy #FN_EXPR
   535  545c 20f555             	jsr df_getl
   536  545f 20683b             	jsr eval
   537  5462 208956             	jsr df_peek			; the definition has to end there
   538  5465 f008               	beq +
   539  5467 c93a00             	cmp #':'
   540  546a f003               	beq +
   541  546c 82fefe             	brl @sn
   542  546f 82a700             +	brl @end
   543                          @body:
   544                          	; run the body like a program, until RETURN value or END PROC
   545  5472 a90000             	lda #0
   546  5475 203a56             	jsr df_xfer			; save the caller's state
   547  5478 20bd25             	jsr pushframe
   548  547b a90500             	lda #F_CALL
   549  547e a00000             	ldy #FR_TYPE
   550  5481 9720               	sta [a0],y
   551  5483 20c055             	jsr df_setfp
   552  5486 a06007a5809738c8...	+STD32 df_fp,D_CALLFR
   553  5493 a22000             	ldx #D_TMPPTR			; the caller's temporaries stay put
   554  5496 a05807             	ldy #D_TMPBASE
   555  5499 200056             	jsr df_dd
   556  549c a21c00             	ldx #D_STRTOP			; and so do the strings it can see
   557  549f a05c07             	ldy #D_GCFLOOR
   558  54a2 200056             	jsr df_dd
   559  54a5 a24000             	ldx #t0
   560  54a8 a0d401             	ldy #FN_LINE
   561  54ab 20f555             	jsr df_getl
   562  54ae a02800a5409738c8...	+STD32 t0,D_CURLIN
   563  54bb a23400             	ldx #a5
   564  54be a00c00             	ldy #FN_EXPR
   565  54c1 20f555             	jsr df_getl
   566  54c4 a05800e220a90097...	+CLRDB D_SLIF
   567  54cf 20ab55             	jsr @run			; comes back at RETURN value / END PROC
   568  54d2 20c055             	jsr df_setfp
   569  54d5 a90100             	lda #1
   570  54d8 203a56             	jsr df_xfer			; and put it back
   571                          	; string parameters given new values in the body own heap blocks: let them go
   572  54db a00400             	ldy #FN_CNT
   573  54de b780               	lda [df_fp],y
   574  54e0 850c               	sta d3
   575  54e2 18                 	clc
   576  54e3 a580               	lda df_fp
   577  54e5 691000             	adc #FN_ENT
   578  54e8 8520               	sta a0
   579  54ea 6422               	stz a0+2
   580                          @fp:
   581  54ec c60c               	dec d3
   582  54ee 3029               	bmi @end
   583  54f0 a00400             	ldy #4
   584  54f3 b720               	lda [a0],y
   585  54f5 29ff00             	and #$00ff
   586  54f8 c90400             	cmp #K_STR
   587  54fb d012               	bne @fx
   588  54fd d40c               	pei (d3)
   589  54ff d420               	pei (a0)
   590  5501 206e36             	jsr vardata
   591  5504 20597d             	jsr freestr
   592  5507 68                 	pla
   593  5508 8520               	sta a0
   594  550a 6422               	stz a0+2
   595  550c 68                 	pla
   596  550d 850c               	sta d3
   597                          @fx:
   598  550f 18                 	clc
   599  5510 a520               	lda a0
   600  5512 693800             	adc #FN_ESIZE
   601  5515 8520               	sta a0
   602  5517 80d3               	bra @fp
   603                          @end:
   604  5519 20c055             	jsr df_setfp
   605  551c a24000             	ldx #t0
   606  551f a00000             	ldy #FN_PREV
   607  5522 20f555             	jsr df_getl
   608  5525 a01407a5409738c8...	+STD32 t0,D_FNFRAME
   609  5532 a23400             	ldx #a5
   610  5535 a00800             	ldy #FN_CALLER
   611  5538 20f555             	jsr df_getl
   612  553b a00600             	ldy #FN_KIND
   613  553e b780               	lda [df_fp],y
   614  5540 851c               	sta d7
   615  5542 641e               	stz d7+2
   616  5544 a0d001             	ldy #FN_TYPE
   617  5547 b780               	lda [df_fp],y
   618  5549 8514               	sta d5
   619  554b 6416               	stz d5+2
   620  554d 3b                 	tsc				; drop the frame
   621  554e 18                 	clc
   622  554f 698802             	adc #FN_XSIZE
   623  5552 1b                 	tcs
   624  5553 a514               	lda d5
   625  5555 c90200             	cmp #2
   626  5558 f04a               	beq @rts			; a PROC gives nothing back
   627                          	; the result as the function's type
   628  555a a08000b738         	+LDD D_VA
   629  555f a61c               	ldx d7
   630  5561 e00400             	cpx #K_STR
   631  5564 d006               	bne @rn
   632  5566 c90300             	cmp #T_STR
   633  5569 d03a               	bne @tm2
   634  556b 60                 	rts
   635                          @rn:
   636  556c c90300             	cmp #T_STR
   637  556f f034               	beq @tm2
   638  5571 18a5386980008520...	+LEAD D_VA,a0
   639  5580 a51c               	lda d7
   640  5582 c90300             	cmp #K_FLT
   641  5585 d003               	bne +
   642  5587 4caa74             	jmp toflt
   643  558a d41c               +	pei (d7)
   644  558c 205274             	jsr toint
   645  558f 68                 	pla
   646  5590 c90100             	cmp #K_INT
   647  5593 d00f               	bne @rts
   648  5595 a90000             	lda #0				; 32 bits
   649  5598 a606               	ldx d1+2
   650  559a 1001               	bpl +
   651  559c 3a                 	dec
   652  559d 8500               +	sta d0
   653  559f 8502               	sta d0+2
   654  55a1 4c1f80             	jmp setint
   655                          @rts:
   656  55a4 60                 	rts
   657                          @tm2:
   658  55a5 a903004c681c       	+ERROR E_TM
   659                          @run:
   660  55ab 3b                 	tsc				; each statement in the body starts from here
   661  55ac a05407             	ldy #D_STMTSP
   662  55af 9738               	sta [a6],y
   663  55b1 c8                 	iny
   664  55b2 c8                 	iny
   665  55b3 a90000             	lda #0
   666  55b6 9738               	sta [a6],y
   667  55b8 4cd419             	jmp newstmt
   668                          
   669                          ; df_fp = the frame of the call being set up: called from ucall with nothing else on the
   670                          ; stack (df_setfp), or with one word on it (df_setfp2)
   671                          df_setfp2:
   672  55bb a90500             	lda #5
   673  55be 8003               	bra +
   674                          df_setfp:
   675  55c0 a90300             	lda #3
   676  55c3 8580               +	sta df_fp
   677  55c5 3b                 	tsc
   678  55c6 18                 	clc
   679  55c7 6580               	adc df_fp
   680  55c9 8580               	sta df_fp
   681  55cb 6482               	stz df_fp+2
   682  55cd 60                 	rts
   683                          
   684                          ; A = FN_CNT of the frame at df_fp (Z set if 0; Y = FN_CNT)
   685                          df_cnt:
   686  55ce a00400             	ldy #FN_CNT
   687  55d1 b780               	lda [df_fp],y
   688  55d3 60                 	rts
   689                          
   690                          ; A = a parameter's number -> A0 = its entry in the frame at df_fp
   691                          df_ent:
   692  55d4 0a                 	asl
   693  55d5 0a                 	asl
   694  55d6 0a                 	asl
   695  55d7 858e               	sta df_t			; * 8
   696  55d9 0a                 	asl
   697  55da 0a                 	asl
   698  55db 0a                 	asl				; * 64
   699  55dc 38                 	sec
   700  55dd e58e               	sbc df_t			; * 56
   701  55df 18                 	clc
   702  55e0 691000             	adc #FN_ENT
   703  55e3 6580               	adc df_fp
   704  55e5 8520               	sta a0
   705  55e7 6422               	stz a0+2
   706  55e9 60                 	rts
   707                          
   708                          ; the long at frame offset Y = the direct page long at X / the other way round
   709                          df_putl:
   710  55ea b500               	lda 0,x
   711  55ec 9780               	sta [df_fp],y
   712  55ee c8                 	iny
   713  55ef c8                 	iny
   714  55f0 b502               	lda 2,x
   715  55f2 9780               	sta [df_fp],y
   716  55f4 60                 	rts
   717                          df_getl:
   718  55f5 b780               	lda [df_fp],y
   719  55f7 9500               	sta 0,x
   720  55f9 c8                 	iny
   721  55fa c8                 	iny
   722  55fb b780               	lda [df_fp],y
   723  55fd 9502               	sta 2,x
   724  55ff 60                 	rts
   725                          
   726                          ; the long at D_x(A6) (X = x) to D_y(A6) (Y = y)
   727                          df_dd:
   728  5600 848e               	sty df_t
   729  5602 9b                 	txy
   730  5603 b738               	lda [a6],y
   731  5605 aa                 	tax
   732  5606 c8                 	iny
   733  5607 c8                 	iny
   734  5608 b738               	lda [a6],y
   735  560a a48e               	ldy df_t
   736  560c c8                 	iny
   737  560d c8                 	iny
   738  560e 9738               	sta [a6],y
   739  5610 88                 	dey
   740  5611 88                 	dey
   741  5612 8a                 	txa
   742  5613 9738               	sta [a6],y
   743  5615 60                 	rts
   744                          
   745                          ; what a multi-line call saves: D_xxx offset, frame offset, bytes
   746                          df_xtab:
   747  5616 2800d8010800       	!word D_CURLIN, FN_SCURL, 8	; D_CURLIN, D_STMT
   748  561c 5407e0011000       	!word D_STMTSP, FN_SSP, 16	; D_STMTSP, D_TMPBASE, D_GCFLOOR, D_CALLFR
   749  5622 5800f0010100       	!word D_SLIF, FN_SSLIF, 1
   750  5628 4800f4013800       	!word 72, FN_SAVE1, 56
   751  562e c0002c023000       	!word D_SWVAL, FN_SAVE2, 48
   752  5634 18075c022c00       	!word D_UFMT, FN_SAVE3, 44
   753                          df_xend:
   754                          
   755                          ; A = 0: copy the caller's state (df_xtab) into the frame at df_fp; A <> 0: put it back
   756                          df_xfer:
   757  563a 858c               	sta df_dir
   758  563c a20000             	ldx #0
   759                          @e:
   760  563f 18                 	clc
   761  5640 a538               	lda a6
   762  5642 7d1656             	adc df_xtab,x
   763  5645 8584               	sta df_src
   764  5647 a53a               	lda a6+2
   765  5649 690000             	adc #0
   766  564c 8586               	sta df_src+2
   767  564e 18                 	clc
   768  564f a580               	lda df_fp
   769  5651 7d1856             	adc df_xtab+2,x
   770  5654 8588               	sta df_dst
   771  5656 648a               	stz df_dst+2
   772  5658 a58c               	lda df_dir
   773  565a f010               	beq @c
   774  565c a584               	lda df_src			; the other way round
   775  565e a488               	ldy df_dst
   776  5660 8588               	sta df_dst
   777  5662 8484               	sty df_src
   778  5664 a586               	lda df_src+2
   779  5666 a48a               	ldy df_dst+2
   780  5668 858a               	sta df_dst+2
   781  566a 8486               	sty df_src+2
   782                          @c:
   783  566c bc1a56             	ldy df_xtab+4,x
   784  566f e220               	+A8
   785  5671 88                 -	dey
   786  5672 b784               	lda [df_src],y
   787  5674 9788               	sta [df_dst],y
   788  5676 c00000             	cpy #0
   789  5679 d0f6               	bne -
   790  567b c220               	+A16
   791  567d 8a                 	txa
   792  567e 18                 	clc
   793  567f 690600             	adc #6
   794  5682 aa                 	tax
   795  5683 e02400             	cpx #df_xend-df_xtab
   796  5686 d0b7               	bne @e
   797  5688 60                 	rts
   798                          
   799                          ; peek, with A = the character (high byte 0, Z set if it's 0)
   800                          df_peek:
   801  5689 208d0f             	jsr peek
   802  568c a500               	lda d0
   803  568e 29ff00             	and #$00ff
   804  5691 60                 	rts
   805                          
   806                          ; peeka0, the same way
   807                          df_pk0:
   808  5692 208d10             	jsr peeka0
   809  5695 a500               	lda d0
   810  5697 29ff00             	and #$00ff
   811  569a 60                 	rts
   812                          
   813                          ; ---------------------------------------------------------------- SWAP, MID$ =
   814                          
   815                          ; SWAP var, var (the same type)
   816                          st_swap:
   817  569b 20d038             	jsr target
   818  569e d426d424           	+PUSH32 a1
   819  56a2 d41c               	pei (d7)
   820  56a4 a92c008500209e0f   	+EXPECT ','
   821  56ac 20d038             	jsr target
   822  56af 68                 	pla
   823  56b0 8518               	sta d6
   824  56b2 68852868852a       	+POP32 a2
   825  56b8 a518               	lda d6
   826  56ba c51c               	cmp d7
   827  56bc d07c               	bne @tm
   828  56be a61c               	ldx d7
   829  56c0 bd8e36             	lda ksize,x
   830  56c3 29ff00             	and #$00ff
   831  56c6 aa                 	tax
   832  56c7 a00000             	ldy #0
   833                          @s:
   834  56ca b724               	lda [a1],y
   835  56cc 48                 	pha
   836  56cd b728               	lda [a2],y
   837  56cf 9724               	sta [a1],y
   838  56d1 68                 	pla
   839  56d2 9728               	sta [a2],y
   840  56d4 c8                 	iny
   841  56d5 c8                 	iny
   842  56d6 ca                 	dex
   843  56d7 ca                 	dex
   844  56d8 d0f0               	bne @s
   845  56da a51c               	lda d7
   846  56dc c90400             	cmp #K_STR
   847  56df d058               	bne @r
   848                          	; the heap blocks know who owns them
   849  56e1 a5248520a5268522   	+MOV32 a1,a0
   850  56e9 a528852ca52a852e   	+MOV32 a2,a3
   851  56f1 200457             	jsr @own
   852  56f4 a5288520a52a8522   	+MOV32 a2,a0
   853  56fc a524852ca526852e   	+MOV32 a1,a3
   854                          @own:					; A0 now holds what A3 had
   855  5704 a720               	lda [a0]
   856  5706 8530               	sta a4
   857  5708 a00200             	ldy #2
   858  570b b720               	lda [a0],y
   859  570d 8532               	sta a4+2
   860  570f 0530               	ora a4
   861  5711 f026               	beq @r
   862  5713 38a530e908008530...	+SUBI32 8,a4
   863  5722 a730               	lda [a4]
   864  5724 c52c               	cmp a3
   865  5726 d011               	bne @r
   866  5728 a00200             	ldy #2
   867  572b b730               	lda [a4],y
   868  572d c52e               	cmp a3+2
   869  572f d008               	bne @r
   870  5731 a520               	lda a0
   871  5733 8730               	sta [a4]
   872  5735 a522               	lda a0+2
   873  5737 9730               	sta [a4],y
   874                          @r:
   875  5739 60                 	rts
   876                          @tm:
   877  573a a903004c681c       	+ERROR E_TM
   878                          
   879                          ; evalint, which has to fit in 32 bits (D0 = 0) -> D1
   880                          df_eint:
   881  5740 20887f             	jsr evalint
   882  5743 a5000502           	+TST32 d0
   883  5747 d001               	bne df_fc
   884  5749 60                 	rts
   885                          df_fc:
   886  574a a906004c681c       	+ERROR E_FC
   887                          
   888                          ; MID$(var$, start [, n]) = string: replace characters (the length doesn't change)
   889                          st_midset:
   890  5750 a928008500209e0f   	+EXPECT '('
   891  5758 20d038             	jsr target
   892  575b a51c               	lda d7
   893  575d c90400             	cmp #K_STR
   894  5760 f006               	beq +
   895  5762 a903004c681c       	+ERROR E_TM
   896  5768 d426d424           +	+PUSH32 a1
   897  576c a92c008500209e0f   	+EXPECT ','
   898  5774 204057             	jsr df_eint
   899  5777 a5040506           	+TST32 d1
   900  577b f0cd               	beq df_fc
   901  577d d406d404           	+PUSH32 d1
   902  5781 a9ffff8504a90000...	+LDI32 65535,d1
   903  578b 208956             	jsr df_peek
   904  578e c92c00             	cmp #','
   905  5791 d009               	bne @nn
   906  5793 e634d002e636       	+INC32 a5
   907  5799 204057             	jsr df_eint
   908                          @nn:
   909  579c d406d404           	+PUSH32 d1
   910  57a0 a929008500209e0f   	+EXPECT ')'
   911  57a8 a93d008500209e0f   	+EXPECT '='
   912  57b0 20777f             	jsr evalstr
   913  57b3 68850868850a       	+POP32 d2			; n
   914  57b9 688504688506       	+POP32 d1			; start
   915  57bf 688524688526       	+POP32 a1			; the variable
   916  57c5 a00400             	ldy #4				; its length
   917  57c8 b724               	lda [a1],y
   918  57ca 850c               	sta d3
   919  57cc c8                 	iny
   920  57cd c8                 	iny
   921  57ce b724               	lda [a1],y
   922  57d0 850e               	sta d3+2
   923  57d2 a50ec506d004a50c...	+CMP32 d1,d3
   924  57dc b003               	bcs +
   925  57de 4c4a57             	jmp df_fc
   926  57e1 38a50ce504850ca5...+	+SUB32 d1,d3
   927  57ee e60cd002e60e       	+INC32 d3			; room from start to the end
   928  57f4 a08800b7388500c8...	+LDD32 D_VA+8,d0
   929  5801 a502c50ad004a500...	+CMP32 d2,d0
   930  580b 9008               	bcc +
   931  580d a5088500a50a8502   	+MOV32 d2,d0
   932  5815 a502c50ed004a500...+	+CMP32 d3,d0
   933  581f 9008               	bcc +
   934  5821 a50c8500a50e8502   	+MOV32 d3,d0
   935  5829 a724               +	lda [a1]
   936  582b 18                 	clc
   937  582c 6504               	adc d1
   938  582e aa                 	tax
   939  582f a00200             	ldy #2
   940  5832 b724               	lda [a1],y
   941  5834 6506               	adc d1+2
   942  5836 8526               	sta a1+2
   943  5838 8624               	stx a1
   944  583a a524d002c626c624   	+DEC32 a1
   945  5842 a08400b7388520c8...	+LDD32 D_VA+4,a0
   946  584f 4c5258             	jmp movebytes
   947                          
   948                          ; copy D0 bytes from A0 to A1, the right way round if they overlap
   949                          movebytes:
   950  5852 a5000502           	+TST32 d0
   951  5856 f06d               	beq @r
   952  5858 a526c522d004a524...	+CMP32 a0,a1
   953  5862 b003               	bcs +
   954  5864 4c147b             	jmp copyb
   955  5867 f05c               +	beq @r
   956  5869 18a52065008520a5...	+ADD32 d0,a0
   957  5876 18a52465008524a5...	+ADD32 d0,a1
   958                          @c:					; backwards, up to 32K at a time
   959  5883 a500               	lda d0
   960  5885 a602               	ldx d0+2
   961  5887 f003               	beq +
   962  5889 a90080             	lda #$8000
   963  588c 8590               +	sta df_n
   964  588e 38                 	sec
   965  588f a520               	lda a0
   966  5891 e590               	sbc df_n
   967  5893 8520               	sta a0
   968  5895 b002               	bcs +
   969  5897 c622               	dec a0+2
   970  5899 38                 +	sec
   971  589a a524               	lda a1
   972  589c e590               	sbc df_n
   973  589e 8524               	sta a1
   974  58a0 b002               	bcs +
   975  58a2 c626               	dec a1+2
   976  58a4 38                 +	sec
   977  58a5 a500               	lda d0
   978  58a7 e590               	sbc df_n
   979  58a9 8500               	sta d0
   980  58ab b002               	bcs +
   981  58ad c602               	dec d0+2
   982  58af a490               +	ldy df_n
   983  58b1 e220               	+A8
   984  58b3 88                 -	dey
   985  58b4 b720               	lda [a0],y
   986  58b6 9724               	sta [a1],y
   987  58b8 c00000             	cpy #0
   988  58bb d0f6               	bne -
   989  58bd c220               	+A16
   990  58bf a5000502           	+TST32 d0
   991  58c3 d0be               	bne @c
   992                          @r:
   993  58c5 60                 	rts
   994                          
   995                          ; ELSEIF reached by running: the end of a THEN part, go past ENDIF
   996                          st_elseif:
   997  58c6 a90100             	lda #1
   998  58c9 8518               	sta d6
   999  58cb 641a               	stz d6+2
  1000  58cd 4ca327             	jmp skipblock
  1001                          
  1002                          ; ---------------------------------------------------------------- ON ERROR, RESUME, ERROR
  1003                          
  1004                          ; ON ERROR GOTO line (0 = off)
  1005                          st_onerror:
  1006  58d0 e634d002e636       	+INC32 a5
  1007  58d6 208956             	jsr df_peek
  1008  58d9 c98800             	cmp #TK_GOTO
  1009  58dc d04a               	bne @sn
  1010  58de e634d002e636       	+INC32 a5
  1011  58e4 20d405             	jsr jumpline
  1012  58e7 a5000502           	+TST32 d0
  1013  58eb f01a               	beq @off
  1014  58ed a00807a5009738c8...	+STD32 d0,D_ONERR
  1015  58fa a9ff00             	lda #$ff
  1016  58fd a02e07e2209738c2...	+STDB D_ONERRF
  1017  5906 60                 	rts
  1018                          @off:
  1019  5907 a02e07e220a90097...	+CLRDB D_ONERRF
  1020  5912 a02f07b73829ff00   	+LDDB D_INERR
  1021  591a f00b               	beq @r
  1022                          	; inside the handler: stop with the error after all
  1023  591c 202e59             	jsr df_rsm
  1024  591f a02c07b738         	+LDD D_ERRCODE
  1025  5924 4c681c             	jmp error
  1026                          @r:
  1027  5927 60                 	rts
  1028                          @sn:
  1029  5928 a900004c681c       	+ERROR E_SN
  1030                          
  1031                          ; leave the handler: back in the line of the error -> A0 = its statement
  1032                          df_rsm:
  1033  592e a02f07e220a90097...	+CLRDB D_INERR
  1034  5939 a20c07             	ldx #D_ERRLIN
  1035  593c a02800             	ldy #D_CURLIN
  1036  593f 200056             	jsr df_dd
  1037  5942 a01007b7388520c8...	+LDD32 D_ERRSTMT,a0
  1038  594f 60                 	rts
  1039                          
  1040                          ; RESUME [0 | NEXT | line]
  1041                          st_resume:
  1042  5950 a02f07b73829ff00   	+LDDB D_INERR
  1043  5958 f04c               	beq @rw
  1044  595a 208956             	jsr df_peek
  1045  595d f026               	beq @same
  1046  595f c93a00             	cmp #':'
  1047  5962 f021               	beq @same
  1048  5964 c9a200             	cmp #TK_ELSE
  1049  5967 f01c               	beq @same
  1050  5969 c98200             	cmp #TK_NEXT
  1051  596c f01c               	beq @next
  1052  596e 20d405             	jsr jumpline
  1053  5971 a5000502           	+TST32 d0
  1054  5975 f00e               	beq @same
  1055  5977 a02f07e220a90097...	+CLRDB D_INERR
  1056  5982 4c531c             	jmp goline
  1057                          @same:
  1058  5985 202e59             	jsr df_rsm
  1059  5988 8006               	bra @go
  1060                          @next:
  1061  598a 202e59             	jsr df_rsm
  1062  598d 20fe0f             	jsr skipstmt
  1063                          @go:
  1064  5990 a5208534a5228536   	+MOV32 a0,a5
  1065  5998 a05800e220a90097...	+CLRDB D_SLIF
  1066  59a3 4cd419             	jmp newstmt
  1067                          @rw:
  1068  59a6 a916004c681c       	+ERROR E_RW
  1069                          
  1070                          ; ERROR n: cause error n (1-255)
  1071                          st_error:
  1072  59ac 204057             	jsr df_eint
  1073  59af a506               	lda d1+2
  1074  59b1 d030               	bne @fc
  1075  59b3 a504               	lda d1
  1076  59b5 f02c               	beq @fc
  1077  59b7 c90001             	cmp #256
  1078  59ba b027               	bcs @fc
  1079  59bc a20000             	ldx #0
  1080                          @l:
  1081  59bf bddb20             	lda gwnum,x
  1082  59c2 29ff00             	and #$00ff
  1083  59c5 c504               	cmp d1
  1084  59c7 f016               	beq @e
  1085  59c9 e8                 	inx
  1086  59ca e02d00             	cpx #E_LAST+1
  1087  59cd 90f0               	bcc @l
  1088  59cf a02407a5049738c8...	+STD32 d1,D_ERRNUM
  1089  59dc a21700             	ldx #E_UP
  1090                          @e:
  1091  59df 8a                 	txa
  1092  59e0 4c681c             	jmp error
  1093                          @fc:
  1094  59e3 4c4a57             	jmp df_fc
  1095                          
  1096                          fn_err:
  1097  59e6 a02407             	ldy #D_ERRNUM
  1098  59e9 8003               	bra +
  1099                          fn_erl:
  1100  59eb a02807             	ldy #D_ERRLINE
  1101  59ee b738               +	lda [a6],y
  1102  59f0 8504               	sta d1
  1103  59f2 c8                 	iny
  1104  59f3 c8                 	iny
  1105  59f4 b738               	lda [a6],y
  1106  59f6 8506               	sta d1+2
  1107  59f8 64006402           	+CLR32 d0
  1108  59fc 4c1f80             	jmp setint

; ******** Source: b816.a
    29                          	; DEF FN/PROC, SWAP, MID$ =, ON ERROR, RESUME, ERROR

; ******** Source: b816using.a
     1                          ; IML BASIC 65816: module using (see docs/basic816.md)
     2                          	!al
     3                          	!rl
     4                          
     5                          ; module scratch ($80-$ff, only good until a call to another module)
     6                          us_rem		= $80			; .w ustart: format bytes left from the field's start
     7                          us_tmp		= $82			; .w
     8                          us_f		= $84			; 14 bytes: a copy of D_UBEF..D_UEXP (+pad) while ustart works
     9                          us_bef		= us_f+D_UBEF-D_UBEF
    10                          us_dig		= us_f+D_UDIG-D_UBEF
    11                          us_dec		= us_f+D_UDEC-D_UBEF
    12                          us_pt		= us_f+D_UPT-D_UBEF
    13                          us_comma	= us_f+D_UCOMMA-D_UBEF
    14                          us_plus		= us_f+D_UPLUS-D_UBEF
    15                          us_trail	= us_f+D_UTRAIL-D_UBEF
    16                          us_star		= us_f+D_USTAR-D_UBEF
    17                          us_dollar	= us_f+D_UDOLLAR-D_UBEF
    18                          us_exp		= us_f+D_UEXP-D_UBEF
    19                          
    20                          ; ---------------------------------------------------------------- PRINT USING
    21                          
    22                          ; PRINT USING format$; item [, or ; item ...]
    23                          st_using:
    24  59ff e634d002e636       	+INC32 a5
    25  5a05 a0f807b73829ff00   	+LDDB D_FOUT			; (as evalp)
    26  5a0d 48                 	pha
    27  5a0e a0f807e220a90097...	+CLRDB D_FOUT
    28  5a19 20777f             	jsr evalstr
    29  5a1c 68                 	pla
    30  5a1d a0f807e2209738c2...	+STDB D_FOUT
    31  5a26 a08400b7388540c8...	+LDD32 D_VA+4, t0
    32  5a33 a01807a5409738c8...	+STD32 t0, D_UFMT
    33  5a40 a08800b7388540c8...	+LDD32 D_VA+8, t0
    34  5a4d a01c07a5409738c8...	+STD32 t0, D_UFLEN
    35  5a5a a5400542           	+TST32 t0
    36  5a5e d006               	bne +
    37  5a60 a906004c681c       	+ERROR E_FC
    38  5a66 a02007a900009738...+	+CLRD32 D_UPOS
    39  5a72 a03007e220a90097...	+CLRDB D_UNL
    40  5a7d 201e5b             	jsr us_peek
    41  5a80 c93b00             	cmp #';'
    42  5a83 f00b               	beq @s
    43  5a85 c92c00             	cmp #','
    44  5a88 f006               	beq @s
    45  5a8a a900004c681c       	+ERROR E_SN
    46                          @s:
    47  5a90 e634d002e636       	+INC32 a5
    48                          @item:
    49  5a96 201e5b             	jsr us_peek
    50  5a99 f06a               	beq @fin
    51  5a9b c93a00             	cmp #':'
    52  5a9e f065               	beq @fin
    53  5aa0 c9a200             	cmp #TK_ELSE
    54  5aa3 f060               	beq @fin
    55  5aa5 a90100             	lda #1				; print up to the next field, going round if need be
    56  5aa8 8500               	sta d0
    57  5aaa 20305b             	jsr ufield
    58  5aad 20f72e             	jsr evalp
    59  5ab0 a03107b73829ff00   	+LDDB D_UTYPE
    60  5ab8 c90100             	cmp #1
    61  5abb f00f               	beq @num
    62  5abd a08000b738         	+LDD D_VA
    63  5ac2 c90300             	cmp #T_STR
    64  5ac5 d051               	bne @tm
    65  5ac7 20935d             	jsr ustr
    66  5aca 800d               	bra @sep
    67                          @num:
    68  5acc a08000b738         	+LDD D_VA
    69  5ad1 c90300             	cmp #T_STR
    70  5ad4 f042               	beq @tm
    71  5ad6 20115e             	jsr unum
    72                          @sep:
    73  5ad9 a03007e220a90097...	+CLRDB D_UNL
    74  5ae4 201e5b             	jsr us_peek
    75  5ae7 c93b00             	cmp #';'
    76  5aea f005               	beq @more
    77  5aec c92c00             	cmp #','
    78  5aef d014               	bne @fin
    79                          @more:
    80  5af1 e634d002e636       	+INC32 a5
    81  5af7 a9ff00             	lda #$ff
    82  5afa a03007e2209738c2...	+STDB D_UNL
    83  5b03 8091               	bra @item
    84                          @fin:
    85  5b05 6400               	stz d0				; the text after the last field
    86  5b07 20305b             	jsr ufield
    87  5b0a a03007b73829ff00   	+LDDB D_UNL
    88  5b12 d003               	bne @r
    89  5b14 20d30d             	jsr crlf
    90                          @r:
    91  5b17 60                 	rts
    92                          @tm:
    93  5b18 a903004c681c       	+ERROR E_TM
    94                          
    95                          ; peek, then A = the character (high byte 0), Z set at the end of the line
    96                          us_peek:
    97  5b1e 208d0f             	jsr peek
    98  5b21 a500               	lda d0
    99  5b23 29ff00             	and #$00ff
   100  5b26 60                 	rts
   101                          
   102                          ; D_UPOS = D_UPOS + 1 -> A (the format is at most 65535 bytes: the high word stays 0)
   103                          us_incpos:
   104  5b27 a02007             	ldy #D_UPOS
   105  5b2a b738               	lda [a6],y
   106  5b2c 1a                 	inc
   107  5b2d 9738               	sta [a6],y
   108  5b2f 60                 	rts
   109                          
   110                          ; print the format's text from D_UPOS up to the next field and read that field into D_U...
   111                          ; D0 = 1: go round to the start at the end (there must be a field somewhere); 0: stop at
   112                          ; the end
   113                          ufield:
   114  5b30 a500               	lda d0
   115  5b32 8510               	sta d4
   116  5b34 6414               	stz d5				; went round already
   117  5b36 a01807b7388528c8...	+LDD32 D_UFMT, a2
   118                          @l:
   119  5b43 a02007b738         	+LDD D_UPOS
   120  5b48 850c               	sta d3
   121  5b4a a01c07             	ldy #D_UFLEN
   122  5b4d d738               	cmp [a6],y
   123  5b4f 9018               	bcc @c
   124  5b51 a510               	lda d4
   125  5b53 f052               	beq @none
   126  5b55 a514               	lda d5
   127  5b57 d05a               	bne @fc
   128  5b59 e614               	inc d5
   129  5b5b a02007a900009738...	+CLRD32 D_UPOS
   130  5b67 80da               	bra @l
   131                          @c:
   132  5b69 18                 	clc				; A0 = the format + D_UPOS
   133  5b6a a528               	lda a2
   134  5b6c 650c               	adc d3
   135  5b6e 8520               	sta a0
   136  5b70 a52a               	lda a2+2
   137  5b72 690000             	adc #0
   138  5b75 8522               	sta a0+2
   139  5b77 20cf5b             	jsr ustart			; a field here?
   140  5b7a a03107b73829ff00   	+LDDB D_UTYPE
   141  5b82 d02e               	bne @r
   142  5b84 a72029ff00         	+GETC a0
   143  5b89 c95f00             	cmp #'_'			; _ prints the next character as it is
   144  5b8c d00f               	bne @p
   145  5b8e 20275b             	jsr us_incpos
   146  5b91 a01c07             	ldy #D_UFLEN
   147  5b94 d738               	cmp [a6],y
   148  5b96 b0ab               	bcs @l
   149  5b98 a00100             	ldy #1
   150  5b9b b720               	lda [a0],y
   151                          @p:
   152  5b9d 8500               	sta d0
   153  5b9f 20360d             	jsr putc
   154  5ba2 20275b             	jsr us_incpos
   155  5ba5 809c               	bra @l
   156                          @none:
   157  5ba7 a03107e220a90097...	+CLRDB D_UTYPE
   158                          @r:
   159  5bb2 60                 	rts
   160                          @fc:
   161  5bb3 a906004c681c       	+ERROR E_FC
   162                          
   163                          ; D_UTYPE = A, D_UPOS = D_UPOS + Y
   164                          us_settype:
   165  5bb9 8482               	sty us_tmp
   166  5bbb a03107e2209738c2...	+STDB D_UTYPE
   167  5bc4 a02007             	ldy #D_UPOS
   168  5bc7 b738               	lda [a6],y
   169  5bc9 18                 	clc
   170  5bca 6582               	adc us_tmp
   171  5bcc 9738               	sta [a6],y
   172  5bce 60                 	rts
   173                          
   174                          ; is there a field at A0 (position D_UPOS)? sets D_UTYPE (0 = no) and moves D_UPOS past it
   175                          ; (Y below is the 68000's A3 - A0, us_rem is A1 - A0)
   176                          ustart:
   177  5bcf a03107e220a90097...	+CLRDB D_UTYPE
   178  5bda a01c07             	ldy #D_UFLEN
   179  5bdd b738               	lda [a6],y
   180  5bdf a02007             	ldy #D_UPOS
   181  5be2 38                 	sec
   182  5be3 f738               	sbc [a6],y
   183  5be5 8580               	sta us_rem
   184  5be7 a72029ff00         	+GETC a0
   185  5bec c92100             	cmp #'!'
   186  5bef d005               	bne @bs
   187  5bf1 a90200             	lda #2
   188  5bf4 8008               	bra @one
   189                          @bs:
   190  5bf6 c92600             	cmp #'&'
   191  5bf9 d008               	bne @bk
   192  5bfb a90400             	lda #4
   193                          @one:
   194  5bfe a00100             	ldy #1
   195  5c01 80b6               	bra us_settype
   196                          @bk:
   197  5c03 c95c00             	cmp #92				; backslash
   198  5c06 d023               	bne @n
   199  5c08 a00100             	ldy #1
   200                          @bl:
   201  5c0b 20365d             	jsr us_chr
   202  5c0e b01a               	bcs @no				; no closing \: just text
   203  5c10 c92000             	cmp #' '
   204  5c13 d003               	bne @be
   205  5c15 c8                 	iny
   206  5c16 80f3               	bra @bl
   207                          @be:
   208  5c18 c95c00             	cmp #92
   209  5c1b d00d               	bne @no
   210  5c1d c8                 	iny
   211  5c1e 98                 	tya
   212  5c1f a040079738         	+STD D_UWID
   213  5c24 a8                 	tay
   214  5c25 a90300             	lda #3
   215  5c28 808f               	bra us_settype
   216                          @no:
   217  5c2a 60                 	rts
   218                          @n:
   219                          	; a number field? + # . $$ ** **$
   220  5c2b a20c00             	ldx #12
   221  5c2e 7484               -	stz us_f,x			; UBEF UDIG UDEC UPT UCOMMA UPLUS UTRAIL USTAR UDOLLAR UEXP
   222  5c30 ca                 	dex
   223  5c31 ca                 	dex
   224  5c32 10fa               	bpl -
   225  5c34 a00000             	ldy #0
   226  5c37 c92b00             	cmp #'+'
   227  5c3a d00e               	bne @st
   228                          	; + only starts a field if # or . (then #) or $$ or ** follows
   229  5c3c c8                 	iny
   230  5c3d 204a5d             	jsr us_numahead
   231  5c40 b0e8               	bcs @no
   232  5c42 a28c00             	ldx #us_plus
   233  5c45 20405d             	jsr us_setff
   234  5c48 e684               	inc us_bef
   235                          @st:
   236  5c4a 20835d             	jsr us_is2star
   237  5c4d d018               	bne @dl
   238  5c4f a28e00             	ldx #us_star
   239  5c52 20405d             	jsr us_setff
   240  5c55 e684               	inc us_bef
   241  5c57 e684               	inc us_bef
   242  5c59 c8                 	iny
   243  5c5a c8                 	iny
   244  5c5b 20365d             	jsr us_chr
   245  5c5e b02c               	bcs @digs
   246  5c60 c92400             	cmp #'$'
   247  5c63 d027               	bne @digs
   248  5c65 8015               	bra @dol1
   249                          @dl:
   250  5c67 20365d             	jsr us_chr
   251  5c6a c92400             	cmp #'$'
   252  5c6d d018               	bne @digs0
   253  5c6f c8                 	iny
   254  5c70 20365d             	jsr us_chr
   255  5c73 b0b5               	bcs @no
   256  5c75 c92400             	cmp #'$'
   257  5c78 d0b0               	bne @no
   258  5c7a e684               	inc us_bef
   259                          @dol1:
   260  5c7c a28f00             	ldx #us_dollar
   261  5c7f 20405d             	jsr us_setff
   262  5c82 e684               	inc us_bef
   263  5c84 c8                 	iny
   264  5c85 8005               	bra @digs
   265                          @digs0:
   266                          	; it has to start with # or .#
   267  5c87 204a5d             	jsr us_numahead
   268  5c8a b09e               	bcs @no
   269                          @digs:
   270  5c8c 20365d             	jsr us_chr
   271  5c8f 9003               	bcc +
   272  5c91 828700             	brl @end
   273  5c94 c92300             +	cmp #'#'
   274  5c97 d007               	bne @cm
   275  5c99 e684               	inc us_bef
   276  5c9b e686               	inc us_dig
   277  5c9d c8                 	iny
   278  5c9e 80ec               	bra @digs
   279                          @cm:
   280  5ca0 c92c00             	cmp #','
   281  5ca3 d00f               	bne @pt
   282  5ca5 a584               	lda us_bef			; a comma only counts inside the digits
   283  5ca7 f072               	beq @end
   284  5ca9 a28b00             	ldx #us_comma
   285  5cac 20405d             	jsr us_setff
   286  5caf e684               	inc us_bef
   287  5cb1 c8                 	iny
   288  5cb2 80d8               	bra @digs
   289                          @pt:
   290  5cb4 c92e00             	cmp #'.'
   291  5cb7 d016               	bne @ex
   292  5cb9 a28a00             	ldx #us_pt
   293  5cbc 20405d             	jsr us_setff
   294  5cbf c8                 	iny
   295                          @dd:
   296  5cc0 20365d             	jsr us_chr
   297  5cc3 b056               	bcs @end
   298  5cc5 c92300             	cmp #'#'
   299  5cc8 d005               	bne @ex
   300  5cca e688               	inc us_dec
   301  5ccc c8                 	iny
   302  5ccd 80f1               	bra @dd
   303                          @ex:
   304                          	; ^^^^
   305  5ccf 98                 	tya
   306  5cd0 18                 	clc
   307  5cd1 690400             	adc #4
   308  5cd4 c580               	cmp us_rem
   309  5cd6 f002               	beq +
   310  5cd8 b01c               	bcs @tr
   311  5cda bb                 +	tyx
   312  5cdb b720               	lda [a0],y
   313  5cdd c95e5e             	cmp #'^'+'^'*256
   314  5ce0 d013               	bne @tr0
   315  5ce2 c8                 	iny
   316  5ce3 c8                 	iny
   317  5ce4 b720               	lda [a0],y
   318  5ce6 c95e5e             	cmp #'^'+'^'*256
   319  5ce9 d00a               	bne @tr0
   320  5ceb a29000             	ldx #us_exp
   321  5cee 20405d             	jsr us_setff
   322  5cf1 c8                 	iny
   323  5cf2 c8                 	iny
   324  5cf3 8001               	bra @tr
   325                          @tr0:
   326  5cf5 9b                 	txy
   327                          @tr:
   328  5cf6 20365d             	jsr us_chr
   329  5cf9 b020               	bcs @end
   330  5cfb c92d00             	cmp #'-'
   331  5cfe d005               	bne @tp
   332  5d00 a90100             	lda #1
   333  5d03 800f               	bra @tset
   334                          @tp:
   335  5d05 c92b00             	cmp #'+'
   336  5d08 d011               	bne @end
   337  5d0a a58c               	lda us_plus
   338  5d0c 29ff00             	and #$00ff
   339  5d0f d00a               	bne @end
   340  5d11 a90200             	lda #2
   341                          @tset:
   342  5d14 a28d00             	ldx #us_trail
   343  5d17 20435d             	jsr us_setb
   344  5d1a c8                 	iny
   345                          @end:
   346  5d1b a20000             	ldx #0				; the field's description to D_UBEF..D_UEXP
   347  5d1e 5a                 	phy
   348  5d1f a03207             	ldy #D_UBEF
   349  5d22 b584               -	lda us_f,x
   350  5d24 9738               	sta [a6],y
   351  5d26 e8                 	inx
   352  5d27 e8                 	inx
   353  5d28 c8                 	iny
   354  5d29 c8                 	iny
   355  5d2a e00e00             	cpx #14
   356  5d2d d0f3               	bne -
   357  5d2f 7a                 	ply
   358  5d30 a90100             	lda #1
   359  5d33 4cb95b             	jmp us_settype
   360                          
   361                          ; the format byte at A0+Y -> A (carry clear), or carry set at the end of the format
   362                          us_chr:
   363  5d36 c480               	cpy us_rem
   364  5d38 b005               	bcs +
   365  5d3a b720               	lda [a0],y
   366  5d3c 29ff00             	and #$00ff
   367  5d3f 60                 +	rts
   368                          
   369                          ; the byte at direct page X = $ff (us_setff) or A (us_setb)
   370                          us_setff:
   371  5d40 a9ff00             	lda #$ff
   372                          us_setb:
   373  5d43 e220               	+A8
   374  5d45 9500               	sta 0,x
   375  5d47 c220               	+A16
   376  5d49 60                 	rts
   377                          
   378                          ; does a number field start at A0+Y? (# or .# or $$ or **) carry clear if so. keeps Y
   379                          us_numahead:
   380  5d4a 5a                 	phy
   381  5d4b 20365d             	jsr us_chr
   382  5d4e b02d               	bcs @nah
   383  5d50 c92300             	cmp #'#'
   384  5d53 f02b               	beq @yes
   385  5d55 c92e00             	cmp #'.'
   386  5d58 d00d               	bne @na2
   387  5d5a c8                 	iny
   388  5d5b 20365d             	jsr us_chr
   389  5d5e b01d               	bcs @nah
   390  5d60 c92300             	cmp #'#'
   391  5d63 f01b               	beq @yes
   392  5d65 8016               	bra @nah
   393                          @na2:
   394  5d67 c92400             	cmp #'$'
   395  5d6a f005               	beq @na3
   396  5d6c c92a00             	cmp #'*'
   397  5d6f d00c               	bne @nah
   398                          @na3:
   399  5d71 8582               	sta us_tmp
   400  5d73 c8                 	iny
   401  5d74 20365d             	jsr us_chr
   402  5d77 b004               	bcs @nah
   403  5d79 c582               	cmp us_tmp
   404  5d7b f003               	beq @yes
   405                          @nah:
   406  5d7d 7a                 	ply
   407  5d7e 38                 	sec
   408  5d7f 60                 	rts
   409                          @yes:
   410  5d80 7a                 	ply
   411  5d81 18                 	clc
   412  5d82 60                 	rts
   413                          
   414                          ; ** at A0+Y? Z set if so. keeps Y
   415                          us_is2star:
   416  5d83 98                 	tya
   417  5d84 1a                 	inc
   418  5d85 c580               	cmp us_rem
   419  5d87 b006               	bcs +
   420  5d89 b720               	lda [a0],y
   421  5d8b c92a2a             	cmp #'*'+'*'*256
   422  5d8e 60                 	rts
   423  5d8f a90100             +	lda #1
   424  5d92 60                 	rts
   425                          
   426                          ; print the string VA in the field just read
   427                          ustr:
   428  5d93 a08400b7388520c8...	+LDD32 D_VA+4, a0
   429  5da0 a08800b7388504c8...	+LDD32 D_VA+8, d1
   430  5dad a03107b73829ff00   	+LDDB D_UTYPE
   431  5db5 c90400             	cmp #4
   432  5db8 d003               	bne +
   433  5dba 4c6a0e             	jmp putn			; & all of it
   434  5dbd a20100             +	ldx #1				; ! one character
   435  5dc0 c90200             	cmp #2
   436  5dc3 f006               	beq @w
   437  5dc5 a04007b738         	+LDD D_UWID
   438  5dca aa                 	tax
   439                          @w:
   440  5dcb 8608               	stx d2
   441  5dcd 640a               	stz d2+2
   442  5dcf a50ac506d004a508...	+CMP32 d1, d2			; D1 <= D2: all of it
   443  5dd9 b008               	bcs @p
   444  5ddb a5088504a50a8506   	+MOV32 d2, d1
   445                          @p:
   446  5de3 38a508e5048508a5...	+SUB32 d1, d2			; padding
   447  5df0 d408               	pei (d2)
   448  5df2 206a0e             	jsr putn
   449  5df5 68                 	pla
   450  5df6 8508               	sta d2
   451                          @sp:
   452  5df8 a508               	lda d2
   453  5dfa f007               	beq @r
   454  5dfc 20d80d             	jsr space
   455  5dff c608               	dec d2
   456  5e01 80f5               	bra @sp
   457                          @r:
   458  5e03 60                 	rts
   459                          
   460                          ; A (low byte) to (A1)+, for unum. keeps X and Y
   461                          us_out:
   462  5e04 e220               	+A8
   463  5e06 8724               	sta [a1]
   464  5e08 c220               	+A16
   465  5e0a e624d002e626       	+INC32 a1
   466  5e10 60                 	rts
   467                          
   468                          ; print the number VA in the field just read
   469                          unum:
   470  5e11 18a5386980008520...	+LEAD D_VA, a0
   471  5e20 20aa74             	jsr toflt
   472  5e23 a20000             	ldx #0				; the float to FPACC (both little endian)
   473  5e26 a08400             	ldy #D_VA+4
   474  5e29 b738               -	lda [a6],y
   475  5e2b 9fe0fc1b           	sta FPACC,x
   476  5e2f c8                 	iny
   477  5e30 c8                 	iny
   478  5e31 e8                 	inx
   479  5e32 e8                 	inx
   480  5e33 e00a00             	cpx #10
   481  5e36 d0f1               	bne -
   482  5e38 e220               	+A8
   483  5e3a a920               	lda #X
   484  5e3c 8f53fc1b           	sta FP_CLASS
   485  5e40 c220               	+A16
   486  5e42 afbffc1b           	lda FPCOND
   487  5e46 290200             	and #2
   488  5e49 851c               	sta d7				; D7 = negative
   489  5e4b 641e               	stz d7+2
   490  5e4d e220               	+A8
   491  5e4f a922               	lda #X+2			; |x|
   492  5e51 8f52fc1b           	sta FP_FUNC
   493  5e55 c220               	+A16
   494  5e57 a03e07b73829ff00   	+LDDB D_UEXP
   495  5e5f aa                 	tax
   496  5e60 a03607b738         	+LDD D_UDEC
   497  5e65 c91400             	cmp #20
   498  5e68 9003               	bcc +
   499  5e6a a91300             	lda #19
   500  5e6d 092000             +	ora #X
   501  5e70 e220               	+A8
   502  5e72 e00000             	cpx #0
   503  5e75 d006               	bne @e
   504  5e77 8f55fc1b           	sta FP_TOAF
   505  5e7b 8004               	bra @t
   506                          @e:
   507  5e7d 8f56fc1b           	sta FP_TOAE
   508                          @t:
   509  5e81 afbffc1b           	lda FPCOND
   510  5e85 c220               	+A16
   511  5e87 292000             	and #$20
   512  5e8a f003               	beq +
   513  5e8c 824f01             	brl @over
   514                          +	; the digits before the point (or the mantissa's one digit), then the rest
   515  5e8f a20000             	ldx #0				; integer digits
   516  5e92 a04001             	ldy #D_SCRATCH
   517  5e95 e220               	+A8
   518                          @i:
   519  5e97 bfc0fc1b           	lda FPASCII,x
   520  5e9b f00e               	beq @ie
   521  5e9d c92e               	cmp #'.'
   522  5e9f f00a               	beq @ie
   523  5ea1 c945               	cmp #'E'
   524  5ea3 f006               	beq @ie
   525  5ea5 9738               	sta [a6],y
   526  5ea7 e8                 	inx
   527  5ea8 c8                 	iny
   528  5ea9 80ec               	bra @i
   529                          @ie:
   530  5eab c220               	+A16
   531  5ead 860c               	stx d3
   532  5eaf 8a                 	txa				; A4 = the rest: .digits and/or E+nn
   533  5eb0 18                 	clc
   534  5eb1 69c0fc             	adc #FPASCII & $ffff
   535  5eb4 8530               	sta a4
   536  5eb6 a91b00             	lda #FPASCII >> 16
   537  5eb9 8532               	sta a4+2
   538                          	; "0" with no # before the point prints nothing there
   539  5ebb e00100             	cpx #1
   540  5ebe d016               	bne @bl
   541  5ec0 a04001b73829ff00   	+LDDB D_SCRATCH
   542  5ec8 c93000             	cmp #'0'
   543  5ecb d009               	bne @bl
   544  5ecd a03407b738         	+LDD D_UDIG
   545  5ed2 d002               	bne @bl
   546  5ed4 640c               	stz d3
   547                          @bl:
   548                          	; build the left part at D_NUMBUF: sign, $, digits with commas
   549  5ed6 18a5386900018524...	+LEAD D_NUMBUF, a1
   550  5ee5 a03a07b73829ff00   	+LDDB D_UPLUS
   551  5eed f00f               	beq @ns
   552  5eef a92b00             	lda #'+'
   553  5ef2 a61c               	ldx d7
   554  5ef4 f003               	beq @ps
   555  5ef6 a92d00             	lda #'-'
   556                          @ps:
   557  5ef9 20045e             	jsr us_out
   558  5efc 8014               	bra @dol
   559                          @ns:
   560  5efe a03b07b73829ff00   	+LDDB D_UTRAIL
   561  5f06 d00a               	bne @dol
   562  5f08 a51c               	lda d7
   563  5f0a f006               	beq @dol
   564  5f0c a92d00             	lda #'-'
   565  5f0f 20045e             	jsr us_out
   566                          @dol:
   567  5f12 a03d07b73829ff00   	+LDDB D_UDOLLAR
   568  5f1a f006               	beq @dg
   569  5f1c a92400             	lda #'$'
   570  5f1f 20045e             	jsr us_out
   571                          @dg:
   572  5f22 a03907b73829ff00   	+LDDB D_UCOMMA
   573  5f2a 8544               	sta t1
   574  5f2c a50c               	lda d3
   575  5f2e 8510               	sta d4				; digits left
   576  5f30 a04001             	ldy #D_SCRATCH
   577  5f33 8020               	bra @de
   578                          @dl:
   579  5f35 b738               	lda [a6],y
   580  5f37 c8                 	iny
   581  5f38 20045e             	jsr us_out
   582  5f3b c610               	dec d4
   583  5f3d f016               	beq @de
   584  5f3f a544               	lda t1
   585  5f41 f012               	beq @de
   586  5f43 a510               	lda d4				; a comma when the digits left are a multiple of 3
   587  5f45 38                 	sec
   588  5f46 e90300             -	sbc #3
   589  5f49 f004               	beq +
   590  5f4b b0f9               	bcs -
   591  5f4d 8006               	bra @de
   592  5f4f a92c00             +	lda #','
   593  5f52 20045e             	jsr us_out
   594                          @de:
   595  5f55 a510               	lda d4
   596  5f57 d0dc               	bne @dl
   597                          	; pad to the width
   598  5f59 a524               	lda a1
   599  5f5b 38                 	sec
   600  5f5c e538               	sbc a6
   601  5f5e 38                 	sec
   602  5f5f e90001             	sbc #D_NUMBUF
   603  5f62 8540               	sta t0				; length
   604  5f64 a90000             	lda #0
   605  5f67 20045e             	jsr us_out
   606  5f6a a03207b738         	+LDD D_UBEF
   607  5f6f 38                 	sec
   608  5f70 e540               	sbc t0
   609  5f72 b00b               	bcs @pad
   610  5f74 a92500             	lda #'%'			; too wide: % and all of it
   611  5f77 8500               	sta d0
   612  5f79 20360d             	jsr putc
   613  5f7c a90000             	lda #0
   614                          @pad:
   615  5f7f 8508               	sta d2
   616  5f81 a22000             	ldx #' '
   617  5f84 a03c07b73829ff00   	+LDDB D_USTAR
   618  5f8c f003               	beq +
   619  5f8e a22a00             	ldx #'*'
   620  5f91 8600               +	stx d0
   621                          @pl:
   622  5f93 a508               	lda d2
   623  5f95 f007               	beq @pp
   624  5f97 20360d             	jsr putc
   625  5f9a c608               	dec d2
   626  5f9c 80f5               	bra @pl
   627                          @pp:
   628  5f9e 18a5386900018520...	+LEAD D_NUMBUF, a0
   629  5fad 201f0e             	jsr puts
   630                          	; the point, the decimals and the exponent
   631  5fb0 a5308520a5328522   	+MOV32 a4, a0
   632  5fb8 201f0e             	jsr puts
   633                          	; a trailing sign
   634  5fbb a03b07b73829ff00   	+LDDB D_UTRAIL
   635  5fc3 f018               	beq @r
   636  5fc5 aa                 	tax
   637  5fc6 a92d00             	lda #'-'
   638  5fc9 a41c               	ldy d7
   639  5fcb d00b               	bne @tc
   640  5fcd a92000             	lda #' '
   641  5fd0 e00200             	cpx #2
   642  5fd3 d003               	bne @tc
   643  5fd5 a92b00             	lda #'+'
   644                          @tc:
   645  5fd8 8500               	sta d0
   646  5fda 4c360d             	jmp putc
   647                          @r:
   648  5fdd 60                 	rts
   649                          @over:
   650  5fde a92500             	lda #'%'			; doesn't fit at all
   651  5fe1 8500               	sta d0
   652  5fe3 20360d             	jsr putc
   653  5fe6 206a77             	jsr numtext
   654  5fe9 4c1f0e             	jmp puts
   655                          
   656                          ; ---------------------------------------------------------------- RENUM
   657                          
   658                          ; RENUM [new [, from [, step]]]: renumber the lines from line "from" on (default: all),
   659                          ; starting at new (default 10), step apart (default 10), and change the line numbers in
   660                          ; GOTO, GOSUB, THEN, ELSE, ON ... GOTO/GOSUB, RESTORE, RUN and RESUME to match
   661                          st_renum:
   662  5fec a90000             	lda #0				; D_RNEW, D_RFROM, D_RSTEP
   663  5fef a04407             	ldy #D_RNEW
   664  5ff2 9738               -	sta [a6],y
   665  5ff4 c8                 	iny
   666  5ff5 c8                 	iny
   667  5ff6 c05007             	cpy #D_RNEW+12
   668  5ff9 d0f7               	bne -
   669  5ffb a90a00             	lda #10
   670  5ffe a04407             	ldy #D_RNEW
   671  6001 9738               	sta [a6],y
   672  6003 a04c07             	ldy #D_RSTEP
   673  6006 9738               	sta [a6],y
   674  6008 a94407             	lda #D_RNEW
   675  600b 8508               	sta d2
   676  600d 205761             	jsr us_optnum
   677  6010 d02d               	bne @go
   678  6012 e634d002e636       	+INC32 a5
   679  6018 a94807             	lda #D_RFROM
   680  601b 8508               	sta d2
   681  601d 205761             	jsr us_optnum
   682  6020 d01d               	bne @go
   683  6022 e634d002e636       	+INC32 a5
   684  6028 205b05             	jsr linenum
   685  602b a5000502           	+TST32 d0
   686  602f d006               	bne +
   687  6031 a906004c681c       	+ERROR E_FC
   688  6037 a94c07             +	lda #D_RSTEP
   689  603a 8508               	sta d2
   690  603c 207161             	jsr us_stnum
   691                          @go:
   692                          	; the line before "from" has to stay below the new numbers, and the last new number
   693                          	; has to fit
   694  603f 64106412           	+CLR32 d4			; lines being renumbered
   695  6043 a9ffff             	lda #$ffff			; the line before "from" (none)
   696  6046 8514               	sta d5
   697  6048 8516               	sta d5+2
   698  604a 207e61             	jsr us_first
   699                          @c:
   700  604d f020               	beq @ce
   701  604f 209d61             	jsr us_cmpfrom
   702  6052 b010               	bcs @in
   703  6054 a00200             	ldy #LNUM
   704  6057 b720               	lda [a0],y
   705  6059 8514               	sta d5
   706  605b a00400             	ldy #LNUM+2
   707  605e b720               	lda [a0],y
   708  6060 8516               	sta d5+2
   709  6062 8006               	bra @cn
   710                          @in:
   711  6064 e610d002e612       	+INC32 d4
   712                          @cn:
   713  606a 208f61             	jsr us_next
   714  606d 80de               	bra @c
   715                          @ce:
   716  606f a5100512           	+TST32 d4
   717  6073 d003               	bne +
   718  6075 82cd00             	brl @done
   719  6078 a514               +	lda d5
   720  607a 2516               	and d5+2
   721  607c c9ffff             	cmp #$ffff
   722  607f f019               	beq @lo
   723  6081 a04407b7388540c8...	+LDD32 D_RNEW, t0
   724  608e a516c542d004a514...	+CMP32 t0, d5
   725  6098 b062               	bcs @fc
   726                          @lo:
   727  609a a5108500a5128502   	+MOV32 d4, d0
   728  60a2 a500d002c602c600   	+DEC32 d0
   729  60aa a04c07b7388504c8...	+LDD32 D_RSTEP, d1
   730  60b7 209b75             	jsr umul32
   731  60ba a5000502           	+TST32 d0
   732  60be d03c               	bne @fc
   733  60c0 a04407b7388540c8...	+LDD32 D_RNEW, t0
   734  60cd 18a50465408504a5...	+ADD32 t0, d1
   735  60da b020               	bcs @fc
   736  60dc a504               	lda d1
   737  60de 2506               	and d1+2
   738  60e0 c9ffff             	cmp #$ffff			; DIRECT
   739  60e3 f017               	beq @fc
   740                          	; pass 1: the references (the line numbers aren't changed yet)
   741  60e5 207e61             	jsr us_first
   742                          @p1:
   743  60e8 f018               	beq @p2
   744  60ea d422d420           	+PUSH32 a0
   745  60ee 205162             	jsr rnline
   746  60f1 688520688522       	+POP32 a0
   747  60f7 208f61             	jsr us_next
   748  60fa 80ec               	bra @p1
   749                          @fc:
   750  60fc a906004c681c       	+ERROR E_FC
   751                          @p2:
   752                          	; pass 2: the line numbers
   753  6102 a04407b7388504c8...	+LDD32 D_RNEW, d1
   754  610f 207e61             	jsr us_first
   755                          @q:
   756  6112 f031               	beq @done
   757  6114 209d61             	jsr us_cmpfrom
   758  6117 9027               	bcc @qn
   759  6119 a00200             	ldy #LNUM
   760  611c a504               	lda d1
   761  611e 9720               	sta [a0],y
   762  6120 c8                 	iny
   763  6121 c8                 	iny
   764  6122 a506               	lda d1+2
   765  6124 9720               	sta [a0],y
   766  6126 a04c07b7388540c8...	+LDD32 D_RSTEP, t0
   767  6133 18a50465408504a5...	+ADD32 t0, d1
   768                          @qn:
   769  6140 208f61             	jsr us_next
   770  6143 80cd               	bra @q
   771                          @done:
   772  6145 20b20c             	jsr clear_all
   773  6148 a04000a900009738...	+CLRD32 D_CONTPTR
   774  6154 4c3704             	jmp ready
   775                          
   776                          ; an optional line number at A5 to the long at D2(A6), then Z set if a comma follows
   777                          us_optnum:
   778  6157 201e5b             	jsr us_peek
   779  615a 20d30f             	jsr isdigit
   780  615d b009               	bcs +
   781  615f 205b05             	jsr linenum
   782  6162 207161             	jsr us_stnum
   783  6165 208d0f             	jsr peek
   784  6168 a500               +	lda d0
   785  616a 29ff00             	and #$00ff
   786  616d c92c00             	cmp #','
   787  6170 60                 	rts
   788                          
   789                          ; the long at D2(A6) = D0
   790                          us_stnum:
   791  6171 a408               	ldy d2
   792  6173 a500               	lda d0
   793  6175 9738               	sta [a6],y
   794  6177 c8                 	iny
   795  6178 c8                 	iny
   796  6179 a502               	lda d0+2
   797  617b 9738               	sta [a6],y
   798  617d 60                 	rts
   799                          
   800                          ; A0 = the first program line, then as us_next
   801                          us_first:
   802  617e 18a5386900408520...	+LEAD D_SIZE, a0
   803  618d 800b               	bra +
   804                          ; A0 = the next line; A = its length word, Z set at the end of the program
   805                          us_next:
   806  618f 18                 	clc
   807  6190 a720               	lda [a0]
   808  6192 6520               	adc a0
   809  6194 8520               	sta a0
   810  6196 9002               	bcc +
   811  6198 e622               	inc a0+2
   812  619a a720               +	lda [a0]
   813  619c 60                 	rts
   814                          
   815                          ; compare line A0's number with D_RFROM: carry set if LNUM(A0) >= D_RFROM. keeps X
   816                          us_cmpfrom:
   817  619d a00400             	ldy #LNUM+2
   818  61a0 b720               	lda [a0],y
   819  61a2 a04a07             	ldy #D_RFROM+2
   820  61a5 d738               	cmp [a6],y
   821  61a7 d00a               	bne +
   822  61a9 a00200             	ldy #LNUM
   823  61ac b720               	lda [a0],y
   824  61ae a04807             	ldy #D_RFROM
   825  61b1 d738               	cmp [a6],y
   826  61b3 60                 +	rts
   827                          
   828                          ; the new number for old line D0 -> D1, carry set if there's no such line
   829                          rnmap:
   830  61b4 d40ad408           	+PUSH32 d2
   831  61b8 d422d420           	+PUSH32 a0
   832  61bc 6408640a           	+CLR32 d2			; index among the renumbered lines
   833  61c0 207e61             	jsr us_first
   834                          @l:
   835  61c3 f064               	beq @no
   836  61c5 a00200             	ldy #LNUM
   837  61c8 b720               	lda [a0],y
   838  61ca c500               	cmp d0
   839  61cc d04b               	bne @n
   840  61ce a00400             	ldy #LNUM+2
   841  61d1 b720               	lda [a0],y
   842  61d3 c502               	cmp d0+2
   843  61d5 d042               	bne @n
   844  61d7 a5008504a5028506   	+MOV32 d0, d1			; found; it keeps its number if it's before "from"
   845  61df 209d61             	jsr us_cmpfrom
   846  61e2 9032               	bcc @yes
   847  61e4 a5088500a50a8502   	+MOV32 d2, d0
   848  61ec a04c07b7388504c8...	+LDD32 D_RSTEP, d1
   849  61f9 208f75             	jsr mul32lo
   850  61fc a04407b7388504c8...	+LDD32 D_RNEW, d1
   851  6209 18a50465008504a5...	+ADD32 d0, d1
   852                          @yes:
   853  6216 18                 	clc
   854  6217 8011               	bra +
   855                          @n:
   856  6219 209d61             	jsr us_cmpfrom
   857  621c 9006               	bcc @nx
   858  621e e608d002e60a       	+INC32 d2
   859                          @nx:
   860  6224 208f61             	jsr us_next
   861  6227 809a               	bra @l
   862                          @no:
   863  6229 38                 	sec
   864  622a 688520688522       +	+POP32 a0			; (POP32 keeps the carry)
   865  6230 68850868850a       	+POP32 d2
   866  6236 60                 	rts
   867                          
   868                          ; (A2)+ -> (A3)+ and A, Z set if it's 0
   869                          us_mv:
   870  6237 a728               	lda [a2]
   871  6239 29ff00             	and #$00ff
   872  623c e628d002e62a       	+INC32 a2
   873                          ; A (low byte) -> (A3)+. keeps A and gives Z for it
   874                          us_st3:
   875  6242 aa                 	tax
   876  6243 e220               	+A8
   877  6245 872c               	sta [a3]
   878  6247 c220               	+A16
   879  6249 e62cd002e62e       	+INC32 a3
   880  624f 8a                 	txa
   881  6250 60                 	rts
   882                          
   883                          ; rewrite the references in line A0 (into D_CRUNCH, then back into the line)
   884                          rnline:
   885  6251 a5208530a5228532   	+MOV32 a0, a4			; the line
   886  6259 18                 	clc				; from
   887  625a a520               	lda a0
   888  625c 690600             	adc #LH
   889  625f 8528               	sta a2
   890  6261 a522               	lda a0+2
   891  6263 690000             	adc #0
   892  6266 852a               	sta a2+2
   893  6268 18a538690003852c...	+LEAD D_CRUNCH, a3		; to
   894                          @l:
   895  6277 203762             	jsr us_mv
   896  627a d003               	bne +
   897  627c 82f701             	brl @end
   898  627f c92200             +	cmp #34
   899  6282 f05a               	beq @str
   900  6284 c98e00             	cmp #TK_REM
   901  6287 f064               	beq @raw
   902  6289 c9ac00             	cmp #TK_APOS
   903  628c f05f               	beq @raw
   904  628e c98300             	cmp #TK_DATA
   905  6291 f065               	beq @data
   906  6293 c98800             	cmp #TK_GOTO
   907  6296 f023               	beq @list
   908  6298 c98c00             	cmp #TK_GOSUB
   909  629b f01e               	beq @list
   910  629d c9c100             	cmp #TK_THEN
   911  62a0 f014               	beq @one
   912  62a2 c9a200             	cmp #TK_ELSE
   913  62a5 f00f               	beq @one
   914  62a7 c98b00             	cmp #TK_RESTORE
   915  62aa f00a               	beq @one
   916  62ac c98900             	cmp #TK_RUN
   917  62af f005               	beq @one
   918  62b1 c9bb00             	cmp #TK_RESUME
   919  62b4 d0c1               	bne @l
   920                          @one:
   921  62b6 201d63             	jsr @num
   922  62b9 80bc               	bra @l
   923                          @list:
   924  62bb 201d63             	jsr @num
   925  62be b0b7               	bcs @l
   926                          @ll:
   927  62c0 a728               	lda [a2]			; , another number (ON ... GOTO)
   928  62c2 29ff00             	and #$00ff
   929  62c5 c92000             	cmp #' '
   930  62c8 d005               	bne @lc
   931  62ca 203762             	jsr us_mv
   932  62cd 80f1               	bra @ll
   933                          @lc:
   934  62cf c92c00             	cmp #','
   935  62d2 d0a3               	bne @l
   936  62d4 203762             	jsr us_mv
   937  62d7 201d63             	jsr @num
   938  62da 90e4               	bcc @ll
   939  62dc 8099               	bra @l
   940                          @str:
   941  62de 203762             	jsr us_mv
   942  62e1 d003               	bne +
   943  62e3 829001             	brl @end
   944  62e6 c92200             +	cmp #34
   945  62e9 d0f3               	bne @str
   946  62eb 808a               	bra @l
   947                          @raw:
   948  62ed 203762             	jsr us_mv
   949  62f0 d0fb               	bne @raw
   950  62f2 828101             	brl @end
   951                          @tol:
   952  62f5 827fff             	brl @l
   953                          @data:
   954  62f8 6404               	stz d1
   955                          @dl:
   956  62fa a728               	lda [a2]
   957  62fc 29ff00             	and #$00ff
   958  62ff f0f4               	beq @tol
   959  6301 c92200             	cmp #34
   960  6304 d009               	bne @dq
   961  6306 aa                 	tax
   962  6307 a504               	lda d1
   963  6309 490100             	eor #1
   964  630c 8504               	sta d1
   965  630e 8a                 	txa
   966                          @dq:
   967  630f a604               	ldx d1
   968  6311 d005               	bne @dc
   969  6313 c93a00             	cmp #':'
   970  6316 f0dd               	beq @tol
   971                          @dc:
   972  6318 203762             	jsr us_mv
   973  631b 80dd               	bra @dl
   974                          ; spaces, then a line number to change. carry set if there was no number
   975                          @num:
   976  631d a728               	lda [a2]
   977  631f 29ff00             	and #$00ff
   978  6322 c92000             	cmp #' '
   979  6325 d005               	bne @nd
   980  6327 203762             	jsr us_mv
   981  632a 80f1               	bra @num
   982                          @nd:
   983  632c 8500               	sta d0
   984  632e 20d30f             	jsr isdigit
   985  6331 9001               	bcc +
   986  6333 60                 	rts				; carry set: no number
   987                          +	; read it (an overflowing number is left alone)
   988  6334 a5288524a52a8526   	+MOV32 a2, a1
   989  633c 64006402           	+CLR32 d0
   990                          @nr:
   991  6340 a728               	lda [a2]
   992  6342 29ff00             	and #$00ff
   993  6345 38                 	sec
   994  6346 e93000             	sbc #'0'
   995  6349 9055               	bcc @ne
   996  634b c90a00             	cmp #10
   997  634e b050               	bcs @ne
   998  6350 8504               	sta d1
   999  6352 e628d002e62a       	+INC32 a2
  1000  6358 a502c99919d005a5...	+CMPI32 429496730, d0
  1001  6364 b031               	bcs @nbig
  1002  6366 a5008540a5028542   	+MOV32 d0, t0			; D0 = D0 * 10 + the digit
  1003  636e 06002602           	+LSL32 d0
  1004  6372 06002602           	+LSL32 d0
  1005  6376 18a50065408500a5...	+ADD32 t0, d0
  1006  6383 06002602           	+LSL32 d0
  1007  6387 18                 	clc
  1008  6388 a500               	lda d0
  1009  638a 6504               	adc d1
  1010  638c 8500               	sta d0
  1011  638e a502               	lda d0+2
  1012  6390 690000             	adc #0
  1013  6393 8502               	sta d0+2
  1014  6395 90a9               	bcc @nr
  1015                          @nbig:
  1016  6397 a9ffff             	lda #$ffff
  1017  639a 8500               	sta d0
  1018  639c 8502               	sta d0+2
  1019  639e 80a0               	bra @nr
  1020                          @ne:
  1021  63a0 a5008514a5028516   	+MOV32 d0, d5
  1022  63a8 20b461             	jsr rnmap
  1023  63ab b039               	bcs @nf
  1024                          	; write the new number
  1025  63ad 64006402           	+CLR32 d0
  1026  63b1 d42ad428           	+PUSH32 a2
  1027  63b5 d42ed42c           	+PUSH32 a3
  1028  63b9 d432d430           	+PUSH32 a4
  1029  63bd 20ee76             	jsr itoa
  1030  63c0 688530688532       	+POP32 a4
  1031  63c6 68852c68852e       	+POP32 a3
  1032  63cc 68852868852a       	+POP32 a2
  1033                          @nw:
  1034  63d2 a72029ff00         	+GETC a0
  1035  63d7 f00b               	beq @nok
  1036  63d9 204262             	jsr us_st3
  1037  63dc e620d002e622       	+INC32 a0
  1038  63e2 80ee               	bra @nw
  1039                          @nok:
  1040  63e4 18                 	clc
  1041  63e5 60                 	rts
  1042                          @nf:
  1043                          	; no such line: leave it, and say so
  1044  63e6 d426d424           	+PUSH32 a1
  1045  63ea d42ad428           	+PUSH32 a2
  1046  63ee d42ed42c           	+PUSH32 a3
  1047  63f2 d432d430           	+PUSH32 a4
  1048  63f6 20f00d             	jsr pstr
  1049  63f9 556e646566696e65...	!tx "Undefined line ",0
  1050  6409 64006402           	+CLR32 d0
  1051  640d a5148504a5168506   	+MOV32 d5, d1
  1052  6415 20c90e             	jsr pint
  1053  6418 20f00d             	jsr pstr
  1054  641b 20696e2000         	!tx " in ",0
  1055  6420 a301               	lda 1,s				; A4 again (pint can change it)
  1056  6422 8530               	sta a4
  1057  6424 a303               	lda 3,s
  1058  6426 8532               	sta a4+2
  1059  6428 64006402           	+CLR32 d0
  1060  642c a00200             	ldy #LNUM
  1061  642f b730               	lda [a4],y
  1062  6431 8504               	sta d1
  1063  6433 a00400             	ldy #LNUM+2
  1064  6436 b730               	lda [a4],y
  1065  6438 8506               	sta d1+2
  1066  643a 20c90e             	jsr pint
  1067  643d 20d30d             	jsr crlf
  1068  6440 688530688532       	+POP32 a4
  1069  6446 68852c68852e       	+POP32 a3
  1070  644c 68852868852a       	+POP32 a2
  1071  6452 688524688526       	+POP32 a1
  1072                          @nc:
  1073  6458 a526c52ad004a524...	+CMP32 a2, a1
  1074  6462 b010               	bcs @nok2
  1075  6464 a72429ff00         	+GETC a1
  1076  6469 204262             	jsr us_st3
  1077  646c e624d002e626       	+INC32 a1
  1078  6472 80e4               	bra @nc
  1079                          @nok2:
  1080  6474 18                 	clc
  1081  6475 60                 	rts
  1082                          @end:
  1083                          	; put it back in the line, which may be longer or shorter now
  1084  6476 a52c               	lda a3
  1085  6478 38                 	sec
  1086  6479 e538               	sbc a6
  1087  647b 38                 	sec
  1088  647c e90003             	sbc #D_CRUNCH
  1089  647f 8518               	sta d6				; the text with its zero
  1090  6481 641a               	stz d6+2
  1091  6483 c9f501             	cmp #MAXLINE+1
  1092  6486 9006               	bcc +
  1093  6488 a914004c681c       	+ERROR E_LL
  1094  648e 18                 +	clc
  1095  648f 690700             	adc #LH+1
  1096  6492 29feff             	and #$fffe
  1097  6495 8514               	sta d5				; the new size
  1098  6497 6416               	stz d5+2
  1099  6499 a730               	lda [a4]
  1100  649b 8510               	sta d4				; the old size
  1101  649d 6412               	stz d4+2
  1102  649f a514               	lda d5
  1103  64a1 38                 	sec
  1104  64a2 e510               	sbc d4
  1105  64a4 8504               	sta d1				; how much longer
  1106  64a6 a90000             	lda #0
  1107  64a9 e90000             	sbc #0
  1108  64ac 8506               	sta d1+2
  1109  64ae a504               	lda d1
  1110  64b0 d003               	bne +
  1111  64b2 824701             	brl @copy
  1112  64b5 d406d404           +	+PUSH32 d1
  1113  64b9 d416d414           	+PUSH32 d5
  1114  64bd d41ad418           	+PUSH32 d6
  1115  64c1 d432d430           	+PUSH32 a4
  1116  64c5 a506               	lda d1+2
  1117  64c7 1003               	bpl +
  1118  64c9 829b00             	brl @shrink
  1119  64cc a01000b7388524c8...+	+LDD32 D_PRGEND, a1
  1120  64d9 18a52465048524a5...	+ADD32 d1, a1
  1121  64e6 18a5246902048524...	+ADDI32 2+1024, a1
  1122  64f5 a00c00b7388540c8...	+LDD32 D_MEMTOP, t0
  1123  6502 a526c542d004a524...	+CMP32 t0, a1
  1124  650c 9006               	bcc +
  1125  650e a901004c681c       	+ERROR E_OM
  1126  6514 a5308520a5328522   +	+MOV32 a4, a0			; the rest of the program moves up
  1127  651c 18a52065108520a5...	+ADD32 d4, a0
  1128  6529 a01000b7388524c8...	+LDD32 D_PRGEND, a1
  1129  6536 18a5246902008524...	+ADDI32 2, a1
  1130  6545 a5048514a5068516   	+MOV32 d1, d5
  1131  654d a5248504a5268506   	+MOV32 a1, d1
  1132  6555 38a504e5208504a5...	+SUB32 a0, d1
  1133  6562 205a0c             	jsr moveup
  1134  6565 8056               	bra @moved
  1135                          @shrink:
  1136  6567 a5308524a5328526   	+MOV32 a4, a1			; the rest of the program moves down
  1137  656f 18a52465108524a5...	+ADD32 d4, a1
  1138  657c a5308528a532852a   	+MOV32 a4, a2
  1139  6584 18a52865148528a5...	+ADD32 d5, a2
  1140  6591 a01000b7388504c8...	+LDD32 D_PRGEND, d1
  1141  659e 18a5046902008504...	+ADDI32 2, d1
  1142  65ad 38a504e5248504a5...	+SUB32 a1, d1
  1143  65ba 20320c             	jsr movedown
  1144                          @moved:
  1145  65bd 688530688532       	+POP32 a4
  1146  65c3 68851868851a       	+POP32 d6
  1147  65c9 688514688516       	+POP32 d5
  1148  65cf 688504688506       	+POP32 d1
  1149  65d5 a01000b7388540c8...	+LDD32 D_PRGEND, t0
  1150  65e2 18a54065048540a5...	+ADD32 d1, t0
  1151  65ef a01000a5409738c8...	+STD32 t0, D_PRGEND
  1152                          @copy:
  1153  65fc a514               	lda d5
  1154  65fe 8730               	sta [a4]
  1155  6600 18a53869fa028540...	+LEAD D_CRUNCH-LH, t0		; D_CRUNCH to LH(A4), D6 bytes
  1156  660f a518               	lda d6
  1157  6611 18                 	clc
  1158  6612 690600             	adc #LH
  1159  6615 8544               	sta t1
  1160  6617 a00600             	ldy #LH
  1161  661a e220               	+A8
  1162  661c b740               -	lda [t0],y
  1163  661e 9730               	sta [a4],y
  1164  6620 c8                 	iny
  1165  6621 c444               	cpy t1
  1166  6623 d0f7               	bne -
  1167  6625 a518               	lda d6				; LH + an odd length: there's a padding byte
  1168  6627 4a                 	lsr
  1169  6628 9004               	bcc +
  1170  662a a900               	lda #0
  1171  662c 9730               	sta [a4],y
  1172  662e c220               +	+A16
  1173  6630 60                 	rts

; ******** Source: b816.a
    30                          	; PRINT USING, RENUM

; ******** Source: b816pack.a
     1                          ; IML BASIC 65816: module pack (see docs/basic816.md)
     2                          	!al
     3                          	!rl
     4                          ; basic.s sections "MLIST, INGEST" and "PACK, UNPACK" (which also hold the big ellipses,
     5                          ; DRAWTEXT and TEXTWIDTH)
     6                          
     7                          ; ---------------------------------------------------------------- MLIST, INGEST
     8                          
     9                          ; is [A1, A1+D4) somewhere a pack or listing can go: RAM from $10000 up to the video
    10                          ; memory, and not in BASIC's own block? Illegal function call if not. keeps everything
    11                          memrange:
    12  6631 204366             	jsr pk_inblk
    13  6634 a542c91700d005a5...	+CMPI32 BASTOP+1,t0		; ends above BASTOP (the file buffers)?
    14  6640 b04a               	bcs pk_fc
    15  6642 60                 	rts
    16                          
    17                          ; [A1, A1+D4) at or above DEF_LOMEM and not in the block (else Illegal function call).
    18                          ; t0 = A1+D4 afterwards. keeps everything else
    19                          pk_inblk:
    20  6643 a526c90100d005a5...	+CMPI32 DEF_LOMEM,a1
    21  664f 903b               	bcc pk_fc
    22  6651 18                 	clc
    23  6652 a524               	lda a1
    24  6654 6510               	adc d4
    25  6656 8540               	sta t0
    26  6658 a526               	lda a1+2
    27  665a 6512               	adc d4+2
    28  665c 8542               	sta t0+2
    29  665e a00800b7388544c8...	+LDD32 D_HIMEM,t1
    30  666b e644d002e646       	+INC32 t1			; the block is [LOMEM, HIMEM+1)
    31  6671 a526c546d004a524...	+CMP32 t1,a1
    32  667b b00e               	bcs @ok				; starts above it
    33  667d a542c53ad004a540...	+CMP32 a6,t0
    34  6687 f002               	beq @ok
    35  6689 b001               	bcs pk_fc			; ends inside or above its start
    36                          @ok:
    37  668b 60                 	rts
    38                          pk_fc:
    39  668c a906004c681c       	+ERROR E_FC
    40                          
    41                          ; A0 = A0 + the word at (A0): the next line
    42                          pk_nxt:
    43  6692 a720               	lda [a0]
    44  6694 18                 	clc
    45  6695 6520               	adc a0
    46  6697 8520               	sta a0
    47  6699 9002               	bcc @r
    48  669b e622               	inc a0+2
    49                          @r:
    50  669d 60                 	rts
    51                          
    52                          ; MLIST address: the program listing (as LIST shows it, each line ending with a line
    53                          ; feed) at address, then a zero byte. Says how long that is, the zero included
    54                          st_mlist:
    55  669e 209d7f             	jsr evaladdr
    56  66a1 a5048524a5068526   	+MOV32 d1,a1
    57  66a9 a90100             	lda #1				; the length: the zero, and every line with its line feed
    58  66ac 8510               	sta d4
    59  66ae 6412               	stz d4+2
    60  66b0 206667             	jsr pk_first
    61                          @n:
    62  66b3 a720               	lda [a0]
    63  66b5 f015               	beq @ne
    64  66b7 20f417             	jsr linelen
    65  66ba 38                 	sec				; + 1
    66  66bb a510               	lda d4
    67  66bd 6500               	adc d0
    68  66bf 8510               	sta d4
    69  66c1 a512               	lda d4+2
    70  66c3 6502               	adc d0+2
    71  66c5 8512               	sta d4+2
    72  66c7 209266             	jsr pk_nxt
    73  66ca 80e7               	bra @n
    74                          @ne:
    75  66cc 203166             	jsr memrange
    76  66cf d412d410           	+PUSH32 d4
    77  66d3 d426d424           	+PUSH32 a1
    78  66d7 a0d007a5249738c8...	+STD32 a1,D_OUTPTR		; putc writes there now
    79  66e4 206667             	jsr pk_first
    80                          @l:
    81  66e7 a720               	lda [a0]
    82  66e9 f008               	beq @e
    83  66eb 20c518             	jsr listline
    84  66ee 209266             	jsr pk_nxt
    85  66f1 80f4               	bra @l
    86                          @e:
    87  66f3 a0d007b7388520c8...	+LDD32 D_OUTPTR,a0
    88  6700 e220               	+A8
    89  6702 a900               	lda #0
    90  6704 8720               	sta [a0]
    91  6706 c220               	+A16
    92  6708 a0d007a900009738...	+CLRD32 D_OUTPTR		; back on the screen
    93  6714 20f00d             	jsr pstr
    94  6717 4c69737465642000   	!tx "Listed ",0
    95  671f 688514688516       	+POP32 d5
    96  6725 688510688512       	+POP32 d4
    97                          	; fall into pk_tail
    98                          
    99                          ; print D4 as pdechex does, then " bytes at $" and D5 in 6 hex digits, a new line
   100                          pk_tail:
   101  672b d416d414           	+PUSH32 d5
   102  672f a5108504a5128506   	+MOV32 d4,d1
   103  6737 20656a             	jsr pdechex
   104  673a 20f00d             	jsr pstr
   105  673d 2062797465732061...	!tx " bytes at $",0
   106  6749 688504688506       	+POP32 d1
   107  674f a90600             	lda #6
   108  6752 205867             	jsr pk_hex
   109  6755 4cd30d             	jmp crlf
   110                          
   111                          ; print D1 in hex, at least A digits
   112                          pk_hex:
   113  6758 8508               	sta d2
   114  675a 640a               	stz d2+2
   115  675c 64006402           	+CLR32 d0
   116  6760 20ed87             	jsr hextext
   117  6763 4c1f0e             	jmp puts
   118                          
   119                          ; A0 = the first line (D_SIZE(A6))
   120                          pk_first:
   121  6766 a90040             	lda #D_SIZE
   122  6769 a22000             	ldx #a0
   123                          	; fall into pk_lea
   124                          
   125                          ; the pseudo register at X = A6 + A
   126                          pk_lea:
   127  676c 18                 	clc
   128  676d 6538               	adc a6
   129  676f 9500               	sta 0,x
   130  6771 a53a               	lda a6+2
   131  6773 690000             	adc #0
   132  6776 9502               	sta 2,x
   133  6778 60                 	rts
   134                          
   135                          ; INGEST address: the text at address, up to a zero byte, is merged into the program a
   136                          ; line at a time, as if it had been typed: a numbered line goes in (replacing one with
   137                          ; that number), a number on its own deletes that line. Blank lines are skipped; lines
   138                          ; end with a line feed, a carriage return, or both. The variables are cleared afterwards
   139                          st_ingest:
   140  6779 209d7f             	jsr evaladdr
   141  677c a5048528a506852a   	+MOV32 d1,a2
   142  6784 a5048520a5068522   	+MOV32 d1,a0			; find the end
   143                          @z:
   144  678c a522c92000d005a5...	+CMPI32 X1CEND,a0
   145  6798 9003               	bcc @z1
   146  679a 4c8c66             	jmp pk_fc			; no zero before the end of memory
   147                          @z1:
   148  679d a720               	lda [a0]
   149  679f e620d002e622       	+INC32 a0
   150  67a5 29ff00             	and #$00ff
   151  67a8 d0e2               	bne @z
   152  67aa a5208510a5228512   	+MOV32 a0,d4
   153  67b2 38a510e5288510a5...	+SUB32 a2,d4			; its length (with the zero)
   154  67bf a5288524a52a8526   	+MOV32 a2,a1
   155  67c7 204366             	jsr pk_inblk			; it mustn't be where the program goes (or in low memory)
   156  67ca a0d407a5289738c8...	+STD32 a2,D_INGP
   157  67d7 a0d807a900009738...	+CLRD32 D_INGN
   158  67e3 a0dc07a900009738...	+CLRD32 D_INGL
   159                          @line:
   160  67ef a0dc07             	ldy #D_INGL
   161  67f2 20cc69             	jsr pk_incd
   162  67f5 a0d407b7388528c8...	+LDD32 D_INGP,a2
   163                          @sp:
   164  6802 a728               	lda [a2]			; leading spaces and tabs
   165  6804 29ff00             	and #$00ff
   166  6807 c92000             	cmp #' '
   167  680a f005               	beq @sk
   168  680c c90900             	cmp #9
   169  680f d008               	bne @se
   170                          @sk:
   171  6811 e628d002e62a       	+INC32 a2
   172  6817 80e9               	bra @sp
   173                          @se:
   174  6819 c90000             	cmp #0
   175  681c d003               	bne @s1
   176  681e 4c5469             	jmp @done
   177                          @s1:
   178  6821 c90d00             	cmp #13
   179  6824 f005               	beq @e1				; a blank line
   180  6826 c90a00             	cmp #10
   181  6829 d003               	bne @s2
   182                          @e1:
   183  682b 4c2269             	jmp @eol
   184                          @s2:
   185                          	; the line, up to its end, into a temporary copy (tabs made spaces)
   186  682e a00000             	ldy #0
   187                          @ll:
   188  6831 b728               	lda [a2],y
   189  6833 29ff00             	and #$00ff
   190  6836 f013               	beq @le
   191  6838 c90d00             	cmp #13
   192  683b f00e               	beq @le
   193  683d c90a00             	cmp #10
   194  6840 f009               	beq @le
   195  6842 c8                 	iny
   196  6843 d0ec               	bne @ll				; (65536 or more: too long)
   197                          @ls:
   198  6845 a914004c681c       	+ERROR E_LL
   199                          @le:
   200  684b c0ffff             	cpy #$ffff
   201  684e f0f5               	beq @ls				; (with the zero, more than 65535)
   202  6850 840c               	sty d3
   203  6852 640e               	stz d3+2
   204  6854 c8                 	iny
   205  6855 8400               	sty d0
   206  6857 6402               	stz d0+2
   207  6859 d42ad428           	+PUSH32 a2
   208  685d d40ed40c           	+PUSH32 d3
   209  6861 20d47a             	jsr talloc			; -> A0
   210  6864 68850c68850e       	+POP32 d3
   211  686a 68852868852a       	+POP32 a2
   212  6870 a5208534a5228536   	+MOV32 a0,a5
   213  6878 a00000             	ldy #0
   214  687b e220               	+A8
   215                          @cl:
   216  687d c40c               	cpy d3
   217  687f f00d               	beq @ce
   218  6881 b728               	lda [a2],y
   219  6883 c909               	cmp #9
   220  6885 d002               	bne @cs
   221  6887 a920               	lda #' '
   222                          @cs:
   223  6889 9720               	sta [a0],y
   224  688b c8                 	iny
   225  688c 80ef               	bra @cl
   226                          @ce:
   227  688e a900               	lda #0
   228  6890 9720               	sta [a0],y
   229  6892 c220               	+A16
   230  6894 18a528650c8528a5...	+ADD32 d3,a2
   231  68a1 a0d407a5289738c8...	+STD32 a2,D_INGP		; (at the end of this line)
   232  68ae a73429ff00         	+GETC a5
   233  68b3 8500               	sta d0
   234  68b5 6402               	stz d0+2
   235  68b7 20d30f             	jsr isdigit
   236  68ba 9003               	bcc @dg
   237  68bc 4c7369             	jmp @nonum
   238                          @dg:
   239                          	; the same as a line typed in
   240  68bf 205b05             	jsr linenum
   241  68c2 a500851ca502851e   	+MOV32 d0,d7
   242  68ca 207a0f             	jsr skipsp
   243  68cd a90003             	lda #D_CRUNCH
   244  68d0 a22400             	ldx #a1
   245  68d3 206c67             	jsr pk_lea
   246  68d6 20f410             	jsr crunch
   247  68d9 a5248518a526851a   	+MOV32 a1,d6
   248  68e1 a90003             	lda #D_CRUNCH
   249  68e4 a22000             	ldx #a0
   250  68e7 206c67             	jsr pk_lea
   251  68ea 38a518e5208518a5...	+SUB32 a0,d6
   252  68f7 a51ac90000d005a5...	+CMPI32 1,d6
   253  6903 d004               	bne @ins
   254  6905 6418641a           	+CLR32 d6			; just a number: delete that line
   255                          @ins:
   256  6909 20170b             	jsr edit_line
   257  690c 20b20c             	jsr clear_all
   258  690f a0d807             	ldy #D_INGN
   259  6912 20cc69             	jsr pk_incd
   260  6915 a0d407b7388528c8...	+LDD32 D_INGP,a2
   261                          @eol:
   262  6922 a728               	lda [a2]			; past the line end: CR, LF or CR LF
   263  6924 29ff00             	and #$00ff
   264  6927 f02b               	beq @done
   265  6929 e628d002e62a       	+INC32 a2
   266  692f c90d00             	cmp #13
   267  6932 d010               	bne @nx
   268  6934 a728               	lda [a2]
   269  6936 29ff00             	and #$00ff
   270  6939 c90a00             	cmp #10
   271  693c d006               	bne @nx
   272  693e e628d002e62a       	+INC32 a2
   273                          @nx:
   274  6944 a0d407a5289738c8...	+STD32 a2,D_INGP
   275  6951 4cef67             	jmp @line
   276                          @done:
   277  6954 20db69             	jsr pk_clr
   278  6957 20f00d             	jsr pstr
   279  695a 496e676573746564...	!tx "Ingested ",0
   280  6964 a0d807b7388504c8...	+LDD32 D_INGN,d1
   281  6971 8078               	bra pk_lines
   282                          @nonum:
   283  6973 20db69             	jsr pk_clr
   284  6976 20f00d             	jsr pstr
   285  6979 4c696e652000       	!tx "Line ",0
   286  697f 64006402           	+CLR32 d0
   287  6983 a0dc07b7388504c8...	+LDD32 D_INGL,d1
   288  6990 20c90e             	jsr pint
   289  6993 20f00d             	jsr pstr
   290  6996 206f662074686520...	!tx " of the text has no line number: ",0
   291  69b8 a5348520a5368522   	+MOV32 a5,a0
   292  69c0 201f0e             	jsr puts
   293  69c3 20d30d             	jsr crlf
   294  69c6 a900004c681c       	+ERROR E_SN
   295                          
   296                          ; the long at D_x(A6) (Y = x) plus one
   297                          pk_incd:
   298  69cc b738               	lda [a6],y
   299  69ce 1a                 	inc
   300  69cf 9738               	sta [a6],y
   301  69d1 d007               	bne @r
   302  69d3 c8                 	iny
   303  69d4 c8                 	iny
   304  69d5 b738               	lda [a6],y
   305  69d7 1a                 	inc
   306  69d8 9738               	sta [a6],y
   307                          @r:
   308  69da 60                 	rts
   309                          
   310                          ; the program has changed: clear the variables, can't CONTinue
   311                          pk_clr:
   312  69db 20b20c             	jsr clear_all
   313  69de a04000a900009738...	+CLRD32 D_CONTPTR
   314  69ea 60                 	rts
   315                          
   316                          ; print D1 (unsigned), then " lines", a new line, and back to Ready
   317                          pk_lines:
   318  69eb 64006402           	+CLR32 d0
   319  69ef 20c90e             	jsr pint
   320  69f2 20f00d             	jsr pstr
   321  69f5 206c696e65730d00   	!tx " lines",13,0
   322  69fd 4c3704             	jmp ready			; (the program has changed: anything running stops)
   323                          
   324                          ; ---------------------------------------------------------------- PACK, UNPACK
   325                          
   326                          ; a big endian long at A0 (any address) -> D0, A0 after it
   327                          getlong:
   328  6a00 a00200             	ldy #2
   329  6a03 b720               	lda [a0],y
   330  6a05 eb                 	xba
   331  6a06 8500               	sta d0
   332  6a08 a720               	lda [a0]
   333  6a0a eb                 	xba
   334  6a0b 8502               	sta d0+2
   335  6a0d 18a5206904008520...	+ADDI32 4,a0
   336  6a1c 60                 	rts
   337                          ; D0 as a big endian long at A1 (any address), A1 after it. keeps D0
   338                          putlong:
   339  6a1d a502               	lda d0+2
   340  6a1f eb                 	xba
   341  6a20 8724               	sta [a1]
   342  6a22 a00200             	ldy #2
   343  6a25 a500               	lda d0
   344  6a27 eb                 	xba
   345  6a28 9724               	sta [a1],y
   346  6a2a 18a5246904008524...	+ADDI32 4,a1
   347  6a39 60                 	rts
   348                          
   349                          ; the sum of D1 bytes at A0 -> D0 (a byte sum: the same whichever way round the words
   350                          ; and longs are). changes A0, D1
   351                          cksum:
   352  6a3a 64006402           	+CLR32 d0
   353  6a3e a00000             	ldy #0
   354                          @l:
   355  6a41 a5040506           	+TST32 d1
   356  6a45 f01d               	beq @r
   357  6a47 b720               	lda [a0],y
   358  6a49 29ff00             	and #$00ff
   359  6a4c 18                 	clc
   360  6a4d 6500               	adc d0
   361  6a4f 8500               	sta d0
   362  6a51 9002               	bcc @n
   363  6a53 e602               	inc d0+2
   364                          @n:
   365  6a55 c8                 	iny
   366  6a56 d002               	bne @d
   367  6a58 e622               	inc a0+2			; on to the next 64K
   368                          @d:
   369  6a5a a504d002c606c604   	+DEC32 d1
   370  6a62 80dd               	bra @l
   371                          @r:
   372  6a64 60                 	rts
   373                          
   374                          ; print D1 as decimal, then " ($hex)"
   375                          pdechex:
   376  6a65 d406d404           	+PUSH32 d1
   377  6a69 64006402           	+CLR32 d0
   378  6a6d 20c90e             	jsr pint
   379  6a70 20f00d             	jsr pstr
   380  6a73 20282400           	!tx " ($",0
   381  6a77 688504688506       	+POP32 d1
   382  6a7d a90100             	lda #1
   383  6a80 205867             	jsr pk_hex
   384  6a83 a92900             	lda #')'
   385  6a86 8500               	sta d0
   386  6a88 4c360d             	jmp putc
   387                          
   388                          ; one line header from A0 to A1 with its words and long the other way round (A0 = A1
   389                          ; is fine): little endian <-> big endian. -> X = the length word as it was at A0, A =
   390                          ; that word swapped
   391                          pk_swl:
   392  6a8b a00400             	ldy #4
   393  6a8e b720               	lda [a0],y
   394  6a90 eb                 	xba
   395  6a91 48                 	pha
   396  6a92 a00200             	ldy #2
   397  6a95 b720               	lda [a0],y
   398  6a97 eb                 	xba
   399  6a98 a00400             	ldy #4
   400  6a9b 9724               	sta [a1],y			; (the high and low words change places too)
   401  6a9d 68                 	pla
   402  6a9e a00200             	ldy #2
   403  6aa1 9724               	sta [a1],y
   404  6aa3 a720               	lda [a0]
   405  6aa5 aa                 	tax
   406  6aa6 eb                 	xba
   407  6aa7 8724               	sta [a1]
   408  6aa9 60                 	rts
   409                          
   410                          ; the line headers from A0 to A1 (the text is already there), up to the zero word.
   411                          ; Carry set: A0 is little endian (PACK); clear: A0 is big endian (UNPACK). A0 ends at
   412                          ; the zero word
   413                          pk_conv:
   414  6aaa 08                 	php
   415                          @l:
   416  6aab a720               	lda [a0]
   417  6aad f01e               	beq @d
   418  6aaf 208b6a             	jsr pk_swl
   419  6ab2 28                 	plp
   420  6ab3 08                 	php
   421  6ab4 9001               	bcc @a
   422  6ab6 8a                 	txa
   423                          @a:
   424  6ab7 48                 	pha
   425  6ab8 18                 	clc
   426  6ab9 6520               	adc a0
   427  6abb 8520               	sta a0
   428  6abd 9002               	bcc @b
   429  6abf e622               	inc a0+2
   430                          @b:
   431  6ac1 68                 	pla
   432  6ac2 18                 	clc
   433  6ac3 6524               	adc a1
   434  6ac5 8524               	sta a1
   435  6ac7 90e2               	bcc @l
   436  6ac9 e626               	inc a1+2
   437  6acb 80de               	bra @l
   438                          @d:
   439  6acd 28                 	plp
   440  6ace 60                 	rts
   441                          
   442                          ; PACK address: the program, packed (see PACKVER) at address
   443                          st_pack:
   444  6acf 209d7f             	jsr evaladdr
   445  6ad2 a5048524a5068526   	+MOV32 d1,a1			; where
   446  6ada 20036b             	jsr pklen
   447                          	; it has to be in RAM, not in the stack's low memory, not in BASIC's own block
   448  6add 203166             	jsr memrange
   449  6ae0 d426d424           	+PUSH32 a1
   450  6ae4 20446b             	jsr packto
   451  6ae7 688514688516       	+POP32 d5
   452  6aed 20f00d             	jsr pstr
   453  6af0 5061636b65642000   	!tx "Packed ",0
   454  6af8 4c2b67             	jmp pk_tail
   455                          pk_sig:
   456  6afb 494d4c4250524f47   	!tx "IMLBPROG"
   457                          
   458                          ; D3.L = the program's lines' length (with the zero word), D4.L = the length of a pack of
   459                          ; them. Keeps the rest
   460                          pklen:
   461  6b03 a01000b738850cc8...	+LDD32 D_PRGEND,d3
   462  6b10 18a50c6902c0850c...	+ADDI32 2-D_SIZE,d3
   463  6b1f 38a50ce538850ca5...	+SUB32 a6,d3
   464  6b2c a50c8510a50e8512   	+MOV32 d3,d4
   465  6b34 18a5106914008510...	+ADDI32 PK_HDR,d4
   466  6b43 60                 	rts
   467                          
   468                          ; pack the program (D3 from pklen) at A1: the header, then the lines, their headers big
   469                          ; endian as the 68000 has them. Keeps D3-D7/A2-A6
   470                          packto:
   471  6b44 d426d424           	+PUSH32 a1
   472  6b48 a00600             	ldy #6
   473                          @s:
   474  6b4b b9fb6a             	lda pk_sig,y
   475  6b4e 9724               	sta [a1],y
   476  6b50 88                 	dey
   477  6b51 88                 	dey
   478  6b52 10f7               	bpl @s
   479  6b54 18a5246908008524...	+ADDI32 8,a1
   480  6b63 a901008500a90000...	+LDI32 PACKVER,d0
   481  6b6d 201d6a             	jsr putlong
   482  6b70 a50c8500a50e8502   	+MOV32 d3,d0
   483  6b78 201d6a             	jsr putlong
   484  6b7b 206667             	jsr pk_first
   485  6b7e a50c8504a50e8506   	+MOV32 d3,d1
   486  6b86 203a6a             	jsr cksum
   487  6b89 201d6a             	jsr putlong
   488  6b8c 206667             	jsr pk_first			; the lines
   489  6b8f a50c8500a50e8502   	+MOV32 d3,d0
   490  6b97 20147b             	jsr copyb
   491                          	; their headers big endian, as the 68000 has them
   492  6b9a a301               	lda 1,s
   493  6b9c 8524               	sta a1
   494  6b9e a303               	lda 3,s
   495  6ba0 8526               	sta a1+2
   496  6ba2 18a5246914008524...	+ADDI32 PK_HDR,a1
   497  6bb1 206667             	jsr pk_first
   498  6bb4 38                 	sec
   499  6bb5 20aa6a             	jsr pk_conv
   500  6bb8 68                 	pla
   501  6bb9 68                 	pla
   502  6bba 60                 	rts
   503                          
   504                          ; UNPACK address: replace the program with the one packed at address (the variables
   505                          ; are cleared). Everything is checked before the program is touched
   506                          st_unpack:
   507  6bbb 209d7f             	jsr evaladdr
   508  6bbe a5048528a506852a   	+MOV32 d1,a2			; the pack
   509  6bc6 a90000851ca92000...	+LDI32 X1CEND,d7		; (it can be anywhere in memory)
   510  6bd0 20eb6b             	jsr unpackfrom
   511  6bd3 20f00d             	jsr pstr
   512  6bd6 556e7061636b6564...	!tx "Unpacked ",0
   513  6be0 a5148504a5168506   	+MOV32 d5,d1
   514  6be8 4ceb69             	jmp pk_lines
   515                          
   516                          ; replace the program with the pack at A2, which can't go past D7 (the variables are
   517                          ; cleared, the files closed) -> D5.L = the lines. Everything is checked before the program
   518                          ; is touched: Not a packed program, Packed by another BASIC version, Out of memory
   519                          unpackfrom:
   520  6beb a5288500a52a8502   	+MOV32 a2,d0
   521  6bf3 18a5006914008500...	+ADDI32 PK_HDR,d0
   522  6c02 a502c51ed004a500...	+CMP32 d7,d0
   523  6c0c f002               	beq +
   524  6c0e b03c               	bcs @np
   525                          +
   526  6c10 a00600             	ldy #6
   527                          @s:
   528  6c13 b728               	lda [a2],y
   529  6c15 d9fb6a             	cmp pk_sig,y
   530  6c18 d032               	bne @np
   531  6c1a 88                 	dey
   532  6c1b 88                 	dey
   533  6c1c 10f5               	bpl @s
   534  6c1e a5288520a52a8522   	+MOV32 a2,a0
   535  6c26 18a5206908008520...	+ADDI32 8,a0
   536  6c35 20006a             	jsr getlong
   537  6c38 a502c90000d005a5...	+CMPI32 PACKVER,d0
   538  6c44 f012               	beq @v
   539  6c46 a91f004c681c       	+ERROR E_PV
   540                          @np:
   541  6c4c a91e004c681c       	+ERROR E_NP
   542                          @om:
   543  6c52 a901004c681c       	+ERROR E_OM
   544                          @v:
   545  6c58 20006a             	jsr getlong
   546  6c5b a500850ca502850e   	+MOV32 d0,d3			; the lines' length
   547  6c63 20006a             	jsr getlong
   548  6c66 a5008510a5028512   	+MOV32 d0,d4			; their checksum
   549                          	; a sensible length that fits (with room to spare) in this block
   550  6c6e a50ec90000d005a5...	+CMPI32 2,d3			; (2: an empty program, just the zero word)
   551  6c7a 90d0               	bcc @np
   552  6c7c a50c               	lda d3
   553  6c7e 4a                 	lsr
   554  6c7f b0cb               	bcs @np
   555  6c81 a5288500a52a8502   	+MOV32 a2,d0
   556  6c89 18a5006914008500...	+ADDI32 PK_HDR,d0
   557  6c98 18a500650c8500a5...	+ADD32 d3,d0
   558  6ca5 a502c51ed004a500...	+CMP32 d7,d0
   559  6caf f002               	beq +
   560  6cb1 b099               	bcs @np
   561                          +
   562  6cb3 a90044             	lda #D_SIZE+1024
   563  6cb6 a22000             	ldx #a0
   564  6cb9 206c67             	jsr pk_lea
   565  6cbc 18a520650c8520a5...	+ADD32 d3,a0
   566  6cc9 a00c00b7388540c8...	+LDD32 D_MEMTOP,t0
   567  6cd6 a522c542d004a520...	+CMP32 t0,a0
   568  6ce0 9003               	bcc @o1
   569  6ce2 4c526c             	jmp @om
   570                          @o1:
   571  6ce5 20156e             	jsr pk_pkl			; A0 = the pack's lines
   572  6ce8 a50c8504a50e8506   	+MOV32 d3,d1
   573  6cf0 203a6a             	jsr cksum
   574  6cf3 a502c512d004a500...	+CMP32 d4,d0
   575  6cfd f003               	beq @c1
   576  6cff 4c4c6c             	jmp @np
   577                          @c1:
   578                          	; the lines: each one's length is even and big enough, the numbers go up, the
   579                          	; text ends with a zero, and the zero word comes right at the end
   580  6d02 20156e             	jsr pk_pkl			; this line
   581  6d05 a520852ca522852e   	+MOV32 a0,a3
   582  6d0d 18a52c650c852ca5...	+ADD32 d3,a3
   583  6d1a 38a52ce90200852c...	+SUBI32 2,a3			; where the zero word has to be
   584  6d29 64146416           	+CLR32 d5			; lines
   585  6d2d 6418641a           	+CLR32 d6			; the next number has to be at least this
   586                          @ln:
   587  6d31 a720               	lda [a0]			; the length (big endian)
   588  6d33 eb                 	xba
   589  6d34 8500               	sta d0
   590  6d36 6402               	stz d0+2
   591  6d38 a500               	lda d0				; (xba sets Z from 8 bits only)
   592  6d3a d003               	bne @nz
   593  6d3c 4cc86d             	jmp @end
   594                          @nz:
   595  6d3f 4a                 	lsr
   596  6d40 b072               	bcs @np2
   597  6d42 a500               	lda d0
   598  6d44 c90700             	cmp #LH+1
   599  6d47 906b               	bcc @np2
   600  6d49 a5208524a5228526   	+MOV32 a0,a1
   601  6d51 18a52465008524a5...	+ADD32 d0,a1			; the next line
   602  6d5e a526c52ed004a524...	+CMP32 a3,a1
   603  6d68 f002               	beq @in
   604  6d6a b048               	bcs @np2
   605                          @in:
   606  6d6c a00200             	ldy #2				; the number (big endian)
   607  6d6f b720               	lda [a0],y
   608  6d71 eb                 	xba
   609  6d72 8506               	sta d1+2
   610  6d74 a00400             	ldy #4
   611  6d77 b720               	lda [a0],y
   612  6d79 eb                 	xba
   613  6d7a 8504               	sta d1
   614  6d7c a506c9ffffd005a5...	+CMPI32 DIRECT,d1
   615  6d88 b02a               	bcs @np2
   616  6d8a a506c51ad004a504...	+CMP32 d6,d1
   617  6d94 901e               	bcc @np2
   618  6d96 a5048518a506851a   	+MOV32 d1,d6
   619  6d9e e618d002e61a       	+INC32 d6
   620  6da4 a400               	ldy d0				; the text's zero (or the padding after it)
   621  6da6 88                 	dey
   622  6da7 88                 	dey
   623  6da8 b720               	lda [a0],y
   624  6daa 8900ff             	bit #$ff00
   625  6dad f008               	beq @zok
   626  6daf 89ff00             	bit #$00ff
   627  6db2 f003               	beq @zok
   628                          @np2:
   629  6db4 4c4c6c             	jmp @np
   630                          @zok:
   631  6db7 e614d002e616       	+INC32 d5
   632  6dbd a5248520a5268522   	+MOV32 a1,a0
   633  6dc5 4c316d             	jmp @ln
   634                          @end:
   635  6dc8 a522c52ed004a520...	+CMP32 a3,a0
   636  6dd2 d0e0               	bne @np2
   637                          	; all good: in it goes
   638  6dd4 d416d414           	+PUSH32 d5
   639  6dd8 20156e             	jsr pk_pkl
   640  6ddb a90040             	lda #D_SIZE
   641  6dde a22400             	ldx #a1
   642  6de1 206c67             	jsr pk_lea
   643  6de4 a50c8500a50e8502   	+MOV32 d3,d0
   644  6dec 205258             	jsr movebytes
   645  6def 206667             	jsr pk_first			; the headers little endian
   646  6df2 a5208524a5228526   	+MOV32 a0,a1
   647  6dfa 18                 	clc
   648  6dfb 20aa6a             	jsr pk_conv
   649  6dfe a01000a5209738c8...	+STD32 a0,D_PRGEND		; (the zero word)
   650  6e0b 20db69             	jsr pk_clr
   651  6e0e 688514688516       	+POP32 d5
   652  6e14 60                 	rts
   653                          
   654                          ; A0 = the pack's lines (A2 + PK_HDR)
   655                          pk_pkl:
   656  6e15 a5288520a52a8522   	+MOV32 a2,a0
   657  6e1d 18a5206914008520...	+ADDI32 PK_HDR,a0
   658  6e2c 60                 	rts
   659                          
   660                          ; ---------------------------------------------------------------- big ellipses
   661                          
   662                          ; FACC (or FARG) = ((the long at X) op (the long at Y)) / 2, op: carry clear +, set -;
   663                          ; then stored at D_xxx(A6), A = xxx
   664                          pk_eh:
   665  6e2d 48                 	pha
   666  6e2e 08                 	php
   667  6e2f 5a                 	phy
   668  6e30 20546e             	jsr pk_ldx
   669  6e33 203f71             	jsr bf_ldi
   670  6e36 fa                 	plx
   671  6e37 20546e             	jsr pk_ldx
   672  6e3a 204471             	jsr bf_argi
   673  6e3d a20400             	ldx #FP_ADD-FP_INIT
   674  6e40 28                 	plp
   675  6e41 9001               	bcc @a
   676  6e43 e8                 	inx				; FP_SUB
   677                          @a:
   678  6e44 209471             	jsr pk_fx
   679  6e47 208871             	jsr bf_half
   680  6e4a 68                 	pla
   681  6e4b a22c00             	ldx #a3
   682  6e4e 206c67             	jsr pk_lea
   683  6e51 4c7071             	jmp bf_st
   684                          
   685                          ; D1 = the pseudo register at X
   686                          pk_ldx:
   687  6e54 b500               	lda 0,x
   688  6e56 8504               	sta d1
   689  6e58 b502               	lda 2,x
   690  6e5a 8506               	sta d1+2
   691  6e5c 60                 	rts
   692                          
   693                          ; A1-A4 = the four D_E.. addresses from pk_etab+Y (Y = 0 rows, 8 columns)
   694                          pk_ld4:
   695  6e5d a22400             	ldx #a1
   696                          @l:
   697  6e60 b9726e             	lda pk_etab,y
   698  6e63 206c67             	jsr pk_lea
   699  6e66 c8                 	iny
   700  6e67 c8                 	iny
   701  6e68 e8                 	inx
   702  6e69 e8                 	inx
   703  6e6a e8                 	inx
   704  6e6b e8                 	inx
   705  6e6c e03400             	cpx #a1+16
   706  6e6f d0ef               	bne @l
   707  6e71 60                 	rts
   708                          pk_etab:
   709  6e72 a007b8079407ac07   	!word D_ECY, D_EB, D_ECX, D_EA	; rows
   710  6e7a 9407ac07a007b807   	!word D_ECX, D_EA, D_ECY, D_EB	; columns
   711                          
   712                          ; is the loop over: the pseudo register at X (not negative) >= A (the screen size), or
   713                          ; greater than D0 (signed)? carry set if so
   714                          pk_lim:
   715  6e82 8540               	sta t0
   716  6e84 b502               	lda 2,x
   717  6e86 d016               	bne @y
   718  6e88 b500               	lda 0,x
   719  6e8a c540               	cmp t0
   720  6e8c b010               	bcs @y
   721  6e8e 38                 	sec
   722  6e8f a500               	lda d0
   723  6e91 f500               	sbc 0,x
   724  6e93 a502               	lda d0+2
   725  6e95 f502               	sbc 2,x
   726  6e97 5003               	bvc @v
   727  6e99 490080             	eor #$8000
   728                          @v:
   729  6e9c 0a                 	asl				; carry = the sign of D0 - it
   730  6e9d 60                 	rts
   731                          @y:
   732  6e9e 38                 	sec
   733  6e9f 60                 	rts
   734                          
   735                          ; an ellipse in the rectangle D2-D5 (in order) more than 512 pixels across: worked out a
   736                          ; row (and, for the outline, a column) at a time on the screen, with floats. D6 = fill
   737                          ; (stack, after the pushes: D2 at 1,s, D3 5, D4 9, D5 13, D6 17, D7 21)
   738                          bigellipse:
   739  6ea0 a50ac512d004a508...	+CMP32 d4,d2
   740  6eaa d003               	bne @w
   741  6eac 4cee44             	jmp dline			; no width: a line (D4 = D2 already)
   742                          @w:
   743  6eaf a50ec516d004a50c...	+CMP32 d5,d3
   744  6eb9 d003               	bne @h
   745  6ebb 4c4244             	jmp hline			; no height
   746                          @h:
   747  6ebe d41ed41c           	+PUSH32 d7
   748  6ec2 d41ad418           	+PUSH32 d6
   749  6ec6 d416d414           	+PUSH32 d5
   750  6eca d412d410           	+PUSH32 d4
   751  6ece d40ed40c           	+PUSH32 d3
   752  6ed2 d40ad408           	+PUSH32 d2
   753                          	; the middle and the half sizes
   754  6ed6 a20800             	ldx #d2
   755  6ed9 a01000             	ldy #d4
   756  6edc a99407             	lda #D_ECX
   757  6edf 18                 	clc
   758  6ee0 202d6e             	jsr pk_eh
   759  6ee3 a21000             	ldx #d4
   760  6ee6 a00800             	ldy #d2
   761  6ee9 a9ac07             	lda #D_EA
   762  6eec 38                 	sec
   763  6eed 202d6e             	jsr pk_eh
   764  6ef0 a20c00             	ldx #d3
   765  6ef3 a01400             	ldy #d5
   766  6ef6 a9a007             	lda #D_ECY
   767  6ef9 18                 	clc
   768  6efa 202d6e             	jsr pk_eh
   769  6efd a21400             	ldx #d5
   770  6f00 a00c00             	ldy #d3
   771  6f03 a9b807             	lda #D_EB
   772  6f06 38                 	sec
   773  6f07 202d6e             	jsr pk_eh
   774                          	; the rows on the screen: x = middle +- a * sqrt(1 - ((y - middle) / b)^2)
   775  6f0a a305               	lda 5,s
   776  6f0c 850c               	sta d3
   777  6f0e a307               	lda 7,s
   778  6f10 850e               	sta d3+2
   779  6f12 1004               	bpl @rl
   780  6f14 640c640e           	+CLR32 d3
   781                          @rl:
   782  6f18 a30d               	lda 13,s
   783  6f1a 8500               	sta d0
   784  6f1c a30f               	lda 15,s
   785  6f1e 8502               	sta d0+2
   786  6f20 a0e601b738         	+LDD D_GH
   787  6f25 a20c00             	ldx #d3
   788  6f28 20826e             	jsr pk_lim
   789  6f2b b044               	bcs @rd
   790  6f2d a50c8504a50e8506   	+MOV32 d3,d1
   791  6f35 a00000             	ldy #0
   792  6f38 205d6e             	jsr pk_ld4
   793  6f3b 200a70             	jsr bf_span			; -> D2, D4 (or N set: no span)
   794  6f3e 3029               	bmi @rn
   795  6f40 a315               	lda 21,s			; the color
   796  6f42 851c               	sta d7
   797  6f44 a317               	lda 23,s
   798  6f46 851e               	sta d7+2
   799  6f48 a311               	lda 17,s			; fill?
   800  6f4a 0313               	ora 19,s
   801  6f4c d018               	bne @rf
   802  6f4e 20ad43             	jsr pset
   803  6f51 a508               	lda d2				; exg d2,d4
   804  6f53 a610               	ldx d4
   805  6f55 8510               	sta d4
   806  6f57 8608               	stx d2
   807  6f59 a50a               	lda d2+2
   808  6f5b a612               	ldx d4+2
   809  6f5d 8512               	sta d4+2
   810  6f5f 860a               	stx d2+2
   811  6f61 20ad43             	jsr pset
   812  6f64 8003               	bra @rn
   813                          @rf:
   814  6f66 204244             	jsr hline
   815                          @rn:
   816  6f69 e60cd002e60e       	+INC32 d3
   817  6f6f 80a7               	bra @rl
   818                          @rd:
   819  6f71 a311               	lda 17,s
   820  6f73 0313               	ora 19,s
   821  6f75 d06e               	bne @done
   822                          	; the outline needs the columns too (where it's steep, rows leave gaps)
   823  6f77 a301               	lda 1,s
   824  6f79 8508               	sta d2
   825  6f7b a303               	lda 3,s
   826  6f7d 850a               	sta d2+2
   827  6f7f 1004               	bpl @cl
   828  6f81 6408640a           	+CLR32 d2
   829                          @cl:
   830  6f85 a309               	lda 9,s
   831  6f87 8500               	sta d0
   832  6f89 a30b               	lda 11,s
   833  6f8b 8502               	sta d0+2
   834  6f8d a0e401b738         	+LDD D_GW
   835  6f92 a20800             	ldx #d2
   836  6f95 20826e             	jsr pk_lim
   837  6f98 b04b               	bcs @done
   838  6f9a a5088504a50a8506   	+MOV32 d2,d1
   839  6fa2 d40ad408           	+PUSH32 d2
   840  6fa6 a00800             	ldy #8
   841  6fa9 205d6e             	jsr pk_ld4
   842  6fac 200a70             	jsr bf_span			; -> D2, D4: the top and bottom
   843  6faf 3026               	bmi @cn
   844  6fb1 a508850ca50a850e   	+MOV32 d2,d3
   845  6fb9 a301               	lda 1,s
   846  6fbb 8508               	sta d2
   847  6fbd a303               	lda 3,s
   848  6fbf 850a               	sta d2+2
   849  6fc1 a319               	lda 25,s
   850  6fc3 851c               	sta d7
   851  6fc5 a31b               	lda 27,s
   852  6fc7 851e               	sta d7+2
   853  6fc9 20ad43             	jsr pset
   854  6fcc a510850ca512850e   	+MOV32 d4,d3
   855  6fd4 20ad43             	jsr pset
   856                          @cn:
   857  6fd7 68850868850a       	+POP32 d2
   858  6fdd e608d002e60a       	+INC32 d2
   859  6fe3 80a0               	bra @cl
   860                          @done:
   861  6fe5 68850868850a       	+POP32 d2
   862  6feb 68850c68850e       	+POP32 d3
   863  6ff1 688510688512       	+POP32 d4
   864  6ff7 688514688516       	+POP32 d5
   865  6ffd 68851868851a       	+POP32 d6
   866  7003 68851c68851e       	+POP32 d7
   867  7009 60                 	rts
   868                          
   869                          ; for row (or column) D1 of an ellipse with middle (A1) and half size (A2) that way,
   870                          ; and middle (A3) and half size (A4) the other way: the two ends of the span across it
   871                          ; -> D2, D4 (clamped to -1..32767). N set (D0 = -1) if it doesn't reach that row. keeps
   872                          ; D3, D5-D7, A1-A4
   873                          bf_span:
   874  700a d42ed42c           	+PUSH32 a3			; the other middle
   875  700e 203f71             	jsr bf_ldi			; ((D1 - middle) / half) ^ 2
   876  7011 a5248520a5268522   	+MOV32 a1,a0
   877  7019 205871             	jsr bf_arg
   878  701c a20500             	ldx #FP_SUB-FP_INIT
   879  701f 209471             	jsr pk_fx
   880  7022 a5288520a52a8522   	+MOV32 a2,a0
   881  702a 205871             	jsr bf_arg
   882  702d a20300             	ldx #FP_DIV-FP_INIT
   883  7030 209471             	jsr pk_fx
   884  7033 a9e0fc8520a91b00...	+LDI32 FPACC,a0
   885  703d 205871             	jsr bf_arg
   886  7040 a20200             	ldx #FP_MUL-FP_INIT
   887  7043 209471             	jsr pk_fx
   888  7046 202071             	jsr pk_stet
   889  7049 a92100             	lda #X+1			; 1 - that
   890  704c a20000             	ldx #0
   891  704f 209771             	jsr pk_fv
   892  7052 202b71             	jsr pk_aret
   893  7055 a20500             	ldx #FP_SUB-FP_INIT
   894  7058 209471             	jsr pk_fx
   895  705b a21300             	ldx #FP_CLASS-FP_INIT
   896  705e 209471             	jsr pk_fx
   897  7061 e220               	+A8
   898  7063 afbffc1b           	lda FPCOND
   899  7067 c220               	+A16
   900  7069 290200             	and #2
   901  706c d047               	bne @none			; negative: the ellipse doesn't reach this far
   902  706e a92100             	lda #X+1			; sqrt * the other half: how far either side
   903  7071 a21200             	ldx #FP_FUNC-FP_INIT
   904  7074 209771             	jsr pk_fv
   905  7077 a5308520a5328522   	+MOV32 a4,a0
   906  707f 205871             	jsr bf_arg
   907  7082 a20200             	ldx #FP_MUL-FP_INIT
   908  7085 209471             	jsr pk_fx
   909  7088 202071             	jsr pk_stet
   910  708b a20500             	ldx #FP_SUB-FP_INIT		; other middle - that
   911  708e 20c970             	jsr pk_end
   912  7091 a5048508a506850a   	+MOV32 d1,d2
   913  7099 a20400             	ldx #FP_ADD-FP_INIT		; other middle + that
   914  709c 20c970             	jsr pk_end
   915  709f a5048510a5068512   	+MOV32 d1,d4
   916  70a7 68852c68852e       	+POP32 a3
   917  70ad 64006402           	+CLR32 d0
   918  70b1 a90000             	lda #0
   919  70b4 60                 	rts
   920                          @none:
   921  70b5 68852c68852e       	+POP32 a3
   922  70bb a9ffff8500a9ffff...	+LDI32 -1,d0
   923  70c5 a9ffff             	lda #$ffff
   924  70c8 60                 	rts
   925                          
   926                          ; (bf_span) FACC = the other middle (pushed by bf_span) op D_ET (X = op) -> D1
   927                          pk_end:
   928  70c9 da                 	phx
   929  70ca a305               	lda 5,s
   930  70cc 8520               	sta a0
   931  70ce a307               	lda 7,s
   932  70d0 8522               	sta a0+2
   933  70d2 a9e0fc852ca91b00...	+LDI32 FPACC,a3
   934  70dc 208273             	jsr fcopy
   935  70df 202b71             	jsr pk_aret
   936  70e2 fa                 	plx
   937  70e3 209471             	jsr pk_fx
   938                          	; fall into bf_int
   939                          
   940                          ; FACC rounded -> D1, clamped to -1..32767 (off the screen either way)
   941                          bf_int:
   942  70e6 a92700             	lda #X+7
   943  70e9 a21200             	ldx #FP_FUNC-FP_INIT
   944  70ec 209771             	jsr pk_fv
   945  70ef a21400             	ldx #FP_ISAVEC-FP_INIT
   946  70f2 209471             	jsr pk_fx
   947  70f5 201b74             	jsr rdfpint
   948  70f8 a502               	lda d0+2
   949  70fa 300e               	bmi @neg
   950  70fc 0500               	ora d0
   951  70fe 0506               	ora d1+2
   952  7100 d013               	bne @big
   953  7102 a504               	lda d1
   954  7104 c90080             	cmp #32768
   955  7107 b00c               	bcs @big
   956  7109 60                 	rts
   957                          @neg:
   958  710a a9ffff8504a9ffff...	+LDI32 -1,d1
   959  7114 60                 	rts
   960                          @big:
   961  7115 a9ff7f8504a90000...	+LDI32 32767,d1
   962  711f 60                 	rts
   963                          
   964                          ; D_ET(A6) = FACC; FARG = D_ET(A6)
   965                          pk_stet:
   966  7120 a9c407             	lda #D_ET
   967  7123 a22c00             	ldx #a3
   968  7126 206c67             	jsr pk_lea
   969  7129 8045               	bra bf_st
   970                          pk_aret:
   971  712b a9c407             	lda #D_ET
   972  712e a22000             	ldx #a0
   973  7131 206c67             	jsr pk_lea
   974  7134 8022               	bra bf_arg
   975                          
   976                          ; A = the sign of D1 as a word ($0000 or $ffff)
   977                          pk_sgn:
   978  7136 a90000             	lda #0
   979  7139 a606               	ldx d1+2
   980  713b 1001               	bpl @r
   981  713d 3a                 	dec
   982                          @r:
   983  713e 60                 	rts
   984                          
   985                          ; D1 (32 bits, signed) -> FACC / FARG (D0 = its sign; keeps D1)
   986                          bf_ldi:
   987  713f a92000             	lda #X
   988  7142 8003               	bra pk_ild
   989                          bf_argi:
   990  7144 a96000             	lda #XA
   991                          pk_ild:
   992  7147 48                 	pha
   993  7148 203671             	jsr pk_sgn
   994  714b 8500               	sta d0
   995  714d 8502               	sta d0+2
   996  714f 200274             	jsr wrfpint
   997  7152 68                 	pla
   998  7153 a20700             	ldx #FP_ILOAD-FP_INIT
   999  7156 803f               	bra pk_fv
  1000                          ; FARG = the float at A0
  1001                          bf_arg:
  1002  7158 d42ed42c           	+PUSH32 a3
  1003  715c a9f0fc852ca91b00...	+LDI32 FPARG,a3
  1004  7166 208273             	jsr fcopy
  1005  7169 68852c68852e       	+POP32 a3
  1006  716f 60                 	rts
  1007                          ; the float at A3 = FACC
  1008                          bf_st:
  1009  7170 d422d420           	+PUSH32 a0
  1010  7174 a9e0fc8520a91b00...	+LDI32 FPACC,a0
  1011  717e 208273             	jsr fcopy
  1012  7181 688520688522       	+POP32 a0
  1013  7187 60                 	rts
  1014                          ; FACC = FACC / 2
  1015                          bf_half:
  1016  7188 a96200             	lda #XA+2
  1017  718b a20000             	ldx #0
  1018  718e 209771             	jsr pk_fv
  1019  7191 a20300             	ldx #FP_DIV-FP_INIT
  1020                          	; fall into pk_fx
  1021                          
  1022                          ; an FP command: A (8 bits) to FP_INIT+X; pk_fx sends X (FACC, 80 bit)
  1023                          pk_fx:
  1024  7194 a92000             	lda #X
  1025                          pk_fv:
  1026  7197 e220               	+A8
  1027  7199 9f40fc1b           	sta FP_INIT,x
  1028  719d c220               	+A16
  1029  719f 60                 	rts
  1030                          
  1031                          
  1032                          ; ---------------------------------------------------------------- DRAWTEXT, TEXTWIDTH
  1033                          
  1034                          ; A1 = the glyph in "font" of character A (not in the font: the box)
  1035                          pk_glyph:
  1036  71a0 38                 	sec
  1037  71a1 e92000             	sbc #32
  1038  71a4 9005               	bcc @box
  1039  71a6 c95f00             	cmp #95
  1040  71a9 9003               	bcc @g
  1041                          @box:
  1042  71ab a95f00             	lda #95
  1043                          @g:
  1044  71ae 8524               	sta a1				; * 10
  1045  71b0 0a                 	asl
  1046  71b1 0a                 	asl
  1047  71b2 6524               	adc a1
  1048  71b4 0a                 	asl
  1049  71b5 18                 	clc
  1050  71b6 6900ea             	adc #font & $ffff
  1051  71b9 8524               	sta a1
  1052  71bb a91c00             	lda #(font >> 16) & $ffff
  1053  71be 690000             	adc #0
  1054  71c1 8526               	sta a1+2
  1055  71c3 60                 	rts
  1056                          
  1057                          ; a whole number (32 bits) to the long at D_xxx(A6), A = xxx
  1058                          pk_crd:
  1059  71c4 48                 	pha
  1060  71c5 20887f             	jsr evalint
  1061  71c8 203671             	jsr pk_sgn
  1062  71cb c500               	cmp d0
  1063  71cd d010               	bne @fc
  1064  71cf c502               	cmp d0+2
  1065  71d1 d00c               	bne @fc
  1066  71d3 7a                 	ply
  1067  71d4 a504               	lda d1
  1068  71d6 9738               	sta [a6],y
  1069  71d8 c8                 	iny
  1070  71d9 c8                 	iny
  1071  71da a506               	lda d1+2
  1072  71dc 9738               	sta [a6],y
  1073  71de 60                 	rts
  1074                          @fc:
  1075  71df 4ca280             	jmp fcerr
  1076                          
  1077                          ; D0 = the next character (peek): A = it, 8 bits
  1078                          pk_peek:
  1079  71e2 208d0f             	jsr peek
  1080  71e5 a500               	lda d0
  1081  71e7 29ff00             	and #$00ff
  1082  71ea 60                 	rts
  1083                          
  1084                          ; DRAWTEXT(x, y, text$ [, color]): text in BASIC's font (see "font" at the end), the top
  1085                          ; left corner of the first letter at (x, y), in GRCOLOR or the color given. Only the
  1086                          ; letters' pixels are drawn; anything off the screen is left out
  1087                          st_drawtext:
  1088  71eb f40000             	pea 0				; parentheses?
  1089  71ee 20e271             	jsr pk_peek
  1090  71f1 c92800             	cmp #'('
  1091  71f4 d00b               	bne @a
  1092  71f6 e634d002e636       	+INC32 a5
  1093  71fc a90100             	lda #1
  1094  71ff 8301               	sta 1,s
  1095                          @a:
  1096  7201 a9c001             	lda #D_GARG
  1097  7204 20c471             	jsr pk_crd
  1098  7207 a92c008500209e0f   	+EXPECT ','
  1099  720f a9c401             	lda #D_GARG+4
  1100  7212 20c471             	jsr pk_crd
  1101  7215 a92c008500209e0f   	+EXPECT ','
  1102  721d 20777f             	jsr evalstr
  1103  7220 a08600             	ldy #D_VA+6			; the text: pointer, then length (on top)
  1104  7223 b738               	lda [a6],y
  1105  7225 48                 	pha
  1106  7226 a08400             	ldy #D_VA+4
  1107  7229 b738               	lda [a6],y
  1108  722b 48                 	pha
  1109  722c a08a00             	ldy #D_VA+10
  1110  722f b738               	lda [a6],y
  1111  7231 48                 	pha
  1112  7232 a08800             	ldy #D_VA+8
  1113  7235 b738               	lda [a6],y
  1114  7237 48                 	pha
  1115  7238 a90200             	lda #2
  1116  723b a0e0019738         	+STD D_GCNT
  1117  7240 20e271             	jsr pk_peek
  1118  7243 c92c00             	cmp #','
  1119  7246 d014               	bne @nc
  1120  7248 e634d002e636       	+INC32 a5
  1121  724e a9c801             	lda #D_GARG+8
  1122  7251 20c471             	jsr pk_crd
  1123  7254 a90300             	lda #3
  1124  7257 a0e0019738         	+STD D_GCNT
  1125                          @nc:
  1126  725c a309               	lda 9,s
  1127  725e f008               	beq @np
  1128  7260 a929008500209e0f   	+EXPECT ')'
  1129                          @np:
  1130  7268 207542             	jsr gsetup			; (not a graphics mode: Illegal function call)
  1131  726b a90200             	lda #2
  1132  726e 8500               	sta d0
  1133  7270 6402               	stz d0+2
  1134  7272 203843             	jsr gcolor			; -> D7
  1135  7275 688510688512       	+POP32 d4			; characters
  1136  727b 68852868852a       	+POP32 a2
  1137  7281 68                 	pla
  1138  7282 a0c001b7388514c8...	+LDD32 D_GARG,d5		; x
  1139  728f a0c401b7388518c8...	+LDD32 D_GARG+4,d6		; y
  1140                          @ch:
  1141  729c a5100512           	+TST32 d4
  1142  72a0 f07f               	beq @r
  1143  72a2 a510d002c612c610   	+DEC32 d4
  1144  72aa a728               	lda [a2]
  1145  72ac 29ff00             	and #$00ff
  1146  72af e628d002e62a       	+INC32 a2
  1147  72b5 20a071             	jsr pk_glyph
  1148  72b8 a724               	lda [a1]			; its width
  1149  72ba 29ff00             	and #$00ff
  1150  72bd 48                 	pha
  1151  72be e624d002e626       	+INC32 a1
  1152  72c4 a518850ca51a850e   	+MOV32 d6,d3			; row by row
  1153  72cc a90800             	lda #8
  1154  72cf 8530               	sta a4
  1155                          @row:
  1156  72d1 a724               	lda [a1]
  1157  72d3 29ff00             	and #$00ff
  1158  72d6 852c               	sta a3
  1159  72d8 e624d002e626       	+INC32 a1
  1160  72de a52c               	lda a3
  1161  72e0 f025               	beq @rn				; nothing on this row
  1162  72e2 a5148508a516850a   	+MOV32 d5,d2
  1163                          @col:
  1164  72ea a508               	lda d2
  1165  72ec 38                 	sec
  1166  72ed e514               	sbc d5
  1167  72ef c301               	cmp 1,s
  1168  72f1 b014               	bcs @rn
  1169  72f3 062c               	asl a3				; bit 7 is the left pixel
  1170  72f5 a52c               	lda a3
  1171  72f7 890001             	bit #$0100
  1172  72fa f003               	beq @cn
  1173  72fc 20ad43             	jsr pset
  1174                          @cn:
  1175  72ff e608d002e60a       	+INC32 d2
  1176  7305 80e3               	bra @col
  1177                          @rn:
  1178  7307 e60cd002e60e       	+INC32 d3
  1179  730d c630               	dec a4
  1180  730f 10c0               	bpl @row
  1181  7311 68                 	pla
  1182  7312 38                 	sec				; on to the next letter, a pixel further
  1183  7313 6514               	adc d5
  1184  7315 8514               	sta d5
  1185  7317 a516               	lda d5+2
  1186  7319 690000             	adc #0
  1187  731c 8516               	sta d5+2
  1188  731e 4c9c72             	jmp @ch
  1189                          @r:
  1190  7321 60                 	rts
  1191                          
  1192                          ; TEXTWIDTH(text$): how many pixels wide DRAWTEXT draws it (the letters and the 1 pixel
  1193                          ; gaps between them; 0 for "")
  1194                          fn_textwidth:
  1195  7322 200b80             	jsr pstrarg
  1196  7325 a08400b7388528c8...	+LDD32 D_VA+4,a2
  1197  7332 a08800b7388510c8...	+LDD32 D_VA+8,d4
  1198  733f 64046406           	+CLR32 d1			; the width
  1199  7343 a5100512           	+TST32 d4
  1200  7347 f032               	beq @r
  1201                          @l:
  1202  7349 a728               	lda [a2]
  1203  734b 29ff00             	and #$00ff
  1204  734e e628d002e62a       	+INC32 a2
  1205  7354 20a071             	jsr pk_glyph
  1206  7357 a724               	lda [a1]
  1207  7359 29ff00             	and #$00ff
  1208  735c 38                 	sec				; and the gap after it
  1209  735d 6504               	adc d1
  1210  735f 8504               	sta d1
  1211  7361 9002               	bcc @n
  1212  7363 e606               	inc d1+2
  1213                          @n:
  1214  7365 a510d002c612c610   	+DEC32 d4
  1215  736d a5100512           	+TST32 d4
  1216  7371 d0d6               	bne @l
  1217  7373 a504d002c606c604   	+DEC32 d1			; (no gap after the last one)
  1218                          @r:
  1219  737b 64006402           	+CLR32 d0
  1220  737f 4c1f80             	jmp setint

; ******** Source: b816.a
    31                          	; MLIST, INGEST, PACK, UNPACK

; ******** Source: b816num.a
     1                          ; IML BASIC 65816: module num (see docs/basic816.md)
     2                          	!al
     3                          	!rl
     4                          
     5                          ; numbers, strings, evaluation helpers (basic.s: the same routines, the same contracts)
     6                          
     7                          ; module scratch ($80-$ff: only good inside one call of a routine here)
     8                          nm_p		= $80			; 4: pointer (FP copies, gc: from)
     9                          nm_q		= $84			; 4: pointer (gc: to)
    10                          nm_w		= $88			; 8: 64 bit work (little endian), mul64/divs64/itoa
    11                          nm_t		= $90			; 8: parsenum: the number * 2
    12                          nm_s		= $98			; 2: signs
    13                          nm_f		= $9a			; 2: parsenum: a float?
    14                          nm_n		= $9c			; 2: parsenum: digits
    15                          nm_len		= $9e			; 2: parsenum: length of the number
    16                          nm_st		= $a0			; 4: parsenum: its start
    17                          nm_top		= $a4			; 4: gc: the top of the heap
    18                          nm_bl		= $a8			; 4: gc: a block's length
    19                          nm_sz		= $ac			; 4: BLKSIZE result
    20                          nm_own		= $b0			; 4: gc: a block's owner
    21                          nm_root		= $b4			; 4: gc: D_GCROOT
    22                          nm_r		= $b8			; 4: gc: the root pointer
    23                          nm_e		= $bc			; 4: gc: the end of the characters
    24                          
    25                          ; ---------------------------------------------------------------- numbers
    26                          
    27                          ; the 10 byte float at A0 to A3. keeps all registers
    28                          fcopy:
    29  7382 a00800             	ldy #8
    30  7385 b720               -	lda [a0],y
    31  7387 972c               	sta [a3],y
    32  7389 88                 	dey
    33  738a 88                 	dey
    34  738b 10f8               	bpl -
    35  738d 60                 	rts
    36                          
    37                          ; FPACC = the 10 bytes at D_VA+4 / at A0+4; and back. They keep the pseudo registers
    38                          nm_vain:
    39  738e 20c273             	jsr nm_pva
    40                          nm_fin:
    41  7391 a00000             	ldy #0
    42  7394 bb                 -	tyx
    43  7395 b780               	lda [nm_p],y
    44  7397 9fe0fc1b           	sta FPACC,x
    45  739b c8                 	iny
    46  739c c8                 	iny
    47  739d c00a00             	cpy #10
    48  73a0 d0f2               	bne -
    49  73a2 60                 	rts
    50                          nm_a0in:
    51  73a3 20d273             	jsr nm_pa0
    52  73a6 80e9               	bra nm_fin
    53                          nm_vaout:
    54  73a8 20c273             	jsr nm_pva
    55  73ab 8003               	bra nm_fout
    56                          nm_a0out:
    57  73ad 20d273             	jsr nm_pa0
    58                          nm_fout:
    59  73b0 a00000             	ldy #0
    60  73b3 bb                 -	tyx
    61  73b4 bfe0fc1b           	lda FPACC,x
    62  73b8 9780               	sta [nm_p],y
    63  73ba c8                 	iny
    64  73bb c8                 	iny
    65  73bc c00a00             	cpy #10
    66  73bf d0f2               	bne -
    67  73c1 60                 	rts
    68                          nm_pva:
    69  73c2 18a5386984008580...	+LEAD D_VA+4,nm_p
    70  73d1 60                 	rts
    71                          nm_pa0:
    72  73d2 18                 	clc
    73  73d3 a520               	lda a0
    74  73d5 690400             	adc #4
    75  73d8 8580               	sta nm_p
    76  73da a522               	lda a0+2
    77  73dc 690000             	adc #0
    78  73df 8582               	sta nm_p+2
    79  73e1 60                 	rts
    80                          
    81                          ; FP_CLASS on FACC -> A = FPCOND
    82                          nm_class:
    83  73e2 e220               	+A8
    84  73e4 a920               	lda #X
    85  73e6 8f53fc1b           	sta FP_CLASS
    86  73ea afbffc1b           	lda FPCOND
    87  73ee c220               	+A16
    88  73f0 29ff00             	and #$00ff
    89  73f3 60                 	rts
    90                          
    91                          ; FACC after an operation: infinite -> Overflow, not a number -> Illegal function call
    92                          fcheck:
    93  73f4 20e273             	jsr nm_class
    94  73f7 892000             	bit #$20
    95  73fa d038               	bne nm_ov
    96  73fc 891000             	bit #$10
    97  73ff d039               	bne nm_fc
    98  7401 60                 	rts
    99                          
   100                          ; D0:D1 to FPINT (little endian). keeps all registers
   101                          wrfpint:
   102  7402 a504               	lda d1
   103  7404 8fd8fc1b           	sta FPINT
   104  7408 a506               	lda d1+2
   105  740a 8fdafc1b           	sta FPINT+2
   106  740e a500               	lda d0
   107  7410 8fdcfc1b           	sta FPINT+4
   108  7414 a502               	lda d0+2
   109  7416 8fdefc1b           	sta FPINT+6
   110  741a 60                 	rts
   111                          
   112                          ; FPINT -> D0:D1
   113                          rdfpint:
   114  741b afd8fc1b           	lda FPINT
   115  741f 8504               	sta d1
   116  7421 afdafc1b           	lda FPINT+2
   117  7425 8506               	sta d1+2
   118  7427 afdcfc1b           	lda FPINT+4
   119  742b 8500               	sta d0
   120  742d afdefc1b           	lda FPINT+6
   121  7431 8502               	sta d0+2
   122  7433 60                 	rts
   123                          
   124                          nm_ov:
   125  7434 a904004c681c       	+ERROR E_OV
   126                          nm_fc:
   127  743a a906004c681c       	+ERROR E_FC
   128                          nm_tm:
   129  7440 a903004c681c       	+ERROR E_TM
   130                          nm_om:
   131  7446 a901004c681c       	+ERROR E_OM
   132                          nm_ls:
   133  744c a90c004c681c       	+ERROR E_LS
   134                          
   135                          ; the value at A0 to an integer (floats are rounded), in place -> D0:D1. keeps A0-A2
   136                          toint:
   137  7452 a720               	lda [a0]
   138  7454 c90100             	cmp #T_INT
   139  7457 d014               	bne @f
   140  7459 a00400             	ldy #4				; D0:D1 = the 8 bytes at A0+4 (high long first)
   141  745c a20000             	ldx #0
   142  745f b720               -	lda [a0],y
   143  7461 9500               	sta d0,x
   144  7463 c8                 	iny
   145  7464 c8                 	iny
   146  7465 e8                 	inx
   147  7466 e8                 	inx
   148  7467 e00800             	cpx #8
   149  746a d0f3               	bne -
   150  746c 60                 	rts
   151                          @f:
   152  746d c90200             	cmp #T_FLT
   153  7470 d0ce               	bne nm_tm
   154  7472 20a373             	jsr nm_a0in
   155  7475 e220               	+A8
   156  7477 a927               	lda #X+7			; round
   157  7479 8f52fc1b           	sta FP_FUNC
   158  747d a920               	lda #X
   159  747f 8f54fc1b           	sta FP_ISAVEC
   160  7483 afbffc1b           	lda FPCOND
   161  7487 c220               	+A16
   162  7489 292000             	and #$20
   163  748c d0a6               	bne nm_ov
   164  748e 201b74             	jsr rdfpint
   165  7491 a90100             	lda #T_INT
   166  7494 8720               	sta [a0]
   167  7496 a00400             	ldy #4
   168  7499 a20000             	ldx #0
   169  749c b500               -	lda d0,x
   170  749e 9720               	sta [a0],y
   171  74a0 c8                 	iny
   172  74a1 c8                 	iny
   173  74a2 e8                 	inx
   174  74a3 e8                 	inx
   175  74a4 e00800             	cpx #8
   176  74a7 d0f3               	bne -
   177  74a9 60                 	rts
   178                          
   179                          ; the value at A0 to a float, in place. keeps A0-A2 (and all the others)
   180                          toflt:
   181  74aa a720               	lda [a0]
   182  74ac c90200             	cmp #T_FLT
   183  74af f03b               	beq @r
   184  74b1 c90100             	cmp #T_INT
   185  74b4 d08a               	bne nm_tm
   186  74b6 a00800             	ldy #8				; FPINT = the low long, then the high long
   187  74b9 b720               	lda [a0],y
   188  74bb 8fd8fc1b           	sta FPINT
   189  74bf a00a00             	ldy #10
   190  74c2 b720               	lda [a0],y
   191  74c4 8fdafc1b           	sta FPINT+2
   192  74c8 a00400             	ldy #4
   193  74cb b720               	lda [a0],y
   194  74cd 8fdcfc1b           	sta FPINT+4
   195  74d1 a00600             	ldy #6
   196  74d4 b720               	lda [a0],y
   197  74d6 8fdefc1b           	sta FPINT+6
   198  74da e220               	+A8
   199  74dc a920               	lda #X
   200  74de 8f47fc1b           	sta FP_ILOAD
   201  74e2 c220               	+A16
   202  74e4 a90200             	lda #T_FLT
   203  74e7 8720               	sta [a0]
   204  74e9 20ad73             	jsr nm_a0out
   205                          @r:
   206  74ec 60                 	rts
   207                          
   208                          ; compare D0:D1 with D2:D3 (signed) -> D4 = 1 equal, 2 less, 4 greater
   209                          cmp64:
   210  74ed a50a               	lda d2+2
   211  74ef 490080             	eor #$8000
   212  74f2 8598               	sta nm_s
   213  74f4 a502               	lda d0+2
   214  74f6 490080             	eor #$8000
   215  74f9 c598               	cmp nm_s
   216  74fb d012               	bne @ne
   217  74fd a500               	lda d0
   218  74ff c508               	cmp d2
   219  7501 d00c               	bne @ne
   220  7503 a506               	lda d1+2
   221  7505 c50e               	cmp d3+2
   222  7507 d006               	bne @ne
   223  7509 a504               	lda d1
   224  750b c50c               	cmp d3
   225  750d f00c               	beq nm_eq
   226                          @ne:
   227  750f 9005               	bcc nm_lt
   228                          nm_gt:
   229  7511 a90400             	lda #4
   230  7514 8008               	bra nm_d4
   231                          nm_lt:
   232  7516 a90200             	lda #2
   233  7519 8003               	bra nm_d4
   234                          nm_eq:
   235  751b a90100             	lda #1
   236                          nm_d4:
   237  751e 8510               	sta d4
   238  7520 6412               	stz d4+2
   239  7522 60                 	rts
   240                          
   241                          ; compare the strings VB and VA -> D4 = 1 equal, 2 less, 4 greater
   242                          strcmp:
   243  7523 a09400b7388520c8...	+LDD32 D_VB+4,a0
   244  7530 a09800b7388500c8...	+LDD32 D_VB+8,d0
   245  753d a08400b7388524c8...	+LDD32 D_VA+4,a1
   246  754a a08800b7388504c8...	+LDD32 D_VA+8,d1
   247  7557 a502c506d004a500...	+CMP32 d1,d0			; the shorter length (strings are at most 65535 long)
   248  7561 a600               	ldx d0
   249  7563 9002               	bcc @m
   250  7565 a604               	ldx d1
   251                          @m:
   252  7567 a00000             	ldy #0
   253  756a e00000             	cpx #0
   254  756d f010               	beq @len
   255                          @l:
   256  756f e220               	+A8
   257  7571 b720               	lda [a0],y
   258  7573 d724               	cmp [a1],y
   259  7575 c220               	+A16
   260  7577 909d               	bcc nm_lt
   261  7579 d096               	bne nm_gt
   262  757b c8                 	iny
   263  757c ca                 	dex
   264  757d d0f0               	bne @l
   265                          @len:
   266  757f a502c506d004a500...	+CMP32 d1,d0
   267  7589 908b               	bcc nm_lt
   268  758b d084               	bne nm_gt
   269  758d 808c               	bra nm_eq
   270                          
   271                          ; D0 = D0 * D1, the low 32 bits. keeps D1-D7
   272                          mul32lo:
   273  758f 20af75             	jsr nm_mu
   274  7592 a5688500a56a8502   	+MOV32 rt_r,d0
   275  759a 60                 	rts
   276                          
   277                          ; D0:D1 = D0 * D1 (unsigned 32 x 32 -> 64). keeps D2-D7
   278                          umul32:
   279  759b 20af75             	jsr nm_mu
   280  759e a5688504a56a8506   	+MOV32 rt_r,d1
   281  75a6 a56c8500a56e8502   	+MOV32 rt_r+4,d0
   282  75ae 60                 	rts
   283                          
   284                          nm_mu:
   285  75af a5008560a5028562   	+MOV32 d0,rt_x
   286  75b7 a5048564a5068566   	+MOV32 d1,rt_y
   287  75bf 4cf600             	jmp rt_mulu32
   288                          
   289                          ; D0:D1 = D0:D1 * D2:D3 (the low 64 bits). keeps D2-D7
   290                          mul64:
   291  75c2 a5048560a5068562   	+MOV32 d1,rt_x			; alo*blo, 64 bits
   292  75ca a50c8564a50e8566   	+MOV32 d3,rt_y
   293  75d2 20f600             	jsr rt_mulu32
   294  75d5 a20600             	ldx #6
   295  75d8 b568               -	lda rt_r,x
   296  75da 9588               	sta nm_w,x
   297  75dc ca                 	dex
   298  75dd ca                 	dex
   299  75de 10f8               	bpl -
   300  75e0 a5008560a5028562   	+MOV32 d0,rt_x			; + ahi*blo << 32
   301  75e8 a50c8564a50e8566   	+MOV32 d3,rt_y
   302  75f0 201776             	jsr nm_mad
   303  75f3 a5048560a5068562   	+MOV32 d1,rt_x			; + alo*bhi << 32
   304  75fb a5088564a50a8566   	+MOV32 d2,rt_y
   305  7603 201776             	jsr nm_mad
   306  7606 a5888504a58a8506   	+MOV32 nm_w,d1
   307  760e a58c8500a58e8502   	+MOV32 nm_w+4,d0
   308  7616 60                 	rts
   309                          
   310                          nm_mad:
   311  7617 20f600             	jsr rt_mulu32
   312  761a 18                 	clc
   313  761b a58c               	lda nm_w+4
   314  761d 6568               	adc rt_r
   315  761f 858c               	sta nm_w+4
   316  7621 a58e               	lda nm_w+6
   317  7623 656a               	adc rt_r+2
   318  7625 858e               	sta nm_w+6
   319  7627 60                 	rts
   320                          
   321                          ; the 64 bit number at direct page X (high long), X+4 (low long) = -itself
   322                          nm_neg64:
   323  7628 38                 	sec
   324  7629 a90000             	lda #0
   325  762c f504               	sbc 4,x
   326  762e 9504               	sta 4,x
   327  7630 a90000             	lda #0
   328  7633 f506               	sbc 6,x
   329  7635 9506               	sta 6,x
   330  7637 a90000             	lda #0
   331  763a f500               	sbc 0,x
   332  763c 9500               	sta 0,x
   333  763e a90000             	lda #0
   334  7641 f502               	sbc 2,x
   335  7643 9502               	sta 2,x
   336  7645 60                 	rts
   337                          
   338                          ; D0:D1 / D2:D3 (signed, rounding toward zero) -> D0:D1 quotient, D2:D3 remainder (with
   339                          ; the sign of the dividend). keeps D4-D7
   340                          divs64:
   341  7646 a508               	lda d2
   342  7648 050a               	ora d2+2
   343  764a 050c               	ora d3
   344  764c 050e               	ora d3+2
   345  764e d006               	bne @go
   346  7650 a905004c681c       	+ERROR E_DZ
   347                          @go:
   348  7656 6498               	stz nm_s
   349  7658 a502               	lda d0+2
   350  765a 100b               	bpl @p1
   351  765c a20000             	ldx #d0
   352  765f 202876             	jsr nm_neg64
   353  7662 a90300             	lda #3
   354  7665 8598               	sta nm_s
   355                          @p1:
   356  7667 a50a               	lda d2+2
   357  7669 100d               	bpl @p2
   358  766b a20800             	ldx #d2
   359  766e 202876             	jsr nm_neg64
   360  7671 a598               	lda nm_s
   361  7673 490100             	eor #1
   362  7676 8598               	sta nm_s
   363                          @p2:
   364  7678 6488               	stz nm_w			; the remainder (little endian)
   365  767a 648a               	stz nm_w+2
   366  767c 648c               	stz nm_w+4
   367  767e 648e               	stz nm_w+6
   368  7680 a24000             	ldx #64
   369                          @l:
   370  7683 0604               	asl d1
   371  7685 2606               	rol d1+2
   372  7687 2600               	rol d0
   373  7689 2602               	rol d0+2
   374  768b 2688               	rol nm_w
   375  768d 268a               	rol nm_w+2
   376  768f 268c               	rol nm_w+4
   377  7691 268e               	rol nm_w+6
   378  7693 a58e               	lda nm_w+6
   379  7695 c50a               	cmp d2+2
   380  7697 d010               	bne @c
   381  7699 a58c               	lda nm_w+4
   382  769b c508               	cmp d2
   383  769d d00a               	bne @c
   384  769f a58a               	lda nm_w+2
   385  76a1 c50e               	cmp d3+2
   386  76a3 d004               	bne @c
   387  76a5 a588               	lda nm_w
   388  76a7 c50c               	cmp d3
   389                          @c:
   390  76a9 901b               	bcc @nx
   391  76ab 38                 	sec
   392  76ac a588               	lda nm_w
   393  76ae e50c               	sbc d3
   394  76b0 8588               	sta nm_w
   395  76b2 a58a               	lda nm_w+2
   396  76b4 e50e               	sbc d3+2
   397  76b6 858a               	sta nm_w+2
   398  76b8 a58c               	lda nm_w+4
   399  76ba e508               	sbc d2
   400  76bc 858c               	sta nm_w+4
   401  76be a58e               	lda nm_w+6
   402  76c0 e50a               	sbc d2+2
   403  76c2 858e               	sta nm_w+6
   404  76c4 e604               	inc d1				; a quotient bit (bit 0 is clear after the shift)
   405                          @nx:
   406  76c6 ca                 	dex
   407  76c7 d0ba               	bne @l
   408  76c9 a588850ca58a850e   	+MOV32 nm_w,d3
   409  76d1 a58c8508a58e850a   	+MOV32 nm_w+4,d2
   410  76d9 4698               	lsr nm_s
   411  76db 9006               	bcc @q
   412  76dd a20000             	ldx #d0
   413  76e0 202876             	jsr nm_neg64
   414                          @q:
   415  76e3 4698               	lsr nm_s
   416  76e5 9006               	bcc @r
   417  76e7 a20800             	ldx #d2
   418  76ea 202876             	jsr nm_neg64
   419                          @r:
   420  76ed 60                 	rts
   421                          
   422                          ; D0:D1 as signed decimal text -> A0 (zero terminated, in D_NUMBUF). keeps D0-D7/A1-A6
   423                          itoa:
   424  76ee a5008588a502858a   	+MOV32 d0,nm_w			; nm_w = |D0:D1| (high long first)
   425  76f6 a504858ca506858e   	+MOV32 d1,nm_w+4
   426  76fe 6498               	stz nm_s
   427  7700 a502               	lda d0+2
   428  7702 1008               	bpl @p
   429  7704 e698               	inc nm_s
   430  7706 a28800             	ldx #nm_w
   431  7709 202876             	jsr nm_neg64
   432                          @p:
   433  770c a02801             	ldy #D_NUMBUF+40
   434  770f a90000             	lda #0
   435                          @l:
   436  7712 e220               	+A8
   437  7714 9738               	sta [a6],y
   438  7716 c220               	+A16
   439  7718 a90000             	lda #0				; nm_w = nm_w / 10, A = the remainder
   440  771b a24000             	ldx #64
   441                          @d:
   442  771e 068c               	asl nm_w+4
   443  7720 268e               	rol nm_w+6
   444  7722 2688               	rol nm_w
   445  7724 268a               	rol nm_w+2
   446  7726 2a                 	rol
   447  7727 c90a00             	cmp #10
   448  772a 9005               	bcc @n
   449  772c e90a00             	sbc #10
   450  772f e68c               	inc nm_w+4
   451                          @n:
   452  7731 ca                 	dex
   453  7732 d0ea               	bne @d
   454  7734 093000             	ora #'0'
   455  7737 88                 	dey
   456  7738 a688               	ldx nm_w
   457  773a d0d6               	bne @l
   458  773c a68a               	ldx nm_w+2
   459  773e d0d2               	bne @l
   460  7740 a68c               	ldx nm_w+4
   461  7742 d0ce               	bne @l
   462  7744 a68e               	ldx nm_w+6
   463  7746 d0ca               	bne @l
   464  7748 e220               	+A8
   465  774a 9738               	sta [a6],y
   466  774c c220               	+A16
   467  774e a598               	lda nm_s
   468  7750 f00a               	beq nm_a0y
   469  7752 88                 	dey
   470  7753 a92d00             	lda #'-'
   471  7756 e220               	+A8
   472  7758 9738               	sta [a6],y
   473  775a c220               	+A16
   474                          ; A0 = A6 + Y
   475                          nm_a0y:
   476  775c 98                 	tya
   477  775d 18                 	clc
   478  775e 6538               	adc a6
   479  7760 8520               	sta a0
   480  7762 a53a               	lda a6+2
   481  7764 690000             	adc #0
   482  7767 8522               	sta a0+2
   483  7769 60                 	rts
   484                          
   485                          ; VA (a number) as text -> A0 (zero terminated), no spaces added
   486                          numtext:
   487  776a a08000b738         	+LDD D_VA
   488  776f c90100             	cmp #T_INT
   489  7772 d01d               	bne @f
   490  7774 a08400b7388500c8...	+LDD32 D_VA+4,d0
   491  7781 a08800b7388504c8...	+LDD32 D_VA+8,d1
   492  778e 4cee76             	jmp itoa
   493                          @f:
   494  7791 208e73             	jsr nm_vain
   495  7794 e220               	+A8
   496  7796 a932               	lda #X+18			; 18 significant digits
   497  7798 8f51fc1b           	sta FP_TOA
   498  779c a20000             	ldx #0
   499  779f a00001             	ldy #D_NUMBUF
   500  77a2 bfc0fc1b           -	lda FPASCII,x
   501  77a6 9738               	sta [a6],y
   502  77a8 f00b               	beq @z
   503  77aa e8                 	inx
   504  77ab c8                 	iny
   505  77ac e02000             	cpx #32
   506  77af d0f1               	bne -
   507  77b1 a900               	lda #0
   508  77b3 9738               	sta [a6],y
   509                          @z:
   510  77b5 c220               	+A16
   511  77b7 a00001             	ldy #D_NUMBUF
   512  77ba 205c77             	jsr nm_a0y
   513  77bd a720               	lda [a0]			; -0 is 0
   514  77bf c92d30             	cmp #'-'+'0'*256
   515  77c2 d010               	bne @r
   516  77c4 a00200             	ldy #2
   517  77c7 b720               	lda [a0],y
   518  77c9 29ff00             	and #$00ff
   519  77cc d006               	bne @r
   520  77ce e620d002e622       	+INC32 a0
   521                          @r:
   522  77d4 60                 	rts
   523                          
   524                          ; is the character in A (low byte) a hex digit? -> carry clear and A = its value if so
   525                          nm_hexa:
   526  77d5 29ff00             	and #$00ff
   527  77d8 c96100             	cmp #'a'
   528  77db 9003               	bcc @u
   529  77dd e92000             	sbc #$20
   530                          @u:
   531  77e0 38                 	sec
   532  77e1 e93000             	sbc #'0'
   533  77e4 9014               	bcc @no
   534  77e6 c90a00             	cmp #10
   535  77e9 900d               	bcc @ok
   536  77eb e90700             	sbc #7
   537  77ee c90a00             	cmp #10
   538  77f1 9007               	bcc @no
   539  77f3 c91000             	cmp #16
   540  77f6 b001               	bcs @r
   541                          @ok:
   542  77f8 18                 	clc
   543                          @r:
   544  77f9 60                 	rts
   545                          @no:
   546  77fa 38                 	sec
   547  77fb 60                 	rts
   548                          
   549                          ; is the character in A a digit? carry clear if so. keeps A
   550                          nm_dig:
   551  77fc c93000             	cmp #'0'
   552  77ff 9004               	bcc @no
   553  7801 c93a00             	cmp #'9'+1
   554  7804 60                 	rts
   555                          @no:
   556  7805 38                 	sec
   557  7806 60                 	rts
   558                          
   559                          ; is D0.B a hex digit? -> D0 = its value, carry clear if so
   560                          hexval:
   561  7807 a500               	lda d0
   562  7809 20d577             	jsr nm_hexa
   563  780c b002               	bcs @r
   564  780e 8500               	sta d0
   565                          @r:
   566  7810 60                 	rts
   567                          
   568                          ; D0:D1 = D0:D1 << 1
   569                          nm_x2:
   570  7811 0604               	asl d1
   571  7813 2606               	rol d1+2
   572  7815 2600               	rol d0
   573  7817 2602               	rol d0+2
   574  7819 60                 	rts
   575                          
   576                          ; hex digits at A0 -> D0:D1, D2 = how many. Overflow if more than 16
   577                          hexnum:
   578  781a 64006402           	+CLR32 d0
   579  781e 64046406           	+CLR32 d1
   580  7822 6408640a           	+CLR32 d2
   581                          @l:
   582  7826 a720               	lda [a0]
   583  7828 20d577             	jsr nm_hexa
   584  782b b024               	bcs @e
   585  782d 850c               	sta d3
   586  782f 640e               	stz d3+2
   587  7831 e620d002e622       	+INC32 a0
   588  7837 e608               	inc d2
   589  7839 a508               	lda d2
   590  783b c91100             	cmp #17
   591  783e b012               	bcs @ov
   592  7840 a20400             	ldx #4
   593  7843 201178             -	jsr nm_x2
   594  7846 ca                 	dex
   595  7847 d0fa               	bne -
   596  7849 a504               	lda d1
   597  784b 050c               	ora d3
   598  784d 8504               	sta d1
   599  784f 80d5               	bra @l
   600                          @e:
   601  7851 60                 	rts
   602                          @ov:
   603  7852 4c3474             	jmp nm_ov
   604                          
   605                          ; a number at A0 -> VA, A0 after it. N set (D0 = -1) if there isn't one. Forms: 123 (an
   606                          ; integer), 1.5 or 1E10 (a float), &HFF or 0FFh (hex, 64 bits)
   607                          parsenum:
   608  7855 a720               	lda [a0]
   609  7857 29ff00             	and #$00ff
   610  785a c92600             	cmp #'&'
   611  785d d02b               	bne @h
   612  785f a00100             	ldy #1
   613  7862 b720               	lda [a0],y
   614  7864 29ff00             	and #$00ff
   615  7867 c94800             	cmp #'H'
   616  786a f005               	beq @amp
   617  786c c96800             	cmp #'h'
   618  786f d016               	bne @fl
   619                          @amp:
   620  7871 18a5206902008520...	+ADDI32 2,a0
   621  7880 201a78             	jsr hexnum
   622  7883 a508               	lda d2
   623  7885 d02d               	bne @int
   624                          @fl:
   625  7887 828001             	brl @fail
   626                          @h:
   627  788a a00000             	ldy #0				; hex with an h at the end? (it has to start with a digit)
   628                          @hl:
   629  788d b720               	lda [a0],y
   630  788f 20d577             	jsr nm_hexa
   631  7892 b003               	bcs @he
   632  7894 c8                 	iny
   633  7895 80f6               	bra @hl
   634                          @he:
   635  7897 c00000             	cpy #0
   636  789a f023               	beq @dec
   637  789c b720               	lda [a0],y
   638  789e 29ff00             	and #$00ff
   639  78a1 c94800             	cmp #'H'
   640  78a4 f005               	beq @hx
   641  78a6 c96800             	cmp #'h'
   642  78a9 d014               	bne @dec
   643                          @hx:
   644  78ab 201a78             	jsr hexnum
   645  78ae e620d002e622       	+INC32 a0			; the h
   646                          @int:
   647  78b4 201f80             	jsr setint
   648  78b7 a90000             	lda #0
   649  78ba 8500               	sta d0
   650  78bc 8502               	sta d0+2
   651  78be 60                 	rts
   652                          @dec:
   653  78bf a00000             	ldy #0				; Y: length so far
   654  78c2 a20000             	ldx #0				; digits
   655  78c5 649a               	stz nm_f			; float?
   656                          @d1:
   657  78c7 b720               	lda [a0],y
   658  78c9 29ff00             	and #$00ff
   659  78cc 20fc77             	jsr nm_dig
   660  78cf b004               	bcs @pt
   661  78d1 c8                 	iny
   662  78d2 e8                 	inx
   663  78d3 80f2               	bra @d1
   664                          @pt:
   665  78d5 c92e00             	cmp #'.'
   666  78d8 d011               	bne @ex
   667  78da e69a               	inc nm_f
   668  78dc c8                 	iny
   669                          @d2:
   670  78dd b720               	lda [a0],y
   671  78df 29ff00             	and #$00ff
   672  78e2 20fc77             	jsr nm_dig
   673  78e5 b004               	bcs @ex
   674  78e7 c8                 	iny
   675  78e8 e8                 	inx
   676  78e9 80f2               	bra @d2
   677                          @ex:
   678  78eb 869c               	stx nm_n
   679  78ed 8a                 	txa
   680  78ee f03b               	beq @chk			; no digits: fails below
   681  78f0 b720               	lda [a0],y
   682  78f2 29ff00             	and #$00ff
   683  78f5 c94500             	cmp #'E'
   684  78f8 f005               	beq @e1
   685  78fa c96500             	cmp #'e'
   686  78fd d02c               	bne @chk
   687                          @e1:
   688  78ff bb                 	tyx				; in case it isn't an exponent
   689  7900 c8                 	iny
   690  7901 b720               	lda [a0],y
   691  7903 29ff00             	and #$00ff
   692  7906 c92b00             	cmp #'+'
   693  7909 f005               	beq @e2
   694  790b c92d00             	cmp #'-'
   695  790e d001               	bne @e3
   696                          @e2:
   697  7910 c8                 	iny
   698                          @e3:
   699  7911 b720               	lda [a0],y
   700  7913 29ff00             	and #$00ff
   701  7916 20fc77             	jsr nm_dig
   702  7919 9003               	bcc @e4
   703  791b 9b                 	txy				; not an exponent after all
   704  791c 800d               	bra @chk
   705                          @e4:
   706  791e e69a               	inc nm_f
   707                          @e5:
   708  7920 c8                 	iny
   709  7921 b720               	lda [a0],y
   710  7923 29ff00             	and #$00ff
   711  7926 20fc77             	jsr nm_dig
   712  7929 90f5               	bcc @e5
   713                          @chk:
   714  792b 849e               	sty nm_len			; nm_st = the start, A0 after the number
   715  792d a52085a0a52285a2   	+MOV32 a0,nm_st
   716  7935 98                 	tya
   717  7936 18                 	clc
   718  7937 6520               	adc a0
   719  7939 8520               	sta a0
   720  793b a522               	lda a0+2
   721  793d 690000             	adc #0
   722  7940 8522               	sta a0+2
   723  7942 a59c               	lda nm_n
   724  7944 d003               	bne @nz
   725  7946 4c0a7a             	jmp @fail
   726                          @nz:
   727  7949 a59a               	lda nm_f
   728  794b d075               	bne @flt
   729  794d a59c               	lda nm_n
   730  794f c91400             	cmp #20
   731  7952 b06e               	bcs @flt
   732                          	; an integer of up to 19 digits (too big for 64 bits signed: a float)
   733  7954 64006402           	+CLR32 d0
   734  7958 64046406           	+CLR32 d1
   735  795c a00000             	ldy #0
   736                          @il:
   737  795f c49e               	cpy nm_len
   738  7961 f058               	beq @ichk
   739  7963 201178             	jsr nm_x2			; *2
   740  7966 a5008590a5028592   	+MOV32 d0,nm_t
   741  796e a5048594a5068596   	+MOV32 d1,nm_t+4
   742  7976 201178             	jsr nm_x2			; *8
   743  7979 201178             	jsr nm_x2
   744  797c b7a0               	lda [nm_st],y			; + the digit
   745  797e 29ff00             	and #$00ff
   746  7981 38                 	sec
   747  7982 e93000             	sbc #'0'
   748  7985 18                 	clc
   749  7986 6504               	adc d1
   750  7988 8504               	sta d1
   751  798a a506               	lda d1+2
   752  798c 690000             	adc #0
   753  798f 8506               	sta d1+2
   754  7991 a500               	lda d0
   755  7993 690000             	adc #0
   756  7996 8500               	sta d0
   757  7998 a502               	lda d0+2
   758  799a 690000             	adc #0
   759  799d 8502               	sta d0+2
   760  799f 18                 	clc				; + *2
   761  79a0 a504               	lda d1
   762  79a2 6594               	adc nm_t+4
   763  79a4 8504               	sta d1
   764  79a6 a506               	lda d1+2
   765  79a8 6596               	adc nm_t+6
   766  79aa 8506               	sta d1+2
   767  79ac a500               	lda d0
   768  79ae 6590               	adc nm_t
   769  79b0 8500               	sta d0
   770  79b2 a502               	lda d0+2
   771  79b4 6592               	adc nm_t+2
   772  79b6 8502               	sta d0+2
   773  79b8 c8                 	iny
   774  79b9 80a4               	bra @il
   775                          @ichk:
   776  79bb a502               	lda d0+2
   777  79bd 3003               	bmi @flt
   778  79bf 4cb478             	jmp @int
   779                          @flt:
   780                          	; the driver reads it
   781  79c2 a59e               	lda nm_len
   782  79c4 c92000             	cmp #32
   783  79c7 b041               	bcs @fail
   784  79c9 a00000             	ldy #0
   785  79cc e220               	+A8
   786  79ce c49e               -	cpy nm_len
   787  79d0 f00a               	beq +
   788  79d2 b7a0               	lda [nm_st],y
   789  79d4 bb                 	tyx
   790  79d5 9fc0fc1b           	sta FPASCII,x
   791  79d9 c8                 	iny
   792  79da 80f2               	bra -
   793  79dc bb                 +	tyx
   794  79dd a900               	lda #0
   795  79df 9fc0fc1b           	sta FPASCII,x
   796  79e3 a920               	lda #X
   797  79e5 8f50fc1b           	sta FP_FROMA
   798  79e9 afbffc1b           	lda FPCOND
   799  79ed c220               	+A16
   800  79ef 294000             	and #$40
   801  79f2 d016               	bne @fail
   802  79f4 20f473             	jsr fcheck
   803  79f7 20a873             	jsr nm_vaout
   804  79fa a90200             	lda #T_FLT
   805  79fd a080009738         	+STD D_VA
   806  7a02 a90000             	lda #0
   807  7a05 8500               	sta d0
   808  7a07 8502               	sta d0+2
   809  7a09 60                 	rts
   810                          @fail:
   811  7a0a a9ffff             	lda #$ffff
   812  7a0d 8500               	sta d0
   813  7a0f 8502               	sta d0+2
   814  7a11 60                 	rts
   815                          
   816                          ; text at A0, length D0, to a number in VA. D0 = 0 if it was all a number (spaces around
   817                          ; it are fine), 1 if a number had other text after it, -1 if there was no number (VA = 0)
   818                          strnum:
   819  7a12 a502               	lda d0+2
   820  7a14 d007               	bne @63
   821  7a16 a500               	lda d0
   822  7a18 c94000             	cmp #64
   823  7a1b 9003               	bcc @c
   824                          @63:
   825  7a1d a93f00             	lda #63
   826                          @c:
   827  7a20 aa                 	tax
   828  7a21 18a5386940018524...	+LEAD D_SCRATCH,a1
   829  7a30 a00000             	ldy #0
   830  7a33 e220               	+A8
   831  7a35 e00000             	cpx #0
   832  7a38 f008               	beq @z
   833  7a3a b720               -	lda [a0],y
   834  7a3c 9724               	sta [a1],y
   835  7a3e c8                 	iny
   836  7a3f ca                 	dex
   837  7a40 d0f8               	bne -
   838                          @z:
   839  7a42 a900               	lda #0
   840  7a44 9724               	sta [a1],y
   841  7a46 c220               	+A16
   842  7a48 a5248520a5268522   	+MOV32 a1,a0
   843  7a50 208d10             	jsr peeka0
   844  7a53 641c641e           	+CLR32 d7			; negative
   845  7a57 a500               	lda d0
   846  7a59 29ff00             	and #$00ff
   847  7a5c c92d00             	cmp #'-'
   848  7a5f d004               	bne @pl
   849  7a61 e61c               	inc d7
   850  7a63 8005               	bra @sg
   851                          @pl:
   852  7a65 c92b00             	cmp #'+'
   853  7a68 d006               	bne @n
   854                          @sg:
   855  7a6a e620d002e622       	+INC32 a0
   856                          @n:
   857  7a70 a720               	lda [a0]
   858  7a72 29ff00             	and #$00ff
   859  7a75 c92e00             	cmp #'.'
   860  7a78 f00a               	beq @p
   861  7a7a c92600             	cmp #'&'
   862  7a7d f005               	beq @p
   863  7a7f 20fc77             	jsr nm_dig
   864  7a82 b02a               	bcs @none
   865                          @p:
   866  7a84 205578             	jsr parsenum			; (keeps D7)
   867  7a87 a502               	lda d0+2
   868  7a89 3023               	bmi @none
   869  7a8b a51c               	lda d7
   870  7a8d f00d               	beq @e
   871  7a8f d422d420           	+PUSH32 a0
   872  7a93 202a3d             	jsr negva
   873  7a96 688520688522       	+POP32 a0
   874                          @e:
   875  7a9c 208d10             	jsr peeka0
   876  7a9f a500               	lda d0
   877  7aa1 29ff00             	and #$00ff
   878  7aa4 f003               	beq @s
   879  7aa6 a90100             	lda #1
   880                          @s:
   881  7aa9 6402               	stz d0+2
   882  7aab 8500               	sta d0
   883  7aad 60                 	rts
   884                          @none:
   885  7aae 64006402           	+CLR32 d0
   886  7ab2 64046406           	+CLR32 d1
   887  7ab6 201f80             	jsr setint
   888  7ab9 a9ffff             	lda #$ffff
   889  7abc 8500               	sta d0
   890  7abe 8502               	sta d0+2
   891  7ac0 60                 	rts
   892                          
   893                          ; ---------------------------------------------------------------- strings
   894                          
   895                          ; D1 = (D0 + 1) and -2
   896                          nm_even:
   897  7ac1 18                 	clc
   898  7ac2 a500               	lda d0
   899  7ac4 690100             	adc #1
   900  7ac7 29feff             	and #$fffe
   901  7aca 8504               	sta d1
   902  7acc a502               	lda d0+2
   903  7ace 690000             	adc #0
   904  7ad1 8506               	sta d1+2
   905  7ad3 60                 	rts
   906                          
   907                          ; room for D0 bytes of temporary string -> A0. keeps D0
   908                          talloc:
   909  7ad4 20c17a             	jsr nm_even
   910  7ad7 a02000b7388520c8...	+LDD32 D_TMPPTR,a0
   911  7ae4 38a520e5048520a5...	+SUB32 d1,a0
   912  7af1 a01e00             	ldy #D_STRTOP+2
   913  7af4 a522               	lda a0+2
   914  7af6 d738               	cmp [a6],y
   915  7af8 d007               	bne @c
   916  7afa a01c00             	ldy #D_STRTOP
   917  7afd a520               	lda a0
   918  7aff d738               	cmp [a6],y
   919                          @c:
   920  7b01 b003               	bcs @ok
   921  7b03 4c4674             	jmp nm_om
   922                          @ok:
   923  7b06 a02000a5209738c8...	+STD32 a0,D_TMPPTR
   924  7b13 60                 	rts
   925                          
   926                          ; copy D0 bytes from A0 to A1 (A0 and A1 end after them, D0 = 0)
   927                          copyb:
   928  7b14 a500               	lda d0
   929  7b16 0502               	ora d0+2
   930  7b18 f03f               	beq @r
   931  7b1a a00000             	ldy #0
   932  7b1d a600               	ldx d0				; X: the count mod 65536, D0+2: the 64K rounds left
   933  7b1f d002               	bne @l
   934  7b21 c602               	dec d0+2
   935                          @l:
   936  7b23 e220               	+A8
   937  7b25 b720               	lda [a0],y
   938  7b27 9724               	sta [a1],y
   939  7b29 c220               	+A16
   940  7b2b c8                 	iny
   941  7b2c d004               	bne @n
   942  7b2e e622               	inc a0+2
   943  7b30 e626               	inc a1+2
   944                          @n:
   945  7b32 ca                 	dex
   946  7b33 d0ee               	bne @l
   947  7b35 a502               	lda d0+2
   948  7b37 f004               	beq @d
   949  7b39 c602               	dec d0+2
   950  7b3b 80e6               	bra @l
   951                          @d:
   952  7b3d 6400               	stz d0
   953  7b3f 98                 	tya
   954  7b40 18                 	clc
   955  7b41 6520               	adc a0
   956  7b43 8520               	sta a0
   957  7b45 a522               	lda a0+2
   958  7b47 690000             	adc #0
   959  7b4a 8522               	sta a0+2
   960  7b4c 98                 	tya
   961  7b4d 18                 	clc
   962  7b4e 6524               	adc a1
   963  7b50 8524               	sta a1
   964  7b52 a526               	lda a1+2
   965  7b54 690000             	adc #0
   966  7b57 8526               	sta a1+2
   967                          @r:
   968  7b59 60                 	rts
   969                          
   970                          ; VA = a new temporary string of D0 bytes -> A0 = where to put them. keeps D0
   971                          mkstr:
   972  7b5a a502               	lda d0+2
   973  7b5c d026               	bne nm_lsj
   974  7b5e 20d47a             	jsr talloc
   975                          nm_setstr:
   976  7b61 a90300             	lda #T_STR
   977  7b64 a080009738         	+STD D_VA
   978  7b69 a08400a5209738c8...	+STD32 a0,D_VA+4
   979  7b76 a08800a5009738c8...	+STD32 d0,D_VA+8
   980  7b83 60                 	rts
   981                          nm_lsj:
   982  7b84 4c4c74             	jmp nm_ls
   983                          
   984                          ; VA = VB + VA (strings)
   985                          concat:
   986  7b87 a09800b7388500c8...	+LDD32 D_VB+8,d0
   987  7b94 a08800             	ldy #D_VA+8
   988  7b97 18                 	clc
   989  7b98 a500               	lda d0
   990  7b9a 7738               	adc [a6],y
   991  7b9c 8500               	sta d0
   992  7b9e c8                 	iny
   993  7b9f c8                 	iny
   994  7ba0 a502               	lda d0+2
   995  7ba2 7738               	adc [a6],y
   996  7ba4 8502               	sta d0+2
   997  7ba6 d0dc               	bne nm_lsj
   998  7ba8 20d47a             	jsr talloc
   999  7bab a5208524a5228526   	+MOV32 a0,a1
  1000  7bb3 d422d420           	+PUSH32 a0
  1001  7bb7 d402d400           	+PUSH32 d0
  1002  7bbb a09400b7388520c8...	+LDD32 D_VB+4,a0
  1003  7bc8 a09800b7388500c8...	+LDD32 D_VB+8,d0
  1004  7bd5 20147b             	jsr copyb
  1005  7bd8 a08400b7388520c8...	+LDD32 D_VA+4,a0
  1006  7be5 a08800b7388500c8...	+LDD32 D_VA+8,d0
  1007  7bf2 20147b             	jsr copyb
  1008  7bf5 688500688502       	+POP32 d0
  1009  7bfb 688520688522       	+POP32 a0
  1010  7c01 825dff             	brl nm_setstr
  1011                          
  1012                          ; nm_sz = the size of a heap block holding as many characters as the long at direct
  1013                          ; page X (BLKSIZE: ((n + 1) and -2) + 8)
  1014                          nm_bsz:
  1015  7c04 18                 	clc
  1016  7c05 b500               	lda 0,x
  1017  7c07 690900             	adc #9
  1018  7c0a 29feff             	and #$fffe
  1019  7c0d 85ac               	sta nm_sz
  1020  7c0f b502               	lda 2,x
  1021  7c11 690000             	adc #0
  1022  7c14 85ae               	sta nm_sz+2
  1023  7c16 60                 	rts
  1024                          
  1025                          ; D1 = BLKSIZE(D0)
  1026                          nm_blksz:
  1027  7c17 a20000             	ldx #d0
  1028  7c1a 20047c             	jsr nm_bsz
  1029  7c1d a5ac8504a5ae8506   	+MOV32 nm_sz,d1
  1030  7c25 60                 	rts
  1031                          
  1032                          ; A0 = STRTOP, A2 = A0 + D1: carry set if A2 <= TMPPTR (it fits)
  1033                          nm_fit:
  1034  7c26 a01c00b7388520c8...	+LDD32 D_STRTOP,a0
  1035  7c33 18                 	clc
  1036  7c34 a520               	lda a0
  1037  7c36 6504               	adc d1
  1038  7c38 8528               	sta a2
  1039  7c3a a522               	lda a0+2
  1040  7c3c 6506               	adc d1+2
  1041  7c3e 852a               	sta a2+2
  1042  7c40 a02200             	ldy #D_TMPPTR+2
  1043  7c43 b738               	lda [a6],y
  1044  7c45 c52a               	cmp a2+2
  1045  7c47 d007               	bne @r
  1046  7c49 a02000             	ldy #D_TMPPTR
  1047  7c4c b738               	lda [a6],y
  1048  7c4e c528               	cmp a2
  1049                          @r:
  1050  7c50 60                 	rts
  1051                          
  1052                          ; store the string VA in the descriptor at A1 (a string variable)
  1053                          strassign:
  1054  7c51 a08800b7388500c8...	+LDD32 D_VA+8,d0
  1055  7c5e a500               	lda d0
  1056  7c60 0502               	ora d0+2
  1057  7c62 d018               	bne @ne
  1058  7c64 20597d             	jsr freestr			; empty
  1059  7c67 a90000             	lda #0
  1060  7c6a 8724               	sta [a1]
  1061  7c6c a00200             	ldy #2
  1062  7c6f 9724               	sta [a1],y
  1063  7c71 a00400             	ldy #4
  1064  7c74 9724               	sta [a1],y
  1065  7c76 a00600             	ldy #6
  1066  7c79 9724               	sta [a1],y
  1067  7c7b 60                 	rts
  1068                          @ne:
  1069  7c7c 20177c             	jsr nm_blksz
  1070  7c7f 20267c             	jsr nm_fit
  1071  7c82 b045               	bcs @ok
  1072  7c84 d402d400           	+PUSH32 d0
  1073  7c88 d406d404           	+PUSH32 d1
  1074  7c8c d426d424           	+PUSH32 a1
  1075  7c90 18a5386984008540...	+LEAD D_VA+4,t0			; the source can move too
  1076  7c9f a04400a5409738c8...	+STD32 t0,D_GCROOT
  1077  7cac 20f37d             	jsr gc
  1078  7caf 688524688526       	+POP32 a1
  1079  7cb5 688504688506       	+POP32 d1
  1080  7cbb 688500688502       	+POP32 d0
  1081  7cc1 20267c             	jsr nm_fit
  1082  7cc4 b003               	bcs @ok
  1083  7cc6 4c4674             	jmp nm_om
  1084                          @ok:
  1085  7cc9 a01c00a5289738c8...	+STD32 a2,D_STRTOP
  1086  7cd6 a524               	lda a1				; owner
  1087  7cd8 8720               	sta [a0]
  1088  7cda a00200             	ldy #2
  1089  7cdd a526               	lda a1+2
  1090  7cdf 9720               	sta [a0],y
  1091  7ce1 a00400             	ldy #4				; length
  1092  7ce4 a500               	lda d0
  1093  7ce6 9720               	sta [a0],y
  1094  7ce8 a00600             	ldy #6
  1095  7ceb a502               	lda d0+2
  1096  7ced 9720               	sta [a0],y
  1097  7cef 18a5206908008520...	+ADDI32 8,a0
  1098  7cfe a520852ca522852e   	+MOV32 a0,a3			; the characters
  1099  7d06 d402d400           	+PUSH32 d0
  1100  7d0a d426d424           	+PUSH32 a1
  1101  7d0e d42ed42c           	+PUSH32 a3
  1102  7d12 a5208524a5228526   	+MOV32 a0,a1
  1103  7d1a a08400b7388520c8...	+LDD32 D_VA+4,a0
  1104  7d27 20147b             	jsr copyb
  1105  7d2a 68852c68852e       	+POP32 a3
  1106  7d30 688524688526       	+POP32 a1
  1107  7d36 688500688502       	+POP32 d0
  1108  7d3c 20597d             	jsr freestr
  1109  7d3f a52c               	lda a3
  1110  7d41 8724               	sta [a1]
  1111  7d43 a00200             	ldy #2
  1112  7d46 a52e               	lda a3+2
  1113  7d48 9724               	sta [a1],y
  1114  7d4a a00400             	ldy #4
  1115  7d4d a500               	lda d0
  1116  7d4f 9724               	sta [a1],y
  1117  7d51 a00600             	ldy #6
  1118  7d54 a502               	lda d0+2
  1119  7d56 9724               	sta [a1],y
  1120                          nm_rts:
  1121  7d58 60                 	rts
  1122                          
  1123                          ; the descriptor at A1 lets go of its heap block. keeps D0/A1/A3
  1124                          freestr:
  1125  7d59 a724               	lda [a1]
  1126  7d5b 8508               	sta d2
  1127  7d5d a00200             	ldy #2
  1128  7d60 b724               	lda [a1],y
  1129  7d62 850a               	sta d2+2
  1130  7d64 0508               	ora d2
  1131  7d66 f0f0               	beq nm_rts
  1132  7d68 a508               	lda d2				; only a heap block can be let go of (a parameter can
  1133  7d6a 4a                 	lsr				; point at program text or a temporary string)
  1134  7d6b b0eb               	bcs nm_rts
  1135  7d6d a01800b7388540c8...	+LDD32 D_STRBOT,t0
  1136  7d7a a50ac542d004a508...	+CMP32 t0,d2
  1137  7d84 906c               	bcc @r
  1138  7d86 a01c00b7388540c8...	+LDD32 D_STRTOP,t0
  1139  7d93 a50ac542d004a508...	+CMP32 t0,d2
  1140  7d9d b053               	bcs @r
  1141  7d9f 38                 	sec
  1142  7da0 a508               	lda d2
  1143  7da2 e90800             	sbc #8
  1144  7da5 8528               	sta a2
  1145  7da7 a50a               	lda d2+2
  1146  7da9 e90000             	sbc #0
  1147  7dac 852a               	sta a2+2
  1148  7dae a728               	lda [a2]			; the block's owner must be A1
  1149  7db0 c524               	cmp a1
  1150  7db2 d03e               	bne @r
  1151  7db4 a00200             	ldy #2
  1152  7db7 b728               	lda [a2],y
  1153  7db9 c526               	cmp a1+2
  1154  7dbb d035               	bne @r
  1155  7dbd a90000             	lda #0
  1156  7dc0 8728               	sta [a2]
  1157  7dc2 9728               	sta [a2],y
  1158  7dc4 a00400             	ldy #4				; its length
  1159  7dc7 b728               	lda [a2],y
  1160  7dc9 8540               	sta t0
  1161  7dcb a00600             	ldy #6
  1162  7dce b728               	lda [a2],y
  1163  7dd0 8542               	sta t0+2
  1164  7dd2 a24000             	ldx #t0
  1165  7dd5 20047c             	jsr nm_bsz
  1166  7dd8 a5ac8504a5ae8506   	+MOV32 nm_sz,d1
  1167  7de0 a02400             	ldy #D_GARBAGE
  1168  7de3 18                 	clc
  1169  7de4 b738               	lda [a6],y
  1170  7de6 6504               	adc d1
  1171  7de8 9738               	sta [a6],y
  1172  7dea c8                 	iny
  1173  7deb c8                 	iny
  1174  7dec b738               	lda [a6],y
  1175  7dee 6506               	adc d1+2
  1176  7df0 9738               	sta [a6],y
  1177                          @r:
  1178  7df2 60                 	rts
  1179                          
  1180                          ; garbage collection: slide the live strings in the heap down over the dead ones. A live
  1181                          ; block's owner still points at it. D_GCROOT, if set, is one more string pointer to update.
  1182                          ; keeps all the pseudo registers
  1183                          gc:
  1184  7df3 a05c07b7388580c8...	+LDD32 D_GCFLOOR,nm_p		; in an FN/PROC call: only what the call made
  1185  7e00 a5800582           	+TST32 nm_p
  1186  7e04 d00d               	bne @fl
  1187  7e06 a01800b7388580c8...	+LDD32 D_STRBOT,nm_p
  1188                          @fl:
  1189  7e13 a5808584a5828586   	+MOV32 nm_p,nm_q		; nm_p: from, nm_q: to
  1190  7e1b a01c00b73885a4c8...	+LDD32 D_STRTOP,nm_top
  1191  7e28 a04400b73885b4c8...	+LDD32 D_GCROOT,nm_root
  1192                          @l:
  1193  7e35 a582c5a6d004a580...	+CMP32 nm_top,nm_p
  1194  7e3f 9042               	bcc @go
  1195  7e41 a01c00a5849738c8...	+STD32 nm_q,D_STRTOP
  1196  7e4e a02400a900009738...	+CLRD32 D_GARBAGE
  1197  7e5a a04400a900009738...	+CLRD32 D_GCROOT
  1198  7e66 60                 	rts
  1199                          @same:
  1200  7e67 18a58465ac8584a5...	+ADD32 nm_sz,nm_q
  1201                          @dead:
  1202  7e74 18a58065ac8580a5...	+ADD32 nm_sz,nm_p
  1203  7e81 80b2               	bra @l
  1204                          @go:
  1205  7e83 a00400             	ldy #4				; the length
  1206  7e86 b780               	lda [nm_p],y
  1207  7e88 85a8               	sta nm_bl
  1208  7e8a c8                 	iny
  1209  7e8b c8                 	iny
  1210  7e8c b780               	lda [nm_p],y
  1211  7e8e 85aa               	sta nm_bl+2
  1212  7e90 a2a800             	ldx #nm_bl
  1213  7e93 20047c             	jsr nm_bsz
  1214  7e96 a780               	lda [nm_p]			; owner
  1215  7e98 85b0               	sta nm_own
  1216  7e9a a00200             	ldy #2
  1217  7e9d b780               	lda [nm_p],y
  1218  7e9f 85b2               	sta nm_own+2
  1219  7ea1 05b0               	ora nm_own
  1220  7ea3 f0cf               	beq @dead
  1221  7ea5 18                 	clc				; nm_e = from + 8
  1222  7ea6 a580               	lda nm_p
  1223  7ea8 690800             	adc #8
  1224  7eab 85bc               	sta nm_e
  1225  7ead a582               	lda nm_p+2
  1226  7eaf 690000             	adc #0
  1227  7eb2 85be               	sta nm_e+2
  1228  7eb4 a7b0               	lda [nm_own]
  1229  7eb6 c5bc               	cmp nm_e
  1230  7eb8 d0ba               	bne @dead
  1231  7eba b7b0               	lda [nm_own],y
  1232  7ebc c5be               	cmp nm_e+2
  1233  7ebe d0b4               	bne @dead
  1234  7ec0 18                 	clc				; the owner points at the new place
  1235  7ec1 a584               	lda nm_q
  1236  7ec3 690800             	adc #8
  1237  7ec6 87b0               	sta [nm_own]
  1238  7ec8 a586               	lda nm_q+2
  1239  7eca 690000             	adc #0
  1240  7ecd 97b0               	sta [nm_own],y
  1241  7ecf a5b4               	lda nm_root
  1242  7ed1 05b6               	ora nm_root+2
  1243  7ed3 f04c               	beq @mv
  1244  7ed5 a7b4               	lda [nm_root]			; root pointer
  1245  7ed7 85b8               	sta nm_r
  1246  7ed9 b7b4               	lda [nm_root],y
  1247  7edb 85ba               	sta nm_r+2
  1248  7edd a5bac5bed004a5b8...	+CMP32 nm_e,nm_r
  1249  7ee7 9038               	bcc @mv
  1250  7ee9 18a5bc65a885bca5...	+ADD32 nm_bl,nm_e
  1251  7ef6 a5bac5bed004a5b8...	+CMP32 nm_e,nm_r
  1252  7f00 f002               	beq @rt
  1253  7f02 b01d               	bcs @mv
  1254                          @rt:
  1255  7f04 18                 	clc
  1256  7f05 a5b8               	lda nm_r
  1257  7f07 6584               	adc nm_q
  1258  7f09 85b8               	sta nm_r
  1259  7f0b a5ba               	lda nm_r+2
  1260  7f0d 6586               	adc nm_q+2
  1261  7f0f 85ba               	sta nm_r+2
  1262  7f11 38                 	sec
  1263  7f12 a5b8               	lda nm_r
  1264  7f14 e580               	sbc nm_p
  1265  7f16 87b4               	sta [nm_root]
  1266  7f18 a00200             	ldy #2
  1267  7f1b a5ba               	lda nm_r+2
  1268  7f1d e582               	sbc nm_p+2
  1269  7f1f 97b4               	sta [nm_root],y
  1270                          @mv:
  1271  7f21 a586c582d004a584...	+CMP32 nm_p,nm_q
  1272  7f2b d003               	bne @cp
  1273  7f2d 4c677e             	jmp @same
  1274                          @cp:
  1275  7f30 a5ae               	lda nm_sz+2			; X = words to move
  1276  7f32 4a                 	lsr
  1277  7f33 a5ac               	lda nm_sz
  1278  7f35 6a                 	ror
  1279  7f36 aa                 	tax
  1280  7f37 a00000             	ldy #0
  1281                          @c:
  1282  7f3a b780               	lda [nm_p],y
  1283  7f3c 9784               	sta [nm_q],y
  1284  7f3e c8                 	iny
  1285  7f3f c8                 	iny
  1286  7f40 d004               	bne @cn
  1287  7f42 e682               	inc nm_p+2
  1288  7f44 e686               	inc nm_q+2
  1289                          @cn:
  1290  7f46 ca                 	dex
  1291  7f47 d0f1               	bne @c
  1292  7f49 98                 	tya
  1293  7f4a 18                 	clc
  1294  7f4b 6580               	adc nm_p
  1295  7f4d 8580               	sta nm_p
  1296  7f4f a582               	lda nm_p+2
  1297  7f51 690000             	adc #0
  1298  7f54 8582               	sta nm_p+2
  1299  7f56 98                 	tya
  1300  7f57 18                 	clc
  1301  7f58 6584               	adc nm_q
  1302  7f5a 8584               	sta nm_q
  1303  7f5c a586               	lda nm_q+2
  1304  7f5e 690000             	adc #0
  1305  7f61 8586               	sta nm_q+2
  1306  7f63 82cffe             	brl @l
  1307                          
  1308                          ; ---------------------------------------------------------------- evaluation helpers
  1309                          
  1310                          evalnum:
  1311  7f66 20683b             	jsr eval
  1312  7f69 a08000b738         	+LDD D_VA
  1313  7f6e c90300             	cmp #T_STR
  1314  7f71 f001               	beq @tm
  1315  7f73 60                 	rts
  1316                          @tm:
  1317  7f74 4c4074             	jmp nm_tm
  1318                          
  1319                          evalstr:
  1320  7f77 20683b             	jsr eval
  1321  7f7a a08000b738         	+LDD D_VA
  1322  7f7f c90300             	cmp #T_STR
  1323  7f82 d001               	bne @tm
  1324  7f84 60                 	rts
  1325                          @tm:
  1326  7f85 4c4074             	jmp nm_tm
  1327                          
  1328                          ; -> D0:D1
  1329                          evalint:
  1330  7f88 20667f             	jsr evalnum
  1331  7f8b 18a5386980008520...	+LEAD D_VA,a0
  1332  7f9a 4c5274             	jmp toint
  1333                          
  1334                          ; a 24 bit address -> D1
  1335                          evaladdr:
  1336  7f9d 20887f             	jsr evalint
  1337  7fa0 a506               	lda d1+2
  1338  7fa2 c90001             	cmp #$0100
  1339  7fa5 800c               	bra nm_chk
  1340                          
  1341                          ; 0-255 -> D1
  1342                          evalbyte:
  1343  7fa7 20887f             	jsr evalint
  1344  7faa a506               	lda d1+2
  1345  7fac d00e               	bne nm_fcj
  1346  7fae a504               	lda d1
  1347  7fb0 c90001             	cmp #256
  1348                          nm_chk:					; carry clear and D0 = 0, or Illegal function call
  1349  7fb3 b007               	bcs nm_fcj
  1350  7fb5 a500               	lda d0
  1351  7fb7 0502               	ora d0+2
  1352  7fb9 d001               	bne nm_fcj
  1353  7fbb 60                 	rts
  1354                          nm_fcj:
  1355  7fbc 4c3a74             	jmp nm_fc
  1356                          
  1357                          ; a condition -> D0 = 0 if false (Z set if so)
  1358                          evaltruth:
  1359  7fbf 20667f             	jsr evalnum
  1360  7fc2 a08000b738         	+LDD D_VA
  1361  7fc7 c90100             	cmp #T_INT
  1362  7fca d021               	bne @f
  1363  7fcc a08400b7388500c8...	+LDD32 D_VA+4,d0
  1364  7fd9 a08800             	ldy #D_VA+8
  1365  7fdc b738               	lda [a6],y
  1366  7fde 0500               	ora d0
  1367  7fe0 8500               	sta d0
  1368  7fe2 c8                 	iny
  1369  7fe3 c8                 	iny
  1370  7fe4 b738               	lda [a6],y
  1371  7fe6 0502               	ora d0+2
  1372  7fe8 8502               	sta d0+2
  1373  7fea 0500               	ora d0
  1374  7fec 60                 	rts
  1375                          @f:
  1376  7fed 208e73             	jsr nm_vain
  1377  7ff0 20e273             	jsr nm_class
  1378  7ff3 290100             	and #1
  1379  7ff6 490100             	eor #1
  1380  7ff9 6402               	stz d0+2
  1381  7ffb 8500               	sta d0
  1382  7ffd 60                 	rts
  1383                          
  1384                          ; ( number ) -> VA
  1385                          pnum:
  1386  7ffe a928008500209e0f   	+EXPECT '('
  1387  8006 20667f             	jsr evalnum
  1388  8009 800b               	bra nm_close
  1389                          
  1390                          ; ( string ) -> VA
  1391                          pstrarg:
  1392  800b a928008500209e0f   	+EXPECT '('
  1393  8013 20777f             	jsr evalstr
  1394                          nm_close:
  1395  8016 a929008500209e0f   	+EXPECT ')'
  1396  801e 60                 	rts
  1397                          
  1398                          ; VA = the integer D0:D1
  1399                          setint:
  1400  801f a90100             	lda #T_INT
  1401  8022 a080009738         	+STD D_VA
  1402  8027 a08400             	ldy #D_VA+4
  1403  802a a20000             	ldx #0
  1404  802d b500               -	lda d0,x
  1405  802f 9738               	sta [a6],y
  1406  8031 c8                 	iny
  1407  8032 c8                 	iny
  1408  8033 e8                 	inx
  1409  8034 e8                 	inx
  1410  8035 e00800             	cpx #8
  1411  8038 d0f3               	bne -
  1412  803a 60                 	rts

; ******** Source: b816.a
    32                          	; numbers, strings, evaluation helpers

; ******** Source: b816func.a
     1                          ; IML BASIC 65816: module func (see docs/basic816.md)
     2                          	!al
     3                          	!rl
     4                          
     5                          ; numeric functions, time, CALL, string functions (basic.s, same sections)
     6                          
     7                          ; ---------------------------------------------------------------- numeric functions
     8                          
     9                          ; FPCOND after FP_CLASS: zero or negative -> Illegal function call (for logs)
    10                          !macro POSITIVE {
    11                          	jsr fu_positive
    12                          }
    13                          
    14                          ; ( number ) as a float in FACC
    15                          pflt:
    16  803b 20fe7f             	jsr pnum
    17  803e 20a880             	jsr fu_vaflt
    18  8041 a08400             	ldy #D_VA+4
    19                          ; the float at D_Y(A6) -> FACC (fu_yarg: -> FARG). changes A, X, Y, t0
    20                          fu_yacc:
    21  8044 a20000             	ldx #0
    22                          fu_yfp:
    23  8047 a90500             	lda #5
    24  804a 8540               	sta t0
    25  804c b738               -	lda [a6],y
    26  804e 9fe0fc1b           	sta FPACC,x
    27  8052 c8                 	iny
    28  8053 c8                 	iny
    29  8054 e8                 	inx
    30  8055 e8                 	inx
    31  8056 c640               	dec t0
    32  8058 d0f2               	bne -
    33  805a 60                 	rts
    34                          fu_yarg:
    35  805b a21000             	ldx #FPARG-FPACC
    36  805e 80e7               	bra fu_yfp
    37                          
    38                          ; FACC -> the float at D_Y(A6). changes A, X, Y
    39                          fu_accy:
    40  8060 a20000             	ldx #0
    41  8063 bfe0fc1b           -	lda FPACC,x
    42  8067 9738               	sta [a6],y
    43  8069 c8                 	iny
    44  806a c8                 	iny
    45  806b e8                 	inx
    46  806c e8                 	inx
    47  806d e00a00             	cpx #10
    48  8070 d0f1               	bne -
    49  8072 60                 	rts
    50                          
    51                          ; FP command: write A (8 bits) to the switch at IO+X -> A = FPCOND (16 bits, Z if 0)
    52                          fu_class:
    53  8073 a92000             	lda #X
    54  8076 a25300             	ldx #FP_CLASS-IO
    55                          fu_fp:
    56  8079 e220               	+A8
    57  807b 9f00fc1b           	sta IO,x
    58  807f c220               	+A16
    59  8081 afbffc1b           	lda FPCOND
    60  8085 29ff00             	and #$00ff
    61  8088 60                 	rts
    62                          
    63                          fu_positive:
    64  8089 207380             	jsr fu_class
    65  808c 290300             	and #3
    66  808f d011               	bne fcerr
    67  8091 60                 	rts
    68                          
    69                          ; A = the byte limit check: D0:D1 must be 0-255 (fu_u8) or 0-65535 (fu_u16)
    70                          fu_u8:
    71  8092 a504               	lda d1
    72  8094 c90001             	cmp #256
    73  8097 b009               	bcs fcerr
    74                          fu_u16:
    75  8099 a500               	lda d0
    76  809b 0502               	ora d0+2
    77  809d 0506               	ora d1+2
    78  809f d001               	bne fcerr
    79  80a1 60                 	rts
    80                          
    81                          fcerr:
    82  80a2 a906004c681c       	+ERROR E_FC
    83                          
    84                          ; VA to a float / an integer (-> D0:D1), in place
    85                          fu_vaflt:
    86  80a8 18a5386980008520...	+LEAD D_VA,a0
    87  80b7 4caa74             	jmp toflt
    88                          fu_vaint:
    89  80ba 18a5386980008520...	+LEAD D_VA,a0
    90  80c9 4c5274             	jmp toint
    91                          
    92                          ; VA (a string) -> A0 = its text, D0 = its length
    93                          fu_vastr:
    94  80cc a08400b7388520c8...	+LDD32 D_VA+4,a0
    95  80d9 a08800b7388500c8...	+LDD32 D_VA+8,d0
    96  80e6 60                 	rts
    97                          
    98                          ; Z set if the next character at A5 (after spaces) is A. fu_take also takes it
    99                          fu_isnext:
   100  80e7 48                 	pha
   101  80e8 208d0f             	jsr peek
   102  80eb 68                 	pla
   103  80ec 4500               	eor d0
   104  80ee 29ff00             	and #$00ff
   105  80f1 60                 	rts
   106                          fu_take:
   107  80f2 20e780             	jsr fu_isnext
   108  80f5 d009               	bne +
   109  80f7 e634d002e636       	+INC32 a5
   110  80fd a90000             	lda #0
   111  8100 60                 +	rts
   112                          
   113                          ; VA = an integer: fu_setsx: A (signed 16 bits); fu_set32s: D1 (signed 32 bits);
   114                          ; fu_setb: A.b; fu_setw: A.w; fu_setd1: D1 (unsigned); fu_zero: 0
   115                          fu_setsx:
   116  8101 8504               	sta d1
   117  8103 0a                 	asl
   118  8104 a90000             	lda #0
   119  8107 9001               	bcc +
   120  8109 3a                 	dec
   121  810a 8506               +	sta d1+2
   122  810c 801a               	bra fu_setd0a
   123                          fu_set32s:
   124  810e a506               	lda d1+2
   125  8110 0a                 	asl
   126  8111 a90000             	lda #0
   127  8114 9012               	bcc fu_setd0a
   128  8116 3a                 	dec
   129  8117 800f               	bra fu_setd0a
   130                          fu_zero:
   131  8119 a90000             	lda #0
   132  811c 8003               	bra fu_setw
   133                          fu_setb:
   134  811e 29ff00             	and #$00ff
   135                          fu_setw:
   136  8121 8504               	sta d1
   137  8123 6406               	stz d1+2
   138                          fu_setd1:
   139  8125 a90000             	lda #0
   140                          fu_setd0a:
   141  8128 8500               	sta d0
   142  812a 8502               	sta d0+2
   143  812c 4c1f80             	jmp setint
   144                          
   145                          fn_sgn:
   146  812f 20fe7f             	jsr pnum
   147  8132 a08000b738         	+LDD D_VA
   148  8137 c90100             	cmp #T_INT
   149  813a d01a               	bne @f
   150  813c a08600             	ldy #D_VA+6
   151  813f b738               	lda [a6],y			; the top word
   152  8141 302c               	bmi @neg
   153  8143 a08400             	ldy #D_VA+4
   154  8146 1738               	ora [a6],y
   155  8148 a08800             	ldy #D_VA+8
   156  814b 1738               	ora [a6],y
   157  814d a08a00             	ldy #D_VA+10
   158  8150 1738               	ora [a6],y
   159  8152 f0ad               	beq fu_setsx
   160  8154 800f               	bra @one
   161                          @f:
   162  8156 a08400             	ldy #D_VA+4
   163  8159 204480             	jsr fu_yacc
   164  815c 207380             	jsr fu_class
   165  815f 4a                 	lsr
   166  8160 b008               	bcs @zero
   167  8162 4a                 	lsr
   168  8163 b00a               	bcs @neg
   169                          @one:
   170  8165 a90100             	lda #1
   171  8168 8097               	bra fu_setsx
   172                          @zero:
   173  816a a90000             	lda #0
   174  816d 8092               	bra fu_setsx
   175                          @neg:
   176  816f a9ffff             	lda #$ffff
   177  8172 808d               	bra fu_setsx
   178                          
   179                          ; INT(number or string): the largest integer not above it. A string that isn't a number is 0
   180                          ; (fn_round: A = the FP_FUNC command instead of D6)
   181                          fn_int:
   182  8174 a92400             	lda #X+4			; floor
   183                          fn_round:
   184  8177 48                 	pha
   185  8178 206985             	jsr pnum0
   186  817b a08000b738         	+LDD D_VA
   187  8180 c90300             	cmp #T_STR
   188  8183 d00f               	bne @n
   189  8185 20cc80             	jsr fu_vastr
   190  8188 20127a             	jsr strnum
   191  818b a5000502           	+TST32 d0
   192  818f f003               	beq @n
   193  8191 68                 	pla
   194  8192 8085               	bra fu_zero
   195                          @n:
   196  8194 a08000b738         	+LDD D_VA
   197  8199 c90100             	cmp #T_INT
   198  819c f021               	beq @r
   199  819e a08400             	ldy #D_VA+4
   200  81a1 204480             	jsr fu_yacc
   201  81a4 68                 	pla
   202  81a5 a25200             	ldx #FP_FUNC-IO
   203  81a8 207980             	jsr fu_fp
   204  81ab a92000             	lda #X
   205  81ae a25400             	ldx #FP_ISAVEC-IO
   206  81b1 207980             	jsr fu_fp
   207  81b4 292000             	and #$20
   208  81b7 d008               	bne @ov
   209  81b9 201b74             	jsr rdfpint
   210  81bc 4c1f80             	jmp setint
   211                          @r:
   212  81bf 68                 	pla
   213  81c0 60                 	rts
   214                          @ov:
   215  81c1 a904004c681c       	+ERROR E_OV
   216                          
   217                          fn_fix:
   218  81c7 a92600             	lda #X+6			; toward zero
   219  81ca 80ab               	bra fn_round
   220                          fn_cint:
   221  81cc a92700             	lda #X+7			; nearest
   222  81cf 80a6               	bra fn_round
   223                          
   224                          fn_abs:
   225  81d1 20fe7f             	jsr pnum
   226  81d4 a08000b738         	+LDD D_VA
   227  81d9 c90100             	cmp #T_INT
   228  81dc d00a               	bne @f
   229  81de a08600             	ldy #D_VA+6
   230  81e1 b738               	lda [a6],y
   231  81e3 100d               	bpl @r
   232  81e5 4c2a3d             	jmp negva
   233                          @f:
   234  81e8 a08c00             	ldy #D_VA+12			; the sign and exponent word
   235  81eb b738               	lda [a6],y
   236  81ed 29ff7f             	and #$7fff
   237  81f0 9738               	sta [a6],y
   238                          @r:
   239  81f2 60                 	rts
   240                          
   241                          fn_sqr:
   242  81f3 203b80             	jsr pflt
   243  81f6 207380             	jsr fu_class
   244  81f9 290200             	and #2
   245  81fc f003               	beq +
   246  81fe 4ca280             	jmp fcerr
   247  8201 a92100             +	lda #X+1
   248  8204 805f               	bra fu_fpfunc
   249                          
   250                          fn_log:
   251  8206 203b80             	jsr pflt
   252  8209 208980             	+POSITIVE
   253  820c a92000             	lda #X
   254  820f a24600             	ldx #FP_LN-IO
   255  8212 8054               	bra fu_fpres
   256                          
   257                          fn_log10:
   258  8214 203b80             	jsr pflt
   259  8217 208980             	+POSITIVE
   260  821a a92000             	lda #X+0
   261  821d 8046               	bra fu_fpfunc
   262                          
   263                          fn_exp:
   264  821f a92000             	lda #X
   265  8222 a24900             	ldx #FP_EXP-IO
   266  8225 8035               	bra fu_pfx
   267                          fn_sin:
   268  8227 a92000             	lda #X
   269  822a a24a00             	ldx #FP_SIN-IO
   270  822d 802d               	bra fu_pfx
   271                          fn_cos:
   272  822f a92000             	lda #X
   273  8232 a24b00             	ldx #FP_COS-IO
   274  8235 8025               	bra fu_pfx
   275                          fn_tan:
   276  8237 a92000             	lda #X
   277  823a a24c00             	ldx #FP_TAN-IO
   278  823d 801d               	bra fu_pfx
   279                          fn_atn:
   280  823f a92000             	lda #X
   281  8242 a24d00             	ldx #FP_ATN-IO
   282  8245 8015               	bra fu_pfx
   283                          fn_asn:
   284  8247 a92800             	lda #X+8
   285  824a 800d               	bra fu_pffunc
   286                          fn_acs:
   287  824c a92900             	lda #X+9
   288  824f 8008               	bra fu_pffunc
   289                          
   290                          fn_pi:
   291  8251 a93000             	lda #X+16
   292  8254 a24000             	ldx #FP_INIT-IO
   293  8257 800f               	bra fu_fpres
   294                          
   295                          ; ( number ) to FACC, then the FP command A at IO+X, then fresult (fu_pffunc: an FP_FUNC)
   296                          fu_pffunc:
   297  8259 a25200             	ldx #FP_FUNC-IO
   298                          fu_pfx:
   299  825c 48                 	pha
   300  825d da                 	phx
   301  825e 203b80             	jsr pflt
   302  8261 fa                 	plx
   303  8262 68                 	pla
   304  8263 8003               	bra fu_fpres
   305                          fu_fpfunc:
   306  8265 a25200             	ldx #FP_FUNC-IO
   307                          fu_fpres:
   308  8268 207980             	jsr fu_fp
   309                          ; FACC -> VA, after checking it
   310                          fresult:
   311  826b 20f473             	jsr fcheck
   312  826e a08400             	ldy #D_VA+4
   313  8271 206080             	jsr fu_accy
   314  8274 a90200             	lda #T_FLT
   315  8277 a080009738         	+STD D_VA
   316  827c 60                 	rts
   317                          
   318                          ; D0:D1 = 8 random bytes
   319                          fu_rnd8:
   320  827d a20700             	ldx #7
   321  8280 e220               	+A8
   322  8282 8f21fc1b           -	sta IO_RANDBYTE			; makes a new random byte
   323  8286 af21fc1b           	lda IO_RANDBYTE
   324  828a 9500               	sta d0,x
   325  828c ca                 	dex
   326  828d 10f3               	bpl -
   327  828f c220               	+A16
   328  8291 60                 	rts
   329                          
   330                          ; RND or RND(x): a random number from 0 up to (not including) 1
   331                          fn_rnd:
   332  8292 a92800             	lda #'('
   333  8295 20e780             	jsr fu_isnext
   334  8298 d003               	bne @g
   335  829a 20fe7f             	jsr pnum
   336                          @g:
   337  829d 207d82             	jsr fu_rnd8
   338  82a0 a502               	lda d0+2
   339  82a2 29ff3f             	and #$3fff			; 62 bits
   340  82a5 8502               	sta d0+2
   341  82a7 200274             	jsr wrfpint
   342  82aa a92000             	lda #X
   343  82ad a24700             	ldx #FP_ILOAD-IO
   344  82b0 207980             	jsr fu_fp
   345  82b3 a900008500a90040...	+LDI32 $40000000,d0		; 2^62
   346  82bd 64046406           	+CLR32 d1
   347  82c1 200274             	jsr wrfpint
   348  82c4 a96000             	lda #XA
   349  82c7 a24700             	ldx #FP_ILOAD-IO
   350  82ca 207980             	jsr fu_fp
   351  82cd a92000             	lda #X
   352  82d0 a24300             	ldx #FP_DIV-IO
   353  82d3 8093               	bra fu_fpres
   354                          
   355                          ; ---------------------------------------------------------------- time
   356                          
   357                          ; TIMEGET: read the clock. TIME$ and the TIME... variables all describe that moment
   358                          st_timeget:
   359  82d5 e220               	+A8
   360  82d7 8fb2fc1b           	sta IO_CLOCK_UPDATE
   361  82db c220               	+A16
   362  82dd 60                 	rts
   363                          
   364                          ; a clock byte at A0 -> VA
   365                          tbyte:
   366  82de a720               	lda [a0]
   367  82e0 4c1e81             	jmp fu_setb
   368                          ; a 16 bit little endian clock value at A0 -> D1
   369                          tword:
   370  82e3 a720               	lda [a0]
   371  82e5 8504               	sta d1
   372  82e7 6406               	stz d1+2
   373  82e9 60                 	rts
   374                          
   375                          fn_tyear:
   376  82ea afaffc1b           	lda IO_CLOCK_YEAR
   377  82ee 4c2181             	jmp fu_setw
   378                          fn_tms:
   379  82f1 afa8fc1b           	lda IO_CLOCK_MS
   380  82f5 4c2181             	jmp fu_setw
   381                          fn_tmonth:
   382  82f8 afadfc1b           	lda IO_CLOCK_MONTH
   383  82fc 4c1e81             	jmp fu_setb
   384                          fn_tdom:
   385  82ff afaefc1b           	lda IO_CLOCK_DOM
   386  8303 4c1e81             	jmp fu_setb
   387                          fn_tdow:
   388  8306 afb1fc1b           	lda IO_CLOCK_DOW
   389  830a 4c1e81             	jmp fu_setb
   390                          fn_thour:
   391  830d afaafc1b           	lda IO_CLOCK_HOUR
   392  8311 4c1e81             	jmp fu_setb
   393                          fn_tminute:
   394  8314 afabfc1b           	lda IO_CLOCK_MINUTE
   395  8318 4c1e81             	jmp fu_setb
   396                          fn_tsecond:
   397  831b afacfc1b           	lda IO_CLOCK_SECOND
   398  831f 4c1e81             	jmp fu_setb
   399                          fn_tepoch:
   400  8322 a20200             	ldx #2				; 8 bytes, little endian: low long -> D1, high -> D0
   401  8325 bfa0fc1b           -	lda IO_CLOCK_EPOCH,x
   402  8329 9504               	sta d1,x
   403  832b bfa4fc1b           	lda IO_CLOCK_EPOCH+4,x
   404  832f 9500               	sta d0,x
   405  8331 ca                 	dex
   406  8332 ca                 	dex
   407  8333 10f0               	bpl -
   408  8335 4c1f80             	jmp setint
   409                          
   410                          ; D1.W as D2.W decimal digits (with leading zeros, more digits if it needs them) at A1
   411                          ; (A1 advances). keeps D0-D3/A0
   412                          tdec:
   413  8338 a504               	lda d1
   414  833a 8560               	sta rt_x
   415  833c a20000             	ldx #0				; digits (pushed on the stack, last first)
   416                          @l:
   417  833f 6462               	stz rt_x+2
   418  8341 a90a00             	lda #10
   419  8344 8564               	sta rt_y
   420  8346 da                 	phx
   421  8347 206300             	jsr rt_divu16
   422  834a fa                 	plx
   423  834b a56a               	lda rt_r+2
   424  834d 093000             	ora #'0'
   425  8350 48                 	pha
   426  8351 e8                 	inx
   427  8352 a568               	lda rt_r
   428  8354 8560               	sta rt_x
   429  8356 d0e7               	bne @l
   430                          @z:
   431  8358 e408               	cpx d2
   432  835a b007               	bcs @c
   433  835c a93000             	lda #'0'
   434  835f 48                 	pha
   435  8360 e8                 	inx
   436  8361 80f5               	bra @z
   437                          @c:
   438  8363 68                 	pla
   439  8364 206b83             	jsr fu_put1
   440  8367 ca                 	dex
   441  8368 d0f9               	bne @c
   442  836a 60                 	rts
   443                          
   444                          ; the byte A at A1, A1 + 1
   445                          fu_put1:
   446  836b e220               	+A8
   447  836d 8724               	sta [a1]
   448  836f c220               	+A16
   449  8371 e624d002e626       	+INC32 a1
   450  8377 60                 	rts
   451                          
   452                          ; TIME$: the time in ISO 8601 form, YYYY-MM-DDTHH:MM:SS.mmm (local time)
   453                          fn_time:
   454  8378 18a5386900018524...	+LEAD D_NUMBUF,a1
   455  8387 a20000             	ldx #0
   456                          @l:
   457  838a da                 	phx
   458  838b bde883             	lda fu_ttab+3,x			; added to it
   459  838e 29ff00             	and #$00ff
   460  8391 8504               	sta d1
   461  8393 bde683             	lda fu_ttab+1,x			; digits
   462  8396 29ff00             	and #$00ff
   463  8399 8508               	sta d2
   464  839b bde583             	lda fu_ttab,x			; the clock field
   465  839e 29ff00             	and #$00ff
   466  83a1 aa                 	tax
   467  83a2 bf00fc1b           	lda IO,x
   468  83a6 a408               	ldy d2
   469  83a8 c00200             	cpy #2
   470  83ab d003               	bne @w
   471  83ad 29ff00             	and #$00ff			; 2 digits: a byte
   472                          @w:
   473  83b0 18                 	clc
   474  83b1 6504               	adc d1
   475  83b3 8504               	sta d1
   476  83b5 203883             	jsr tdec
   477  83b8 fa                 	plx
   478  83b9 bde783             	lda fu_ttab+2,x			; what follows it
   479  83bc 29ff00             	and #$00ff
   480  83bf f009               	beq @e
   481  83c1 206b83             	jsr fu_put1
   482  83c4 e8                 	inx
   483  83c5 e8                 	inx
   484  83c6 e8                 	inx
   485  83c7 e8                 	inx
   486  83c8 80c0               	bra @l
   487                          @e:
   488  83ca 18a5386900018520...	+LEAD D_NUMBUF,a0
   489  83d9 38                 	sec
   490  83da a524               	lda a1
   491  83dc e520               	sbc a0
   492  83de 8500               	sta d0
   493  83e0 6402               	stz d0+2
   494  83e2 4c4f88             	jmp copystr
   495                          
   496                          fu_ttab:				; clock field, digits, what follows, added to it
   497  83e5 af042d00           	!byte IO_CLOCK_YEAR-IO, 4, '-', 0
   498  83e9 ad022d01           	!byte IO_CLOCK_MONTH-IO, 2, '-', 1
   499  83ed ae025400           	!byte IO_CLOCK_DOM-IO, 2, 'T', 0
   500  83f1 aa023a00           	!byte IO_CLOCK_HOUR-IO, 2, ':', 0
   501  83f5 ab023a00           	!byte IO_CLOCK_MINUTE-IO, 2, ':', 0
   502  83f9 ac022e00           	!byte IO_CLOCK_SECOND-IO, 2, '.', 0
   503  83fd a8030000           	!byte IO_CLOCK_MS-IO, 3, 0, 0
   504                          
   505                          ; RNDBYTE or RNDBYTE(): a random byte, 0-255
   506                          fn_rndbyte:
   507  8401 a92800             	lda #'('
   508  8404 20f280             	jsr fu_take
   509  8407 d008               	bne @g
   510  8409 a929008500209e0f   	+EXPECT ')'
   511                          @g:
   512  8411 e220               	+A8
   513  8413 8f21fc1b           	sta IO_RANDBYTE
   514  8417 af21fc1b           	lda IO_RANDBYTE
   515  841b c220               	+A16
   516  841d 4c1e81             	jmp fu_setb
   517                          
   518                          ; IRND(limit): a random integer from 0 to limit-1 (limit 1 or more, up to 64 bits)
   519                          fn_irnd:
   520  8420 20fe7f             	jsr pnum
   521  8423 20ba80             	jsr fu_vaint
   522  8426 a502               	lda d0+2
   523  8428 3038               	bmi @fc
   524  842a 0500               	ora d0
   525  842c 0504               	ora d1
   526  842e 0506               	ora d1+2
   527  8430 f030               	beq @fc
   528  8432 a5008508a502850a   	+MOV32 d0,d2			; the limit
   529  843a a504850ca506850e   	+MOV32 d1,d3
   530  8442 207d82             	jsr fu_rnd8			; 64 random bits, top bit cleared (so it's positive)
   531  8445 a502               	lda d0+2
   532  8447 29ff7f             	and #$7fff
   533  844a 8502               	sta d0+2
   534  844c 204676             	jsr divs64			; the remainder
   535  844f a5088500a50a8502   	+MOV32 d2,d0
   536  8457 a50c8504a50e8506   	+MOV32 d3,d1
   537  845f 4c1f80             	jmp setint
   538                          @fc:
   539  8462 4ca280             	jmp fcerr
   540                          
   541                          ; ROOT(x, n): the nth root of x (an odd root of a negative number is negative)
   542                          fn_root:
   543  8465 a928008500209e0f   	+EXPECT '('
   544  846d 20667f             	jsr evalnum
   545  8470 20a880             	jsr fu_vaflt
   546  8473 a08e00b738488888...	+PUSHVA
   547  8480 a92c008500209e0f   	+EXPECT ','
   548  8488 20667f             	jsr evalnum
   549  848b a929008500209e0f   	+EXPECT ')'
   550  8493 a09000689738c8c8...	+POPVB				; VB = x, VA = n
   551  84a0 20a880             	jsr fu_vaflt
   552                          	; VC = 1/n
   553  84a3 a08400             	ldy #D_VA+4
   554  84a6 205b80             	jsr fu_yarg
   555  84a9 a96000             	lda #XA
   556  84ac a25300             	ldx #FP_CLASS-IO
   557  84af 207980             	jsr fu_fp
   558  84b2 4a                 	lsr
   559  84b3 9003               	bcc +
   560  84b5 4ca280             	jmp fcerr
   561                          +
   562  84b8 a92100             	lda #X+1
   563  84bb a24000             	ldx #FP_INIT-IO
   564  84be 207980             	jsr fu_fp
   565  84c1 a92000             	lda #X
   566  84c4 a24300             	ldx #FP_DIV-IO
   567  84c7 207980             	jsr fu_fp
   568  84ca a0a400             	ldy #D_VC+4
   569  84cd 206080             	jsr fu_accy
   570  84d0 641c               	stz d7				; negate the result?
   571  84d2 a09400             	ldy #D_VB+4
   572  84d5 204480             	jsr fu_yacc
   573  84d8 207380             	jsr fu_class
   574  84db 290200             	and #2
   575  84de f049               	beq @pos
   576                          	; x < 0: n has to be an odd integer. FACC = n, FARG = n rounded
   577  84e0 a08400             	ldy #D_VA+4
   578  84e3 204480             	jsr fu_yacc
   579  84e6 a92700             	lda #X+7
   580  84e9 a25200             	ldx #FP_FUNC-IO
   581  84ec 207980             	jsr fu_fp
   582  84ef a20800             	ldx #8
   583  84f2 bfe0fc1b           -	lda FPACC,x
   584  84f6 9ff0fc1b           	sta FPARG,x
   585  84fa ca                 	dex
   586  84fb ca                 	dex
   587  84fc 10f4               	bpl -
   588  84fe a08400             	ldy #D_VA+4
   589  8501 204480             	jsr fu_yacc
   590  8504 a92000             	lda #X
   591  8507 a24f00             	ldx #FP_CMP-IO
   592  850a 207980             	jsr fu_fp
   593  850d 4a                 	lsr
   594  850e 9035               	bcc @fc				; not an integer
   595  8510 20ba80             	jsr fu_vaint
   596  8513 a504               	lda d1
   597  8515 4a                 	lsr
   598  8516 902d               	bcc @fc				; even
   599  8518 a09400             	ldy #D_VB+4
   600  851b 204480             	jsr fu_yacc
   601  851e a92200             	lda #X+2			; |x|
   602  8521 a25200             	ldx #FP_FUNC-IO
   603  8524 207980             	jsr fu_fp
   604  8527 e61c               	inc d7
   605                          @pos:
   606  8529 a0a400             	ldy #D_VC+4
   607  852c 205b80             	jsr fu_yarg
   608  852f a92000             	lda #X
   609  8532 a24e00             	ldx #FP_POW-IO
   610  8535 207980             	jsr fu_fp
   611  8538 a51c               	lda d7
   612  853a d003               	bne +
   613  853c 4c6b82             	jmp fresult
   614  853f a92300             +	lda #X+3			; negate
   615  8542 4c6582             	jmp fu_fpfunc
   616                          @fc:
   617  8545 4ca280             	jmp fcerr
   618                          
   619                          fn_peek:
   620  8548 a928008500209e0f   	+EXPECT '('
   621  8550 209d7f             	jsr evaladdr
   622  8553 a929008500209e0f   	+EXPECT ')'
   623  855b a704               	lda [d1]
   624  855d 4c1e81             	jmp fu_setb
   625                          
   626                          fn_fre:
   627  8560 206985             	jsr pnum0
   628  8563 200104             	jsr fre
   629  8566 4c1f80             	jmp setint
   630                          
   631                          ; ( anything ), ignored
   632                          pnum0:
   633  8569 a928008500209e0f   	+EXPECT '('
   634  8571 20683b             	jsr eval
   635  8574 a929008500209e0f   	+EXPECT ')'
   636  857c 60                 	rts
   637                          
   638                          fn_pos:
   639  857d 206985             	jsr pnum0
   640  8580 af14fc1b           	lda IO_CON_CURSORH		; 0 = the first column, like LOCATE
   641  8584 4c1e81             	jmp fu_setb
   642                          
   643                          fn_lomem:
   644  8587 a5388504a53a8506   	+MOV32 a6,d1
   645  858f 4c2581             	jmp fu_setd1
   646                          fn_himem:
   647  8592 a00800b7388504c8...	+LDD32 D_HIMEM,d1
   648  859f 4c2581             	jmp fu_setd1
   649                          
   650                          ; ---------------------------------------------------------------- CALL
   651                          
   652                          ; CALL address [, A [, X [, Y]]]    (a statement)
   653                          ; CALL(address [, A ...])           (a function: X:A when it returns, X the high word)
   654                          ; JSL to the address in native mode, A/X/Y 16 bits, D = 0, DB = its bank. It returns with RTL
   655                          docall:
   656  85a2 a90000             	lda #0
   657  85a5 800b               	bra callcore
   658                          fn_call:
   659  85a7 a928008500209e0f   	+EXPECT '('
   660  85af a90100             	lda #1
   661                          callcore:
   662  85b2 48                 	pha				; the form
   663  85b3 209d7f             	jsr evaladdr
   664  85b6 d406d404           	+PUSH32 d1			; the address
   665  85ba f40000             	pea 0				; the count (in bytes)
   666  85bd f40000             	pea 0				; Y
   667  85c0 f40000             	pea 0				; X
   668  85c3 f40000             	pea 0				; A: the frame is S+1: A, X, Y, count, address, form
   669                          @l:
   670  85c6 a92c00             	lda #','
   671  85c9 20f280             	jsr fu_take
   672  85cc d020               	bne @e
   673  85ce 20887f             	jsr evalint
   674  85d1 a307               	lda 7,s
   675  85d3 c90600             	cmp #6
   676  85d6 9003               	bcc +
   677  85d8 4ca280             	jmp fcerr			; more than three
   678  85db 3b                 +	tsc
   679  85dc 18                 	clc
   680  85dd 6307               	adc 7,s
   681  85df aa                 	tax
   682  85e0 a504               	lda d1
   683  85e2 9f010000           	sta+3 1,x			; bank 0: the frame
   684  85e6 a307               	lda 7,s
   685  85e8 1a                 	inc
   686  85e9 1a                 	inc
   687  85ea 8307               	sta 7,s
   688  85ec 80d8               	bra @l
   689                          @e:
   690  85ee a30d               	lda 13,s
   691  85f0 f008               	beq @go
   692  85f2 a929008500209e0f   	+EXPECT ')'
   693                          @go:
   694  85fa d436d434           	+PUSH32 a5			; (the frame is now at S+9)
   695  85fe d43ad438           	+PUSH32 a6
   696  8602 4b                 	phk				; the return address (S+12)
   697  8603 f42586             	pea @ret-1
   698  8606 e220               	+A8
   699  8608 a316               	lda 22,s			; the bank of the routine, for the RTL (S+13)
   700  860a 48                 	pha
   701  860b c220               	+A16
   702  860d a315               	lda 21,s			; the address - 1 (S+15)
   703  860f 3a                 	dec
   704  8610 48                 	pha
   705  8611 e220               	+A8
   706  8613 a319               	lda 25,s			; DB = the routine's bank
   707  8615 48                 	pha
   708  8616 ab                 	plb
   709  8617 c220               	+A16
   710  8619 a90000             	lda #0
   711  861c 5b                 	tcd
   712  861d a313               	lda 19,s			; Y
   713  861f a8                 	tay
   714  8620 a311               	lda 17,s			; X
   715  8622 aa                 	tax
   716  8623 a30f               	lda 15,s			; A
   717  8625 6b                 	rtl				; "JSL" to the routine
   718                          @ret:
   719  8626 c238               	rep #$38			; back: 16 bits, binary
   720  8628 4b                 	phk
   721  8629 ab                 	plb
   722  862a 48                 	pha
   723  862b a90002             	lda #BDP
   724  862e 5b                 	tcd
   725  862f 68                 	pla
   726  8630 8504               	sta d1
   727  8632 8606               	stx d1+2
   728  8634 68853868853a       	+POP32 a6
   729  863a 688534688536       	+POP32 a5
   730  8640 3b                 	tsc
   731  8641 18                 	clc
   732  8642 690e00             	adc #14
   733  8645 1b                 	tcs
   734  8646 4c0e81             	jmp fu_set32s
   735                          
   736                          ; ---------------------------------------------------------------- string functions
   737                          
   738                          fn_len:
   739  8649 200b80             	jsr pstrarg
   740  864c a08800b7388504c8...	+LDD32 D_VA+8,d1
   741  8659 4c2581             	jmp fu_setd1
   742                          
   743                          fn_asc:
   744  865c 200b80             	jsr pstrarg
   745  865f a08800b738c8c817...	+TSTD32 D_VA+8
   746  8668 d003               	bne +
   747  866a 4ca280             	jmp fcerr
   748  866d 20cc80             +	jsr fu_vastr
   749  8670 a720               	lda [a0]
   750  8672 4c1e81             	jmp fu_setb
   751                          
   752                          ; VAL(string): the number at the start of it (0 if none)
   753                          fn_val:
   754  8675 200b80             	jsr pstrarg
   755  8678 20cc80             	jsr fu_vastr
   756  867b 4c127a             	jmp strnum
   757                          
   758                          fn_chr:
   759  867e 20fe7f             	jsr pnum
   760  8681 20ba80             	jsr fu_vaint
   761  8684 209280             	jsr fu_u8
   762  8687 a504               	lda d1
   763  8689 8508               	sta d2
   764  868b a90100             	lda #1
   765  868e 4ca98a             	jmp fu_fill
   766                          
   767                          fn_str:
   768  8691 20fe7f             	jsr pnum
   769  8694 206a77             	jsr numtext
   770  8697 6408               	stz d2				; add a space?
   771  8699 a720               	lda [a0]
   772  869b 29ff00             	and #$00ff
   773  869e c92d00             	cmp #'-'
   774  86a1 f002               	beq +
   775  86a3 e608               	inc d2
   776  86a5 a00000             +	ldy #0
   777  86a8 b720               -	lda [a0],y
   778  86aa 29ff00             	and #$00ff
   779  86ad f003               	beq +
   780  86af c8                 	iny
   781  86b0 80f6               	bra -
   782  86b2 98                 +	tya				; (the digits are copied without the 68000's extra zero)
   783  86b3 18                 	clc
   784  86b4 6508               	adc d2
   785  86b6 8500               	sta d0
   786  86b8 6402               	stz d0+2
   787  86ba a5208528a522852a   	+MOV32 a0,a2
   788  86c2 205a7b             	jsr mkstr
   789  86c5 a5208524a5228526   	+MOV32 a0,a1
   790  86cd a508               	lda d2
   791  86cf f00e               	beq +
   792  86d1 a92000             	lda #' '
   793  86d4 206b83             	jsr fu_put1
   794  86d7 a500d002c602c600   	+DEC32 d0
   795  86df a5288520a52a8522   +	+MOV32 a2,a0
   796  86e7 4c147b             	jmp copyb
   797                          
   798                          ; ( string , n ) -> VA = the string, D1 = n (0-65535)
   799                          strn:
   800  86ea a928008500209e0f   	+EXPECT '('
   801  86f2 20777f             	jsr evalstr
   802  86f5 a08e00b738488888...	+PUSHVA
   803  8702 a92c008500209e0f   	+EXPECT ','
   804  870a 20887f             	jsr evalint
   805  870d 209980             	jsr fu_u16
   806  8710 d404               	pei (d1)
   807  8712 a929008500209e0f   	+EXPECT ')'
   808  871a fa                 	plx
   809  871b a08000             	ldy #D_VA			; the string back into VA (the 68000 also leaves it in VB)
   810  871e 68                 -	pla
   811  871f 9738               	sta [a6],y
   812  8721 c8                 	iny
   813  8722 c8                 	iny
   814  8723 c09000             	cpy #D_VA+16
   815  8726 d0f6               	bne -
   816  8728 8604               	stx d1
   817  872a 6406               	stz d1+2
   818  872c 60                 	rts
   819                          
   820                          fn_left:
   821  872d 20ea86             	jsr strn
   822  8730 a08800             	ldy #D_VA+8
   823  8733 a504               	lda d1
   824  8735 d738               	cmp [a6],y
   825  8737 b002               	bcs +
   826  8739 9738               	sta [a6],y
   827  873b 60                 +	rts
   828                          
   829                          fn_right:
   830  873c 20ea86             	jsr strn
   831  873f a08800             	ldy #D_VA+8
   832  8742 a504               	lda d1
   833  8744 d738               	cmp [a6],y
   834  8746 b00d               	bcs +
   835  8748 b738               	lda [a6],y
   836  874a 38                 	sec
   837  874b e504               	sbc d1
   838  874d 48                 	pha
   839  874e a504               	lda d1
   840  8750 9738               	sta [a6],y
   841  8752 68                 	pla
   842  8753 8001               	bra fu_vaadd
   843  8755 60                 +	rts
   844                          
   845                          ; D_VA+4 (the string pointer) + A
   846                          fu_vaadd:
   847  8756 18                 	clc
   848  8757 a08400             	ldy #D_VA+4
   849  875a 7738               	adc [a6],y
   850  875c 9738               	sta [a6],y
   851  875e c8                 	iny
   852  875f c8                 	iny
   853  8760 b738               	lda [a6],y
   854  8762 690000             	adc #0
   855  8765 9738               	sta [a6],y
   856  8767 60                 	rts
   857                          
   858                          ; MID$(string, start [, length])
   859                          fn_mid:
   860  8768 a928008500209e0f   	+EXPECT '('
   861  8770 20777f             	jsr evalstr
   862  8773 a08e00b738488888...	+PUSHVA
   863  8780 a92c008500209e0f   	+EXPECT ','
   864  8788 20887f             	jsr evalint
   865  878b 209980             	jsr fu_u16
   866  878e a504               	lda d1
   867  8790 d003               	bne +
   868  8792 4ca280             	jmp fcerr
   869  8795 d404               +	pei (d1)			; start
   870  8797 a9ffff             	lda #65535			; the length if none is given
   871  879a 8504               	sta d1
   872  879c a92c00             	lda #','
   873  879f 20f280             	jsr fu_take
   874  87a2 d006               	bne @nl
   875  87a4 20887f             	jsr evalint
   876  87a7 209980             	jsr fu_u16
   877                          @nl:
   878  87aa d404               	pei (d1)
   879  87ac a929008500209e0f   	+EXPECT ')'
   880  87b4 68                 	pla
   881  87b5 8514               	sta d5				; length
   882  87b7 68                 	pla
   883  87b8 8518               	sta d6				; start
   884  87ba a08000             	ldy #D_VA
   885  87bd 68                 -	pla
   886  87be 9738               	sta [a6],y
   887  87c0 c8                 	iny
   888  87c1 c8                 	iny
   889  87c2 c09000             	cpy #D_VA+16
   890  87c5 d0f6               	bne -
   891  87c7 a08800             	ldy #D_VA+8
   892  87ca a518               	lda d6
   893  87cc 3a                 	dec
   894  87cd d738               	cmp [a6],y
   895  87cf 9006               	bcc @in
   896  87d1 a90000             	lda #0				; past the end
   897  87d4 9738               	sta [a6],y
   898  87d6 60                 	rts
   899                          @in:
   900  87d7 8504               	sta d1
   901  87d9 205687             	jsr fu_vaadd
   902  87dc a08800             	ldy #D_VA+8
   903  87df b738               	lda [a6],y
   904  87e1 38                 	sec
   905  87e2 e504               	sbc d1				; what's left
   906  87e4 c514               	cmp d5
   907  87e6 9002               	bcc +
   908  87e8 a514               	lda d5
   909  87ea 9738               +	sta [a6],y
   910  87ec 60                 	rts
   911                          
   912                          ; D0:D1 as hex digits (at least D2.W of them) -> A0 text, D0 length
   913                          hextext:
   914  87ed a02801             	ldy #D_NUMBUF+40
   915  87f0 a90000             	lda #0
   916  87f3 e220               	+A8
   917  87f5 9738               	sta [a6],y
   918  87f7 c220               	+A16
   919  87f9 640c               	stz d3				; digits
   920                          @l:
   921  87fb 88                 	dey
   922  87fc a504               	lda d1
   923  87fe 290f00             	and #15
   924  8801 aa                 	tax
   925  8802 bd3f88             	lda fu_hexdig,x
   926  8805 e220               	+A8
   927  8807 9738               	sta [a6],y
   928  8809 c220               	+A16
   929  880b e60c               	inc d3
   930  880d a20400             	ldx #4
   931  8810 4602               -	lsr d0+2
   932  8812 6600               	ror d0
   933  8814 6606               	ror d1+2
   934  8816 6604               	ror d1
   935  8818 ca                 	dex
   936  8819 d0f5               	bne -
   937  881b a50c               	lda d3
   938  881d c508               	cmp d2
   939  881f 90da               	bcc @l
   940  8821 a500               	lda d0
   941  8823 0502               	ora d0+2
   942  8825 0504               	ora d1
   943  8827 0506               	ora d1+2
   944  8829 d0d0               	bne @l
   945  882b 98                 	tya
   946  882c 18                 	clc
   947  882d 6538               	adc a6
   948  882f 8520               	sta a0
   949  8831 a53a               	lda a6+2
   950  8833 690000             	adc #0
   951  8836 8522               	sta a0+2
   952  8838 a50c               	lda d3
   953  883a 8500               	sta d0
   954  883c 6402               	stz d0+2
   955  883e 60                 	rts
   956                          fu_hexdig:
   957  883f 3031323334353637...	!tx "0123456789ABCDEF"
   958                          
   959                          ; VA = a temporary copy of D0 bytes at A0
   960                          copystr:
   961  884f a5208528a522852a   	+MOV32 a0,a2
   962  8857 205a7b             	jsr mkstr
   963  885a a5208524a5228526   	+MOV32 a0,a1
   964  8862 a5288520a52a8522   	+MOV32 a2,a0
   965  886a 4c147b             	jmp copyb
   966                          
   967                          ; HEX$(n): hex digits without leading zeros. A negative number is shown as its 64 bit
   968                          ; two's complement (HEX$(-1) = "FFFFFFFFFFFFFFFF")
   969                          fn_hex:
   970  886d 20fe7f             	jsr pnum
   971  8870 20ba80             	jsr fu_vaint
   972  8873 a90100             	lda #1
   973  8876 8508               	sta d2
   974  8878 20ed87             	jsr hextext
   975  887b 80d2               	bra copystr
   976                          
   977                          ; DEC(hex string): its value. A $, 0x or &H in front or an h after are allowed. Anything
   978                          ; else that isn't hex gives 0
   979                          fn_dec:
   980  887d 200b80             	jsr pstrarg
   981  8880 20cc80             	jsr fu_vastr
   982  8883 a500               	lda d0				; (a string is 65535 bytes at most)
   983  8885 c93f00             	cmp #63
   984  8888 9003               	bcc +
   985  888a a93f00             	lda #63
   986  888d 8540               +	sta t0
   987  888f 18a5386940018524...	+LEAD D_SCRATCH,a1
   988  889e a00000             	ldy #0
   989  88a1 e220               	+A8
   990  88a3 c440               -	cpy t0
   991  88a5 f007               	beq +
   992  88a7 b720               	lda [a0],y
   993  88a9 9724               	sta [a1],y
   994  88ab c8                 	iny
   995  88ac 80f5               	bra -
   996  88ae a900               +	lda #0
   997  88b0 9724               	sta [a1],y
   998  88b2 c220               	+A16
   999  88b4 a5248520a5268522   	+MOV32 a1,a0
  1000  88bc 208d10             	jsr peeka0
  1001  88bf a500               	lda d0
  1002  88c1 29ff00             	and #$00ff
  1003  88c4 c92400             	cmp #'$'
  1004  88c7 f02c               	beq @p1
  1005  88c9 c92600             	cmp #'&'
  1006  88cc f014               	beq @amp
  1007  88ce c93000             	cmp #'0'
  1008  88d1 d028               	bne @num
  1009  88d3 203b89             	jsr fu_dec1
  1010  88d6 c97800             	cmp #'x'
  1011  88d9 f014               	beq @p2
  1012  88db c95800             	cmp #'X'
  1013  88de f00f               	beq @p2
  1014  88e0 8019               	bra @num
  1015                          @amp:
  1016  88e2 203b89             	jsr fu_dec1
  1017  88e5 c94800             	cmp #'H'
  1018  88e8 f005               	beq @p2
  1019  88ea c96800             	cmp #'h'
  1020  88ed d049               	bne @zero
  1021                          @p2:
  1022  88ef e620d002e622       	+INC32 a0
  1023                          @p1:
  1024  88f5 e620d002e622       	+INC32 a0
  1025                          @num:
  1026  88fb 201a78             	jsr hexnum
  1027  88fe a508               	lda d2
  1028  8900 f036               	beq @zero
  1029  8902 a720               	lda [a0]
  1030  8904 29ff00             	and #$00ff
  1031  8907 c96800             	cmp #'h'
  1032  890a f005               	beq @h
  1033  890c c94800             	cmp #'H'
  1034  890f d006               	bne @e
  1035                          @h:
  1036  8911 e620d002e622       	+INC32 a0
  1037                          @e:
  1038  8917 d402d400           	+PUSH32 d0
  1039  891b d406d404           	+PUSH32 d1
  1040  891f 208d10             	jsr peeka0
  1041  8922 688504688506       	+POP32 d1
  1042  8928 688500688502       	+POP32 d0
  1043  892e a720               	lda [a0]
  1044  8930 29ff00             	and #$00ff
  1045  8933 d003               	bne @zero
  1046  8935 4c1f80             	jmp setint
  1047                          @zero:
  1048  8938 4c1981             	jmp fu_zero
  1049                          ; A = the byte at 1(A0)
  1050                          fu_dec1:
  1051  893b a00100             	ldy #1
  1052  893e b720               	lda [a0],y
  1053  8940 29ff00             	and #$00ff
  1054  8943 60                 	rts
  1055                          
  1056                          ; INSTR([start,] string, find): where find is in string (1 = the first character), or 0
  1057                          fn_instr:
  1058  8944 a928008500209e0f   	+EXPECT '('
  1059  894c f40000             	pea 0
  1060  894f f40100             	pea 1				; start
  1061  8952 20683b             	jsr eval
  1062  8955 a08000b738         	+LDD D_VA
  1063  895a c90300             	cmp #T_STR
  1064  895d f026               	beq @s
  1065  895f 20ba80             	jsr fu_vaint
  1066  8962 a500               	lda d0
  1067  8964 0502               	ora d0+2
  1068  8966 f003               	beq +
  1069  8968 4ca280             	jmp fcerr
  1070                          +
  1071  896b a504               	lda d1
  1072  896d 0506               	ora d1+2
  1073  896f d003               	bne +
  1074  8971 4ca280             	jmp fcerr
  1075                          +
  1076  8974 68                 	pla
  1077  8975 68                 	pla
  1078  8976 d406d404           	+PUSH32 d1
  1079  897a a92c008500209e0f   	+EXPECT ','
  1080  8982 20777f             	jsr evalstr
  1081                          @s:
  1082  8985 a08e00b738488888...	+PUSHVA
  1083  8992 a92c008500209e0f   	+EXPECT ','
  1084  899a 20777f             	jsr evalstr
  1085  899d a929008500209e0f   	+EXPECT ')'
  1086  89a5 a09000689738c8c8...	+POPVB
  1087  89b2 688514688516       	+POP32 d5			; start
  1088  89b8 a09400b7388520c8...	+LDD32 D_VB+4,a0		; string
  1089  89c5 a09800b7388500c8...	+LDD32 D_VB+8,d0
  1090  89d2 a08400b7388524c8...	+LDD32 D_VA+4,a1		; find
  1091  89df a08800b7388504c8...	+LDD32 D_VA+8,d1
  1092  89ec 38                 	sec				; last place it could start (0 based)
  1093  89ed a500               	lda d0
  1094  89ef e504               	sbc d1
  1095  89f1 8508               	sta d2
  1096  89f3 a502               	lda d0+2
  1097  89f5 e506               	sbc d1+2
  1098  89f7 850a               	sta d2+2
  1099  89f9 9056               	bcc @no
  1100  89fb a514850ca516850e   	+MOV32 d5,d3
  1101  8a03 a50cd002c60ec60c   	+DEC32 d3			; place (0 based)
  1102                          @l:
  1103  8a0b a50ac50ed004a508...	+CMP32 d3,d2
  1104  8a15 903a               	bcc @no
  1105  8a17 18                 	clc
  1106  8a18 a520               	lda a0
  1107  8a1a 650c               	adc d3
  1108  8a1c 8528               	sta a2
  1109  8a1e a522               	lda a0+2
  1110  8a20 650e               	adc d3+2
  1111  8a22 852a               	sta a2+2
  1112  8a24 a00000             	ldy #0
  1113                          @c:
  1114  8a27 c404               	cpy d1
  1115  8a29 f00d               	beq @yes
  1116  8a2b e220               	+A8
  1117  8a2d b728               	lda [a2],y
  1118  8a2f d724               	cmp [a1],y
  1119  8a31 c220               	+A16
  1120  8a33 d014               	bne @n
  1121  8a35 c8                 	iny
  1122  8a36 80ef               	bra @c
  1123                          @yes:
  1124  8a38 a50c8504a50e8506   	+MOV32 d3,d1
  1125  8a40 e604d002e606       	+INC32 d1
  1126  8a46 4c2581             	jmp fu_setd1
  1127                          @n:
  1128  8a49 e60cd002e60e       	+INC32 d3
  1129  8a4f 80ba               	bra @l
  1130                          @no:
  1131  8a51 4c1981             	jmp fu_zero
  1132                          @fc:
  1133  8a54 4ca280             	jmp fcerr
  1134                          
  1135                          ; STRING$(n, character code or string)
  1136                          fn_string:
  1137  8a57 a928008500209e0f   	+EXPECT '('
  1138  8a5f 20887f             	jsr evalint
  1139  8a62 209980             	jsr fu_u16
  1140  8a65 d404               	pei (d1)
  1141  8a67 a92c008500209e0f   	+EXPECT ','
  1142  8a6f 20683b             	jsr eval
  1143  8a72 a929008500209e0f   	+EXPECT ')'
  1144  8a7a a08000b738         	+LDD D_VA
  1145  8a7f c90300             	cmp #T_STR
  1146  8a82 d01a               	bne @n
  1147  8a84 a08800b738c8c817...	+TSTD32 D_VA+8
  1148  8a8d d003               	bne +
  1149  8a8f 4ca280             	jmp fcerr
  1150  8a92 20cc80             +	jsr fu_vastr
  1151  8a95 a720               	lda [a0]
  1152  8a97 29ff00             	and #$00ff
  1153  8a9a 8508               	sta d2
  1154  8a9c 800a               	bra @m
  1155                          @n:
  1156  8a9e 20ba80             	jsr fu_vaint
  1157  8aa1 209280             	jsr fu_u8
  1158  8aa4 a504               	lda d1
  1159  8aa6 8508               	sta d2
  1160                          @m:
  1161  8aa8 68                 	pla
  1162                          ; VA = A copies of the byte D2
  1163                          fu_fill:
  1164  8aa9 8500               	sta d0
  1165  8aab 6402               	stz d0+2
  1166                          ; VA = D0 copies of the byte D2
  1167                          fillstr:
  1168  8aad 205a7b             	jsr mkstr
  1169  8ab0 a5000502           	+TST32 d0
  1170  8ab4 f010               	beq @r
  1171  8ab6 a00000             	ldy #0
  1172  8ab9 a508               	lda d2
  1173  8abb e220               	+A8
  1174  8abd 9720               -	sta [a0],y
  1175  8abf c8                 	iny
  1176  8ac0 c400               	cpy d0
  1177  8ac2 d0f9               	bne -
  1178  8ac4 c220               	+A16
  1179                          @r:
  1180  8ac6 60                 	rts
  1181                          
  1182                          fn_space:
  1183  8ac7 20fe7f             	jsr pnum
  1184  8aca 20ba80             	jsr fu_vaint
  1185  8acd 209980             	jsr fu_u16
  1186  8ad0 a92000             	lda #' '
  1187  8ad3 8508               	sta d2
  1188  8ad5 a504               	lda d1
  1189  8ad7 80d0               	bra fu_fill
  1190                          
  1191                          ; (casestr: D5 = 'a' to make capitals, 'A' for small letters)
  1192                          fn_ucase:
  1193  8ad9 a96100             	lda #'a'
  1194  8adc 8003               	bra casestr
  1195                          fn_lcase:
  1196  8ade a94100             	lda #'A'
  1197                          casestr:
  1198  8ae1 48                 	pha
  1199  8ae2 200b80             	jsr pstrarg
  1200  8ae5 68                 	pla
  1201  8ae6 8514               	sta d5
  1202  8ae8 20cc80             	jsr fu_vastr
  1203  8aeb a5208528a522852a   	+MOV32 a0,a2
  1204  8af3 205a7b             	jsr mkstr
  1205  8af6 a5000502           	+TST32 d0
  1206  8afa f020               	beq @r
  1207  8afc a00000             	ldy #0
  1208                          @l:
  1209  8aff b728               	lda [a2],y
  1210  8b01 29ff00             	and #$00ff
  1211  8b04 aa                 	tax
  1212  8b05 38                 	sec
  1213  8b06 e514               	sbc d5
  1214  8b08 c91a00             	cmp #26
  1215  8b0b 8a                 	txa
  1216  8b0c b003               	bcs +
  1217  8b0e 492000             	eor #$20
  1218  8b11 e220               +	+A8
  1219  8b13 9720               	sta [a0],y
  1220  8b15 c220               	+A16
  1221  8b17 c8                 	iny
  1222  8b18 c400               	cpy d0
  1223  8b1a d0e3               	bne @l
  1224                          @r:
  1225  8b1c 60                 	rts
  1226                          
  1227                          ; INKEY$: the key waiting, or "" if there's none
  1228                          fn_inkey:
  1229  8b1d 64006402           	+CLR32 d0
  1230  8b21 e220               	+A8
  1231  8b23 af00fc1b           	lda IO_KEYQ_SIZE
  1232  8b27 c220               	+A16
  1233  8b29 29ff00             	and #$00ff
  1234  8b2c d003               	bne +
  1235  8b2e 4c5a7b             	jmp mkstr
  1236  8b31 af01fc1b           +	lda IO_KEYQ_WAITING
  1237  8b35 29ff00             	and #$00ff
  1238  8b38 8508               	sta d2
  1239  8b3a e220               	+A8
  1240  8b3c 8f02fc1b           	sta IO_KEYQ_DEQUEUE
  1241  8b40 c220               	+A16
  1242  8b42 a90100             	lda #1
  1243  8b45 4ca98a             	jmp fu_fill

; ******** Source: b816.a
    33                          	; numeric functions, time, CALL, string functions

; ******** Source: b816file.a
     1                          ; IML BASIC 65816: module file (see docs/basic816.md)
     2                          ; basic.s section: files
     3                          ;
     4                          ; BASIC's files (docs/mli.md): numbers 1-8, each with a 1024 byte I/O buffer at
     5                          ; MLI_FBUFS + (n-1)*1024. Routines work with "the file index" n-1 (0-7) in D3, which indexes
     6                          ; D_FREF (the ProDOS ref_num, 0 = not open), D_FMODE (1 INPUT, 2 OUTPUT/APPEND; bit 7: the
     7                          ; last line read ended with a CR) and D_FCOL (the column PRINT # is at). ProDOS errors become
     8                          ; BASIC errors through ferr. Text files are TXT ($04) with lines ending in a CR (13);
     9                          ; reading also takes a LF as a line end, and a CR then a LF as one.
    10                          ;
    11                          ; The 65816 MLI takes its parameter table's address inline after the JSL, and this code is
    12                          ; in ROM: so every table is built at FT (bank 0, fixed), and mli calls it through a small
    13                          ; trampoline at FTRAMP that it writes there (JSL MLI_ENTRY, the call number, FT, RTL).
    14                          ; Paths are built on the stack (bank 0) as on the 68000: table fields are 3 byte pointers.
    15                          	!al
    16                          	!rl
    17                          
    18                          FT		= $000f00		; the MLI parameter table (up to 18 bytes)
    19                          FBYTE		= $000fe0		; one byte: putc's to a file, EOF's look ahead
    20                          FTRAMP		= $000ff0		; 9 bytes: JSL MLI_ENTRY, call, FT (3), RTL
    21                          
    22                          ; the file statements, from TX_OPEN on
    23                          fsttab:
    24  8b48 e59008924a92e294...	!word st_open,st_close,st_write,st_kill,st_name,st_prefix,st_catalog,st_filer
    25  8b58 9495b595           	!word st_mkdir,st_rmdir
    26                          
    27                          ; call the MLI: A = the call number, the table at FT -> D0 = the ProDOS error, Z set if
    28                          ; none (A = it too). Keeps the other pseudo registers
    29                          mli:
    30  8b5c e220               	+A8
    31  8b5e 8ff40f00           	sta+3 FTRAMP+4
    32  8b62 c220               	+A16
    33  8b64 a92210             	lda #$1022			; JSL $001010
    34  8b67 8ff00f00           	sta+3 FTRAMP
    35  8b6b a91000             	lda #(MLI_ENTRY >> 8) & $ffff
    36  8b6e 8ff20f00           	sta+3 FTRAMP+2
    37  8b72 a9000f             	lda #FT & $ffff
    38  8b75 8ff50f00           	sta+3 FTRAMP+5
    39  8b79 a9006b             	lda #$6b00 | (FT >> 16)		; the bank, RTL
    40  8b7c 8ff70f00           	sta+3 FTRAMP+7
    41  8b80 22f00f00           	jsl FTRAMP
    42  8b84 29ff00             	and #$00ff
    43  8b87 8500               	sta d0
    44  8b89 6402               	stz d0+2
    45  8b8b 60                 	rts
    46                          
    47                          ; CLOSE with ref_num 0: every file the MLI has open (a cold start: files left open before
    48                          ; a reset). Keeps all but D0
    49                          mliclose0:
    50  8b8c a90100             	lda #1				; +0 1, +1 ref_num 0
    51  8b8f 8f000f00           	sta+3 FT
    52  8b93 a9cc00             	lda #$cc
    53  8b96 80c4               	bra mli
    54                          
    55                          ; store A1 as a 3 byte little endian pointer at FT+X (a parameter table field). Keeps all
    56                          ; but A
    57                          put24:
    58  8b98 a524               	lda a1
    59  8b9a 9f000f00           	sta+3 FT,x
    60  8b9e a525               	lda a1+1
    61  8ba0 9f010f00           	sta+3 FT+1,x
    62  8ba4 60                 	rts
    63                          
    64                          ; the ProDOS error D0.B as a BASIC error (doesn't return; ON ERROR can trap it)
    65                          ferr:
    66  8ba5 a20000             	ldx #0
    67                          @l:
    68  8ba8 bdc78b             	lda fi_etab,x
    69  8bab 29ff00             	and #$00ff
    70  8bae f011               	beq @io
    71  8bb0 c500               	cmp d0
    72  8bb2 f004               	beq @f
    73  8bb4 e8                 	inx
    74  8bb5 e8                 	inx
    75  8bb6 80f0               	bra @l
    76                          @f:
    77  8bb8 bdc88b             	lda fi_etab+1,x
    78  8bbb 29ff00             	and #$00ff
    79  8bbe 4c681c             	jmp error
    80                          @io:
    81  8bc1 a924004c681c       	+ERROR E_IO			; $27, $52 and anything else
    82                          fi_etab:
    83  8bc7 4320462150234725...	!byte $43,E_BN,$46,E_FNF,$50,E_AO,$47,E_FE,$48,E_DK,$4c,E_IE,$40,E_NM,$4b,E_NM
    84  8bd7 42294929282a452a...	!byte $42,E_TF,$49,E_TF,$28,E_DU,$45,E_DU,$2b,E_PD,$4e,E_PD,$44,E_PN,$4d,E_FC
    85  8be7 00                 	!byte 0
    86                          
    87                          ; Y = A + D3 (the file's byte in one of the D_F... arrays), A = that byte (Z set if 0)
    88                          fi_at:
    89  8be8 18                 	clc
    90  8be9 650c               	adc d3
    91  8beb a8                 	tay
    92  8bec b738               	lda [a6],y
    93  8bee 29ff00             	and #$00ff
    94  8bf1 60                 	rts
    95                          
    96                          ; the byte at D_x+D3 (fi_at's Y) = A
    97                          fi_st:
    98  8bf2 e220               	+A8
    99  8bf4 9738               	sta [a6],y
   100  8bf6 c220               	+A16
   101  8bf8 60                 	rts
   102                          
   103                          ; A = the ref_num of file index D3 in the high byte, A in the low (+0 pcount, +1 ref_num)
   104                          fi_pref:
   105  8bf9 48                 	pha
   106  8bfa a9e007             	lda #D_FREF
   107  8bfd 20e88b             	jsr fi_at
   108  8c00 eb                 	xba
   109  8c01 0301               	ora 1,s
   110  8c03 7a                 	ply
   111  8c04 60                 	rts
   112                          
   113                          ; a file number D0:D1 (from evalint) -> D3.L = its index (0-7); Bad file number if it isn't
   114                          ; 1-8. Keeps all but D3
   115                          fnum:
   116  8c05 a500               	lda d0
   117  8c07 0502               	ora d0+2
   118  8c09 0506               	ora d1+2
   119  8c0b d00d               	bne fi_bn
   120  8c0d a504               	lda d1
   121  8c0f 3a                 	dec
   122  8c10 c90800             	cmp #8
   123  8c13 b005               	bcs fi_bn
   124  8c15 850c               	sta d3
   125  8c17 640e               	stz d3+2
   126  8c19 60                 	rts
   127                          fi_bn:
   128  8c1a a920004c681c       	+ERROR E_BN
   129                          
   130                          ; [#]n at A5 -> D3 = the index of file n (not checked for being open)
   131                          fi_hashn:
   132  8c20 208d0f             	jsr peek
   133  8c23 c92300             	cmp #'#'
   134  8c26 d006               	bne @n
   135  8c28 e634d002e636       	+INC32 a5
   136                          @n:
   137  8c2e 20887f             	jsr evalint
   138  8c31 80d2               	bra fnum
   139                          
   140                          ; [#]n at A5 -> D3 = the index of file n, which must be open (else Bad file number), and
   141                          ; D2.L = its mode (1 INPUT, 2 OUTPUT)
   142                          fileno:
   143  8c33 20208c             	jsr fi_hashn
   144                          	; fall into fmode
   145                          
   146                          ; file index D3 -> D2.L = its mode (1 INPUT, 2 OUTPUT); Bad file number if it isn't open.
   147                          ; Keeps all but D2
   148                          fmode:
   149  8c36 a9e007             	lda #D_FREF
   150  8c39 20e88b             	jsr fi_at
   151  8c3c f0dc               	beq fi_bn
   152  8c3e a9e807             	lda #D_FMODE
   153  8c41 20e88b             	jsr fi_at
   154  8c44 290300             	and #3
   155  8c47 8508               	sta d2
   156  8c49 640a               	stz d2+2
   157  8c4b 60                 	rts
   158                          
   159                          ; the "#n," of PRINT # and WRITE # at A5: D_FOUT = n (a file open for output, else Bad file
   160                          ; number / Bad file mode). No # there: D_FOUT = 0 (the screen)
   161                          pfile:
   162  8c4c a0f807e220a90097...	+CLRDB D_FOUT
   163  8c57 208d0f             	jsr peek
   164  8c5a c92300             	cmp #'#'
   165  8c5d d023               	bne @r
   166  8c5f 20338c             	jsr fileno
   167  8c62 a508               	lda d2
   168  8c64 c90200             	cmp #2
   169  8c67 d01a               	bne fi_bm
   170  8c69 a50c               	lda d3
   171  8c6b 1a                 	inc
   172  8c6c a0f807e2209738c2...	+STDB D_FOUT
   173  8c75 20548d             	jsr stmtend			; a comma, or nothing (PRINT #1: a new line)
   174  8c78 f008               	beq @r
   175  8c7a a92c008500209e0f   	+EXPECT ','
   176                          @r:
   177  8c82 60                 	rts
   178                          fi_bm:
   179  8c83 a922004c681c       	+ERROR E_BM
   180                          
   181                          ; the column the output is at (D_FOUT's file, or the screen's cursor) -> D0.L. Keeps the rest
   182                          outcol:
   183  8c89 a0f807b73829ff00   	+LDDB D_FOUT
   184  8c91 f009               	beq @s
   185  8c93 18                 	clc
   186  8c94 69ef07             	adc #D_FCOL-1
   187  8c97 a8                 	tay
   188  8c98 b738               	lda [a6],y
   189  8c9a 8004               	bra @r
   190                          @s:
   191  8c9c af14fc1b           	lda IO_CON_CURSORH
   192                          @r:
   193  8ca0 29ff00             	and #$00ff
   194  8ca3 8500               	sta d0
   195  8ca5 6402               	stz d0+2
   196  8ca7 60                 	rts
   197                          
   198                          ; is the word at X (code bank, upper case, zero terminated) next at A5 (after spaces), as a
   199                          ; whole word? If so A5 goes past it and Z is set, else Z is clear. For AS, OUTPUT and
   200                          ; APPEND, which aren't keywords. Keeps D1-D7/A0-A4
   201                          isword:
   202  8ca8 da                 	phx
   203  8ca9 208d0f             	jsr peek
   204  8cac fa                 	plx
   205  8cad a00000             	ldy #0
   206                          @l:
   207  8cb0 bd0000             	lda+2 0,x
   208  8cb3 29ff00             	and #$00ff
   209  8cb6 f00f               	beq @e
   210  8cb8 8540               	sta t0
   211  8cba b734               	lda [a5],y
   212  8cbc 29ff00             	and #$00ff
   213  8cbf c540               	cmp t0
   214  8cc1 d02b               	bne @no
   215  8cc3 e8                 	inx
   216  8cc4 c8                 	iny
   217  8cc5 80e9               	bra @l
   218                          @e:
   219  8cc7 b734               	lda [a5],y			; it mustn't go on as a longer name
   220  8cc9 29ff00             	and #$00ff
   221  8ccc 20f20f             	jsr cr_islab
   222  8ccf 901d               	bcc @no
   223  8cd1 c92400             	cmp #'$'
   224  8cd4 f018               	beq @no
   225  8cd6 c92500             	cmp #'%'
   226  8cd9 f013               	beq @no
   227  8cdb c92600             	cmp #'&'
   228  8cde f00e               	beq @no
   229  8ce0 98                 	tya
   230  8ce1 18                 	clc
   231  8ce2 6534               	adc a5
   232  8ce4 8534               	sta a5
   233  8ce6 9002               	bcc +
   234  8ce8 e636               	inc a5+2
   235  8cea a90000             +	lda #0
   236  8ced 60                 	rts
   237                          @no:
   238  8cee a90100             	lda #1
   239  8cf1 60                 	rts
   240                          
   241                          w_as:
   242  8cf2 415300             	!tx "AS",0
   243                          w_output:
   244  8cf5 4f555450555400     	!tx "OUTPUT",0
   245                          w_append:
   246  8cfc 415050454e4400     	!tx "APPEND",0
   247                          
   248                          ; a string expression at A5 -> a counted path (up to 64 characters, else Bad file name) at
   249                          ; A1 (65 bytes). Keeps A1
   250                          getpath:
   251  8d03 d426d424           	+PUSH32 a1
   252  8d07 20777f             	jsr evalstr
   253  8d0a 688524688526       	+POP32 a1
   254  8d10 a08800b7388500c8...	+LDD32 D_VA+8, d0
   255  8d1d a502               	lda d0+2
   256  8d1f d02d               	bne @nm
   257  8d21 a500               	lda d0
   258  8d23 c94100             	cmp #65
   259  8d26 b026               	bcs @nm
   260  8d28 a08400b7388520c8...	+LDD32 D_VA+4, a0
   261  8d35 a600               	ldx d0
   262  8d37 a00000             	ldy #0
   263  8d3a e220               	+A8
   264  8d3c a500               	lda d0
   265  8d3e 8724               	sta [a1]
   266  8d40 8a                 	txa
   267  8d41 f008               	beq @r
   268                          @l:
   269  8d43 b720               	lda [a0],y
   270  8d45 c8                 	iny
   271  8d46 9724               	sta [a1],y
   272  8d48 ca                 	dex
   273  8d49 d0f8               	bne @l
   274                          @r:
   275  8d4b c220               	+A16
   276  8d4d 60                 	rts
   277                          @nm:
   278  8d4e a928004c681c       	+ERROR E_NM
   279                          
   280                          ; at the end of a statement (nothing, : or ELSE)? Z set if so. D0 = A = the next character
   281                          stmtend:
   282  8d54 208d0f             	jsr peek
   283  8d57 f008               	beq @r
   284  8d59 c93a00             	cmp #':'
   285  8d5c f003               	beq @r
   286  8d5e c9a200             	cmp #TK_ELSE
   287                          @r:
   288  8d61 60                 	rts
   289                          
   290                          ; MLI call A with a 2 parameter table: +1 the ref_num of file index D3, +2 a 3 byte value
   291                          ; D1 -> D1.L = that value after the call (GET_MARK, SET_MARK, GET_EOF, SET_EOF), D0.B = the
   292                          ; ProDOS error, Z set if none. Keeps all but D0-D1
   293                          fcall2:
   294  8d62 48                 	pha
   295  8d63 a90200             	lda #2
   296  8d66 20f98b             	jsr fi_pref
   297  8d69 8f000f00           	sta+3 FT
   298  8d6d a504               	lda d1
   299  8d6f 8f020f00           	sta+3 FT+2
   300  8d73 a505               	lda d1+1
   301  8d75 8f030f00           	sta+3 FT+3
   302  8d79 68                 	pla
   303  8d7a 205c8b             	jsr mli
   304  8d7d af020f00           	lda+3 FT+2
   305  8d81 8504               	sta d1
   306  8d83 af040f00           	lda+3 FT+4
   307  8d87 29ff00             	and #$00ff
   308  8d8a 8506               	sta d1+2
   309  8d8c a500               	lda d0
   310  8d8e 60                 	rts
   311                          
   312                          ; CREATE the path at A1 (counted) with file type D1.B and storage type D2.B ($01 a file, $0D
   313                          ; a directory), access $C3, dated now -> D0.B = the ProDOS error, Z set if none. Keeps all
   314                          ; but D0
   315                          create:
   316  8d8f a90700             	lda #7
   317  8d92 8f000f00           	sta+3 FT
   318  8d96 a20100             	ldx #1
   319  8d99 20988b             	jsr put24
   320  8d9c a504               	lda d1
   321  8d9e eb                 	xba
   322  8d9f 2900ff             	and #$ff00
   323  8da2 09c300             	ora #$c3
   324  8da5 8f040f00           	sta+3 FT+4			; +4 access, +5 file_type
   325  8da9 a90000             	lda #0
   326  8dac 8f060f00           	sta+3 FT+6			; aux_type
   327  8db0 8f0a0f00           	sta+3 FT+10
   328  8db4 8f0b0f00           	sta+3 FT+11			; the dates
   329  8db8 a508               	lda d2
   330  8dba 29ff00             	and #$00ff
   331  8dbd 8f080f00           	sta+3 FT+8			; storage_type, +9 0
   332  8dc1 a9c000             	lda #$c0
   333  8dc4 4c5c8b             	jmp mli
   334                          
   335                          ; close file index D3 (if it's open) -> D0.B = the ProDOS error, Z set if none. The number
   336                          ; is free afterwards even if the CLOSE failed. Keeps all but D0
   337                          closef:
   338  8dc7 6400               	stz d0
   339  8dc9 6402               	stz d0+2
   340  8dcb a9e807             	lda #D_FMODE
   341  8dce 20e88b             	jsr fi_at
   342  8dd1 a90000             	lda #0
   343  8dd4 20f28b             	jsr fi_st
   344  8dd7 a9e007             	lda #D_FREF
   345  8dda 20e88b             	jsr fi_at
   346  8ddd f016               	beq @r
   347  8ddf 48                 	pha
   348  8de0 a90000             	lda #0
   349  8de3 20f28b             	jsr fi_st
   350  8de6 68                 	pla
   351  8de7 eb                 	xba
   352  8de8 090100             	ora #1
   353  8deb 8f000f00           	sta+3 FT
   354  8def a9cc00             	lda #$cc
   355  8df2 205c8b             	jsr mli
   356                          @r:
   357  8df5 a500               	lda d0
   358  8df7 60                 	rts
   359                          
   360                          ; close every file (RUN, NEW, CLEAR, END, LOMEM, editing the program); errors are ignored.
   361                          ; Keeps all registers
   362                          closeall:
   363  8df8 d402d400           	+PUSH32 d0
   364  8dfc d40ed40c           	+PUSH32 d3
   365  8e00 a0f807e220a90097...	+CLRDB D_FOUT
   366  8e0b a90700             	lda #7
   367  8e0e 850c               	sta d3
   368  8e10 640e               	stz d3+2
   369                          @l:
   370  8e12 20c78d             	jsr closef
   371  8e15 c60c               	dec d3
   372  8e17 10f9               	bpl @l
   373  8e19 68850c68850e       	+POP32 d3
   374  8e1f 688500688502       	+POP32 d0
   375  8e25 60                 	rts
   376                          
   377                          ; write D2.L bytes at A0 to file index D3 (open for output), counting its column (a CR
   378                          ; makes it 0; it stops at 255). ProDOS errors are BASIC errors. Keeps all but D0
   379                          fwrite:
   380  8e26 d40ad408           	+PUSH32 d2
   381  8e2a d412d410           	+PUSH32 d4
   382  8e2e d422d420           	+PUSH32 a0
   383                          @l:
   384  8e32 a508               	lda d2
   385  8e34 050a               	ora d2+2
   386  8e36 f07c               	beq @x
   387  8e38 a50a               	lda d2+2			; at most 32K at a time
   388  8e3a d007               	bne @big
   389  8e3c a508               	lda d2
   390  8e3e c90180             	cmp #$8001
   391  8e41 9003               	bcc @c
   392                          @big:
   393  8e43 a90080             	lda #$8000
   394                          @c:
   395  8e46 8510               	sta d4
   396  8e48 8f050f00           	sta+3 FT+5
   397  8e4c a90400             	lda #4
   398  8e4f 20f98b             	jsr fi_pref
   399  8e52 8f000f00           	sta+3 FT
   400  8e56 a520               	lda a0
   401  8e58 8f020f00           	sta+3 FT+2
   402  8e5c a521               	lda a0+1
   403  8e5e 8f030f00           	sta+3 FT+3
   404  8e62 a9cb00             	lda #$cb
   405  8e65 205c8b             	jsr mli
   406  8e68 f003               	beq @ok
   407  8e6a 4ca58b             	jmp ferr
   408                          @ok:
   409  8e6d a9f007             	lda #D_FCOL			; the column
   410  8e70 20e88b             	jsr fi_at
   411  8e73 5a                 	phy
   412  8e74 8540               	sta t0
   413  8e76 a00000             	ldy #0
   414                          @cl:
   415  8e79 b720               	lda [a0],y
   416  8e7b 29ff00             	and #$00ff
   417  8e7e c90d00             	cmp #13
   418  8e81 d004               	bne @cn
   419  8e83 6440               	stz t0
   420  8e85 8009               	bra @ce
   421                          @cn:
   422  8e87 a540               	lda t0
   423  8e89 c9ff00             	cmp #$ff
   424  8e8c f002               	beq @ce
   425  8e8e e640               	inc t0
   426                          @ce:
   427  8e90 c8                 	iny
   428  8e91 c410               	cpy d4
   429  8e93 d0e4               	bne @cl
   430  8e95 7a                 	ply
   431  8e96 a540               	lda t0
   432  8e98 20f28b             	jsr fi_st
   433  8e9b 18                 	clc
   434  8e9c a520               	lda a0
   435  8e9e 6510               	adc d4
   436  8ea0 8520               	sta a0
   437  8ea2 9002               	bcc +
   438  8ea4 e622               	inc a0+2
   439  8ea6 38                 +	sec
   440  8ea7 a508               	lda d2
   441  8ea9 e510               	sbc d4
   442  8eab 8508               	sta d2
   443  8ead b083               	bcs @l
   444  8eaf c60a               	dec d2+2
   445  8eb1 827eff             	brl @l
   446                          @x:
   447  8eb4 688520688522       	+POP32 a0
   448  8eba 688510688512       	+POP32 d4
   449  8ec0 68850868850a       	+POP32 d2
   450  8ec6 60                 	rts
   451                          
   452                          ; go back D0.L bytes in file index D3 (INPUT # read further than it used), and forget the
   453                          ; CR at the end of the last line (D_FMODE bit 7) -> D0.B = the ProDOS error, Z set if none.
   454                          ; Keeps all but D0-D1
   455                          fback:
   456  8ec7 d402d400           	+PUSH32 d0
   457  8ecb a9cf00             	lda #$cf			; GET_MARK
   458  8ece 20628d             	jsr fcall2
   459  8ed1 d018               	bne @r
   460  8ed3 38                 	sec
   461  8ed4 a504               	lda d1
   462  8ed6 e301               	sbc 1,s
   463  8ed8 8504               	sta d1
   464  8eda a506               	lda d1+2
   465  8edc e303               	sbc 3,s
   466  8ede 8506               	sta d1+2
   467  8ee0 a9ce00             	lda #$ce			; SET_MARK
   468  8ee3 20628d             	jsr fcall2
   469  8ee6 d003               	bne @r
   470  8ee8 20f08e             	jsr fi_nocr
   471                          @r:
   472  8eeb 68                 	pla
   473  8eec 68                 	pla
   474  8eed a500               	lda d0
   475  8eef 60                 	rts
   476                          
   477                          ; clear D_FMODE bit 7 of file index D3
   478                          fi_nocr:
   479  8ef0 a9e807             	lda #D_FMODE
   480  8ef3 20e88b             	jsr fi_at
   481  8ef6 297f00             	and #$7f
   482  8ef9 4cf28b             	jmp fi_st
   483                          
   484                          ; read the next line of file index D3 (open for INPUT: NEWLINE stops a READ at a CR) into a
   485                          ; temporary string -> A0 = the text (a zero after it), D1.L = its length, D2.L = how many
   486                          ; bytes ended it (1: a CR or a LF; 0: the end of the file). Carry set (D1 = 0) if the file
   487                          ; was already at its end. A LF right after a CR is skipped (D_FMODE bit 7 says the last line
   488                          ; ended with a CR); if a READ went past a LF, the mark goes back to just after it. Lines
   489                          ; can be up to 65535 characters (else String too long). Keeps D3-D7/A1-A4
   490                          ;   D4 the bytes in the buffer, D5 its size, D6 the bytes read, D7 the request, A4 the buffer
   491                          frdline:
   492  8efc d412d410           	+PUSH32 d4
   493  8f00 d416d414           	+PUSH32 d5
   494  8f04 d41ad418           	+PUSH32 d6
   495  8f08 d41ed41c           	+PUSH32 d7
   496  8f0c d426d424           	+PUSH32 a1
   497  8f10 d432d430           	+PUSH32 a4
   498  8f14 a90001             	lda #256
   499  8f17 8514               	sta d5
   500  8f19 6416               	stz d5+2
   501  8f1b 1a                 	inc
   502  8f1c 8500               	sta d0
   503  8f1e 6402               	stz d0+2
   504  8f20 20d47a             	jsr talloc
   505  8f23 a5208530a5228532   	+MOV32 a0, a4
   506  8f2b 6410               	stz d4
   507  8f2d 6412               	stz d4+2
   508  8f2f 641a               	stz d6+2
   509  8f31 641e               	stz d7+2
   510                          @rd:
   511  8f33 a90400             	lda #4
   512  8f36 20f98b             	jsr fi_pref
   513  8f39 8f000f00           	sta+3 FT
   514  8f3d 18                 	clc
   515  8f3e a530               	lda a4
   516  8f40 6510               	adc d4
   517  8f42 8f020f00           	sta+3 FT+2
   518  8f46 a532               	lda a4+2
   519  8f48 690000             	adc #0
   520  8f4b e220               	+A8
   521  8f4d 8f040f00           	sta+3 FT+4
   522  8f51 c220               	+A16
   523  8f53 38                 	sec
   524  8f54 a514               	lda d5
   525  8f56 e510               	sbc d4
   526  8f58 851c               	sta d7				; the request
   527  8f5a 8f050f00           	sta+3 FT+5
   528  8f5e a9ca00             	lda #$ca
   529  8f61 205c8b             	jsr mli
   530  8f64 f01c               	beq @got
   531  8f66 c94c00             	cmp #$4c
   532  8f69 f003               	beq @eof
   533  8f6b 4ca58b             	jmp ferr
   534                          @eof:
   535  8f6e 6408               	stz d2				; the end of the file
   536  8f70 640a               	stz d2+2
   537  8f72 a510               	lda d4
   538  8f74 f003               	beq +
   539  8f76 820c01             	brl @fin
   540  8f79 6404               +	stz d1				; nothing at all
   541  8f7b 6406               	stz d1+2
   542  8f7d 20a990             	jsr fi_pop
   543  8f80 38                 	sec
   544  8f81 60                 	rts
   545                          @got:
   546  8f82 af070f00           	lda+3 FT+7
   547  8f86 8518               	sta d6				; the bytes read
   548  8f88 a9e807             	lda #D_FMODE
   549  8f8b 20e88b             	jsr fi_at
   550  8f8e 898000             	bit #$80
   551  8f91 f037               	beq @nsk
   552  8f93 20f08e             	jsr fi_nocr
   553  8f96 a730               	lda [a4]
   554  8f98 29ff00             	and #$00ff
   555  8f9b c90a00             	cmp #10				; the LF of a CR LF: drop it
   556  8f9e d02a               	bne @nsk
   557  8fa0 c618               	dec d6
   558  8fa2 c61c               	dec d7
   559  8fa4 a5308524a5328526   	+MOV32 a4, a1
   560  8fac a5308520a5328522   	+MOV32 a4, a0
   561  8fb4 e620d002e622       	+INC32 a0
   562  8fba a518               	lda d6
   563  8fbc 8500               	sta d0
   564  8fbe 6402               	stz d0+2
   565  8fc0 20147b             	jsr copyb
   566  8fc3 a518               	lda d6
   567  8fc5 d003               	bne @nsk
   568  8fc7 8269ff             	brl @rd
   569                          @nsk:
   570  8fca 18                 	clc				; a LF in what was read?
   571  8fcb a530               	lda a4
   572  8fcd 6510               	adc d4
   573  8fcf 8520               	sta a0
   574  8fd1 a532               	lda a4+2
   575  8fd3 690000             	adc #0
   576  8fd6 8522               	sta a0+2
   577  8fd8 a00000             	ldy #0
   578                          @lf:
   579  8fdb c418               	cpy d6
   580  8fdd b029               	bcs @nolf
   581  8fdf b720               	lda [a0],y
   582  8fe1 29ff00             	and #$00ff
   583  8fe4 c90a00             	cmp #10
   584  8fe7 f003               	beq @islf
   585  8fe9 c8                 	iny
   586  8fea 80ef               	bra @lf
   587                          @islf:
   588  8fec 98                 	tya				; the line ends there
   589  8fed 18                 	clc
   590  8fee 6510               	adc d4
   591  8ff0 8510               	sta d4
   592  8ff2 8440               	sty t0
   593  8ff4 a518               	lda d6
   594  8ff6 38                 	sec
   595  8ff7 e540               	sbc t0
   596  8ff9 3a                 	dec				; the bytes read after the LF: go back
   597  8ffa f02f               	beq @one
   598  8ffc 8500               	sta d0
   599  8ffe 6402               	stz d0+2
   600  9000 20c78e             	jsr fback
   601  9003 f026               	beq @one
   602  9005 4ca58b             	jmp ferr
   603                          @nolf:
   604  9008 a518               	lda d6
   605  900a f075               	beq @short
   606  900c a418               	ldy d6
   607  900e 88                 	dey
   608  900f b720               	lda [a0],y
   609  9011 29ff00             	and #$00ff
   610  9014 c90d00             	cmp #13
   611  9017 d01b               	bne @nocr
   612  9019 98                 	tya				; a CR (the NEWLINE stop)
   613  901a 18                 	clc
   614  901b 6510               	adc d4
   615  901d 8510               	sta d4
   616  901f a9e807             	lda #D_FMODE
   617  9022 20e88b             	jsr fi_at
   618  9025 098000             	ora #$80
   619  9028 20f28b             	jsr fi_st
   620                          @one:
   621  902b a90100             	lda #1
   622  902e 8508               	sta d2
   623  9030 640a               	stz d2+2
   624  9032 8051               	bra @fin
   625                          @nocr:
   626  9034 a510               	lda d4
   627  9036 18                 	clc
   628  9037 6518               	adc d6
   629  9039 8510               	sta d4
   630  903b a518               	lda d6
   631  903d c51c               	cmp d7
   632  903f 9040               	bcc @short			; less than asked for: the end of the file
   633  9041 a514               	lda d5				; the buffer is full: twice the size
   634  9043 c9ffff             	cmp #$ffff
   635  9046 b05b               	bcs @ls
   636  9048 0a                 	asl
   637  9049 9003               	bcc +
   638  904b a9ffff             	lda #$ffff
   639  904e 8514               +	sta d5
   640  9050 8500               	sta d0
   641  9052 6402               	stz d0+2
   642  9054 e600d002e602       	+INC32 d0
   643  905a 20d47a             	jsr talloc
   644  905d a5208524a5228526   	+MOV32 a0, a1
   645  9065 a5308520a5328522   	+MOV32 a4, a0
   646  906d a5248530a5268532   	+MOV32 a1, a4
   647  9075 a510               	lda d4
   648  9077 8500               	sta d0
   649  9079 6402               	stz d0+2
   650  907b 20147b             	jsr copyb
   651  907e 82b2fe             	brl @rd
   652                          @short:
   653  9081 6408               	stz d2
   654  9083 640a               	stz d2+2
   655                          @fin:
   656  9085 a410               	ldy d4
   657  9087 a90000             	lda #0
   658  908a e220               	+A8
   659  908c 9730               	sta [a4],y
   660  908e c220               	+A16
   661  9090 a5308520a5328522   	+MOV32 a4, a0
   662  9098 a510               	lda d4
   663  909a 8504               	sta d1
   664  909c 6406               	stz d1+2
   665  909e 20a990             	jsr fi_pop
   666  90a1 18                 	clc
   667  90a2 60                 	rts
   668                          @ls:
   669  90a3 a90c004c681c       	+ERROR E_LS
   670                          
   671                          ; frdline's end: pull what it kept (the return address is under them)
   672                          fi_pop:
   673  90a9 fa                 	plx				; (this routine's return address)
   674  90aa 688530688532       	+POP32 a4
   675  90b0 688524688526       	+POP32 a1
   676  90b6 68851c68851e       	+POP32 d7
   677  90bc 68851868851a       	+POP32 d6
   678  90c2 688514688516       	+POP32 d5
   679  90c8 688510688512       	+POP32 d4
   680  90ce da                 	phx
   681  90cf 60                 	rts
   682                          
   683                          ; S -> A1 (bank 0): the space a statement just took on the stack (tsc, sbc, tcs)
   684                          fi_sa1:
   685  90d0 3b                 	tsc
   686  90d1 1a                 	inc
   687  90d2 1a                 	inc
   688  90d3 1a                 	inc				; (above this call's return address)
   689  90d4 8524               	sta a1
   690  90d6 6426               	stz a1+2
   691  90d8 60                 	rts
   692                          
   693                          fi_sn:
   694  90d9 a900004c681c       	+ERROR E_SN
   695                          fi_ao:
   696  90df a923004c681c       	+ERROR E_AO
   697                          
   698                          ; OPEN path$ FOR INPUT|OUTPUT|APPEND AS [#]n
   699                          ;   INPUT: the file must be there. OUTPUT: made if it isn't (TXT), emptied if it is.
   700                          ;   APPEND: made if it isn't, written at its end
   701                          st_open:
   702  90e5 3b                 	tsc				; 66 bytes: the path
   703  90e6 38                 	sec
   704  90e7 e94200             	sbc #66
   705  90ea 1b                 	tcs
   706  90eb 20d090             	jsr fi_sa1
   707  90ee 20038d             	jsr getpath
   708  90f1 a981008500209e0f   	+EXPECT TK_FOR
   709  90f9 a90100             	lda #1				; the mode: 1 INPUT, 2 OUTPUT, 3 APPEND
   710  90fc 8510               	sta d4
   711  90fe 6412               	stz d4+2
   712  9100 208d0f             	jsr peek
   713  9103 c98400             	cmp #TK_INPUT
   714  9106 d008               	bne @o
   715  9108 e634d002e636       	+INC32 a5
   716  910e 8014               	bra @as
   717                          @o:
   718  9110 e610               	inc d4
   719  9112 a2f58c             	ldx #w_output
   720  9115 20a88c             	jsr isword
   721  9118 f00a               	beq @as
   722  911a e610               	inc d4
   723  911c a2fc8c             	ldx #w_append
   724  911f 20a88c             	jsr isword
   725  9122 d0b5               	bne fi_sn
   726                          @as:
   727  9124 a2f28c             	ldx #w_as
   728  9127 20a88c             	jsr isword
   729  912a d0ad               	bne fi_sn
   730  912c d410               	pei (d4)
   731  912e 20208c             	jsr fi_hashn
   732  9131 68                 	pla
   733  9132 8510               	sta d4
   734  9134 a9e007             	lda #D_FREF
   735  9137 20e88b             	jsr fi_at
   736  913a d0a3               	bne fi_ao
   737  913c 20d090             	jsr fi_sa1
   738  913f a510               	lda d4
   739  9141 c90100             	cmp #1
   740  9144 f017               	beq @open
   741  9146 a90400             	lda #$04			; OUTPUT, APPEND: make it if it isn't there (TXT)
   742  9149 8504               	sta d1
   743  914b a90100             	lda #$01
   744  914e 8508               	sta d2
   745  9150 208f8d             	jsr create
   746  9153 f008               	beq @open
   747  9155 c94700             	cmp #$47			; (it's there already)
   748  9158 f003               	beq @open
   749  915a 4ca58b             	jmp ferr
   750                          @open:
   751  915d a90300             	lda #3
   752  9160 8f000f00           	sta+3 FT
   753  9164 a20100             	ldx #1
   754  9167 20988b             	jsr put24			; +1 the path
   755  916a a90000             	lda #0
   756  916d 8f030f00           	sta+3 FT+3
   757  9171 a50c               	lda d3				; +4 the I/O buffer
   758  9173 0a                 	asl
   759  9174 0a                 	asl
   760  9175 698017             	adc #(MLI_FBUFS >> 8) & $ffff
   761  9178 8f050f00           	sta+3 FT+5
   762  917c a9c800             	lda #$c8
   763  917f 205c8b             	jsr mli
   764  9182 f003               	beq +
   765  9184 4ca58b             	jmp ferr
   766  9187 af070f00           +	lda+3 FT+7			; +7 the ref_num
   767  918b 29ff00             	and #$00ff
   768  918e 8514               	sta d5
   769  9190 a9e007             	lda #D_FREF
   770  9193 20e88b             	jsr fi_at
   771  9196 a514               	lda d5
   772  9198 20f28b             	jsr fi_st
   773  919b a9f007             	lda #D_FCOL
   774  919e 20e88b             	jsr fi_at
   775  91a1 a90000             	lda #0
   776  91a4 20f28b             	jsr fi_st
   777  91a7 a9e807             	lda #D_FMODE
   778  91aa 20e88b             	jsr fi_at
   779  91ad a510               	lda d4
   780  91af c90100             	cmp #1
   781  91b2 f026               	beq @in
   782  91b4 a90200             	lda #2
   783  91b7 20f28b             	jsr fi_st
   784  91ba 6404               	stz d1
   785  91bc 6406               	stz d1+2
   786  91be a9d000             	lda #$d0			; OUTPUT: SET_EOF 0
   787  91c1 a610               	ldx d4
   788  91c3 e00200             	cpx #2
   789  91c6 f00b               	beq @set
   790  91c8 a9d100             	lda #$d1			; APPEND: GET_EOF, then SET_MARK there
   791  91cb 20628d             	jsr fcall2
   792  91ce d02d               	bne @cerr
   793  91d0 a9ce00             	lda #$ce
   794                          @set:
   795  91d3 20628d             	jsr fcall2
   796  91d6 d025               	bne @cerr
   797  91d8 801c               	bra @done
   798                          @in:
   799  91da 20f28b             	jsr fi_st			; INPUT: NEWLINE on, at a CR
   800  91dd a90300             	lda #3
   801  91e0 20f98b             	jsr fi_pref
   802  91e3 8f000f00           	sta+3 FT
   803  91e7 a9ff0d             	lda #$0dff
   804  91ea 8f020f00           	sta+3 FT+2
   805  91ee a9c900             	lda #$c9
   806  91f1 205c8b             	jsr mli
   807  91f4 d007               	bne @cerr
   808                          @done:
   809  91f6 3b                 	tsc
   810  91f7 18                 	clc
   811  91f8 694200             	adc #66
   812  91fb 1b                 	tcs
   813  91fc 60                 	rts
   814                          @cerr:
   815  91fd d400               	pei (d0)			; close it again
   816  91ff 20c78d             	jsr closef
   817  9202 68                 	pla
   818  9203 8500               	sta d0
   819  9205 4ca58b             	jmp ferr
   820                          
   821                          ; CLOSE [[#]n [, [#]n ...]]: no numbers, every file. Closing a number that isn't open is
   822                          ; nothing
   823                          st_close:
   824  9208 20548d             	jsr stmtend
   825  920b f01b               	beq @all
   826                          @l:
   827  920d 20208c             	jsr fi_hashn
   828  9210 20c78d             	jsr closef
   829  9213 f003               	beq +
   830  9215 4ca58b             	jmp ferr
   831  9218 208d0f             +	jsr peek
   832  921b c92c00             	cmp #','
   833  921e d029               	bne @r
   834  9220 e634d002e636       	+INC32 a5
   835  9226 80e5               	bra @l
   836                          @all:
   837  9228 6410               	stz d4				; the first error
   838  922a a90700             	lda #7
   839  922d 850c               	sta d3
   840  922f 640e               	stz d3+2
   841                          @a:
   842  9231 20c78d             	jsr closef
   843  9234 f006               	beq @an
   844  9236 a610               	ldx d4
   845  9238 d002               	bne @an
   846  923a 8510               	sta d4
   847                          @an:
   848  923c c60c               	dec d3
   849  923e 10f1               	bpl @a
   850  9240 a510               	lda d4
   851  9242 f005               	beq @r
   852  9244 8500               	sta d0
   853  9246 4ca58b             	jmp ferr
   854                          @r:
   855  9249 60                 	rts
   856                          
   857                          ; WRITE [#n,] items: strings in quotes, numbers without spaces, commas between them, then
   858                          ; a CR (to file n, or the screen)
   859                          st_write:
   860  924a 204c8c             	jsr pfile
   861                          @l:
   862  924d 20548d             	jsr stmtend
   863  9250 f059               	beq @end
   864  9252 20f72e             	jsr evalp
   865  9255 a08000b738         	+LDD D_VA
   866  925a c90300             	cmp #T_STR
   867  925d d02b               	bne @num
   868  925f a92200             	lda #'"'
   869  9262 20db0d             	jsr cr_putca
   870  9265 a08400b7388520c8...	+LDD32 D_VA+4, a0
   871  9272 a08800b7388504c8...	+LDD32 D_VA+8, d1
   872  927f 206a0e             	jsr putn
   873  9282 a92200             	lda #'"'
   874  9285 20db0d             	jsr cr_putca
   875  9288 8006               	bra @sep
   876                          @num:
   877  928a 206a77             	jsr numtext
   878  928d 201f0e             	jsr puts
   879                          @sep:
   880  9290 208d0f             	jsr peek
   881  9293 c92c00             	cmp #','
   882  9296 f005               	beq @c
   883  9298 c93b00             	cmp #';'
   884  929b d00e               	bne @end
   885                          @c:
   886  929d e634d002e636       	+INC32 a5
   887  92a3 a92c00             	lda #','
   888  92a6 20db0d             	jsr cr_putca
   889  92a9 80a2               	bra @l
   890                          @end:
   891  92ab 20d30d             	jsr crlf
   892  92ae a0f807e220a90097...	+CLRDB D_FOUT
   893  92b9 60                 	rts
   894                          
   895                          ; [#]n of INPUT #/LINE INPUT # -> D3: a file open for INPUT (else Bad file mode), then the
   896                          ; comma
   897                          fi_infile:
   898  92ba 20338c             	jsr fileno
   899  92bd a508               	lda d2
   900  92bf c90100             	cmp #1
   901  92c2 f003               	beq +
   902  92c4 4c838c             	jmp fi_bm
   903  92c7 a92c008500209e0f   +	+EXPECT ','
   904  92cf 60                 	rts
   905                          
   906                          fi_ie:
   907  92d0 a927004c681c       	+ERROR E_IE
   908                          
   909                          ; INPUT #n, var [, var ...]: fields as INPUT reads them (a quoted string, or text up to a
   910                          ; comma), from as many lines as it takes: a field that ends a line without a comma after
   911                          ; it makes the next one start on a new line, and empty lines are skipped there. An empty
   912                          ; field is "" or 0; one that isn't a number for a numeric variable is a Type mismatch.
   913                          ; What's left of the last line is read by the next INPUT # (the file goes back to it)
   914                          ;   on the stack: 1,s where it is in the line (0: no line yet), 5,s the line's end,
   915                          ;   9,s the bytes that ended it, 13,s the index
   916                          st_finput:
   917  92d6 20ba92             	jsr fi_infile
   918  92d9 d40e               	pei (d3+2)
   919  92db d40c               	pei (d3)
   920  92dd a20600             	ldx #6
   921  92e0 f40000             -	pea 0
   922  92e3 ca                 	dex
   923  92e4 d0fa               	bne -
   924                          @var:
   925  92e6 20d038             	jsr target			; -> A1, D7
   926  92e9 a301               	lda 1,s
   927  92eb 0303               	ora 3,s
   928  92ed f01d               	beq @rl
   929  92ef 20c093             	jsr fi_posa0
   930  92f2 208d10             	jsr peeka0
   931  92f5 d04b               	bne @fld
   932  92f7 20c093             	jsr fi_posa0			; the end of the line: after a comma, an empty field
   933  92fa a520d002c622c620   	+DEC32 a0
   934  9302 a72029ff00         	+GETC a0
   935  9307 c92c00             	cmp #','
   936  930a f036               	beq @fld
   937                          @rl:
   938  930c a30d               	lda 13,s
   939  930e 850c               	sta d3
   940  9310 a30f               	lda 15,s
   941  9312 850e               	sta d3+2
   942  9314 20fc8e             	jsr frdline			; (keeps A1, D7)
   943  9317 b0b7               	bcs fi_ie
   944  9319 a520               	lda a0
   945  931b 8301               	sta 1,s
   946  931d a522               	lda a0+2
   947  931f 8303               	sta 3,s
   948  9321 18a52065048520a5...	+ADD32 d1, a0
   949  932e a520               	lda a0
   950  9330 8305               	sta 5,s
   951  9332 a522               	lda a0+2
   952  9334 8307               	sta 7,s
   953  9336 a508               	lda d2
   954  9338 8309               	sta 9,s
   955  933a 20c093             	jsr fi_posa0
   956  933d 208d10             	jsr peeka0
   957  9340 f0ca               	beq @rl				; an empty line
   958                          @fld:
   959  9342 20c093             	jsr fi_posa0
   960  9345 20ca30             	jsr field			; -> A0, D1, A3 after it
   961  9348 a52c               	lda a3
   962  934a 8301               	sta 1,s
   963  934c a52e               	lda a3+2
   964  934e 8303               	sta 3,s
   965  9350 a51c               	lda d7
   966  9352 c90400             	cmp #K_STR
   967  9355 f00f               	beq @val
   968  9357 a504               	lda d1
   969  9359 0506               	ora d1+2
   970  935b d009               	bne @val
   971  935d 6400               	stz d0				; an empty field: 0
   972  935f 6402               	stz d0+2
   973  9361 201f80             	jsr setint
   974  9364 8005               	bra @set
   975                          @val:
   976  9366 207530             	jsr io_val
   977  9369 d04f               	bne @tm
   978                          @set:
   979  936b 206b3a             	jsr assign
   980  936e 208d0f             	jsr peek
   981  9371 c92c00             	cmp #','
   982  9374 d009               	bne @done
   983  9376 e634d002e636       	+INC32 a5
   984  937c 8267ff             	brl @var
   985                          @done:
   986  937f a301               	lda 1,s				; anything left on the line? the file goes back to it
   987  9381 0303               	ora 3,s
   988  9383 f02e               	beq @x
   989  9385 20c093             	jsr fi_posa0
   990  9388 208d10             	jsr peeka0
   991  938b f026               	beq @x
   992  938d 38                 	sec
   993  938e a305               	lda 5,s
   994  9390 e301               	sbc 1,s
   995  9392 8500               	sta d0
   996  9394 a307               	lda 7,s
   997  9396 e303               	sbc 3,s
   998  9398 8502               	sta d0+2
   999  939a 18                 	clc
  1000  939b a500               	lda d0
  1001  939d 6309               	adc 9,s
  1002  939f 8500               	sta d0
  1003  93a1 9002               	bcc +
  1004  93a3 e602               	inc d0+2
  1005  93a5 a30d               +	lda 13,s
  1006  93a7 850c               	sta d3
  1007  93a9 640e               	stz d3+2
  1008  93ab 20c78e             	jsr fback
  1009  93ae f003               	beq @x
  1010  93b0 4ca58b             	jmp ferr
  1011                          @x:
  1012  93b3 3b                 	tsc
  1013  93b4 18                 	clc
  1014  93b5 691000             	adc #16
  1015  93b8 1b                 	tcs
  1016  93b9 60                 	rts
  1017                          @tm:
  1018  93ba a903004c681c       	+ERROR E_TM
  1019                          
  1020                          ; A0 = st_finput's position in the line (3,s after this call's return address)
  1021                          fi_posa0:
  1022  93c0 a303               	lda 3,s
  1023  93c2 8520               	sta a0
  1024  93c4 a305               	lda 5,s
  1025  93c6 8522               	sta a0+2
  1026  93c8 60                 	rts
  1027                          
  1028                          ; LINE INPUT #n, var$: the next line, as it is
  1029                          st_flinput:
  1030  93c9 20ba92             	jsr fi_infile
  1031  93cc d40c               	pei (d3)
  1032  93ce 20d038             	jsr target
  1033  93d1 68                 	pla
  1034  93d2 850c               	sta d3
  1035  93d4 640e               	stz d3+2
  1036  93d6 a51c               	lda d7
  1037  93d8 c90400             	cmp #K_STR
  1038  93db d00e               	bne @tm
  1039  93dd 20fc8e             	jsr frdline			; (keeps A1, D7)
  1040  93e0 9003               	bcc +
  1041  93e2 4cd092             	jmp fi_ie
  1042                          +
  1043  93e5 20a530             	jsr io_vstr
  1044  93e8 4c6b3a             	jmp assign
  1045                          @tm:
  1046  93eb a903004c681c       	+ERROR E_TM
  1047                          
  1048                          ; ( [#]n ) -> D3 = the index of open file n, D2 = its mode
  1049                          fparen:
  1050  93f1 a928008500209e0f   	+EXPECT '('
  1051  93f9 20338c             	jsr fileno
  1052  93fc a929008500209e0f   	+EXPECT ')'
  1053  9404 60                 	rts
  1054                          
  1055                          fi_ferr:
  1056  9405 4ca58b             	jmp ferr
  1057                          
  1058                          ; EOF(n): -1 if file n is at its end (nothing more to read), else 0
  1059                          fn_eof:
  1060  9408 20f193             	jsr fparen
  1061  940b a9d100             	lda #$d1			; GET_EOF
  1062  940e 20628d             	jsr fcall2
  1063  9411 d0f2               	bne fi_ferr
  1064  9413 a5048510a5068512   	+MOV32 d1, d4
  1065  941b a9cf00             	lda #$cf			; GET_MARK
  1066  941e 20628d             	jsr fcall2
  1067  9421 d0e2               	bne fi_ferr
  1068  9423 a506c512d004a504...	+CMP32 d4, d1
  1069  942d b075               	bcs @yes
  1070  942f a9e807             	lda #D_FMODE			; one byte left after a line that ended with a CR: the
  1071  9432 20e88b             	jsr fi_at			; end, if it's the LF of a CR LF
  1072  9435 298000             	and #$80
  1073  9438 f065               	beq @no
  1074  943a a5048514a5068516   	+MOV32 d1, d5
  1075  9442 e604d002e606       	+INC32 d1
  1076  9448 a506c512d004a504...	+CMP32 d4, d1
  1077  9452 d04b               	bne @no
  1078  9454 a90400             	lda #4				; READ it (into FBYTE)
  1079  9457 20f98b             	jsr fi_pref
  1080  945a 8f000f00           	sta+3 FT
  1081  945e a9e00f             	lda #FBYTE & $ffff
  1082  9461 8f020f00           	sta+3 FT+2
  1083  9465 a90000             	lda #FBYTE >> 16
  1084  9468 8f040f00           	sta+3 FT+4
  1085  946c a90100             	lda #1
  1086  946f 8f050f00           	sta+3 FT+5
  1087  9473 a9ca00             	lda #$ca
  1088  9476 205c8b             	jsr mli
  1089  9479 d08a               	bne fi_ferr
  1090  947b afe00f00           	lda+3 FBYTE
  1091  947f 29ff00             	and #$00ff
  1092  9482 c90a00             	cmp #10
  1093  9485 d005               	bne @back
  1094  9487 20f08e             	jsr fi_nocr
  1095  948a 8018               	bra @yes
  1096                          @back:
  1097  948c a5148504a5168506   	+MOV32 d5, d1			; not a LF: back to it
  1098  9494 a9ce00             	lda #$ce
  1099  9497 20628d             	jsr fcall2
  1100  949a f003               	beq +
  1101  949c 4ca58b             	jmp ferr
  1102                          +
  1103                          @no:
  1104  949f a90000             	lda #0
  1105  94a2 8003               	bra @set
  1106                          @yes:
  1107  94a4 a9ffff             	lda #$ffff
  1108                          @set:
  1109  94a7 8500               	sta d0
  1110  94a9 8502               	sta d0+2
  1111  94ab 8504               	sta d1
  1112  94ad 8506               	sta d1+2
  1113  94af 4c1f80             	jmp setint
  1114                          
  1115                          ; LOF(n): the length of file n in bytes
  1116                          fn_lof:
  1117  94b2 20f193             	jsr fparen
  1118  94b5 a9d100             	lda #$d1			; GET_EOF
  1119  94b8 20628d             	jsr fcall2
  1120  94bb f003               	beq +
  1121  94bd 4ca58b             	jmp ferr
  1122  94c0 6400               +	stz d0
  1123  94c2 6402               	stz d0+2
  1124  94c4 4c1f80             	jmp setint
  1125                          
  1126                          ; MLI call D4 with a path from A5 and a 1 parameter table: +1 the path (KILL, PREFIX)
  1127                          pathop:
  1128  94c7 3b                 	tsc				; 66 bytes: the path
  1129  94c8 38                 	sec
  1130  94c9 e94200             	sbc #66
  1131  94cc 1b                 	tcs
  1132  94cd 20d090             	jsr fi_sa1
  1133  94d0 d410               	pei (d4)
  1134  94d2 20038d             	jsr getpath
  1135  94d5 68                 	pla
  1136  94d6 8510               	sta d4
  1137  94d8 202f95             	jsr fi_call1x
  1138                          	; fall into fi_drop
  1139                          
  1140                          ; a statement's end: drop the 66 bytes it took on the stack (reached with a branch)
  1141                          fi_drop:
  1142  94db 3b                 	tsc
  1143  94dc 18                 	clc
  1144  94dd 694200             	adc #66
  1145  94e0 1b                 	tcs
  1146  94e1 60                 	rts
  1147                          
  1148                          ; KILL path$: delete a file (or an empty directory)
  1149                          st_kill:
  1150  94e2 a9c100             	lda #$c1			; DESTROY
  1151  94e5 8510               	sta d4
  1152  94e7 80de               	bra pathop
  1153                          
  1154                          ; PREFIX [path$]: set the prefix (a full path, or partial: from the prefix). Alone: print it
  1155                          st_prefix:
  1156  94e9 20548d             	jsr stmtend
  1157  94ec f007               	beq @show
  1158  94ee a9c600             	lda #$c6			; SET_PREFIX
  1159  94f1 8510               	sta d4
  1160  94f3 80d2               	bra pathop
  1161                          @show:
  1162  94f5 3b                 	tsc				; 66 bytes: the prefix
  1163  94f6 38                 	sec
  1164  94f7 e94200             	sbc #66
  1165  94fa 1b                 	tcs
  1166  94fb 20d090             	jsr fi_sa1
  1167  94fe a90000             	lda #0
  1168  9501 e220               	+A8
  1169  9503 8724               	sta [a1]
  1170  9505 c220               	+A16
  1171  9507 a9c700             	lda #$c7			; GET_PREFIX
  1172  950a 8510               	sta d4
  1173  950c 202f95             	jsr fi_call1x
  1174  950f a724               	lda [a1]
  1175  9511 29ff00             	and #$00ff
  1176  9514 8504               	sta d1
  1177  9516 6406               	stz d1+2
  1178  9518 a5248520a5268522   	+MOV32 a1, a0
  1179  9520 e620d002e622       	+INC32 a0
  1180  9526 206a0e             	jsr putn
  1181  9529 20d30d             	jsr crlf
  1182  952c 4cdb94             	jmp fi_drop
  1183                          
  1184                          ; the 1 parameter table with A1, MLI call D4 (errors: ferr)
  1185                          fi_call1x:
  1186  952f a90100             	lda #1
  1187  9532 8f000f00           	sta+3 FT
  1188  9536 a20100             	ldx #1
  1189  9539 20988b             	jsr put24
  1190  953c a510               	lda d4
  1191  953e 205c8b             	jsr mli
  1192  9541 f003               	beq +
  1193  9543 4ca58b             	jmp ferr
  1194  9546 60                 +	rts
  1195                          
  1196                          ; NAME old$ AS new$: rename a file or directory (in the same directory)
  1197                          st_name:
  1198  9547 3b                 	tsc				; 132 bytes: the old path, the new one (+66)
  1199  9548 38                 	sec
  1200  9549 e98400             	sbc #132
  1201  954c 1b                 	tcs
  1202  954d 20d090             	jsr fi_sa1
  1203  9550 20038d             	jsr getpath
  1204  9553 a2f28c             	ldx #w_as
  1205  9556 20a88c             	jsr isword
  1206  9559 f003               	beq +
  1207  955b 4cd990             	jmp fi_sn
  1208                          +
  1209  955e 20d090             	jsr fi_sa1
  1210  9561 a524               	lda a1
  1211  9563 18                 	clc
  1212  9564 694200             	adc #66
  1213  9567 8524               	sta a1
  1214  9569 20038d             	jsr getpath
  1215  956c a90200             	lda #2
  1216  956f 8f000f00           	sta+3 FT
  1217  9573 a20400             	ldx #4
  1218  9576 20988b             	jsr put24			; +4 the new path
  1219  9579 20d090             	jsr fi_sa1
  1220  957c a20100             	ldx #1
  1221  957f 20988b             	jsr put24			; +1 the old one
  1222  9582 a9c200             	lda #$c2			; RENAME
  1223  9585 205c8b             	jsr mli
  1224  9588 f003               	beq +
  1225  958a 4ca58b             	jmp ferr
  1226  958d 3b                 +	tsc
  1227  958e 18                 	clc
  1228  958f 698400             	adc #132
  1229  9592 1b                 	tcs
  1230  9593 60                 	rts
  1231                          
  1232                          ; MKDIR path$: make a directory
  1233                          st_mkdir:
  1234  9594 3b                 	tsc				; 66 bytes: the path
  1235  9595 38                 	sec
  1236  9596 e94200             	sbc #66
  1237  9599 1b                 	tcs
  1238  959a 20d090             	jsr fi_sa1
  1239  959d 20038d             	jsr getpath
  1240  95a0 a90f00             	lda #$0f			; DIR
  1241  95a3 8504               	sta d1
  1242  95a5 a90d00             	lda #$0d
  1243  95a8 8508               	sta d2
  1244  95aa 208f8d             	jsr create
  1245  95ad d003               	bne +
  1246  95af 4cdb94             	jmp fi_drop
  1247  95b2 4ca58b             +	jmp ferr
  1248                          
  1249                          ; RMDIR path$: delete an empty directory (Path not found if it isn't a directory)
  1250                          st_rmdir:
  1251  95b5 3b                 	tsc				; 66 bytes: the path
  1252  95b6 38                 	sec
  1253  95b7 e94200             	sbc #66
  1254  95ba 1b                 	tcs
  1255  95bb 20d090             	jsr fi_sa1
  1256  95be 20038d             	jsr getpath
  1257  95c1 a90a00             	lda #$0a
  1258  95c4 8f000f00           	sta+3 FT
  1259  95c8 a20100             	ldx #1
  1260  95cb 20988b             	jsr put24
  1261  95ce a9c400             	lda #$c4			; GET_FILE_INFO
  1262  95d1 205c8b             	jsr mli
  1263  95d4 f003               	beq +
  1264  95d6 4ca58b             	jmp ferr
  1265  95d9 af080f00           +	lda+3 FT+8			; the storage type
  1266  95dd 29ff00             	and #$00ff
  1267  95e0 c90d00             	cmp #$0d
  1268  95e3 d00b               	bne @pn
  1269  95e5 a9c100             	lda #$c1			; DESTROY
  1270  95e8 8510               	sta d4
  1271  95ea 202f95             	jsr fi_call1x
  1272  95ed 4cdb94             	jmp fi_drop
  1273                          @pn:
  1274  95f0 a92c004c681c       	+ERROR E_PN
  1275                          
  1276                          ; CATALOG [path$]: as the filer's C command (the prefix's directory if no path)
  1277                          st_catalog:
  1278  95f6 3b                 	tsc				; 66 bytes: the path
  1279  95f7 38                 	sec
  1280  95f8 e94200             	sbc #66
  1281  95fb 1b                 	tcs
  1282  95fc 6424               	stz a1
  1283  95fe 6426               	stz a1+2
  1284  9600 20548d             	jsr stmtend
  1285  9603 f006               	beq @p
  1286  9605 20d090             	jsr fi_sa1
  1287  9608 20038d             	jsr getpath
  1288                          @p:
  1289  960b 20e60d             	jsr col0
  1290  960e a524               	lda a1
  1291  9610 a626               	ldx a1+2
  1292  9612 22201000           	jsl MLI_CATALOG
  1293  9616 29ff00             	and #$00ff
  1294  9619 8500               	sta d0
  1295  961b 6402               	stz d0+2
  1296  961d d003               	bne +
  1297  961f 4cdb94             	jmp fi_drop
  1298  9622 4ca58b             +	jmp ferr
  1299                          
  1300                          ; FILER: the ROM filer's command line; back here when it quits
  1301                          st_filer:
  1302  9625 20e60d             	jsr col0
  1303  9628 22181000           	jsl MLI_FILER
  1304  962c 60                 	rts
  1305                          
  1306                          ; ---------------------------------------------------------------- SAVE, LOAD
  1307                          
  1308                          ; SAVE path$: the program, packed as PACK makes it, as a BAS file ($FC). A file that's
  1309                          ; already there with that name is replaced, safely: the program goes into a new file
  1310                          ; SAVETEMP in the same directory first, and only when that's written and closed is the
  1311                          ; old file deleted and SAVETEMP renamed to the name. If anything goes wrong before that,
  1312                          ; SAVETEMP is deleted and the old file is left as it was. A directory (or volume) of that
  1313                          ; name is File already exists
  1314                          st_save:
  1315  962d 3b                 	tsc				; 132 bytes: SAVETEMP's path, then the path
  1316  962e 38                 	sec
  1317  962f e98400             	sbc #132
  1318  9632 1b                 	tcs
  1319  9633 20d090             	jsr fi_sa1
  1320  9636 20e797             	jsr sv_a1p
  1321  9639 20038d             	jsr getpath
  1322  963c 20d090             	jsr fi_sa1			; a final / is allowed
  1323  963f 20e797             	jsr sv_a1p
  1324  9642 a724               	lda [a1]
  1325  9644 29ff00             	and #$00ff
  1326  9647 c90200             	cmp #2
  1327  964a 9014               	bcc +
  1328  964c a8                 	tay
  1329  964d b724               	lda [a1],y
  1330  964f 29ff00             	and #$00ff
  1331  9652 c92f00             	cmp #'/'
  1332  9655 d009               	bne +
  1333  9657 e220               	+A8
  1334  9659 a724               	lda [a1]
  1335  965b 3a                 	dec
  1336  965c 8724               	sta [a1]
  1337  965e c220               	+A16
  1338  9660 20036b             +	jsr pklen			; D3 = the lines' length, D4 the pack's
  1339  9663 20f698             	jsr lsroom
  1340  9666 a01c00b7388524c8...	+LDD32 D_STRTOP,a1		; the pack goes in the free memory
  1341  9673 20446b             	jsr packto
  1342  9676 a90a00             	lda #$0a			; GET_FILE_INFO: not a directory
  1343  9679 8f000f00           	sta+3 FT
  1344  967d 20d090             	jsr fi_sa1
  1345  9680 20e797             	jsr sv_a1p
  1346  9683 a20100             	ldx #1
  1347  9686 20988b             	jsr put24
  1348  9689 a9c400             	lda #$c4
  1349  968c 205c8b             	jsr mli
  1350  968f f008               	beq @gi
  1351  9691 c94600             	cmp #$46			; (not there is fine)
  1352  9694 f01e               	beq @tp
  1353  9696 4ca58b             	jmp ferr
  1354                          @gi:
  1355  9699 af080f00           	lda+3 FT+8
  1356  969d 29ff00             	and #$00ff
  1357  96a0 c90d00             	cmp #$0d
  1358  96a3 f005               	beq @fe
  1359  96a5 c90f00             	cmp #$0f
  1360  96a8 d00a               	bne @tp
  1361                          @fe:
  1362  96aa a94700             	lda #$47			; a directory: File already exists
  1363  96ad 8500               	sta d0
  1364  96af 6402               	stz d0+2
  1365  96b1 4ca58b             	jmp ferr
  1366                          @tp:
  1367  96b4 20d090             	jsr fi_sa1			; SAVETEMP's path: the path's directory (up to its
  1368  96b7 a524               	lda a1				; last /), then the name
  1369  96b9 18                 	clc
  1370  96ba 694200             	adc #66
  1371  96bd 8520               	sta a0
  1372  96bf 6422               	stz a0+2
  1373  96c1 a720               	lda [a0]
  1374  96c3 29ff00             	and #$00ff
  1375  96c6 a8                 	tay
  1376                          @ld:
  1377  96c7 c00000             	cpy #0
  1378  96ca f00d               	beq @ld2
  1379  96cc b720               	lda [a0],y
  1380  96ce 29ff00             	and #$00ff
  1381  96d1 c92f00             	cmp #'/'
  1382  96d4 f003               	beq @ld2
  1383  96d6 88                 	dey
  1384  96d7 80ee               	bra @ld
  1385                          @ld2:
  1386  96d9 8404               	sty d1
  1387  96db 98                 	tya
  1388  96dc 18                 	clc
  1389  96dd 690800             	adc #8
  1390  96e0 c94100             	cmp #65
  1391  96e3 900a               	bcc +
  1392  96e5 a94000             	lda #$40			; too long: Bad file name
  1393  96e8 8500               	sta d0
  1394  96ea 6402               	stz d0+2
  1395  96ec 4ca58b             	jmp ferr
  1396  96ef 8508               +	sta d2
  1397  96f1 a00000             	ldy #0
  1398                          @c0:
  1399  96f4 c404               	cpy d1
  1400  96f6 f00b               	beq @c1
  1401  96f8 c8                 	iny
  1402  96f9 e220               	+A8
  1403  96fb b720               	lda [a0],y
  1404  96fd 9724               	sta [a1],y
  1405  96ff c220               	+A16
  1406  9701 80f1               	bra @c0
  1407                          @c1:
  1408  9703 a20000             	ldx #0
  1409                          @c2:
  1410  9706 e00800             	cpx #8
  1411  9709 f00d               	beq @c3
  1412  970b c8                 	iny
  1413  970c e220               	+A8
  1414  970e bdf097             	lda savetemp,x
  1415  9711 9724               	sta [a1],y
  1416  9713 c220               	+A16
  1417  9715 e8                 	inx
  1418  9716 80ee               	bra @c2
  1419                          @c3:
  1420  9718 e220               	+A8
  1421  971a a508               	lda d2
  1422  971c 8724               	sta [a1]
  1423  971e c220               	+A16
  1424  9720 a90100             	lda #1				; DESTROY one left behind (not there is fine)
  1425  9723 8f000f00           	sta+3 FT
  1426  9727 a20100             	ldx #1
  1427  972a 20988b             	jsr put24
  1428  972d a9c100             	lda #$c1
  1429  9730 205c8b             	jsr mli
  1430  9733 f008               	beq +
  1431  9735 c94600             	cmp #$46
  1432  9738 f003               	beq +
  1433  973a 4ca58b             	jmp ferr
  1434  973d 20d090             +	jsr fi_sa1
  1435  9740 a9fc008504a90000...	+LDI32 $fc,d1			; BAS
  1436  974a a901008508a90000...	+LDI32 1,d2
  1437  9754 208f8d             	jsr create
  1438  9757 f003               	beq +
  1439  9759 4ca58b             	jmp ferr
  1440  975c 20d090             +	jsr fi_sa1
  1441  975f 203099             	jsr lsopen
  1442  9762 d060               	bne @fail
  1443  9764 a01c00b7388528c8...	+LDD32 D_STRTOP,a2
  1444  9771 a9cb01             	lda #$1cb			; WRITE (and CLOSE), errors back here
  1445  9774 206499             	jsr lsxfer
  1446  9777 d04b               	bne @fail
  1447  9779 a90100             	lda #1				; DESTROY the old file (not there is fine)
  1448  977c 8f000f00           	sta+3 FT
  1449  9780 20d090             	jsr fi_sa1
  1450  9783 20e797             	jsr sv_a1p
  1451  9786 a20100             	ldx #1
  1452  9789 20988b             	jsr put24
  1453  978c a9c100             	lda #$c1
  1454  978f 205c8b             	jsr mli
  1455  9792 f005               	beq +
  1456  9794 c94600             	cmp #$46
  1457  9797 d02b               	bne @fail
  1458  9799 a90200             +	lda #2				; RENAME SAVETEMP to the name (if that fails, the
  1459  979c 8f000f00           	sta+3 FT			; program is in SAVETEMP)
  1460  97a0 20d090             	jsr fi_sa1
  1461  97a3 a20100             	ldx #1
  1462  97a6 20988b             	jsr put24
  1463  97a9 20e797             	jsr sv_a1p
  1464  97ac a20400             	ldx #4
  1465  97af 20988b             	jsr put24
  1466  97b2 a9c200             	lda #$c2
  1467  97b5 205c8b             	jsr mli
  1468  97b8 f003               	beq +
  1469  97ba 4ca58b             	jmp ferr
  1470  97bd 3b                 +	tsc
  1471  97be 18                 	clc
  1472  97bf 698400             	adc #132
  1473  97c2 1b                 	tcs
  1474  97c3 60                 	rts
  1475                          @fail:
  1476  97c4 20d090             	jsr fi_sa1			; DESTROY SAVETEMP, then the error
  1477  97c7 d402d400           	+PUSH32 d0
  1478  97cb a90100             	lda #1
  1479  97ce 8f000f00           	sta+3 FT
  1480  97d2 a20100             	ldx #1
  1481  97d5 20988b             	jsr put24
  1482  97d8 a9c100             	lda #$c1
  1483  97db 205c8b             	jsr mli
  1484  97de 688500688502       	+POP32 d0
  1485  97e4 4ca58b             	jmp ferr
  1486                          
  1487                          ; A1 += 66: from SAVETEMP's path to the path (st_save's stack frame)
  1488                          sv_a1p:
  1489  97e7 a524               	lda a1
  1490  97e9 18                 	clc
  1491  97ea 694200             	adc #66
  1492  97ed 8524               	sta a1
  1493  97ef 60                 	rts
  1494                          savetemp:
  1495  97f0 5341564554454d50   	!tx "SAVETEMP"
  1496                          
  1497                          ; LOAD path$: replace the program with a BAS file SAVE made (as UNPACK: the variables are
  1498                          ; cleared and the files closed; a running program stops). A file of another type is a Bad
  1499                          ; file mode
  1500                          st_load:
  1501  97f8 3b                 	tsc				; 66 bytes: the path
  1502  97f9 38                 	sec
  1503  97fa e94200             	sbc #66
  1504  97fd 1b                 	tcs
  1505  97fe 20d090             	jsr fi_sa1
  1506  9801 20038d             	jsr getpath
  1507  9804 a90a00             	lda #$0a			; GET_FILE_INFO: is it a BAS file?
  1508  9807 8f000f00           	sta+3 FT
  1509  980b a20100             	ldx #1
  1510  980e 20988b             	jsr put24
  1511  9811 a9c400             	lda #$c4
  1512  9814 205c8b             	jsr mli
  1513  9817 f003               	beq +
  1514  9819 4ca58b             	jmp ferr
  1515  981c af050f00           +	lda+3 FT+5
  1516  9820 29ff00             	and #$00ff
  1517  9823 c9fc00             	cmp #$fc
  1518  9826 f006               	beq +
  1519  9828 a922004c681c       	+ERROR E_BM
  1520  982e 20d090             +	jsr fi_sa1
  1521  9831 203099             	jsr lsopen
  1522  9834 f003               	beq +
  1523  9836 4ca58b             	jmp ferr
  1524  9839 a90200             +	lda #2				; GET_EOF: its length -> D4
  1525  983c 8f000f00           	sta+3 FT
  1526  9840 a514               	lda d5
  1527  9842 e220               	+A8
  1528  9844 8f010f00           	sta+3 FT+1
  1529  9848 c220               	+A16
  1530  984a a9d100             	lda #$d1
  1531  984d 205c8b             	jsr mli
  1532  9850 f003               	beq +
  1533  9852 828800             	brl @ce
  1534  9855 af020f00           +	lda+3 FT+2
  1535  9859 8510               	sta d4
  1536  985b af040f00           	lda+3 FT+4
  1537  985f 29ff00             	and #$00ff
  1538  9862 8512               	sta d4+2
  1539  9864 a02000b7388540c8...	+LDD32 D_TMPPTR,t0		; room for it in the free memory?
  1540  9871 a01c00b7388544c8...	+LDD32 D_STRTOP,t1
  1541  987e 38a540e5448540a5...	+SUB32 t1,t0
  1542  988b a542c512d004a540...	+CMP32 d4,t0
  1543  9895 9056               	bcc @om
  1544  9897 a01c00b7388528c8...	+LDD32 D_STRTOP,a2
  1545  98a4 a9ca00             	lda #$ca			; READ
  1546  98a7 206499             	jsr lsxfer
  1547  98aa f003               	beq +
  1548  98ac 4ca58b             	jmp ferr
  1549  98af a01c00b7388528c8...+	+LDD32 D_STRTOP,a2
  1550  98bc a528851ca52a851e   	+MOV32 a2,d7
  1551  98c4 18a51c6510851ca5...	+ADD32 d4,d7			; (the pack can't go past what was read)
  1552  98d1 3b                 	tsc
  1553  98d2 18                 	clc
  1554  98d3 694200             	adc #66
  1555  98d6 1b                 	tcs
  1556  98d7 20eb6b             	jsr unpackfrom
  1557  98da 4c3704             	jmp ready
  1558                          @ce:
  1559  98dd d402d400           	+PUSH32 d0			; an error with the file open: close it first
  1560  98e1 20089a             	jsr lsclose
  1561  98e4 688500688502       	+POP32 d0
  1562  98ea 4ca58b             	jmp ferr
  1563                          @om:
  1564  98ed 20089a             	jsr lsclose
  1565  98f0 a901004c681c       	+ERROR E_OM
  1566                          
  1567                          ; is there room for D4.L bytes in the free memory (from D_STRTOP up to the temporary
  1568                          ; strings)? Out of memory if not
  1569                          lsroom:
  1570  98f6 a02000b7388540c8...	+LDD32 D_TMPPTR,t0
  1571  9903 a01c00b7388544c8...	+LDD32 D_STRTOP,t1
  1572  9910 38a540e5448540a5...	+SUB32 t1,t0
  1573  991d a542c512d004a540...	+CMP32 d4,t0
  1574  9927 b006               	bcs +
  1575  9929 a901004c681c       	+ERROR E_OM
  1576  992f 60                 +	rts
  1577                          
  1578                          ; OPEN the counted path at A1 with the LOAD/SAVE I/O buffer -> D5 = the ref_num, D0 = the
  1579                          ; error (Z set if none)
  1580                          lsopen:
  1581  9930 a90300             	lda #3
  1582  9933 8f000f00           	sta+3 FT
  1583  9937 a20100             	ldx #1
  1584  993a 20988b             	jsr put24
  1585  993d a900a48524a91700...	+LDI32 MLI_LSBUF,a1
  1586  9947 a20400             	ldx #4
  1587  994a 20988b             	jsr put24
  1588  994d a9c800             	lda #$c8
  1589  9950 205c8b             	jsr mli
  1590  9953 d00e               	bne +
  1591  9955 af070f00           	lda+3 FT+7
  1592  9959 29ff00             	and #$00ff
  1593  995c 8514               	sta d5
  1594  995e 6416               	stz d5+2
  1595  9960 a90000             	lda #0
  1596  9963 60                 +	rts
  1597                          
  1598                          ; READ (A = $CA) or WRITE ($CB) D4.L bytes at A2 with ref_num D5, 32K at a time, then CLOSE
  1599                          ; -> D0 = the CLOSE's error, Z set if none. Another ProDOS error (or a READ that comes up
  1600                          ; short) closes the file and is a BASIC error, or with bit 8 of A set, comes back in D0 (Z
  1601                          ; clear). Keeps D4/D5/A2
  1602                          lsxfer:
  1603  9964 8518               	sta d6
  1604  9966 d412d410           	+PUSH32 d4
  1605  996a a528852ca52a852e   	+MOV32 a2,a3
  1606                          @l:
  1607  9972 a5100512           	+TST32 d4
  1608  9976 d003               	bne +
  1609  9978 828700             	brl @c
  1610  997b a512               +	lda d4+2
  1611  997d d007               	bne @big
  1612  997f a510               	lda d4
  1613  9981 c90080             	cmp #$8000
  1614  9984 9003               	bcc @n
  1615                          @big:
  1616  9986 a90080             	lda #$8000
  1617                          @n:
  1618  9989 8508               	sta d2				; this piece
  1619  998b a90400             	lda #4
  1620  998e 8f000f00           	sta+3 FT
  1621  9992 a514               	lda d5
  1622  9994 e220               	+A8
  1623  9996 8f010f00           	sta+3 FT+1
  1624  999a c220               	+A16
  1625  999c a52c8524a52e8526   	+MOV32 a3,a1
  1626  99a4 a20200             	ldx #2
  1627  99a7 20988b             	jsr put24
  1628  99aa a508               	lda d2
  1629  99ac 8f050f00           	sta+3 FT+5
  1630  99b0 a518               	lda d6
  1631  99b2 205c8b             	jsr mli
  1632  99b5 d02b               	bne @e
  1633  99b7 af070f00           	lda+3 FT+7
  1634  99bb f01e               	beq @eof
  1635  99bd 8508               	sta d2
  1636  99bf 18                 	clc
  1637  99c0 652c               	adc a3
  1638  99c2 852c               	sta a3
  1639  99c4 a52e               	lda a3+2
  1640  99c6 690000             	adc #0
  1641  99c9 852e               	sta a3+2
  1642  99cb 38                 	sec
  1643  99cc a510               	lda d4
  1644  99ce e508               	sbc d2
  1645  99d0 8510               	sta d4
  1646  99d2 a512               	lda d4+2
  1647  99d4 e90000             	sbc #0
  1648  99d7 8512               	sta d4+2
  1649  99d9 8097               	bra @l
  1650                          @eof:
  1651  99db a94c00             	lda #$4c			; (shorter than it said)
  1652  99de 8500               	sta d0
  1653  99e0 6402               	stz d0+2
  1654                          @e:
  1655  99e2 d402d400           	+PUSH32 d0
  1656  99e6 20089a             	jsr lsclose
  1657  99e9 688500688502       	+POP32 d0
  1658  99ef a518               	lda d6
  1659  99f1 290001             	and #$0100
  1660  99f4 d003               	bne +
  1661  99f6 4ca58b             	jmp ferr
  1662  99f9 688510688512       +	+POP32 d4
  1663  99ff a500               	lda d0
  1664  9a01 60                 	rts
  1665                          @c:
  1666  9a02 688510688512       	+POP32 d4
  1667                          	; fall into lsclose
  1668                          
  1669                          ; CLOSE ref_num D5 -> D0 = the error, Z set if none
  1670                          lsclose:
  1671  9a08 a90100             	lda #1
  1672  9a0b 8f000f00           	sta+3 FT
  1673  9a0f a514               	lda d5
  1674  9a11 e220               	+A8
  1675  9a13 8f010f00           	sta+3 FT+1
  1676  9a17 c220               	+A16
  1677  9a19 a9cc00             	lda #$cc
  1678  9a1c 4c5c8b             	jmp mli

; ******** Source: b816.a
    34                          	; files

; ******** Source: b816hlp.a
     1                          ; IML BASIC 65816: module hlp (see docs/basic816.md)
     2                          	!al
     3                          	!rl
     4                          
     5                          ; ---------------------------------------------------------------- HELP
     6                          
     7                          ; HELP              the manual (BASIC_README, built in), a screen at a time
     8                          ; HELP keyword      a few lines about a keyword (HELP KEYWORDS lists them)
     9                          ; HELP VARIABLES    types and limits; HELP OPERATORS
    10                          st_help:
    11  9a1f 202742             	jsr textback			; (in a graphics mode the text wouldn't show)
    12  9a22 20de9c             	jsr pgstart
    13  9a25 208d0f             	jsr peek
    14  9a28 f00f               	beq @manual
    15  9a2a a500               	lda d0
    16  9a2c 29ff00             	and #$00ff
    17  9a2f c93a00             	cmp #':'
    18  9a32 f005               	beq @manual
    19  9a34 c9a200             	cmp #TK_ELSE
    20  9a37 d00d               	bne @topic
    21                          @manual:
    22  9a39 a904548520a91c00...	+LDI32 manual, a0
    23  9a43 4ce79c             	jmp pager
    24                          @topic:
    25                          	; the topic: a keyword (a token) or a word
    26  9a46 18a5386980018524...	+LEAD D_WORD, a1
    27  9a55 a500               	lda d0
    28  9a57 29ff00             	and #$00ff
    29  9a5a c98000             	cmp #$80
    30  9a5d 9032               	bcc @word
    31  9a5f e634d002e636       	+INC32 a5
    32  9a65 c9ff00             	cmp #TK_EXT
    33  9a68 d012               	bne @tk
    34  9a6a a73429ff00         	+GETC a5
    35  9a6f 8500               	sta d0
    36  9a71 e634d002e636       	+INC32 a5
    37  9a77 20be9c             	jsr kwname2
    38  9a7a 8003               	bra @cp
    39                          @tk:
    40  9a7c 20b39c             	jsr kwname
    41                          @cp:
    42  9a7f a00000             	ldy #0
    43  9a82 e220               	+A8
    44                          @cpl:
    45  9a84 b720               	lda [a0],y
    46  9a86 9724               	sta [a1],y
    47  9a88 f003               	beq @cpe
    48  9a8a c8                 	iny
    49  9a8b 80f7               	bra @cpl
    50                          @cpe:
    51  9a8d c220               	+A16
    52  9a8f 8062               	bra @find
    53                          @word:
    54  9a91 a73429ff00         	+GETC a5
    55  9a96 8500               	sta d0
    56  9a98 c92400             	cmp #'$'
    57  9a9b f014               	beq @wc
    58  9a9d c92500             	cmp #'%'
    59  9aa0 f00f               	beq @wc
    60  9aa2 c92600             	cmp #'&'
    61  9aa5 f00a               	beq @wc
    62  9aa7 20ed0f             	jsr islabel
    63  9aaa b03f               	bcs @we
    64  9aac a500               	lda d0
    65  9aae 29ff00             	and #$00ff
    66                          @wc:
    67  9ab1 c96100             	cmp #'a'
    68  9ab4 9008               	bcc @wu
    69  9ab6 c97b00             	cmp #'z'+1
    70  9ab9 b003               	bcs @wu
    71  9abb e91f00             	sbc #$20-1			; (carry clear)
    72                          @wu:
    73  9abe e220               	+A8
    74  9ac0 8724               	sta [a1]
    75  9ac2 c220               	+A16
    76  9ac4 e624d002e626       	+INC32 a1
    77  9aca e634d002e636       	+INC32 a5
    78  9ad0 18a53869a8018520...	+LEAD D_WORD+40, a0
    79  9adf a526c522d004a524...	+CMP32 a0, a1
    80  9ae9 90a6               	bcc @word
    81                          @we:
    82  9aeb e220               	+A8
    83  9aed a900               	lda #0
    84  9aef 8724               	sta [a1]
    85  9af1 c220               	+A16
    86                          @find:
    87  9af3 a5348520a5368522   	+MOV32 a5, a0			; whatever else is on the statement (HELP FNX: FN)
    88  9afb 20fe0f             	jsr skipstmt
    89  9afe a5208534a5228536   	+MOV32 a0, a5
    90  9b06 18a5386980018520...	+LEAD D_WORD, a0
    91  9b15 a72029ff00         	+GETC a0
    92  9b1a f068               	beq @none
    93  9b1c a9789c8524a91d00...	+LEAC hp_kws, a1
    94  9b26 20a09c             	jsr strsame
    95  9b29 d003               	bne +
    96  9b2b 82b300             	brl @list
    97                          +
    98                          	; the help table: names, an empty name, the text
    99  9b2e a9161a8528a91c00...	+LDI32 helptab, a2
   100                          @l:
   101  9b38 20819c             	jsr hp_a2b
   102  9b3b f047               	beq @none			; the end of the table
   103  9b3d 640c               	stz d3				; matched
   104                          @n:
   105  9b3f 20819c             	jsr hp_a2b
   106  9b42 f026               	beq @ne
   107  9b44 18a5386980018520...	+LEAD D_WORD, a0
   108  9b53 a5288524a52a8526   	+MOV32 a2, a1
   109  9b5b 20a09c             	jsr strsame
   110  9b5e d005               	bne @ns
   111  9b60 a90100             	lda #1
   112  9b63 850c               	sta d3
   113                          @ns:
   114  9b65 20879c             	jsr hp_skip
   115  9b68 80d5               	bra @n
   116                          @ne:
   117  9b6a e628d002e62a       	+INC32 a2			; the text
   118  9b70 a50c               	lda d3
   119  9b72 d005               	bne @show
   120  9b74 20879c             	jsr hp_skip
   121  9b77 80bf               	bra @l
   122                          @show:
   123  9b79 a5288520a52a8522   	+MOV32 a2, a0
   124  9b81 4ce79c             	jmp pager
   125                          @none:
   126  9b84 20f00d             	jsr pstr
   127  9b87 4e6f2068656c7020...	!tx "No help for ",0
   128  9b94 18a5386980018520...	+LEAD D_WORD, a0
   129  9ba3 201f0e             	jsr puts
   130  9ba6 20f00d             	jsr pstr
   131  9ba9 2e2048454c50204b...	!tx ". HELP KEYWORDS lists what there is, HELP the manual.",13,0
   132  9be0 60                 	rts
   133                          @list:
   134                          	; HELP KEYWORDS: every name in the help table, in columns
   135  9be1 20f00d             	jsr pstr
   136  9be4 48454c5020697320...	!tx "HELP is there for these (HELP name):",13,0
   137  9c0a a9161a8528a91c00...	+LDI32 helptab, a2
   138  9c14 6410               	stz d4				; column
   139  9c16 a24200             	ldx #66				; the last column a name can start in
   140  9c19 20959c             	jsr hp_vm9
   141  9c1c f003               	beq +
   142  9c1e a21a00             	ldx #26
   143  9c21 861c               +	stx d7
   144                          @ll:
   145  9c23 20819c             	jsr hp_a2b
   146  9c26 f04d               	beq @le
   147                          @ln:
   148  9c28 20819c             	jsr hp_a2b
   149  9c2b f03d               	beq @lt
   150  9c2d a5288520a52a8522   	+MOV32 a2, a0
   151  9c35 a51c               	lda d7				; a new row?
   152  9c37 c510               	cmp d4
   153  9c39 b005               	bcs @lp
   154  9c3b 20d30d             	jsr crlf
   155  9c3e 6410               	stz d4
   156                          @lp:
   157  9c40 201f0e             	jsr puts
   158                          @lsk:
   159  9c43 e610               	inc d4
   160  9c45 20819c             	jsr hp_a2b
   161  9c48 08                 	php
   162  9c49 e628d002e62a       	+INC32 a2
   163  9c4f 28                 	plp
   164  9c50 d0f1               	bne @lsk
   165                          @lpad:
   166  9c52 a510               	lda d4				; to the next 13 column stop
   167                          @lm:
   168  9c54 c90d00             	cmp #13
   169  9c57 9005               	bcc @lr
   170  9c59 e90d00             	sbc #13
   171  9c5c 80f6               	bra @lm
   172                          @lr:
   173  9c5e c90000             	cmp #0
   174  9c61 f0c5               	beq @ln
   175  9c63 20d80d             	jsr space
   176  9c66 e610               	inc d4
   177  9c68 80e8               	bra @lpad
   178                          @lt:
   179  9c6a e628d002e62a       	+INC32 a2			; skip the text
   180  9c70 20879c             	jsr hp_skip
   181  9c73 80ae               	bra @ll
   182                          @le:
   183  9c75 4cd30d             	jmp crlf
   184                          
   185                          hp_kws:
   186  9c78 4b4559574f524453...	!tx "KEYWORDS",0
   187                          
   188                          ; A = the byte at A2 (Z set if it's 0)
   189                          hp_a2b:
   190  9c81 a728               	lda [a2]
   191  9c83 29ff00             	and #$00ff
   192  9c86 60                 	rts
   193                          
   194                          ; move A2 past the zero that ends the string at A2
   195                          hp_skip:
   196  9c87 a728               	lda [a2]
   197  9c89 e628d002e62a       	+INC32 a2
   198  9c8f 29ff00             	and #$00ff
   199  9c92 d0f3               	bne hp_skip
   200  9c94 60                 	rts
   201                          
   202                          ; Z set if IO_VIDMODE is 9 (80 columns)
   203                          hp_vm9:
   204  9c95 e220               	+A8
   205  9c97 af20fc1b           	lda IO_VIDMODE
   206  9c9b c909               	cmp #9
   207  9c9d c220               	+A16
   208  9c9f 60                 	rts
   209                          
   210                          ; are the zero terminated strings at A0 and A1 the same? Z set if so. keeps A2
   211                          ; (A0 and A1 are kept too)
   212                          strsame:
   213  9ca0 a00000             	ldy #0
   214  9ca3 e220               	+A8
   215                          @l:
   216  9ca5 b720               	lda [a0],y
   217  9ca7 d724               	cmp [a1],y
   218  9ca9 d005               	bne @r
   219  9cab c8                 	iny
   220  9cac c900               	cmp #0
   221  9cae d0f5               	bne @l
   222                          @r:
   223  9cb0 c220               	+A16
   224  9cb2 60                 	rts
   225                          
   226                          ; the name of token D0 -> A0
   227                          kwname:
   228  9cb3 a500               	lda d0
   229  9cb5 297f00             	and #$7f
   230  9cb8 aa                 	tax
   231  9cb9 a06b14             	ldy #kwtab
   232  9cbc 800a               	bra hp_kwn
   233                          ; the name of two byte token D0 (the TX_ number) -> A0
   234                          kwname2:
   235  9cbe a500               	lda d0
   236  9cc0 291f00             	and #$1f
   237  9cc3 3a                 	dec
   238  9cc4 aa                 	tax
   239  9cc5 a07c13             	ldy #kwtab2
   240                          ; A0 = the address of string X (from 0) of the table at Y (in the code bank)
   241                          hp_kwn:
   242  9cc8 ca                 	dex
   243  9cc9 300b               	bmi @d
   244                          @s:
   245  9ccb b90000             	lda+2 0,y
   246  9cce c8                 	iny
   247  9ccf 29ff00             	and #$00ff
   248  9cd2 d0f7               	bne @s
   249  9cd4 80f2               	bra hp_kwn
   250                          @d:
   251  9cd6 8420               	sty a0
   252  9cd8 a91d00             	lda #CB >> 16
   253  9cdb 8522               	sta a0+2
   254  9cdd 60                 	rts
   255                          
   256                          ; the pager: start counting rows (D_PGROW) for a new piece of text
   257                          pgstart:
   258  9cde a90000             	lda #0
   259  9ce1 a064079738         	+STD D_PGROW
   260  9ce6 60                 	rts
   261                          
   262                          ; print the text at A0 (lines end with 10, the text with 0), word wrapped to the screen
   263                          ; width (a long line's next lines keep its indent), stopping every screenful for a key:
   264                          ; space goes on, anything else stops
   265                          pager:
   266  9ce7 a5208528a522852a   	+MOV32 a0, a2
   267  9cef a24f00             	ldx #79				; the width we fill (one less than the screen's)
   268  9cf2 20959c             	jsr hp_vm9
   269  9cf5 f003               	beq +
   270  9cf7 a22700             	ldx #39
   271  9cfa 8614               +	stx d5
   272                          @line:
   273  9cfc 20819c             	jsr hp_a2b
   274  9cff d001               	bne +
   275  9d01 60                 	rts
   276                          +
   277                          	; the indent
   278  9d02 6410               	stz d4
   279                          @in:
   280  9d04 20819c             	jsr hp_a2b
   281  9d07 c92000             	cmp #' '
   282  9d0a d00a               	bne @ie
   283  9d0c e628d002e62a       	+INC32 a2
   284  9d12 e610               	inc d4
   285  9d14 80ee               	bra @in
   286                          @ie:
   287  9d16 a514               	lda d5
   288  9d18 4a                 	lsr
   289  9d19 c510               	cmp d4				; at most half the width
   290  9d1b b002               	bcs @is
   291  9d1d 8510               	sta d4
   292                          @is:
   293  9d1f a510               	lda d4
   294  9d21 850c               	sta d3				; column
   295  9d23 20b99d             	jsr @indent
   296                          @w:
   297                          	; spaces before the next word
   298  9d26 6404               	stz d1
   299                          @sp:
   300  9d28 20819c             	jsr hp_a2b
   301  9d2b c92000             	cmp #' '
   302  9d2e d00a               	bne @wl
   303  9d30 e628d002e62a       	+INC32 a2
   304  9d36 e604               	inc d1
   305  9d38 80ee               	bra @sp
   306                          @wl:
   307                          	; the word's length
   308  9d3a a00000             	ldy #0
   309                          @wlc:
   310  9d3d b728               	lda [a2],y
   311  9d3f 29ff00             	and #$00ff
   312  9d42 f00d               	beq @wle
   313  9d44 c90a00             	cmp #10
   314  9d47 f008               	beq @wle
   315  9d49 c92000             	cmp #' '
   316  9d4c f003               	beq @wle
   317  9d4e c8                 	iny
   318  9d4f 80ec               	bra @wlc
   319                          @wle:
   320  9d51 8408               	sty d2
   321  9d53 98                 	tya
   322  9d54 f04c               	beq @eol			; the end of the line
   323  9d56 18                 	clc
   324  9d57 650c               	adc d3
   325  9d59 6504               	adc d1
   326  9d5b c514               	cmp d5
   327  9d5d f016               	beq @fit
   328  9d5f 9014               	bcc @fit
   329  9d61 a50c               	lda d3				; doesn't fit: on the next line (unless it's the first word)
   330  9d63 c510               	cmp d4
   331  9d65 f00e               	beq @fit
   332  9d67 20c99d             	jsr @nl
   333  9d6a 304c               	bmi @stop
   334  9d6c a510               	lda d4
   335  9d6e 850c               	sta d3
   336  9d70 20b99d             	jsr @indent
   337  9d73 6404               	stz d1
   338                          @fit:
   339  9d75 a50c               	lda d3
   340  9d77 18                 	clc
   341  9d78 6504               	adc d1
   342  9d7a 850c               	sta d3
   343                          @fs:
   344  9d7c a504               	lda d1
   345  9d7e f007               	beq @fw
   346  9d80 c604               	dec d1
   347  9d82 20d80d             	jsr space
   348  9d85 80f5               	bra @fs
   349                          @fw:
   350  9d87 a50c               	lda d3
   351  9d89 18                 	clc
   352  9d8a 6508               	adc d2
   353  9d8c 850c               	sta d3
   354                          @fc:
   355  9d8e 20819c             	jsr hp_a2b
   356  9d91 8500               	sta d0
   357  9d93 e628d002e62a       	+INC32 a2
   358  9d99 20360d             	jsr putc
   359  9d9c c608               	dec d2
   360  9d9e d0ee               	bne @fc
   361  9da0 8084               	bra @w
   362                          @eol:
   363  9da2 20819c             	jsr hp_a2b
   364  9da5 c90a00             	cmp #10
   365  9da8 d006               	bne @el
   366  9daa e628d002e62a       	+INC32 a2
   367                          @el:
   368  9db0 20c99d             	jsr @nl
   369  9db3 3003               	bmi @stop
   370  9db5 8244ff             	brl @line
   371                          @stop:
   372  9db8 60                 	rts
   373                          ; the indent: D4 spaces
   374                          @indent:
   375  9db9 a510               	lda d4
   376  9dbb 8500               	sta d0
   377                          @ii:
   378  9dbd a500               	lda d0
   379  9dbf f007               	beq @ir
   380  9dc1 c600               	dec d0
   381  9dc3 20d80d             	jsr space
   382  9dc6 80f5               	bra @ii
   383                          @ir:
   384  9dc8 60                 	rts
   385                          ; a new line, and a pause when the screen is full. N set if the reader wants to stop
   386                          @nl:
   387  9dc9 20d30d             	jsr crlf
   388  9dcc a90100             	lda #1
   389  9dcf 8500               	sta d0
   390  9dd1 6402               	stz d0+2
   391                          	; (falls into pgrows)
   392                          
   393                          ; D0 more rows have been printed: pause if that fills the screen. N set (D0 = -1) if
   394                          ; the reader wants to stop. keeps D1-D7/A0-A6
   395                          pgrows:
   396  9dd3 a06407b738         	+LDD D_PGROW
   397  9dd8 18                 	clc
   398  9dd9 6500               	adc d0
   399  9ddb 9738               	sta [a6],y
   400  9ddd a22100             	ldx #33				; rows before a pause
   401  9de0 20959c             	jsr hp_vm9
   402  9de3 f003               	beq +
   403  9de5 a21000             	ldx #16
   404  9de8 a06407b738         +	+LDD D_PGROW			; (doesn't change X)
   405  9ded 8600               	stx d0
   406  9def c500               	cmp d0
   407  9df1 9047               	bcc pg_ok
   408  9df3 a90000             	lda #0
   409  9df6 9738               	sta [a6],y
   410                          ; "-- press space for more --": N set (D0 = -1) if a key other than space was pressed
   411                          pgpause:
   412  9df8 d422d420           	+PUSH32 a0
   413  9dfc a94a9e8520a91d00...	+LEAC pg_more, a0
   414  9e06 201f0e             	jsr puts
   415  9e09 20cf0e             	jsr getkey
   416  9e0c d400               	pei (d0)
   417  9e0e a94a9e8520a91d00...	+LEAC pg_more, a0		; rub the prompt out
   418                          @rub:
   419  9e18 a72029ff00         	+GETC a0
   420  9e1d f00b               	beq @rd
   421  9e1f 20f00d             	jsr pstr
   422  9e22 08200800           	!tx 8," ",8,0
   423  9e26 e620               	inc a0
   424  9e28 80ee               	bra @rub
   425                          @rd:
   426  9e2a fa                 	plx
   427  9e2b 688520688522       	+POP32 a0
   428  9e31 8a                 	txa
   429  9e32 29ff00             	and #$00ff
   430  9e35 c92000             	cmp #' '
   431  9e38 d008               	bne pg_no
   432                          pg_ok:
   433  9e3a 6400               	stz d0
   434  9e3c 6402               	stz d0+2
   435  9e3e a90000             	lda #0
   436  9e41 60                 	rts
   437                          pg_no:
   438  9e42 a9ffff             	lda #$ffff
   439  9e45 8500               	sta d0
   440  9e47 8502               	sta d0+2
   441  9e49 60                 	rts
   442                          pg_more:
   443  9e4a 2d2d207072657373...	!tx "-- press space for more --",0

; ******** Source: b816.a
    35                          	; HELP
    36                          
    37                          codeend
    38                          !if codeend > $10000 {
    39                          	!error "the code doesn't fit in bank $1D"
    40                          }
