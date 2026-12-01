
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
    41                          MLI_LTBUF = $17a800	; LOADTEXT: a line of the file (2048 bytes)
    42                          LTMAX = 2047	; (the longest line LOADTEXT takes)
    43                          BASTOP = MLI_FBUFS	; BASIC's memory (blocks, packs, listings) ends here: the
    44                          					; file, filer and LOAD/SAVE buffers are above it
    45                          
    46                          FP_INIT = IO+$40	; FP commands: bit 6 = 0 FACC / 1 FARG, $20 = 80 bit
    47                          FP_MUL = IO+$42
    48                          FP_DIV = IO+$43
    49                          FP_ADD = IO+$44
    50                          FP_SUB = IO+$45
    51                          FP_LN = IO+$46
    52                          FP_ILOAD = IO+$47
    53                          FP_EXP = IO+$49
    54                          FP_SIN = IO+$4a
    55                          FP_COS = IO+$4b
    56                          FP_TAN = IO+$4c
    57                          FP_ATN = IO+$4d
    58                          FP_POW = IO+$4e
    59                          FP_CMP = IO+$4f
    60                          FP_FROMA = IO+$50
    61                          FP_TOA = IO+$51
    62                          FP_FUNC = IO+$52	; low bits: 0 log10 1 sqrt 2 abs 3 neg 4 floor 5 ceil 6 trunc 7 round 8 asin 9 acos
    63                          FP_CLASS = IO+$53	; FPCOND: 1 zero, 2 negative, $10 NaN, $20 infinite
    64                          FP_ISAVEC = IO+$54	; to FPINT, FPCOND $20 if out of range
    65                          FP_TOAF = IO+$55	; fixed point text, low bits = decimals
    66                          FP_TOAE = IO+$56	; exponent text
    67                          FPCOND = $1bfcbf
    68                          FPASCII = $1bfcc0
    69                          FPINT = $1bfcd8
    70                          FPACC = $1bfce0
    71                          FPARG = $1bfcf0
    72                          X = $20	; extended (80 bit) operation on FACC
    73                          XA = $60	; extended operation on FARG
    74                          
    75                          BRKKEY = 26	; Ctrl-Z stops a program (Ctrl-C belongs to tconsole)
    76                          DEF_LOMEM = $10000
    77                          DEF_HIMEM = $16ffff
    78                          RAMTOP = $180000	; video memory starts here
    79                          X1CEND = $200000	; the end of memory (UNPACK can read the ROM too)
    80                          
    81                          ; ---------------------------------------------------------------- internal variables (at LOMEM, A6)
    82                          
    83                          D_MAGIC = 0
    84                          D_LOMEM = 4	; where this block was set up (checked by the warm start)
    85                          D_HIMEM = 8	; HIMEM as given (last usable byte)
    86                          D_MEMTOP = 12	; HIMEM+1, even: the variable table grows down from here
    87                          D_PRGEND = 16	; the zero word that ends the program
    88                          D_VARBOT = 20	; bottom of the variable table
    89                          D_STRBOT = 24	; string heap: start
    90                          D_STRTOP = 28	; string heap: next free byte
    91                          D_TMPPTR = 32	; temporary strings: grow down from VARBOT, reset every statement
    92                          D_GARBAGE = 36	; bytes of dead strings in the heap
    93                          D_CURLIN = 40	; line being run (D_DIRBUF for a direct command)
    94                          D_STMT = 44	; start of the statement being run
    95                          D_CSP = 48	; control stack pointer (grows down)
    96                          D_DATLIN = 52	; READ position: line,
    97                          D_DATPTR = 56	; and text pointer
    98                          D_CONTLIN = 60	; CONT: line,
    99                          D_CONTPTR = 64	; and text pointer (0 = can't continue)
   100                          D_GCROOT = 68	; garbage collection: one more string pointer to update
   101                          D_FORVAR = 72	; FOR: variable address
   102                          D_INSAVE = 76	; INPUT: start of the statement, to redo it
   103                          D_SWDEFP = 80	; SWITCH: DEFAULT text pointer (0 = none),
   104                          D_SWDEFL = 84	; and line
   105                          D_SLIF = 88	; .b running the THEN part of a one line IF
   106                          D_TRACE = 89	; .b TRON
   107                          D_DATIN = 90	; .b READ: 0 = find a DATA statement, 1 = at its first item, 2 = after an item
   108                          D_FORKIND = 92	; .w FOR: variable kind
   109                          D_NAMELEN = 94	; .w name just parsed
   110                          D_NAME = 96	; 32 bytes
   111                          D_VA = 128	; value accumulator (16 bytes)
   112                          D_VB = 144	; left operand
   113                          D_VC = 160	; scratch value
   114                          D_VZERO = 176	; 16 zero bytes: the value of a missing array element
   115                          D_SWVAL = 192	; SWITCH value
   116                          D_FORLIM = 208	; FOR limit
   117                          D_FORSTEP = 224	; FOR step
   118                          D_WORK = 240	; 8 bytes
   119                          D_NUMBUF = 256	; 64 bytes: number to text
   120                          D_SCRATCH = 320	; 64 bytes: text to number
   121                          D_WORD = 384	; 64 bytes: keyword being crunched
   122                          D_GARG = 448	; 8 longs: graphics statement arguments
   123                          D_GCNT = 480	; .w how many
   124                          D_GRCOLOR = 482	; .w GRCOLOR
   125                          D_GW = 484	; .w screen width in pixels
   126                          D_GH = 486	; .w height
   127                          D_GROW = 488	; .w bytes per row
   128                          D_GDEEP = 490	; .b 1 = 4096 colors (2 bytes per pixel)
   129                          D_INBUF = 512	; 256 bytes: input line
   130                          D_ONERR = 1800	; ON ERROR GOTO line
   131                          D_ERRLIN = 1804	; the line (pointer) of the last trapped error
   132                          D_ERRSTMT = 1808	; and its statement
   133                          D_FNFRAME = 1812	; the innermost FN call's parameters (0 = none)
   134                          D_UFMT = 1816	; PRINT USING: the format,
   135                          D_UFLEN = 1820	; its length,
   136                          D_UPOS = 1824	; where we are in it
   137                          D_ERRNUM = 1828	; ERR
   138                          D_ERRLINE = 1832	; ERL
   139                          D_ERRCODE = 1836	; .w the error (our number)
   140                          D_ONERRF = 1838	; .b ON ERROR is set
   141                          D_INERR = 1839	; .b running an error handler
   142                          D_UNL = 1840	; .b PRINT USING: no new line at the end
   143                          D_UTYPE = 1841	; .b field: 1 number, 2 !, 3 \ \, 4 &
   144                          D_UBEF = 1842	; .w positions before the point
   145                          D_UDIG = 1844	; .w # positions before the point
   146                          D_UDEC = 1846	; .w digits after the point
   147                          D_UPT = 1848	; .b there is a point
   148                          D_UCOMMA = 1849	; .b commas
   149                          D_UPLUS = 1850	; .b leading +
   150                          D_UTRAIL = 1851	; .b trailing sign: 1 -, 2 +
   151                          D_USTAR = 1852	; .b ** fill
   152                          D_UDOLLAR = 1853	; .b $
   153                          D_UEXP = 1854	; .b ^^^^
   154                          D_UWID = 1856	; .w \ \ width
   155                          D_RNEW = 1860	; RENUM: new first number,
   156                          D_RFROM = 1864	; from this old line,
   157                          D_RSTEP = 1868	; step
   158                          D_LBLCNT = 1872	; .w labels in the cache
   159                          D_LBLOK = 1874	; .b 0 = no cache, 1 = all labels in it, 2 = too many for it
   160                          D_STMTSP = 1876	; the stack pointer each statement starts with
   161                          D_TMPBASE = 1880	; temporary strings start here (0 = at VARBOT)
   162                          D_GCFLOOR = 1884	; garbage collection leaves the heap below this alone (0 = none)
   163                          D_CALLFR = 1888	; the innermost multi-line FN/PROC call's frame (0 = none)
   164                          D_PGROW = 1892	; .w HELP's pager: rows since the last pause
   165                          D_GRAD = 1894	; .b drawing a gradient: pset works out each pixel's color
   166                          D_GDX = 1896	; gradient: the change along x (fixed point, 4096 = 1)
   167                          D_GDY = 1898	; .w and along y
   168                          D_GMIN = 1924	; the value at the start color (64 bits)
   169                          D_GRANGE = 1932	; from there to the end color (64 bits)
   170                          D_ECX = 1940	; big ellipses: the middle x (a float, 10 bytes),
   171                          D_ECY = 1952	; the middle y,
   172                          D_EA = 1964	; half the width,
   173                          D_EB = 1976	; half the height,
   174                          D_ET = 1988	; and a scratch value
   175                          D_OUTPTR = 2000	; when not 0, putc writes here instead (MLIST)
   176                          D_INGP = 2004	; INGEST: where it is in the text,
   177                          D_INGN = 2008	; lines taken in,
   178                          D_INGL = 2012	; and the text line it's on
   179                          D_FREF = 2016	; 8 bytes: files #1-#8: the ProDOS ref_num (0 = not open)
   180                          D_FMODE = 2024	; 8 bytes: 0 closed, 1 INPUT, 2 OUTPUT or APPEND; bit 7 (INPUT):
   181                          					; the last line ended with a CR (a LF next is skipped)
   182                          D_FCOL = 2032	; 8 bytes: the column PRINT # is at in each file (stops at 255)
   183                          D_FOUT = 2040	; .b putc writes to this file (1-8; PRINT #, WRITE #), 0 = screen
   184                          D_LSREF = 2041	; .b LOADTEXT's file (its ref_num) while it reads it, else 0
   185                          					; (2042-2047 free)
   186                          D_GSHIFT = 1908	; .w shift that brings the range under 65536
   187                          D_GRNG16 = 1910	; .w the range shifted
   188                          D_GC1 = 1912	; 3 bytes: the start color's red, green, blue
   189                          D_GDR = 1916	; .w end - start: red
   190                          D_GDG = 1918	; .w green
   191                          D_GDB = 1920	; .w blue
   192                          D_NODITHER = 1922	; .b DITHER 0 (zero, the start: gradients are dithered)
   193                          D_CRUNCH = 768	; 512 bytes: crunched program line
   194                          D_DIRBUF = 1280	; a direct command as a line: length, $ffff, text, then a zero word
   195                          D_CSTBOT = 2048	; control stack
   196                          D_CSTTOP = 10240
   197                          D_LBLTAB = 10240	; label cache: LBLMAX entries of LB_SIZE
   198                          D_SIZE = 16384	; the program starts here
   199                          
   200                          ; label cache entries (built when a label is first looked up, dropped when the program
   201                          ; or the variables are cleared)
   202                          LB_NAME = 0	; the name, in the program text (after the *)
   203                          LB_LINE = 4	; the line it starts
   204                          LB_HASH = 8	; .w
   205                          LB_LEN = 10	; .w
   206                          LB_SIZE = 12
   207                          LBLMAX = (D_SIZE-D_LBLTAB)/LB_SIZE
   208                          
   209                          MAXLINE = 500	; crunched line length limit
   210                          
   211                          ; an FN call's parameters, on the stack: entries are laid out like variables
   212                          FN_PREV = 0	; the call outside this one
   213                          FN_CNT = 4	; .w parameters
   214                          FN_KIND = 6	; .w the function's kind
   215                          FN_CALLER = 8	; the caller's text pointer
   216                          FN_EXPR = 12	; the definition's expression
   217                          FN_ENT = 16
   218                          FN_ESIZE = 56	; size.l, kind.b, namelen.b, name (32), data (16)
   219                          FN_MAX = 8
   220                          FN_SIZE = FN_ENT+FN_MAX*FN_ESIZE
   221                          
   222                          ; a program line: length.w (whole line, even), number.l, the crunched text, a zero
   223                          LNUM = 2	; offset of the line number
   224                          LH = 6	; offset of the text
   225                          DIRECT = $ffffffff	; the line number of a direct command
   226                          
   227                          ; values: a 16 byte block. +0 type.w, +4 data: int64 (hi.l, lo.l), 80 bit float (Intel
   228                          ; byte order, 10 bytes), or string (pointer.l, length.l)
   229                          T_INT = 1
   230                          T_FLT = 2
   231                          T_STR = 3
   232                          
   233                          ; variable kinds (the suffix): %, &, none, $. Bit 7 set = array
   234                          K_INT = 1	; 32 bit integer (4 bytes)
   235                          K_LONG = 2	; 64 bit integer (8 bytes)
   236                          K_FLT = 3	; 80 bit float (10 bytes)
   237                          K_STR = 4	; string descriptor: pointer.l, length.l (8 bytes)
   238                          
   239                          ; variable table entry: size.l, kind.b, namelen.b, name (padded to even), data
   240                          ; array data: ndims.w, count.l * ndims, elements
   241                          ; string heap block: owner.l (the descriptor), length.l, the characters (padded to even)
   242                          
   243                          ; control stack frames
   244                          FRAME = 52
   245                          F_FOR = 1
   246                          F_GOSUB = 2
   247                          F_WHILE = 3
   248                          F_REPEAT = 4
   249                          F_CALL = 5	; a multi-line FN/PROC is running (RETURN, NEXT, FOR stop here)
   250                          FR_TYPE = 0	; .w
   251                          FR_KIND = 2	; .w FOR: variable kind
   252                          FR_VAR = 4	; FOR: variable address
   253                          FR_LINE = 8
   254                          FR_TEXT = 12
   255                          FR_LIMIT = 16	; FOR: limit value (16)
   256                          FR_STEP = 32	; FOR: step value (16)
   257                          FR_SLIF = 48	; .b
   258                          
   259                          ; operators for binop
   260                          OP_ADD = 1
   261                          OP_SUB = 2
   262                          OP_MUL = 3
   263                          OP_DIV = 4
   264                          OP_IDIV = 5
   265                          OP_MOD = 6
   266                          OP_POW = 7
   267                          OP_AND = 8
   268                          OP_OR = 9
   269                          OP_XOR = 10
   270                          OP_REL = 16	; relational: OP_REL + mask of 1 = equal, 2 = less, 4 = greater
   271                          OP_EQ = OP_REL+1
   272                          OP_LT = OP_REL+2
   273                          OP_LE = OP_REL+3
   274                          OP_GT = OP_REL+4
   275                          OP_GE = OP_REL+5
   276                          OP_NE = OP_REL+6
   277                          
   278                          ; error numbers (index into errmsgs)
   279                          E_SN = 0	; syntax
   280                          E_OM = 1	; out of memory
   281                          E_US = 2	; undefined statement (line)
   282                          E_TM = 3	; type mismatch
   283                          E_OV = 4	; overflow
   284                          E_DZ = 5	; division by zero
   285                          E_FC = 6	; illegal function call
   286                          E_NF = 7	; NEXT without FOR
   287                          E_RG = 8	; RETURN without GOSUB
   288                          E_OD = 9	; out of data
   289                          E_BS = 10	; bad subscript
   290                          E_DD = 11	; redimensioned array
   291                          E_LS = 12	; string too long
   292                          E_CN = 13	; can't continue
   293                          E_ST = 14	; formula too complex
   294                          E_WW = 15	; WEND without WHILE
   295                          E_UR = 16	; UNTIL without REPEAT
   296                          E_WH = 17	; WHILE without WEND
   297                          E_IF = 18	; IF without ENDIF
   298                          E_SW = 19	; SWITCH without ENDSWITCH
   299                          E_LL = 20	; line too long
   300                          E_UF = 21	; undefined function
   301                          E_RW = 22	; RESUME without error
   302                          E_UP = 23	; unprintable error (ERROR n with a number BASIC doesn't use)
   303                          E_ID = 24	; illegal direct
   304                          E_UL = 25	; undefined label
   305                          E_AN = 26	; array not dimensioned
   306                          E_DF = 27	; DEF without END FN/END PROC
   307                          E_EF = 28	; END FN without RETURN
   308                          E_EP = 29	; END PROC without PROC
   309                          E_NP = 30	; not a packed program (or a damaged one)
   310                          E_PV = 31	; packed by a different version of BASIC
   311                          E_BN = 32	; bad file number (not 1-8, or not open)
   312                          E_FNF = 33	; file not found
   313                          E_BM = 34	; bad file mode (INPUT # from an output file, ...)
   314                          E_AO = 35	; file already open
   315                          E_IO = 36	; device I/O error (and any other ProDOS error)
   316                          E_FE = 37	; file already exists
   317                          E_DK = 38	; disk full
   318                          E_IE = 39	; input past end
   319                          E_NM = 40	; bad file name
   320                          E_TF = 41	; too many files
   321                          E_DU = 42	; device unavailable
   322                          E_PD = 43	; permission denied
   323                          E_PN = 44	; path not found
   324                          E_LAST = 44	; the last error number
   325                          
   326                          ; ---------------------------------------------------------------- tokens
   327                          
   328                          TK_END = $80	; statements, in the order of stmttab
   329                          TK_FOR = $81
   330                          TK_NEXT = $82
   331                          TK_DATA = $83
   332                          TK_INPUT = $84
   333                          TK_DIM = $85
   334                          TK_READ = $86
   335                          TK_LET = $87
   336                          TK_GOTO = $88
   337                          TK_RUN = $89
   338                          TK_IF = $8a
   339                          TK_RESTORE = $8b
   340                          TK_GOSUB = $8c
   341                          TK_RETURN = $8d
   342                          TK_REM = $8e
   343                          TK_STOP = $8f
   344                          TK_ON = $90
   345                          TK_POKE = $91
   346                          TK_PRINT = $92
   347                          TK_CONT = $93
   348                          TK_LIST = $94
   349                          TK_CLEAR = $95
   350                          TK_NEW = $96
   351                          TK_CLS = $97
   352                          TK_LOCATE = $98
   353                          TK_COLOR = $99
   354                          TK_WHILE = $9a
   355                          TK_WEND = $9b
   356                          TK_REPEAT = $9c
   357                          TK_UNTIL = $9d
   358                          TK_SWITCH = $9e
   359                          TK_CASE = $9f
   360                          TK_DEFAULT = $a0
   361                          TK_ENDSWITCH = $a1
   362                          TK_ELSE = $a2
   363                          TK_ENDIF = $a3
   364                          TK_CALL = $a4
   365                          TK_MONITOR = $a5
   366                          TK_BYE = $a6
   367                          TK_DELETE = $a7
   368                          TK_RANDOMIZE = $a8
   369                          TK_TRON = $a9
   370                          TK_TROFF = $aa
   371                          TK_LINE = $ab
   372                          TK_APOS = $ac	; ' (a REM)
   373                          TK_LOMEM = $ad
   374                          TK_HIMEM = $ae
   375                          TK_GR = $af
   376                          TK_TEXT = $b0
   377                          TK_GRCLS = $b1
   378                          TK_PLOT = $b2
   379                          TK_GRCOLOR = $b3
   380                          TK_RECTANGLE = $b4
   381                          TK_CIRCLE = $b5
   382                          TK_FILLRECT = $b6
   383                          TK_FILLCIRCLE = $b7
   384                          TK_DEF = $b8
   385                          TK_SWAP = $b9
   386                          TK_RENUM = $ba
   387                          TK_RESUME = $bb
   388                          TK_ERROR = $bc
   389                          TK_ELSEIF = $bd
   390                          TK_LABELS = $be
   391                          TK_ARRAYS = $bf
   392                          TK_PROC = $c0
   393                          TK_LASTST = $c0	; last statement token
   394                          TK_THEN = $c1	; other keywords
   395                          TK_TO = $c2
   396                          TK_STEP = $c3
   397                          TK_AND = $c4
   398                          TK_OR = $c5
   399                          TK_XOR = $c6
   400                          TK_NOT = $c7
   401                          TK_MOD = $c8
   402                          TK_TAB = $c9
   403                          TK_SPC = $ca
   404                          TK_USING = $cb
   405                          TK_FN = $cc
   406                          TK_FIRSTFN = $cd	; functions, in the order of fntab
   407                          TK_EXT = $ff	; a two byte token: $ff, then TX_... (1-31, so it never
   408                          					; looks like another token, a quote, a colon or an end of line)
   409                          TX_TIMEGET = 1	; the statement
   410                          TX_FIRSTFN = 2	; then functions, in the order of fntab2
   411                          TX_LASTFN = 11
   412                          TX_HELP = 12	; a statement
   413                          TX_PACK = 13	; a statement
   414                          TX_UNPACK = 14	; a statement
   415                          TX_GRADRECT = 15	; a statement
   416                          TX_GRADCIRCLE = 16	; a statement
   417                          TX_DITHER = 17	; a statement
   418                          TX_DRAWTEXT = 18	; a statement
   419                          TX_TEXTWIDTH = 19	; a function
   420                          TX_MLIST = 20	; a statement
   421                          TX_INGEST = 21	; a statement
   422                          TX_OPEN = 22	; statements: files (OPEN ... RMDIR, in the order of fsttab)
   423                          TX_CLOSE = 23
   424                          TX_WRITE = 24
   425                          TX_KILL = 25
   426                          TX_NAME = 26
   427                          TX_PREFIX = 27
   428                          TX_CATALOG = 28
   429                          TX_FILER = 29
   430                          TX_MKDIR = 30
   431                          TX_RMDIR = 31
   432                          
   433                          ; PACK/UNPACK: a packed program starts with "IMLBPROG", then this (change it whenever
   434                          ; keywords are renumbered, so a pack from an older BASIC isn't misread), the length of
   435                          ; the lines and their checksum, then the lines as they are stored
   436                          PACKVER = 1
   437                          PK_HDR = 20	; header size
   438                          TK_MID = TK_FIRSTFN+27
   439                          TK_EOF = $f7
   440                          TK_LOF = $f8
   441                          TK_SAVE = $f9	; statements after the functions (newstmt checks for them)
   442                          TK_LOAD = $fa
   443                          TK_SAVETEXT = $fb
   444                          TK_LOADTEXT = $fc
   445                          TK_LASTFN = $f8
   446                          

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
     1                          manual = $1c0000 + $54f0
     2                          font = $1c0000 + $ee00
     3                          fontend = $1c0000 + $f1c0
     4                          helptab = $1c0000 + $1a16
     5                          dataend = $1c0000 + $f1c0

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
    35  0192 20d28b             	jsr mliclose0			; (files left open before a reset)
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
   367  04dc 4ce619             	jmp newstmt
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
   443  05cd a900004c931c       	+ERROR E_SN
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
   487  0641 a919004c931c       	+ERROR E_UL
   488                          @sn:
   489  0647 a900004c931c       	+ERROR E_SN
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
   799  08f2 209e36             	jsr vardata			; A1 = ndims.w, counts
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
   824  094e 20d575             	jsr mul32lo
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
   845  099d bdbe36             	lda ksize,x
   846  09a0 29ff00             	and #$ff
   847  09a3 8504               	sta d1
   848  09a5 6406               	stz d1+2
   849  09a7 a5188500a51a8502   	+MOV32 d6, d0
   850  09af 20d575             	jsr mul32lo
   851  09b2 d402d400           	+PUSH32 d0			; (vardata changes D0)
   852  09b6 a51c8520a51e8522   	+MOV32 d7, a0
   853  09be 209e36             	jsr vardata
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
   878  0a07 205b19             	jsr brkkey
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
   937  0ad0 205b19             	jsr brkkey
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
  1080  0c17 a901004c931c       	+ERROR E_OM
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
  1156  0cb2 203e8e             	jsr closeall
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
  1226  0d8b 206c8e             	jsr fwrite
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
  1345  0e89 206c8e             	jsr fwrite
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
  1365  0ec9 203477             	jsr itoa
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
  1467  0fb3 a900004c931c       +	+ERROR E_SN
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
    37  10dc a914004c931c       +	+ERROR E_LL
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
   401  16d0 4552520045524c00...	!tx "ERR",0,"ERL",0,"RNDBYTE",0,"IRND",0,"EOF",0,"LOF",0,"SAVE",0,"LOAD",0,"SAVETEXT",0,"LOADTEXT",0
   402  1709 00                 	!byte 0
   403                          
   404                          ; ---------------------------------------------------------------- LIST, DELETE
   405                          
   406                          ; parse a line range at A5: [n][-[m]] -> D6 = from, D7 = to. D5 = 1 if anything was given
   407                          range:
   408  170a 6418641a           	+CLR32 d6
   409  170e a9feff851ca9ffff...	+LDI32 DIRECT-1,d7
   410  1718 64146416           	+CLR32 d5
   411  171c 208d0f             	jsr peek
   412  171f 20d30f             	jsr isdigit
   413  1722 b01b               	bcs @dash
   414  1724 205b05             	jsr linenum
   415  1727 a5008518a502851a   	+MOV32 d0,d6
   416  172f a500851ca502851e   	+MOV32 d0,d7
   417  1737 a90100             	lda #1
   418  173a 8514               	sta d5
   419  173c 208d0f             	jsr peek
   420                          @dash:
   421  173f a500               	lda d0
   422  1741 29ff00             	and #$00ff
   423  1744 c92d00             	cmp #'-'
   424  1747 d028               	bne @r
   425  1749 e634d002e636       	+INC32 a5
   426  174f a90100             	lda #1
   427  1752 8514               	sta d5
   428  1754 a9feff851ca9ffff...	+LDI32 DIRECT-1,d7
   429  175e 208d0f             	jsr peek
   430  1761 20d30f             	jsr isdigit
   431  1764 b00b               	bcs @r
   432  1766 205b05             	jsr linenum
   433  1769 a500851ca502851e   	+MOV32 d0,d7
   434                          @r:
   435  1771 60                 	rts
   436                          
   437                          ; d0:d1 = 0:the number of line A0. Z set if it's DIRECT (a direct command)
   438                          tk_lnum:
   439  1772 6400               	stz d0
   440  1774 6402               	stz d0+2
   441  1776 a00200             	ldy #LNUM
   442  1779 b720               	lda [a0],y
   443  177b 8504               	sta d1
   444  177d c8                 	iny
   445  177e c8                 	iny
   446  177f b720               	lda [a0],y
   447  1781 8506               	sta d1+2
   448  1783 2504               	and d1
   449  1785 c9ffff             	cmp #$ffff
   450  1788 60                 	rts
   451                          
   452                          ; A0 = the next line (A0 + its length). A = the next line's length, Z set if it's the end
   453                          tk_nxl:
   454  1789 18                 	clc
   455  178a a720               	lda [a0]
   456  178c 6520               	adc a0
   457  178e 8520               	sta a0
   458  1790 a522               	lda a0+2
   459  1792 690000             	adc #0
   460  1795 8522               	sta a0+2
   461  1797 a720               	lda [a0]
   462  1799 60                 	rts
   463                          
   464                          st_list:
   465  179a 200a17             	jsr range
   466  179d a5188500a51a8502   	+MOV32 d6,d0
   467  17a5 20e40a             	jsr findline
   468  17a8 20619f             	jsr pgstart
   469                          @l:
   470  17ab a720               	lda [a0]
   471  17ad f054               	beq @done
   472  17af 207217             	jsr tk_lnum
   473  17b2 a51ec506d004a51c...	+CMP32 d1,d7			; past the end of the range?
   474  17bc 9045               	bcc @done
   475  17be 20d718             	jsr listline
   476  17c1 200618             	jsr linelen			; the rows it took (a long line wraps)
   477  17c4 a25000             	ldx #80
   478  17c7 af20fc1b           	lda IO_VIDMODE
   479  17cb 29ff00             	and #$00ff
   480  17ce c90900             	cmp #9
   481  17d1 f003               	beq +
   482  17d3 a22800             	ldx #40
   483  17d6 8640               +	stx t0
   484  17d8 a20100             	ldx #1
   485  17db a500               	lda d0
   486  17dd c540               -	cmp t0
   487  17df 9005               	bcc +
   488  17e1 e540               	sbc t0
   489  17e3 e8                 	inx
   490  17e4 80f7               	bra -
   491  17e6 8600               +	stx d0
   492  17e8 6402               	stz d0+2
   493  17ea d422d420           	+PUSH32 a0
   494  17ee 2056a0             	jsr pgrows			; a full screen: wait for space
   495  17f1 688520688522       	+POP32 a0
   496  17f7 a500               	lda d0				; (-1: stop)
   497  17f9 3008               	bmi @done
   498  17fb 208917             	jsr tk_nxl
   499  17fe 205b19             	jsr brkkey
   500  1801 f0a8               	beq @l
   501                          @done:
   502  1803 4c3704             	jmp ready
   503                          
   504                          ; how many characters LIST prints for line A0 -> D0. keeps everything else
   505                          linelen:
   506  1806 d406d404           	+PUSH32 d1
   507  180a d40ad408           	+PUSH32 d2
   508  180e d40ed40c           	+PUSH32 d3
   509  1812 d422d420           	+PUSH32 a0
   510  1816 d42ad428           	+PUSH32 a2
   511  181a a5208528a522852a   	+MOV32 a0,a2
   512  1822 207217             	jsr tk_lnum
   513  1825 203477             	jsr itoa			; the number
   514  1828 a90100             	lda #1				; and the space after it
   515  182b 850c               	sta d3
   516  182d a00000             	ldy #0
   517                          @n:
   518  1830 b720               	lda [a0],y
   519  1832 29ff00             	and #$00ff
   520  1835 f005               	beq @t
   521  1837 e60c               	inc d3
   522  1839 c8                 	iny
   523  183a 80f4               	bra @n
   524                          @t:
   525  183c a90600             	lda #LH
   526  183f 8544               	sta t1
   527  1841 6408               	stz d2				; in quotes
   528  1843 6404               	stz d1				; the last keyword
   529                          @l:
   530  1845 a444               	ldy t1
   531  1847 b728               	lda [a2],y
   532  1849 29ff00             	and #$00ff
   533  184c f064               	beq @e
   534  184e e644               	inc t1
   535  1850 c92200             	cmp #'"'
   536  1853 d009               	bne @q
   537  1855 48                 	pha
   538  1856 a508               	lda d2
   539  1858 49ff00             	eor #$00ff
   540  185b 8508               	sta d2
   541  185d 68                 	pla
   542                          @q:
   543  185e a608               	ldx d2
   544  1860 d04c               	bne @one
   545  1862 c98000             	cmp #$80
   546  1865 9047               	bcc @one
   547  1867 c9ff00             	cmp #TK_EXT
   548  186a d00f               	bne @kw
   549  186c a444               	ldy t1
   550  186e b728               	lda [a2],y
   551  1870 e644               	inc t1
   552  1872 291f00             	and #$001f
   553  1875 3a                 	dec
   554  1876 a27c13             	ldx #kwtab2
   555  1879 8008               	bra @kn
   556                          @kw:
   557  187b 8504               	sta d1
   558  187d 297f00             	and #$007f
   559  1880 a26b14             	ldx #kwtab
   560                          @kn:
   561  1883 204113             	jsr tk_nth
   562                          @kl:
   563  1886 bd0000             	lda+2 0,x
   564  1889 e8                 	inx
   565  188a 29ff00             	and #$00ff
   566  188d f004               	beq @kd
   567  188f e60c               	inc d3
   568  1891 80f3               	bra @kl
   569                          @kd:
   570  1893 a504               	lda d1
   571  1895 c98e00             	cmp #TK_REM
   572  1898 f005               	beq @raw
   573  189a c9ac00             	cmp #TK_APOS
   574  189d d0a6               	bne @l
   575                          @raw:
   576  189f a444               	ldy t1
   577  18a1 b728               	lda [a2],y
   578  18a3 29ff00             	and #$00ff
   579  18a6 f00a               	beq @e
   580  18a8 e644               	inc t1
   581  18aa e60c               	inc d3
   582  18ac 80f1               	bra @raw
   583                          @one:
   584  18ae e60c               	inc d3
   585  18b0 8093               	bra @l
   586                          @e:
   587  18b2 a50c               	lda d3
   588  18b4 8500               	sta d0
   589  18b6 6402               	stz d0+2
   590  18b8 68852868852a       	+POP32 a2
   591  18be 688520688522       	+POP32 a0
   592  18c4 68850c68850e       	+POP32 d3
   593  18ca 68850868850a       	+POP32 d2
   594  18d0 688504688506       	+POP32 d1
   595  18d6 60                 	rts
   596                          
   597                          ; print line A0 (number, a space, the text). keeps A0
   598                          listline:
   599  18d7 d422d420           	+PUSH32 a0
   600  18db d426d424           	+PUSH32 a1
   601  18df 18                 	clc
   602  18e0 a520               	lda a0
   603  18e2 690600             	adc #LH
   604  18e5 8524               	sta a1
   605  18e7 a522               	lda a0+2
   606  18e9 690000             	adc #0
   607  18ec 8526               	sta a1+2
   608  18ee 207217             	jsr tk_lnum
   609  18f1 20c90e             	jsr pint
   610  18f4 20d80d             	jsr space
   611  18f7 6404               	stz d1				; in quotes
   612                          @l:
   613  18f9 20c510             	jsr tk_g1
   614  18fc f048               	beq @e
   615  18fe c92200             	cmp #'"'
   616  1901 d009               	bne @t
   617  1903 48                 	pha
   618  1904 a504               	lda d1
   619  1906 49ff00             	eor #$00ff
   620  1909 8504               	sta d1
   621  190b 68                 	pla
   622                          @t:
   623  190c a604               	ldx d1
   624  190e d027               	bne @c
   625  1910 c98000             	cmp #$80
   626  1913 9022               	bcc @c
   627  1915 c9ff00             	cmp #TK_EXT
   628  1918 d00a               	bne @k
   629  191a 20c510             	jsr tk_g1
   630  191d 8500               	sta d0
   631  191f 205b13             	jsr putkwx
   632  1922 80d5               	bra @l
   633                          @k:
   634  1924 8500               	sta d0
   635  1926 205113             	jsr putkw
   636  1929 a500               	lda d0
   637  192b c98e00             	cmp #TK_REM
   638  192e f00c               	beq @raw
   639  1930 c9ac00             	cmp #TK_APOS
   640  1933 f007               	beq @raw
   641  1935 80c2               	bra @l
   642                          @c:
   643  1937 205619             	jsr tk_putc
   644  193a 80bd               	bra @l
   645                          @raw:
   646  193c 20c510             	jsr tk_g1
   647  193f f005               	beq @e
   648  1941 205619             	jsr tk_putc
   649  1944 80f6               	bra @raw
   650                          @e:
   651  1946 20d30d             	jsr crlf
   652  1949 688524688526       	+POP32 a1
   653  194f 688520688522       	+POP32 a0
   654  1955 60                 	rts
   655                          
   656                          ; print the byte in A (d0 = it)
   657                          tk_putc:
   658  1956 8500               	sta d0
   659  1958 4c360d             	jmp putc
   660                          
   661                          ; Ctrl-Z (the break key) waiting? Z clear (and the key taken) if so
   662                          brkkey:
   663  195b af00fc1b           	lda IO_KEYQ_SIZE
   664  195f 29ff00             	and #$00ff
   665  1962 f015               	beq @r
   666  1964 e220               	+A8
   667  1966 a91a               	lda #BRKKEY
   668  1968 8f04fc1b           	sta IO_KEYQ_FIND		; anywhere in the queue
   669  196c c220               	+A16
   670  196e 6402               	stz d0+2
   671  1970 af05fc1b           	lda IO_KEYQ_FOUND
   672  1974 29ff00             	and #$00ff
   673  1977 8500               	sta d0
   674                          @r:
   675  1979 60                 	rts
   676                          
   677                          st_delete:
   678  197a 200a17             	jsr range
   679  197d a5140516           	+TST32 d5
   680  1981 f05d               	beq @sn
   681                          @l:
   682  1983 a5188500a51a8502   	+MOV32 d6,d0
   683  198b 20e40a             	jsr findline
   684  198e a720               	lda [a0]
   685  1990 f03c               	beq @done
   686  1992 207217             	jsr tk_lnum
   687  1995 a51ec506d004a51c...	+CMP32 d1,d7
   688  199f 902d               	bcc @done
   689  19a1 a5048518a506851a   	+MOV32 d1,d6			; delete this one
   690  19a9 d41ad418           	+PUSH32 d6
   691  19ad d41ed41c           	+PUSH32 d7
   692  19b1 a504851ca506851e   	+MOV32 d1,d7
   693  19b9 6418641a           	+CLR32 d6
   694  19bd 20170b             	jsr edit_line
   695  19c0 68851c68851e       	+POP32 d7
   696  19c6 68851868851a       	+POP32 d6
   697  19cc 80b5               	bra @l
   698                          @done:
   699  19ce 20b20c             	jsr clear_all
   700  19d1 a04000a900009738...	+CLRD32 D_CONTPTR
   701  19dd 4c3704             	jmp ready
   702                          @sn:
   703  19e0 a900004c931c       	+ERROR E_SN
   704                          
   705                          ; ---------------------------------------------------------------- running
   706                          
   707                          ; start the statement at A5 (or the ':' or end of line before it)
   708                          newstmt:
   709  19e6 a05407             	ldy #D_STMTSP			; (STACKTOP, or the base of an FN/PROC call)
   710  19e9 b738               	lda [a6],y
   711  19eb 1b                 	tcs
   712  19ec 205b19             	jsr brkkey			; Ctrl-Z? (even behind keys typed ahead)
   713  19ef f003               	beq @nb
   714  19f1 4c3821             	jmp do_break
   715                          @nb:
   716  19f4 a01400b7388500c8...	+LDD32 D_VARBOT,d0		; temporaries start again (below the caller's, in a call)
   717  1a01 a05807b7388504c8...	+LDD32 D_TMPBASE,d1
   718  1a0e 0504               	ora d1
   719  1a10 f014               	beq @tb
   720  1a12 a506c502d004a504...	+CMP32 d0,d1
   721  1a1c b008               	bcs @tb
   722  1a1e a5048500a5068502   	+MOV32 d1,d0
   723                          @tb:
   724  1a26 a02000a5009738c8...	+STD32 d0,D_TMPPTR
   725                          	; low on space and some of the heap is dead: compact it now, while no temporary
   726                          	; string can be pointing into it
   727  1a33 a02400b738c8c817...	+TSTD32 D_GARBAGE
   728  1a3c f023               	beq @s
   729  1a3e a01c00             	ldy #D_STRTOP
   730  1a41 38                 	sec
   731  1a42 a500               	lda d0
   732  1a44 f738               	sbc [a6],y
   733  1a46 8500               	sta d0
   734  1a48 c8                 	iny
   735  1a49 c8                 	iny
   736  1a4a a502               	lda d0+2
   737  1a4c f738               	sbc [a6],y
   738  1a4e 8502               	sta d0+2
   739  1a50 a502c90200d005a5...	+CMPI32 $22000,d0
   740  1a5c b003               	bcs @s
   741  1a5e 20397e             	jsr gc
   742                          @s:
   743  1a61 20a210             	jsr tk_get5
   744  1a64 d003               	bne +
   745  1a66 4cf91b             	jmp nextline
   746  1a69 c92000             +	cmp #' '
   747  1a6c f0f3               	beq @s
   748  1a6e c93a00             	cmp #':'
   749  1a71 f0ee               	beq @s
   750  1a73 a02c00             	ldy #D_STMT
   751  1a76 a534               	lda a5
   752  1a78 38                 	sec
   753  1a79 e90100             	sbc #1
   754  1a7c 9738               	sta [a6],y
   755  1a7e c8                 	iny
   756  1a7f c8                 	iny
   757  1a80 a536               	lda a5+2
   758  1a82 e90000             	sbc #0
   759  1a85 9738               	sta [a6],y
   760  1a87 a500               	lda d0
   761  1a89 c98000             	cmp #$80
   762  1a8c b003               	bcs +
   763  1a8e 4c241b             	jmp ns_let
   764  1a91 c9e800             +	cmp #TK_MID
   765  1a94 d005               	bne @nm
   766  1a96 208057             	jsr st_midset
   767  1a99 806c               	bra after_stmt
   768                          @nm:
   769  1a9b c9f900             	cmp #TK_SAVE
   770  1a9e d006               	bne @nl
   771  1aa0 207396             	jsr st_save
   772  1aa3 826100             	brl after_stmt
   773                          @nl:
   774  1aa6 c9fa00             	cmp #TK_LOAD
   775  1aa9 d006               	bne @nt
   776  1aab 207b9a             	jsr st_load
   777  1aae 825600             	brl after_stmt
   778                          @nt:
   779  1ab1 c9fb00             	cmp #TK_SAVETEXT
   780  1ab4 d006               	bne @nu
   781  1ab6 204498             	jsr st_savetext
   782  1ab9 824b00             	brl after_stmt
   783                          @nu:
   784  1abc c9fc00             	cmp #TK_LOADTEXT
   785  1abf d006               	bne @nk
   786  1ac1 20df98             	jsr st_loadtext
   787  1ac4 824000             	brl after_stmt
   788                          @nk:
   789  1ac7 c9ff00             	cmp #TK_EXT
   790  1aca d02e               	bne @nx
   791  1acc 20a210             	jsr tk_get5			; a two byte token: TIMEGET, HELP... are statements
   792  1acf c91600             	cmp #TX_OPEN			; the file statements: from a table
   793  1ad2 900f               	bcc @xs
   794  1ad4 c92000             	cmp #TX_RMDIR+1
   795  1ad7 b045               	bcs ns_sn
   796  1ad9 e91500             	sbc #TX_OPEN-1			; (carry clear)
   797  1adc 0a                 	asl
   798  1add aa                 	tax
   799  1ade fc8e8b             	jsr (fsttab,x)
   800  1ae1 8024               	bra after_stmt
   801                          @xs:
   802  1ae3 a20000             	ldx #0
   803                          @xl:
   804  1ae6 bd4d1b             	lda tk_xst,x
   805  1ae9 f033               	beq ns_sn
   806  1aeb c500               	cmp d0
   807  1aed f006               	beq @xf
   808  1aef e8                 	inx
   809  1af0 e8                 	inx
   810  1af1 e8                 	inx
   811  1af2 e8                 	inx
   812  1af3 80f1               	bra @xl
   813                          @xf:
   814  1af5 fc4f1b             	jsr (tk_xst+2,x)
   815  1af8 800d               	bra after_stmt
   816                          @nx:
   817  1afa c9c100             	cmp #TK_LASTST+1
   818  1afd b01f               	bcs ns_sn
   819  1aff 297f00             	and #$007f
   820  1b02 0a                 	asl
   821  1b03 aa                 	tax
   822  1b04 fc771b             	jsr (stmttab,x)
   823                          after_stmt:
   824  1b07 208d0f             	jsr peek
   825  1b0a f00f               	beq @ns
   826  1b0c a500               	lda d0
   827  1b0e 29ff00             	and #$00ff
   828  1b11 c93a00             	cmp #':'
   829  1b14 f005               	beq @ns
   830  1b16 c9a200             	cmp #TK_ELSE
   831  1b19 d003               	bne ns_sn
   832                          @ns:
   833  1b1b 4ce619             	jmp newstmt
   834                          ns_sn:
   835  1b1e a900004c931c       	+ERROR E_SN
   836                          ns_let:
   837  1b24 a500               	lda d0
   838  1b26 c92a00             	cmp #'*'			; *label: nothing to do
   839  1b29 d010               	bne @nl
   840                          @lb:
   841  1b2b 20b010             	jsr tk_peek5
   842  1b2e 20ed0f             	jsr islabel
   843  1b31 b0d4               	bcs after_stmt
   844  1b33 e634d002e636       	+INC32 a5
   845  1b39 80f0               	bra @lb
   846                          @nl:
   847  1b3b a534d002c636c634   	+DEC32 a5
   848  1b43 20b90f             	jsr isalpha
   849  1b46 b0d6               	bcs ns_sn
   850  1b48 20062e             	jsr st_let
   851  1b4b 80ba               	bra after_stmt
   852                          
   853                          ; the two byte statements: TX_ number, routine
   854                          tk_xst:
   855  1b4d 0c00a29c0d00156b...	!word TX_HELP,st_help,TX_PACK,st_pack,TX_UNPACK,st_unpack
   856  1b59 0f006c4a1000724a...	!word TX_GRADRECT,st_gradrect,TX_GRADCIRCLE,st_gradcircle,TX_DITHER,st_dither
   857  1b65 120031721400ce66...	!word TX_DRAWTEXT,st_drawtext,TX_MLIST,st_mlist,TX_INGEST,st_ingest
   858  1b71 01001b830000       	!word TX_TIMEGET,st_timeget,0
   859                          
   860                          stmttab:
   861  1b77 5f23cc2a0c2c2a24...	!word st_end,st_for,st_next,st_data,st_input,st_dim,st_read,st_let
   862  1b87 ce2594250b270233...	!word st_goto,st_run,st_if,st_restore,st_gosub,st_return,st_rem,st_stop
   863  1b97 7b266f25262eca23...	!word st_on,st_poke,st_print,st_cont,st_list,st_clear,st_new,st_cls
   864  1ba7 a52417259f281c29...	!word st_locate,st_color,st_while,st_wend,st_repeat,st_until,st_switch,st_case
   865  1bb7 a42a9e28b4279e28...	!word st_case,st_endsw,st_else,st_endif,st_call,st_monitor,st_monitor,st_delete
   866  1bc7 5b2442244f249d31...	!word st_randomize,st_tron,st_troff,st_line,st_rem,st_lomem,st_himem
   867  1bd5 6d4289420f439146...	!word st_gr,st_text,st_grcls,st_plot,st_grcolor,st_rect,st_circle,st_fillrect,st_fillcircle
   868  1be7 ab4fcb561c608059...	!word st_def,st_swap,st_renum,st_resume,st_error,st_elseif,st_labels,st_arrays,st_proc
   869                          
   870                          ; the end of a line: go on to the next one
   871                          nextline:
   872  1bf9 a02800b7388520c8...	+LDD32 D_CURLIN,a0
   873  1c06 207217             	jsr tk_lnum
   874  1c09 f01f               	beq @direct
   875  1c0b 208917             	jsr tk_nxl
   876  1c0e f006               	beq @end
   877  1c10 202d1c             	jsr enterline
   878  1c13 4ce619             	jmp newstmt
   879                          @end:
   880  1c16 a06007b738c8c817...	+TSTD32 D_CALLFR		; the end of the program in an FN/PROC body
   881  1c1f f006               	beq @pend
   882  1c21 a91b004c931c       	+ERROR E_DF
   883                          @pend:
   884  1c27 203e8e             	jsr closeall			; the program ended: as END
   885                          @direct:
   886  1c2a 4c3704             	jmp ready
   887                          
   888                          ; make A0 the current line, A5 its start
   889                          enterline:
   890  1c2d a02800a5209738c8...	+STD32 a0,D_CURLIN
   891  1c3a 18                 	clc
   892  1c3b a520               	lda a0
   893  1c3d 690600             	adc #LH
   894  1c40 8534               	sta a5
   895  1c42 a522               	lda a0+2
   896  1c44 690000             	adc #0
   897  1c47 8536               	sta a5+2
   898  1c49 a05800e220a90097...	+CLRDB D_SLIF
   899  1c54 a05900b73829ff00   	+LDDB D_TRACE
   900  1c5c f01f               	beq @r
   901  1c5e a95b00             	lda #'['
   902  1c61 205619             	jsr tk_putc
   903  1c64 207217             	jsr tk_lnum
   904  1c67 20c90e             	jsr pint
   905  1c6a a95d00             	lda #']'
   906  1c6d 205619             	jsr tk_putc
   907  1c70 a02800b7388520c8...	+LDD32 D_CURLIN,a0
   908                          @r:
   909  1c7d 60                 	rts
   910                          
   911                          ; go to line D0
   912                          goline:
   913  1c7e 20e40a             	jsr findline
   914  1c81 a5040506           	+TST32 d1
   915  1c85 f006               	beq @us
   916  1c87 202d1c             	jsr enterline
   917  1c8a 4ce619             	jmp newstmt
   918                          @us:
   919  1c8d a902004c931c       	+ERROR E_US
   920                          
   921                          ; ---------------------------------------------------------------- errors and break
   922                          
   923                          ; error A (16 bits)
   924                          error:
   925  1c93 a2ffdf             	ldx #STACKTOP
   926  1c96 9a                 	txs
   927  1c97 48                 	pha
   928  1c98 205d9a             	jsr lsabort			; (LOADTEXT's file, if it was reading one)
   929  1c9b 68                 	pla
   930  1c9c 48                 	pha				; the error
   931  1c9d a06007b738c8c817...	+TSTD32 D_CALLFR		; inside an FN/PROC body: not trapped
   932  1ca6 48                 	pha
   933  1ca7 202305             	jsr toplevel
   934  1caa 68                 	pla
   935  1cab 8508               	sta d2
   936  1cad 68                 	pla
   937  1cae 8500               	sta d0
   938  1cb0 6402               	stz d0+2
   939  1cb2 c91700             	cmp #E_UP
   940  1cb5 f013               	beq @num
   941  1cb7 aa                 	tax
   942  1cb8 bd0b21             	lda gwnum,x
   943  1cbb 29ff00             	and #$00ff
   944  1cbe a02407             	ldy #D_ERRNUM
   945  1cc1 9738               	sta [a6],y
   946  1cc3 c8                 	iny
   947  1cc4 c8                 	iny
   948  1cc5 a90000             	lda #0
   949  1cc8 9738               	sta [a6],y
   950                          @num:
   951  1cca a500               	lda d0
   952  1ccc a02c079738         	+STD D_ERRCODE
   953  1cd1 a02800b7388520c8...	+LDD32 D_CURLIN,a0
   954  1cde 207217             	jsr tk_lnum
   955  1ce1 08                 	php
   956  1ce2 a02807a5049738c8...	+STD32 d1,D_ERRLINE
   957  1cef 28                 	plp
   958  1cf0 d00e               	bne @p
   959  1cf2 a02807a900009738...	+CLRD32 D_ERRLINE
   960  1cfe 806f               	bra @show			; direct commands aren't trapped
   961                          @p:
   962  1d00 a508               	lda d2
   963  1d02 d06b               	bne @show
   964  1d04 a02e07b73829ff00   	+LDDB D_ONERRF
   965  1d0c f061               	beq @show
   966  1d0e a02f07b73829ff00   	+LDDB D_INERR
   967  1d16 d057               	bne @show			; an error in the handler stops the program
   968  1d18 a00c07a5209738c8...	+STD32 a0,D_ERRLIN
   969  1d25 a02c00b7388540c8...	+LDD32 D_STMT,t0
   970  1d32 a01007a5409738c8...	+STD32 t0,D_ERRSTMT
   971  1d3f a500               	lda d0
   972  1d41 851c               	sta d7
   973  1d43 a00807b7388500c8...	+LDD32 D_ONERR,d0
   974  1d50 20e40a             	jsr findline
   975  1d53 a5040506           	+TST32 d1
   976  1d57 f012               	beq @nh
   977  1d59 a9ff00             	lda #$ff
   978  1d5c a02f07e2209738c2...	+STDB D_INERR
   979  1d65 202d1c             	jsr enterline
   980  1d68 4ce619             	jmp newstmt
   981                          @nh:
   982  1d6b a51c               	lda d7
   983  1d6d 8500               	sta d0
   984                          @show:
   985  1d6f a02f07e220a90097...	+CLRDB D_INERR
   986  1d7a a02c07b738         	+LDD D_ERRCODE			; (d0 was changed by tk_lnum)
   987  1d7f 48                 	pha
   988  1d80 205742             	jsr textback
   989  1d83 20e60d             	jsr col0
   990  1d86 a93f00             	lda #'?'
   991  1d89 205619             	jsr tk_putc
   992  1d8c 68                 	pla
   993  1d8d a20d1e             	ldx #errmsgs
   994  1d90 206413             	jsr tk_putn
   995  1d93 a02c07b738         	+LDD D_ERRCODE
   996  1d98 c91700             	cmp #E_UP
   997  1d9b d017               	bne @e
   998  1d9d 64006402           	+CLR32 d0
   999  1da1 a02407b7388504c8...	+LDD32 D_ERRNUM,d1
  1000  1dae 20d80d             	jsr space
  1001  1db1 20c90e             	jsr pint
  1002                          @e:
  1003  1db4 20f00d             	jsr pstr
  1004  1db7 206572726f7200     	!tx " error",0
  1005                          ; " in <line>", a new line, no CONT, the control stack empty, and back to Ready
  1006                          tk_stop:
  1007  1dbe 20ef1d             	jsr inline
  1008  1dc1 20d30d             	jsr crlf
  1009  1dc4 a04000a900009738...	+CLRD32 D_CONTPTR
  1010  1dd0 18a5386900288540...	+LEAD D_CSTTOP,t0
  1011  1ddf a03000a5409738c8...	+STD32 t0,D_CSP
  1012  1dec 4c3704             	jmp ready
  1013                          
  1014                          ; print " in <line>" unless it was a direct command
  1015                          inline:
  1016  1def a02800b7388520c8...	+LDD32 D_CURLIN,a0
  1017  1dfc 207217             	jsr tk_lnum
  1018  1dff f00b               	beq @r
  1019  1e01 20f00d             	jsr pstr
  1020  1e04 20696e2000         	!tx " in ",0
  1021  1e09 4cc90e             	jmp pint
  1022                          @r:
  1023  1e0c 60                 	rts
  1024                          
  1025                          errmsgs:
  1026  1e0d 53796e746178004f...	!tx "Syntax",0,"Out of memory",0,"Undefined line",0,"Type mismatch",0
  1027  1e3f 4f766572666c6f77...	!tx "Overflow",0,"Division by zero",0,"Illegal function call",0
  1028  1e6f 4e45585420776974...	!tx "NEXT without FOR",0,"RETURN without GOSUB",0,"Out of DATA",0
  1029  1ea1 4261642073756273...	!tx "Bad subscript",0,"Redimensioned array",0,"String too long",0
  1030  1ed3 43616e277420636f...	!tx "Can't continue",0,"Formula too complex",0,"WEND without WHILE",0
  1031  1f09 554e54494c207769...	!tx "UNTIL without REPEAT",0,"WHILE without WEND",0,"IF without ENDIF",0
  1032  1f42 5357495443482077...	!tx "SWITCH without ENDSWITCH",0,"Line too long",0,"Undefined function",0
  1033  1f7c 524553554d452077...	!tx "RESUME without",0,"Unprintable",0,"Illegal direct",0,"Undefined label",0,"Array not dimensioned",0
  1034  1fcc 4445462077697468...	!tx "DEF without END",0,"END FN without RETURN",0,"END PROC without PROC",0
  1035  2008 4e6f742061207061...	!tx "Not a packed program",0,"Packed by another BASIC version",0
  1036  203d 4261642066696c65...	!tx "Bad file number",0,"File not found",0,"Bad file mode",0,"File already open",0
  1037  207c 4465766963652049...	!tx "Device I/O error",0,"File already exists",0,"Disk full",0,"Input past end",0
  1038  20ba 4261642066696c65...	!tx "Bad file name",0,"Too many files",0,"Device unavailable",0,"Permission denied",0
  1039  20fc 50617468206e6f74...	!tx "Path not found",0
  1040                          
  1041                          ; the error numbers ERR gives (the GW-BASIC numbers where there is one), by error
  1042                          gwnum:
  1043  210b 0207080d060b0501...	!byte 2,7,8,13,6,11,5,1,3,4,9,10,15,17,16,30,31,29,32,33,23,18,20,0,12,8,35,36,37,38
  1044  2129 2728               	!byte 39,40
  1045  212b 34353637393a3d3e...	!byte 52,53,54,55,57,58,61,62,64,67,68,70,76
  1046                          
  1047                          ; Ctrl-Z: stop, remembering where for CONT
  1048                          do_break:
  1049  2138 205742             	jsr textback
  1050  213b 20e60d             	jsr col0
  1051  213e a06007b738c8c817...	+TSTD32 D_CALLFR
  1052  2147 f009               	beq @top
  1053  2149 202305             	jsr toplevel			; stopped inside an FN/PROC: no CONT
  1054  214c 209621             	jsr tk_break
  1055  214f 4cbe1d             	jmp tk_stop
  1056                          @top:
  1057  2152 a04000a5349738c8...	+STD32 a5,D_CONTPTR
  1058  215f a02800b7388520c8...	+LDD32 D_CURLIN,a0
  1059  216c a03c00a5209738c8...	+STD32 a0,D_CONTLIN
  1060  2179 207217             	jsr tk_lnum
  1061  217c d00c               	bne @p
  1062  217e a04000a900009738...	+CLRD32 D_CONTPTR		; can't continue a direct command
  1063                          @p:
  1064  218a 209621             	jsr tk_break
  1065  218d 20ef1d             	jsr inline
  1066  2190 20d30d             	jsr crlf
  1067  2193 4c3704             	jmp ready
  1068                          
  1069                          tk_break:
  1070  2196 20f00d             	jsr pstr
  1071  2199 427265616b00       	!tx "Break",0
  1072  219f 60                 	rts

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
    12  21a0 208d0f             	jsr peek
    13  21a3 a500               	lda d0
    14  21a5 29ff00             	and #$00ff
    15  21a8 60                 	rts
    16                          
    17                          ; A = the byte at A0, A0 + 1, Z set if it's 0
    18                          fl_getb:
    19  21a9 a720               	lda [a0]
    20  21ab e620d002e622       	+INC32 a0
    21  21b1 29ff00             	and #$00ff
    22  21b4 60                 	rts
    23                          
    24                          ; A0 to the next token outside strings: A = it, carry clear. carry set at the end of the
    25                          ; line, or at REM or '
    26                          fl_tok:
    27  21b5 20a921             	jsr fl_getb
    28  21b8 f01d               	beq @no
    29  21ba c92200             	cmp #34
    30  21bd d00c               	bne @t
    31                          @q:
    32  21bf 20a921             	jsr fl_getb
    33  21c2 f013               	beq @no
    34  21c4 c92200             	cmp #34
    35  21c7 d0f6               	bne @q
    36  21c9 80ea               	bra fl_tok
    37                          @t:
    38  21cb c98e00             	cmp #TK_REM
    39  21ce f007               	beq @no
    40  21d0 c9ac00             	cmp #TK_APOS
    41  21d3 f002               	beq @no
    42  21d5 18                 	clc
    43  21d6 60                 	rts
    44                          @no:
    45  21d7 38                 	sec
    46  21d8 60                 	rts
    47                          
    48                          ; t0 = the long at [A0],Y
    49                          fl_ld0:
    50  21d9 b720               	lda [a0],y
    51  21db 8540               	sta t0
    52  21dd c8                 	iny
    53  21de c8                 	iny
    54  21df b720               	lda [a0],y
    55  21e1 8542               	sta t0+2
    56  21e3 60                 	rts
    57                          
    58                          ; the long at [A0],Y = t0
    59                          fl_st0:
    60  21e4 a540               	lda t0
    61  21e6 9720               	sta [a0],y
    62  21e8 c8                 	iny
    63  21e9 c8                 	iny
    64  21ea a542               	lda t0+2
    65  21ec 9720               	sta [a0],y
    66  21ee 60                 	rts
    67                          
    68                          ; the long at [A2],Y to the pseudo register at X (a direct page address). Y + 4
    69                          fl_ldl:
    70  21ef b728               	lda [a2],y
    71  21f1 9500               	sta 0,x
    72  21f3 c8                 	iny
    73  21f4 c8                 	iny
    74  21f5 b728               	lda [a2],y
    75  21f7 9502               	sta 2,x
    76  21f9 c8                 	iny
    77  21fa c8                 	iny
    78  21fb 60                 	rts
    79                          
    80                          ; copy 16 bytes (fl_cpv) or A words (fl_cpn) in the block: from D_x (X) to D_y (Y)
    81                          fl_cpv:
    82  21fc a90800             	lda #8
    83                          fl_cpn:
    84  21ff 8540               	sta t0
    85                          @l:
    86  2201 5a                 	phy
    87  2202 9b                 	txy
    88  2203 b738               	lda [a6],y
    89  2205 7a                 	ply
    90  2206 9738               	sta [a6],y
    91  2208 e8                 	inx
    92  2209 e8                 	inx
    93  220a c8                 	iny
    94  220b c8                 	iny
    95  220c c640               	dec t0
    96  220e d0f1               	bne @l
    97  2210 60                 	rts
    98                          
    99                          ; A = the type of the innermost multi-line FN/PROC call (FN_TYPE), 0 if none. -> A0 frame
   100                          fl_calltype:
   101  2211 a06007b7388520c8...	+LDD32 D_CALLFR, a0
   102  221e 0520               	ora a0
   103  2220 f005               	beq @r
   104  2222 a0d001             	ldy #FN_TYPE
   105  2225 b720               	lda [a0],y
   106                          @r:
   107  2227 60                 	rts
   108                          
   109                          ; A0 = D_CSP, A1 = the top of the control stack
   110                          fl_csp:
   111  2228 a03000b7388520c8...	+LDD32 D_CSP, a0
   112  2235 18a5386900288524...	+LEAD D_CSTTOP, a1
   113  2244 60                 	rts
   114                          
   115                          ; A = the type of the frame on top of the control stack (A0), 0 (Z set) if it's empty
   116                          fl_toptype:
   117  2245 202822             	jsr fl_csp
   118                          ; A = the type of the frame at A0, 0 (Z set) if A0 is at the top (A1)
   119                          fl_type:
   120  2248 a522c526d004a520...	+CMP32 a1, a0
   121  2252 b003               	bcs @e
   122  2254 a720               	lda [a0]			; FR_TYPE
   123  2256 60                 	rts
   124                          @e:
   125  2257 a90000             	lda #0
   126  225a 60                 	rts
   127                          
   128                          ; A0 to the next frame
   129                          fl_skip:
   130  225b 18a5206934008520...	+ADDI32 FRAME, a0
   131  226a 60                 	rts
   132                          
   133                          ; drop the frame at A0 and everything above it: D_CSP = A0 + FRAME
   134                          fl_pop:
   135  226b 205b22             	jsr fl_skip
   136  226e a03000a5209738c8...	+STD32 a0, D_CSP
   137  227b 60                 	rts
   138                          
   139                          ; the frame at A0 -> D_CURLIN, A5, D_SLIF
   140                          fl_resume:
   141  227c a00800             	ldy #FR_LINE
   142  227f 20d921             	jsr fl_ld0
   143  2282 a02800a5409738c8...	+STD32 t0, D_CURLIN
   144  228f a00c00             	ldy #FR_TEXT
   145  2292 b720               	lda [a0],y
   146  2294 8534               	sta a5
   147  2296 c8                 	iny
   148  2297 c8                 	iny
   149  2298 b720               	lda [a0],y
   150  229a 8536               	sta a5+2
   151  229c a03000             	ldy #FR_SLIF
   152  229f b720               	lda [a0],y
   153  22a1 a05800e2209738c2...	+STDB D_SLIF
   154  22aa 60                 	rts
   155                          
   156                          ; push a frame of type A that comes back to A5 in this line -> A0
   157                          fl_pushf:
   158  22ab 48                 	pha
   159  22ac 20ed25             	jsr pushframe
   160  22af 68                 	pla
   161  22b0 8720               	sta [a0]			; FR_TYPE
   162  22b2 a02800b7388540c8...	+LDD32 D_CURLIN, t0
   163  22bf a00800             	ldy #FR_LINE
   164  22c2 20e421             	jsr fl_st0
   165  22c5 a5348540a5368542   	+MOV32 a5, t0
   166  22cd a00c00             	ldy #FR_TEXT
   167  22d0 20e421             	jsr fl_st0
   168  22d3 a05800b73829ff00   	+LDDB D_SLIF
   169  22db a03000             	ldy #FR_SLIF
   170  22de e220               	+A8
   171  22e0 9720               	sta [a0],y
   172  22e2 c220               	+A16
   173  22e4 60                 	rts
   174                          
   175                          ; Z set if FR_VAR of the frame at A0 is D7
   176                          fl_isvar:
   177  22e5 a00400             	ldy #FR_VAR
   178  22e8 b720               	lda [a0],y
   179  22ea c51c               	cmp d7
   180  22ec d006               	bne @r
   181  22ee c8                 	iny
   182  22ef c8                 	iny
   183  22f0 b720               	lda [a0],y
   184  22f2 c51e               	cmp d7+2
   185                          @r:
   186  22f4 60                 	rts
   187                          
   188                          ; start scanning statements: A0 = A5, A1 = D_CURLIN, D5 = 0 (nesting), past this statement
   189                          fl_scan0:
   190  22f5 a5348520a5368522   	+MOV32 a5, a0
   191  22fd a02800b7388524c8...	+LDD32 D_CURLIN, a1
   192  230a 6414               	stz d5
   193  230c 6416               	stz d5+2
   194  230e 4cfe0f             	jmp skipstmt
   195                          
   196                          ; the next statement (nextstmt), then its first byte (peeka0): A = it, carry clear.
   197                          ; carry set at the end of the program
   198                          fl_nextpk:
   199  2311 205010             	jsr nextstmt
   200  2314 300a               	bmi @e
   201  2316 208d10             	jsr peeka0
   202  2319 a500               	lda d0
   203  231b 29ff00             	and #$00ff
   204  231e 18                 	clc
   205  231f 60                 	rts
   206                          @e:
   207  2320 38                 	sec
   208  2321 60                 	rts
   209                          
   210                          ; carry on at A0 + 1 in line A1 (past the keyword found): after_stmt
   211                          fl_past:
   212  2322 e620d002e622       	+INC32 a0
   213  2328 202e23             	jsr fl_go
   214  232b 4c071b             	jmp after_stmt
   215                          
   216                          ; A5 = A0, D_CURLIN = A1, not in a one line IF
   217                          fl_go:
   218  232e a5208534a5228536   	+MOV32 a0, a5
   219  2336 a02800a5249738c8...	+STD32 a1, D_CURLIN
   220  2343 a05800e220a90097...	+CLRDB D_SLIF
   221  234e 60                 	rts
   222                          
   223                          ; RUN: clear everything, no CONT
   224                          fl_clr:
   225  234f 20b20c             	jsr clear_all
   226  2352 a04000a900009738...	+CLRD32 D_CONTPTR
   227  235e 60                 	rts
   228                          
   229                          ; ---------------------------------------------------------------- simple statements
   230                          
   231                          st_end:
   232  235f 20a021             	jsr fl_peek
   233  2362 c9c000             	cmp #TK_PROC
   234  2365 f017               	beq @proc
   235  2367 c9cc00             	cmp #TK_FN
   236  236a f026               	beq @fn
   237  236c a04000a900009738...	+CLRD32 D_CONTPTR
   238  2378 203e8e             	jsr closeall
   239  237b 4c3704             	jmp ready
   240                          @proc:
   241  237e e634d002e636       	+INC32 a5
   242  2384 201122             	jsr fl_calltype
   243  2387 c90200             	cmp #2
   244  238a f00c               	beq endcall
   245  238c a91d004c931c       	+ERROR E_EP
   246                          @fn:
   247  2392 a91c004c931c       	+ERROR E_EF			; an FN has to end with RETURN value
   248                          
   249                          ; the end of a multi-line FN/PROC: drop its control stack, back to ucall
   250                          endcall:
   251  2398 202822             	jsr fl_csp
   252                          @l:
   253  239b 204822             	jsr fl_type
   254  239e f017               	beq @r
   255  23a0 c90500             	cmp #F_CALL
   256  23a3 08                 	php
   257  23a4 205b22             	jsr fl_skip
   258  23a7 28                 	plp
   259  23a8 d0f1               	bne @l
   260  23aa a03000a5209738c8...	+STD32 a0, D_CSP
   261                          @r:
   262  23b7 a05407             	ldy #D_STMTSP
   263  23ba b738               	lda [a6],y
   264  23bc 1b                 	tcs
   265  23bd 60                 	rts
   266                          
   267                          st_stop:
   268  23be 4c3821             	jmp do_break
   269                          
   270                          st_new:
   271  23c1 20920c             	jsr do_new
   272  23c4 4c3704             	jmp ready
   273                          
   274                          st_clear:
   275  23c7 4cb20c             	jmp clear_all
   276                          
   277                          st_cont:
   278  23ca a04000b7388540c8...	+LDD32 D_CONTPTR, t0
   279  23d7 0540               	ora t0
   280  23d9 f03c               	beq @cn
   281  23db a5408534a5428536   	+MOV32 t0, a5
   282  23e3 a04000a900009738...	+CLRD32 D_CONTPTR
   283  23ef a03c00b7388540c8...	+LDD32 D_CONTLIN, t0
   284  23fc a02800a5409738c8...	+STD32 t0, D_CURLIN
   285  2409 a05800e220a90097...	+CLRDB D_SLIF
   286  2414 4ce619             	jmp newstmt
   287                          @cn:
   288  2417 a90d004c931c       	+ERROR E_CN
   289                          
   290                          st_rem:
   291  241d a5348520a5368522   	+MOV32 a5, a0
   292  2425 204010             	jsr skipeol
   293  2428 800b               	bra fl_seta5
   294                          
   295                          st_data:
   296  242a a5348520a5368522   	+MOV32 a5, a0
   297  2432 20fe0f             	jsr skipstmt
   298                          fl_seta5:
   299  2435 a5208534a5228536   	+MOV32 a0, a5
   300  243d 60                 	rts
   301                          
   302                          st_monitor:
   303  243e 5c03001c           	jml $1c0003
   304                          
   305                          st_tron:
   306  2442 a9ff00             	lda #$ff
   307  2445 a05900e2209738c2...	+STDB D_TRACE
   308  244e 60                 	rts
   309                          st_troff:
   310  244f a05900e220a90097...	+CLRDB D_TRACE
   311  245a 60                 	rts
   312                          
   313                          st_randomize:
   314  245b 20a021             	jsr fl_peek			; the random numbers come from the machine: nothing to seed
   315  245e f008               	beq @r
   316  2460 c93a00             	cmp #':'
   317  2463 f003               	beq @r
   318  2465 4c983b             	jmp eval
   319                          @r:
   320  2468 60                 	rts
   321                          
   322                          st_cls:
   323  2469 e220               	+A8
   324  246b a920               	lda #' '
   325  246d 8f12fc1b           	sta IO_CON_CHAROUT
   326  2471 a500               	lda d0
   327  2473 8f10fc1b           	sta IO_CON_CLS
   328  2477 a900               	lda #0
   329  2479 8f14fc1b           	sta IO_CON_CURSORH
   330  247d 8f15fc1b           	sta IO_CON_CURSORV
   331  2481 c220               	+A16
   332  2483 60                 	rts
   333                          
   334                          ; D0 = 1, D1 = 2: gargs
   335                          fl_g12:
   336  2484 a90100             	lda #1
   337  2487 8500               	sta d0
   338  2489 6402               	stz d0+2
   339  248b 1a                 	inc
   340  248c 8504               	sta d1
   341  248e 6406               	stz d1+2
   342  2490 4ca241             	jmp gargs
   343                          
   344                          ; D1 must be below 16
   345                          fl_lt16:
   346  2493 a506               	lda d1+2
   347  2495 d008               	bne fl_fc
   348  2497 a504               	lda d1
   349  2499 c91000             	cmp #16
   350  249c b001               	bcs fl_fc
   351  249e 60                 	rts
   352                          
   353                          fl_fc:
   354  249f a906004c931c       	+ERROR E_FC
   355                          
   356                          ; LOCATE(column, row) or LOCATE(row): move the text cursor (0 based)
   357                          st_locate:
   358  24a5 208424             	jsr fl_g12
   359  24a8 a0c001b738850cc8...	+LDD32 D_GARG, d3		; column
   360  24b5 a0c401b7388508c8...	+LDD32 D_GARG+4, d2		; row
   361  24c2 a0e001b738         	+LDD D_GCNT
   362  24c7 c90100             	cmp #1
   363  24ca d00c               	bne @chk
   364  24cc a50c8508a50e850a   	+MOV32 d3, d2			; just a row: column 0
   365  24d4 640c640e           	+CLR32 d3
   366                          @chk:
   367  24d8 a25000             	ldx #80
   368  24db a02200             	ldy #34
   369  24de e220               	+A8
   370  24e0 af20fc1b           	lda IO_VIDMODE
   371  24e4 c909               	cmp #9
   372  24e6 c220               	+A16
   373  24e8 f006               	beq @s
   374  24ea a22800             	ldx #40
   375  24ed a01100             	ldy #17
   376                          @s:
   377  24f0 8640               	stx t0
   378  24f2 8444               	sty t1
   379  24f4 a50e               	lda d3+2
   380  24f6 050a               	ora d2+2
   381  24f8 d0a5               	bne fl_fc
   382  24fa a50c               	lda d3
   383  24fc c540               	cmp t0
   384  24fe b09f               	bcs fl_fc
   385  2500 a508               	lda d2
   386  2502 c544               	cmp t1
   387  2504 b099               	bcs fl_fc
   388  2506 e220               	+A8
   389  2508 a50c               	lda d3
   390  250a 8f14fc1b           	sta IO_CON_CURSORH
   391  250e a508               	lda d2
   392  2510 8f15fc1b           	sta IO_CON_CURSORV
   393  2514 c220               	+A16
   394  2516 60                 	rts
   395                          
   396                          ; COLOR(foreground [, background]): text colors, 0-15
   397                          st_color:
   398  2517 208424             	jsr fl_g12
   399  251a a0c001b7388504c8...	+LDD32 D_GARG, d1
   400  2527 209324             	jsr fl_lt16
   401  252a e220               	+A8
   402  252c af11fc1b           	lda IO_CON_COLOR
   403  2530 c220               	+A16
   404  2532 29f000             	and #$f0
   405  2535 0504               	ora d1
   406  2537 8508               	sta d2
   407  2539 a0e001b738         	+LDD D_GCNT
   408  253e c90200             	cmp #2
   409  2541 d021               	bne @set
   410  2543 a0c401b7388504c8...	+LDD32 D_GARG+4, d1
   411  2550 209324             	jsr fl_lt16
   412  2553 a504               	lda d1
   413  2555 0a                 	asl
   414  2556 0a                 	asl
   415  2557 0a                 	asl
   416  2558 0a                 	asl
   417  2559 8540               	sta t0
   418  255b a508               	lda d2
   419  255d 290f00             	and #$0f
   420  2560 0540               	ora t0
   421  2562 8508               	sta d2
   422                          @set:
   423  2564 e220               	+A8
   424  2566 a508               	lda d2
   425  2568 8f11fc1b           	sta IO_CON_COLOR
   426  256c c220               	+A16
   427  256e 60                 	rts
   428                          
   429                          ; POKE address, byte
   430                          st_poke:
   431  256f 20e37f             	jsr evaladdr
   432  2572 d406d404           	+PUSH32 d1
   433  2576 a92c008500209e0f   	+EXPECT ','
   434  257e 20ed7f             	jsr evalbyte
   435  2581 688520688522       	+POP32 a0
   436  2587 e220               	+A8
   437  2589 a504               	lda d1
   438  258b 8720               	sta [a0]
   439  258d c220               	+A16
   440  258f 60                 	rts
   441                          
   442                          ; CALL address [, D0 [, D1 ...]]
   443                          st_call:
   444  2590 20e885             	jsr docall
   445  2593 60                 	rts
   446                          
   447                          ; ---------------------------------------------------------------- RUN, GOTO, GOSUB, ON
   448                          
   449                          st_run:
   450  2594 20a021             	jsr fl_peek
   451  2597 20e10f             	jsr isjump
   452  259a b013               	bcs @top
   453  259c 20d405             	jsr jumpline
   454  259f d402d400           	+PUSH32 d0
   455  25a3 204f23             	jsr fl_clr
   456  25a6 688500688502       	+POP32 d0
   457  25ac 4c7e1c             	jmp goline
   458                          @top:
   459  25af 204f23             	jsr fl_clr
   460  25b2 18a5386900408520...	+LEAD D_SIZE, a0
   461  25c1 a720               	lda [a0]
   462  25c3 f006               	beq @r
   463  25c5 202d1c             	jsr enterline
   464  25c8 4ce619             	jmp newstmt
   465                          @r:
   466  25cb 4c3704             	jmp ready
   467                          
   468                          st_goto:
   469  25ce 20d405             	jsr jumpline
   470  25d1 4c7e1c             	jmp goline
   471                          
   472                          st_gosub:
   473  25d4 20d405             	jsr jumpline
   474  25d7 d402d400           	+PUSH32 d0
   475  25db 20e725             	jsr gosubframe
   476  25de 688500688502       	+POP32 d0
   477  25e4 4c7e1c             	jmp goline
   478                          
   479                          ; push a GOSUB frame returning to A5
   480                          gosubframe:
   481  25e7 a90200             	lda #F_GOSUB
   482  25ea 4cab22             	jmp fl_pushf
   483                          
   484                          ; make room for a frame on the control stack -> A0
   485                          pushframe:
   486  25ed a03000b7388520c8...	+LDD32 D_CSP, a0
   487  25fa 38a520e934008520...	+SUBI32 FRAME, a0
   488  2609 18a5386900088524...	+LEAD D_CSTBOT, a1
   489  2618 a522c526d004a520...	+CMP32 a1, a0
   490  2622 900e               	bcc @om
   491  2624 a03000a5209738c8...	+STD32 a0, D_CSP
   492  2631 60                 	rts
   493                          @om:
   494  2632 a901004c931c       	+ERROR E_OM
   495                          
   496                          st_return:
   497  2638 20a021             	jsr fl_peek			; RETURN value: the end of an FN
   498  263b f018               	beq @g
   499  263d c93a00             	cmp #':'
   500  2640 f013               	beq @g
   501  2642 c9a200             	cmp #TK_ELSE
   502  2645 f00e               	beq @g
   503  2647 201122             	jsr fl_calltype
   504  264a c90100             	cmp #1
   505  264d d026               	bne @rg
   506  264f 20983b             	jsr eval
   507  2652 4c9823             	jmp endcall
   508                          @g:
   509  2655 202822             	jsr fl_csp
   510                          @l:
   511  2658 204822             	jsr fl_type
   512  265b f018               	beq @rg
   513  265d c90200             	cmp #F_GOSUB
   514  2660 f00a               	beq @f
   515  2662 c90500             	cmp #F_CALL
   516  2665 f00e               	beq @rg
   517  2667 205b22             	jsr fl_skip
   518  266a 80ec               	bra @l
   519                          @f:
   520  266c 207c22             	jsr fl_resume
   521  266f 206b22             	jsr fl_pop
   522  2672 4c071b             	jmp after_stmt
   523                          @rg:
   524  2675 a908004c931c       	+ERROR E_RG
   525                          
   526                          ; ON expr GOTO/GOSUB line, line, ...
   527                          st_on:
   528  267b 20a021             	jsr fl_peek
   529  267e c9bc00             	cmp #TK_ERROR
   530  2681 d003               	bne @ne
   531  2683 4c0059             	jmp st_onerror
   532                          @ne:
   533  2686 20ce7f             	jsr evalint
   534  2689 a504851ca506851e   	+MOV32 d1, d7			; the choice (only the low long matters if the high is 0)
   535  2691 a5000502           	+TST32 d0
   536  2695 f004               	beq @k
   537  2697 641c641e           	+CLR32 d7			; way out of range: nothing chosen
   538                          @k:
   539  269b 20a021             	jsr fl_peek
   540  269e 8518               	sta d6
   541  26a0 c98800             	cmp #TK_GOTO
   542  26a3 f00b               	beq @ok
   543  26a5 c98c00             	cmp #TK_GOSUB
   544  26a8 f006               	beq @ok
   545  26aa a900004c931c       	+ERROR E_SN
   546                          @ok:
   547  26b0 e634d002e636       	+INC32 a5
   548  26b6 64146416           	+CLR32 d5			; the line chosen, if any
   549  26ba 6410               	stz d4				; found one
   550                          @l:
   551  26bc 20d405             	jsr jumpline
   552  26bf a51cd002c61ec61c   	+DEC32 d7
   553  26c7 a51c051e           	+TST32 d7
   554  26cb d00a               	bne @n
   555  26cd a5008514a5028516   	+MOV32 d0, d5
   556  26d5 e610               	inc d4
   557                          @n:
   558  26d7 20a021             	jsr fl_peek
   559  26da c92c00             	cmp #','
   560  26dd d008               	bne @e
   561  26df e634d002e636       	+INC32 a5
   562  26e5 80d5               	bra @l
   563                          @e:
   564  26e7 a510               	lda d4
   565  26e9 f01f               	beq @r
   566  26eb a518               	lda d6
   567  26ed c98c00             	cmp #TK_GOSUB
   568  26f0 d00d               	bne @g
   569  26f2 d416d414           	+PUSH32 d5
   570  26f6 20e725             	jsr gosubframe
   571  26f9 688514688516       	+POP32 d5
   572                          @g:
   573  26ff a5148500a5168502   	+MOV32 d5, d0
   574  2707 4c7e1c             	jmp goline
   575                          @r:
   576  270a 60                 	rts
   577                          
   578                          ; ---------------------------------------------------------------- IF, ELSE, ENDIF
   579                          
   580                          ; IF cond THEN stmts [ELSE stmts]      on one line
   581                          ; IF cond THEN line [ELSE line]
   582                          ; IF cond GOTO line [ELSE ...]
   583                          ; IF cond THEN                         with nothing after THEN: a block, up to ENDIF,
   584                          ;   ... [ELSE ...] ENDIF               with an optional ELSE on a line of its own
   585                          st_if:
   586  270b 200580             	jsr evaltruth
   587  270e a500               	lda d0
   588  2710 0502               	ora d0+2
   589  2712 851c               	sta d7				; not 0 if true
   590  2714 20a021             	jsr fl_peek
   591  2717 c98800             	cmp #TK_GOTO
   592  271a f038               	beq @goto
   593  271c c9c100             	cmp #TK_THEN
   594  271f f006               	beq @then
   595  2721 a900004c931c       	+ERROR E_SN
   596                          @then:
   597  2727 e634d002e636       	+INC32 a5
   598  272d 20a021             	jsr fl_peek
   599  2730 f032               	beq @block
   600  2732 c98e00             	cmp #TK_REM
   601  2735 f02d               	beq @block
   602  2737 c9ac00             	cmp #TK_APOS
   603  273a f028               	beq @block
   604  273c a51c               	lda d7
   605  273e f03d               	beq @false
   606  2740 20e10f             	jsr isjump
   607  2743 9019               	bcc @jl
   608  2745 a9ff00             	lda #$ff			; THEN statements
   609  2748 a05800e2209738c2...	+STDB D_SLIF
   610  2751 4ce619             	jmp newstmt
   611                          @goto:
   612  2754 e634d002e636       	+INC32 a5
   613  275a a51c               	lda d7
   614  275c f01f               	beq @false
   615                          @jl:
   616  275e 20d405             	jsr jumpline
   617  2761 4c7e1c             	jmp goline
   618                          @block:
   619  2764 a51c               	lda d7
   620  2766 f00e               	beq @bfalse
   621  2768 a5348520a5368522   	+MOV32 a5, a0			; true: on to the next line
   622  2770 204010             	jsr skipeol
   623  2773 4c3524             	jmp fl_seta5
   624                          @bfalse:
   625  2776 6418               	stz d6				; find ELSE or ENDIF
   626  2778 641a               	stz d6+2
   627  277a 4cd327             	jmp skipblock
   628                          @false:
   629                          	; find this IF's ELSE on the same line (IFs nested on the line have their own ELSEs)
   630  277d a5348520a5368522   	+MOV32 a5, a0
   631  2785 6404               	stz d1
   632                          @fl:
   633  2787 20b521             	jsr fl_tok
   634  278a b025               	bcs @none
   635  278c c98a00             	cmp #TK_IF
   636  278f d004               	bne @fe
   637  2791 e604               	inc d1
   638  2793 80f2               	bra @fl
   639                          @fe:
   640  2795 c9a200             	cmp #TK_ELSE
   641  2798 d0ed               	bne @fl
   642  279a c604               	dec d1
   643  279c 10e9               	bpl @fl
   644  279e a5208534a5228536   	+MOV32 a0, a5			; after the ELSE
   645  27a6 20a021             	jsr fl_peek
   646  27a9 20e10f             	jsr isjump
   647  27ac 90b0               	bcc @jl
   648  27ae 4ce619             	jmp newstmt
   649                          @none:
   650  27b1 4cf91b             	jmp nextline
   651                          
   652                          ; ELSE reached by running: the end of a THEN part
   653                          st_else:
   654  27b4 a05800b73829ff00   	+LDDB D_SLIF
   655  27bc f00e               	beq @block
   656  27be a05800e220a90097...	+CLRDB D_SLIF
   657  27c9 4cf91b             	jmp nextline
   658                          @block:
   659  27cc a90100             	lda #1				; find ENDIF
   660  27cf 8518               	sta d6
   661  27d1 641a               	stz d6+2
   662                          	; fall into skipblock
   663                          
   664                          ; skip the rest of an IF block from A5: D6 = 0 to stop after ELSE or ENDIF, 1 for ENDIF only
   665                          skipblock:
   666  27d3 20f522             	jsr fl_scan0
   667                          @l:
   668  27d6 201123             	jsr fl_nextpk
   669  27d9 b078               	bcs @if
   670  27db c98a00             	cmp #TK_IF
   671  27de f04d               	beq @nif
   672  27e0 c9a300             	cmp #TK_ENDIF
   673  27e3 f054               	beq @end
   674  27e5 c9a200             	cmp #TK_ELSE
   675  27e8 f05d               	beq @else
   676  27ea c9bd00             	cmp #TK_ELSEIF
   677  27ed f005               	beq @elseif
   678                          @sk:
   679  27ef 20fe0f             	jsr skipstmt
   680  27f2 80e2               	bra @l
   681                          @elseif:
   682  27f4 a514               	lda d5
   683  27f6 0518               	ora d6
   684  27f8 d045               	bne @sk1
   685                          	; test it: true runs this part, false keeps looking
   686  27fa 205928             	jsr fl_past1
   687  27fd 200580             	jsr evaltruth
   688  2800 a500               	lda d0
   689  2802 0502               	ora d0+2
   690  2804 851c               	sta d7
   691  2806 20a021             	jsr fl_peek
   692  2809 c9c100             	cmp #TK_THEN
   693  280c d006               	bne @et
   694  280e e634d002e636       	+INC32 a5
   695                          @et:
   696  2814 a05800e220a90097...	+CLRDB D_SLIF
   697  281f a51c               	lda d7
   698  2821 f003               	beq @ef
   699  2823 4ce619             	jmp newstmt
   700                          @ef:
   701  2826 6418               	stz d6
   702  2828 20f522             	jsr fl_scan0			; (A0 = A5, A1 = the line, D5 = 0, skipstmt)
   703  282b 80a9               	bra @l
   704                          @nif:
   705  282d 206228             	jsr isblockif
   706  2830 d002               	bne @nb
   707  2832 e614               	inc d5
   708                          @nb:
   709  2834 204010             	jsr skipeol
   710  2837 809d               	bra @l
   711                          @end:
   712  2839 c614               	dec d5
   713  283b 1002               	bpl @sk1
   714  283d 800e               	bra @fd				; found: carry on after ENDIF
   715                          @sk1:
   716  283f e620d002e622       	+INC32 a0
   717  2845 80a8               	bra @sk
   718                          @else:
   719  2847 a514               	lda d5
   720  2849 0518               	ora d6
   721  284b d0f2               	bne @sk1
   722                          @fd:
   723  284d 205928             	jsr fl_past1
   724  2850 4ce619             	jmp newstmt
   725                          @if:
   726  2853 a912004c931c       	+ERROR E_IF
   727                          
   728                          ; A5 = A0 + 1, D_CURLIN = A1, not in a one line IF
   729                          fl_past1:
   730  2859 e620d002e622       	+INC32 a0
   731  285f 4c2e23             	jmp fl_go
   732                          
   733                          ; is the IF at A0 the start of a block (nothing after its THEN)? Z set if so. keeps A0
   734                          isblockif:
   735  2862 a5208528a522852a   	+MOV32 a0, a2
   736                          @l:
   737  286a 20b521             	jsr fl_tok
   738  286d b019               	bcs @no
   739  286f c9c100             	cmp #TK_THEN
   740  2872 d0f6               	bne @l
   741                          @s:
   742  2874 20a921             	jsr fl_getb
   743  2877 f014               	beq @yes
   744  2879 c92000             	cmp #' '
   745  287c f0f6               	beq @s
   746  287e c98e00             	cmp #TK_REM
   747  2881 f00a               	beq @yes
   748  2883 c9ac00             	cmp #TK_APOS
   749  2886 f005               	beq @yes
   750                          @no:
   751  2888 a20100             	ldx #1
   752  288b 8003               	bra @r
   753                          @yes:
   754  288d a20000             	ldx #0
   755                          @r:
   756  2890 a5288520a52a8522   	+MOV32 a2, a0
   757  2898 6402               	stz d0+2
   758  289a 8600               	stx d0
   759  289c 8a                 	txa
   760  289d 60                 	rts
   761                          
   762                          st_endif:
   763                          st_endsw:
   764  289e 60                 	rts
   765                          
   766                          ; ---------------------------------------------------------------- WHILE, REPEAT
   767                          
   768                          st_while:
   769  289f 200580             	jsr evaltruth
   770  28a2 a500               	lda d0
   771  28a4 0502               	ora d0+2
   772  28a6 f01f               	beq @skip
   773                          	; true: push a frame that comes back to this WHILE, unless it's already there
   774  28a8 20f728             	jsr fl_topwh
   775  28ab f019               	beq @r
   776  28ad a90300             	lda #F_WHILE
   777  28b0 20ab22             	jsr fl_pushf
   778  28b3 a02c00b7388540c8...	+LDD32 D_STMT, t0
   779  28c0 a00c00             	ldy #FR_TEXT
   780  28c3 4ce421             	jmp fl_st0
   781                          @r:
   782  28c6 60                 	rts
   783                          @skip:
   784                          	; false: drop this WHILE's frame if it's on top, then go past the matching WEND
   785  28c7 20f728             	jsr fl_topwh
   786  28ca d003               	bne @s
   787  28cc 206b22             	jsr fl_pop
   788                          @s:
   789  28cf 20f522             	jsr fl_scan0
   790                          @l:
   791  28d2 201123             	jsr fl_nextpk
   792  28d5 b01a               	bcs @wh
   793  28d7 c99a00             	cmp #TK_WHILE
   794  28da d004               	bne @w
   795  28dc e614               	inc d5
   796  28de 800c               	bra @n
   797                          @w:
   798  28e0 c99b00             	cmp #TK_WEND
   799  28e3 d007               	bne @n
   800  28e5 c614               	dec d5
   801  28e7 1003               	bpl @n
   802  28e9 4c2223             	jmp fl_past
   803                          @n:
   804  28ec 20fe0f             	jsr skipstmt
   805  28ef 80e1               	bra @l
   806                          @wh:
   807  28f1 a911004c931c       	+ERROR E_WH
   808                          
   809                          ; Z set if the frame on top of the control stack (A0) is this WHILE's (FR_TEXT = D_STMT)
   810                          fl_topwh:
   811  28f7 204522             	jsr fl_toptype
   812  28fa c90300             	cmp #F_WHILE
   813  28fd d01c               	bne @r
   814  28ff a02c00b7388540c8...	+LDD32 D_STMT, t0
   815  290c a00c00             	ldy #FR_TEXT
   816  290f b720               	lda [a0],y
   817  2911 c540               	cmp t0
   818  2913 d006               	bne @r
   819  2915 c8                 	iny
   820  2916 c8                 	iny
   821  2917 b720               	lda [a0],y
   822  2919 c542               	cmp t0+2
   823                          @r:
   824  291b 60                 	rts
   825                          
   826                          ; WEND: back to the WHILE, which tests again
   827                          st_wend:
   828  291c 204522             	jsr fl_toptype
   829  291f c90300             	cmp #F_WHILE
   830  2922 d006               	bne @ww
   831  2924 207c22             	jsr fl_resume
   832  2927 4ce619             	jmp newstmt
   833                          @ww:
   834  292a a90f004c931c       	+ERROR E_WW
   835                          
   836                          st_repeat:
   837  2930 a90400             	lda #F_REPEAT
   838  2933 4cab22             	jmp fl_pushf
   839                          
   840                          st_until:
   841  2936 204522             	jsr fl_toptype
   842  2939 c90400             	cmp #F_REPEAT
   843  293c d01f               	bne @ur
   844  293e 200580             	jsr evaltruth
   845  2941 a03000b7388520c8...	+LDD32 D_CSP, a0
   846  294e a500               	lda d0
   847  2950 0502               	ora d0+2
   848  2952 f003               	beq @again
   849  2954 4c6b22             	jmp fl_pop
   850                          @again:
   851  2957 207c22             	jsr fl_resume
   852  295a 4ce619             	jmp newstmt
   853                          @ur:
   854  295d a910004c931c       	+ERROR E_UR
   855                          
   856                          ; ---------------------------------------------------------------- SWITCH
   857                          
   858                          ; SWITCH expr
   859                          ; CASE value [, value ...]     (statements for the case; the next CASE/DEFAULT ends them)
   860                          ; DEFAULT                      (statements when no CASE matches)
   861                          ; ENDSWITCH
   862                          st_switch:
   863  2963 20983b             	jsr eval
   864  2966 a28000             	ldx #D_VA
   865  2969 a0c000             	ldy #D_SWVAL
   866  296c 20fc21             	jsr fl_cpv
   867  296f a05000a900009738...	+CLRD32 D_SWDEFP
   868  297b 20f522             	jsr fl_scan0
   869                          @l:
   870  297e 201123             	jsr fl_nextpk
   871  2981 9006               	bcc @c
   872  2983 a913004c931c       	+ERROR E_SW
   873                          @c:
   874  2989 c99e00             	cmp #TK_SWITCH
   875  298c f018               	beq @nest
   876  298e c9a100             	cmp #TK_ENDSWITCH
   877  2991 f017               	beq @endsw
   878  2993 a614               	ldx d5
   879  2995 d00a               	bne @n
   880  2997 c9a000             	cmp #TK_DEFAULT
   881  299a f04c               	beq @def
   882  299c c99f00             	cmp #TK_CASE
   883  299f f07c               	beq @case
   884                          @n:
   885  29a1 20fe0f             	jsr skipstmt
   886  29a4 80d8               	bra @l
   887                          @nest:
   888  29a6 e614               	inc d5
   889  29a8 80f7               	bra @n
   890                          @endsw:
   891  29aa c614               	dec d5
   892  29ac 1032               	bpl @n1
   893                          	; no CASE matched
   894  29ae a05000b7388540c8...	+LDD32 D_SWDEFP, t0
   895  29bb 0540               	ora t0
   896  29bd f01b               	beq @past
   897  29bf a5408520a5428522   	+MOV32 t0, a0
   898  29c7 a05400b7388524c8...	+LDD32 D_SWDEFL, a1
   899  29d4 202e23             	jsr fl_go
   900  29d7 4ce619             	jmp newstmt
   901                          @past:
   902  29da 205928             	jsr fl_past1
   903  29dd 4ce619             	jmp newstmt
   904                          @n1:
   905  29e0 e620d002e622       	+INC32 a0
   906  29e6 80b9               	bra @n
   907                          @def:
   908  29e8 a05000b738c8c817...	+TSTD32 D_SWDEFP
   909  29f1 d0ed               	bne @n1
   910  29f3 a5208540a5228542   	+MOV32 a0, t0
   911  29fb e640d002e642       	+INC32 t0
   912  2a01 a05000a5409738c8...	+STD32 t0, D_SWDEFP
   913  2a0e a05400a5249738c8...	+STD32 a1, D_SWDEFL
   914  2a1b 80c3               	bra @n1
   915                          @case:
   916  2a1d a5208534a5228536   	+MOV32 a0, a5
   917  2a25 e634d002e636       	+INC32 a5
   918  2a2b a02800a5249738c8...	+STD32 a1, D_CURLIN		; for errors in the values
   919                          @cl:
   920  2a38 20983b             	jsr eval
   921  2a3b a2c000             	ldx #D_SWVAL
   922  2a3e a09000             	ldy #D_VB
   923  2a41 20fc21             	jsr fl_cpv
   924  2a44 a91100             	lda #OP_EQ
   925  2a47 8500               	sta d0
   926  2a49 6402               	stz d0+2
   927  2a4b 207b3f             	jsr binop
   928  2a4e a08800b738c8c817...	+TSTD32 D_VA+8
   929  2a57 d02a               	bne @match
   930  2a59 20a021             	jsr fl_peek
   931  2a5c c92c00             	cmp #','
   932  2a5f d008               	bne @cn
   933  2a61 e634d002e636       	+INC32 a5
   934  2a67 80cf               	bra @cl
   935                          @cn:
   936  2a69 a5348520a5368522   	+MOV32 a5, a0
   937  2a71 a02800b7388524c8...	+LDD32 D_CURLIN, a1
   938  2a7e 6414               	stz d5
   939  2a80 821eff             	brl @n
   940                          @match:
   941  2a83 a5348520a5368522   	+MOV32 a5, a0
   942  2a8b 20fe0f             	jsr skipstmt			; past the rest of the values
   943  2a8e a5208534a5228536   	+MOV32 a0, a5
   944  2a96 a05800e220a90097...	+CLRDB D_SLIF
   945  2aa1 4ce619             	jmp newstmt
   946                          
   947                          ; CASE or DEFAULT reached by running: the end of a case. Go past ENDSWITCH
   948                          st_case:
   949  2aa4 20f522             	jsr fl_scan0
   950                          @l:
   951  2aa7 201123             	jsr fl_nextpk
   952  2aaa b01a               	bcs @sw
   953  2aac c99e00             	cmp #TK_SWITCH
   954  2aaf d004               	bne @e
   955  2ab1 e614               	inc d5
   956  2ab3 800c               	bra @n
   957                          @e:
   958  2ab5 c9a100             	cmp #TK_ENDSWITCH
   959  2ab8 d007               	bne @n
   960  2aba c614               	dec d5
   961  2abc 1003               	bpl @n
   962  2abe 4c2223             	jmp fl_past
   963                          @n:
   964  2ac1 20fe0f             	jsr skipstmt
   965  2ac4 80e1               	bra @l
   966                          @sw:
   967  2ac6 a913004c931c       	+ERROR E_SW
   968                          
   969                          ; ---------------------------------------------------------------- FOR, NEXT
   970                          
   971                          st_for:
   972  2acc 201335             	jsr getname
   973  2acf a73429ff00         	+GETC a5
   974  2ad4 c92800             	cmp #'('
   975  2ad7 f04e               	beq @sn
   976  2ad9 a51c               	lda d7
   977  2adb c90400             	cmp #K_STR
   978  2ade d006               	bne @nt
   979  2ae0 a903004c931c       	+ERROR E_TM
   980                          @nt:
   981  2ae6 20c336             	jsr scalar			; -> A1
   982  2ae9 a04800a5249738c8...	+STD32 a1, D_FORVAR
   983  2af6 a51c               	lda d7
   984  2af8 a05c009738         	+STD D_FORKIND
   985  2afd a93d008500209e0f   	+EXPECT '='
   986  2b05 20ac7f             	jsr evalnum
   987  2b08 a04800b7388524c8...	+LDD32 D_FORVAR, a1
   988  2b15 a05c00b738         	+LDD D_FORKIND
   989  2b1a 851c               	sta d7
   990  2b1c 209b3a             	jsr assign
   991  2b1f 20a021             	jsr fl_peek
   992  2b22 c9c200             	cmp #TK_TO
   993  2b25 f006               	beq @to
   994                          @sn:
   995  2b27 a900004c931c       	+ERROR E_SN
   996                          @to:
   997  2b2d e634d002e636       	+INC32 a5
   998  2b33 20ac7f             	jsr evalnum
   999  2b36 20ed2b             	jsr forconv
  1000  2b39 a28000             	ldx #D_VA
  1001  2b3c a0d000             	ldy #D_FORLIM
  1002  2b3f 20fc21             	jsr fl_cpv
  1003  2b42 20a021             	jsr fl_peek
  1004  2b45 c9c300             	cmp #TK_STEP
  1005  2b48 d00b               	bne @one
  1006  2b4a e634d002e636       	+INC32 a5
  1007  2b50 20ac7f             	jsr evalnum
  1008  2b53 8028               	bra @st
  1009                          @one:
  1010  2b55 a90100             	lda #T_INT
  1011  2b58 a080009738         	+STD D_VA
  1012  2b5d a08400a900009738...	+CLRD32 D_VA+4
  1013  2b69 a08800a900009738...	+CLRD32 D_VA+8
  1014  2b75 a90100             	lda #1
  1015  2b78 a088009738         	+STD D_VA+8
  1016                          @st:
  1017  2b7d 20ed2b             	jsr forconv
  1018  2b80 a28000             	ldx #D_VA
  1019  2b83 a0e000             	ldy #D_FORSTEP
  1020  2b86 20fc21             	jsr fl_cpv
  1021                          	; a FOR for the same variable that's still on the stack goes, with everything above it
  1022  2b89 202822             	jsr fl_csp
  1023  2b8c a04800b738851cc8...	+LDD32 D_FORVAR, d7
  1024                          @fl:
  1025  2b99 204822             	jsr fl_type
  1026  2b9c f019               	beq @push
  1027  2b9e c90500             	cmp #F_CALL
  1028  2ba1 f014               	beq @push
  1029  2ba3 c90100             	cmp #F_FOR
  1030  2ba6 d00a               	bne @fn
  1031  2ba8 20e522             	jsr fl_isvar
  1032  2bab d005               	bne @fn
  1033  2bad 206b22             	jsr fl_pop
  1034  2bb0 8005               	bra @push
  1035                          @fn:
  1036  2bb2 205b22             	jsr fl_skip
  1037  2bb5 80e2               	bra @fl
  1038                          @push:
  1039  2bb7 a90100             	lda #F_FOR
  1040  2bba 20ab22             	jsr fl_pushf
  1041  2bbd a05c00b738         	+LDD D_FORKIND
  1042  2bc2 a00200             	ldy #FR_KIND
  1043  2bc5 9720               	sta [a0],y
  1044  2bc7 a04800b7388540c8...	+LDD32 D_FORVAR, t0
  1045  2bd4 a00400             	ldy #FR_VAR
  1046  2bd7 20e421             	jsr fl_st0
  1047  2bda 38                 	sec				; limit and step (they're next to each other)
  1048  2bdb a520               	lda a0
  1049  2bdd e538               	sbc a6
  1050  2bdf 18                 	clc
  1051  2be0 691000             	adc #FR_LIMIT
  1052  2be3 a8                 	tay
  1053  2be4 a2d000             	ldx #D_FORLIM
  1054  2be7 a91000             	lda #16
  1055  2bea 4cff21             	jmp fl_cpn
  1056                          
  1057                          ; the FOR limit or step in VA to the type of the loop variable
  1058                          forconv:
  1059  2bed 18a5386980008520...	+LEAD D_VA, a0
  1060  2bfc a05c00b738         	+LDD D_FORKIND
  1061  2c01 c90300             	cmp #K_FLT
  1062  2c04 d003               	bne @i
  1063  2c06 4cf074             	jmp toflt
  1064                          @i:
  1065  2c09 4c9874             	jmp toint
  1066                          
  1067                          st_next:
  1068  2c0c 641c641e           	+CLR32 d7			; variable address, 0 = any
  1069  2c10 20a021             	jsr fl_peek
  1070  2c13 20b90f             	jsr isalpha
  1071  2c16 b017               	bcs @find
  1072  2c18 201335             	jsr getname
  1073  2c1b 20f035             	jsr findvar
  1074  2c1e a5200522           	+TST32 a0
  1075  2c22 f034               	beq @nf
  1076  2c24 209e36             	jsr vardata
  1077  2c27 a524851ca526851e   	+MOV32 a1, d7
  1078                          @find:
  1079  2c2f 202822             	jsr fl_csp
  1080                          @l:
  1081  2c32 204822             	jsr fl_type
  1082  2c35 f021               	beq @nf
  1083  2c37 c90100             	cmp #F_FOR
  1084  2c3a d00b               	bne @skip
  1085  2c3c a51c051e           	+TST32 d7
  1086  2c40 f01c               	beq @found
  1087  2c42 20e522             	jsr fl_isvar
  1088  2c45 f017               	beq @found
  1089                          @skip:
  1090  2c47 a720               	lda [a0]
  1091  2c49 c90200             	cmp #F_GOSUB
  1092  2c4c f00a               	beq @nf
  1093  2c4e c90500             	cmp #F_CALL
  1094  2c51 f005               	beq @nf
  1095  2c53 205b22             	jsr fl_skip
  1096  2c56 80da               	bra @l
  1097                          @nf:
  1098  2c58 a907004c931c       	+ERROR E_NF
  1099                          @found:
  1100  2c5e a03000a5209738c8...	+STD32 a0, D_CSP
  1101  2c6b a5208528a522852a   	+MOV32 a0, a2			; the frame
  1102  2c73 a00400             	ldy #FR_VAR
  1103  2c76 a22400             	ldx #a1
  1104  2c79 20ef21             	jsr fl_ldl
  1105  2c7c a00200             	ldy #FR_KIND
  1106  2c7f b728               	lda [a2],y
  1107  2c81 c90300             	cmp #K_FLT
  1108  2c84 d003               	bne @int
  1109  2c86 4c112d             	jmp @flt
  1110                          @int:
  1111                          	; integer: var += step, compare with the limit
  1112  2c89 c90100             	cmp #K_INT
  1113  2c8c d010               	bne @long
  1114  2c8e a724               	lda [a1]
  1115  2c90 8504               	sta d1
  1116  2c92 a00200             	ldy #2
  1117  2c95 b724               	lda [a1],y
  1118  2c97 8506               	sta d1+2
  1119  2c99 20df2d             	jsr fl_sx
  1120  2c9c 800f               	bra @ia
  1121                          @long:
  1122  2c9e a00000             	ldy #0
  1123  2ca1 a20000             	ldx #d0
  1124  2ca4 20ec2d             	jsr fl_lda1
  1125  2ca7 a20400             	ldx #d1
  1126  2caa 20ec2d             	jsr fl_lda1
  1127                          @ia:
  1128  2cad 18                 	clc
  1129  2cae a02800             	ldy #FR_STEP+8
  1130  2cb1 a504               	lda d1
  1131  2cb3 7728               	adc [a2],y
  1132  2cb5 8504               	sta d1
  1133  2cb7 c8                 	iny
  1134  2cb8 c8                 	iny
  1135  2cb9 a506               	lda d1+2
  1136  2cbb 7728               	adc [a2],y
  1137  2cbd 8506               	sta d1+2
  1138  2cbf a02400             	ldy #FR_STEP+4
  1139  2cc2 a500               	lda d0
  1140  2cc4 7728               	adc [a2],y
  1141  2cc6 8500               	sta d0
  1142  2cc8 c8                 	iny
  1143  2cc9 c8                 	iny
  1144  2cca a502               	lda d0+2
  1145  2ccc 7728               	adc [a2],y
  1146  2cce 8502               	sta d0+2
  1147  2cd0 a00200             	ldy #FR_KIND
  1148  2cd3 b728               	lda [a2],y
  1149  2cd5 c90100             	cmp #K_INT
  1150  2cd8 d010               	bne @sl
  1151  2cda a504               	lda d1
  1152  2cdc 8724               	sta [a1]
  1153  2cde a00200             	ldy #2
  1154  2ce1 a506               	lda d1+2
  1155  2ce3 9724               	sta [a1],y
  1156  2ce5 20df2d             	jsr fl_sx			; compare the 32 bit value, sign extended
  1157  2ce8 800f               	bra @ic
  1158                          @sl:
  1159  2cea a00000             	ldy #0
  1160  2ced a20000             	ldx #d0
  1161  2cf0 20f92d             	jsr fl_sta1
  1162  2cf3 a20400             	ldx #d1
  1163  2cf6 20f92d             	jsr fl_sta1
  1164                          @ic:
  1165  2cf9 a01400             	ldy #FR_LIMIT+4
  1166  2cfc a20800             	ldx #d2
  1167  2cff 20ef21             	jsr fl_ldl
  1168  2d02 a20c00             	ldx #d3
  1169  2d05 20ef21             	jsr fl_ldl
  1170  2d08 203375             	jsr cmp64			; D4 = 1 equal, 2 less, 4 greater (var vs limit)
  1171  2d0b a02600             	ldy #FR_STEP+6			; the sign of the step
  1172  2d0e 829700             	brl @test
  1173                          @flt:
  1174  2d11 a5248520a5268522   	+MOV32 a1, a0
  1175  2d19 a9e0fc852ca91b00...	+LDI32 FPACC, a3
  1176  2d23 20c873             	jsr fcopy
  1177  2d26 a5288520a52a8522   	+MOV32 a2, a0
  1178  2d2e 18a5206924008520...	+ADDI32 FR_STEP+4, a0
  1179  2d3d a9f0fc852ca91b00...	+LDI32 FPARG, a3
  1180  2d47 20c873             	jsr fcopy
  1181  2d4a e220               	+A8
  1182  2d4c a920               	lda #X
  1183  2d4e 8f44fc1b           	sta FP_ADD
  1184  2d52 c220               	+A16
  1185  2d54 203a74             	jsr fcheck
  1186  2d57 a9e0fc8520a91b00...	+LDI32 FPACC, a0
  1187  2d61 a524852ca526852e   	+MOV32 a1, a3
  1188  2d69 20c873             	jsr fcopy
  1189  2d6c a5288520a52a8522   	+MOV32 a2, a0
  1190  2d74 18a5206914008520...	+ADDI32 FR_LIMIT+4, a0
  1191  2d83 a9f0fc852ca91b00...	+LDI32 FPARG, a3
  1192  2d8d 20c873             	jsr fcopy
  1193  2d90 e220               	+A8
  1194  2d92 a920               	lda #X
  1195  2d94 8f4ffc1b           	sta FP_CMP
  1196  2d98 afbffc1b           	lda FPCOND
  1197  2d9c c220               	+A16
  1198  2d9e 29ff00             	and #$00ff
  1199  2da1 8510               	sta d4
  1200  2da3 6412               	stz d4+2
  1201  2da5 a02c00             	ldy #FR_STEP+12			; the sign of the step (the byte at +13)
  1202                          @test:
  1203  2da8 b728               	lda [a2],y
  1204  2daa 3007               	bmi @neg
  1205  2dac a510               	lda d4
  1206  2dae 290300             	and #3				; step >= 0: go on while var <= limit
  1207  2db1 8005               	bra @t
  1208                          @neg:
  1209  2db3 a510               	lda d4
  1210  2db5 290500             	and #5				; step < 0: go on while var >= limit
  1211                          @t:
  1212  2db8 aa                 	tax
  1213  2db9 a5288520a52a8522   	+MOV32 a2, a0
  1214  2dc1 8a                 	txa
  1215  2dc2 f006               	beq @done
  1216  2dc4 207c22             	jsr fl_resume
  1217  2dc7 4ce619             	jmp newstmt
  1218                          @done:
  1219  2dca 206b22             	jsr fl_pop
  1220  2dcd 20a021             	jsr fl_peek
  1221  2dd0 c92c00             	cmp #','
  1222  2dd3 d009               	bne @r
  1223  2dd5 e634d002e636       	+INC32 a5
  1224  2ddb 4c0c2c             	jmp st_next
  1225                          @r:
  1226  2dde 60                 	rts
  1227                          
  1228                          ; D0 = the sign of D1, extended
  1229                          fl_sx:
  1230  2ddf a20000             	ldx #0
  1231  2de2 a506               	lda d1+2
  1232  2de4 1001               	bpl @p
  1233  2de6 ca                 	dex
  1234                          @p:
  1235  2de7 8600               	stx d0
  1236  2de9 8602               	stx d0+2
  1237  2deb 60                 	rts
  1238                          
  1239                          ; the long at [A1],Y to the pseudo register at X (fl_lda1), or back (fl_sta1). Y + 4
  1240                          fl_lda1:
  1241  2dec b724               	lda [a1],y
  1242  2dee 9500               	sta 0,x
  1243  2df0 c8                 	iny
  1244  2df1 c8                 	iny
  1245  2df2 b724               	lda [a1],y
  1246  2df4 9502               	sta 2,x
  1247  2df6 c8                 	iny
  1248  2df7 c8                 	iny
  1249  2df8 60                 	rts
  1250                          fl_sta1:
  1251  2df9 b500               	lda 0,x
  1252  2dfb 9724               	sta [a1],y
  1253  2dfd c8                 	iny
  1254  2dfe c8                 	iny
  1255  2dff b502               	lda 2,x
  1256  2e01 9724               	sta [a1],y
  1257  2e03 c8                 	iny
  1258  2e04 c8                 	iny
  1259  2e05 60                 	rts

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
    11  2e06 200039             	jsr target			; -> A1, D7
    12  2e09 d426d424           	+PUSH32 a1
    13  2e0d d41c               	pei (d7)
    14  2e0f a93d008500209e0f   	+EXPECT '='
    15  2e17 20983b             	jsr eval
    16  2e1a 68                 	pla
    17  2e1b 851c               	sta d7
    18  2e1d 688524688526       	+POP32 a1
    19  2e23 4c9b3a             	jmp assign
    20                          
    21                          ; PRINT [#n,] items: to file n if there's a #n (D_FOUT, for putc), else to the screen
    22                          st_print:
    23  2e26 20928c             	jsr pfile
    24  2e29 208d2f             	jsr io_peek
    25  2e2c c9cb00             	cmp #TK_USING
    26  2e2f d005               	bne @p
    27  2e31 202f5a             	jsr st_using
    28  2e34 800f               	bra @r
    29                          @p:
    30  2e36 641c               	stz d7				; 1: the last item was ; or , (no new line)
    31  2e38 641e               	stz d7+2
    32  2e3a 8015               	bra @l
    33                          @end:
    34  2e3c a51c051e           	+TST32 d7
    35  2e40 d003               	bne @r
    36  2e42 20d30d             	jsr crlf
    37                          @r:
    38  2e45 a0f807e220a90097...	+CLRDB D_FOUT			; output back on the screen
    39  2e50 60                 	rts
    40                          @l:
    41  2e51 208d2f             	jsr io_peek
    42  2e54 f0e6               	beq @end
    43  2e56 c93a00             	cmp #':'
    44  2e59 f0e1               	beq @end
    45  2e5b c9a200             	cmp #TK_ELSE
    46  2e5e f0dc               	beq @end
    47  2e60 a20100             	ldx #1
    48  2e63 861c               	stx d7
    49  2e65 641e               	stz d7+2
    50  2e67 c93b00             	cmp #';'
    51  2e6a d008               	bne @c
    52  2e6c e634d002e636       	+INC32 a5
    53  2e72 80dd               	bra @l
    54                          @c:
    55  2e74 c92c00             	cmp #','
    56  2e77 d04a               	bne @t
    57  2e79 e634d002e636       	+INC32 a5
    58  2e7f a0f807b73829ff00   	+LDDB D_FOUT
    59  2e87 d019               	bne @fz
    60                          @z:
    61  2e89 20d80d             	jsr space			; to the next 14 column zone
    62  2e8c af14fc1b           	lda IO_CON_CURSORH
    63  2e90 29ff00             	and #$00ff
    64                          @m:
    65  2e93 c90e00             	cmp #14
    66  2e96 9005               	bcc @mz
    67  2e98 e90e00             	sbc #14
    68  2e9b 80f6               	bra @m
    69                          @mz:
    70  2e9d aa                 	tax
    71  2e9e d0e9               	bne @z
    72  2ea0 80af               	bra @l
    73                          @fz:
    74  2ea2 20cf8c             	jsr outcol			; a file: 14 - column MOD 14 spaces
    75  2ea5 a500               	lda d0
    76                          @fm:
    77  2ea7 c90e00             	cmp #14
    78  2eaa 9005               	bcc @fmz
    79  2eac e90e00             	sbc #14
    80  2eaf 80f6               	bra @fm
    81                          @fmz:
    82  2eb1 49ffff             	eor #$ffff
    83  2eb4 38                 	sec
    84  2eb5 690e00             	adc #14
    85  2eb8 8504               	sta d1
    86                          @fzl:
    87  2eba 20d80d             	jsr space
    88  2ebd c604               	dec d1
    89  2ebf d0f9               	bne @fzl
    90  2ec1 808e               	bra @l
    91                          @t:
    92  2ec3 c9c900             	cmp #TK_TAB
    93  2ec6 d017               	bne @s
    94  2ec8 e634d002e636       	+INC32 a5
    95  2ece 201f2f             	jsr parenbytep			; TAB(0) is the first column
    96                          @tl:
    97  2ed1 20cf8c             	jsr outcol
    98  2ed4 a500               	lda d0
    99  2ed6 c504               	cmp d1
   100  2ed8 b021               	bcs @gl
   101  2eda 20d80d             	jsr space
   102  2edd 80f2               	bra @tl
   103                          @s:
   104  2edf c9ca00             	cmp #TK_SPC
   105  2ee2 d01a               	bne @e
   106  2ee4 e634d002e636       	+INC32 a5
   107  2eea 201f2f             	jsr parenbytep
   108                          @sl:
   109  2eed a504               	lda d1
   110  2eef 29ff00             	and #$00ff
   111  2ef2 f007               	beq @gl
   112  2ef4 20d80d             	jsr space
   113  2ef7 c604               	dec d1
   114  2ef9 80f2               	bra @sl
   115                          @gl:
   116  2efb 8253ff             	brl @l
   117                          @e:
   118  2efe 20272f             	jsr evalp
   119  2f01 20502f             	jsr printva
   120  2f04 641c               	stz d7
   121  2f06 641e               	stz d7+2
   122  2f08 8246ff             	brl @l
   123                          
   124                          ; ( byte expression ) -> D1
   125                          parenbyte:
   126  2f0b a928008500209e0f   	+EXPECT '('
   127  2f13 20ed7f             	jsr evalbyte
   128  2f16 a929008500209e0f   	+EXPECT ')'
   129  2f1e 60                 	rts
   130                          
   131                          ; parenbyte while printing to a file: as evalp
   132                          parenbytep:
   133  2f1f 20382f             	jsr io_fsave
   134  2f22 200b2f             	jsr parenbyte
   135  2f25 8006               	bra io_frest
   136                          
   137                          ; eval while printing (PRINT, WRITE): the expression could call a function that prints
   138                          ; (to the screen or another file), so D_FOUT is 0 while it runs and put back after it
   139                          evalp:
   140  2f27 20382f             	jsr io_fsave
   141  2f2a 20983b             	jsr eval
   142                          	; fall into io_frest
   143                          
   144                          ; (branch here) D_FOUT = what io_fsave kept on the stack, then return
   145                          io_frest:
   146  2f2d 68                 	pla
   147  2f2e a0f807e2209738c2...	+STDB D_FOUT
   148  2f37 60                 	rts
   149                          
   150                          ; D_FOUT on the stack (under the return address: the caller pulls it with io_frest), then 0
   151                          io_fsave:
   152  2f38 a0f807b73829ff00   	+LDDB D_FOUT
   153  2f40 aa                 	tax
   154  2f41 68                 	pla
   155  2f42 da                 	phx
   156  2f43 48                 	pha
   157  2f44 a0f807e220a90097...	+CLRDB D_FOUT
   158  2f4f 60                 	rts
   159                          
   160                          ; print VA: strings as they are, numbers with a space (or -) in front and a space after
   161                          printva:
   162  2f50 a08000b738         	+LDD D_VA
   163  2f55 c90300             	cmp #T_STR
   164  2f58 d01d               	bne @n
   165  2f5a a08400b7388520c8...	+LDD32 D_VA+4, a0
   166  2f67 a08800b7388504c8...	+LDD32 D_VA+8, d1
   167  2f74 4c6a0e             	jmp putn
   168                          @n:
   169  2f77 20b077             	jsr numtext			; -> A0
   170  2f7a a720               	lda [a0]
   171  2f7c 29ff00             	and #$00ff
   172  2f7f c92d00             	cmp #'-'
   173  2f82 f003               	beq @p
   174  2f84 20d80d             	jsr space
   175                          @p:
   176  2f87 201f0e             	jsr puts
   177  2f8a 4cd80d             	jmp space
   178                          
   179                          ; peek, -> A = the character (high byte 0), Z set at the end of the line
   180                          io_peek:
   181  2f8d 208d0f             	jsr peek
   182  2f90 a500               	lda d0
   183  2f92 29ff00             	and #$00ff
   184  2f95 60                 	rts
   185                          
   186                          ; peeka0 (skip spaces at A0) for the text at A3: A0 = A3 first
   187                          io_pka3:
   188  2f96 a52c8520a52e8522   	+MOV32 a3, a0
   189                          ; skip spaces at A0 -> A = the next byte (high byte 0), Z set if it's 0. keeps all but A0
   190                          io_pka0:
   191  2f9e a720               	lda [a0]
   192  2fa0 29ff00             	and #$00ff
   193  2fa3 c92000             	cmp #' '
   194  2fa6 d008               	bne @r
   195  2fa8 e620d002e622       	+INC32 a0
   196  2fae 80ee               	bra io_pka0
   197                          @r:
   198  2fb0 29ff00             	and #$00ff			; Z
   199  2fb3 60                 	rts
   200                          
   201                          ; ---------------------------------------------------------------- INPUT, LINE INPUT
   202                          
   203                          ; an optional "prompt" followed by ; or , : print it. carry set if it ended with a comma
   204                          io_prompt:
   205  2fb4 208d2f             	jsr io_peek
   206  2fb7 c92200             	cmp #'"'
   207  2fba d01e               	bne @n
   208  2fbc 20983b             	jsr eval			; the prompt
   209  2fbf 20502f             	jsr printva
   210  2fc2 208d2f             	jsr io_peek
   211  2fc5 c92c00             	cmp #','
   212  2fc8 d008               	bne @s
   213  2fca e634d002e636       	+INC32 a5
   214  2fd0 38                 	sec
   215  2fd1 60                 	rts
   216                          @s:
   217  2fd2 a93b008500209e0f   	+EXPECT ';'
   218                          @n:
   219  2fda 18                 	clc
   220  2fdb 60                 	rts
   221                          
   222                          ; Ctrl-Z in INPUT / LINE INPUT
   223                          io_brk:
   224  2fdc a02c00b7388534c8...	+LDD32 D_STMT, a5
   225  2fe9 4c3821             	jmp do_break
   226                          
   227                          st_input:
   228  2fec 208d2f             	jsr io_peek
   229  2fef c92300             	cmp #'#'
   230  2ff2 d003               	bne @nf
   231  2ff4 4c1c93             	jmp st_finput
   232                          @nf:
   233  2ff7 a04c00a5349738c8...	+STD32 a5, D_INSAVE
   234                          @again:
   235  3004 20b42f             	jsr io_prompt
   236  3007 b006               	bcs @read
   237  3009 20f00d             	jsr pstr
   238  300c 3f2000             	!tx "? ",0
   239                          @read:
   240  300f d436d434           	+PUSH32 a5
   241  3013 20ec0e             	jsr inputline
   242  3016 a500               	lda d0
   243  3018 30c2               	bmi io_brk
   244  301a 688534688536       	+POP32 a5
   245  3020 a520852ca522852e   	+MOV32 a0, a3			; the typed line
   246                          @var:
   247  3028 d42ed42c           	+PUSH32 a3
   248  302c 200039             	jsr target			; -> A1, D7
   249  302f 68852c68852e       	+POP32 a3
   250  3035 a52c8520a52e8522   	+MOV32 a3, a0
   251  303d 20fa30             	jsr field			; -> A0 = text, D1 = length, A3 after the field (keeps A1, D7)
   252  3040 20a530             	jsr io_val
   253  3043 d03b               	bne @redo
   254  3045 d42ed42c           	+PUSH32 a3
   255  3049 209b3a             	jsr assign
   256  304c 68852c68852e       	+POP32 a3
   257  3052 208d2f             	jsr io_peek
   258  3055 c92c00             	cmp #','
   259  3058 d00d               	bne @done
   260  305a e634d002e636       	+INC32 a5
   261  3060 20962f             	jsr io_pka3
   262  3063 f01b               	beq @redo			; not enough typed
   263  3065 80c1               	bra @var
   264                          @done:
   265  3067 20962f             	jsr io_pka3
   266  306a f013               	beq @r
   267  306c 20f00d             	jsr pstr
   268  306f 3f45787472612069...	!tx "?Extra ignored",13,0
   269                          @r:
   270  307f 60                 	rts
   271                          @redo:
   272  3080 20f00d             	jsr pstr
   273  3083 3f5265646f206672...	!tx "?Redo from start",13,0
   274  3095 a04c00b7388534c8...	+LDD32 D_INSAVE, a5
   275  30a2 825fff             	brl @again
   276                          
   277                          ; the text at A0 (length D1) into VA for a variable of kind D7: a string as it is, or a
   278                          ; number (strnum). Z set if fine, clear if the text isn't a number. keeps A1, A3, D7
   279                          io_val:
   280  30a5 a51c               	lda d7
   281  30a7 c90400             	cmp #K_STR
   282  30aa f029               	beq io_vstr
   283  30ac a5048500a5068502   	+MOV32 d1, d0
   284  30b4 d426d424           	+PUSH32 a1
   285  30b8 d42ed42c           	+PUSH32 a3
   286  30bc d41c               	pei (d7)
   287  30be 20587a             	jsr strnum
   288  30c1 68                 	pla
   289  30c2 851c               	sta d7
   290  30c4 68852c68852e       	+POP32 a3
   291  30ca 688524688526       	+POP32 a1
   292  30d0 a5000502           	+TST32 d0
   293  30d4 60                 	rts
   294                          ; VA = the string at A0, length D1. Z set
   295                          io_vstr:
   296  30d5 a08400             	ldy #D_VA+4
   297  30d8 a520               	lda a0
   298  30da 9738               	sta [a6],y
   299  30dc c8                 	iny
   300  30dd c8                 	iny
   301  30de a522               	lda a0+2
   302  30e0 9738               	sta [a6],y
   303  30e2 c8                 	iny
   304  30e3 c8                 	iny
   305  30e4 a504               	lda d1
   306  30e6 9738               	sta [a6],y
   307  30e8 c8                 	iny
   308  30e9 c8                 	iny
   309  30ea a506               	lda d1+2
   310  30ec 9738               	sta [a6],y
   311  30ee a90300             	lda #T_STR
   312  30f1 a080009738         	+STD D_VA
   313  30f6 a90000             	lda #0
   314  30f9 60                 	rts
   315                          
   316                          ; the next field of an INPUT line at A0: a quoted string, or text up to a comma (spaces
   317                          ; around it removed). -> A0 = start, D1 = length, A3 = after it (and after its comma)
   318                          field:
   319  30fa 209e2f             	jsr io_pka0
   320  30fd c92200             	cmp #'"'
   321  3100 d00e               	bne @u
   322  3102 e620d002e622       	+INC32 a0
   323  3108 203731             	jsr io_scanq
   324  310b 209e2f             	jsr io_pka0
   325  310e 8006               	bra @comma
   326                          @u:
   327  3110 a92c00             	lda #','
   328  3113 206631             	jsr io_scanu
   329                          @comma:
   330  3116 a720               	lda [a0]
   331  3118 29ff00             	and #$00ff
   332  311b c92c00             	cmp #','
   333  311e d006               	bne @r
   334  3120 e620d002e622       	+INC32 a0
   335                          @r:
   336  3126 a520852ca522852e   	+MOV32 a0, a3
   337  312e a5288520a52a8522   	+MOV32 a2, a0
   338  3136 60                 	rts
   339                          
   340                          ; A0 just after an opening quote: A2 = A0, D1 = the length up to the closing quote (or the
   341                          ; end of the line), A0 after the closing quote (or at the zero)
   342                          io_scanq:
   343  3137 a5208528a522852a   	+MOV32 a0, a2
   344  313f a00000             	ldy #0
   345                          @l:
   346  3142 b728               	lda [a2],y
   347  3144 29ff00             	and #$00ff
   348  3147 f00a               	beq @e
   349  3149 c8                 	iny
   350  314a c92200             	cmp #'"'
   351  314d d0f3               	bne @l
   352  314f 98                 	tya
   353  3150 3a                 	dec
   354  3151 8001               	bra @s
   355                          @e:
   356  3153 98                 	tya
   357                          @s:
   358  3154 8504               	sta d1
   359  3156 6406               	stz d1+2
   360                          ; A0 = A2 + Y
   361                          io_a0y:
   362  3158 98                 	tya
   363  3159 18                 	clc
   364  315a 6528               	adc a2
   365  315c 8520               	sta a0
   366  315e a52a               	lda a2+2
   367  3160 690000             	adc #0
   368  3163 8522               	sta a0+2
   369  3165 60                 	rts
   370                          
   371                          ; text at A0 up to a zero, a comma or the character A: A2 = A0, A0 at the end, D1 = the
   372                          ; length without the spaces at the end
   373                          io_scanu:
   374  3166 8580               	sta io_stop
   375  3168 a5208528a522852a   	+MOV32 a0, a2
   376  3170 a00000             	ldy #0
   377                          @l:
   378  3173 b728               	lda [a2],y
   379  3175 29ff00             	and #$00ff
   380  3178 f00c               	beq @e
   381  317a c92c00             	cmp #','
   382  317d f007               	beq @e
   383  317f c580               	cmp io_stop
   384  3181 f003               	beq @e
   385  3183 c8                 	iny
   386  3184 80ed               	bra @l
   387                          @e:
   388  3186 205831             	jsr io_a0y
   389                          @t:
   390  3189 98                 	tya				; trim spaces off the end
   391  318a f00c               	beq @z
   392  318c 88                 	dey
   393  318d b728               	lda [a2],y
   394  318f 29ff00             	and #$00ff
   395  3192 c92000             	cmp #' '
   396  3195 f0f2               	beq @t
   397  3197 c8                 	iny
   398                          @z:
   399  3198 8404               	sty d1
   400  319a 6406               	stz d1+2
   401  319c 60                 	rts
   402                          
   403                          ; LINE INPUT ["prompt";] string variable: the whole line
   404                          st_line:
   405  319d 208d2f             	jsr io_peek
   406  31a0 c98400             	cmp #TK_INPUT
   407  31a3 f003               	beq @i
   408  31a5 4c9d46             	jmp st_gline
   409                          @i:
   410  31a8 e634d002e636       	+INC32 a5
   411  31ae 208d2f             	jsr io_peek
   412  31b1 c92300             	cmp #'#'
   413  31b4 d003               	bne @nf
   414  31b6 4c0f94             	jmp st_flinput
   415                          @nf:
   416  31b9 20b42f             	jsr io_prompt
   417  31bc 200039             	jsr target
   418  31bf a51c               	lda d7
   419  31c1 c90400             	cmp #K_STR
   420  31c4 d03c               	bne @tm
   421  31c6 d426d424           	+PUSH32 a1
   422  31ca d436d434           	+PUSH32 a5
   423  31ce 20ec0e             	jsr inputline
   424  31d1 a500               	lda d0
   425  31d3 1003               	bpl @ok
   426  31d5 4cdc2f             	jmp io_brk
   427                          @ok:
   428  31d8 688534688536       	+POP32 a5
   429  31de 688524688526       	+POP32 a1
   430  31e4 a00000             	ldy #0
   431                          @len:
   432  31e7 b720               	lda [a0],y
   433  31e9 29ff00             	and #$00ff
   434  31ec f003               	beq @le
   435  31ee c8                 	iny
   436  31ef 80f6               	bra @len
   437                          @le:
   438  31f1 8404               	sty d1
   439  31f3 6406               	stz d1+2
   440  31f5 20d530             	jsr io_vstr
   441  31f8 a90400             	lda #K_STR
   442  31fb 851c               	sta d7
   443  31fd 641e               	stz d7+2
   444  31ff 4c9b3a             	jmp assign
   445                          @tm:
   446  3202 a903004c931c       	+ERROR E_TM
   447                          
   448                          ; ---------------------------------------------------------------- READ, DATA, RESTORE
   449                          
   450                          st_read:
   451                          @l:
   452  3208 200039             	jsr target			; -> A1, D7
   453  320b d426d424           	+PUSH32 a1
   454  320f d41c               	pei (d7)
   455  3211 205632             	jsr dataitem			; -> A0, D1
   456  3214 68                 	pla
   457  3215 851c               	sta d7
   458  3217 688524688526       	+POP32 a1
   459  321d 20a530             	jsr io_val
   460  3220 d014               	bne @sn
   461  3222 209b3a             	jsr assign
   462  3225 208d2f             	jsr io_peek
   463  3228 c92c00             	cmp #','
   464  322b d008               	bne @r
   465  322d e634d002e636       	+INC32 a5
   466  3233 80d3               	bra @l
   467                          @r:
   468  3235 60                 	rts
   469                          @sn:
   470  3236 a03400b7388540c8...	+LDD32 D_DATLIN, t0		; the error is in the DATA line
   471  3243 a02800a5409738c8...	+STD32 t0, D_CURLIN
   472  3250 a900004c931c       	+ERROR E_SN
   473                          
   474                          ; the next DATA item -> A0 = text, D1 = length
   475                          dataitem:
   476  3256 a03800b7388520c8...	+LDD32 D_DATPTR, a0
   477  3263 a03400b7388524c8...	+LDD32 D_DATLIN, a1
   478  3270 a05a00b73829ff00   	+LDDB D_DATIN
   479  3278 f015               	beq @search
   480  327a c90100             	cmp #1
   481  327d f035               	beq @item
   482  327f 209e2f             	jsr io_pka0			; after an item: a comma, or the end of the statement
   483  3282 c92c00             	cmp #','
   484  3285 d008               	bne @search
   485  3287 e620d002e622       	+INC32 a0
   486  328d 8025               	bra @item
   487                          @search:
   488  328f a724               	lda [a1]			; no program at all
   489  3291 f069               	beq @od
   490                          @sl:
   491  3293 209e2f             	jsr io_pka0
   492  3296 f00d               	beq @next
   493  3298 c93a00             	cmp #':'
   494  329b f008               	beq @next
   495  329d c98300             	cmp #TK_DATA
   496  32a0 f00c               	beq @found
   497  32a2 20fe0f             	jsr skipstmt
   498                          @next:
   499  32a5 205010             	jsr nextstmt
   500  32a8 a500               	lda d0
   501  32aa 3050               	bmi @od
   502  32ac 80e5               	bra @sl
   503                          @found:
   504  32ae e620d002e622       	+INC32 a0
   505                          @item:
   506  32b4 209e2f             	jsr io_pka0
   507  32b7 c92200             	cmp #'"'
   508  32ba d00b               	bne @u
   509  32bc e620d002e622       	+INC32 a0
   510  32c2 203731             	jsr io_scanq
   511  32c5 8006               	bra @save
   512                          @u:
   513  32c7 a93a00             	lda #':'
   514  32ca 206631             	jsr io_scanu
   515                          @save:
   516  32cd a03800a5209738c8...	+STD32 a0, D_DATPTR
   517  32da a03400a5249738c8...	+STD32 a1, D_DATLIN
   518  32e7 a90200             	lda #2
   519  32ea a05a00e2209738c2...	+STDB D_DATIN
   520  32f3 a5288520a52a8522   	+MOV32 a2, a0
   521  32fb 60                 	rts
   522                          @od:
   523  32fc a909004c931c       	+ERROR E_OD
   524                          
   525                          ; RESTORE [line]
   526                          st_restore:
   527  3302 208d0f             	jsr peek
   528  3305 20e10f             	jsr isjump
   529  3308 b00f               	bcs @top
   530  330a 20d405             	jsr jumpline
   531  330d 20e40a             	jsr findline
   532  3310 a5040506           	+TST32 d1
   533  3314 f015               	beq @us
   534  3316 4c0f0d             	jmp restore_at
   535                          @top:
   536  3319 18a5386900408520...	+LEAD D_SIZE, a0
   537  3328 4c0f0d             	jmp restore_at
   538                          @us:
   539  332b a902004c931c       	+ERROR E_US
   540                          
   541                          ; ---------------------------------------------------------------- DIM
   542                          
   543                          ; the SUBBLK bytes on the stack (as the caller sees them at S+1) are at A2 (bank 0)
   544                          st_dim:
   545  3331 201335             	jsr getname
   546  3334 a734               	lda [a5]
   547  3336 29ff00             	and #$00ff
   548  3339 c92800             	cmp #'('
   549  333c d054               	bne @sn
   550  333e 3b                 	tsc
   551  333f 38                 	sec
   552  3340 e94800             	sbc #SUBBLK
   553  3343 1b                 	tcs
   554  3344 201d38             	jsr subscripts			; -> D6 = number of dimensions, the largest indexes at S+1
   555  3347 209e33             	jsr io_sub
   556  334a a618               	ldx d6
   557  334c a00000             	ldy #0
   558                          @c:
   559  334f 18                 	clc				; counts are one more than the largest index
   560  3350 b728               	lda [a2],y
   561  3352 690100             	adc #1
   562  3355 9728               	sta [a2],y
   563  3357 c8                 	iny
   564  3358 c8                 	iny
   565  3359 b728               	lda [a2],y
   566  335b 690000             	adc #0
   567  335e 9728               	sta [a2],y
   568  3360 c8                 	iny
   569  3361 c8                 	iny
   570  3362 ca                 	dex
   571  3363 d0ea               	bne @c
   572  3365 a51c               	lda d7
   573  3367 098000             	ora #$80
   574  336a 851c               	sta d7
   575  336c 20f035             	jsr findvar
   576  336f a5200522           	+TST32 a0
   577  3373 d023               	bne @dd
   578  3375 209e33             	jsr io_sub
   579  3378 20dc39             	jsr makearray
   580  337b 3b                 	tsc
   581  337c 18                 	clc
   582  337d 694800             	adc #SUBBLK
   583  3380 1b                 	tcs
   584  3381 208d2f             	jsr io_peek
   585  3384 c92c00             	cmp #','
   586  3387 d008               	bne @r
   587  3389 e634d002e636       	+INC32 a5
   588  338f 80a0               	bra st_dim
   589                          @r:
   590  3391 60                 	rts
   591                          @sn:
   592  3392 a900004c931c       	+ERROR E_SN
   593                          @dd:
   594  3398 a90b004c931c       	+ERROR E_DD
   595                          
   596                          ; A2 = the caller's S+1 (S+3 here)
   597                          io_sub:
   598  339e 3b                 	tsc
   599  339f 1a                 	inc
   600  33a0 1a                 	inc
   601  33a1 1a                 	inc
   602  33a2 8528               	sta a2
   603  33a4 642a               	stz a2+2
   604  33a6 60                 	rts
   605                          
   606                          ; ---------------------------------------------------------------- LOMEM, HIMEM
   607                          
   608                          ; HIMEM address: the last byte the variables can use. Clears the variables
   609                          st_himem:
   610  33a7 20e37f             	jsr evaladdr
   611  33aa a5048500a5068502   	+MOV32 d1, d0
   612  33b2 a502c91700d005a5...	+CMPI32 BASTOP, d0		; (below the file buffers)
   613  33be b052               	bcs io_fc
   614  33c0 a01000b7388508c8...	+LDD32 D_PRGEND, d2
   615  33cd 18a5086900048508...	+ADDI32 1024, d2
   616  33dc a502c50ad004a500...	+CMP32 d2, d0
   617  33e6 902a               	bcc io_fc
   618  33e8 a00800a5009738c8...	+STD32 d0, D_HIMEM
   619  33f5 e600d002e602       	+INC32 d0
   620  33fb a500               	lda d0
   621  33fd 29feff             	and #$fffe
   622  3400 8500               	sta d0
   623  3402 a00c00a5009738c8...	+STD32 d0, D_MEMTOP
   624  340f 4cb20c             	jmp clear_all
   625                          io_fc:
   626  3412 a906004c931c       	+ERROR E_FC
   627                          
   628                          ; LOMEM address: use the BASIC buffer there, or start a new empty one there
   629                          st_lomem:
   630  3418 20e37f             	jsr evaladdr
   631  341b a5048500a5068502   	+MOV32 d1, d0
   632  3423 a500               	lda d0
   633  3425 4a                 	lsr
   634  3426 b0ea               	bcs io_fc
   635  3428 a502c90100d005a5...	+CMPI32 DEF_LOMEM, d0
   636  3434 90dc               	bcc io_fc
   637  3436 203e8e             	jsr closeall			; (the files belong to this block)
   638  3439 d43ad438           	+PUSH32 a6
   639  343d a5008538a502853a   	+MOV32 d0, a6
   640  3445 206102             	jsr checkblock
   641  3448 f07a               	beq @use
   642                          	; nothing there: a new buffer, up to the same HIMEM (or the default HIMEM if the
   643                          	; current one is below the new buffer)
   644  344a a301               	lda 1,s
   645  344c 8520               	sta a0
   646  344e a303               	lda 3,s
   647  3450 8522               	sta a0+2
   648  3452 a00800             	ldy #D_HIMEM
   649  3455 b720               	lda [a0],y
   650  3457 8500               	sta d0
   651  3459 c8                 	iny
   652  345a c8                 	iny
   653  345b b720               	lda [a0],y
   654  345d 8502               	sta d0+2
   655  345f a502c91700d005a5...	+CMPI32 BASTOP, d0
   656  346b 900a               	bcc @hb
   657  346d a9ffff8500a91600...	+LDI32 DEF_HIMEM, d0
   658                          @hb:
   659  3477 a5388504a53a8506   	+MOV32 a6, d1
   660  347f 18a5046900448504...	+ADDI32 D_SIZE+1024, d1
   661  348e a502c506d004a500...	+CMP32 d1, d0
   662  3498 b01f               	bcs @hm
   663  349a a9ffff8500a91600...	+LDI32 DEF_HIMEM, d0
   664  34a4 a502c506d004a500...	+CMP32 d1, d0
   665  34ae b009               	bcs @hm
   666  34b0 68853868853a       	+POP32 a6
   667  34b6 8259ff             	brl io_fc
   668                          @hm:
   669  34b9 205d03             	jsr setup
   670  34bc 20920c             	jsr do_new
   671  34bf 68                 	pla
   672  34c0 68                 	pla
   673  34c1 4c3704             	jmp ready
   674                          @use:
   675  34c4 68                 	pla
   676  34c5 68                 	pla
   677  34c6 a538               	lda a6
   678  34c8 8f001000           	sta+3 BPTR
   679  34cc a53a               	lda a6+2
   680  34ce 8f021000           	sta+3 BPTR+2
   681  34d2 204d03             	jsr nofiles			; (closed with the old block: none of its files are open)
   682  34d5 a05207e220a90097...	+CLRDB D_LBLOK
   683  34e0 20bc02             	jsr checkprog
   684  34e3 f003               	beq @ok
   685  34e5 20b20c             	jsr clear_all
   686                          @ok:
   687  34e8 a04000a900009738...	+CLRD32 D_CONTPTR
   688  34f4 18a5386900288520...	+LEAD D_CSTTOP, a0
   689  3503 a03000a5209738c8...	+STD32 a0, D_CSP
   690  3510 4c3704             	jmp ready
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
    13  3513 208d0f             	jsr peek
    14  3516 a500               	lda d0
    15  3518 29ff00             	and #$00ff
    16  351b 209735             	jsr xp_alpha
    17  351e b071               	bcs @sn
    18  3520 a06000             	ldy #D_NAME
    19                          @l:
    20  3523 a734               	lda [a5]
    21  3525 29ff00             	and #$00ff
    22  3528 209735             	jsr xp_alpha
    23  352b 9005               	bcc @c
    24  352d 20a435             	jsr xp_digit
    25  3530 b01c               	bcs @sfx
    26                          @c:
    27  3532 c96100             	cmp #'a'			; (crunch made it upper case already, apart from DATA/INPUT text)
    28  3535 9003               	bcc @u
    29  3537 e92000             	sbc #$20
    30                          @u:
    31  353a e634d002e636       	+INC32 a5
    32  3540 c08000             	cpy #D_NAME+32
    33  3543 b04c               	bcs @sn
    34  3545 e220               	+A8
    35  3547 9738               	sta [a6],y
    36  3549 c220               	+A16
    37  354b c8                 	iny
    38  354c 80d5               	bra @l
    39                          @sfx:
    40  354e aa                 	tax				; the character after the name
    41  354f 98                 	tya
    42  3550 38                 	sec
    43  3551 e96000             	sbc #D_NAME
    44  3554 a05e009738         	+STD D_NAMELEN
    45  3559 8a                 	txa
    46  355a a20300             	ldx #K_FLT
    47  355d c92400             	cmp #'$'
    48  3560 d005               	bne @i
    49  3562 a20400             	ldx #K_STR
    50  3565 801f               	bra @t
    51                          @i:
    52  3567 c92500             	cmp #'%'
    53  356a d005               	bne @lg
    54  356c a20100             	ldx #K_INT
    55  356f 8015               	bra @t
    56                          @lg:
    57  3571 c92600             	cmp #'&'
    58  3574 d016               	bne @r
    59  3576 a00100             	ldy #1
    60  3579 b734               	lda [a5],y
    61  357b 29ff00             	and #$00ff
    62  357e c94800             	cmp #'H'			; &H after a name starts a number, not a suffix
    63  3581 f009               	beq @r
    64  3583 a20200             	ldx #K_LONG
    65                          @t:
    66  3586 e634d002e636       	+INC32 a5
    67                          @r:
    68  358c 861c               	stx d7
    69  358e 641e               	stz d7+2
    70  3590 60                 	rts
    71                          @sn:
    72  3591 a900004c931c       	+ERROR E_SN
    73                          
    74                          ; A = a character (high byte 0): carry clear if it's a letter. keeps A, X and Y
    75                          xp_alpha:
    76  3597 48                 	pha
    77  3598 29dfff             	and #$ffdf
    78  359b 38                 	sec
    79  359c e94100             	sbc #'A'
    80  359f c91a00             	cmp #26
    81  35a2 68                 	pla
    82  35a3 60                 	rts
    83                          
    84                          ; A = a character (high byte 0): carry clear if it's a digit. keeps A, X and Y
    85                          xp_digit:
    86  35a4 48                 	pha
    87  35a5 38                 	sec
    88  35a6 e93000             	sbc #'0'
    89  35a9 c90a00             	cmp #10
    90  35ac 68                 	pla
    91  35ad 60                 	rts
    92                          
    93                          ; xp_key = D7.b | D_NAMELEN.b << 8, t0 = A6+D_NAME-6 (so [t0],y lines up with [entry],y)
    94                          ; -> X = the name length
    95                          xp_mkkey:
    96  35ae a05e00b738         	+LDD D_NAMELEN
    97  35b3 aa                 	tax
    98  35b4 eb                 	xba
    99  35b5 8580               	sta xp_key
   100  35b7 a51c               	lda d7
   101  35b9 29ff00             	and #$00ff
   102  35bc 0580               	ora xp_key
   103  35be 8580               	sta xp_key
   104  35c0 18a538695a008540...	+LEAD D_NAME-6, t0
   105  35cf 60                 	rts
   106                          
   107                          ; the entry at A0: Z set if it's D7/D_NAME (xp_mkkey made the key)
   108                          xp_match:
   109  35d0 a00400             	ldy #4
   110  35d3 b720               	lda [a0],y
   111  35d5 c580               	cmp xp_key
   112  35d7 d016               	bne @r
   113  35d9 eb                 	xba
   114  35da 29ff00             	and #$00ff
   115  35dd aa                 	tax
   116  35de a00600             	ldy #6
   117  35e1 e220               	+A8
   118                          @c:
   119  35e3 b720               	lda [a0],y
   120  35e5 d740               	cmp [t0],y
   121  35e7 d004               	bne @x
   122  35e9 c8                 	iny
   123  35ea ca                 	dex
   124  35eb d0f6               	bne @c
   125                          @x:
   126  35ed c220               	+A16
   127                          @r:
   128  35ef 60                 	rts
   129                          
   130                          ; find the variable D_NAME of kind D7 (bit 7 = array) -> A0 entry, or 0 (Z set if 0).
   131                          ; keeps D7
   132                          findvar:
   133  35f0 20ae35             	jsr xp_mkkey
   134  35f3 a01407b738c8c817...	+TSTD32 D_FNFRAME
   135  35fc f059               	beq @vars
   136  35fe a51c               	lda d7
   137  3600 29ff00             	and #$00ff
   138  3603 c94000             	cmp #$40
   139  3606 b04f               	bcs @vars
   140  3608 a01407b7388528c8...	+LDD32 D_FNFRAME, a2
   141                          @fr:
   142  3615 a00400             	ldy #FN_CNT
   143  3618 b728               	lda [a2],y
   144  361a 8582               	sta xp_cnt
   145  361c 18                 	clc
   146  361d a528               	lda a2
   147  361f 691000             	adc #FN_ENT
   148  3622 8520               	sta a0
   149  3624 a52a               	lda a2+2
   150  3626 690000             	adc #0
   151  3629 8522               	sta a0+2
   152                          @fl:
   153  362b a582               	lda xp_cnt
   154  362d f018               	beq @fn
   155  362f c682               	dec xp_cnt
   156  3631 20d035             	jsr xp_match
   157  3634 f063               	beq @ok				; a parameter: A0 is laid out like a variable
   158  3636 18a5206938008520...	+ADDI32 FN_ESIZE, a0
   159  3645 80e4               	bra @fl
   160                          @fn:
   161  3647 a00200             	ldy #FN_PREV+2			; the next call out
   162  364a b728               	lda [a2],y
   163  364c aa                 	tax
   164  364d a728               	lda [a2]
   165  364f 8528               	sta a2
   166  3651 862a               	stx a2+2
   167  3653 052a               	ora a2+2
   168  3655 d0be               	bne @fr
   169                          @vars:
   170  3657 a01400b7388520c8...	+LDD32 D_VARBOT, a0
   171  3664 a00c00b7388528c8...	+LDD32 D_MEMTOP, a2
   172                          @l:
   173  3671 a522c52ad004a520...	+CMP32 a2, a0
   174  367b b018               	bcs @nf
   175  367d 20d035             	jsr xp_match
   176  3680 f017               	beq @ok
   177  3682 18                 	clc
   178  3683 a520               	lda a0
   179  3685 6720               	adc [a0]
   180  3687 aa                 	tax
   181  3688 a00200             	ldy #2
   182  368b a522               	lda a0+2
   183  368d 7720               	adc [a0],y
   184  368f 8522               	sta a0+2
   185  3691 8620               	stx a0
   186  3693 80dc               	bra @l
   187                          @nf:
   188  3695 64206422           	+CLR32 a0
   189                          @ok:
   190  3699 a5200522           	+TST32 a0
   191  369d 60                 	rts
   192                          
   193                          ; A0 = a variable entry -> A1 = its data (D0 = the name length rounded up to even)
   194                          vardata:
   195  369e a00500             	ldy #5
   196  36a1 b720               	lda [a0],y
   197  36a3 29ff00             	and #$00ff
   198  36a6 1a                 	inc
   199  36a7 29feff             	and #$fffe
   200  36aa 8500               	sta d0
   201  36ac 6402               	stz d0+2
   202  36ae 18                 	clc
   203  36af 690600             	adc #6
   204  36b2 6520               	adc a0				; (no carry out of the add above)
   205  36b4 8524               	sta a1
   206  36b6 a522               	lda a0+2
   207  36b8 690000             	adc #0
   208  36bb 8526               	sta a1+2
   209  36bd 60                 	rts
   210                          
   211                          ; sizes of the kinds
   212                          ksize:
   213  36be 0004080a08         	!byte 0,4,8,10,8
   214                          
   215                          ; the scalar D_NAME of kind D7: find it or make it -> A1 data. keeps D7
   216                          scalar:
   217  36c3 20f035             	jsr findvar
   218  36c6 f003               	beq @new
   219  36c8 4c9e36             	jmp vardata
   220                          @new:
   221  36cb a51c               	lda d7
   222  36cd 29ff00             	and #$00ff
   223  36d0 aa                 	tax
   224  36d1 bdbe36             	lda ksize,x
   225  36d4 29ff00             	and #$00ff
   226  36d7 8518               	sta d6
   227  36d9 641a               	stz d6+2
   228                          	; fall into newvar
   229                          
   230                          ; make a variable D_NAME of kind D7 with D6 bytes of data (even) -> A0 entry, A1 data
   231                          ; (zeroed). Only done when no temporary strings are in use. keeps D7
   232                          newvar:
   233  36db a05e00b738         	+LDD D_NAMELEN
   234  36e0 1a                 	inc
   235  36e1 29feff             	and #$fffe
   236  36e4 18                 	clc
   237  36e5 690600             	adc #6
   238  36e8 8500               	sta d0
   239  36ea 6402               	stz d0+2
   240  36ec 18a50065188500a5...	+ADD32 d6, d0			; entry size
   241  36f9 20dd37             	jsr @room
   242  36fc 9037               	bcc @ok
   243  36fe a02400b738c8c817...	+TSTD32 D_GARBAGE
   244  3707 f026               	beq @om
   245  3709 d402d400           	+PUSH32 d0
   246  370d d41ad418           	+PUSH32 d6
   247  3711 d41ed41c           	+PUSH32 d7
   248  3715 20397e             	jsr gc
   249  3718 68851c68851e       	+POP32 d7
   250  371e 68851868851a       	+POP32 d6
   251  3724 688500688502       	+POP32 d0
   252  372a 20dd37             	jsr @room
   253  372d 9006               	bcc @ok
   254                          @om:
   255  372f a901004c931c       	+ERROR E_OM
   256                          @ok:
   257                          	; the new entry goes below any temporary strings still in use (an FN body making a
   258                          	; variable while the caller is half way through an expression); its size then covers
   259                          	; them too, so the table can still be walked
   260  3735 a02000b7388520c8...	+LDD32 D_TMPPTR, a0
   261  3742 38a520e5008520a5...	+SUB32 d0, a0
   262  374f a01400b7388504c8...	+LDD32 D_VARBOT, d1
   263  375c 38a504e5208504a5...	+SUB32 a0, d1
   264  3769 a01400a5209738c8...	+STD32 a0, D_VARBOT
   265  3776 a02000a5209738c8...	+STD32 a0, D_TMPPTR
   266  3783 a504               	lda d1
   267  3785 8720               	sta [a0]
   268  3787 a00200             	ldy #2
   269  378a a506               	lda d1+2
   270  378c 9720               	sta [a0],y
   271  378e 20ae35             	jsr xp_mkkey			; -> X = the name length
   272  3791 a00400             	ldy #4
   273  3794 a580               	lda xp_key
   274  3796 9720               	sta [a0],y			; kind, name length
   275  3798 a00600             	ldy #6
   276  379b e220               	+A8
   277                          @n:
   278  379d b740               	lda [t0],y
   279  379f 9720               	sta [a0],y
   280  37a1 c8                 	iny
   281  37a2 ca                 	dex
   282  37a3 d0f8               	bne @n
   283  37a5 c220               	+A16
   284  37a7 209e36             	jsr vardata
   285  37aa a5248540a5268542   	+MOV32 a1, t0
   286  37b2 a5188544a51a8546   	+MOV32 d6, t1			; bytes to clear
   287  37ba a00000             	ldy #0
   288                          @z:
   289  37bd a90000             	lda #0
   290  37c0 a646               	ldx t1+2
   291  37c2 f00c               	beq @lo
   292                          @zk:					; 64K at a time
   293  37c4 9740               	sta [t0],y
   294  37c6 c8                 	iny
   295  37c7 c8                 	iny
   296  37c8 d0fa               	bne @zk
   297  37ca e642               	inc t0+2
   298  37cc c646               	dec t1+2
   299  37ce 80ed               	bra @z
   300                          @lo:
   301  37d0 a644               	ldx t1
   302  37d2 f008               	beq @r
   303                          @zl:
   304  37d4 9740               	sta [t0],y
   305  37d6 c8                 	iny
   306  37d7 c8                 	iny
   307  37d8 ca                 	dex
   308  37d9 ca                 	dex
   309  37da d0f8               	bne @zl
   310                          @r:
   311  37dc 60                 	rts
   312                          @room:					; carry set if D0 bytes don't fit below the variables
   313  37dd a02000b7388504c8...	+LDD32 D_TMPPTR, d1
   314  37ea a01c00             	ldy #D_STRTOP
   315  37ed 38                 	sec
   316  37ee a504               	lda d1
   317  37f0 f738               	sbc [a6],y
   318  37f2 8504               	sta d1
   319  37f4 c8                 	iny
   320  37f5 c8                 	iny
   321  37f6 a506               	lda d1+2
   322  37f8 f738               	sbc [a6],y
   323  37fa 8506               	sta d1+2
   324  37fc 38a504e900018504...	+SUBI32 256, d1
   325  380b 900e               	bcc @no
   326  380d a506c502d004a504...	+CMP32 d0, d1
   327  3817 9002               	bcc @no
   328  3819 18                 	clc
   329  381a 60                 	rts
   330                          @no:
   331  381b 38                 	sec
   332  381c 60                 	rts
   333                          
   334                          ; subscripts in parentheses at A5, for the array D_NAME of kind D7. The caller makes
   335                          ; SUBBLK bytes on the stack: the values go there (up to 8, longs, at S+1 for the caller).
   336                          ; D6 = how many. Keeps the name and D7 (expressions in the subscripts can use other
   337                          ; variables). Block: +0 the values, +32 name length, +34 kind, +36 name, +68 count
   338                          SUBBLK		= 72
   339                          subscripts:
   340  381d a05e00b738         	+LDD D_NAMELEN
   341  3822 8323               	sta 3+32,s
   342  3824 a51c               	lda d7
   343  3826 8325               	sta 3+34,s
   344  3828 20cb38             	jsr xp_blk
   345  382b a02400             	ldy #36
   346                          @sv:
   347  382e b744               	lda [t1],y
   348  3830 9740               	sta [t0],y
   349  3832 c8                 	iny
   350  3833 c8                 	iny
   351  3834 c04400             	cpy #68
   352  3837 d0f5               	bne @sv
   353  3839 a90000             	lda #0
   354  383c 8347               	sta 3+68,s
   355  383e e634d002e636       	+INC32 a5			; the (
   356                          @l:
   357  3844 20983b             	jsr eval
   358  3847 18a5386980008520...	+LEAD D_VA, a0
   359  3856 209874             	jsr toint
   360  3859 a5000502           	+TST32 d0
   361  385d d00e               	bne @bs
   362  385f a506               	lda d1+2
   363  3861 c90001             	cmp #$0100
   364  3864 b007               	bcs @bs
   365  3866 a347               	lda 3+68,s
   366  3868 c90800             	cmp #8
   367  386b 9006               	bcc @k
   368                          @bs:
   369  386d a90a004c931c       	+ERROR E_BS
   370                          @k:
   371  3873 20cb38             	jsr xp_blk
   372  3876 a347               	lda 3+68,s
   373  3878 0a                 	asl
   374  3879 0a                 	asl
   375  387a a8                 	tay
   376  387b a504               	lda d1
   377  387d 9740               	sta [t0],y
   378  387f c8                 	iny
   379  3880 c8                 	iny
   380  3881 a506               	lda d1+2
   381  3883 9740               	sta [t0],y
   382  3885 a347               	lda 3+68,s
   383  3887 1a                 	inc
   384  3888 8347               	sta 3+68,s
   385  388a 208d0f             	jsr peek
   386  388d e634d002e636       	+INC32 a5
   387  3893 a500               	lda d0
   388  3895 29ff00             	and #$00ff
   389  3898 c92c00             	cmp #','
   390  389b f0a7               	beq @l
   391  389d c92900             	cmp #')'
   392  38a0 d023               	bne @sn
   393  38a2 a323               	lda 3+32,s
   394  38a4 a05e009738         	+STD D_NAMELEN
   395  38a9 a325               	lda 3+34,s
   396  38ab 851c               	sta d7
   397  38ad 20cb38             	jsr xp_blk
   398  38b0 a02400             	ldy #36
   399                          @rs:
   400  38b3 b740               	lda [t0],y
   401  38b5 9744               	sta [t1],y
   402  38b7 c8                 	iny
   403  38b8 c8                 	iny
   404  38b9 c04400             	cpy #68
   405  38bc d0f5               	bne @rs
   406  38be a347               	lda 3+68,s
   407  38c0 8518               	sta d6
   408  38c2 641a               	stz d6+2
   409  38c4 60                 	rts
   410                          @sn:
   411  38c5 a900004c931c       	+ERROR E_SN
   412                          
   413                          ; (called by subscripts only) t0 = subscripts' block on the stack, t1 = A6+D_NAME-36
   414                          xp_blk:
   415  38cb 3b                 	tsc
   416  38cc 18                 	clc
   417  38cd 690500             	adc #5
   418  38d0 8540               	sta t0
   419  38d2 6442               	stz t0+2
   420  38d4 18a538693c008544...	+LEAD D_NAME-36, t1
   421  38e3 60                 	rts
   422                          
   423                          ; D0 = D0 * D1 (the low 32 bits). keeps the other registers
   424                          xp_mullo:
   425  38e4 a5008560a5028562   	+MOV32 d0, rt_x
   426  38ec a5048564a5068566   	+MOV32 d1, rt_y
   427  38f4 20f600             	jsr rt_mulu32
   428  38f7 a5688500a56a8502   	+MOV32 rt_r, d0
   429  38ff 60                 	rts
   430                          
   431                          ; an assignment target at A5 (variable or array element) -> A1 data, D7 kind
   432                          target:
   433  3900 201335             	jsr getname
   434  3903 a734               	lda [a5]
   435  3905 29ff00             	and #$00ff
   436  3908 c92800             	cmp #'('
   437  390b f003               	beq @a
   438  390d 4cc336             	jmp scalar
   439                          @a:
   440  3910 a90100             	lda #1				; make the array if it isn't there
   441  3913 8514               	sta d5
   442  3915 6416               	stz d5+2
   443                          	; fall into arrayref
   444                          
   445                          ; an array element: D_NAME, kind D7, A5 at the (. The array has to have been made with
   446                          ; DIM (D5 isn't used any more)
   447                          ; -> A1 element, D7 kind
   448                          arrayref:
   449  3917 a514               	lda d5
   450  3919 48                 	pha
   451  391a 3b                 	tsc
   452  391b 38                 	sec
   453  391c e94800             	sbc #SUBBLK
   454  391f 1b                 	tcs
   455  3920 201d38             	jsr subscripts
   456  3923 a349               	lda SUBBLK+1,s
   457  3925 8514               	sta d5
   458  3927 a51c               	lda d7
   459  3929 098000             	ora #$80
   460  392c 851c               	sta d7
   461  392e 20f035             	jsr findvar
   462  3931 d006               	bne @have
   463  3933 a91a004c931c       	+ERROR E_AN			; no DIM for it
   464                          @have:
   465  3939 209e36             	jsr vardata			; A1 = ndims.w, counts
   466  393c a724               	lda [a1]
   467  393e c518               	cmp d6
   468  3940 f006               	beq @nd
   469                          @bs:
   470  3942 a90a004c931c       	+ERROR E_BS
   471                          @nd:
   472  3948 18a5246902008524...	+ADDI32 2, a1
   473                          	; offset = ((i0 * c1 + i1) * c2 + i2) ...
   474  3957 64006402           	+CLR32 d0
   475  395b 3b                 	tsc
   476  395c 1a                 	inc
   477  395d 8548               	sta t2				; the indexes
   478  395f 644a               	stz t2+2
   479  3961 644c               	stz t3
   480                          @o:
   481  3963 a724               	lda [a1]			; count
   482  3965 8504               	sta d1
   483  3967 a00200             	ldy #2
   484  396a b724               	lda [a1],y
   485  396c 8506               	sta d1+2
   486  396e 18a5246904008524...	+ADDI32 4, a1
   487  397d a44c               	ldy t3				; index
   488  397f b748               	lda [t2],y
   489  3981 8508               	sta d2
   490  3983 c8                 	iny
   491  3984 c8                 	iny
   492  3985 b748               	lda [t2],y
   493  3987 850a               	sta d2+2
   494  3989 a50ac506d004a508...	+CMP32 d1, d2
   495  3993 b0ad               	bcs @bs
   496  3995 20e438             	jsr xp_mullo
   497  3998 18a50065088500a5...	+ADD32 d2, d0
   498  39a5 a54c               	lda t3
   499  39a7 18                 	clc
   500  39a8 690400             	adc #4
   501  39ab 854c               	sta t3
   502  39ad 4a                 	lsr
   503  39ae 4a                 	lsr
   504  39af c518               	cmp d6
   505  39b1 d0b0               	bne @o
   506  39b3 a51c               	lda d7
   507  39b5 297f00             	and #$007f
   508  39b8 851c               	sta d7
   509  39ba aa                 	tax
   510  39bb bdbe36             	lda ksize,x
   511  39be 29ff00             	and #$00ff
   512  39c1 8504               	sta d1
   513  39c3 6406               	stz d1+2
   514  39c5 20e438             	jsr xp_mullo
   515  39c8 18a52465008524a5...	+ADD32 d0, a1
   516  39d5 3b                 	tsc
   517  39d6 18                 	clc
   518  39d7 694a00             	adc #SUBBLK+2
   519  39da 1b                 	tcs
   520  39db 60                 	rts
   521                          
   522                          ; make array D_NAME of kind D7 (bit 7 set or not) with D6 dimensions, counts at A2
   523                          makearray:
   524  39dc a51c               	lda d7
   525  39de 098000             	ora #$80
   526  39e1 851c               	sta d7
   527  39e3 a90100             	lda #1				; elements
   528  39e6 8510               	sta d4
   529  39e8 6412               	stz d4+2
   530  39ea 644c               	stz t3
   531                          @t:
   532  39ec a44c               	ldy t3
   533  39ee b728               	lda [a2],y
   534  39f0 8564               	sta rt_y
   535  39f2 c8                 	iny
   536  39f3 c8                 	iny
   537  39f4 b728               	lda [a2],y
   538  39f6 8566               	sta rt_y+2
   539  39f8 0564               	ora rt_y
   540  39fa f018               	beq @fc
   541  39fc a5108560a5128562   	+MOV32 d4, rt_x
   542  3a04 20f600             	jsr rt_mulu32
   543  3a07 a56c               	lda rt_r+4
   544  3a09 056e               	ora rt_r+6
   545  3a0b d007               	bne @fc
   546  3a0d a56a               	lda rt_r+2
   547  3a0f c90001             	cmp #$0100
   548  3a12 9006               	bcc @k
   549                          @fc:
   550  3a14 a906004c931c       	+ERROR E_FC
   551                          @k:
   552  3a1a a5688510a56a8512   	+MOV32 rt_r, d4
   553  3a22 a54c               	lda t3
   554  3a24 18                 	clc
   555  3a25 690400             	adc #4
   556  3a28 854c               	sta t3
   557  3a2a 4a                 	lsr
   558  3a2b 4a                 	lsr
   559  3a2c c518               	cmp d6
   560  3a2e d0bc               	bne @t
   561  3a30 a51c               	lda d7
   562  3a32 297f00             	and #$007f
   563  3a35 aa                 	tax
   564  3a36 bdbe36             	lda ksize,x
   565  3a39 29ff00             	and #$00ff
   566  3a3c 8504               	sta d1
   567  3a3e 6406               	stz d1+2
   568  3a40 a5108500a5128502   	+MOV32 d4, d0
   569  3a48 20e438             	jsr xp_mullo			; bytes of elements
   570  3a4b d41ad418           	+PUSH32 d6
   571  3a4f d42ad428           	+PUSH32 a2
   572  3a53 a518               	lda d6
   573  3a55 0a                 	asl
   574  3a56 0a                 	asl
   575  3a57 1a                 	inc
   576  3a58 1a                 	inc
   577  3a59 18                 	clc
   578  3a5a 6500               	adc d0
   579  3a5c 8518               	sta d6				; data size
   580  3a5e a502               	lda d0+2
   581  3a60 690000             	adc #0
   582  3a63 851a               	sta d6+2
   583  3a65 20db36             	jsr newvar
   584  3a68 68852868852a       	+POP32 a2
   585  3a6e 68851868851a       	+POP32 d6
   586  3a74 a518               	lda d6
   587  3a76 8724               	sta [a1]
   588  3a78 18a5246902008524...	+ADDI32 2, a1
   589  3a87 a518               	lda d6
   590  3a89 0a                 	asl
   591  3a8a 0a                 	asl
   592  3a8b 854c               	sta t3
   593  3a8d a00000             	ldy #0
   594                          @c:
   595  3a90 b728               	lda [a2],y
   596  3a92 9724               	sta [a1],y
   597  3a94 c8                 	iny
   598  3a95 c8                 	iny
   599  3a96 c44c               	cpy t3
   600  3a98 d0f6               	bne @c
   601  3a9a 60                 	rts
   602                          
   603                          ; store VA in the variable at A1 of kind D7
   604                          assign:
   605  3a9b a51c               	lda d7
   606  3a9d c90400             	cmp #K_STR
   607  3aa0 f079               	beq @str
   608  3aa2 a08000b738         	+LDD D_VA
   609  3aa7 c90300             	cmp #T_STR
   610  3aaa f07c               	beq @tm
   611  3aac 18a5386980008520...	+LEAD D_VA, a0
   612  3abb a51c               	lda d7
   613  3abd c90300             	cmp #K_FLT
   614  3ac0 f03a               	beq @flt
   615  3ac2 d426d424           	+PUSH32 a1
   616  3ac6 d41ed41c           	+PUSH32 d7
   617  3aca 209874             	jsr toint
   618  3acd 68851c68851e       	+POP32 d7
   619  3ad3 688524688526       	+POP32 a1
   620  3ad9 a00000             	ldy #0
   621  3adc a51c               	lda d7
   622  3ade c90100             	cmp #K_INT
   623  3ae1 f00e               	beq @i32
   624  3ae3 a500               	lda d0
   625  3ae5 8724               	sta [a1]
   626  3ae7 a00200             	ldy #2
   627  3aea a502               	lda d0+2
   628  3aec 9724               	sta [a1],y
   629  3aee a00400             	ldy #4
   630                          @i32:
   631  3af1 a504               	lda d1
   632  3af3 9724               	sta [a1],y
   633  3af5 c8                 	iny
   634  3af6 c8                 	iny
   635  3af7 a506               	lda d1+2
   636  3af9 9724               	sta [a1],y
   637  3afb 60                 	rts
   638                          @flt:
   639  3afc d426d424           	+PUSH32 a1
   640  3b00 20f074             	jsr toflt
   641  3b03 68852c68852e       	+POP32 a3
   642  3b09 18a5386984008520...	+LEAD D_VA+4, a0
   643  3b18 4cc873             	jmp fcopy
   644                          @str:
   645  3b1b a08000b738         	+LDD D_VA
   646  3b20 c90300             	cmp #T_STR
   647  3b23 d003               	bne @tm
   648  3b25 4c977c             	jmp strassign
   649                          @tm:
   650  3b28 a903004c931c       	+ERROR E_TM
   651                          
   652                          ; load the variable at A1 of kind D7 into VA
   653                          loadvar:
   654  3b2e 18a5386980008520...	+LEAD D_VA, a0
   655  3b3d a51c               	lda d7
   656  3b3f c90100             	cmp #K_INT
   657  3b42 f039               	beq @i32
   658  3b44 a20800             	ldx #8
   659  3b47 a00100             	ldy #T_INT
   660  3b4a c90400             	cmp #K_STR
   661  3b4d d003               	bne @nf
   662  3b4f a00300             	ldy #T_STR
   663                          @nf:
   664  3b52 c90300             	cmp #K_FLT
   665  3b55 d006               	bne @cp
   666  3b57 a00200             	ldy #T_FLT
   667  3b5a a20a00             	ldx #10
   668                          @cp:
   669  3b5d 98                 	tya
   670  3b5e 8720               	sta [a0]			; the type
   671  3b60 18a5386984008540...	+LEAD D_VA+4, t0
   672  3b6f a00000             	ldy #0
   673                          @l:
   674  3b72 b724               	lda [a1],y
   675  3b74 9740               	sta [t0],y
   676  3b76 c8                 	iny
   677  3b77 c8                 	iny
   678  3b78 ca                 	dex
   679  3b79 ca                 	dex
   680  3b7a d0f6               	bne @l
   681  3b7c 60                 	rts
   682                          @i32:
   683  3b7d a724               	lda [a1]
   684  3b7f 8504               	sta d1
   685  3b81 a00200             	ldy #2
   686  3b84 b724               	lda [a1],y
   687  3b86 8506               	sta d1+2
   688  3b88 a20000             	ldx #0
   689  3b8b c90080             	cmp #$8000
   690  3b8e 9001               	bcc @p
   691  3b90 ca                 	dex
   692                          @p:
   693  3b91 8600               	stx d0
   694  3b93 8602               	stx d0+2
   695  3b95 4c6580             	jmp setint
   696                          
   697                          ; ---------------------------------------------------------------- expressions
   698                          
   699                          ; evaluate the expression at A5 into VA
   700                          eval:
   701  3b98 3b                 	tsc
   702  3b99 c90020             	cmp #STKLIMIT
   703  3b9c b006               	bcs ex_xor
   704  3b9e a90e004c931c       	+ERROR E_ST
   705                          
   706                          ex_xor:
   707  3ba4 a20000             	ldx #xp_dxor-xp_d
   708  3ba7 8021               	bra xp_level
   709                          ex_or:
   710  3ba9 a20800             	ldx #xp_dor-xp_d
   711  3bac 801c               	bra xp_level
   712                          ex_and:
   713  3bae a21000             	ldx #xp_dand-xp_d
   714  3bb1 8017               	bra xp_level
   715                          ex_add:
   716  3bb3 a21800             	ldx #xp_dadd-xp_d
   717  3bb6 8012               	bra xp_level
   718                          ex_mod:
   719  3bb8 a22000             	ldx #xp_dmod-xp_d
   720  3bbb 800d               	bra xp_level
   721                          ex_idiv:
   722  3bbd a22800             	ldx #xp_didiv-xp_d
   723  3bc0 8008               	bra xp_level
   724                          ex_mul:
   725  3bc2 a23000             	ldx #xp_dmul-xp_d
   726  3bc5 8003               	bra xp_level
   727                          ex_pow:
   728  3bc7 a23800             	ldx #xp_dpow-xp_d
   729                          	; fall into xp_level
   730                          
   731                          ; a level of binary operators: X = its descriptor in xp_d. left operand, then while one of
   732                          ; the level's operators follows: push VA, the right operand, VA = VB op VA
   733                          xp_level:
   734  3bca da                 	phx
   735  3bcb fc2d3c             	jsr (xp_d,x)
   736                          @l:
   737  3bce 208d0f             	jsr peek
   738  3bd1 a301               	lda 1,s
   739  3bd3 aa                 	tax
   740  3bd4 a500               	lda d0
   741  3bd6 29ff00             	and #$00ff
   742  3bd9 8540               	sta t0
   743  3bdb bd313c             	lda xp_d+4,x
   744  3bde 29ff00             	and #$00ff
   745  3be1 c540               	cmp t0
   746  3be3 f00f               	beq @o1
   747  3be5 bd333c             	lda xp_d+6,x
   748  3be8 29ff00             	and #$00ff
   749  3beb c540               	cmp t0
   750  3bed d03c               	bne @r
   751  3bef bd343c             	lda xp_d+7,x
   752  3bf2 8003               	bra @o
   753                          @o1:
   754  3bf4 bd323c             	lda xp_d+5,x
   755                          @o:
   756  3bf7 29ff00             	and #$00ff
   757  3bfa 48                 	pha				; the operator
   758  3bfb e634d002e636       	+INC32 a5
   759  3c01 a08e00b738488888...	+PUSHVA
   760  3c0e a313               	lda 16+2+1,s			; the level (under VA and the operator)
   761  3c10 aa                 	tax
   762  3c11 fc2f3c             	jsr (xp_d+2,x)
   763  3c14 a09000689738c8c8...	+POPVB
   764  3c21 68                 	pla
   765  3c22 8500               	sta d0
   766  3c24 6402               	stz d0+2
   767  3c26 207b3f             	jsr binop
   768  3c29 80a3               	bra @l
   769                          @r:
   770  3c2b fa                 	plx
   771  3c2c 60                 	rts
   772                          
   773                          ; the levels: left operand, right operand, then two operator characters with their
   774                          ; OP_ codes (the same one twice when the level has one operator)
   775                          xp_d:
   776                          xp_dxor:
   777  3c2d a93ba93b           	!word ex_or, ex_or
   778  3c31 c60ac60a           	!byte TK_XOR, OP_XOR, TK_XOR, OP_XOR
   779                          xp_dor:
   780  3c35 ae3bae3b           	!word ex_and, ex_and
   781  3c39 c509c509           	!byte TK_OR, OP_OR, TK_OR, OP_OR
   782                          xp_dand:
   783  3c3d 6d3c6d3c           	!word ex_not, ex_not
   784  3c41 c408c408           	!byte TK_AND, OP_AND, TK_AND, OP_AND
   785                          xp_dadd:
   786  3c45 b83bb83b           	!word ex_mod, ex_mod
   787  3c49 2b012d02           	!byte '+', OP_ADD, '-', OP_SUB
   788                          xp_dmod:
   789  3c4d bd3bbd3b           	!word ex_idiv, ex_idiv
   790  3c51 c806c806           	!byte TK_MOD, OP_MOD, TK_MOD, OP_MOD
   791                          xp_didiv:
   792  3c55 c23bc23b           	!word ex_mul, ex_mul
   793  3c59 5c055c05           	!byte 92, OP_IDIV, 92, OP_IDIV	; backslash
   794                          xp_dmul:
   795  3c5d 273d273d           	!word ex_neg, ex_neg
   796  3c61 2a032f04           	!byte '*', OP_MUL, '/', OP_DIV
   797                          xp_dpow:
   798  3c65 af3d2c3d           	!word primary, powarg		; the right side of ^ can have a sign (2^-1)
   799  3c69 5e075e07           	!byte '^', OP_POW, '^', OP_POW
   800                          
   801                          ex_not:
   802  3c6d 208d0f             	jsr peek
   803  3c70 a500               	lda d0
   804  3c72 29ff00             	and #$00ff
   805  3c75 c9c700             	cmp #TK_NOT
   806  3c78 d03a               	bne ex_rel
   807  3c7a e634d002e636       	+INC32 a5
   808  3c80 206d3c             	jsr ex_not
   809  3c83 18a5386980008520...	+LEAD D_VA, a0
   810  3c92 209874             	jsr toint
   811  3c95 a50049ffff8500a5...	+NOT32 d0
   812  3ca3 a50449ffff8504a5...	+NOT32 d1
   813  3cb1 4c6580             	jmp setint
   814                          
   815                          ex_rel:
   816  3cb4 20b33b             	jsr ex_add
   817                          @l:
   818  3cb7 208d0f             	jsr peek
   819  3cba a20000             	ldx #0				; mask
   820  3cbd a500               	lda d0
   821                          @o:
   822  3cbf 29ff00             	and #$00ff
   823  3cc2 c93d00             	cmp #'='
   824  3cc5 d006               	bne @lt
   825  3cc7 8a                 	txa
   826  3cc8 090100             	ora #1
   827  3ccb 8014               	bra @n
   828                          @lt:
   829  3ccd c93c00             	cmp #'<'
   830  3cd0 d006               	bne @gt
   831  3cd2 8a                 	txa
   832  3cd3 090200             	ora #2
   833  3cd6 8009               	bra @n
   834                          @gt:
   835  3cd8 c93e00             	cmp #'>'
   836  3cdb d00f               	bne @e
   837  3cdd 8a                 	txa
   838  3cde 090400             	ora #4
   839                          @n:
   840  3ce1 aa                 	tax
   841  3ce2 e634d002e636       	+INC32 a5
   842  3ce8 a734               	lda [a5]
   843  3cea 80d3               	bra @o
   844                          @e:
   845  3cec 8a                 	txa
   846  3ced f031               	beq @r
   847  3cef c90700             	cmp #7				; <=> isn't an operator
   848  3cf2 f02d               	beq @sn
   849  3cf4 48                 	pha
   850  3cf5 a08e00b738488888...	+PUSHVA
   851  3d02 20b33b             	jsr ex_add
   852  3d05 a09000689738c8c8...	+POPVB
   853  3d12 68                 	pla
   854  3d13 18                 	clc
   855  3d14 691000             	adc #OP_REL
   856  3d17 8500               	sta d0
   857  3d19 6402               	stz d0+2
   858  3d1b 207b3f             	jsr binop
   859  3d1e 8097               	bra @l
   860                          @r:
   861  3d20 60                 	rts
   862                          @sn:
   863  3d21 a900004c931c       	+ERROR E_SN
   864                          
   865                          ; unary minus binds less tightly than ^ (-2^2 is -4)
   866                          ex_neg:
   867  3d27 a2c73b             	ldx #ex_pow
   868  3d2a 8003               	bra xp_sign
   869                          powarg:					; the right side of ^ can have a sign (2^-1)
   870  3d2c a2af3d             	ldx #primary
   871                          	; fall into xp_sign
   872                          
   873                          ; signs, then the operand: X = the routine for the operand without a sign
   874                          xp_sign:
   875  3d2f ca                 	dex
   876  3d30 da                 	phx				; rts goes to it
   877                          @l:
   878  3d31 208d0f             	jsr peek
   879  3d34 a500               	lda d0
   880  3d36 29ff00             	and #$00ff
   881  3d39 c92b00             	cmp #'+'
   882  3d3c d008               	bne @m
   883  3d3e e634d002e636       	+INC32 a5
   884  3d44 80eb               	bra @l
   885                          @m:
   886  3d46 c92d00             	cmp #'-'
   887  3d49 f001               	beq @n
   888  3d4b 60                 	rts				; to the routine
   889                          @n:
   890  3d4c e634d002e636       	+INC32 a5
   891  3d52 a301               	lda 1,s
   892  3d54 aa                 	tax
   893  3d55 e8                 	inx
   894  3d56 202f3d             	jsr xp_sign
   895  3d59 68                 	pla
   896                          	; fall into negva
   897                          
   898                          ; VA = -VA
   899                          negva:
   900  3d5a a08000b738         	+LDD D_VA
   901  3d5f c90100             	cmp #T_INT
   902  3d62 d032               	bne @f
   903  3d64 18a5386980008520...	+LEAD D_VA, a0
   904  3d73 209874             	jsr toint
   905  3d76 38                 	sec
   906  3d77 a90000             	lda #0
   907  3d7a e504               	sbc d1
   908  3d7c 8504               	sta d1
   909  3d7e a90000             	lda #0
   910  3d81 e506               	sbc d1+2
   911  3d83 8506               	sta d1+2
   912  3d85 a90000             	lda #0
   913  3d88 e500               	sbc d0
   914  3d8a 8500               	sta d0
   915  3d8c a90000             	lda #0
   916  3d8f e502               	sbc d0+2
   917  3d91 8502               	sta d0+2
   918  3d93 4c6580             	jmp setint
   919                          @f:
   920  3d96 c90200             	cmp #T_FLT
   921  3d99 d00e               	bne @tm
   922  3d9b a08d00             	ldy #D_VA+13			; the sign is the top bit of the last byte
   923  3d9e e220               	+A8
   924  3da0 b738               	lda [a6],y
   925  3da2 4980               	eor #$80
   926  3da4 9738               	sta [a6],y
   927  3da6 c220               	+A16
   928  3da8 60                 	rts
   929                          @tm:
   930  3da9 a903004c931c       	+ERROR E_TM
   931                          
   932                          primary:
   933  3daf 3b                 	tsc
   934  3db0 c90020             	cmp #STKLIMIT
   935  3db3 9029               	bcc @st
   936  3db5 208d0f             	jsr peek
   937  3db8 a500               	lda d0
   938  3dba 29ff00             	and #$00ff
   939  3dbd 20a435             	jsr xp_digit
   940  3dc0 9028               	bcc @num
   941  3dc2 c92e00             	cmp #'.'
   942  3dc5 f023               	beq @num
   943  3dc7 c92600             	cmp #'&'
   944  3dca f01e               	beq @num
   945  3dcc c92200             	cmp #34
   946  3dcf f031               	beq @str
   947  3dd1 c92800             	cmp #'('
   948  3dd4 f067               	beq @par
   949  3dd6 209735             	jsr xp_alpha
   950  3dd9 9073               	bcc @var
   951  3ddb 4c823e             	jmp xp_ptok
   952                          @st:
   953  3dde a90e004c931c       	+ERROR E_ST
   954                          @sn:
   955  3de4 a900004c931c       	+ERROR E_SN
   956                          @num:
   957  3dea a5348520a5368522   	+MOV32 a5, a0
   958  3df2 209b78             	jsr parsenum
   959  3df5 a500               	lda d0
   960  3df7 30eb               	bmi @sn				; D0 = -1: not a number
   961  3df9 a5208534a5228536   	+MOV32 a0, a5
   962  3e01 60                 	rts
   963                          @str:
   964  3e02 e634d002e636       	+INC32 a5
   965  3e08 a5348500a5368502   	+MOV32 a5, d0			; the pointer
   966  3e10 a00000             	ldy #0
   967                          @sl:
   968  3e13 b734               	lda [a5],y
   969  3e15 29ff00             	and #$00ff
   970  3e18 f00c               	beq @se
   971  3e1a c8                 	iny
   972  3e1b c92200             	cmp #34
   973  3e1e d0f3               	bne @sl
   974  3e20 88                 	dey				; the closing quote isn't part of it
   975  3e21 8404               	sty d1
   976  3e23 c8                 	iny
   977  3e24 8002               	bra @sz
   978                          @se:
   979  3e26 8404               	sty d1
   980                          @sz:
   981  3e28 6406               	stz d1+2
   982  3e2a 98                 	tya
   983  3e2b 18                 	clc
   984  3e2c 6534               	adc a5
   985  3e2e 8534               	sta a5
   986  3e30 a536               	lda a5+2
   987  3e32 690000             	adc #0
   988  3e35 8536               	sta a5+2
   989  3e37 a90300             	lda #T_STR
   990  3e3a 4cf63e             	jmp xp_setv
   991                          @par:
   992  3e3d e634d002e636       	+INC32 a5
   993  3e43 20983b             	jsr eval
   994  3e46 a92900             	lda #')'
   995  3e49 8500               	sta d0
   996  3e4b 4c9e0f             	jmp expect
   997                          @var:
   998  3e4e 201335             	jsr getname
   999  3e51 a734               	lda [a5]
  1000  3e53 29ff00             	and #$00ff
  1001  3e56 c92800             	cmp #'('
  1002  3e59 d00a               	bne @scalar
  1003  3e5b 6414               	stz d5
  1004  3e5d 6416               	stz d5+2
  1005  3e5f 201739             	jsr arrayref
  1006  3e62 4c2e3b             	jmp loadvar
  1007                          @scalar:
  1008  3e65 20f035             	jsr findvar
  1009  3e68 f006               	beq @zero
  1010  3e6a 209e36             	jsr vardata
  1011  3e6d 4c2e3b             	jmp loadvar
  1012                          @zero:
  1013  3e70 18a53869b0008524...	+LEAD D_VZERO, a1		; a variable that doesn't exist yet reads as 0 or ""
  1014  3e7f 4c2e3b             	jmp loadvar
  1015                          
  1016                          ; primary: a token (a function, CALL, LOMEM, HIMEM, FN, a two byte token)
  1017                          xp_ptok:
  1018  3e82 c9cd00             	cmp #TK_FIRSTFN
  1019  3e85 9013               	bcc @kw
  1020  3e87 c9f900             	cmp #TK_LASTFN+1
  1021  3e8a b03a               	bcs @ext
  1022  3e8c e634d002e636       	+INC32 a5
  1023  3e92 e9cc00             	sbc #TK_FIRSTFN-1		; carry is clear
  1024  3e95 0a                 	asl
  1025  3e96 aa                 	tax
  1026  3e97 7c233f             	jmp (fntab,x)
  1027                          @kw:
  1028  3e9a e634d002e636       	+INC32 a5
  1029  3ea0 c9a400             	cmp #TK_CALL
  1030  3ea3 d003               	bne @k1
  1031  3ea5 4ced85             	jmp fn_call
  1032                          @k1:
  1033  3ea8 c9ad00             	cmp #TK_LOMEM
  1034  3eab d003               	bne @k2
  1035  3ead 4ccd85             	jmp fn_lomem
  1036                          @k2:
  1037  3eb0 c9ae00             	cmp #TK_HIMEM
  1038  3eb3 d003               	bne @k3
  1039  3eb5 4cd885             	jmp fn_himem
  1040                          @k3:
  1041  3eb8 c9cc00             	cmp #TK_FN
  1042  3ebb d003               	bne @sn
  1043  3ebd 4c8e52             	jmp fn_user
  1044                          @sn:
  1045  3ec0 a900004c931c       	+ERROR E_SN
  1046                          ; a two byte token in an expression
  1047                          @ext:
  1048  3ec6 c9ff00             	cmp #TK_EXT
  1049  3ec9 d0f5               	bne @sn
  1050  3ecb e634d002e636       	+INC32 a5
  1051  3ed1 a734               	lda [a5]
  1052  3ed3 29ff00             	and #$00ff
  1053  3ed6 e634d002e636       	+INC32 a5
  1054  3edc c91300             	cmp #TX_TEXTWIDTH
  1055  3edf d003               	bne @x1
  1056  3ee1 4c6873             	jmp fn_textwidth
  1057                          @x1:
  1058  3ee4 c90200             	cmp #TX_FIRSTFN
  1059  3ee7 90d7               	bcc @sn
  1060  3ee9 c90c00             	cmp #TX_LASTFN+1
  1061  3eec b0d2               	bcs @sn
  1062  3eee e90100             	sbc #TX_FIRSTFN-1		; carry is clear
  1063  3ef1 0a                 	asl
  1064  3ef2 aa                 	tax
  1065  3ef3 7c0f3f             	jmp (fntab2,x)
  1066                          
  1067                          
  1068                          ; VA = type A, data D0:D1 (8 bytes)
  1069                          xp_setv:
  1070  3ef6 a08000             	ldy #D_VA
  1071  3ef9 9738               	sta [a6],y
  1072  3efb a20000             	ldx #0
  1073  3efe a08400             	ldy #D_VA+4
  1074                          @l:
  1075  3f01 b500               	lda d0,x
  1076  3f03 9738               	sta [a6],y
  1077  3f05 c8                 	iny
  1078  3f06 c8                 	iny
  1079  3f07 e8                 	inx
  1080  3f08 e8                 	inx
  1081  3f09 e00800             	cpx #8
  1082  3f0c d0f3               	bne @l
  1083  3f0e 60                 	rts
  1084                          
  1085                          fntab2:
  1086  3f0f be8330833e834583...	!word fn_time,fn_tyear,fn_tmonth,fn_tdom,fn_tdow,fn_thour,fn_tminute,fn_tsecond
  1087  3f1f 37836883           	!word fn_tms,fn_tepoch
  1088                          
  1089                          fntab:
  1090  3f23 7581ba810d821782...	!word fn_sgn,fn_int,fn_fix,fn_abs,fn_sqr,fn_rnd,fn_log,fn_log
  1091  3f33 5a8265826d827582...	!word fn_log10,fn_exp,fn_sin,fn_cos,fn_tan,fn_atn,fn_asn,fn_acs
  1092  3f43 9782ab848e85a685...	!word fn_pi,fn_root,fn_peek,fn_fre,fn_len,fn_asc,fn_val,fn_chr
  1093  3f53 d78673878287ae87...	!word fn_str,fn_left,fn_right,fn_mid,fn_hex,fn_dec,fn_instr
  1094  3f61 9d8a0d8b1f8b248b...	!word fn_string,fn_space,fn_ucase,fn_lcase,fn_inkey,fn_pos,fn_cint,fn_err,fn_erl,fn_rndbyte,fn_irnd
  1095  3f77 4e94f894           	!word fn_eof,fn_lof
  1096                          
  1097                          ; ---------------------------------------------------------------- operators
  1098                          
  1099                          ; VA = VB op VA, D0 = the operator (D7 = it too, as on the 68000). The operator stays on
  1100                          ; the stack (3,s in xp_bop) so no callee has to keep D7
  1101                          binop:
  1102  3f7b a500               	lda d0
  1103  3f7d 851c               	sta d7
  1104  3f7f 641e               	stz d7+2
  1105  3f81 48                 	pha
  1106  3f82 20873f             	jsr xp_bop
  1107  3f85 68                 	pla
  1108  3f86 60                 	rts
  1109                          
  1110                          xp_bop:
  1111  3f87 a08000b738         	+LDD D_VA
  1112  3f8c aa                 	tax
  1113  3f8d a09000b738         	+LDD D_VB
  1114  3f92 c90300             	cmp #T_STR
  1115  3f95 d003               	bne @ns
  1116  3f97 4cd140             	jmp @str
  1117                          @ns:
  1118  3f9a e00300             	cpx #T_STR
  1119  3f9d d003               	bne @nt
  1120  3f9f 4cf140             	jmp @tm
  1121                          @nt:
  1122  3fa2 8544               	sta t1				; VB's type
  1123  3fa4 8640               	stx t0				; VA's
  1124  3fa6 a303               	lda 3,s
  1125  3fa8 c91000             	cmp #OP_REL
  1126  3fab b00e               	bcs @mixed
  1127  3fad aa                 	tax
  1128  3fae bd0a41             	lda xp_cls-1,x
  1129  3fb1 29ff00             	and #$00ff
  1130  3fb4 f005               	beq @mixed
  1131  3fb6 4a                 	lsr
  1132  3fb7 b06d               	bcs @float
  1133  3fb9 800e               	bra @int
  1134                          @mixed:
  1135  3fbb a540               	lda t0				; + - * and comparisons: integers if both are
  1136  3fbd c90100             	cmp #T_INT
  1137  3fc0 d064               	bne @float
  1138  3fc2 a544               	lda t1
  1139  3fc4 c90100             	cmp #T_INT
  1140  3fc7 d05d               	bne @float
  1141                          @int:
  1142  3fc9 18a5386990008520...	+LEAD D_VB, a0
  1143  3fd8 209874             	jsr toint
  1144  3fdb d402d400           	+PUSH32 d0
  1145  3fdf d406d404           	+PUSH32 d1
  1146  3fe3 18a5386980008520...	+LEAD D_VA, a0
  1147  3ff2 209874             	jsr toint
  1148  3ff5 a5008508a502850a   	+MOV32 d0, d2
  1149  3ffd a504850ca506850e   	+MOV32 d1, d3
  1150  4005 688504688506       	+POP32 d1
  1151  400b 688500688502       	+POP32 d0
  1152                          	; D0:D1 = left, D2:D3 = right
  1153  4011 a303               	lda 3,s
  1154  4013 c91000             	cmp #OP_REL
  1155  4016 b008               	bcs @icmp
  1156  4018 0a                 	asl
  1157  4019 aa                 	tax
  1158  401a fc1a41             	jsr (xp_it-2,x)
  1159  401d 4c6580             	jmp setint
  1160                          @icmp:
  1161  4020 203375             	jsr cmp64
  1162  4023 829300             	brl @relres
  1163                          @float:
  1164  4026 18a5386990008520...	+LEAD D_VB, a0
  1165  4035 20f074             	jsr toflt
  1166  4038 18a5386980008520...	+LEAD D_VA, a0
  1167  4047 20f074             	jsr toflt
  1168  404a a09400             	ldy #D_VB+4
  1169  404d a20000             	ldx #0
  1170  4050 20f740             	jsr xp_tofp
  1171  4053 a08400             	ldy #D_VA+4
  1172  4056 a21000             	ldx #FPARG-FPACC
  1173  4059 20f740             	jsr xp_tofp
  1174  405c a303               	lda 3,s
  1175  405e c91000             	cmp #OP_REL
  1176  4061 b043               	bcs @fcmp
  1177  4063 aa                 	tax
  1178  4064 bd1441             	lda xp_ft-1,x
  1179  4067 29ff00             	and #$00ff
  1180  406a aa                 	tax
  1181  406b e220               	+A8
  1182  406d a920               	lda #X
  1183  406f 9f00fc1b           	sta IO,x
  1184  4073 c220               	+A16
  1185  4075 a303               	lda 3,s
  1186  4077 c90400             	cmp #OP_DIV
  1187  407a d009               	bne @fk
  1188  407c afbffc1b           	lda FPCOND
  1189  4080 298000             	and #$0080
  1190  4083 d066               	bne @dz
  1191                          @fk:
  1192  4085 203a74             	jsr fcheck
  1193  4088 a20000             	ldx #0
  1194  408b a08400             	ldy #D_VA+4
  1195                          @fc:
  1196  408e bfe0fc1b           	lda FPACC,x
  1197  4092 9738               	sta [a6],y
  1198  4094 c8                 	iny
  1199  4095 c8                 	iny
  1200  4096 e8                 	inx
  1201  4097 e8                 	inx
  1202  4098 e00a00             	cpx #10
  1203  409b d0f1               	bne @fc
  1204  409d a90200             	lda #T_FLT
  1205  40a0 a080009738         	+STD D_VA
  1206  40a5 60                 	rts
  1207                          @fcmp:
  1208  40a6 e220               	+A8
  1209  40a8 a920               	lda #X
  1210  40aa 8f4ffc1b           	sta FP_CMP
  1211  40ae c220               	+A16
  1212  40b0 afbffc1b           	lda FPCOND
  1213  40b4 29ff00             	and #$00ff
  1214  40b7 8510               	sta d4
  1215                          @relres:
  1216                          	; D4 = what was found (1 equal, 2 less, 4 greater); the operator wants op-OP_REL
  1217  40b9 a303               	lda 3,s
  1218  40bb 38                 	sec
  1219  40bc e91000             	sbc #OP_REL
  1220  40bf 2510               	and d4
  1221  40c1 f003               	beq @z
  1222  40c3 a9ffff             	lda #$ffff
  1223                          @z:
  1224  40c6 8500               	sta d0
  1225  40c8 8502               	sta d0+2
  1226  40ca 8504               	sta d1
  1227  40cc 8506               	sta d1+2
  1228  40ce 4c6580             	jmp setint
  1229                          @str:
  1230  40d1 e00300             	cpx #T_STR
  1231  40d4 d01b               	bne @tm
  1232  40d6 a303               	lda 3,s
  1233  40d8 c90100             	cmp #OP_ADD
  1234  40db d003               	bne @s1
  1235  40dd 4ccd7b             	jmp concat
  1236                          @s1:
  1237  40e0 c91000             	cmp #OP_REL
  1238  40e3 900c               	bcc @tm
  1239  40e5 206975             	jsr strcmp
  1240  40e8 82ceff             	brl @relres
  1241                          @dz:
  1242  40eb a905004c931c       	+ERROR E_DZ
  1243                          @tm:
  1244  40f1 a903004c931c       	+ERROR E_TM
  1245                          
  1246                          ; 10 bytes from D_xx(A6) (Y) to FPACC+X (X = 0 or 16 for FPARG)
  1247                          xp_tofp:
  1248  40f7 b738               	lda [a6],y
  1249  40f9 9fe0fc1b           	sta FPACC,x
  1250  40fd c8                 	iny
  1251  40fe c8                 	iny
  1252  40ff e8                 	inx
  1253  4100 e8                 	inx
  1254  4101 8a                 	txa
  1255  4102 290f00             	and #$000f
  1256  4105 c90a00             	cmp #10
  1257  4108 d0ed               	bne xp_tofp
  1258  410a 60                 	rts
  1259                          
  1260                          ; how each operator 1-10 is done: 0 integers if both are, 1 float, 2 integers
  1261                          xp_cls:
  1262  410b 0000000102020102...	!byte 0,0,0,1,2,2,1,2,2,2
  1263                          
  1264                          ; the FP command for + - * / and ^ (the low byte of its address)
  1265                          xp_ft:
  1266  4115 4445424300004e     	!byte <FP_ADD,<FP_SUB,<FP_MUL,<FP_DIV,0,0,<FP_POW
  1267                          
  1268                          ; integer operations: D0:D1 = D0:D1 op D2:D3
  1269                          xp_it:
  1270  411c 30414a4108760000...	!word xp_iadd,xp_isub,mul64,0,divs64,xp_imod,0,xp_iand,xp_ior,xp_ixor
  1271                          
  1272                          xp_iadd:
  1273  4130 18                 	clc
  1274  4131 a504               	lda d1
  1275  4133 650c               	adc d3
  1276  4135 8504               	sta d1
  1277  4137 a506               	lda d1+2
  1278  4139 650e               	adc d3+2
  1279  413b 8506               	sta d1+2
  1280  413d a500               	lda d0
  1281  413f 6508               	adc d2
  1282  4141 8500               	sta d0
  1283  4143 a502               	lda d0+2
  1284  4145 650a               	adc d2+2
  1285  4147 8502               	sta d0+2
  1286  4149 60                 	rts
  1287                          xp_isub:
  1288  414a 38                 	sec
  1289  414b a504               	lda d1
  1290  414d e50c               	sbc d3
  1291  414f 8504               	sta d1
  1292  4151 a506               	lda d1+2
  1293  4153 e50e               	sbc d3+2
  1294  4155 8506               	sta d1+2
  1295  4157 a500               	lda d0
  1296  4159 e508               	sbc d2
  1297  415b 8500               	sta d0
  1298  415d a502               	lda d0+2
  1299  415f e50a               	sbc d2+2
  1300  4161 8502               	sta d0+2
  1301  4163 60                 	rts
  1302                          xp_imod:
  1303  4164 208c76             	jsr divs64
  1304  4167 a5088500a50a8502   	+MOV32 d2, d0
  1305  416f a50c8504a50e8506   	+MOV32 d3, d1
  1306  4177 60                 	rts
  1307                          xp_iand:
  1308  4178 a20600             	ldx #6
  1309                          @l:
  1310  417b b500               	lda d0,x
  1311  417d 3508               	and d2,x
  1312  417f 9500               	sta d0,x
  1313  4181 ca                 	dex
  1314  4182 ca                 	dex
  1315  4183 10f6               	bpl @l
  1316  4185 60                 	rts
  1317                          xp_ior:
  1318  4186 a20600             	ldx #6
  1319                          @l:
  1320  4189 b500               	lda d0,x
  1321  418b 1508               	ora d2,x
  1322  418d 9500               	sta d0,x
  1323  418f ca                 	dex
  1324  4190 ca                 	dex
  1325  4191 10f6               	bpl @l
  1326  4193 60                 	rts
  1327                          xp_ixor:
  1328  4194 a20600             	ldx #6
  1329                          @l:
  1330  4197 b500               	lda d0,x
  1331  4199 5508               	eor d2,x
  1332  419b 9500               	sta d0,x
  1333  419d ca                 	dex
  1334  419e ca                 	dex
  1335  419f 10f6               	bpl @l
  1336  41a1 60                 	rts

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
    65  41a2 a504               	lda d1
    66  41a4 48                 	pha
    67  41a5 a500               	lda d0
    68  41a7 48                 	pha
    69  41a8 a90000             	lda #0
    70  41ab a0e001             	ldy #D_GCNT
    71  41ae 9738               	sta [a6],y
    72  41b0 a92800             	lda #'('
    73  41b3 20f541             	jsr gf_skip
    74  41b6 48                 	pha				; S+1 parentheses?, S+3 fewest, S+5 most
    75                          @l:
    76  41b7 200f42             	jsr gf_int32
    77  41ba a0e001             	ldy #D_GCNT
    78  41bd b738               	lda [a6],y
    79  41bf c305               	cmp 5,s
    80  41c1 b02c               	bcs @sn				; too many
    81  41c3 1a                 	inc
    82  41c4 9738               	sta [a6],y
    83  41c6 3a                 	dec
    84  41c7 0a                 	asl
    85  41c8 0a                 	asl
    86  41c9 69c001             	adc #D_GARG
    87  41cc a8                 	tay
    88  41cd 202742             	jsr gf_std1
    89  41d0 a92c00             	lda #','
    90  41d3 20f541             	jsr gf_skip
    91  41d6 d0df               	bne @l
    92  41d8 68                 	pla
    93  41d9 f008               	beq @c
    94  41db a929008500209e0f   	+EXPECT ')'
    95                          @c:
    96  41e3 a0e001             	ldy #D_GCNT
    97  41e6 b738               	lda [a6],y
    98  41e8 c301               	cmp 1,s
    99  41ea fa                 	plx
   100  41eb fa                 	plx
   101  41ec 9001               	bcc @sn
   102  41ee 60                 	rts
   103                          @sn:
   104  41ef a900004c931c       	+ERROR E_SN
   105                          
   106                          ; A = a character: if it's next (after spaces), take it and return A = 1 (Z clear),
   107                          ; otherwise A = 0 (Z set)
   108                          gf_skip:
   109  41f5 48                 	pha
   110  41f6 208d0f             	jsr peek
   111  41f9 68                 	pla
   112  41fa 4500               	eor d0
   113  41fc 29ff00             	and #$00ff
   114  41ff d00a               	bne @n
   115  4201 e634d002e636       	+INC32 a5
   116  4207 a90100             	lda #1
   117  420a 60                 	rts
   118                          @n:
   119  420b a90000             	lda #0
   120  420e 60                 	rts
   121                          
   122                          ; a whole number that fits in 32 bits (signed) -> D1
   123                          gf_int32:
   124  420f 20ce7f             	jsr evalint
   125  4212 a506               	lda d1+2
   126  4214 0a                 	asl
   127  4215 a90000             	lda #0
   128  4218 9001               	bcc @p
   129  421a 3a                 	dec
   130                          @p:
   131  421b c500               	cmp d0
   132  421d d005               	bne @fc
   133  421f c502               	cmp d0+2
   134  4221 d001               	bne @fc
   135  4223 60                 	rts
   136                          @fc:
   137  4224 4ce880             	jmp fcerr
   138                          
   139                          ; the long at D_xx(A6) (Y = xx) = D1
   140                          gf_std1:
   141  4227 a504               	lda d1
   142  4229 9738               	sta [a6],y
   143  422b c8                 	iny
   144  422c c8                 	iny
   145  422d a506               	lda d1+2
   146  422f 9738               	sta [a6],y
   147  4231 60                 	rts
   148                          
   149                          ; gargs with D0 = A, D1 = X
   150                          gf_ga:
   151  4232 8500               	sta d0
   152  4234 8604               	stx d1
   153  4236 4ca241             	jmp gargs
   154                          
   155                          ; one argument -> D0
   156                          gf_arg1:
   157  4239 a90100             	lda #1
   158  423c aa                 	tax
   159  423d 203242             	jsr gf_ga
   160  4240 a0c001b7388500c8...	+LDD32 D_GARG,d0
   161  424d 60                 	rts
   162                          
   163                          ; the video mode = A
   164                          gf_setmode:
   165  424e e220               	+A8
   166  4250 8f20fc1b           	sta IO_VIDMODE
   167  4254 c220               	+A16
   168  4256 60                 	rts
   169                          
   170                          ; after an error or Ctrl-Z in a graphics mode, go back to text so the message shows
   171                          textback:
   172  4257 af20fc1b           	lda IO_VIDMODE
   173  425b 29ff00             	and #$00ff
   174  425e c90800             	cmp #8
   175  4261 b009               	bcs @r
   176  4263 a90900             	lda #9
   177  4266 204e42             	jsr gf_setmode
   178  4269 4c6924             	jmp st_cls
   179                          @r:
   180  426c 60                 	rts
   181                          
   182                          ; GR(mode): 0, 1, 2 (16 colors) or 4, 5, 6 (4096 colors). Clears the screen
   183                          st_gr:
   184  426d 203942             	jsr gf_arg1
   185  4270 a502               	lda d0+2
   186  4272 d012               	bne @fc
   187  4274 a500               	lda d0
   188  4276 c90700             	cmp #7
   189  4279 b00b               	bcs @fc
   190  427b c90300             	cmp #3
   191  427e f006               	beq @fc
   192  4280 204e42             	jsr gf_setmode
   193  4283 4c0f43             	jmp st_grcls
   194                          @fc:
   195  4286 4ce880             	jmp fcerr
   196                          
   197                          ; TEXT(mode): 8 (40 columns) or 9 (80 columns). Clears the screen
   198                          st_text:
   199  4289 203942             	jsr gf_arg1
   200  428c a502               	lda d0+2
   201  428e d012               	bne @fc
   202  4290 a500               	lda d0
   203  4292 c90800             	cmp #8
   204  4295 f005               	beq @ok
   205  4297 c90900             	cmp #9
   206  429a d006               	bne @fc
   207                          @ok:
   208  429c 204e42             	jsr gf_setmode
   209  429f 4c6924             	jmp st_cls
   210                          @fc:
   211  42a2 4ce880             	jmp fcerr
   212                          
   213                          ; the size of the graphics mode now in use -> D_GW, D_GH, D_GROW, D_GDEEP. Not a
   214                          ; graphics mode: Illegal function call
   215                          gsetup:
   216  42a5 af20fc1b           	lda IO_VIDMODE
   217  42a9 29ff00             	and #$00ff
   218  42ac c90700             	cmp #7
   219  42af b023               	bcs @fc
   220  42b1 c90300             	cmp #3
   221  42b4 f01e               	beq @fc
   222  42b6 0a                 	asl
   223  42b7 0a                 	asl
   224  42b8 0a                 	asl
   225  42b9 aa                 	tax
   226  42ba a0e401             	ldy #D_GW
   227                          @l:
   228  42bd bdd742             	lda gf_modes,x
   229  42c0 c0ea01             	cpy #D_GDEEP
   230  42c3 f008               	beq @b
   231  42c5 9738               	sta [a6],y
   232  42c7 e8                 	inx
   233  42c8 e8                 	inx
   234  42c9 c8                 	iny
   235  42ca c8                 	iny
   236  42cb 80f0               	bra @l
   237                          @b:
   238  42cd e220               	+A8
   239  42cf 9738               	sta [a6],y
   240  42d1 c220               	+A16
   241  42d3 60                 	rts
   242                          @fc:
   243  42d4 4ce880             	jmp fcerr
   244                          gf_modes:
   245  42d7 780044003c000000...	!word 120,68,60,0, 240,136,120,0, 480,272,240,0, 0,0,0,0
   246  42f7 78004400f0000100...	!word 120,68,240,1, 240,136,480,1, 480,272,960,1
   247                          
   248                          ; GRCLS: clear the graphics screen to black
   249                          st_grcls:
   250  430f 20a542             	jsr gsetup
   251  4312 a0e601             	ldy #D_GH
   252  4315 b738               	lda [a6],y
   253  4317 8560               	sta rt_x
   254  4319 a0e801             	ldy #D_GROW
   255  431c b738               	lda [a6],y
   256  431e 8564               	sta rt_y
   257  4320 200800             	jsr rt_mulu16
   258  4323 a5688540a56a8542   	+MOV32 rt_r,t0
   259  432b 46426640           	+LSR32 t0			; words
   260  432f a900008520a91800...	+LDI32 VIDSTART,a0
   261  4339 a00000             	ldy #0
   262                          @c:
   263  433c a90000             	lda #0
   264  433f 9720               	sta [a0],y
   265  4341 c8                 	iny
   266  4342 c8                 	iny
   267  4343 d002               	bne @n
   268  4345 e622               	inc a0+2
   269                          @n:
   270  4347 a540d002c642c640   	+DEC32 t0
   271  434f a5400542           	+TST32 t0
   272  4353 d0e7               	bne @c
   273  4355 60                 	rts
   274                          
   275                          ; GRCOLOR(color): the color for drawing when none is given
   276                          st_grcolor:
   277  4356 203942             	jsr gf_arg1
   278  4359 a502               	lda d0+2
   279  435b d008               	bne @fc
   280  435d a500               	lda d0
   281  435f a0e201             	ldy #D_GRCOLOR
   282  4362 9738               	sta [a6],y
   283  4364 60                 	rts
   284                          @fc:
   285  4365 4ce880             	jmp fcerr
   286                          
   287                          ; D7 = the color to draw with: argument D0 if there are more than D0 arguments, otherwise
   288                          ; GRCOLOR. 16 color modes: 0-15 (GRCOLOR uses its low 4 bits), put in both nibbles.
   289                          ; 4096 color modes: 16 bits (not swapped here: see the top)
   290                          gcolor:
   291  4368 a500               	lda d0
   292  436a a0e001             	ldy #D_GCNT
   293  436d d738               	cmp [a6],y
   294  436f b025               	bcs @def
   295  4371 0a                 	asl
   296  4372 0a                 	asl
   297  4373 69c001             	adc #D_GARG
   298  4376 a8                 	tay
   299  4377 b738               	lda [a6],y
   300  4379 851c               	sta d7
   301  437b c8                 	iny
   302  437c c8                 	iny
   303  437d b738               	lda [a6],y
   304  437f 851e               	sta d7+2
   305  4381 d036               	bne @fc
   306  4383 a0ea01b73829ff00   	+LDDB D_GDEEP
   307  438b d02b               	bne @r
   308  438d a51c               	lda d7
   309  438f c91000             	cmp #16
   310  4392 b025               	bcs @fc
   311  4394 801a               	bra @nib
   312                          @def:
   313  4396 641e               	stz d7+2
   314  4398 a0e201             	ldy #D_GRCOLOR
   315  439b b738               	lda [a6],y
   316  439d 851c               	sta d7
   317  439f a0ea01b73829ff00   	+LDDB D_GDEEP
   318  43a7 d00f               	bne @r
   319  43a9 a51c               	lda d7
   320  43ab 290f00             	and #15
   321  43ae 851c               	sta d7
   322                          @nib:
   323  43b0 0a                 	asl
   324  43b1 0a                 	asl
   325  43b2 0a                 	asl
   326  43b3 0a                 	asl
   327  43b4 051c               	ora d7
   328  43b6 851c               	sta d7
   329                          @r:
   330  43b8 60                 	rts
   331                          @fc:
   332  43b9 4ce880             	jmp fcerr
   333                          
   334                          ; coordinates in D_GARG must be within -32768..32767
   335                          gcoords:
   336  43bc a0e001             	ldy #D_GCNT
   337  43bf b738               	lda [a6],y
   338  43c1 aa                 	tax
   339  43c2 a0c001             	ldy #D_GARG
   340                          @l:
   341  43c5 b738               	lda [a6],y
   342  43c7 0a                 	asl
   343  43c8 a90000             	lda #0
   344  43cb 9001               	bcc @p
   345  43cd 3a                 	dec
   346                          @p:
   347  43ce c8                 	iny
   348  43cf c8                 	iny
   349  43d0 d738               	cmp [a6],y
   350  43d2 d006               	bne @fc
   351  43d4 c8                 	iny
   352  43d5 c8                 	iny
   353  43d6 ca                 	dex
   354  43d7 d0ec               	bne @l
   355  43d9 60                 	rts
   356                          @fc:
   357  43da 4ce880             	jmp fcerr
   358                          
   359                          ; plot (D2, D3) in color D7 (off the screen: nothing). keeps everything but D0/D1/A0
   360                          pset:
   361  43dd a50a               	lda d2+2			; whole coordinates: anything off the screen (however
   362  43df d053               	bne @r				; far) is left out, never wrapped around onto it
   363  43e1 a50e               	lda d3+2
   364  43e3 d04f               	bne @r
   365  43e5 a0e401             	ldy #D_GW
   366  43e8 a508               	lda d2
   367  43ea d738               	cmp [a6],y
   368  43ec b046               	bcs @r
   369  43ee a0e601             	ldy #D_GH
   370  43f1 a50c               	lda d3
   371  43f3 d738               	cmp [a6],y
   372  43f5 b03d               	bcs @r
   373  43f7 8560               	sta rt_x
   374  43f9 a0e801             	ldy #D_GROW
   375  43fc b738               	lda [a6],y
   376  43fe 8564               	sta rt_y
   377  4400 200800             	jsr rt_mulu16
   378  4403 a568               	lda rt_r
   379  4405 8520               	sta a0
   380  4407 a56a               	lda rt_r+2
   381  4409 18                 	clc
   382  440a 691800             	adc #VIDSTART >> 16
   383  440d 8522               	sta a0+2
   384  440f a0ea01b73829ff00   	+LDDB D_GDEEP
   385  4417 f01c               	beq @n
   386  4419 a06607b73829ff00   	+LDDB D_GRAD
   387  4421 f007               	beq @p
   388  4423 20654e             	jsr gradpix			; -> D0, the pixel
   389  4426 a500               	lda d0
   390  4428 8002               	bra @s
   391                          @p:
   392  442a a51c               	lda d7
   393                          @s:
   394  442c 48                 	pha
   395  442d a508               	lda d2
   396  442f 0a                 	asl
   397  4430 a8                 	tay
   398  4431 68                 	pla
   399  4432 9720               	sta [a0],y
   400                          @r:
   401  4434 60                 	rts
   402                          @n:
   403  4435 a508               	lda d2
   404  4437 4a                 	lsr
   405  4438 a8                 	tay				; carry: the odd pixel
   406  4439 e220               	+A8
   407  443b a9f0               	lda #$f0			; the even pixel is the high nibble
   408  443d 9002               	bcc @e
   409  443f a90f               	lda #$0f
   410                          @e:
   411  4441 8582               	sta gf_m
   412  4443 b720               	lda [a0],y
   413  4445 451c               	eor d7
   414  4447 2582               	and gf_m
   415  4449 5720               	eor [a0],y
   416  444b 9720               	sta [a0],y
   417  444d c220               	+A16
   418  444f 60                 	rts
   419                          
   420                          ; the long at X (d2 or d3) at least 0 and the one at X+8 (d4 or d5) at most the word at
   421                          ; D_xx(A6) - 1 (Y = xx: D_GW or D_GH)
   422                          gf_clip:
   423  4450 b502               	lda 2,x
   424  4452 1004               	bpl @a
   425  4454 7400               	stz 0,x
   426  4456 7402               	stz 2,x
   427                          @a:
   428  4458 b738               	lda [a6],y
   429  445a 3a                 	dec
   430  445b 8540               	sta t0
   431  445d d508               	cmp 8,x
   432  445f a90000             	lda #0
   433  4462 f50a               	sbc 10,x
   434  4464 5003               	bvc @v
   435  4466 490080             	eor #$8000
   436                          @v:
   437  4469 1006               	bpl @r
   438  446b a540               	lda t0
   439  446d 9508               	sta 8,x
   440  446f 740a               	stz 10,x
   441                          @r:
   442  4471 60                 	rts
   443                          
   444                          ; a horizontal line from D2 to D4 on row D3 (D2 <= D4). keeps D2-D7
   445                          hline:
   446  4472 a50e               	lda d3+2			; (unsigned: a row above the screen is huge)
   447  4474 d040               	bne @r
   448  4476 a0e601             	ldy #D_GH
   449  4479 a50c               	lda d3
   450  447b d738               	cmp [a6],y
   451  447d b037               	bcs @r
   452  447f d40ad408           	+PUSH32 d2
   453  4483 d412d410           	+PUSH32 d4
   454  4487 a20800             	ldx #d2
   455  448a a0e401             	ldy #D_GW
   456  448d 205044             	jsr gf_clip
   457                          @b:
   458  4490 a510c508a512e50a...	+gf_slt d4,d2
   459  449d 300b               	bmi @e
   460  449f 20dd43             	jsr pset
   461  44a2 e608d002e60a       	+INC32 d2
   462  44a8 80e6               	bra @b
   463                          @e:
   464  44aa 688510688512       	+POP32 d4
   465  44b0 68850868850a       	+POP32 d2
   466                          @r:
   467  44b6 60                 	rts
   468                          
   469                          ; carry set if the longs at X and X+8 are both negative, or both at least the word at
   470                          ; D_xx(A6) (Y = xx)
   471                          gf_off:
   472  44b7 b738               	lda [a6],y
   473  44b9 8580               	sta gf_k
   474  44bb b502               	lda 2,x
   475  44bd 350a               	and 10,x
   476  44bf 3016               	bmi @y
   477  44c1 20cc44             	jsr @ge
   478  44c4 9014               	bcc @r
   479  44c6 8a                 	txa
   480  44c7 18                 	clc
   481  44c8 690800             	adc #8
   482  44cb aa                 	tax
   483                          @ge:
   484  44cc b502               	lda 2,x
   485  44ce 3009               	bmi @n
   486  44d0 d005               	bne @y
   487  44d2 b500               	lda 0,x
   488  44d4 c580               	cmp gf_k
   489  44d6 60                 	rts
   490                          @y:
   491  44d7 38                 	sec
   492  44d8 60                 	rts
   493                          @n:
   494  44d9 18                 	clc
   495                          @r:
   496  44da 60                 	rts
   497                          
   498                          ; D0 = the middle of the longs at X and X+8, worked out without overflowing
   499                          gf_mid:
   500  44db b502               	lda 2,x
   501  44dd c90080             	cmp #$8000
   502  44e0 6a                 	ror
   503  44e1 8502               	sta d0+2
   504  44e3 b500               	lda 0,x
   505  44e5 6a                 	ror
   506  44e6 8500               	sta d0
   507  44e8 b50a               	lda 10,x
   508  44ea c90080             	cmp #$8000
   509  44ed 6a                 	ror
   510  44ee 8542               	sta t0+2
   511  44f0 b508               	lda 8,x
   512  44f2 6a                 	ror
   513  44f3 8540               	sta t0
   514  44f5 b500               	lda 0,x
   515  44f7 3508               	and 8,x
   516  44f9 290100             	and #1
   517  44fc 18                 	clc
   518  44fd 6540               	adc t0
   519  44ff 8540               	sta t0
   520  4501 9002               	bcc @n
   521  4503 e642               	inc t0+2
   522                          @n:
   523  4505 18a50065408500a5...	+ADD32 t0,d0
   524  4512 60                 	rts
   525                          
   526                          ; Z set if the longs at X and X+8 are equal
   527                          gf_eq:
   528  4513 b500               	lda 0,x
   529  4515 d508               	cmp 8,x
   530  4517 d004               	bne @r
   531  4519 b502               	lda 2,x
   532  451b d50a               	cmp 10,x
   533                          @r:
   534  451d 60                 	rts
   535                          
   536                          ; a line from (D2, D3) to (D4, D5) in color D7 (Bresenham)
   537                          dline:
   538                          	; wholly to one side of the screen: nothing to draw
   539  451e a20800             	ldx #d2
   540  4521 a0e401             	ldy #D_GW
   541  4524 20b744             	jsr gf_off
   542  4527 b075               	bcs @r
   543  4529 a20c00             	ldx #d3
   544  452c a0e601             	ldy #D_GH
   545  452f 20b744             	jsr gf_off
   546  4532 b06a               	bcs @r
   547                          	; short enough to step along (every end within +-16384)?
   548  4534 a20800             	ldx #d2
   549                          @k:
   550  4537 b500               	lda 0,x
   551  4539 18                 	clc
   552  453a 690040             	adc #16384
   553  453d a8                 	tay
   554  453e b502               	lda 2,x
   555  4540 690000             	adc #0
   556  4543 d00f               	bne @split
   557  4545 98                 	tya
   558  4546 300c               	bmi @split
   559  4548 e8                 	inx
   560  4549 e8                 	inx
   561  454a e8                 	inx
   562  454b e8                 	inx
   563  454c e01800             	cpx #d5+4
   564  454f d0e6               	bne @k
   565  4551 4cc145             	jmp dline_raw
   566                          @split:
   567                          	; in two at the middle (worked out without overflowing)
   568  4554 d416d414           	+PUSH32 d5
   569  4558 d412d410           	+PUSH32 d4
   570  455c a20c00             	ldx #d3
   571  455f 20db44             	jsr gf_mid
   572  4562 a5008514a5028516   	+MOV32 d0,d5			; the middle y
   573  456a d402d400           	+PUSH32 d0
   574  456e a20800             	ldx #d2
   575  4571 20db44             	jsr gf_mid
   576  4574 a5008510a5028512   	+MOV32 d0,d4			; the middle x
   577  457c d402d400           	+PUSH32 d0
   578  4580 201e45             	jsr dline			; (x0, y0) to the middle
   579  4583 68850868850a       	+POP32 d2
   580  4589 68850c68850e       	+POP32 d3
   581  458f 688510688512       	+POP32 d4
   582  4595 688514688516       	+POP32 d5
   583  459b 4c1e45             	jmp dline			; the middle to (x1, y1)
   584                          @r:
   585  459e 60                 	rts
   586                          
   587                          ; the long at X = its absolute value, the long at X+8 = 1 or -1 (its sign)
   588                          gf_abss:
   589  459f a90100             	lda #1
   590  45a2 9508               	sta 8,x
   591  45a4 740a               	stz 10,x
   592  45a6 b502               	lda 2,x
   593  45a8 1016               	bpl @r
   594  45aa a9ffff             	lda #$ffff
   595  45ad 9508               	sta 8,x
   596  45af 950a               	sta 10,x
   597  45b1 38                 	sec
   598  45b2 a90000             	lda #0
   599  45b5 f500               	sbc 0,x
   600  45b7 9500               	sta 0,x
   601  45b9 a90000             	lda #0
   602  45bc f502               	sbc 2,x
   603  45be 9502               	sta 2,x
   604                          @r:
   605  45c0 60                 	rts
   606                          
   607                          ; a line from (D2, D3) to (D4, D5), every end within +-16384 (Bresenham)
   608                          dline_raw:
   609  45c1 38                 	sec
   610  45c2 a510               	lda d4
   611  45c4 e508               	sbc d2
   612  45c6 8524               	sta a1
   613  45c8 a512               	lda d4+2
   614  45ca e50a               	sbc d2+2
   615  45cc 8526               	sta a1+2
   616  45ce a22400             	ldx #a1
   617  45d1 209f45             	jsr gf_abss			; a1 = dx, a3 = sx
   618  45d4 38                 	sec
   619  45d5 a514               	lda d5
   620  45d7 e50c               	sbc d3
   621  45d9 8528               	sta a2
   622  45db a516               	lda d5+2
   623  45dd e50e               	sbc d3+2
   624  45df 852a               	sta a2+2
   625  45e1 a22800             	ldx #a2
   626  45e4 209f45             	jsr gf_abss			; a4 = sy
   627  45e7 38a90000e5288528...	+NEG32 a2			; -dy
   628  45f6 a5248518a526851a   	+MOV32 a1,d6
   629  45fe 18a51865288518a5...	+ADD32 a2,d6			; err
   630                          @l:
   631  460b 20dd43             	jsr pset
   632  460e a20800             	ldx #d2
   633  4611 201345             	jsr gf_eq
   634  4614 d008               	bne @s
   635  4616 a20c00             	ldx #d3
   636  4619 201345             	jsr gf_eq
   637  461c f05e               	beq @r
   638                          @s:
   639  461e a518               	lda d6
   640  4620 0a                 	asl
   641  4621 8500               	sta d0
   642  4623 a51a               	lda d6+2
   643  4625 2a                 	rol
   644  4626 8502               	sta d0+2			; e2
   645  4628 a500c528a502e52a...	+gf_slt d0,a2
   646  4635 301a               	bmi @n1
   647  4637 18a51865288518a5...	+ADD32 a2,d6
   648  4644 18a508652c8508a5...	+ADD32 a3,d2
   649                          @n1:
   650  4651 a524c500a526e502...	+gf_slt a1,d0
   651  465e 30ab               	bmi @l
   652  4660 18a51865248518a5...	+ADD32 a1,d6
   653  466d 18a50c6530850ca5...	+ADD32 a4,d3
   654  467a 808f               	bra @l
   655                          @r:
   656  467c 60                 	rts
   657                          
   658                          ; d2-d5 = the first four arguments
   659                          gf_ldargs:
   660  467d a20000             	ldx #0
   661  4680 a0c001             	ldy #D_GARG
   662                          @l:
   663  4683 b738               	lda [a6],y
   664  4685 9508               	sta d2,x
   665  4687 c8                 	iny
   666  4688 c8                 	iny
   667  4689 e8                 	inx
   668  468a e8                 	inx
   669  468b e01000             	cpx #16
   670  468e d0f3               	bne @l
   671  4690 60                 	rts
   672                          
   673                          ; PLOT(x, y [, color])
   674                          st_plot:
   675  4691 a90200             	lda #2
   676  4694 a20300             	ldx #3
   677  4697 20a946             	jsr gf_gac
   678  469a 4cdd43             	jmp pset
   679                          
   680                          ; LINE(x1, y1, x2, y2 [, color])
   681                          st_gline:
   682  469d 20a346             	jsr gfour
   683  46a0 4c1e45             	jmp dline
   684                          
   685                          ; the four corners and the color of LINE, RECTANGLE and CIRCLE -> D2-D5, D7
   686                          gfour:
   687  46a3 a90400             	lda #4
   688  46a6 a20500             	ldx #5
   689                          ; A to X arguments, the last one the color: gsetup, D7 = the color, D2-D5 = the arguments
   690                          gf_gac:
   691  46a9 48                 	pha
   692  46aa 203242             	jsr gf_ga
   693  46ad 20a542             	jsr gsetup
   694  46b0 68                 	pla
   695  46b1 8500               	sta d0
   696  46b3 206843             	jsr gcolor
   697  46b6 4c7d46             	jmp gf_ldargs
   698                          
   699                          ; put the corners in order: D2 <= D4, D3 <= D5
   700                          gorder:
   701  46b9 a20800             	ldx #d2
   702  46bc 20c246             	jsr gf_ord
   703  46bf a20c00             	ldx #d3
   704                          ; swap the longs at X and X+8 if the one at X+8 is less (signed)
   705                          gf_ord:
   706  46c2 b508               	lda 8,x
   707  46c4 d500               	cmp 0,x
   708  46c6 b50a               	lda 10,x
   709  46c8 f502               	sbc 2,x
   710  46ca 5003               	bvc @v
   711  46cc 490080             	eor #$8000
   712                          @v:
   713  46cf 3001               	bmi gf_swap
   714  46d1 60                 	rts
   715                          ; swap the longs at X and X+8
   716                          gf_swap:
   717  46d2 b500               	lda 0,x
   718  46d4 b408               	ldy 8,x
   719  46d6 9508               	sta 8,x
   720  46d8 9400               	sty 0,x
   721  46da b502               	lda 2,x
   722  46dc b40a               	ldy 10,x
   723  46de 950a               	sta 10,x
   724  46e0 9402               	sty 2,x
   725  46e2 60                 	rts
   726                          
   727                          ; RECTANGLE(x1, y1, x2, y2 [, color])
   728                          st_rect:
   729  46e3 20a346             	jsr gfour
   730  46e6 20b946             	jsr gorder
   731  46e9 207244             	jsr hline			; top
   732  46ec a20c00             	ldx #d3
   733  46ef 20d246             	jsr gf_swap
   734  46f2 207244             	jsr hline			; bottom
   735  46f5 a20c00             	ldx #d3
   736  46f8 20d246             	jsr gf_swap
   737  46fb d416d414           	+PUSH32 d5
   738  46ff d412d410           	+PUSH32 d4
   739  4703 d40ed40c           	+PUSH32 d3
   740  4707 d40ad408           	+PUSH32 d2
   741  470b a5088510a50a8512   	+MOV32 d2,d4
   742  4713 201e45             	jsr dline			; left
   743  4716 68850868850a       	+POP32 d2
   744  471c 68850c68850e       	+POP32 d3
   745  4722 688510688512       	+POP32 d4
   746  4728 688514688516       	+POP32 d5
   747  472e a5108508a512850a   	+MOV32 d4,d2
   748  4736 4c1e45             	jmp dline			; right
   749                          
   750                          ; FILLRECTANGLE(x1, y1, x2, y2 [, color])
   751                          st_fillrect:
   752  4739 20a346             	jsr gfour
   753                          fillrect_core:
   754  473c 20b946             	jsr gorder
   755  473f a20c00             	ldx #d3				; only the rows on the screen
   756  4742 a0e601             	ldy #D_GH
   757  4745 205044             	jsr gf_clip
   758                          @l:
   759  4748 a514c50ca516e50e...	+gf_slt d5,d3
   760  4755 300b               	bmi @r
   761  4757 207244             	jsr hline
   762  475a e60cd002e60e       	+INC32 d3
   763  4760 80e6               	bra @l
   764                          @r:
   765  4762 60                 	rts
   766                          
   767                          ; CIRCLE(x1, y1, x2, y2 [, color]): the circle (or ellipse) that fits in the rectangle
   768                          st_circle:
   769  4763 6418               	stz d6
   770  4765 641a               	stz d6+2
   771  4767 8007               	bra ellipse
   772                          ; FILLCIRCLE(x1, y1, x2, y2 [, color])
   773                          st_fillcircle:
   774  4769 a90100             	lda #1
   775  476c 8518               	sta d6
   776  476e 641a               	stz d6+2
   777                          
   778                          ; Alois Zingl's ellipse in a rectangle. D6 = 1 to fill. The rectangle can be at most 512
   779                          ; pixels wide and high (to keep the arithmetic in 32 bits)
   780                          ellipse:
   781  4770 d41ad418           	+PUSH32 d6
   782  4774 20a346             	jsr gfour
   783  4777 68851868851a       	+POP32 d6
   784                          ellipse_core:
   785  477d 20b946             	jsr gorder
   786  4780 a518               	lda d6
   787  4782 85d8               	sta gf_efill
   788  4784 38                 	sec
   789  4785 a510               	lda d4
   790  4787 e508               	sbc d2
   791  4789 85c0               	sta gf_ea			; a
   792  478b a512               	lda d4+2
   793  478d e50a               	sbc d2+2
   794  478f d01f               	bne @big
   795  4791 a5c0               	lda gf_ea
   796  4793 c90102             	cmp #513
   797  4796 b018               	bcs @big
   798  4798 38                 	sec
   799  4799 a514               	lda d5
   800  479b e50c               	sbc d3
   801  479d 85c4               	sta gf_eb			; b
   802  479f a516               	lda d5+2
   803  47a1 e50e               	sbc d3+2
   804  47a3 d00b               	bne @big
   805  47a5 64c2               	stz gf_ea+2
   806  47a7 64c6               	stz gf_eb+2
   807  47a9 a5c4               	lda gf_eb
   808  47ab c90102             	cmp #513
   809  47ae 9003               	bcc @ok
   810                          @big:
   811  47b0 4ce66e             	jmp bigellipse			; more than 512 across: row by row instead
   812                          @ok:
   813  47b3 290100             	and #1
   814  47b6 8518               	sta d6				; b1 = b & 1
   815  47b8 641a               	stz d6+2
   816                          	; dx = 4*(1-a)*b*b
   817  47ba a5c4               	lda gf_eb
   818  47bc 8560               	sta rt_x
   819  47be 8564               	sta rt_y
   820  47c0 200800             	jsr rt_mulu16			; b*b
   821  47c3 a56885c8a56a85ca   	+MOV32 rt_r,gf_eb1
   822  47cb a5688560a56a8562   	+MOV32 rt_r,rt_x
   823  47d3 a5c0               	lda gf_ea
   824  47d5 38                 	sec
   825  47d6 e90100             	sbc #1
   826  47d9 8564               	sta rt_y
   827  47db a90000             	lda #0
   828  47de e90000             	sbc #0
   829  47e1 8566               	sta rt_y+2			; a-1
   830  47e3 20f600             	jsr rt_mulu32			; (the low 32 bits)
   831  47e6 a56885cca56a85ce   	+MOV32 rt_r,gf_edx
   832  47ee 06cc26ce           	+LSL32 gf_edx
   833  47f2 06cc26ce           	+LSL32 gf_edx
   834  47f6 38a90000e5cc85cc...	+NEG32 gf_edx
   835                          	; dy = 4*(b1+1)*a*a
   836  4805 a5c0               	lda gf_ea
   837  4807 8560               	sta rt_x
   838  4809 8564               	sta rt_y
   839  480b 200800             	jsr rt_mulu16			; a*a
   840  480e a56885dca56a85de   	+MOV32 rt_r,gf_eaa
   841  4816 a56885d0a56a85d2   	+MOV32 rt_r,gf_edy
   842  481e 06d026d2           	+LSL32 gf_edy
   843  4822 06d026d2           	+LSL32 gf_edy
   844  4826 a518               	lda d6
   845  4828 f004               	beq @d1
   846  482a 06d026d2           	+LSL32 gf_edy
   847                          @d1:
   848                          	; err = dx + dy + b1*a*a
   849  482e a5cc85d4a5ce85d6   	+MOV32 gf_edx,gf_eerr
   850  4836 18a5d465d085d4a5...	+ADD32 gf_edy,gf_eerr
   851  4843 a518               	lda d6
   852  4845 f00d               	beq @e1
   853  4847 18a5d465dc85d4a5...	+ADD32 gf_eaa,gf_eerr
   854                          @e1:
   855                          	; y0 += (b+1)/2, y1 = y0 - b1
   856  4854 a5c4               	lda gf_eb
   857  4856 1a                 	inc
   858  4857 4a                 	lsr
   859  4858 18                 	clc
   860  4859 650c               	adc d3
   861  485b 850c               	sta d3
   862  485d a50e               	lda d3+2
   863  485f 690000             	adc #0
   864  4862 850e               	sta d3+2
   865  4864 38                 	sec
   866  4865 a50c               	lda d3
   867  4867 e518               	sbc d6
   868  4869 8514               	sta d5
   869  486b a50e               	lda d3+2
   870  486d e90000             	sbc #0
   871  4870 8516               	sta d5+2
   872                          	; a = 8*a*a, b1 = 8*b*b
   873  4872 a5dc85c0a5de85c2   	+MOV32 gf_eaa,gf_ea
   874  487a a20300             	ldx #3
   875                          @sh:
   876  487d 06c026c2           	+LSL32 gf_ea
   877  4881 06c826ca           	+LSL32 gf_eb1
   878  4885 ca                 	dex
   879  4886 d0f5               	bne @sh
   880  4888 a20e00             	ldx #14
   881                          @c:
   882  488b b508               	lda d2,x
   883  488d 95b0               	sta gf_ex0,x
   884  488f ca                 	dex
   885  4890 ca                 	dex
   886  4891 10f8               	bpl @c
   887                          @loop:
   888  4893 209349             	jsr gf_eld			; d2 = x0, d3 = y0, d4 = x1
   889  4896 209f49             	jsr gf_row
   890  4899 a5bc850ca5be850e   	+MOV32 gf_ey1,d3
   891  48a1 209f49             	jsr gf_row
   892  48a4 a5d4               	lda gf_eerr
   893  48a6 0a                 	asl
   894  48a7 8500               	sta d0
   895  48a9 a5d6               	lda gf_eerr+2
   896  48ab 2a                 	rol
   897  48ac 8502               	sta d0+2			; e2
   898  48ae a5d0c500a5d2e502...	+gf_slt gf_edy,d0
   899  48bb 3028               	bmi @nx
   900  48bd e6b4d002e6b6       	+INC32 gf_ey0			; y step
   901  48c3 a5bcd002c6bec6bc   	+DEC32 gf_ey1
   902  48cb 18a5d065c085d0a5...	+ADD32 gf_ea,gf_edy
   903  48d8 18a5d465d085d4a5...	+ADD32 gf_edy,gf_eerr
   904                          @nx:
   905  48e5 a500c5cca502e5ce...	+gf_slt d0,gf_edx
   906  48f2 1019               	bpl @xs
   907  48f4 a5d4               	lda gf_eerr
   908  48f6 0a                 	asl
   909  48f7 8504               	sta d1
   910  48f9 a5d6               	lda gf_eerr+2
   911  48fb 2a                 	rol
   912  48fc 8506               	sta d1+2
   913  48fe a5d0c504a5d2e506...	+gf_slt gf_edy,d1
   914  490b 1028               	bpl @ny
   915                          @xs:
   916  490d e6b0d002e6b2       	+INC32 gf_ex0			; x step
   917  4913 a5b8d002c6bac6b8   	+DEC32 gf_ex1
   918  491b 18a5cc65c885cca5...	+ADD32 gf_eb1,gf_edx
   919  4928 18a5d465cc85d4a5...	+ADD32 gf_edx,gf_eerr
   920                          @ny:
   921  4935 a5b8c5b0a5bae5b2...	+gf_slt gf_ex1,gf_ex0
   922  4942 3003               	bmi @tip
   923  4944 4c9348             	jmp @loop
   924                          	; flat ellipses: finish the tips
   925                          @tip:
   926  4947 38                 	sec
   927  4948 a5b4               	lda gf_ey0
   928  494a e5bc               	sbc gf_ey1
   929  494c 8500               	sta d0
   930  494e a5b6               	lda gf_ey0+2
   931  4950 e5be               	sbc gf_ey1+2
   932  4952 8502               	sta d0+2
   933  4954 a500c5c4a502e5c6...	+gf_slt d0,gf_eb
   934  4961 102f               	bpl @done
   935  4963 209349             	jsr gf_eld
   936  4966 a508d002c60ac608   	+DEC32 d2
   937  496e e610d002e612       	+INC32 d4
   938  4974 209f49             	jsr gf_row
   939  4977 e6b4d002e6b6       	+INC32 gf_ey0
   940  497d a5bc850ca5be850e   	+MOV32 gf_ey1,d3
   941  4985 209f49             	jsr gf_row
   942  4988 a5bcd002c6bec6bc   	+DEC32 gf_ey1
   943  4990 80b5               	bra @tip
   944                          @done:
   945  4992 60                 	rts
   946                          
   947                          ; d2-d5 = the ellipse's x0, y0, x1, y1
   948                          gf_eld:
   949  4993 a20e00             	ldx #14
   950                          @l:
   951  4996 b5b0               	lda gf_ex0,x
   952  4998 9508               	sta d2,x
   953  499a ca                 	dex
   954  499b ca                 	dex
   955  499c 10f8               	bpl @l
   956  499e 60                 	rts
   957                          
   958                          ; row D3: the points D2 and D4, or everything between them
   959                          gf_row:
   960  499f a5d8               	lda gf_efill
   961  49a1 f003               	beq @p
   962  49a3 4c7244             	jmp hline
   963                          @p:
   964  49a6 20dd43             	jsr pset
   965  49a9 a20800             	ldx #d2
   966  49ac 20d246             	jsr gf_swap
   967  49af 20dd43             	jsr pset
   968  49b2 a20800             	ldx #d2
   969  49b5 4cd246             	jmp gf_swap
   970                          
   971                          ; ---------------------------------------------------------------- FP unit helpers
   972                          
   973                          ; FARG = A (a positive integer)
   974                          gf_argn:
   975  49b8 8504               	sta d1
   976  49ba 6406               	stz d1+2
   977  49bc 20c749             	jsr gf_wri
   978  49bf a96000             	lda #XA
   979  49c2 a24700             	ldx #FP_ILOAD-IO
   980  49c5 8021               	bra gf_fa
   981                          ; FPINT = D1, sign extended
   982                          gf_wri:
   983  49c7 a504               	lda d1
   984  49c9 8fd8fc1b           	sta FPINT
   985  49cd a506               	lda d1+2
   986  49cf 8fdafc1b           	sta FPINT+2
   987  49d3 c90080             	cmp #$8000
   988  49d6 a90000             	lda #0
   989  49d9 9001               	bcc @p
   990  49db 3a                 	dec
   991                          @p:
   992  49dc 8fdcfc1b           	sta FPINT+4
   993  49e0 8fdefc1b           	sta FPINT+6
   994  49e4 60                 	rts
   995                          
   996                          ; FP command: X = the soft switch (FP_xxx - IO), the command X (gf_fx) or A (gf_fa)
   997                          gf_fx:
   998  49e5 a92000             	lda #X
   999                          gf_fa:
  1000  49e8 e220               	+A8
  1001  49ea 9f00fc1b           	sta IO,x
  1002  49ee c220               	+A16
  1003  49f0 60                 	rts
  1004                          
  1005                          ; FARG (A = xx) = the float at D_xx(A6)
  1006                          gf_argD:
  1007  49f1 20254a             	jsr gf_ptr
  1008  49f4 a91000             	lda #FPARG-FPACC
  1009  49f7 8006               	bra gf_get
  1010                          ; FACC = the float at D_xx(A6) (A = xx)
  1011                          gf_accD:
  1012  49f9 20254a             	jsr gf_ptr
  1013  49fc a90000             	lda #0
  1014                          ; FACC (A = 0) or FARG (A = 16) = the float at (gf_p)
  1015                          gf_get:
  1016  49ff 8580               	sta gf_k
  1017  4a01 a00800             	ldy #8
  1018                          @l:
  1019  4a04 98                 	tya
  1020  4a05 0580               	ora gf_k
  1021  4a07 aa                 	tax
  1022  4a08 b798               	lda [gf_p],y
  1023  4a0a 9fe0fc1b           	sta FPACC,x
  1024  4a0e 88                 	dey
  1025  4a0f 88                 	dey
  1026  4a10 10f2               	bpl @l
  1027  4a12 60                 	rts
  1028                          
  1029                          ; the float at D_xx(A6) (A = xx) = FACC
  1030                          gf_stD:
  1031  4a13 20254a             	jsr gf_ptr
  1032  4a16 a00800             	ldy #8
  1033                          @l:
  1034  4a19 bb                 	tyx
  1035  4a1a bfe0fc1b           	lda FPACC,x
  1036  4a1e 9798               	sta [gf_p],y
  1037  4a20 88                 	dey
  1038  4a21 88                 	dey
  1039  4a22 10f5               	bpl @l
  1040  4a24 60                 	rts
  1041                          
  1042                          ; gf_p = the address of D_xx(A6) (A = xx)
  1043                          gf_ptr:
  1044  4a25 18                 	clc
  1045  4a26 6538               	adc a6
  1046  4a28 8598               	sta gf_p
  1047  4a2a a53a               	lda a6+2
  1048  4a2c 690000             	adc #0
  1049  4a2f 859a               	sta gf_p+2
  1050  4a31 60                 	rts
  1051                          
  1052                          ; FARG = FACC
  1053                          gf_a2r:
  1054  4a32 a20800             	ldx #8
  1055                          @l:
  1056  4a35 bfe0fc1b           	lda FPACC,x
  1057  4a39 9ff0fc1b           	sta FPARG,x
  1058  4a3d ca                 	dex
  1059  4a3e ca                 	dex
  1060  4a3f 10f4               	bpl @l
  1061  4a41 60                 	rts
  1062                          
  1063                          ; Z clear if FACC is negative
  1064                          gf_neg:
  1065  4a42 a25300             	ldx #FP_CLASS-IO
  1066  4a45 20e549             	jsr gf_fx
  1067  4a48 afbffc1b           	lda FPCOND
  1068  4a4c 290200             	and #2
  1069  4a4f 60                 	rts
  1070                          
  1071                          ; ---------------------------------------------------------------- gradients
  1072                          
  1073                          ; DITHER(0 or 1): gradients dithered (1, the start) or in plain bands (0)
  1074                          st_dither:
  1075  4a50 203942             	jsr gf_arg1
  1076  4a53 a502               	lda d0+2
  1077  4a55 d012               	bne @fc
  1078  4a57 a500               	lda d0
  1079  4a59 c90200             	cmp #2
  1080  4a5c b00b               	bcs @fc
  1081  4a5e 3a                 	dec				; 0: $ff, no dither
  1082  4a5f a08207e2209738c2...	+STDB D_NODITHER
  1083  4a68 60                 	rts
  1084                          @fc:
  1085  4a69 4ce880             	jmp fcerr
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
  1096  4a6c 6418               	stz d6
  1097  4a6e 641a               	stz d6+2
  1098  4a70 8007               	bra grad
  1099                          st_gradcircle:
  1100  4a72 a90100             	lda #1
  1101  4a75 8518               	sta d6
  1102  4a77 641a               	stz d6+2
  1103                          grad:
  1104  4a79 a518               	lda d6
  1105  4a7b 48                 	pha
  1106  4a7c a92800             	lda #'('
  1107  4a7f 20f541             	jsr gf_skip
  1108  4a82 48                 	pha				; parentheses?
  1109  4a83 a90000             	lda #0
  1110  4a86 48                 	pha				; the argument
  1111                          @al:
  1112  4a87 200f42             	jsr gf_int32
  1113  4a8a a301               	lda 1,s
  1114  4a8c c90400             	cmp #4
  1115  4a8f 900d               	bcc @st				; a coordinate
  1116  4a91 a506               	lda d1+2			; a color: 12 bits, $RGB
  1117  4a93 d076               	bne @fc
  1118  4a95 a504               	lda d1
  1119  4a97 c90010             	cmp #$1000
  1120  4a9a b06f               	bcs @fc
  1121  4a9c a301               	lda 1,s
  1122                          @st:
  1123  4a9e 0a                 	asl
  1124  4a9f 0a                 	asl
  1125  4aa0 69c001             	adc #D_GARG
  1126  4aa3 a8                 	tay
  1127  4aa4 202742             	jsr gf_std1
  1128  4aa7 a92c008500209e0f   	+EXPECT ','
  1129  4aaf 68                 	pla
  1130  4ab0 1a                 	inc
  1131  4ab1 48                 	pha
  1132  4ab2 c90600             	cmp #6
  1133  4ab5 90d0               	bcc @al
  1134  4ab7 68                 	pla
  1135                          	; the angle: 0-360
  1136  4ab8 20ac7f             	jsr evalnum
  1137  4abb 18a5386980008520...	+LEAD D_VA,a0
  1138  4aca 20f074             	jsr toflt
  1139  4acd a98400             	lda #D_VA+4
  1140  4ad0 20f949             	jsr gf_accD
  1141  4ad3 20424a             	jsr gf_neg
  1142  4ad6 d033               	bne @fc				; negative
  1143  4ad8 a96801             	lda #360
  1144  4adb 20b849             	jsr gf_argn
  1145  4ade a24f00             	ldx #FP_CMP-IO
  1146  4ae1 20e549             	jsr gf_fx
  1147  4ae4 afbffc1b           	lda FPCOND
  1148  4ae8 290400             	and #4
  1149  4aeb d01e               	bne @fc				; over 360
  1150  4aed 68                 	pla
  1151  4aee f008               	beq @np
  1152  4af0 a929008500209e0f   	+EXPECT ')'
  1153                          @np:
  1154  4af8 20a542             	jsr gsetup			; (not a graphics mode: Illegal function call)
  1155  4afb 68                 	pla
  1156  4afc 8518               	sta d6
  1157  4afe 641a               	stz d6+2
  1158  4b00 a0ea01b73829ff00   	+LDDB D_GDEEP
  1159  4b08 d004               	bne @go
  1160  4b0a 60                 	rts				; modes 0-2: nothing to do
  1161                          @fc:
  1162  4b0b 4ce880             	jmp fcerr
  1163                          @go:
  1164                          	; the direction: the start color at bearing a (0 = up, clockwise) means values grow
  1165                          	; toward the opposite side, along (-sin a, cos a) on the screen (y goes down). In
  1166                          	; fixed point, 4096 = 1
  1167  4b0e a98400             	lda #D_VA+4
  1168  4b11 20f949             	jsr gf_accD
  1169  4b14 a97000             	lda #XA+16			; FARG = pi
  1170  4b17 a24000             	ldx #FP_INIT-IO
  1171  4b1a 20e849             	jsr gf_fa
  1172  4b1d a24200             	ldx #FP_MUL-IO
  1173  4b20 20e549             	jsr gf_fx
  1174  4b23 a9b400             	lda #180
  1175  4b26 20b849             	jsr gf_argn
  1176  4b29 a24300             	ldx #FP_DIV-IO
  1177  4b2c 20e549             	jsr gf_fx			; radians
  1178  4b2f a9a400             	lda #D_VC+4
  1179  4b32 20134a             	jsr gf_stD
  1180  4b35 a24a00             	ldx #FP_SIN-IO
  1181  4b38 20e549             	jsr gf_fx
  1182  4b3b 20f74c             	jsr @fix
  1183  4b3e a90000             	lda #0
  1184  4b41 38                 	sec
  1185  4b42 e504               	sbc d1
  1186  4b44 a06807             	ldy #D_GDX
  1187  4b47 9738               	sta [a6],y
  1188  4b49 a9a400             	lda #D_VC+4
  1189  4b4c 20f949             	jsr gf_accD
  1190  4b4f a24b00             	ldx #FP_COS-IO
  1191  4b52 20e549             	jsr gf_fx
  1192  4b55 20f74c             	jsr @fix
  1193  4b58 a504               	lda d1
  1194  4b5a a06a07             	ldy #D_GDY
  1195  4b5d 9738               	sta [a6],y
  1196                          	; the colors: $RGB, each channel 0-15 made 0-255 (so the blend can be dithered)
  1197  4b5f a0d001             	ldy #D_GARG+16
  1198  4b62 b738               	lda [a6],y
  1199  4b64 8592               	sta gf_c0			; start
  1200  4b66 a0d401             	ldy #D_GARG+20
  1201  4b69 b738               	lda [a6],y
  1202  4b6b 8594               	sta gf_c1			; end
  1203  4b6d a20000             	ldx #0				; red, then green, then blue
  1204                          @cl:
  1205  4b70 a592               	lda gf_c0
  1206  4b72 201f4d             	jsr @n17
  1207  4b75 8580               	sta gf_k
  1208  4b77 8a                 	txa
  1209  4b78 18                 	clc
  1210  4b79 697807             	adc #D_GC1
  1211  4b7c a8                 	tay
  1212  4b7d a580               	lda gf_k
  1213  4b7f e220               	+A8
  1214  4b81 9738               	sta [a6],y
  1215  4b83 c220               	+A16
  1216  4b85 a594               	lda gf_c1
  1217  4b87 201f4d             	jsr @n17
  1218  4b8a 38                 	sec
  1219  4b8b e580               	sbc gf_k
  1220  4b8d 48                 	pha
  1221  4b8e 8a                 	txa
  1222  4b8f 0a                 	asl
  1223  4b90 697c07             	adc #D_GDR
  1224  4b93 a8                 	tay
  1225  4b94 68                 	pla
  1226  4b95 9738               	sta [a6],y
  1227  4b97 a00400             	ldy #4
  1228                          @c4:
  1229  4b9a 0692               	asl gf_c0
  1230  4b9c 0694               	asl gf_c1
  1231  4b9e 88                 	dey
  1232  4b9f d0f9               	bne @c4
  1233  4ba1 e8                 	inx
  1234  4ba2 e00300             	cpx #3
  1235  4ba5 d0c9               	bne @cl
  1236                          	; the corners, in order
  1237  4ba7 207d46             	jsr gf_ldargs
  1238  4baa 20b946             	jsr gorder
  1239                          	; x and y parts of the value at the corners, 64 bits each: x0*dx x1*dx y0*dy y1*dy
  1240  4bad a20800             	ldx #d2
  1241  4bb0 a06807             	ldy #D_GDX
  1242  4bb3 206c4d             	jsr gf_m64
  1243  4bb6 a2b000             	ldx #gf_p0
  1244  4bb9 20d74d             	jsr gf_stq
  1245  4bbc a21000             	ldx #d4
  1246  4bbf a06807             	ldy #D_GDX
  1247  4bc2 206c4d             	jsr gf_m64
  1248  4bc5 a2b800             	ldx #gf_p1
  1249  4bc8 20d74d             	jsr gf_stq
  1250  4bcb a20c00             	ldx #d3
  1251  4bce a06a07             	ldy #D_GDY
  1252  4bd1 206c4d             	jsr gf_m64
  1253  4bd4 a2c000             	ldx #gf_p2
  1254  4bd7 20d74d             	jsr gf_stq
  1255  4bda a21400             	ldx #d5
  1256  4bdd a06a07             	ldy #D_GDY
  1257  4be0 206c4d             	jsr gf_m64
  1258  4be3 a2c800             	ldx #gf_p3
  1259  4be6 20d74d             	jsr gf_stq
  1260  4be9 a518               	lda d6
  1261  4beb d016               	bne @ell
  1262                          	; a rectangle: the smallest and largest of the corners' sums
  1263  4bed 6496               	stz gf_mf
  1264  4bef 202c4d             	jsr @mm
  1265  4bf2 a2d000             	ldx #gf_mn
  1266  4bf5 20d74d             	jsr gf_stq			; the min
  1267  4bf8 a90080             	lda #$8000
  1268  4bfb 8596               	sta gf_mf
  1269  4bfd 202c4d             	jsr @mm				; the max
  1270  4c00 829400             	brl @range
  1271                          @ell:
  1272                          	; an ellipse: the middle +- sqrt(A^2 + B^2), A and B half the x and y spans
  1273  4c03 a2b800             	ldx #gf_p1
  1274  4c06 20c64d             	jsr gf_ldq
  1275  4c09 a2b000             	ldx #gf_p0
  1276  4c0c 20024e             	jsr gf_subq
  1277  4c0f 20334e             	jsr gf_asrq			; A
  1278  4c12 20504d             	jsr @sq
  1279  4c15 a9a400             	lda #D_VC+4
  1280  4c18 20134a             	jsr gf_stD
  1281  4c1b a2c800             	ldx #gf_p3
  1282  4c1e 20c64d             	jsr gf_ldq
  1283  4c21 a2c000             	ldx #gf_p2
  1284  4c24 20024e             	jsr gf_subq
  1285  4c27 20334e             	jsr gf_asrq			; B
  1286  4c2a 20504d             	jsr @sq
  1287  4c2d a9a400             	lda #D_VC+4
  1288  4c30 20f149             	jsr gf_argD
  1289  4c33 a24400             	ldx #FP_ADD-IO
  1290  4c36 20e549             	jsr gf_fx
  1291  4c39 a92100             	lda #X+1			; sqrt
  1292  4c3c a25200             	ldx #FP_FUNC-IO
  1293  4c3f 20e849             	jsr gf_fa
  1294  4c42 a92700             	lda #X+7			; rounded
  1295  4c45 a25200             	ldx #FP_FUNC-IO
  1296  4c48 20e849             	jsr gf_fa
  1297  4c4b a25400             	ldx #FP_ISAVEC-IO
  1298  4c4e 20e549             	jsr gf_fx
  1299  4c51 a20600             	ldx #6
  1300                          @fq:
  1301  4c54 bfd8fc1b           	lda FPINT,x
  1302  4c58 95a8               	sta gf_t,x			; e
  1303  4c5a ca                 	dex
  1304  4c5b ca                 	dex
  1305  4c5c 10f6               	bpl @fq
  1306  4c5e a2b000             	ldx #gf_p0			; the middle: the sum of all four, halved
  1307  4c61 20c64d             	jsr gf_ldq
  1308  4c64 a2b800             	ldx #gf_p1
  1309  4c67 20e84d             	jsr gf_addq
  1310  4c6a a2c000             	ldx #gf_p2
  1311  4c6d 20e84d             	jsr gf_addq
  1312  4c70 a2c800             	ldx #gf_p3
  1313  4c73 20e84d             	jsr gf_addq
  1314  4c76 20334e             	jsr gf_asrq
  1315  4c79 a2d800             	ldx #gf_mx
  1316  4c7c 20d74d             	jsr gf_stq
  1317  4c7f a2a800             	ldx #gf_t
  1318  4c82 20024e             	jsr gf_subq			; middle - e
  1319  4c85 a2d000             	ldx #gf_mn
  1320  4c88 20d74d             	jsr gf_stq
  1321  4c8b a2d800             	ldx #gf_mx
  1322  4c8e 20c64d             	jsr gf_ldq
  1323  4c91 a2a800             	ldx #gf_t
  1324  4c94 20e84d             	jsr gf_addq			; middle + e
  1325                          @range:
  1326                          	; Q = the max: the range is max - min
  1327  4c97 a2d000             	ldx #gf_mn
  1328  4c9a 20024e             	jsr gf_subq
  1329  4c9d a08c07             	ldy #D_GRANGE
  1330  4ca0 a2a000             	ldx #gf_q
  1331  4ca3 20414e             	jsr gf_xput
  1332  4ca6 a08407             	ldy #D_GMIN
  1333  4ca9 a2d000             	ldx #gf_mn
  1334  4cac 20414e             	jsr gf_xput
  1335  4caf 6480               	stz gf_k			; the shift that brings it under 65536
  1336                          @sh:
  1337  4cb1 a5a2               	lda gf_q+2
  1338  4cb3 05a4               	ora gf_q+4
  1339  4cb5 05a6               	ora gf_q+6
  1340  4cb7 f00c               	beq @sd
  1341  4cb9 46a6               	lsr gf_q+6
  1342  4cbb 66a4               	ror gf_q+4
  1343  4cbd 66a2               	ror gf_q+2
  1344  4cbf 66a0               	ror gf_q
  1345  4cc1 e680               	inc gf_k
  1346  4cc3 80ec               	bra @sh
  1347                          @sd:
  1348  4cc5 a580               	lda gf_k
  1349  4cc7 a07407             	ldy #D_GSHIFT
  1350  4cca 9738               	sta [a6],y
  1351  4ccc a5a0               	lda gf_q
  1352  4cce a07607             	ldy #D_GRNG16
  1353  4cd1 9738               	sta [a6],y
  1354  4cd3 a9ff00             	lda #$ff
  1355  4cd6 a06607e2209738c2...	+STDB D_GRAD
  1356  4cdf a518               	lda d6
  1357  4ce1 d005               	bne @c
  1358  4ce3 203c47             	jsr fillrect_core
  1359  4ce6 8003               	bra @done
  1360                          @c:
  1361  4ce8 207d47             	jsr ellipse_core		; (D6 = 1: filled)
  1362                          @done:
  1363  4ceb a06607e220a90097...	+CLRDB D_GRAD
  1364  4cf6 60                 	rts
  1365                          ; FACC * 4096, rounded -> D1
  1366                          @fix:
  1367  4cf7 a90010             	lda #4096
  1368  4cfa 20b849             	jsr gf_argn
  1369  4cfd a24200             	ldx #FP_MUL-IO
  1370  4d00 20e549             	jsr gf_fx
  1371  4d03 a92700             	lda #X+7
  1372  4d06 a25200             	ldx #FP_FUNC-IO
  1373  4d09 20e849             	jsr gf_fa
  1374  4d0c a25400             	ldx #FP_ISAVEC-IO
  1375  4d0f 20e549             	jsr gf_fx
  1376  4d12 afd8fc1b           	lda FPINT
  1377  4d16 8504               	sta d1
  1378  4d18 afdafc1b           	lda FPINT+2
  1379  4d1c 8506               	sta d1+2
  1380  4d1e 60                 	rts
  1381                          ; the channel in bits 8-11 of A, 0-15, made 0-255
  1382                          @n17:
  1383  4d1f eb                 	xba
  1384  4d20 290f00             	and #15
  1385  4d23 8584               	sta gf_sg
  1386  4d25 0a                 	asl
  1387  4d26 0a                 	asl
  1388  4d27 0a                 	asl
  1389  4d28 0a                 	asl
  1390  4d29 0584               	ora gf_sg
  1391  4d2b 60                 	rts
  1392                          ; Q = the min (gf_mf = 0) or max ($8000) of x0*dx and x1*dx, plus that of y0*dy and y1*dy
  1393                          @mm:
  1394  4d2c a2b000             	ldx #gf_p0
  1395  4d2f 20c64d             	jsr gf_ldq
  1396  4d32 a2b800             	ldx #gf_p1
  1397  4d35 20be4d             	jsr gf_mmq
  1398  4d38 a2a800             	ldx #gf_t
  1399  4d3b 20d74d             	jsr gf_stq
  1400  4d3e a2c000             	ldx #gf_p2
  1401  4d41 20c64d             	jsr gf_ldq
  1402  4d44 a2c800             	ldx #gf_p3
  1403  4d47 20be4d             	jsr gf_mmq
  1404  4d4a a2a800             	ldx #gf_t
  1405  4d4d 4ce84d             	jmp gf_addq
  1406                          ; Q (a 64 bit integer) squared, as a float in FACC
  1407                          @sq:
  1408  4d50 a20600             	ldx #6
  1409                          @sl:
  1410  4d53 b5a0               	lda gf_q,x
  1411  4d55 9fd8fc1b           	sta FPINT,x
  1412  4d59 ca                 	dex
  1413  4d5a ca                 	dex
  1414  4d5b 10f6               	bpl @sl
  1415  4d5d a24700             	ldx #FP_ILOAD-IO
  1416  4d60 20e549             	jsr gf_fx
  1417  4d63 20324a             	jsr gf_a2r
  1418  4d66 a24200             	ldx #FP_MUL-IO
  1419  4d69 4ce549             	jmp gf_fx
  1420                          
  1421                          ; Q (gf_q, 64 bits) = the long at X (32 bits, signed) * the word at D_yy(A6) (Y = yy,
  1422                          ; signed)
  1423                          gf_m64:
  1424  4d6c 6484               	stz gf_sg
  1425  4d6e b500               	lda 0,x
  1426  4d70 8560               	sta rt_x
  1427  4d72 b502               	lda 2,x
  1428  4d74 8562               	sta rt_x+2
  1429  4d76 1011               	bpl @a
  1430  4d78 38a90000e5608560...	+NEG32 rt_x
  1431  4d87 e684               	inc gf_sg
  1432                          @a:
  1433  4d89 6466               	stz rt_y+2
  1434  4d8b b738               	lda [a6],y
  1435  4d8d 1006               	bpl @b
  1436  4d8f 49ffff             	eor #$ffff
  1437  4d92 1a                 	inc
  1438  4d93 e684               	inc gf_sg
  1439                          @b:
  1440  4d95 8564               	sta rt_y
  1441  4d97 20f600             	jsr rt_mulu32
  1442  4d9a a20600             	ldx #6
  1443                          @c:
  1444  4d9d b568               	lda rt_r,x
  1445  4d9f 95a0               	sta gf_q,x
  1446  4da1 ca                 	dex
  1447  4da2 ca                 	dex
  1448  4da3 10f8               	bpl @c
  1449  4da5 a584               	lda gf_sg
  1450  4da7 4a                 	lsr
  1451  4da8 9013               	bcc @r
  1452  4daa a20000             	ldx #0				; Q = -Q
  1453  4dad 38                 	sec
  1454                          @n:
  1455  4dae a90000             	lda #0
  1456  4db1 f5a0               	sbc gf_q,x
  1457  4db3 95a0               	sta gf_q,x
  1458  4db5 e8                 	inx
  1459  4db6 e8                 	inx
  1460  4db7 8a                 	txa
  1461  4db8 290800             	and #8
  1462  4dbb f0f1               	beq @n
  1463                          @r:
  1464  4dbd 60                 	rts
  1465                          
  1466                          ; Q = the smaller (gf_mf = 0) or the larger (gf_mf = $8000) of Q and the 64 bits at X
  1467                          ; (signed)
  1468                          gf_mmq:
  1469  4dbe 201c4e             	jsr gf_cmpq
  1470  4dc1 4596               	eor gf_mf
  1471  4dc3 1001               	bpl gf_ldq
  1472  4dc5 60                 	rts
  1473                          ; Q = the 64 bits at X (direct page)
  1474                          gf_ldq:
  1475  4dc6 b500               	lda 0,x
  1476  4dc8 85a0               	sta gf_q
  1477  4dca b502               	lda 2,x
  1478  4dcc 85a2               	sta gf_q+2
  1479  4dce b504               	lda 4,x
  1480  4dd0 85a4               	sta gf_q+4
  1481  4dd2 b506               	lda 6,x
  1482  4dd4 85a6               	sta gf_q+6
  1483  4dd6 60                 	rts
  1484                          ; the 64 bits at X = Q
  1485                          gf_stq:
  1486  4dd7 a5a0               	lda gf_q
  1487  4dd9 9500               	sta 0,x
  1488  4ddb a5a2               	lda gf_q+2
  1489  4ddd 9502               	sta 2,x
  1490  4ddf a5a4               	lda gf_q+4
  1491  4de1 9504               	sta 4,x
  1492  4de3 a5a6               	lda gf_q+6
  1493  4de5 9506               	sta 6,x
  1494  4de7 60                 	rts
  1495                          ; Q = Q + the 64 bits at X
  1496                          gf_addq:
  1497  4de8 18                 	clc
  1498  4de9 a5a0               	lda gf_q
  1499  4deb 7500               	adc 0,x
  1500  4ded 85a0               	sta gf_q
  1501  4def a5a2               	lda gf_q+2
  1502  4df1 7502               	adc 2,x
  1503  4df3 85a2               	sta gf_q+2
  1504  4df5 a5a4               	lda gf_q+4
  1505  4df7 7504               	adc 4,x
  1506  4df9 85a4               	sta gf_q+4
  1507  4dfb a5a6               	lda gf_q+6
  1508  4dfd 7506               	adc 6,x
  1509  4dff 85a6               	sta gf_q+6
  1510  4e01 60                 	rts
  1511                          ; Q = Q - the 64 bits at X
  1512                          gf_subq:
  1513  4e02 38                 	sec
  1514  4e03 a5a0               	lda gf_q
  1515  4e05 f500               	sbc 0,x
  1516  4e07 85a0               	sta gf_q
  1517  4e09 a5a2               	lda gf_q+2
  1518  4e0b f502               	sbc 2,x
  1519  4e0d 85a2               	sta gf_q+2
  1520  4e0f a5a4               	lda gf_q+4
  1521  4e11 f504               	sbc 4,x
  1522  4e13 85a4               	sta gf_q+4
  1523  4e15 a5a6               	lda gf_q+6
  1524  4e17 f506               	sbc 6,x
  1525  4e19 85a6               	sta gf_q+6
  1526  4e1b 60                 	rts
  1527                          ; N set (and bit 15 of A) if Q < the 64 bits at X (signed)
  1528                          gf_cmpq:
  1529  4e1c 38                 	sec
  1530  4e1d a5a0               	lda gf_q
  1531  4e1f f500               	sbc 0,x
  1532  4e21 a5a2               	lda gf_q+2
  1533  4e23 f502               	sbc 2,x
  1534  4e25 a5a4               	lda gf_q+4
  1535  4e27 f504               	sbc 4,x
  1536  4e29 a5a6               	lda gf_q+6
  1537  4e2b f506               	sbc 6,x
  1538  4e2d 5003               	bvc @v
  1539  4e2f 490080             	eor #$8000
  1540                          @v:
  1541  4e32 60                 	rts
  1542                          ; Q = Q / 2 (signed)
  1543                          gf_asrq:
  1544  4e33 a5a6               	lda gf_q+6
  1545  4e35 c90080             	cmp #$8000
  1546  4e38 66a6               	ror gf_q+6
  1547  4e3a 66a4               	ror gf_q+4
  1548  4e3c 66a2               	ror gf_q+2
  1549  4e3e 66a0               	ror gf_q
  1550  4e40 60                 	rts
  1551                          ; the 64 bits at D_yy(A6) (Y = yy) = the 64 bits at X (direct page)
  1552                          gf_xput:
  1553  4e41 a90400             	lda #4
  1554  4e44 8584               	sta gf_sg
  1555                          @l:
  1556  4e46 b500               	lda 0,x
  1557  4e48 9738               	sta [a6],y
  1558  4e4a e8                 	inx
  1559  4e4b e8                 	inx
  1560  4e4c c8                 	iny
  1561  4e4d c8                 	iny
  1562  4e4e c684               	dec gf_sg
  1563  4e50 d0f4               	bne @l
  1564  4e52 60                 	rts
  1565                          ; the 64 bits at X (direct page) = the 64 bits at D_yy(A6) (Y = yy)
  1566                          gf_xget:
  1567  4e53 a90400             	lda #4
  1568  4e56 8584               	sta gf_sg
  1569                          @l:
  1570  4e58 b738               	lda [a6],y
  1571  4e5a 9500               	sta 0,x
  1572  4e5c e8                 	inx
  1573  4e5d e8                 	inx
  1574  4e5e c8                 	iny
  1575  4e5f c8                 	iny
  1576  4e60 c684               	dec gf_sg
  1577  4e62 d0f4               	bne @l
  1578  4e64 60                 	rts
  1579                          
  1580                          ; the gradient's color at (D2, D3) -> D0 (a 4096 color pixel, not swapped: see the top).
  1581                          ; keeps everything else
  1582                          gradpix:
  1583  4e65 a508               	lda d2
  1584  4e67 8560               	sta rt_x
  1585  4e69 a06807             	ldy #D_GDX
  1586  4e6c b738               	lda [a6],y
  1587  4e6e 8564               	sta rt_y
  1588  4e70 203100             	jsr rt_muls16
  1589  4e73 a56885a0a56a85a2   	+MOV32 rt_r,gf_q
  1590  4e7b a50c               	lda d3
  1591  4e7d 8560               	sta rt_x
  1592  4e7f a06a07             	ldy #D_GDY
  1593  4e82 b738               	lda [a6],y
  1594  4e84 8564               	sta rt_y
  1595  4e86 203100             	jsr rt_muls16
  1596  4e89 18a5a0656885a0a5...	+ADD32 rt_r,gf_q		; the value here (64 bits)
  1597  4e96 a5a2               	lda gf_q+2
  1598  4e98 c90080             	cmp #$8000
  1599  4e9b a90000             	lda #0
  1600  4e9e 9001               	bcc @x
  1601  4ea0 3a                 	dec
  1602                          @x:
  1603  4ea1 85a4               	sta gf_q+4
  1604  4ea3 85a6               	sta gf_q+6
  1605  4ea5 a20000             	ldx #0				; how far along from the start
  1606  4ea8 a08407             	ldy #D_GMIN
  1607  4eab 38                 	sec
  1608                          @s:
  1609  4eac b5a0               	lda gf_q,x
  1610  4eae f738               	sbc [a6],y
  1611  4eb0 95a0               	sta gf_q,x
  1612  4eb2 c8                 	iny
  1613  4eb3 c8                 	iny
  1614  4eb4 e8                 	inx
  1615  4eb5 e8                 	inx
  1616  4eb6 8a                 	txa
  1617  4eb7 290800             	and #8
  1618  4eba f0f0               	beq @s
  1619  4ebc a5a6               	lda gf_q+6
  1620  4ebe 1008               	bpl @p
  1621  4ec0 64a0               	stz gf_q
  1622  4ec2 64a2               	stz gf_q+2
  1623  4ec4 64a4               	stz gf_q+4
  1624  4ec6 64a6               	stz gf_q+6
  1625                          @p:
  1626  4ec8 a20000             	ldx #0				; no further than the end
  1627  4ecb a08c07             	ldy #D_GRANGE
  1628  4ece 38                 	sec
  1629                          @c:
  1630  4ecf b738               	lda [a6],y
  1631  4ed1 f5a0               	sbc gf_q,x
  1632  4ed3 c8                 	iny
  1633  4ed4 c8                 	iny
  1634  4ed5 e8                 	inx
  1635  4ed6 e8                 	inx
  1636  4ed7 8a                 	txa
  1637  4ed8 290800             	and #8
  1638  4edb f0f2               	beq @c
  1639  4edd b009               	bcs @q
  1640  4edf a08c07             	ldy #D_GRANGE
  1641  4ee2 a2a000             	ldx #gf_q
  1642  4ee5 20534e             	jsr gf_xget
  1643                          @q:
  1644  4ee8 6486               	stz gf_f			; the fraction, 0-256
  1645  4eea a07607             	ldy #D_GRNG16
  1646  4eed b738               	lda [a6],y
  1647  4eef f033               	beq @f
  1648  4ef1 8564               	sta rt_y
  1649  4ef3 a07407             	ldy #D_GSHIFT			; shift right: then it's under 65536
  1650  4ef6 b738               	lda [a6],y
  1651  4ef8 aa                 	tax
  1652                          @sl:
  1653  4ef9 ca                 	dex
  1654  4efa 300a               	bmi @sd
  1655  4efc 46a6               	lsr gf_q+6
  1656  4efe 66a4               	ror gf_q+4
  1657  4f00 66a2               	ror gf_q+2
  1658  4f02 66a0               	ror gf_q
  1659  4f04 80f3               	bra @sl
  1660                          @sd:
  1661  4f06 a5a0               	lda gf_q			; (that, 16 bits) << 8 / the range
  1662  4f08 eb                 	xba
  1663  4f09 aa                 	tax
  1664  4f0a 2900ff             	and #$ff00
  1665  4f0d 8560               	sta rt_x
  1666  4f0f 8a                 	txa
  1667  4f10 29ff00             	and #$00ff
  1668  4f13 8562               	sta rt_x+2
  1669  4f15 206300             	jsr rt_divu16
  1670  4f18 a568               	lda rt_r
  1671  4f1a c90101             	cmp #257
  1672  4f1d 9003               	bcc @fs
  1673  4f1f a90001             	lda #256
  1674                          @fs:
  1675  4f22 8586               	sta gf_f
  1676                          @f:
  1677                          	; the dither for this pixel
  1678  4f24 a50c               	lda d3
  1679  4f26 290300             	and #3
  1680  4f29 0a                 	asl
  1681  4f2a 0a                 	asl
  1682  4f2b 8580               	sta gf_k
  1683  4f2d a508               	lda d2
  1684  4f2f 290300             	and #3
  1685  4f32 0580               	ora gf_k
  1686  4f34 aa                 	tax
  1687  4f35 a90800             	lda #8				; no dither: round to the nearest level
  1688  4f38 8588               	sta gf_dt
  1689  4f3a a08207b73829ff00   	+LDDB D_NODITHER
  1690  4f42 d008               	bne @nd
  1691  4f44 bd9b4f             	lda gf_bayer,x
  1692  4f47 29ff00             	and #$00ff
  1693  4f4a 8588               	sta gf_dt
  1694                          @nd:
  1695                          	; each channel: start + (end - start) * f / 256, then 8 bits -> 4
  1696  4f4c 6400               	stz d0				; the pixel
  1697  4f4e 6402               	stz d0+2
  1698  4f50 a20000             	ldx #0
  1699                          @ch:
  1700  4f53 da                 	phx
  1701  4f54 8a                 	txa
  1702  4f55 0a                 	asl
  1703  4f56 697c07             	adc #D_GDR
  1704  4f59 a8                 	tay
  1705  4f5a b738               	lda [a6],y
  1706  4f5c 8560               	sta rt_x
  1707  4f5e a586               	lda gf_f
  1708  4f60 8564               	sta rt_y
  1709  4f62 203100             	jsr rt_muls16
  1710  4f65 a569               	lda rt_r+1			; (asr 8, the low word)
  1711  4f67 8580               	sta gf_k
  1712  4f69 a301               	lda 1,s
  1713  4f6b 18                 	clc
  1714  4f6c 697807             	adc #D_GC1
  1715  4f6f a8                 	tay
  1716  4f70 b738               	lda [a6],y
  1717  4f72 29ff00             	and #$00ff
  1718  4f75 18                 	clc
  1719  4f76 6580               	adc gf_k
  1720  4f78 18                 	clc
  1721  4f79 6588               	adc gf_dt			; dither
  1722  4f7b 4a                 	lsr
  1723  4f7c 4a                 	lsr
  1724  4f7d 4a                 	lsr
  1725  4f7e 4a                 	lsr
  1726  4f7f c91000             	cmp #16
  1727  4f82 9003               	bcc @cc
  1728  4f84 a90f00             	lda #15
  1729                          @cc:
  1730  4f87 8580               	sta gf_k
  1731  4f89 a500               	lda d0
  1732  4f8b 0a                 	asl
  1733  4f8c 0a                 	asl
  1734  4f8d 0a                 	asl
  1735  4f8e 0a                 	asl
  1736  4f8f 0580               	ora gf_k
  1737  4f91 8500               	sta d0
  1738  4f93 fa                 	plx
  1739  4f94 e8                 	inx
  1740  4f95 e00300             	cpx #3
  1741  4f98 d0b9               	bne @ch
  1742  4f9a 60                 	rts
  1743                          gf_bayer:
  1744  4f9b 0008020a0c040e06...	!byte 0,8,2,10, 12,4,14,6, 3,11,1,9, 15,7,13,5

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
    37  4fab a02800b7388520c8...	+LDD32 D_CURLIN,a0
    38  4fb8 a00200             	ldy #LNUM
    39  4fbb b720               	lda [a0],y
    40  4fbd c8                 	iny
    41  4fbe c8                 	iny
    42  4fbf 3720               	and [a0],y
    43  4fc1 1a                 	inc				; DIRECT ($ffffffff)?
    44  4fc2 d006               	bne +
    45  4fc4 a918004c931c       	+ERROR E_ID
    46  4fca 20b956             +	jsr df_peek
    47  4fcd a2cc00             	ldx #TK_FN
    48  4fd0 c9cc00             	cmp #TK_FN
    49  4fd3 f00e               	beq @ok
    50  4fd5 a2c000             	ldx #TK_PROC
    51  4fd8 c9c000             	cmp #TK_PROC
    52  4fdb f006               	beq @ok
    53                          @sn:
    54  4fdd a900004c931c       	+ERROR E_SN
    55                          @ok:
    56  4fe3 8618               	stx d6
    57  4fe5 641a               	stz d6+2
    58  4fe7 e634d002e636       	+INC32 a5
    59  4fed d418               	pei (d6)
    60  4fef 201335             	jsr getname
    61  4ff2 68                 	pla
    62  4ff3 8518               	sta d6
    63  4ff5 641a               	stz d6+2
    64  4ff7 c9c000             	cmp #TK_PROC
    65  4ffa d007               	bne @k
    66  4ffc a90500             	lda #K_PROC
    67  4fff 851c               	sta d7
    68  5001 641e               	stz d7+2
    69                          @k:
    70  5003 a51c               	lda d7
    71  5005 094000             	ora #$40
    72  5008 851c               	sta d7
    73  500a d418               	pei (d6)
    74  500c 20f035             	jsr findvar
    75  500f a5200522           	+TST32 a0
    76  5013 f005               	beq @new
    77  5015 209e36             	jsr vardata
    78  5018 800d               	bra @set
    79                          @new:
    80  501a a908008518a90000...	+LDI32 8,d6
    81  5024 20db36             	jsr newvar
    82                          @set:
    83  5027 68                 	pla
    84  5028 8518               	sta d6
    85  502a 641a               	stz d6+2
    86  502c a534               	lda a5				; the parameters, then = expression or the body
    87  502e 8724               	sta [a1]
    88  5030 a00200             	ldy #2
    89  5033 a536               	lda a5+2
    90  5035 9724               	sta [a1],y
    91  5037 a02800             	ldy #D_CURLIN
    92  503a b738               	lda [a6],y
    93  503c aa                 	tax
    94  503d c8                 	iny
    95  503e c8                 	iny
    96  503f b738               	lda [a6],y
    97  5041 a00600             	ldy #6
    98  5044 9724               	sta [a1],y
    99  5046 88                 	dey
   100  5047 88                 	dey
   101  5048 8a                 	txa
   102  5049 9724               	sta [a1],y
   103                          	; past the parameters
   104  504b 20b956             	jsr df_peek
   105  504e c92800             	cmp #'('
   106  5051 d014               	bne @np
   107                          @pp:
   108  5053 a73429ff00         	+GETC a5
   109  5058 aa                 	tax
   110  5059 e634d002e636       	+INC32 a5
   111  505f 8a                 	txa
   112  5060 f028               	beq @sn1
   113  5062 c92900             	cmp #')'
   114  5065 d0ec               	bne @pp
   115                          @np:
   116  5067 20b956             	jsr df_peek
   117  506a c93d00             	cmp #'='
   118  506d d021               	bne @multi
   119  506f a518               	lda d6
   120  5071 c9c000             	cmp #TK_PROC
   121  5074 f014               	beq @sn1
   122  5076 a5348520a5368522   	+MOV32 a5,a0			; one line: nothing to run here
   123  507e 20fe0f             	jsr skipstmt
   124  5081 a5208534a5228536   	+MOV32 a0,a5
   125  5089 60                 	rts
   126                          @sn1:
   127  508a a900004c931c       	+ERROR E_SN
   128                          @multi:
   129                          	; running into a multi-line definition: go past its END FN / END PROC
   130  5090 a5348520a5368522   	+MOV32 a5,a0
   131  5098 a02800b7388524c8...	+LDD32 D_CURLIN,a1
   132  50a5 64146416           	+CLR32 d5			; block IF depth
   133  50a9 20fe0f             	jsr skipstmt
   134                          @l:
   135  50ac 205010             	jsr nextstmt
   136  50af a500               	lda d0
   137  50b1 3077               	bmi @df
   138  50b3 20c256             	jsr df_pk0
   139  50b6 c98a00             	cmp #TK_IF
   140  50b9 f04a               	beq @if
   141  50bb c9a300             	cmp #TK_ENDIF
   142  50be f057               	beq @endif
   143  50c0 c98000             	cmp #TK_END
   144  50c3 d060               	bne @n
   145  50c5 a5140516           	+TST32 d5
   146  50c9 d05a               	bne @n
   147  50cb a00100             	ldy #1
   148                          @e:
   149  50ce b720               	lda [a0],y
   150  50d0 29ff00             	and #$00ff
   151  50d3 c8                 	iny
   152  50d4 c92000             	cmp #' '
   153  50d7 f0f5               	beq @e
   154  50d9 c518               	cmp d6
   155  50db d048               	bne @n
   156  50dd 98                 	tya				; found: carry on after it
   157  50de 18                 	clc
   158  50df 6520               	adc a0
   159  50e1 8534               	sta a5
   160  50e3 a522               	lda a0+2
   161  50e5 690000             	adc #0
   162  50e8 8536               	sta a5+2
   163  50ea a02800a5249738c8...	+STD32 a1,D_CURLIN
   164  50f7 a05800e220a90097...	+CLRDB D_SLIF
   165  5102 4c071b             	jmp after_stmt
   166                          @if:
   167  5105 206228             	jsr isblockif
   168  5108 a500               	lda d0
   169  510a d006               	bne @ie
   170  510c e614d002e616       	+INC32 d5
   171                          @ie:
   172  5112 204010             	jsr skipeol
   173  5115 8095               	bra @l
   174                          @endif:
   175  5117 a5140516           	+TST32 d5
   176  511b f008               	beq @n
   177  511d a514d002c616c614   	+DEC32 d5
   178                          @n:
   179  5125 20fe0f             	jsr skipstmt
   180  5128 8082               	bra @l
   181                          @df:
   182  512a a91b004c931c       	+ERROR E_DF
   183                          
   184                          ; the definition of FN/PROC D_NAME of kind D7 ($40 set) -> A1 = its data (pointer to the
   185                          ; parameters, line). If it hasn't been DEFined yet, it's looked for in the program
   186                          udef:
   187  5130 20f035             	jsr findvar
   188  5133 a5200522           	+TST32 a0
   189  5137 f003               	beq +
   190  5139 4c9e36             	jmp vardata
   191  513c d41ad418           +	+PUSH32 d6
   192  5140 d41ed41c           	+PUSH32 d7
   193  5144 a9cc00             	lda #TK_FN
   194  5147 a61c               	ldx d7
   195  5149 e04500             	cpx #$40+K_PROC
   196  514c d003               	bne +
   197  514e a9c000             	lda #TK_PROC
   198  5151 8518               +	sta d6
   199  5153 641a               	stz d6+2
   200  5155 18a5386900408524...	+LEAD D_SIZE,a1
   201                          @l:
   202  5164 a724               	lda [a1]
   203  5166 d012               	bne +
   204  5168 68851c68851e       	+POP32 d7
   205  516e 68851868851a       	+POP32 d6
   206  5174 a915004c931c       	+ERROR E_UF
   207  517a 18                 +	clc
   208  517b a524               	lda a1
   209  517d 690600             	adc #LH
   210  5180 8520               	sta a0
   211  5182 a526               	lda a1+2
   212  5184 690000             	adc #0
   213  5187 8522               	sta a0+2
   214  5189 20c256             	jsr df_pk0
   215  518c c9b800             	cmp #TK_DEF
   216  518f d018               	bne @nx
   217  5191 e620d002e622       	+INC32 a0
   218  5197 20c256             	jsr df_pk0
   219  519a c518               	cmp d6
   220  519c d00b               	bne @nx
   221  519e e620d002e622       	+INC32 a0
   222  51a4 20c256             	jsr df_pk0
   223  51a7 800e               	bra @nm
   224                          @nx:
   225  51a9 a724               	lda [a1]
   226  51ab 18                 	clc
   227  51ac 6524               	adc a1
   228  51ae 8524               	sta a1
   229  51b0 9002               	bcc +
   230  51b2 e626               	inc a1+2
   231  51b4 4c6451             +	jmp @l
   232                          @nm:
   233                          	; the same name? (a3 = a0 - D_NAME, so [a3],y and [a6],y go side by side)
   234  51b7 38                 	sec
   235  51b8 a520               	lda a0
   236  51ba e96000             	sbc #D_NAME
   237  51bd 852c               	sta a3
   238  51bf a522               	lda a0+2
   239  51c1 e90000             	sbc #0
   240  51c4 852e               	sta a3+2
   241  51c6 a05e00b738         	+LDD D_NAMELEN
   242  51cb 18                 	clc
   243  51cc 696000             	adc #D_NAME
   244  51cf 858e               	sta df_t
   245  51d1 a06000             	ldy #D_NAME
   246                          @c:
   247  51d4 b72c               	lda [a3],y
   248  51d6 5738               	eor [a6],y
   249  51d8 29ff00             	and #$00ff
   250  51db d0cc               	bne @nx
   251  51dd c8                 	iny
   252  51de c48e               	cpy df_t
   253  51e0 d0f2               	bne @c
   254  51e2 98                 	tya
   255  51e3 18                 	clc
   256  51e4 652c               	adc a3
   257  51e6 8520               	sta a0
   258  51e8 a52e               	lda a3+2
   259  51ea 690000             	adc #0
   260  51ed 8522               	sta a0+2
   261  51ef a72029ff00         	+GETC a0			; the name has to end here
   262  51f4 8500               	sta d0
   263  51f6 20b90f             	jsr isalpha
   264  51f9 90ae               	bcc @nx
   265  51fb a72029ff00         	+GETC a0
   266  5200 8500               	sta d0
   267  5202 20d30f             	jsr isdigit
   268  5205 90a2               	bcc @nx
   269                          	; and have the same type
   270  5207 a72029ff00         	+GETC a0
   271  520c a20400             	ldx #K_STR
   272  520f c92400             	cmp #'$'
   273  5212 f015               	beq @s3
   274  5214 a20100             	ldx #K_INT
   275  5217 c92500             	cmp #'%'
   276  521a f00d               	beq @s3
   277  521c a20200             	ldx #K_LONG
   278  521f c92600             	cmp #'&'
   279  5222 f005               	beq @s3
   280  5224 a20300             	ldx #K_FLT
   281  5227 8006               	bra @s4
   282                          @s3:
   283  5229 e620d002e622       	+INC32 a0			; past the suffix
   284                          @s4:
   285  522f a518               	lda d6
   286  5231 c9c000             	cmp #TK_PROC
   287  5234 d008               	bne @s5
   288  5236 e00300             	cpx #K_FLT			; a PROC name has no suffix
   289  5239 d00b               	bne @nx2
   290  523b a20500             	ldx #K_PROC
   291                          @s5:
   292  523e 8a                 	txa
   293  523f 094000             	ora #$40
   294  5242 c51c               	cmp d7
   295  5244 f003               	beq +
   296                          @nx2:
   297  5246 4ca951             	jmp @nx
   298                          +	; found: remember it
   299  5249 d422d420           	+PUSH32 a0
   300  524d d426d424           	+PUSH32 a1
   301  5251 a908008518a90000...	+LDI32 8,d6
   302  525b 20db36             	jsr newvar
   303  525e 68852868852a       	+POP32 a2
   304  5264 688520688522       	+POP32 a0
   305  526a a520               	lda a0
   306  526c 8724               	sta [a1]
   307  526e a00200             	ldy #2
   308  5271 a522               	lda a0+2
   309  5273 9724               	sta [a1],y
   310  5275 c8                 	iny
   311  5276 c8                 	iny
   312  5277 a528               	lda a2
   313  5279 9724               	sta [a1],y
   314  527b c8                 	iny
   315  527c c8                 	iny
   316  527d a52a               	lda a2+2
   317  527f 9724               	sta [a1],y
   318  5281 68851c68851e       	+POP32 d7
   319  5287 68851868851a       	+POP32 d6
   320  528d 60                 	rts
   321                          
   322                          ; FNname[(arg, ...)]: a user function
   323                          fn_user:
   324  528e 201335             	jsr getname
   325  5291 a51c               	lda d7
   326  5293 094000             	ora #$40
   327  5296 851c               	sta d7
   328  5298 a90100             	lda #1
   329  529b 801a               	bra df_uc
   330                          
   331                          ; PROCname[(arg, ...)]: run a procedure
   332                          st_proc:
   333  529d 201335             	jsr getname
   334  52a0 a51c               	lda d7
   335  52a2 c90300             	cmp #K_FLT			; no suffix
   336  52a5 f006               	beq +
   337  52a7 a900004c931c       	+ERROR E_SN
   338  52ad a94500             +	lda #$40+K_PROC
   339  52b0 851c               	sta d7
   340  52b2 641e               	stz d7+2
   341  52b4 a90200             	lda #2
   342                          df_uc:
   343  52b7 8514               	sta d5
   344  52b9 6416               	stz d5+2
   345                          	; fall into ucall
   346                          
   347                          ; call FN/PROC D_NAME (kind D7, $40 set; D5 = 1 FN, 2 PROC), A5 at its arguments
   348                          ucall:
   349  52bb d414               	pei (d5)
   350  52bd 203051             	jsr udef			; -> A1
   351  52c0 68                 	pla
   352  52c1 8514               	sta d5
   353  52c3 3b                 	tsc				; the frame
   354  52c4 38                 	sec
   355  52c5 e98802             	sbc #FN_XSIZE
   356  52c8 1b                 	tcs
   357  52c9 20f055             	jsr df_setfp
   358  52cc a0d001             	ldy #FN_TYPE
   359  52cf a514               	lda d5
   360  52d1 9780               	sta [df_fp],y
   361  52d3 a00400             	ldy #FN_CNT
   362  52d6 a90000             	lda #0
   363  52d9 9780               	sta [df_fp],y
   364  52db a51c               	lda d7
   365  52dd 293f00             	and #$3f
   366  52e0 a00600             	ldy #FN_KIND
   367  52e3 9780               	sta [df_fp],y
   368  52e5 a23400             	ldx #a5
   369  52e8 a00800             	ldy #FN_CALLER
   370  52eb 201a56             	jsr df_putl
   371  52ee a00400             	ldy #4
   372  52f1 b724               	lda [a1],y
   373  52f3 8540               	sta t0
   374  52f5 c8                 	iny
   375  52f6 c8                 	iny
   376  52f7 b724               	lda [a1],y
   377  52f9 8542               	sta t0+2
   378  52fb a24000             	ldx #t0
   379  52fe a0d401             	ldy #FN_LINE
   380  5301 201a56             	jsr df_putl
   381  5304 a724               	lda [a1]			; the definition
   382  5306 8534               	sta a5
   383  5308 a00200             	ldy #2
   384  530b b724               	lda [a1],y
   385  530d 8536               	sta a5+2
   386                          	; the parameter names
   387  530f 20b956             	jsr df_peek
   388  5312 c92800             	cmp #'('
   389  5315 d064               	bne @np
   390  5317 e634d002e636       	+INC32 a5
   391                          @pl:
   392  531d 20fe55             	jsr df_cnt
   393  5320 c90800             	cmp #FN_MAX
   394  5323 b078               	bcs @sn
   395  5325 201335             	jsr getname
   396  5328 20f055             	jsr df_setfp
   397  532b 20fe55             	jsr df_cnt
   398  532e 200456             	jsr df_ent			; A0 = the entry
   399  5331 a05e00b738         	+LDD D_NAMELEN
   400  5336 eb                 	xba				; kind.b, namelen.b
   401  5337 051c               	ora d7
   402  5339 a00400             	ldy #4
   403  533c 9720               	sta [a0],y
   404  533e a05e00b738         	+LDD D_NAMELEN			; the name (padded to even: the pad is before the data)
   405  5343 18                 	clc
   406  5344 696000             	adc #D_NAME
   407  5347 858e               	sta df_t
   408  5349 18                 	clc
   409  534a a520               	lda a0
   410  534c 69a6ff             	adc #6-D_NAME
   411  534f 852c               	sta a3
   412  5351 642e               	stz a3+2
   413  5353 a06000             	ldy #D_NAME
   414  5356 b738               -	lda [a6],y
   415  5358 972c               	sta [a3],y
   416  535a c8                 	iny
   417  535b c8                 	iny
   418  535c c48e               	cpy df_t
   419  535e 90f6               	bcc -
   420  5360 20fe55             	jsr df_cnt
   421  5363 1a                 	inc
   422  5364 9780               	sta [df_fp],y
   423  5366 20b956             	jsr df_peek
   424  5369 aa                 	tax
   425  536a e634d002e636       	+INC32 a5
   426  5370 8a                 	txa
   427  5371 c92c00             	cmp #','
   428  5374 f0a7               	beq @pl
   429  5376 c92900             	cmp #')'
   430  5379 d022               	bne @sn
   431                          @np:
   432  537b a0d201             	ldy #FN_MULTI
   433  537e a90000             	lda #0
   434  5381 9780               	sta [df_fp],y
   435  5383 20b956             	jsr df_peek
   436  5386 c93d00             	cmp #'='
   437  5389 d01e               	bne @mul
   438  538b a0d001             	ldy #FN_TYPE
   439  538e b780               	lda [df_fp],y
   440  5390 c90200             	cmp #2
   441  5393 f008               	beq @sn
   442  5395 e634d002e636       	+INC32 a5
   443  539b 8014               	bra @ex
   444                          @sn:
   445  539d a900004c931c       	+ERROR E_SN
   446                          @tm:
   447  53a3 a903004c931c       	+ERROR E_TM
   448                          @mul:
   449  53a9 a90100             	lda #1				; the body starts after the DEF statement
   450  53ac a0d201             	ldy #FN_MULTI
   451  53af 9780               	sta [df_fp],y
   452                          @ex:
   453  53b1 a23400             	ldx #a5
   454  53b4 a00c00             	ldy #FN_EXPR
   455  53b7 201a56             	jsr df_putl
   456                          	; the arguments, worked out where the function is used
   457  53ba a23400             	ldx #a5
   458  53bd a00800             	ldy #FN_CALLER
   459  53c0 202556             	jsr df_getl
   460  53c3 20fe55             	jsr df_cnt
   461  53c6 d003               	bne +
   462  53c8 4c5054             	jmp @go
   463  53cb a928008500209e0f   +	+EXPECT '('
   464  53d3 a90000             	lda #0
   465                          @al:
   466  53d6 48                 	pha				; the argument's number
   467  53d7 20983b             	jsr eval
   468  53da 20eb55             	jsr df_setfp2
   469  53dd a301               	lda 1,s
   470  53df 200456             	jsr df_ent			; A0 = the parameter
   471  53e2 a00400             	ldy #4
   472  53e5 b720               	lda [a0],y
   473  53e7 29ff00             	and #$00ff
   474  53ea 851c               	sta d7
   475  53ec 641e               	stz d7+2
   476  53ee 209e36             	jsr vardata			; A1 = the parameter's data
   477  53f1 a90000             	lda #0				; (a fresh parameter: nothing to free)
   478  53f4 a00600             	ldy #6
   479  53f7 9724               -	sta [a1],y
   480  53f9 88                 	dey
   481  53fa 88                 	dey
   482  53fb 10fa               	bpl -
   483  53fd a51c               	lda d7
   484  53ff c90400             	cmp #K_STR
   485  5402 d029               	bne @an
   486  5404 a08000b738         	+LDD D_VA
   487  5409 c90300             	cmp #T_STR
   488  540c d095               	bne @tm
   489  540e 38                 	sec				; strings are passed as they are
   490  540f a524               	lda a1
   491  5411 e98400             	sbc #D_VA+4
   492  5414 852c               	sta a3
   493  5416 a526               	lda a1+2
   494  5418 e90000             	sbc #0
   495  541b 852e               	sta a3+2
   496  541d a08400             	ldy #D_VA+4
   497  5420 b738               -	lda [a6],y
   498  5422 972c               	sta [a3],y
   499  5424 c8                 	iny
   500  5425 c8                 	iny
   501  5426 c08c00             	cpy #D_VA+12
   502  5429 d0f5               	bne -
   503  542b 8003               	bra @ad
   504                          @an:
   505  542d 209b3a             	jsr assign
   506                          @ad:
   507  5430 20eb55             	jsr df_setfp2
   508  5433 68                 	pla
   509  5434 1a                 	inc
   510  5435 a00400             	ldy #FN_CNT
   511  5438 d780               	cmp [df_fp],y
   512  543a f00c               	beq @ae
   513  543c 48                 	pha
   514  543d a92c008500209e0f   	+EXPECT ','
   515  5445 68                 	pla
   516  5446 808e               	bra @al
   517                          @ae:
   518  5448 a929008500209e0f   	+EXPECT ')'
   519                          @go:
   520  5450 20f055             	jsr df_setfp
   521  5453 a01407b7388540c8...	+LDD32 D_FNFRAME,t0
   522  5460 a24000             	ldx #t0
   523  5463 a00000             	ldy #FN_PREV
   524  5466 201a56             	jsr df_putl
   525  5469 a01407a5809738c8...	+STD32 df_fp,D_FNFRAME
   526  5476 a23400             	ldx #a5
   527  5479 a00800             	ldy #FN_CALLER
   528  547c 201a56             	jsr df_putl
   529  547f a0d201             	ldy #FN_MULTI
   530  5482 b780               	lda [df_fp],y
   531  5484 d01c               	bne @body
   532                          	; one line: the expression
   533  5486 a23400             	ldx #a5
   534  5489 a00c00             	ldy #FN_EXPR
   535  548c 202556             	jsr df_getl
   536  548f 20983b             	jsr eval
   537  5492 20b956             	jsr df_peek			; the definition has to end there
   538  5495 f008               	beq +
   539  5497 c93a00             	cmp #':'
   540  549a f003               	beq +
   541  549c 82fefe             	brl @sn
   542  549f 82a700             +	brl @end
   543                          @body:
   544                          	; run the body like a program, until RETURN value or END PROC
   545  54a2 a90000             	lda #0
   546  54a5 206a56             	jsr df_xfer			; save the caller's state
   547  54a8 20ed25             	jsr pushframe
   548  54ab a90500             	lda #F_CALL
   549  54ae a00000             	ldy #FR_TYPE
   550  54b1 9720               	sta [a0],y
   551  54b3 20f055             	jsr df_setfp
   552  54b6 a06007a5809738c8...	+STD32 df_fp,D_CALLFR
   553  54c3 a22000             	ldx #D_TMPPTR			; the caller's temporaries stay put
   554  54c6 a05807             	ldy #D_TMPBASE
   555  54c9 203056             	jsr df_dd
   556  54cc a21c00             	ldx #D_STRTOP			; and so do the strings it can see
   557  54cf a05c07             	ldy #D_GCFLOOR
   558  54d2 203056             	jsr df_dd
   559  54d5 a24000             	ldx #t0
   560  54d8 a0d401             	ldy #FN_LINE
   561  54db 202556             	jsr df_getl
   562  54de a02800a5409738c8...	+STD32 t0,D_CURLIN
   563  54eb a23400             	ldx #a5
   564  54ee a00c00             	ldy #FN_EXPR
   565  54f1 202556             	jsr df_getl
   566  54f4 a05800e220a90097...	+CLRDB D_SLIF
   567  54ff 20db55             	jsr @run			; comes back at RETURN value / END PROC
   568  5502 20f055             	jsr df_setfp
   569  5505 a90100             	lda #1
   570  5508 206a56             	jsr df_xfer			; and put it back
   571                          	; string parameters given new values in the body own heap blocks: let them go
   572  550b a00400             	ldy #FN_CNT
   573  550e b780               	lda [df_fp],y
   574  5510 850c               	sta d3
   575  5512 18                 	clc
   576  5513 a580               	lda df_fp
   577  5515 691000             	adc #FN_ENT
   578  5518 8520               	sta a0
   579  551a 6422               	stz a0+2
   580                          @fp:
   581  551c c60c               	dec d3
   582  551e 3029               	bmi @end
   583  5520 a00400             	ldy #4
   584  5523 b720               	lda [a0],y
   585  5525 29ff00             	and #$00ff
   586  5528 c90400             	cmp #K_STR
   587  552b d012               	bne @fx
   588  552d d40c               	pei (d3)
   589  552f d420               	pei (a0)
   590  5531 209e36             	jsr vardata
   591  5534 209f7d             	jsr freestr
   592  5537 68                 	pla
   593  5538 8520               	sta a0
   594  553a 6422               	stz a0+2
   595  553c 68                 	pla
   596  553d 850c               	sta d3
   597                          @fx:
   598  553f 18                 	clc
   599  5540 a520               	lda a0
   600  5542 693800             	adc #FN_ESIZE
   601  5545 8520               	sta a0
   602  5547 80d3               	bra @fp
   603                          @end:
   604  5549 20f055             	jsr df_setfp
   605  554c a24000             	ldx #t0
   606  554f a00000             	ldy #FN_PREV
   607  5552 202556             	jsr df_getl
   608  5555 a01407a5409738c8...	+STD32 t0,D_FNFRAME
   609  5562 a23400             	ldx #a5
   610  5565 a00800             	ldy #FN_CALLER
   611  5568 202556             	jsr df_getl
   612  556b a00600             	ldy #FN_KIND
   613  556e b780               	lda [df_fp],y
   614  5570 851c               	sta d7
   615  5572 641e               	stz d7+2
   616  5574 a0d001             	ldy #FN_TYPE
   617  5577 b780               	lda [df_fp],y
   618  5579 8514               	sta d5
   619  557b 6416               	stz d5+2
   620  557d 3b                 	tsc				; drop the frame
   621  557e 18                 	clc
   622  557f 698802             	adc #FN_XSIZE
   623  5582 1b                 	tcs
   624  5583 a514               	lda d5
   625  5585 c90200             	cmp #2
   626  5588 f04a               	beq @rts			; a PROC gives nothing back
   627                          	; the result as the function's type
   628  558a a08000b738         	+LDD D_VA
   629  558f a61c               	ldx d7
   630  5591 e00400             	cpx #K_STR
   631  5594 d006               	bne @rn
   632  5596 c90300             	cmp #T_STR
   633  5599 d03a               	bne @tm2
   634  559b 60                 	rts
   635                          @rn:
   636  559c c90300             	cmp #T_STR
   637  559f f034               	beq @tm2
   638  55a1 18a5386980008520...	+LEAD D_VA,a0
   639  55b0 a51c               	lda d7
   640  55b2 c90300             	cmp #K_FLT
   641  55b5 d003               	bne +
   642  55b7 4cf074             	jmp toflt
   643  55ba d41c               +	pei (d7)
   644  55bc 209874             	jsr toint
   645  55bf 68                 	pla
   646  55c0 c90100             	cmp #K_INT
   647  55c3 d00f               	bne @rts
   648  55c5 a90000             	lda #0				; 32 bits
   649  55c8 a606               	ldx d1+2
   650  55ca 1001               	bpl +
   651  55cc 3a                 	dec
   652  55cd 8500               +	sta d0
   653  55cf 8502               	sta d0+2
   654  55d1 4c6580             	jmp setint
   655                          @rts:
   656  55d4 60                 	rts
   657                          @tm2:
   658  55d5 a903004c931c       	+ERROR E_TM
   659                          @run:
   660  55db 3b                 	tsc				; each statement in the body starts from here
   661  55dc a05407             	ldy #D_STMTSP
   662  55df 9738               	sta [a6],y
   663  55e1 c8                 	iny
   664  55e2 c8                 	iny
   665  55e3 a90000             	lda #0
   666  55e6 9738               	sta [a6],y
   667  55e8 4ce619             	jmp newstmt
   668                          
   669                          ; df_fp = the frame of the call being set up: called from ucall with nothing else on the
   670                          ; stack (df_setfp), or with one word on it (df_setfp2)
   671                          df_setfp2:
   672  55eb a90500             	lda #5
   673  55ee 8003               	bra +
   674                          df_setfp:
   675  55f0 a90300             	lda #3
   676  55f3 8580               +	sta df_fp
   677  55f5 3b                 	tsc
   678  55f6 18                 	clc
   679  55f7 6580               	adc df_fp
   680  55f9 8580               	sta df_fp
   681  55fb 6482               	stz df_fp+2
   682  55fd 60                 	rts
   683                          
   684                          ; A = FN_CNT of the frame at df_fp (Z set if 0; Y = FN_CNT)
   685                          df_cnt:
   686  55fe a00400             	ldy #FN_CNT
   687  5601 b780               	lda [df_fp],y
   688  5603 60                 	rts
   689                          
   690                          ; A = a parameter's number -> A0 = its entry in the frame at df_fp
   691                          df_ent:
   692  5604 0a                 	asl
   693  5605 0a                 	asl
   694  5606 0a                 	asl
   695  5607 858e               	sta df_t			; * 8
   696  5609 0a                 	asl
   697  560a 0a                 	asl
   698  560b 0a                 	asl				; * 64
   699  560c 38                 	sec
   700  560d e58e               	sbc df_t			; * 56
   701  560f 18                 	clc
   702  5610 691000             	adc #FN_ENT
   703  5613 6580               	adc df_fp
   704  5615 8520               	sta a0
   705  5617 6422               	stz a0+2
   706  5619 60                 	rts
   707                          
   708                          ; the long at frame offset Y = the direct page long at X / the other way round
   709                          df_putl:
   710  561a b500               	lda 0,x
   711  561c 9780               	sta [df_fp],y
   712  561e c8                 	iny
   713  561f c8                 	iny
   714  5620 b502               	lda 2,x
   715  5622 9780               	sta [df_fp],y
   716  5624 60                 	rts
   717                          df_getl:
   718  5625 b780               	lda [df_fp],y
   719  5627 9500               	sta 0,x
   720  5629 c8                 	iny
   721  562a c8                 	iny
   722  562b b780               	lda [df_fp],y
   723  562d 9502               	sta 2,x
   724  562f 60                 	rts
   725                          
   726                          ; the long at D_x(A6) (X = x) to D_y(A6) (Y = y)
   727                          df_dd:
   728  5630 848e               	sty df_t
   729  5632 9b                 	txy
   730  5633 b738               	lda [a6],y
   731  5635 aa                 	tax
   732  5636 c8                 	iny
   733  5637 c8                 	iny
   734  5638 b738               	lda [a6],y
   735  563a a48e               	ldy df_t
   736  563c c8                 	iny
   737  563d c8                 	iny
   738  563e 9738               	sta [a6],y
   739  5640 88                 	dey
   740  5641 88                 	dey
   741  5642 8a                 	txa
   742  5643 9738               	sta [a6],y
   743  5645 60                 	rts
   744                          
   745                          ; what a multi-line call saves: D_xxx offset, frame offset, bytes
   746                          df_xtab:
   747  5646 2800d8010800       	!word D_CURLIN, FN_SCURL, 8	; D_CURLIN, D_STMT
   748  564c 5407e0011000       	!word D_STMTSP, FN_SSP, 16	; D_STMTSP, D_TMPBASE, D_GCFLOOR, D_CALLFR
   749  5652 5800f0010100       	!word D_SLIF, FN_SSLIF, 1
   750  5658 4800f4013800       	!word 72, FN_SAVE1, 56
   751  565e c0002c023000       	!word D_SWVAL, FN_SAVE2, 48
   752  5664 18075c022c00       	!word D_UFMT, FN_SAVE3, 44
   753                          df_xend:
   754                          
   755                          ; A = 0: copy the caller's state (df_xtab) into the frame at df_fp; A <> 0: put it back
   756                          df_xfer:
   757  566a 858c               	sta df_dir
   758  566c a20000             	ldx #0
   759                          @e:
   760  566f 18                 	clc
   761  5670 a538               	lda a6
   762  5672 7d4656             	adc df_xtab,x
   763  5675 8584               	sta df_src
   764  5677 a53a               	lda a6+2
   765  5679 690000             	adc #0
   766  567c 8586               	sta df_src+2
   767  567e 18                 	clc
   768  567f a580               	lda df_fp
   769  5681 7d4856             	adc df_xtab+2,x
   770  5684 8588               	sta df_dst
   771  5686 648a               	stz df_dst+2
   772  5688 a58c               	lda df_dir
   773  568a f010               	beq @c
   774  568c a584               	lda df_src			; the other way round
   775  568e a488               	ldy df_dst
   776  5690 8588               	sta df_dst
   777  5692 8484               	sty df_src
   778  5694 a586               	lda df_src+2
   779  5696 a48a               	ldy df_dst+2
   780  5698 858a               	sta df_dst+2
   781  569a 8486               	sty df_src+2
   782                          @c:
   783  569c bc4a56             	ldy df_xtab+4,x
   784  569f e220               	+A8
   785  56a1 88                 -	dey
   786  56a2 b784               	lda [df_src],y
   787  56a4 9788               	sta [df_dst],y
   788  56a6 c00000             	cpy #0
   789  56a9 d0f6               	bne -
   790  56ab c220               	+A16
   791  56ad 8a                 	txa
   792  56ae 18                 	clc
   793  56af 690600             	adc #6
   794  56b2 aa                 	tax
   795  56b3 e02400             	cpx #df_xend-df_xtab
   796  56b6 d0b7               	bne @e
   797  56b8 60                 	rts
   798                          
   799                          ; peek, with A = the character (high byte 0, Z set if it's 0)
   800                          df_peek:
   801  56b9 208d0f             	jsr peek
   802  56bc a500               	lda d0
   803  56be 29ff00             	and #$00ff
   804  56c1 60                 	rts
   805                          
   806                          ; peeka0, the same way
   807                          df_pk0:
   808  56c2 208d10             	jsr peeka0
   809  56c5 a500               	lda d0
   810  56c7 29ff00             	and #$00ff
   811  56ca 60                 	rts
   812                          
   813                          ; ---------------------------------------------------------------- SWAP, MID$ =
   814                          
   815                          ; SWAP var, var (the same type)
   816                          st_swap:
   817  56cb 200039             	jsr target
   818  56ce d426d424           	+PUSH32 a1
   819  56d2 d41c               	pei (d7)
   820  56d4 a92c008500209e0f   	+EXPECT ','
   821  56dc 200039             	jsr target
   822  56df 68                 	pla
   823  56e0 8518               	sta d6
   824  56e2 68852868852a       	+POP32 a2
   825  56e8 a518               	lda d6
   826  56ea c51c               	cmp d7
   827  56ec d07c               	bne @tm
   828  56ee a61c               	ldx d7
   829  56f0 bdbe36             	lda ksize,x
   830  56f3 29ff00             	and #$00ff
   831  56f6 aa                 	tax
   832  56f7 a00000             	ldy #0
   833                          @s:
   834  56fa b724               	lda [a1],y
   835  56fc 48                 	pha
   836  56fd b728               	lda [a2],y
   837  56ff 9724               	sta [a1],y
   838  5701 68                 	pla
   839  5702 9728               	sta [a2],y
   840  5704 c8                 	iny
   841  5705 c8                 	iny
   842  5706 ca                 	dex
   843  5707 ca                 	dex
   844  5708 d0f0               	bne @s
   845  570a a51c               	lda d7
   846  570c c90400             	cmp #K_STR
   847  570f d058               	bne @r
   848                          	; the heap blocks know who owns them
   849  5711 a5248520a5268522   	+MOV32 a1,a0
   850  5719 a528852ca52a852e   	+MOV32 a2,a3
   851  5721 203457             	jsr @own
   852  5724 a5288520a52a8522   	+MOV32 a2,a0
   853  572c a524852ca526852e   	+MOV32 a1,a3
   854                          @own:					; A0 now holds what A3 had
   855  5734 a720               	lda [a0]
   856  5736 8530               	sta a4
   857  5738 a00200             	ldy #2
   858  573b b720               	lda [a0],y
   859  573d 8532               	sta a4+2
   860  573f 0530               	ora a4
   861  5741 f026               	beq @r
   862  5743 38a530e908008530...	+SUBI32 8,a4
   863  5752 a730               	lda [a4]
   864  5754 c52c               	cmp a3
   865  5756 d011               	bne @r
   866  5758 a00200             	ldy #2
   867  575b b730               	lda [a4],y
   868  575d c52e               	cmp a3+2
   869  575f d008               	bne @r
   870  5761 a520               	lda a0
   871  5763 8730               	sta [a4]
   872  5765 a522               	lda a0+2
   873  5767 9730               	sta [a4],y
   874                          @r:
   875  5769 60                 	rts
   876                          @tm:
   877  576a a903004c931c       	+ERROR E_TM
   878                          
   879                          ; evalint, which has to fit in 32 bits (D0 = 0) -> D1
   880                          df_eint:
   881  5770 20ce7f             	jsr evalint
   882  5773 a5000502           	+TST32 d0
   883  5777 d001               	bne df_fc
   884  5779 60                 	rts
   885                          df_fc:
   886  577a a906004c931c       	+ERROR E_FC
   887                          
   888                          ; MID$(var$, start [, n]) = string: replace characters (the length doesn't change)
   889                          st_midset:
   890  5780 a928008500209e0f   	+EXPECT '('
   891  5788 200039             	jsr target
   892  578b a51c               	lda d7
   893  578d c90400             	cmp #K_STR
   894  5790 f006               	beq +
   895  5792 a903004c931c       	+ERROR E_TM
   896  5798 d426d424           +	+PUSH32 a1
   897  579c a92c008500209e0f   	+EXPECT ','
   898  57a4 207057             	jsr df_eint
   899  57a7 a5040506           	+TST32 d1
   900  57ab f0cd               	beq df_fc
   901  57ad d406d404           	+PUSH32 d1
   902  57b1 a9ffff8504a90000...	+LDI32 65535,d1
   903  57bb 20b956             	jsr df_peek
   904  57be c92c00             	cmp #','
   905  57c1 d009               	bne @nn
   906  57c3 e634d002e636       	+INC32 a5
   907  57c9 207057             	jsr df_eint
   908                          @nn:
   909  57cc d406d404           	+PUSH32 d1
   910  57d0 a929008500209e0f   	+EXPECT ')'
   911  57d8 a93d008500209e0f   	+EXPECT '='
   912  57e0 20bd7f             	jsr evalstr
   913  57e3 68850868850a       	+POP32 d2			; n
   914  57e9 688504688506       	+POP32 d1			; start
   915  57ef 688524688526       	+POP32 a1			; the variable
   916  57f5 a00400             	ldy #4				; its length
   917  57f8 b724               	lda [a1],y
   918  57fa 850c               	sta d3
   919  57fc c8                 	iny
   920  57fd c8                 	iny
   921  57fe b724               	lda [a1],y
   922  5800 850e               	sta d3+2
   923  5802 a50ec506d004a50c...	+CMP32 d1,d3
   924  580c b003               	bcs +
   925  580e 4c7a57             	jmp df_fc
   926  5811 38a50ce504850ca5...+	+SUB32 d1,d3
   927  581e e60cd002e60e       	+INC32 d3			; room from start to the end
   928  5824 a08800b7388500c8...	+LDD32 D_VA+8,d0
   929  5831 a502c50ad004a500...	+CMP32 d2,d0
   930  583b 9008               	bcc +
   931  583d a5088500a50a8502   	+MOV32 d2,d0
   932  5845 a502c50ed004a500...+	+CMP32 d3,d0
   933  584f 9008               	bcc +
   934  5851 a50c8500a50e8502   	+MOV32 d3,d0
   935  5859 a724               +	lda [a1]
   936  585b 18                 	clc
   937  585c 6504               	adc d1
   938  585e aa                 	tax
   939  585f a00200             	ldy #2
   940  5862 b724               	lda [a1],y
   941  5864 6506               	adc d1+2
   942  5866 8526               	sta a1+2
   943  5868 8624               	stx a1
   944  586a a524d002c626c624   	+DEC32 a1
   945  5872 a08400b7388520c8...	+LDD32 D_VA+4,a0
   946  587f 4c8258             	jmp movebytes
   947                          
   948                          ; copy D0 bytes from A0 to A1, the right way round if they overlap
   949                          movebytes:
   950  5882 a5000502           	+TST32 d0
   951  5886 f06d               	beq @r
   952  5888 a526c522d004a524...	+CMP32 a0,a1
   953  5892 b003               	bcs +
   954  5894 4c5a7b             	jmp copyb
   955  5897 f05c               +	beq @r
   956  5899 18a52065008520a5...	+ADD32 d0,a0
   957  58a6 18a52465008524a5...	+ADD32 d0,a1
   958                          @c:					; backwards, up to 32K at a time
   959  58b3 a500               	lda d0
   960  58b5 a602               	ldx d0+2
   961  58b7 f003               	beq +
   962  58b9 a90080             	lda #$8000
   963  58bc 8590               +	sta df_n
   964  58be 38                 	sec
   965  58bf a520               	lda a0
   966  58c1 e590               	sbc df_n
   967  58c3 8520               	sta a0
   968  58c5 b002               	bcs +
   969  58c7 c622               	dec a0+2
   970  58c9 38                 +	sec
   971  58ca a524               	lda a1
   972  58cc e590               	sbc df_n
   973  58ce 8524               	sta a1
   974  58d0 b002               	bcs +
   975  58d2 c626               	dec a1+2
   976  58d4 38                 +	sec
   977  58d5 a500               	lda d0
   978  58d7 e590               	sbc df_n
   979  58d9 8500               	sta d0
   980  58db b002               	bcs +
   981  58dd c602               	dec d0+2
   982  58df a490               +	ldy df_n
   983  58e1 e220               	+A8
   984  58e3 88                 -	dey
   985  58e4 b720               	lda [a0],y
   986  58e6 9724               	sta [a1],y
   987  58e8 c00000             	cpy #0
   988  58eb d0f6               	bne -
   989  58ed c220               	+A16
   990  58ef a5000502           	+TST32 d0
   991  58f3 d0be               	bne @c
   992                          @r:
   993  58f5 60                 	rts
   994                          
   995                          ; ELSEIF reached by running: the end of a THEN part, go past ENDIF
   996                          st_elseif:
   997  58f6 a90100             	lda #1
   998  58f9 8518               	sta d6
   999  58fb 641a               	stz d6+2
  1000  58fd 4cd327             	jmp skipblock
  1001                          
  1002                          ; ---------------------------------------------------------------- ON ERROR, RESUME, ERROR
  1003                          
  1004                          ; ON ERROR GOTO line (0 = off)
  1005                          st_onerror:
  1006  5900 e634d002e636       	+INC32 a5
  1007  5906 20b956             	jsr df_peek
  1008  5909 c98800             	cmp #TK_GOTO
  1009  590c d04a               	bne @sn
  1010  590e e634d002e636       	+INC32 a5
  1011  5914 20d405             	jsr jumpline
  1012  5917 a5000502           	+TST32 d0
  1013  591b f01a               	beq @off
  1014  591d a00807a5009738c8...	+STD32 d0,D_ONERR
  1015  592a a9ff00             	lda #$ff
  1016  592d a02e07e2209738c2...	+STDB D_ONERRF
  1017  5936 60                 	rts
  1018                          @off:
  1019  5937 a02e07e220a90097...	+CLRDB D_ONERRF
  1020  5942 a02f07b73829ff00   	+LDDB D_INERR
  1021  594a f00b               	beq @r
  1022                          	; inside the handler: stop with the error after all
  1023  594c 205e59             	jsr df_rsm
  1024  594f a02c07b738         	+LDD D_ERRCODE
  1025  5954 4c931c             	jmp error
  1026                          @r:
  1027  5957 60                 	rts
  1028                          @sn:
  1029  5958 a900004c931c       	+ERROR E_SN
  1030                          
  1031                          ; leave the handler: back in the line of the error -> A0 = its statement
  1032                          df_rsm:
  1033  595e a02f07e220a90097...	+CLRDB D_INERR
  1034  5969 a20c07             	ldx #D_ERRLIN
  1035  596c a02800             	ldy #D_CURLIN
  1036  596f 203056             	jsr df_dd
  1037  5972 a01007b7388520c8...	+LDD32 D_ERRSTMT,a0
  1038  597f 60                 	rts
  1039                          
  1040                          ; RESUME [0 | NEXT | line]
  1041                          st_resume:
  1042  5980 a02f07b73829ff00   	+LDDB D_INERR
  1043  5988 f04c               	beq @rw
  1044  598a 20b956             	jsr df_peek
  1045  598d f026               	beq @same
  1046  598f c93a00             	cmp #':'
  1047  5992 f021               	beq @same
  1048  5994 c9a200             	cmp #TK_ELSE
  1049  5997 f01c               	beq @same
  1050  5999 c98200             	cmp #TK_NEXT
  1051  599c f01c               	beq @next
  1052  599e 20d405             	jsr jumpline
  1053  59a1 a5000502           	+TST32 d0
  1054  59a5 f00e               	beq @same
  1055  59a7 a02f07e220a90097...	+CLRDB D_INERR
  1056  59b2 4c7e1c             	jmp goline
  1057                          @same:
  1058  59b5 205e59             	jsr df_rsm
  1059  59b8 8006               	bra @go
  1060                          @next:
  1061  59ba 205e59             	jsr df_rsm
  1062  59bd 20fe0f             	jsr skipstmt
  1063                          @go:
  1064  59c0 a5208534a5228536   	+MOV32 a0,a5
  1065  59c8 a05800e220a90097...	+CLRDB D_SLIF
  1066  59d3 4ce619             	jmp newstmt
  1067                          @rw:
  1068  59d6 a916004c931c       	+ERROR E_RW
  1069                          
  1070                          ; ERROR n: cause error n (1-255)
  1071                          st_error:
  1072  59dc 207057             	jsr df_eint
  1073  59df a506               	lda d1+2
  1074  59e1 d030               	bne @fc
  1075  59e3 a504               	lda d1
  1076  59e5 f02c               	beq @fc
  1077  59e7 c90001             	cmp #256
  1078  59ea b027               	bcs @fc
  1079  59ec a20000             	ldx #0
  1080                          @l:
  1081  59ef bd0b21             	lda gwnum,x
  1082  59f2 29ff00             	and #$00ff
  1083  59f5 c504               	cmp d1
  1084  59f7 f016               	beq @e
  1085  59f9 e8                 	inx
  1086  59fa e02d00             	cpx #E_LAST+1
  1087  59fd 90f0               	bcc @l
  1088  59ff a02407a5049738c8...	+STD32 d1,D_ERRNUM
  1089  5a0c a21700             	ldx #E_UP
  1090                          @e:
  1091  5a0f 8a                 	txa
  1092  5a10 4c931c             	jmp error
  1093                          @fc:
  1094  5a13 4c7a57             	jmp df_fc
  1095                          
  1096                          fn_err:
  1097  5a16 a02407             	ldy #D_ERRNUM
  1098  5a19 8003               	bra +
  1099                          fn_erl:
  1100  5a1b a02807             	ldy #D_ERRLINE
  1101  5a1e b738               +	lda [a6],y
  1102  5a20 8504               	sta d1
  1103  5a22 c8                 	iny
  1104  5a23 c8                 	iny
  1105  5a24 b738               	lda [a6],y
  1106  5a26 8506               	sta d1+2
  1107  5a28 64006402           	+CLR32 d0
  1108  5a2c 4c6580             	jmp setint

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
    24  5a2f e634d002e636       	+INC32 a5
    25  5a35 a0f807b73829ff00   	+LDDB D_FOUT			; (as evalp)
    26  5a3d 48                 	pha
    27  5a3e a0f807e220a90097...	+CLRDB D_FOUT
    28  5a49 20bd7f             	jsr evalstr
    29  5a4c 68                 	pla
    30  5a4d a0f807e2209738c2...	+STDB D_FOUT
    31  5a56 a08400b7388540c8...	+LDD32 D_VA+4, t0
    32  5a63 a01807a5409738c8...	+STD32 t0, D_UFMT
    33  5a70 a08800b7388540c8...	+LDD32 D_VA+8, t0
    34  5a7d a01c07a5409738c8...	+STD32 t0, D_UFLEN
    35  5a8a a5400542           	+TST32 t0
    36  5a8e d006               	bne +
    37  5a90 a906004c931c       	+ERROR E_FC
    38  5a96 a02007a900009738...+	+CLRD32 D_UPOS
    39  5aa2 a03007e220a90097...	+CLRDB D_UNL
    40  5aad 204e5b             	jsr us_peek
    41  5ab0 c93b00             	cmp #';'
    42  5ab3 f00b               	beq @s
    43  5ab5 c92c00             	cmp #','
    44  5ab8 f006               	beq @s
    45  5aba a900004c931c       	+ERROR E_SN
    46                          @s:
    47  5ac0 e634d002e636       	+INC32 a5
    48                          @item:
    49  5ac6 204e5b             	jsr us_peek
    50  5ac9 f06a               	beq @fin
    51  5acb c93a00             	cmp #':'
    52  5ace f065               	beq @fin
    53  5ad0 c9a200             	cmp #TK_ELSE
    54  5ad3 f060               	beq @fin
    55  5ad5 a90100             	lda #1				; print up to the next field, going round if need be
    56  5ad8 8500               	sta d0
    57  5ada 20605b             	jsr ufield
    58  5add 20272f             	jsr evalp
    59  5ae0 a03107b73829ff00   	+LDDB D_UTYPE
    60  5ae8 c90100             	cmp #1
    61  5aeb f00f               	beq @num
    62  5aed a08000b738         	+LDD D_VA
    63  5af2 c90300             	cmp #T_STR
    64  5af5 d051               	bne @tm
    65  5af7 20c35d             	jsr ustr
    66  5afa 800d               	bra @sep
    67                          @num:
    68  5afc a08000b738         	+LDD D_VA
    69  5b01 c90300             	cmp #T_STR
    70  5b04 f042               	beq @tm
    71  5b06 20415e             	jsr unum
    72                          @sep:
    73  5b09 a03007e220a90097...	+CLRDB D_UNL
    74  5b14 204e5b             	jsr us_peek
    75  5b17 c93b00             	cmp #';'
    76  5b1a f005               	beq @more
    77  5b1c c92c00             	cmp #','
    78  5b1f d014               	bne @fin
    79                          @more:
    80  5b21 e634d002e636       	+INC32 a5
    81  5b27 a9ff00             	lda #$ff
    82  5b2a a03007e2209738c2...	+STDB D_UNL
    83  5b33 8091               	bra @item
    84                          @fin:
    85  5b35 6400               	stz d0				; the text after the last field
    86  5b37 20605b             	jsr ufield
    87  5b3a a03007b73829ff00   	+LDDB D_UNL
    88  5b42 d003               	bne @r
    89  5b44 20d30d             	jsr crlf
    90                          @r:
    91  5b47 60                 	rts
    92                          @tm:
    93  5b48 a903004c931c       	+ERROR E_TM
    94                          
    95                          ; peek, then A = the character (high byte 0), Z set at the end of the line
    96                          us_peek:
    97  5b4e 208d0f             	jsr peek
    98  5b51 a500               	lda d0
    99  5b53 29ff00             	and #$00ff
   100  5b56 60                 	rts
   101                          
   102                          ; D_UPOS = D_UPOS + 1 -> A (the format is at most 65535 bytes: the high word stays 0)
   103                          us_incpos:
   104  5b57 a02007             	ldy #D_UPOS
   105  5b5a b738               	lda [a6],y
   106  5b5c 1a                 	inc
   107  5b5d 9738               	sta [a6],y
   108  5b5f 60                 	rts
   109                          
   110                          ; print the format's text from D_UPOS up to the next field and read that field into D_U...
   111                          ; D0 = 1: go round to the start at the end (there must be a field somewhere); 0: stop at
   112                          ; the end
   113                          ufield:
   114  5b60 a500               	lda d0
   115  5b62 8510               	sta d4
   116  5b64 6414               	stz d5				; went round already
   117  5b66 a01807b7388528c8...	+LDD32 D_UFMT, a2
   118                          @l:
   119  5b73 a02007b738         	+LDD D_UPOS
   120  5b78 850c               	sta d3
   121  5b7a a01c07             	ldy #D_UFLEN
   122  5b7d d738               	cmp [a6],y
   123  5b7f 9018               	bcc @c
   124  5b81 a510               	lda d4
   125  5b83 f052               	beq @none
   126  5b85 a514               	lda d5
   127  5b87 d05a               	bne @fc
   128  5b89 e614               	inc d5
   129  5b8b a02007a900009738...	+CLRD32 D_UPOS
   130  5b97 80da               	bra @l
   131                          @c:
   132  5b99 18                 	clc				; A0 = the format + D_UPOS
   133  5b9a a528               	lda a2
   134  5b9c 650c               	adc d3
   135  5b9e 8520               	sta a0
   136  5ba0 a52a               	lda a2+2
   137  5ba2 690000             	adc #0
   138  5ba5 8522               	sta a0+2
   139  5ba7 20ff5b             	jsr ustart			; a field here?
   140  5baa a03107b73829ff00   	+LDDB D_UTYPE
   141  5bb2 d02e               	bne @r
   142  5bb4 a72029ff00         	+GETC a0
   143  5bb9 c95f00             	cmp #'_'			; _ prints the next character as it is
   144  5bbc d00f               	bne @p
   145  5bbe 20575b             	jsr us_incpos
   146  5bc1 a01c07             	ldy #D_UFLEN
   147  5bc4 d738               	cmp [a6],y
   148  5bc6 b0ab               	bcs @l
   149  5bc8 a00100             	ldy #1
   150  5bcb b720               	lda [a0],y
   151                          @p:
   152  5bcd 8500               	sta d0
   153  5bcf 20360d             	jsr putc
   154  5bd2 20575b             	jsr us_incpos
   155  5bd5 809c               	bra @l
   156                          @none:
   157  5bd7 a03107e220a90097...	+CLRDB D_UTYPE
   158                          @r:
   159  5be2 60                 	rts
   160                          @fc:
   161  5be3 a906004c931c       	+ERROR E_FC
   162                          
   163                          ; D_UTYPE = A, D_UPOS = D_UPOS + Y
   164                          us_settype:
   165  5be9 8482               	sty us_tmp
   166  5beb a03107e2209738c2...	+STDB D_UTYPE
   167  5bf4 a02007             	ldy #D_UPOS
   168  5bf7 b738               	lda [a6],y
   169  5bf9 18                 	clc
   170  5bfa 6582               	adc us_tmp
   171  5bfc 9738               	sta [a6],y
   172  5bfe 60                 	rts
   173                          
   174                          ; is there a field at A0 (position D_UPOS)? sets D_UTYPE (0 = no) and moves D_UPOS past it
   175                          ; (Y below is the 68000's A3 - A0, us_rem is A1 - A0)
   176                          ustart:
   177  5bff a03107e220a90097...	+CLRDB D_UTYPE
   178  5c0a a01c07             	ldy #D_UFLEN
   179  5c0d b738               	lda [a6],y
   180  5c0f a02007             	ldy #D_UPOS
   181  5c12 38                 	sec
   182  5c13 f738               	sbc [a6],y
   183  5c15 8580               	sta us_rem
   184  5c17 a72029ff00         	+GETC a0
   185  5c1c c92100             	cmp #'!'
   186  5c1f d005               	bne @bs
   187  5c21 a90200             	lda #2
   188  5c24 8008               	bra @one
   189                          @bs:
   190  5c26 c92600             	cmp #'&'
   191  5c29 d008               	bne @bk
   192  5c2b a90400             	lda #4
   193                          @one:
   194  5c2e a00100             	ldy #1
   195  5c31 80b6               	bra us_settype
   196                          @bk:
   197  5c33 c95c00             	cmp #92				; backslash
   198  5c36 d023               	bne @n
   199  5c38 a00100             	ldy #1
   200                          @bl:
   201  5c3b 20665d             	jsr us_chr
   202  5c3e b01a               	bcs @no				; no closing \: just text
   203  5c40 c92000             	cmp #' '
   204  5c43 d003               	bne @be
   205  5c45 c8                 	iny
   206  5c46 80f3               	bra @bl
   207                          @be:
   208  5c48 c95c00             	cmp #92
   209  5c4b d00d               	bne @no
   210  5c4d c8                 	iny
   211  5c4e 98                 	tya
   212  5c4f a040079738         	+STD D_UWID
   213  5c54 a8                 	tay
   214  5c55 a90300             	lda #3
   215  5c58 808f               	bra us_settype
   216                          @no:
   217  5c5a 60                 	rts
   218                          @n:
   219                          	; a number field? + # . $$ ** **$
   220  5c5b a20c00             	ldx #12
   221  5c5e 7484               -	stz us_f,x			; UBEF UDIG UDEC UPT UCOMMA UPLUS UTRAIL USTAR UDOLLAR UEXP
   222  5c60 ca                 	dex
   223  5c61 ca                 	dex
   224  5c62 10fa               	bpl -
   225  5c64 a00000             	ldy #0
   226  5c67 c92b00             	cmp #'+'
   227  5c6a d00e               	bne @st
   228                          	; + only starts a field if # or . (then #) or $$ or ** follows
   229  5c6c c8                 	iny
   230  5c6d 207a5d             	jsr us_numahead
   231  5c70 b0e8               	bcs @no
   232  5c72 a28c00             	ldx #us_plus
   233  5c75 20705d             	jsr us_setff
   234  5c78 e684               	inc us_bef
   235                          @st:
   236  5c7a 20b35d             	jsr us_is2star
   237  5c7d d018               	bne @dl
   238  5c7f a28e00             	ldx #us_star
   239  5c82 20705d             	jsr us_setff
   240  5c85 e684               	inc us_bef
   241  5c87 e684               	inc us_bef
   242  5c89 c8                 	iny
   243  5c8a c8                 	iny
   244  5c8b 20665d             	jsr us_chr
   245  5c8e b02c               	bcs @digs
   246  5c90 c92400             	cmp #'$'
   247  5c93 d027               	bne @digs
   248  5c95 8015               	bra @dol1
   249                          @dl:
   250  5c97 20665d             	jsr us_chr
   251  5c9a c92400             	cmp #'$'
   252  5c9d d018               	bne @digs0
   253  5c9f c8                 	iny
   254  5ca0 20665d             	jsr us_chr
   255  5ca3 b0b5               	bcs @no
   256  5ca5 c92400             	cmp #'$'
   257  5ca8 d0b0               	bne @no
   258  5caa e684               	inc us_bef
   259                          @dol1:
   260  5cac a28f00             	ldx #us_dollar
   261  5caf 20705d             	jsr us_setff
   262  5cb2 e684               	inc us_bef
   263  5cb4 c8                 	iny
   264  5cb5 8005               	bra @digs
   265                          @digs0:
   266                          	; it has to start with # or .#
   267  5cb7 207a5d             	jsr us_numahead
   268  5cba b09e               	bcs @no
   269                          @digs:
   270  5cbc 20665d             	jsr us_chr
   271  5cbf 9003               	bcc +
   272  5cc1 828700             	brl @end
   273  5cc4 c92300             +	cmp #'#'
   274  5cc7 d007               	bne @cm
   275  5cc9 e684               	inc us_bef
   276  5ccb e686               	inc us_dig
   277  5ccd c8                 	iny
   278  5cce 80ec               	bra @digs
   279                          @cm:
   280  5cd0 c92c00             	cmp #','
   281  5cd3 d00f               	bne @pt
   282  5cd5 a584               	lda us_bef			; a comma only counts inside the digits
   283  5cd7 f072               	beq @end
   284  5cd9 a28b00             	ldx #us_comma
   285  5cdc 20705d             	jsr us_setff
   286  5cdf e684               	inc us_bef
   287  5ce1 c8                 	iny
   288  5ce2 80d8               	bra @digs
   289                          @pt:
   290  5ce4 c92e00             	cmp #'.'
   291  5ce7 d016               	bne @ex
   292  5ce9 a28a00             	ldx #us_pt
   293  5cec 20705d             	jsr us_setff
   294  5cef c8                 	iny
   295                          @dd:
   296  5cf0 20665d             	jsr us_chr
   297  5cf3 b056               	bcs @end
   298  5cf5 c92300             	cmp #'#'
   299  5cf8 d005               	bne @ex
   300  5cfa e688               	inc us_dec
   301  5cfc c8                 	iny
   302  5cfd 80f1               	bra @dd
   303                          @ex:
   304                          	; ^^^^
   305  5cff 98                 	tya
   306  5d00 18                 	clc
   307  5d01 690400             	adc #4
   308  5d04 c580               	cmp us_rem
   309  5d06 f002               	beq +
   310  5d08 b01c               	bcs @tr
   311  5d0a bb                 +	tyx
   312  5d0b b720               	lda [a0],y
   313  5d0d c95e5e             	cmp #'^'+'^'*256
   314  5d10 d013               	bne @tr0
   315  5d12 c8                 	iny
   316  5d13 c8                 	iny
   317  5d14 b720               	lda [a0],y
   318  5d16 c95e5e             	cmp #'^'+'^'*256
   319  5d19 d00a               	bne @tr0
   320  5d1b a29000             	ldx #us_exp
   321  5d1e 20705d             	jsr us_setff
   322  5d21 c8                 	iny
   323  5d22 c8                 	iny
   324  5d23 8001               	bra @tr
   325                          @tr0:
   326  5d25 9b                 	txy
   327                          @tr:
   328  5d26 20665d             	jsr us_chr
   329  5d29 b020               	bcs @end
   330  5d2b c92d00             	cmp #'-'
   331  5d2e d005               	bne @tp
   332  5d30 a90100             	lda #1
   333  5d33 800f               	bra @tset
   334                          @tp:
   335  5d35 c92b00             	cmp #'+'
   336  5d38 d011               	bne @end
   337  5d3a a58c               	lda us_plus
   338  5d3c 29ff00             	and #$00ff
   339  5d3f d00a               	bne @end
   340  5d41 a90200             	lda #2
   341                          @tset:
   342  5d44 a28d00             	ldx #us_trail
   343  5d47 20735d             	jsr us_setb
   344  5d4a c8                 	iny
   345                          @end:
   346  5d4b a20000             	ldx #0				; the field's description to D_UBEF..D_UEXP
   347  5d4e 5a                 	phy
   348  5d4f a03207             	ldy #D_UBEF
   349  5d52 b584               -	lda us_f,x
   350  5d54 9738               	sta [a6],y
   351  5d56 e8                 	inx
   352  5d57 e8                 	inx
   353  5d58 c8                 	iny
   354  5d59 c8                 	iny
   355  5d5a e00e00             	cpx #14
   356  5d5d d0f3               	bne -
   357  5d5f 7a                 	ply
   358  5d60 a90100             	lda #1
   359  5d63 4ce95b             	jmp us_settype
   360                          
   361                          ; the format byte at A0+Y -> A (carry clear), or carry set at the end of the format
   362                          us_chr:
   363  5d66 c480               	cpy us_rem
   364  5d68 b005               	bcs +
   365  5d6a b720               	lda [a0],y
   366  5d6c 29ff00             	and #$00ff
   367  5d6f 60                 +	rts
   368                          
   369                          ; the byte at direct page X = $ff (us_setff) or A (us_setb)
   370                          us_setff:
   371  5d70 a9ff00             	lda #$ff
   372                          us_setb:
   373  5d73 e220               	+A8
   374  5d75 9500               	sta 0,x
   375  5d77 c220               	+A16
   376  5d79 60                 	rts
   377                          
   378                          ; does a number field start at A0+Y? (# or .# or $$ or **) carry clear if so. keeps Y
   379                          us_numahead:
   380  5d7a 5a                 	phy
   381  5d7b 20665d             	jsr us_chr
   382  5d7e b02d               	bcs @nah
   383  5d80 c92300             	cmp #'#'
   384  5d83 f02b               	beq @yes
   385  5d85 c92e00             	cmp #'.'
   386  5d88 d00d               	bne @na2
   387  5d8a c8                 	iny
   388  5d8b 20665d             	jsr us_chr
   389  5d8e b01d               	bcs @nah
   390  5d90 c92300             	cmp #'#'
   391  5d93 f01b               	beq @yes
   392  5d95 8016               	bra @nah
   393                          @na2:
   394  5d97 c92400             	cmp #'$'
   395  5d9a f005               	beq @na3
   396  5d9c c92a00             	cmp #'*'
   397  5d9f d00c               	bne @nah
   398                          @na3:
   399  5da1 8582               	sta us_tmp
   400  5da3 c8                 	iny
   401  5da4 20665d             	jsr us_chr
   402  5da7 b004               	bcs @nah
   403  5da9 c582               	cmp us_tmp
   404  5dab f003               	beq @yes
   405                          @nah:
   406  5dad 7a                 	ply
   407  5dae 38                 	sec
   408  5daf 60                 	rts
   409                          @yes:
   410  5db0 7a                 	ply
   411  5db1 18                 	clc
   412  5db2 60                 	rts
   413                          
   414                          ; ** at A0+Y? Z set if so. keeps Y
   415                          us_is2star:
   416  5db3 98                 	tya
   417  5db4 1a                 	inc
   418  5db5 c580               	cmp us_rem
   419  5db7 b006               	bcs +
   420  5db9 b720               	lda [a0],y
   421  5dbb c92a2a             	cmp #'*'+'*'*256
   422  5dbe 60                 	rts
   423  5dbf a90100             +	lda #1
   424  5dc2 60                 	rts
   425                          
   426                          ; print the string VA in the field just read
   427                          ustr:
   428  5dc3 a08400b7388520c8...	+LDD32 D_VA+4, a0
   429  5dd0 a08800b7388504c8...	+LDD32 D_VA+8, d1
   430  5ddd a03107b73829ff00   	+LDDB D_UTYPE
   431  5de5 c90400             	cmp #4
   432  5de8 d003               	bne +
   433  5dea 4c6a0e             	jmp putn			; & all of it
   434  5ded a20100             +	ldx #1				; ! one character
   435  5df0 c90200             	cmp #2
   436  5df3 f006               	beq @w
   437  5df5 a04007b738         	+LDD D_UWID
   438  5dfa aa                 	tax
   439                          @w:
   440  5dfb 8608               	stx d2
   441  5dfd 640a               	stz d2+2
   442  5dff a50ac506d004a508...	+CMP32 d1, d2			; D1 <= D2: all of it
   443  5e09 b008               	bcs @p
   444  5e0b a5088504a50a8506   	+MOV32 d2, d1
   445                          @p:
   446  5e13 38a508e5048508a5...	+SUB32 d1, d2			; padding
   447  5e20 d408               	pei (d2)
   448  5e22 206a0e             	jsr putn
   449  5e25 68                 	pla
   450  5e26 8508               	sta d2
   451                          @sp:
   452  5e28 a508               	lda d2
   453  5e2a f007               	beq @r
   454  5e2c 20d80d             	jsr space
   455  5e2f c608               	dec d2
   456  5e31 80f5               	bra @sp
   457                          @r:
   458  5e33 60                 	rts
   459                          
   460                          ; A (low byte) to (A1)+, for unum. keeps X and Y
   461                          us_out:
   462  5e34 e220               	+A8
   463  5e36 8724               	sta [a1]
   464  5e38 c220               	+A16
   465  5e3a e624d002e626       	+INC32 a1
   466  5e40 60                 	rts
   467                          
   468                          ; print the number VA in the field just read
   469                          unum:
   470  5e41 18a5386980008520...	+LEAD D_VA, a0
   471  5e50 20f074             	jsr toflt
   472  5e53 a20000             	ldx #0				; the float to FPACC (both little endian)
   473  5e56 a08400             	ldy #D_VA+4
   474  5e59 b738               -	lda [a6],y
   475  5e5b 9fe0fc1b           	sta FPACC,x
   476  5e5f c8                 	iny
   477  5e60 c8                 	iny
   478  5e61 e8                 	inx
   479  5e62 e8                 	inx
   480  5e63 e00a00             	cpx #10
   481  5e66 d0f1               	bne -
   482  5e68 e220               	+A8
   483  5e6a a920               	lda #X
   484  5e6c 8f53fc1b           	sta FP_CLASS
   485  5e70 c220               	+A16
   486  5e72 afbffc1b           	lda FPCOND
   487  5e76 290200             	and #2
   488  5e79 851c               	sta d7				; D7 = negative
   489  5e7b 641e               	stz d7+2
   490  5e7d e220               	+A8
   491  5e7f a922               	lda #X+2			; |x|
   492  5e81 8f52fc1b           	sta FP_FUNC
   493  5e85 c220               	+A16
   494  5e87 a03e07b73829ff00   	+LDDB D_UEXP
   495  5e8f aa                 	tax
   496  5e90 a03607b738         	+LDD D_UDEC
   497  5e95 c91400             	cmp #20
   498  5e98 9003               	bcc +
   499  5e9a a91300             	lda #19
   500  5e9d 092000             +	ora #X
   501  5ea0 e220               	+A8
   502  5ea2 e00000             	cpx #0
   503  5ea5 d006               	bne @e
   504  5ea7 8f55fc1b           	sta FP_TOAF
   505  5eab 8004               	bra @t
   506                          @e:
   507  5ead 8f56fc1b           	sta FP_TOAE
   508                          @t:
   509  5eb1 afbffc1b           	lda FPCOND
   510  5eb5 c220               	+A16
   511  5eb7 292000             	and #$20
   512  5eba f003               	beq +
   513  5ebc 824f01             	brl @over
   514                          +	; the digits before the point (or the mantissa's one digit), then the rest
   515  5ebf a20000             	ldx #0				; integer digits
   516  5ec2 a04001             	ldy #D_SCRATCH
   517  5ec5 e220               	+A8
   518                          @i:
   519  5ec7 bfc0fc1b           	lda FPASCII,x
   520  5ecb f00e               	beq @ie
   521  5ecd c92e               	cmp #'.'
   522  5ecf f00a               	beq @ie
   523  5ed1 c945               	cmp #'E'
   524  5ed3 f006               	beq @ie
   525  5ed5 9738               	sta [a6],y
   526  5ed7 e8                 	inx
   527  5ed8 c8                 	iny
   528  5ed9 80ec               	bra @i
   529                          @ie:
   530  5edb c220               	+A16
   531  5edd 860c               	stx d3
   532  5edf 8a                 	txa				; A4 = the rest: .digits and/or E+nn
   533  5ee0 18                 	clc
   534  5ee1 69c0fc             	adc #FPASCII & $ffff
   535  5ee4 8530               	sta a4
   536  5ee6 a91b00             	lda #FPASCII >> 16
   537  5ee9 8532               	sta a4+2
   538                          	; "0" with no # before the point prints nothing there
   539  5eeb e00100             	cpx #1
   540  5eee d016               	bne @bl
   541  5ef0 a04001b73829ff00   	+LDDB D_SCRATCH
   542  5ef8 c93000             	cmp #'0'
   543  5efb d009               	bne @bl
   544  5efd a03407b738         	+LDD D_UDIG
   545  5f02 d002               	bne @bl
   546  5f04 640c               	stz d3
   547                          @bl:
   548                          	; build the left part at D_NUMBUF: sign, $, digits with commas
   549  5f06 18a5386900018524...	+LEAD D_NUMBUF, a1
   550  5f15 a03a07b73829ff00   	+LDDB D_UPLUS
   551  5f1d f00f               	beq @ns
   552  5f1f a92b00             	lda #'+'
   553  5f22 a61c               	ldx d7
   554  5f24 f003               	beq @ps
   555  5f26 a92d00             	lda #'-'
   556                          @ps:
   557  5f29 20345e             	jsr us_out
   558  5f2c 8014               	bra @dol
   559                          @ns:
   560  5f2e a03b07b73829ff00   	+LDDB D_UTRAIL
   561  5f36 d00a               	bne @dol
   562  5f38 a51c               	lda d7
   563  5f3a f006               	beq @dol
   564  5f3c a92d00             	lda #'-'
   565  5f3f 20345e             	jsr us_out
   566                          @dol:
   567  5f42 a03d07b73829ff00   	+LDDB D_UDOLLAR
   568  5f4a f006               	beq @dg
   569  5f4c a92400             	lda #'$'
   570  5f4f 20345e             	jsr us_out
   571                          @dg:
   572  5f52 a03907b73829ff00   	+LDDB D_UCOMMA
   573  5f5a 8544               	sta t1
   574  5f5c a50c               	lda d3
   575  5f5e 8510               	sta d4				; digits left
   576  5f60 a04001             	ldy #D_SCRATCH
   577  5f63 8020               	bra @de
   578                          @dl:
   579  5f65 b738               	lda [a6],y
   580  5f67 c8                 	iny
   581  5f68 20345e             	jsr us_out
   582  5f6b c610               	dec d4
   583  5f6d f016               	beq @de
   584  5f6f a544               	lda t1
   585  5f71 f012               	beq @de
   586  5f73 a510               	lda d4				; a comma when the digits left are a multiple of 3
   587  5f75 38                 	sec
   588  5f76 e90300             -	sbc #3
   589  5f79 f004               	beq +
   590  5f7b b0f9               	bcs -
   591  5f7d 8006               	bra @de
   592  5f7f a92c00             +	lda #','
   593  5f82 20345e             	jsr us_out
   594                          @de:
   595  5f85 a510               	lda d4
   596  5f87 d0dc               	bne @dl
   597                          	; pad to the width
   598  5f89 a524               	lda a1
   599  5f8b 38                 	sec
   600  5f8c e538               	sbc a6
   601  5f8e 38                 	sec
   602  5f8f e90001             	sbc #D_NUMBUF
   603  5f92 8540               	sta t0				; length
   604  5f94 a90000             	lda #0
   605  5f97 20345e             	jsr us_out
   606  5f9a a03207b738         	+LDD D_UBEF
   607  5f9f 38                 	sec
   608  5fa0 e540               	sbc t0
   609  5fa2 b00b               	bcs @pad
   610  5fa4 a92500             	lda #'%'			; too wide: % and all of it
   611  5fa7 8500               	sta d0
   612  5fa9 20360d             	jsr putc
   613  5fac a90000             	lda #0
   614                          @pad:
   615  5faf 8508               	sta d2
   616  5fb1 a22000             	ldx #' '
   617  5fb4 a03c07b73829ff00   	+LDDB D_USTAR
   618  5fbc f003               	beq +
   619  5fbe a22a00             	ldx #'*'
   620  5fc1 8600               +	stx d0
   621                          @pl:
   622  5fc3 a508               	lda d2
   623  5fc5 f007               	beq @pp
   624  5fc7 20360d             	jsr putc
   625  5fca c608               	dec d2
   626  5fcc 80f5               	bra @pl
   627                          @pp:
   628  5fce 18a5386900018520...	+LEAD D_NUMBUF, a0
   629  5fdd 201f0e             	jsr puts
   630                          	; the point, the decimals and the exponent
   631  5fe0 a5308520a5328522   	+MOV32 a4, a0
   632  5fe8 201f0e             	jsr puts
   633                          	; a trailing sign
   634  5feb a03b07b73829ff00   	+LDDB D_UTRAIL
   635  5ff3 f018               	beq @r
   636  5ff5 aa                 	tax
   637  5ff6 a92d00             	lda #'-'
   638  5ff9 a41c               	ldy d7
   639  5ffb d00b               	bne @tc
   640  5ffd a92000             	lda #' '
   641  6000 e00200             	cpx #2
   642  6003 d003               	bne @tc
   643  6005 a92b00             	lda #'+'
   644                          @tc:
   645  6008 8500               	sta d0
   646  600a 4c360d             	jmp putc
   647                          @r:
   648  600d 60                 	rts
   649                          @over:
   650  600e a92500             	lda #'%'			; doesn't fit at all
   651  6011 8500               	sta d0
   652  6013 20360d             	jsr putc
   653  6016 20b077             	jsr numtext
   654  6019 4c1f0e             	jmp puts
   655                          
   656                          ; ---------------------------------------------------------------- RENUM
   657                          
   658                          ; RENUM [new [, from [, step]]]: renumber the lines from line "from" on (default: all),
   659                          ; starting at new (default 10), step apart (default 10), and change the line numbers in
   660                          ; GOTO, GOSUB, THEN, ELSE, ON ... GOTO/GOSUB, RESTORE, RUN and RESUME to match
   661                          st_renum:
   662  601c a90000             	lda #0				; D_RNEW, D_RFROM, D_RSTEP
   663  601f a04407             	ldy #D_RNEW
   664  6022 9738               -	sta [a6],y
   665  6024 c8                 	iny
   666  6025 c8                 	iny
   667  6026 c05007             	cpy #D_RNEW+12
   668  6029 d0f7               	bne -
   669  602b a90a00             	lda #10
   670  602e a04407             	ldy #D_RNEW
   671  6031 9738               	sta [a6],y
   672  6033 a04c07             	ldy #D_RSTEP
   673  6036 9738               	sta [a6],y
   674  6038 a94407             	lda #D_RNEW
   675  603b 8508               	sta d2
   676  603d 208761             	jsr us_optnum
   677  6040 d02d               	bne @go
   678  6042 e634d002e636       	+INC32 a5
   679  6048 a94807             	lda #D_RFROM
   680  604b 8508               	sta d2
   681  604d 208761             	jsr us_optnum
   682  6050 d01d               	bne @go
   683  6052 e634d002e636       	+INC32 a5
   684  6058 205b05             	jsr linenum
   685  605b a5000502           	+TST32 d0
   686  605f d006               	bne +
   687  6061 a906004c931c       	+ERROR E_FC
   688  6067 a94c07             +	lda #D_RSTEP
   689  606a 8508               	sta d2
   690  606c 20a161             	jsr us_stnum
   691                          @go:
   692                          	; the line before "from" has to stay below the new numbers, and the last new number
   693                          	; has to fit
   694  606f 64106412           	+CLR32 d4			; lines being renumbered
   695  6073 a9ffff             	lda #$ffff			; the line before "from" (none)
   696  6076 8514               	sta d5
   697  6078 8516               	sta d5+2
   698  607a 20ae61             	jsr us_first
   699                          @c:
   700  607d f020               	beq @ce
   701  607f 20cd61             	jsr us_cmpfrom
   702  6082 b010               	bcs @in
   703  6084 a00200             	ldy #LNUM
   704  6087 b720               	lda [a0],y
   705  6089 8514               	sta d5
   706  608b a00400             	ldy #LNUM+2
   707  608e b720               	lda [a0],y
   708  6090 8516               	sta d5+2
   709  6092 8006               	bra @cn
   710                          @in:
   711  6094 e610d002e612       	+INC32 d4
   712                          @cn:
   713  609a 20bf61             	jsr us_next
   714  609d 80de               	bra @c
   715                          @ce:
   716  609f a5100512           	+TST32 d4
   717  60a3 d003               	bne +
   718  60a5 82cd00             	brl @done
   719  60a8 a514               +	lda d5
   720  60aa 2516               	and d5+2
   721  60ac c9ffff             	cmp #$ffff
   722  60af f019               	beq @lo
   723  60b1 a04407b7388540c8...	+LDD32 D_RNEW, t0
   724  60be a516c542d004a514...	+CMP32 t0, d5
   725  60c8 b062               	bcs @fc
   726                          @lo:
   727  60ca a5108500a5128502   	+MOV32 d4, d0
   728  60d2 a500d002c602c600   	+DEC32 d0
   729  60da a04c07b7388504c8...	+LDD32 D_RSTEP, d1
   730  60e7 20e175             	jsr umul32
   731  60ea a5000502           	+TST32 d0
   732  60ee d03c               	bne @fc
   733  60f0 a04407b7388540c8...	+LDD32 D_RNEW, t0
   734  60fd 18a50465408504a5...	+ADD32 t0, d1
   735  610a b020               	bcs @fc
   736  610c a504               	lda d1
   737  610e 2506               	and d1+2
   738  6110 c9ffff             	cmp #$ffff			; DIRECT
   739  6113 f017               	beq @fc
   740                          	; pass 1: the references (the line numbers aren't changed yet)
   741  6115 20ae61             	jsr us_first
   742                          @p1:
   743  6118 f018               	beq @p2
   744  611a d422d420           	+PUSH32 a0
   745  611e 208162             	jsr rnline
   746  6121 688520688522       	+POP32 a0
   747  6127 20bf61             	jsr us_next
   748  612a 80ec               	bra @p1
   749                          @fc:
   750  612c a906004c931c       	+ERROR E_FC
   751                          @p2:
   752                          	; pass 2: the line numbers
   753  6132 a04407b7388504c8...	+LDD32 D_RNEW, d1
   754  613f 20ae61             	jsr us_first
   755                          @q:
   756  6142 f031               	beq @done
   757  6144 20cd61             	jsr us_cmpfrom
   758  6147 9027               	bcc @qn
   759  6149 a00200             	ldy #LNUM
   760  614c a504               	lda d1
   761  614e 9720               	sta [a0],y
   762  6150 c8                 	iny
   763  6151 c8                 	iny
   764  6152 a506               	lda d1+2
   765  6154 9720               	sta [a0],y
   766  6156 a04c07b7388540c8...	+LDD32 D_RSTEP, t0
   767  6163 18a50465408504a5...	+ADD32 t0, d1
   768                          @qn:
   769  6170 20bf61             	jsr us_next
   770  6173 80cd               	bra @q
   771                          @done:
   772  6175 20b20c             	jsr clear_all
   773  6178 a04000a900009738...	+CLRD32 D_CONTPTR
   774  6184 4c3704             	jmp ready
   775                          
   776                          ; an optional line number at A5 to the long at D2(A6), then Z set if a comma follows
   777                          us_optnum:
   778  6187 204e5b             	jsr us_peek
   779  618a 20d30f             	jsr isdigit
   780  618d b009               	bcs +
   781  618f 205b05             	jsr linenum
   782  6192 20a161             	jsr us_stnum
   783  6195 208d0f             	jsr peek
   784  6198 a500               +	lda d0
   785  619a 29ff00             	and #$00ff
   786  619d c92c00             	cmp #','
   787  61a0 60                 	rts
   788                          
   789                          ; the long at D2(A6) = D0
   790                          us_stnum:
   791  61a1 a408               	ldy d2
   792  61a3 a500               	lda d0
   793  61a5 9738               	sta [a6],y
   794  61a7 c8                 	iny
   795  61a8 c8                 	iny
   796  61a9 a502               	lda d0+2
   797  61ab 9738               	sta [a6],y
   798  61ad 60                 	rts
   799                          
   800                          ; A0 = the first program line, then as us_next
   801                          us_first:
   802  61ae 18a5386900408520...	+LEAD D_SIZE, a0
   803  61bd 800b               	bra +
   804                          ; A0 = the next line; A = its length word, Z set at the end of the program
   805                          us_next:
   806  61bf 18                 	clc
   807  61c0 a720               	lda [a0]
   808  61c2 6520               	adc a0
   809  61c4 8520               	sta a0
   810  61c6 9002               	bcc +
   811  61c8 e622               	inc a0+2
   812  61ca a720               +	lda [a0]
   813  61cc 60                 	rts
   814                          
   815                          ; compare line A0's number with D_RFROM: carry set if LNUM(A0) >= D_RFROM. keeps X
   816                          us_cmpfrom:
   817  61cd a00400             	ldy #LNUM+2
   818  61d0 b720               	lda [a0],y
   819  61d2 a04a07             	ldy #D_RFROM+2
   820  61d5 d738               	cmp [a6],y
   821  61d7 d00a               	bne +
   822  61d9 a00200             	ldy #LNUM
   823  61dc b720               	lda [a0],y
   824  61de a04807             	ldy #D_RFROM
   825  61e1 d738               	cmp [a6],y
   826  61e3 60                 +	rts
   827                          
   828                          ; the new number for old line D0 -> D1, carry set if there's no such line
   829                          rnmap:
   830  61e4 d40ad408           	+PUSH32 d2
   831  61e8 d422d420           	+PUSH32 a0
   832  61ec 6408640a           	+CLR32 d2			; index among the renumbered lines
   833  61f0 20ae61             	jsr us_first
   834                          @l:
   835  61f3 f064               	beq @no
   836  61f5 a00200             	ldy #LNUM
   837  61f8 b720               	lda [a0],y
   838  61fa c500               	cmp d0
   839  61fc d04b               	bne @n
   840  61fe a00400             	ldy #LNUM+2
   841  6201 b720               	lda [a0],y
   842  6203 c502               	cmp d0+2
   843  6205 d042               	bne @n
   844  6207 a5008504a5028506   	+MOV32 d0, d1			; found; it keeps its number if it's before "from"
   845  620f 20cd61             	jsr us_cmpfrom
   846  6212 9032               	bcc @yes
   847  6214 a5088500a50a8502   	+MOV32 d2, d0
   848  621c a04c07b7388504c8...	+LDD32 D_RSTEP, d1
   849  6229 20d575             	jsr mul32lo
   850  622c a04407b7388504c8...	+LDD32 D_RNEW, d1
   851  6239 18a50465008504a5...	+ADD32 d0, d1
   852                          @yes:
   853  6246 18                 	clc
   854  6247 8011               	bra +
   855                          @n:
   856  6249 20cd61             	jsr us_cmpfrom
   857  624c 9006               	bcc @nx
   858  624e e608d002e60a       	+INC32 d2
   859                          @nx:
   860  6254 20bf61             	jsr us_next
   861  6257 809a               	bra @l
   862                          @no:
   863  6259 38                 	sec
   864  625a 688520688522       +	+POP32 a0			; (POP32 keeps the carry)
   865  6260 68850868850a       	+POP32 d2
   866  6266 60                 	rts
   867                          
   868                          ; (A2)+ -> (A3)+ and A, Z set if it's 0
   869                          us_mv:
   870  6267 a728               	lda [a2]
   871  6269 29ff00             	and #$00ff
   872  626c e628d002e62a       	+INC32 a2
   873                          ; A (low byte) -> (A3)+. keeps A and gives Z for it
   874                          us_st3:
   875  6272 aa                 	tax
   876  6273 e220               	+A8
   877  6275 872c               	sta [a3]
   878  6277 c220               	+A16
   879  6279 e62cd002e62e       	+INC32 a3
   880  627f 8a                 	txa
   881  6280 60                 	rts
   882                          
   883                          ; rewrite the references in line A0 (into D_CRUNCH, then back into the line)
   884                          rnline:
   885  6281 a5208530a5228532   	+MOV32 a0, a4			; the line
   886  6289 18                 	clc				; from
   887  628a a520               	lda a0
   888  628c 690600             	adc #LH
   889  628f 8528               	sta a2
   890  6291 a522               	lda a0+2
   891  6293 690000             	adc #0
   892  6296 852a               	sta a2+2
   893  6298 18a538690003852c...	+LEAD D_CRUNCH, a3		; to
   894                          @l:
   895  62a7 206762             	jsr us_mv
   896  62aa d003               	bne +
   897  62ac 82f701             	brl @end
   898  62af c92200             +	cmp #34
   899  62b2 f05a               	beq @str
   900  62b4 c98e00             	cmp #TK_REM
   901  62b7 f064               	beq @raw
   902  62b9 c9ac00             	cmp #TK_APOS
   903  62bc f05f               	beq @raw
   904  62be c98300             	cmp #TK_DATA
   905  62c1 f065               	beq @data
   906  62c3 c98800             	cmp #TK_GOTO
   907  62c6 f023               	beq @list
   908  62c8 c98c00             	cmp #TK_GOSUB
   909  62cb f01e               	beq @list
   910  62cd c9c100             	cmp #TK_THEN
   911  62d0 f014               	beq @one
   912  62d2 c9a200             	cmp #TK_ELSE
   913  62d5 f00f               	beq @one
   914  62d7 c98b00             	cmp #TK_RESTORE
   915  62da f00a               	beq @one
   916  62dc c98900             	cmp #TK_RUN
   917  62df f005               	beq @one
   918  62e1 c9bb00             	cmp #TK_RESUME
   919  62e4 d0c1               	bne @l
   920                          @one:
   921  62e6 204d63             	jsr @num
   922  62e9 80bc               	bra @l
   923                          @list:
   924  62eb 204d63             	jsr @num
   925  62ee b0b7               	bcs @l
   926                          @ll:
   927  62f0 a728               	lda [a2]			; , another number (ON ... GOTO)
   928  62f2 29ff00             	and #$00ff
   929  62f5 c92000             	cmp #' '
   930  62f8 d005               	bne @lc
   931  62fa 206762             	jsr us_mv
   932  62fd 80f1               	bra @ll
   933                          @lc:
   934  62ff c92c00             	cmp #','
   935  6302 d0a3               	bne @l
   936  6304 206762             	jsr us_mv
   937  6307 204d63             	jsr @num
   938  630a 90e4               	bcc @ll
   939  630c 8099               	bra @l
   940                          @str:
   941  630e 206762             	jsr us_mv
   942  6311 d003               	bne +
   943  6313 829001             	brl @end
   944  6316 c92200             +	cmp #34
   945  6319 d0f3               	bne @str
   946  631b 808a               	bra @l
   947                          @raw:
   948  631d 206762             	jsr us_mv
   949  6320 d0fb               	bne @raw
   950  6322 828101             	brl @end
   951                          @tol:
   952  6325 827fff             	brl @l
   953                          @data:
   954  6328 6404               	stz d1
   955                          @dl:
   956  632a a728               	lda [a2]
   957  632c 29ff00             	and #$00ff
   958  632f f0f4               	beq @tol
   959  6331 c92200             	cmp #34
   960  6334 d009               	bne @dq
   961  6336 aa                 	tax
   962  6337 a504               	lda d1
   963  6339 490100             	eor #1
   964  633c 8504               	sta d1
   965  633e 8a                 	txa
   966                          @dq:
   967  633f a604               	ldx d1
   968  6341 d005               	bne @dc
   969  6343 c93a00             	cmp #':'
   970  6346 f0dd               	beq @tol
   971                          @dc:
   972  6348 206762             	jsr us_mv
   973  634b 80dd               	bra @dl
   974                          ; spaces, then a line number to change. carry set if there was no number
   975                          @num:
   976  634d a728               	lda [a2]
   977  634f 29ff00             	and #$00ff
   978  6352 c92000             	cmp #' '
   979  6355 d005               	bne @nd
   980  6357 206762             	jsr us_mv
   981  635a 80f1               	bra @num
   982                          @nd:
   983  635c 8500               	sta d0
   984  635e 20d30f             	jsr isdigit
   985  6361 9001               	bcc +
   986  6363 60                 	rts				; carry set: no number
   987                          +	; read it (an overflowing number is left alone)
   988  6364 a5288524a52a8526   	+MOV32 a2, a1
   989  636c 64006402           	+CLR32 d0
   990                          @nr:
   991  6370 a728               	lda [a2]
   992  6372 29ff00             	and #$00ff
   993  6375 38                 	sec
   994  6376 e93000             	sbc #'0'
   995  6379 9055               	bcc @ne
   996  637b c90a00             	cmp #10
   997  637e b050               	bcs @ne
   998  6380 8504               	sta d1
   999  6382 e628d002e62a       	+INC32 a2
  1000  6388 a502c99919d005a5...	+CMPI32 429496730, d0
  1001  6394 b031               	bcs @nbig
  1002  6396 a5008540a5028542   	+MOV32 d0, t0			; D0 = D0 * 10 + the digit
  1003  639e 06002602           	+LSL32 d0
  1004  63a2 06002602           	+LSL32 d0
  1005  63a6 18a50065408500a5...	+ADD32 t0, d0
  1006  63b3 06002602           	+LSL32 d0
  1007  63b7 18                 	clc
  1008  63b8 a500               	lda d0
  1009  63ba 6504               	adc d1
  1010  63bc 8500               	sta d0
  1011  63be a502               	lda d0+2
  1012  63c0 690000             	adc #0
  1013  63c3 8502               	sta d0+2
  1014  63c5 90a9               	bcc @nr
  1015                          @nbig:
  1016  63c7 a9ffff             	lda #$ffff
  1017  63ca 8500               	sta d0
  1018  63cc 8502               	sta d0+2
  1019  63ce 80a0               	bra @nr
  1020                          @ne:
  1021  63d0 a5008514a5028516   	+MOV32 d0, d5
  1022  63d8 20e461             	jsr rnmap
  1023  63db b039               	bcs @nf
  1024                          	; write the new number
  1025  63dd 64006402           	+CLR32 d0
  1026  63e1 d42ad428           	+PUSH32 a2
  1027  63e5 d42ed42c           	+PUSH32 a3
  1028  63e9 d432d430           	+PUSH32 a4
  1029  63ed 203477             	jsr itoa
  1030  63f0 688530688532       	+POP32 a4
  1031  63f6 68852c68852e       	+POP32 a3
  1032  63fc 68852868852a       	+POP32 a2
  1033                          @nw:
  1034  6402 a72029ff00         	+GETC a0
  1035  6407 f00b               	beq @nok
  1036  6409 207262             	jsr us_st3
  1037  640c e620d002e622       	+INC32 a0
  1038  6412 80ee               	bra @nw
  1039                          @nok:
  1040  6414 18                 	clc
  1041  6415 60                 	rts
  1042                          @nf:
  1043                          	; no such line: leave it, and say so
  1044  6416 d426d424           	+PUSH32 a1
  1045  641a d42ad428           	+PUSH32 a2
  1046  641e d42ed42c           	+PUSH32 a3
  1047  6422 d432d430           	+PUSH32 a4
  1048  6426 20f00d             	jsr pstr
  1049  6429 556e646566696e65...	!tx "Undefined line ",0
  1050  6439 64006402           	+CLR32 d0
  1051  643d a5148504a5168506   	+MOV32 d5, d1
  1052  6445 20c90e             	jsr pint
  1053  6448 20f00d             	jsr pstr
  1054  644b 20696e2000         	!tx " in ",0
  1055  6450 a301               	lda 1,s				; A4 again (pint can change it)
  1056  6452 8530               	sta a4
  1057  6454 a303               	lda 3,s
  1058  6456 8532               	sta a4+2
  1059  6458 64006402           	+CLR32 d0
  1060  645c a00200             	ldy #LNUM
  1061  645f b730               	lda [a4],y
  1062  6461 8504               	sta d1
  1063  6463 a00400             	ldy #LNUM+2
  1064  6466 b730               	lda [a4],y
  1065  6468 8506               	sta d1+2
  1066  646a 20c90e             	jsr pint
  1067  646d 20d30d             	jsr crlf
  1068  6470 688530688532       	+POP32 a4
  1069  6476 68852c68852e       	+POP32 a3
  1070  647c 68852868852a       	+POP32 a2
  1071  6482 688524688526       	+POP32 a1
  1072                          @nc:
  1073  6488 a526c52ad004a524...	+CMP32 a2, a1
  1074  6492 b010               	bcs @nok2
  1075  6494 a72429ff00         	+GETC a1
  1076  6499 207262             	jsr us_st3
  1077  649c e624d002e626       	+INC32 a1
  1078  64a2 80e4               	bra @nc
  1079                          @nok2:
  1080  64a4 18                 	clc
  1081  64a5 60                 	rts
  1082                          @end:
  1083                          	; put it back in the line, which may be longer or shorter now
  1084  64a6 a52c               	lda a3
  1085  64a8 38                 	sec
  1086  64a9 e538               	sbc a6
  1087  64ab 38                 	sec
  1088  64ac e90003             	sbc #D_CRUNCH
  1089  64af 8518               	sta d6				; the text with its zero
  1090  64b1 641a               	stz d6+2
  1091  64b3 c9f501             	cmp #MAXLINE+1
  1092  64b6 9006               	bcc +
  1093  64b8 a914004c931c       	+ERROR E_LL
  1094  64be 18                 +	clc
  1095  64bf 690700             	adc #LH+1
  1096  64c2 29feff             	and #$fffe
  1097  64c5 8514               	sta d5				; the new size
  1098  64c7 6416               	stz d5+2
  1099  64c9 a730               	lda [a4]
  1100  64cb 8510               	sta d4				; the old size
  1101  64cd 6412               	stz d4+2
  1102  64cf a514               	lda d5
  1103  64d1 38                 	sec
  1104  64d2 e510               	sbc d4
  1105  64d4 8504               	sta d1				; how much longer
  1106  64d6 a90000             	lda #0
  1107  64d9 e90000             	sbc #0
  1108  64dc 8506               	sta d1+2
  1109  64de a504               	lda d1
  1110  64e0 d003               	bne +
  1111  64e2 824701             	brl @copy
  1112  64e5 d406d404           +	+PUSH32 d1
  1113  64e9 d416d414           	+PUSH32 d5
  1114  64ed d41ad418           	+PUSH32 d6
  1115  64f1 d432d430           	+PUSH32 a4
  1116  64f5 a506               	lda d1+2
  1117  64f7 1003               	bpl +
  1118  64f9 829b00             	brl @shrink
  1119  64fc a01000b7388524c8...+	+LDD32 D_PRGEND, a1
  1120  6509 18a52465048524a5...	+ADD32 d1, a1
  1121  6516 18a5246902048524...	+ADDI32 2+1024, a1
  1122  6525 a00c00b7388540c8...	+LDD32 D_MEMTOP, t0
  1123  6532 a526c542d004a524...	+CMP32 t0, a1
  1124  653c 9006               	bcc +
  1125  653e a901004c931c       	+ERROR E_OM
  1126  6544 a5308520a5328522   +	+MOV32 a4, a0			; the rest of the program moves up
  1127  654c 18a52065108520a5...	+ADD32 d4, a0
  1128  6559 a01000b7388524c8...	+LDD32 D_PRGEND, a1
  1129  6566 18a5246902008524...	+ADDI32 2, a1
  1130  6575 a5048514a5068516   	+MOV32 d1, d5
  1131  657d a5248504a5268506   	+MOV32 a1, d1
  1132  6585 38a504e5208504a5...	+SUB32 a0, d1
  1133  6592 205a0c             	jsr moveup
  1134  6595 8056               	bra @moved
  1135                          @shrink:
  1136  6597 a5308524a5328526   	+MOV32 a4, a1			; the rest of the program moves down
  1137  659f 18a52465108524a5...	+ADD32 d4, a1
  1138  65ac a5308528a532852a   	+MOV32 a4, a2
  1139  65b4 18a52865148528a5...	+ADD32 d5, a2
  1140  65c1 a01000b7388504c8...	+LDD32 D_PRGEND, d1
  1141  65ce 18a5046902008504...	+ADDI32 2, d1
  1142  65dd 38a504e5248504a5...	+SUB32 a1, d1
  1143  65ea 20320c             	jsr movedown
  1144                          @moved:
  1145  65ed 688530688532       	+POP32 a4
  1146  65f3 68851868851a       	+POP32 d6
  1147  65f9 688514688516       	+POP32 d5
  1148  65ff 688504688506       	+POP32 d1
  1149  6605 a01000b7388540c8...	+LDD32 D_PRGEND, t0
  1150  6612 18a54065048540a5...	+ADD32 d1, t0
  1151  661f a01000a5409738c8...	+STD32 t0, D_PRGEND
  1152                          @copy:
  1153  662c a514               	lda d5
  1154  662e 8730               	sta [a4]
  1155  6630 18a53869fa028540...	+LEAD D_CRUNCH-LH, t0		; D_CRUNCH to LH(A4), D6 bytes
  1156  663f a518               	lda d6
  1157  6641 18                 	clc
  1158  6642 690600             	adc #LH
  1159  6645 8544               	sta t1
  1160  6647 a00600             	ldy #LH
  1161  664a e220               	+A8
  1162  664c b740               -	lda [t0],y
  1163  664e 9730               	sta [a4],y
  1164  6650 c8                 	iny
  1165  6651 c444               	cpy t1
  1166  6653 d0f7               	bne -
  1167  6655 a518               	lda d6				; LH + an odd length: there's a padding byte
  1168  6657 4a                 	lsr
  1169  6658 9004               	bcc +
  1170  665a a900               	lda #0
  1171  665c 9730               	sta [a4],y
  1172  665e c220               +	+A16
  1173  6660 60                 	rts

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
    12  6661 207366             	jsr pk_inblk
    13  6664 a542c91700d005a5...	+CMPI32 BASTOP+1,t0		; ends above BASTOP (the file buffers)?
    14  6670 b04a               	bcs pk_fc
    15  6672 60                 	rts
    16                          
    17                          ; [A1, A1+D4) at or above DEF_LOMEM and not in the block (else Illegal function call).
    18                          ; t0 = A1+D4 afterwards. keeps everything else
    19                          pk_inblk:
    20  6673 a526c90100d005a5...	+CMPI32 DEF_LOMEM,a1
    21  667f 903b               	bcc pk_fc
    22  6681 18                 	clc
    23  6682 a524               	lda a1
    24  6684 6510               	adc d4
    25  6686 8540               	sta t0
    26  6688 a526               	lda a1+2
    27  668a 6512               	adc d4+2
    28  668c 8542               	sta t0+2
    29  668e a00800b7388544c8...	+LDD32 D_HIMEM,t1
    30  669b e644d002e646       	+INC32 t1			; the block is [LOMEM, HIMEM+1)
    31  66a1 a526c546d004a524...	+CMP32 t1,a1
    32  66ab b00e               	bcs @ok				; starts above it
    33  66ad a542c53ad004a540...	+CMP32 a6,t0
    34  66b7 f002               	beq @ok
    35  66b9 b001               	bcs pk_fc			; ends inside or above its start
    36                          @ok:
    37  66bb 60                 	rts
    38                          pk_fc:
    39  66bc a906004c931c       	+ERROR E_FC
    40                          
    41                          ; A0 = A0 + the word at (A0): the next line
    42                          pk_nxt:
    43  66c2 a720               	lda [a0]
    44  66c4 18                 	clc
    45  66c5 6520               	adc a0
    46  66c7 8520               	sta a0
    47  66c9 9002               	bcc @r
    48  66cb e622               	inc a0+2
    49                          @r:
    50  66cd 60                 	rts
    51                          
    52                          ; MLIST address: the program listing (as LIST shows it, each line ending with a line
    53                          ; feed) at address, then a zero byte. Says how long that is, the zero included
    54                          st_mlist:
    55  66ce 20e37f             	jsr evaladdr
    56  66d1 a5048524a5068526   	+MOV32 d1,a1
    57  66d9 200467             	jsr mltlen
    58  66dc 206166             	jsr memrange
    59  66df d412d410           	+PUSH32 d4
    60  66e3 d426d424           	+PUSH32 a1
    61  66e7 202867             	jsr mlistto
    62  66ea 20f00d             	jsr pstr
    63  66ed 4c69737465642000   	!tx "Listed ",0
    64  66f5 688514688516       	+POP32 d5
    65  66fb 688510688512       	+POP32 d4
    66  6701 4c7067             	jmp pk_tail
    67                          
    68                          ; the length of the program's listing as MLIST makes it (every line with its line feed,
    69                          ; then a zero) -> D4. Keeps A1
    70                          mltlen:
    71  6704 a90100             	lda #1
    72  6707 8510               	sta d4
    73  6709 6412               	stz d4+2
    74  670b 20ab67             	jsr pk_first
    75                          @n:
    76  670e a720               	lda [a0]
    77  6710 f015               	beq @ne
    78  6712 200618             	jsr linelen
    79  6715 38                 	sec				; + 1
    80  6716 a510               	lda d4
    81  6718 6500               	adc d0
    82  671a 8510               	sta d4
    83  671c a512               	lda d4+2
    84  671e 6502               	adc d0+2
    85  6720 8512               	sta d4+2
    86  6722 20c266             	jsr pk_nxt
    87  6725 80e7               	bra @n
    88                          @ne:
    89  6727 60                 	rts
    90                          
    91                          ; list the program at A1, as LIST shows it, each line ending with a line feed, then a
    92                          ; zero (the room was checked: mltlen). Keeps D4
    93                          mlistto:
    94  6728 d412d410           	+PUSH32 d4
    95  672c a0d007a5249738c8...	+STD32 a1,D_OUTPTR		; putc writes there now
    96  6739 20ab67             	jsr pk_first
    97                          @l:
    98  673c a720               	lda [a0]
    99  673e f008               	beq @e
   100  6740 20d718             	jsr listline
   101  6743 20c266             	jsr pk_nxt
   102  6746 80f4               	bra @l
   103                          @e:
   104  6748 a0d007b7388520c8...	+LDD32 D_OUTPTR,a0
   105  6755 e220               	+A8
   106  6757 a900               	lda #0
   107  6759 8720               	sta [a0]
   108  675b c220               	+A16
   109  675d a0d007a900009738...	+CLRD32 D_OUTPTR		; back on the screen
   110  6769 688510688512       	+POP32 d4
   111  676f 60                 	rts
   112                          
   113                          ; print D4 as pdechex does, then " bytes at $" and D5 in 6 hex digits, a new line
   114                          pk_tail:
   115  6770 d416d414           	+PUSH32 d5
   116  6774 a5108504a5128506   	+MOV32 d4,d1
   117  677c 20ab6a             	jsr pdechex
   118  677f 20f00d             	jsr pstr
   119  6782 2062797465732061...	!tx " bytes at $",0
   120  678e 688504688506       	+POP32 d1
   121  6794 a90600             	lda #6
   122  6797 209d67             	jsr pk_hex
   123  679a 4cd30d             	jmp crlf
   124                          
   125                          ; print D1 in hex, at least A digits
   126                          pk_hex:
   127  679d 8508               	sta d2
   128  679f 640a               	stz d2+2
   129  67a1 64006402           	+CLR32 d0
   130  67a5 203388             	jsr hextext
   131  67a8 4c1f0e             	jmp puts
   132                          
   133                          ; A0 = the first line (D_SIZE(A6))
   134                          pk_first:
   135  67ab a90040             	lda #D_SIZE
   136  67ae a22000             	ldx #a0
   137                          	; fall into pk_lea
   138                          
   139                          ; the pseudo register at X = A6 + A
   140                          pk_lea:
   141  67b1 18                 	clc
   142  67b2 6538               	adc a6
   143  67b4 9500               	sta 0,x
   144  67b6 a53a               	lda a6+2
   145  67b8 690000             	adc #0
   146  67bb 9502               	sta 2,x
   147  67bd 60                 	rts
   148                          
   149                          ; INGEST address: the text at address, up to a zero byte, is merged into the program a
   150                          ; line at a time, as if it had been typed: a numbered line goes in (replacing one with
   151                          ; that number), a number on its own deletes that line. Blank lines are skipped; lines
   152                          ; end with a line feed, a carriage return, or both. The variables are cleared afterwards
   153                          st_ingest:
   154  67be 20e37f             	jsr evaladdr
   155  67c1 a5048528a506852a   	+MOV32 d1,a2
   156  67c9 a5048520a5068522   	+MOV32 d1,a0			; find the end
   157                          @z:
   158  67d1 a522c92000d005a5...	+CMPI32 X1CEND,a0
   159  67dd 9003               	bcc @z1
   160  67df 4cbc66             	jmp pk_fc			; no zero before the end of memory
   161                          @z1:
   162  67e2 a720               	lda [a0]
   163  67e4 e620d002e622       	+INC32 a0
   164  67ea 29ff00             	and #$00ff
   165  67ed d0e2               	bne @z
   166  67ef a5208510a5228512   	+MOV32 a0,d4
   167  67f7 38a510e5288510a5...	+SUB32 a2,d4			; its length (with the zero)
   168  6804 a5288524a52a8526   	+MOV32 a2,a1
   169  680c 207366             	jsr pk_inblk			; it mustn't be where the program goes (or in low memory)
   170  680f a0d407a5289738c8...	+STD32 a2,D_INGP
   171  681c a0d807a900009738...	+CLRD32 D_INGN
   172  6828 a0dc07a900009738...	+CLRD32 D_INGL
   173                          @line:
   174  6834 a0dc07             	ldy #D_INGL
   175  6837 20126a             	jsr pk_incd
   176  683a a0d407b7388528c8...	+LDD32 D_INGP,a2
   177  6847 209c68             	jsr ingline			; -> A2 at the line's end
   178                          @eol:
   179  684a a728               	lda [a2]			; past the line end: CR, LF or CR LF
   180  684c 29ff00             	and #$00ff
   181  684f f02b               	beq @done
   182  6851 e628d002e62a       	+INC32 a2
   183  6857 c90d00             	cmp #13
   184  685a d010               	bne @nx
   185  685c a728               	lda [a2]
   186  685e 29ff00             	and #$00ff
   187  6861 c90a00             	cmp #10
   188  6864 d006               	bne @nx
   189  6866 e628d002e62a       	+INC32 a2
   190                          @nx:
   191  686c a0d407a5289738c8...	+STD32 a2,D_INGP
   192  6879 4c3468             	jmp @line
   193                          @done:
   194  687c 20216a             	jsr pk_clr
   195  687f 20f00d             	jsr pstr
   196  6882 496e676573746564...	!tx "Ingested ",0
   197  688c a0d807b7388504c8...	+LDD32 D_INGN,d1
   198  6899 4c316a             	jmp pk_lines
   199                          
   200                          ; one line of text at A2 (ending with a zero, a CR or a LF) into the program, as if it
   201                          ; had been typed: a numbered line goes in (replacing one with that number), a number on
   202                          ; its own deletes that line, a blank line is skipped (INGEST, LOADTEXT). -> A2 at the
   203                          ; line's end. The variables are cleared (clear_all). A line without a number: a message
   204                          ; ("Line D_INGL of the text ...") and Syntax error; one too long: Line too long. Changes
   205                          ; A5 and every pseudo register but A6
   206                          ingline:
   207                          @sp:
   208  689c a728               	lda [a2]			; leading spaces and tabs
   209  689e 29ff00             	and #$00ff
   210  68a1 c92000             	cmp #' '
   211  68a4 f005               	beq @sk
   212  68a6 c90900             	cmp #9
   213  68a9 d008               	bne @se
   214                          @sk:
   215  68ab e628d002e62a       	+INC32 a2
   216  68b1 80e9               	bra @sp
   217                          @se:
   218  68b3 c90000             	cmp #0
   219  68b6 d001               	bne @s1
   220  68b8 60                 	rts
   221                          @s1:
   222  68b9 c90d00             	cmp #13
   223  68bc f005               	beq @e1				; a blank line
   224  68be c90a00             	cmp #10
   225  68c1 d001               	bne @s2
   226                          @e1:
   227  68c3 60                 	rts
   228                          @s2:
   229                          	; the line, up to its end, into a temporary copy (tabs made spaces)
   230  68c4 a00000             	ldy #0
   231                          @ll:
   232  68c7 b728               	lda [a2],y
   233  68c9 29ff00             	and #$00ff
   234  68cc f013               	beq @le
   235  68ce c90d00             	cmp #13
   236  68d1 f00e               	beq @le
   237  68d3 c90a00             	cmp #10
   238  68d6 f009               	beq @le
   239  68d8 c8                 	iny
   240  68d9 d0ec               	bne @ll				; (65536 or more: too long)
   241                          @ls:
   242  68db a914004c931c       	+ERROR E_LL
   243                          @le:
   244  68e1 c0ffff             	cpy #$ffff
   245  68e4 f0f5               	beq @ls				; (with the zero, more than 65535)
   246  68e6 840c               	sty d3
   247  68e8 640e               	stz d3+2
   248  68ea c8                 	iny
   249  68eb 8400               	sty d0
   250  68ed 6402               	stz d0+2
   251  68ef d42ad428           	+PUSH32 a2
   252  68f3 d40ed40c           	+PUSH32 d3
   253  68f7 201a7b             	jsr talloc			; -> A0
   254  68fa 68850c68850e       	+POP32 d3
   255  6900 68852868852a       	+POP32 a2
   256  6906 a5208534a5228536   	+MOV32 a0,a5
   257  690e a00000             	ldy #0
   258  6911 e220               	+A8
   259                          @cl:
   260  6913 c40c               	cpy d3
   261  6915 f00d               	beq @ce
   262  6917 b728               	lda [a2],y
   263  6919 c909               	cmp #9
   264  691b d002               	bne @cs
   265  691d a920               	lda #' '
   266                          @cs:
   267  691f 9720               	sta [a0],y
   268  6921 c8                 	iny
   269  6922 80ef               	bra @cl
   270                          @ce:
   271  6924 a900               	lda #0
   272  6926 9720               	sta [a0],y
   273  6928 c220               	+A16
   274  692a 18a528650c8528a5...	+ADD32 d3,a2
   275  6937 a0d407a5289738c8...	+STD32 a2,D_INGP		; (at the end of this line)
   276  6944 a73429ff00         	+GETC a5
   277  6949 8500               	sta d0
   278  694b 6402               	stz d0+2
   279  694d 20d30f             	jsr isdigit
   280  6950 9003               	bcc @dg
   281  6952 4cb969             	jmp @nonum
   282                          @dg:
   283                          	; the same as a line typed in
   284  6955 205b05             	jsr linenum
   285  6958 a500851ca502851e   	+MOV32 d0,d7
   286  6960 207a0f             	jsr skipsp
   287  6963 a90003             	lda #D_CRUNCH
   288  6966 a22400             	ldx #a1
   289  6969 20b167             	jsr pk_lea
   290  696c 20f410             	jsr crunch
   291  696f a5248518a526851a   	+MOV32 a1,d6
   292  6977 a90003             	lda #D_CRUNCH
   293  697a a22000             	ldx #a0
   294  697d 20b167             	jsr pk_lea
   295  6980 38a518e5208518a5...	+SUB32 a0,d6
   296  698d a51ac90000d005a5...	+CMPI32 1,d6
   297  6999 d004               	bne @ins
   298  699b 6418641a           	+CLR32 d6			; just a number: delete that line
   299                          @ins:
   300  699f 20170b             	jsr edit_line
   301  69a2 20b20c             	jsr clear_all
   302  69a5 a0d807             	ldy #D_INGN
   303  69a8 20126a             	jsr pk_incd
   304  69ab a0d407b7388528c8...	+LDD32 D_INGP,a2
   305  69b8 60                 	rts
   306                          @nonum:
   307  69b9 20216a             	jsr pk_clr
   308  69bc 20f00d             	jsr pstr
   309  69bf 4c696e652000       	!tx "Line ",0
   310  69c5 64006402           	+CLR32 d0
   311  69c9 a0dc07b7388504c8...	+LDD32 D_INGL,d1
   312  69d6 20c90e             	jsr pint
   313  69d9 20f00d             	jsr pstr
   314  69dc 206f662074686520...	!tx " of the text has no line number: ",0
   315  69fe a5348520a5368522   	+MOV32 a5,a0
   316  6a06 201f0e             	jsr puts
   317  6a09 20d30d             	jsr crlf
   318  6a0c a900004c931c       	+ERROR E_SN
   319                          
   320                          ; the long at D_x(A6) (Y = x) plus one
   321                          pk_incd:
   322  6a12 b738               	lda [a6],y
   323  6a14 1a                 	inc
   324  6a15 9738               	sta [a6],y
   325  6a17 d007               	bne @r
   326  6a19 c8                 	iny
   327  6a1a c8                 	iny
   328  6a1b b738               	lda [a6],y
   329  6a1d 1a                 	inc
   330  6a1e 9738               	sta [a6],y
   331                          @r:
   332  6a20 60                 	rts
   333                          
   334                          ; the program has changed: clear the variables, can't CONTinue
   335                          pk_clr:
   336  6a21 20b20c             	jsr clear_all
   337  6a24 a04000a900009738...	+CLRD32 D_CONTPTR
   338  6a30 60                 	rts
   339                          
   340                          ; print D1 (unsigned), then " lines", a new line, and back to Ready
   341                          pk_lines:
   342  6a31 64006402           	+CLR32 d0
   343  6a35 20c90e             	jsr pint
   344  6a38 20f00d             	jsr pstr
   345  6a3b 206c696e65730d00   	!tx " lines",13,0
   346  6a43 4c3704             	jmp ready			; (the program has changed: anything running stops)
   347                          
   348                          ; ---------------------------------------------------------------- PACK, UNPACK
   349                          
   350                          ; a big endian long at A0 (any address) -> D0, A0 after it
   351                          getlong:
   352  6a46 a00200             	ldy #2
   353  6a49 b720               	lda [a0],y
   354  6a4b eb                 	xba
   355  6a4c 8500               	sta d0
   356  6a4e a720               	lda [a0]
   357  6a50 eb                 	xba
   358  6a51 8502               	sta d0+2
   359  6a53 18a5206904008520...	+ADDI32 4,a0
   360  6a62 60                 	rts
   361                          ; D0 as a big endian long at A1 (any address), A1 after it. keeps D0
   362                          putlong:
   363  6a63 a502               	lda d0+2
   364  6a65 eb                 	xba
   365  6a66 8724               	sta [a1]
   366  6a68 a00200             	ldy #2
   367  6a6b a500               	lda d0
   368  6a6d eb                 	xba
   369  6a6e 9724               	sta [a1],y
   370  6a70 18a5246904008524...	+ADDI32 4,a1
   371  6a7f 60                 	rts
   372                          
   373                          ; the sum of D1 bytes at A0 -> D0 (a byte sum: the same whichever way round the words
   374                          ; and longs are). changes A0, D1
   375                          cksum:
   376  6a80 64006402           	+CLR32 d0
   377  6a84 a00000             	ldy #0
   378                          @l:
   379  6a87 a5040506           	+TST32 d1
   380  6a8b f01d               	beq @r
   381  6a8d b720               	lda [a0],y
   382  6a8f 29ff00             	and #$00ff
   383  6a92 18                 	clc
   384  6a93 6500               	adc d0
   385  6a95 8500               	sta d0
   386  6a97 9002               	bcc @n
   387  6a99 e602               	inc d0+2
   388                          @n:
   389  6a9b c8                 	iny
   390  6a9c d002               	bne @d
   391  6a9e e622               	inc a0+2			; on to the next 64K
   392                          @d:
   393  6aa0 a504d002c606c604   	+DEC32 d1
   394  6aa8 80dd               	bra @l
   395                          @r:
   396  6aaa 60                 	rts
   397                          
   398                          ; print D1 as decimal, then " ($hex)"
   399                          pdechex:
   400  6aab d406d404           	+PUSH32 d1
   401  6aaf 64006402           	+CLR32 d0
   402  6ab3 20c90e             	jsr pint
   403  6ab6 20f00d             	jsr pstr
   404  6ab9 20282400           	!tx " ($",0
   405  6abd 688504688506       	+POP32 d1
   406  6ac3 a90100             	lda #1
   407  6ac6 209d67             	jsr pk_hex
   408  6ac9 a92900             	lda #')'
   409  6acc 8500               	sta d0
   410  6ace 4c360d             	jmp putc
   411                          
   412                          ; one line header from A0 to A1 with its words and long the other way round (A0 = A1
   413                          ; is fine): little endian <-> big endian. -> X = the length word as it was at A0, A =
   414                          ; that word swapped
   415                          pk_swl:
   416  6ad1 a00400             	ldy #4
   417  6ad4 b720               	lda [a0],y
   418  6ad6 eb                 	xba
   419  6ad7 48                 	pha
   420  6ad8 a00200             	ldy #2
   421  6adb b720               	lda [a0],y
   422  6add eb                 	xba
   423  6ade a00400             	ldy #4
   424  6ae1 9724               	sta [a1],y			; (the high and low words change places too)
   425  6ae3 68                 	pla
   426  6ae4 a00200             	ldy #2
   427  6ae7 9724               	sta [a1],y
   428  6ae9 a720               	lda [a0]
   429  6aeb aa                 	tax
   430  6aec eb                 	xba
   431  6aed 8724               	sta [a1]
   432  6aef 60                 	rts
   433                          
   434                          ; the line headers from A0 to A1 (the text is already there), up to the zero word.
   435                          ; Carry set: A0 is little endian (PACK); clear: A0 is big endian (UNPACK). A0 ends at
   436                          ; the zero word
   437                          pk_conv:
   438  6af0 08                 	php
   439                          @l:
   440  6af1 a720               	lda [a0]
   441  6af3 f01e               	beq @d
   442  6af5 20d16a             	jsr pk_swl
   443  6af8 28                 	plp
   444  6af9 08                 	php
   445  6afa 9001               	bcc @a
   446  6afc 8a                 	txa
   447                          @a:
   448  6afd 48                 	pha
   449  6afe 18                 	clc
   450  6aff 6520               	adc a0
   451  6b01 8520               	sta a0
   452  6b03 9002               	bcc @b
   453  6b05 e622               	inc a0+2
   454                          @b:
   455  6b07 68                 	pla
   456  6b08 18                 	clc
   457  6b09 6524               	adc a1
   458  6b0b 8524               	sta a1
   459  6b0d 90e2               	bcc @l
   460  6b0f e626               	inc a1+2
   461  6b11 80de               	bra @l
   462                          @d:
   463  6b13 28                 	plp
   464  6b14 60                 	rts
   465                          
   466                          ; PACK address: the program, packed (see PACKVER) at address
   467                          st_pack:
   468  6b15 20e37f             	jsr evaladdr
   469  6b18 a5048524a5068526   	+MOV32 d1,a1			; where
   470  6b20 20496b             	jsr pklen
   471                          	; it has to be in RAM, not in the stack's low memory, not in BASIC's own block
   472  6b23 206166             	jsr memrange
   473  6b26 d426d424           	+PUSH32 a1
   474  6b2a 208a6b             	jsr packto
   475  6b2d 688514688516       	+POP32 d5
   476  6b33 20f00d             	jsr pstr
   477  6b36 5061636b65642000   	!tx "Packed ",0
   478  6b3e 4c7067             	jmp pk_tail
   479                          pk_sig:
   480  6b41 494d4c4250524f47   	!tx "IMLBPROG"
   481                          
   482                          ; D3.L = the program's lines' length (with the zero word), D4.L = the length of a pack of
   483                          ; them. Keeps the rest
   484                          pklen:
   485  6b49 a01000b738850cc8...	+LDD32 D_PRGEND,d3
   486  6b56 18a50c6902c0850c...	+ADDI32 2-D_SIZE,d3
   487  6b65 38a50ce538850ca5...	+SUB32 a6,d3
   488  6b72 a50c8510a50e8512   	+MOV32 d3,d4
   489  6b7a 18a5106914008510...	+ADDI32 PK_HDR,d4
   490  6b89 60                 	rts
   491                          
   492                          ; pack the program (D3 from pklen) at A1: the header, then the lines, their headers big
   493                          ; endian as the 68000 has them. Keeps D3-D7/A2-A6
   494                          packto:
   495  6b8a d426d424           	+PUSH32 a1
   496  6b8e a00600             	ldy #6
   497                          @s:
   498  6b91 b9416b             	lda pk_sig,y
   499  6b94 9724               	sta [a1],y
   500  6b96 88                 	dey
   501  6b97 88                 	dey
   502  6b98 10f7               	bpl @s
   503  6b9a 18a5246908008524...	+ADDI32 8,a1
   504  6ba9 a901008500a90000...	+LDI32 PACKVER,d0
   505  6bb3 20636a             	jsr putlong
   506  6bb6 a50c8500a50e8502   	+MOV32 d3,d0
   507  6bbe 20636a             	jsr putlong
   508  6bc1 20ab67             	jsr pk_first
   509  6bc4 a50c8504a50e8506   	+MOV32 d3,d1
   510  6bcc 20806a             	jsr cksum
   511  6bcf 20636a             	jsr putlong
   512  6bd2 20ab67             	jsr pk_first			; the lines
   513  6bd5 a50c8500a50e8502   	+MOV32 d3,d0
   514  6bdd 205a7b             	jsr copyb
   515                          	; their headers big endian, as the 68000 has them
   516  6be0 a301               	lda 1,s
   517  6be2 8524               	sta a1
   518  6be4 a303               	lda 3,s
   519  6be6 8526               	sta a1+2
   520  6be8 18a5246914008524...	+ADDI32 PK_HDR,a1
   521  6bf7 20ab67             	jsr pk_first
   522  6bfa 38                 	sec
   523  6bfb 20f06a             	jsr pk_conv
   524  6bfe 68                 	pla
   525  6bff 68                 	pla
   526  6c00 60                 	rts
   527                          
   528                          ; UNPACK address: replace the program with the one packed at address (the variables
   529                          ; are cleared). Everything is checked before the program is touched
   530                          st_unpack:
   531  6c01 20e37f             	jsr evaladdr
   532  6c04 a5048528a506852a   	+MOV32 d1,a2			; the pack
   533  6c0c a90000851ca92000...	+LDI32 X1CEND,d7		; (it can be anywhere in memory)
   534  6c16 20316c             	jsr unpackfrom
   535  6c19 20f00d             	jsr pstr
   536  6c1c 556e7061636b6564...	!tx "Unpacked ",0
   537  6c26 a5148504a5168506   	+MOV32 d5,d1
   538  6c2e 4c316a             	jmp pk_lines
   539                          
   540                          ; replace the program with the pack at A2, which can't go past D7 (the variables are
   541                          ; cleared, the files closed) -> D5.L = the lines. Everything is checked before the program
   542                          ; is touched: Not a packed program, Packed by another BASIC version, Out of memory
   543                          unpackfrom:
   544  6c31 a5288500a52a8502   	+MOV32 a2,d0
   545  6c39 18a5006914008500...	+ADDI32 PK_HDR,d0
   546  6c48 a502c51ed004a500...	+CMP32 d7,d0
   547  6c52 f002               	beq +
   548  6c54 b03c               	bcs @np
   549                          +
   550  6c56 a00600             	ldy #6
   551                          @s:
   552  6c59 b728               	lda [a2],y
   553  6c5b d9416b             	cmp pk_sig,y
   554  6c5e d032               	bne @np
   555  6c60 88                 	dey
   556  6c61 88                 	dey
   557  6c62 10f5               	bpl @s
   558  6c64 a5288520a52a8522   	+MOV32 a2,a0
   559  6c6c 18a5206908008520...	+ADDI32 8,a0
   560  6c7b 20466a             	jsr getlong
   561  6c7e a502c90000d005a5...	+CMPI32 PACKVER,d0
   562  6c8a f012               	beq @v
   563  6c8c a91f004c931c       	+ERROR E_PV
   564                          @np:
   565  6c92 a91e004c931c       	+ERROR E_NP
   566                          @om:
   567  6c98 a901004c931c       	+ERROR E_OM
   568                          @v:
   569  6c9e 20466a             	jsr getlong
   570  6ca1 a500850ca502850e   	+MOV32 d0,d3			; the lines' length
   571  6ca9 20466a             	jsr getlong
   572  6cac a5008510a5028512   	+MOV32 d0,d4			; their checksum
   573                          	; a sensible length that fits (with room to spare) in this block
   574  6cb4 a50ec90000d005a5...	+CMPI32 2,d3			; (2: an empty program, just the zero word)
   575  6cc0 90d0               	bcc @np
   576  6cc2 a50c               	lda d3
   577  6cc4 4a                 	lsr
   578  6cc5 b0cb               	bcs @np
   579  6cc7 a5288500a52a8502   	+MOV32 a2,d0
   580  6ccf 18a5006914008500...	+ADDI32 PK_HDR,d0
   581  6cde 18a500650c8500a5...	+ADD32 d3,d0
   582  6ceb a502c51ed004a500...	+CMP32 d7,d0
   583  6cf5 f002               	beq +
   584  6cf7 b099               	bcs @np
   585                          +
   586  6cf9 a90044             	lda #D_SIZE+1024
   587  6cfc a22000             	ldx #a0
   588  6cff 20b167             	jsr pk_lea
   589  6d02 18a520650c8520a5...	+ADD32 d3,a0
   590  6d0f a00c00b7388540c8...	+LDD32 D_MEMTOP,t0
   591  6d1c a522c542d004a520...	+CMP32 t0,a0
   592  6d26 9003               	bcc @o1
   593  6d28 4c986c             	jmp @om
   594                          @o1:
   595  6d2b 205b6e             	jsr pk_pkl			; A0 = the pack's lines
   596  6d2e a50c8504a50e8506   	+MOV32 d3,d1
   597  6d36 20806a             	jsr cksum
   598  6d39 a502c512d004a500...	+CMP32 d4,d0
   599  6d43 f003               	beq @c1
   600  6d45 4c926c             	jmp @np
   601                          @c1:
   602                          	; the lines: each one's length is even and big enough, the numbers go up, the
   603                          	; text ends with a zero, and the zero word comes right at the end
   604  6d48 205b6e             	jsr pk_pkl			; this line
   605  6d4b a520852ca522852e   	+MOV32 a0,a3
   606  6d53 18a52c650c852ca5...	+ADD32 d3,a3
   607  6d60 38a52ce90200852c...	+SUBI32 2,a3			; where the zero word has to be
   608  6d6f 64146416           	+CLR32 d5			; lines
   609  6d73 6418641a           	+CLR32 d6			; the next number has to be at least this
   610                          @ln:
   611  6d77 a720               	lda [a0]			; the length (big endian)
   612  6d79 eb                 	xba
   613  6d7a 8500               	sta d0
   614  6d7c 6402               	stz d0+2
   615  6d7e a500               	lda d0				; (xba sets Z from 8 bits only)
   616  6d80 d003               	bne @nz
   617  6d82 4c0e6e             	jmp @end
   618                          @nz:
   619  6d85 4a                 	lsr
   620  6d86 b072               	bcs @np2
   621  6d88 a500               	lda d0
   622  6d8a c90700             	cmp #LH+1
   623  6d8d 906b               	bcc @np2
   624  6d8f a5208524a5228526   	+MOV32 a0,a1
   625  6d97 18a52465008524a5...	+ADD32 d0,a1			; the next line
   626  6da4 a526c52ed004a524...	+CMP32 a3,a1
   627  6dae f002               	beq @in
   628  6db0 b048               	bcs @np2
   629                          @in:
   630  6db2 a00200             	ldy #2				; the number (big endian)
   631  6db5 b720               	lda [a0],y
   632  6db7 eb                 	xba
   633  6db8 8506               	sta d1+2
   634  6dba a00400             	ldy #4
   635  6dbd b720               	lda [a0],y
   636  6dbf eb                 	xba
   637  6dc0 8504               	sta d1
   638  6dc2 a506c9ffffd005a5...	+CMPI32 DIRECT,d1
   639  6dce b02a               	bcs @np2
   640  6dd0 a506c51ad004a504...	+CMP32 d6,d1
   641  6dda 901e               	bcc @np2
   642  6ddc a5048518a506851a   	+MOV32 d1,d6
   643  6de4 e618d002e61a       	+INC32 d6
   644  6dea a400               	ldy d0				; the text's zero (or the padding after it)
   645  6dec 88                 	dey
   646  6ded 88                 	dey
   647  6dee b720               	lda [a0],y
   648  6df0 8900ff             	bit #$ff00
   649  6df3 f008               	beq @zok
   650  6df5 89ff00             	bit #$00ff
   651  6df8 f003               	beq @zok
   652                          @np2:
   653  6dfa 4c926c             	jmp @np
   654                          @zok:
   655  6dfd e614d002e616       	+INC32 d5
   656  6e03 a5248520a5268522   	+MOV32 a1,a0
   657  6e0b 4c776d             	jmp @ln
   658                          @end:
   659  6e0e a522c52ed004a520...	+CMP32 a3,a0
   660  6e18 d0e0               	bne @np2
   661                          	; all good: in it goes
   662  6e1a d416d414           	+PUSH32 d5
   663  6e1e 205b6e             	jsr pk_pkl
   664  6e21 a90040             	lda #D_SIZE
   665  6e24 a22400             	ldx #a1
   666  6e27 20b167             	jsr pk_lea
   667  6e2a a50c8500a50e8502   	+MOV32 d3,d0
   668  6e32 208258             	jsr movebytes
   669  6e35 20ab67             	jsr pk_first			; the headers little endian
   670  6e38 a5208524a5228526   	+MOV32 a0,a1
   671  6e40 18                 	clc
   672  6e41 20f06a             	jsr pk_conv
   673  6e44 a01000a5209738c8...	+STD32 a0,D_PRGEND		; (the zero word)
   674  6e51 20216a             	jsr pk_clr
   675  6e54 688514688516       	+POP32 d5
   676  6e5a 60                 	rts
   677                          
   678                          ; A0 = the pack's lines (A2 + PK_HDR)
   679                          pk_pkl:
   680  6e5b a5288520a52a8522   	+MOV32 a2,a0
   681  6e63 18a5206914008520...	+ADDI32 PK_HDR,a0
   682  6e72 60                 	rts
   683                          
   684                          ; ---------------------------------------------------------------- big ellipses
   685                          
   686                          ; FACC (or FARG) = ((the long at X) op (the long at Y)) / 2, op: carry clear +, set -;
   687                          ; then stored at D_xxx(A6), A = xxx
   688                          pk_eh:
   689  6e73 48                 	pha
   690  6e74 08                 	php
   691  6e75 5a                 	phy
   692  6e76 209a6e             	jsr pk_ldx
   693  6e79 208571             	jsr bf_ldi
   694  6e7c fa                 	plx
   695  6e7d 209a6e             	jsr pk_ldx
   696  6e80 208a71             	jsr bf_argi
   697  6e83 a20400             	ldx #FP_ADD-FP_INIT
   698  6e86 28                 	plp
   699  6e87 9001               	bcc @a
   700  6e89 e8                 	inx				; FP_SUB
   701                          @a:
   702  6e8a 20da71             	jsr pk_fx
   703  6e8d 20ce71             	jsr bf_half
   704  6e90 68                 	pla
   705  6e91 a22c00             	ldx #a3
   706  6e94 20b167             	jsr pk_lea
   707  6e97 4cb671             	jmp bf_st
   708                          
   709                          ; D1 = the pseudo register at X
   710                          pk_ldx:
   711  6e9a b500               	lda 0,x
   712  6e9c 8504               	sta d1
   713  6e9e b502               	lda 2,x
   714  6ea0 8506               	sta d1+2
   715  6ea2 60                 	rts
   716                          
   717                          ; A1-A4 = the four D_E.. addresses from pk_etab+Y (Y = 0 rows, 8 columns)
   718                          pk_ld4:
   719  6ea3 a22400             	ldx #a1
   720                          @l:
   721  6ea6 b9b86e             	lda pk_etab,y
   722  6ea9 20b167             	jsr pk_lea
   723  6eac c8                 	iny
   724  6ead c8                 	iny
   725  6eae e8                 	inx
   726  6eaf e8                 	inx
   727  6eb0 e8                 	inx
   728  6eb1 e8                 	inx
   729  6eb2 e03400             	cpx #a1+16
   730  6eb5 d0ef               	bne @l
   731  6eb7 60                 	rts
   732                          pk_etab:
   733  6eb8 a007b8079407ac07   	!word D_ECY, D_EB, D_ECX, D_EA	; rows
   734  6ec0 9407ac07a007b807   	!word D_ECX, D_EA, D_ECY, D_EB	; columns
   735                          
   736                          ; is the loop over: the pseudo register at X (not negative) >= A (the screen size), or
   737                          ; greater than D0 (signed)? carry set if so
   738                          pk_lim:
   739  6ec8 8540               	sta t0
   740  6eca b502               	lda 2,x
   741  6ecc d016               	bne @y
   742  6ece b500               	lda 0,x
   743  6ed0 c540               	cmp t0
   744  6ed2 b010               	bcs @y
   745  6ed4 38                 	sec
   746  6ed5 a500               	lda d0
   747  6ed7 f500               	sbc 0,x
   748  6ed9 a502               	lda d0+2
   749  6edb f502               	sbc 2,x
   750  6edd 5003               	bvc @v
   751  6edf 490080             	eor #$8000
   752                          @v:
   753  6ee2 0a                 	asl				; carry = the sign of D0 - it
   754  6ee3 60                 	rts
   755                          @y:
   756  6ee4 38                 	sec
   757  6ee5 60                 	rts
   758                          
   759                          ; an ellipse in the rectangle D2-D5 (in order) more than 512 pixels across: worked out a
   760                          ; row (and, for the outline, a column) at a time on the screen, with floats. D6 = fill
   761                          ; (stack, after the pushes: D2 at 1,s, D3 5, D4 9, D5 13, D6 17, D7 21)
   762                          bigellipse:
   763  6ee6 a50ac512d004a508...	+CMP32 d4,d2
   764  6ef0 d003               	bne @w
   765  6ef2 4c1e45             	jmp dline			; no width: a line (D4 = D2 already)
   766                          @w:
   767  6ef5 a50ec516d004a50c...	+CMP32 d5,d3
   768  6eff d003               	bne @h
   769  6f01 4c7244             	jmp hline			; no height
   770                          @h:
   771  6f04 d41ed41c           	+PUSH32 d7
   772  6f08 d41ad418           	+PUSH32 d6
   773  6f0c d416d414           	+PUSH32 d5
   774  6f10 d412d410           	+PUSH32 d4
   775  6f14 d40ed40c           	+PUSH32 d3
   776  6f18 d40ad408           	+PUSH32 d2
   777                          	; the middle and the half sizes
   778  6f1c a20800             	ldx #d2
   779  6f1f a01000             	ldy #d4
   780  6f22 a99407             	lda #D_ECX
   781  6f25 18                 	clc
   782  6f26 20736e             	jsr pk_eh
   783  6f29 a21000             	ldx #d4
   784  6f2c a00800             	ldy #d2
   785  6f2f a9ac07             	lda #D_EA
   786  6f32 38                 	sec
   787  6f33 20736e             	jsr pk_eh
   788  6f36 a20c00             	ldx #d3
   789  6f39 a01400             	ldy #d5
   790  6f3c a9a007             	lda #D_ECY
   791  6f3f 18                 	clc
   792  6f40 20736e             	jsr pk_eh
   793  6f43 a21400             	ldx #d5
   794  6f46 a00c00             	ldy #d3
   795  6f49 a9b807             	lda #D_EB
   796  6f4c 38                 	sec
   797  6f4d 20736e             	jsr pk_eh
   798                          	; the rows on the screen: x = middle +- a * sqrt(1 - ((y - middle) / b)^2)
   799  6f50 a305               	lda 5,s
   800  6f52 850c               	sta d3
   801  6f54 a307               	lda 7,s
   802  6f56 850e               	sta d3+2
   803  6f58 1004               	bpl @rl
   804  6f5a 640c640e           	+CLR32 d3
   805                          @rl:
   806  6f5e a30d               	lda 13,s
   807  6f60 8500               	sta d0
   808  6f62 a30f               	lda 15,s
   809  6f64 8502               	sta d0+2
   810  6f66 a0e601b738         	+LDD D_GH
   811  6f6b a20c00             	ldx #d3
   812  6f6e 20c86e             	jsr pk_lim
   813  6f71 b044               	bcs @rd
   814  6f73 a50c8504a50e8506   	+MOV32 d3,d1
   815  6f7b a00000             	ldy #0
   816  6f7e 20a36e             	jsr pk_ld4
   817  6f81 205070             	jsr bf_span			; -> D2, D4 (or N set: no span)
   818  6f84 3029               	bmi @rn
   819  6f86 a315               	lda 21,s			; the color
   820  6f88 851c               	sta d7
   821  6f8a a317               	lda 23,s
   822  6f8c 851e               	sta d7+2
   823  6f8e a311               	lda 17,s			; fill?
   824  6f90 0313               	ora 19,s
   825  6f92 d018               	bne @rf
   826  6f94 20dd43             	jsr pset
   827  6f97 a508               	lda d2				; exg d2,d4
   828  6f99 a610               	ldx d4
   829  6f9b 8510               	sta d4
   830  6f9d 8608               	stx d2
   831  6f9f a50a               	lda d2+2
   832  6fa1 a612               	ldx d4+2
   833  6fa3 8512               	sta d4+2
   834  6fa5 860a               	stx d2+2
   835  6fa7 20dd43             	jsr pset
   836  6faa 8003               	bra @rn
   837                          @rf:
   838  6fac 207244             	jsr hline
   839                          @rn:
   840  6faf e60cd002e60e       	+INC32 d3
   841  6fb5 80a7               	bra @rl
   842                          @rd:
   843  6fb7 a311               	lda 17,s
   844  6fb9 0313               	ora 19,s
   845  6fbb d06e               	bne @done
   846                          	; the outline needs the columns too (where it's steep, rows leave gaps)
   847  6fbd a301               	lda 1,s
   848  6fbf 8508               	sta d2
   849  6fc1 a303               	lda 3,s
   850  6fc3 850a               	sta d2+2
   851  6fc5 1004               	bpl @cl
   852  6fc7 6408640a           	+CLR32 d2
   853                          @cl:
   854  6fcb a309               	lda 9,s
   855  6fcd 8500               	sta d0
   856  6fcf a30b               	lda 11,s
   857  6fd1 8502               	sta d0+2
   858  6fd3 a0e401b738         	+LDD D_GW
   859  6fd8 a20800             	ldx #d2
   860  6fdb 20c86e             	jsr pk_lim
   861  6fde b04b               	bcs @done
   862  6fe0 a5088504a50a8506   	+MOV32 d2,d1
   863  6fe8 d40ad408           	+PUSH32 d2
   864  6fec a00800             	ldy #8
   865  6fef 20a36e             	jsr pk_ld4
   866  6ff2 205070             	jsr bf_span			; -> D2, D4: the top and bottom
   867  6ff5 3026               	bmi @cn
   868  6ff7 a508850ca50a850e   	+MOV32 d2,d3
   869  6fff a301               	lda 1,s
   870  7001 8508               	sta d2
   871  7003 a303               	lda 3,s
   872  7005 850a               	sta d2+2
   873  7007 a319               	lda 25,s
   874  7009 851c               	sta d7
   875  700b a31b               	lda 27,s
   876  700d 851e               	sta d7+2
   877  700f 20dd43             	jsr pset
   878  7012 a510850ca512850e   	+MOV32 d4,d3
   879  701a 20dd43             	jsr pset
   880                          @cn:
   881  701d 68850868850a       	+POP32 d2
   882  7023 e608d002e60a       	+INC32 d2
   883  7029 80a0               	bra @cl
   884                          @done:
   885  702b 68850868850a       	+POP32 d2
   886  7031 68850c68850e       	+POP32 d3
   887  7037 688510688512       	+POP32 d4
   888  703d 688514688516       	+POP32 d5
   889  7043 68851868851a       	+POP32 d6
   890  7049 68851c68851e       	+POP32 d7
   891  704f 60                 	rts
   892                          
   893                          ; for row (or column) D1 of an ellipse with middle (A1) and half size (A2) that way,
   894                          ; and middle (A3) and half size (A4) the other way: the two ends of the span across it
   895                          ; -> D2, D4 (clamped to -1..32767). N set (D0 = -1) if it doesn't reach that row. keeps
   896                          ; D3, D5-D7, A1-A4
   897                          bf_span:
   898  7050 d42ed42c           	+PUSH32 a3			; the other middle
   899  7054 208571             	jsr bf_ldi			; ((D1 - middle) / half) ^ 2
   900  7057 a5248520a5268522   	+MOV32 a1,a0
   901  705f 209e71             	jsr bf_arg
   902  7062 a20500             	ldx #FP_SUB-FP_INIT
   903  7065 20da71             	jsr pk_fx
   904  7068 a5288520a52a8522   	+MOV32 a2,a0
   905  7070 209e71             	jsr bf_arg
   906  7073 a20300             	ldx #FP_DIV-FP_INIT
   907  7076 20da71             	jsr pk_fx
   908  7079 a9e0fc8520a91b00...	+LDI32 FPACC,a0
   909  7083 209e71             	jsr bf_arg
   910  7086 a20200             	ldx #FP_MUL-FP_INIT
   911  7089 20da71             	jsr pk_fx
   912  708c 206671             	jsr pk_stet
   913  708f a92100             	lda #X+1			; 1 - that
   914  7092 a20000             	ldx #0
   915  7095 20dd71             	jsr pk_fv
   916  7098 207171             	jsr pk_aret
   917  709b a20500             	ldx #FP_SUB-FP_INIT
   918  709e 20da71             	jsr pk_fx
   919  70a1 a21300             	ldx #FP_CLASS-FP_INIT
   920  70a4 20da71             	jsr pk_fx
   921  70a7 e220               	+A8
   922  70a9 afbffc1b           	lda FPCOND
   923  70ad c220               	+A16
   924  70af 290200             	and #2
   925  70b2 d047               	bne @none			; negative: the ellipse doesn't reach this far
   926  70b4 a92100             	lda #X+1			; sqrt * the other half: how far either side
   927  70b7 a21200             	ldx #FP_FUNC-FP_INIT
   928  70ba 20dd71             	jsr pk_fv
   929  70bd a5308520a5328522   	+MOV32 a4,a0
   930  70c5 209e71             	jsr bf_arg
   931  70c8 a20200             	ldx #FP_MUL-FP_INIT
   932  70cb 20da71             	jsr pk_fx
   933  70ce 206671             	jsr pk_stet
   934  70d1 a20500             	ldx #FP_SUB-FP_INIT		; other middle - that
   935  70d4 200f71             	jsr pk_end
   936  70d7 a5048508a506850a   	+MOV32 d1,d2
   937  70df a20400             	ldx #FP_ADD-FP_INIT		; other middle + that
   938  70e2 200f71             	jsr pk_end
   939  70e5 a5048510a5068512   	+MOV32 d1,d4
   940  70ed 68852c68852e       	+POP32 a3
   941  70f3 64006402           	+CLR32 d0
   942  70f7 a90000             	lda #0
   943  70fa 60                 	rts
   944                          @none:
   945  70fb 68852c68852e       	+POP32 a3
   946  7101 a9ffff8500a9ffff...	+LDI32 -1,d0
   947  710b a9ffff             	lda #$ffff
   948  710e 60                 	rts
   949                          
   950                          ; (bf_span) FACC = the other middle (pushed by bf_span) op D_ET (X = op) -> D1
   951                          pk_end:
   952  710f da                 	phx
   953  7110 a305               	lda 5,s
   954  7112 8520               	sta a0
   955  7114 a307               	lda 7,s
   956  7116 8522               	sta a0+2
   957  7118 a9e0fc852ca91b00...	+LDI32 FPACC,a3
   958  7122 20c873             	jsr fcopy
   959  7125 207171             	jsr pk_aret
   960  7128 fa                 	plx
   961  7129 20da71             	jsr pk_fx
   962                          	; fall into bf_int
   963                          
   964                          ; FACC rounded -> D1, clamped to -1..32767 (off the screen either way)
   965                          bf_int:
   966  712c a92700             	lda #X+7
   967  712f a21200             	ldx #FP_FUNC-FP_INIT
   968  7132 20dd71             	jsr pk_fv
   969  7135 a21400             	ldx #FP_ISAVEC-FP_INIT
   970  7138 20da71             	jsr pk_fx
   971  713b 206174             	jsr rdfpint
   972  713e a502               	lda d0+2
   973  7140 300e               	bmi @neg
   974  7142 0500               	ora d0
   975  7144 0506               	ora d1+2
   976  7146 d013               	bne @big
   977  7148 a504               	lda d1
   978  714a c90080             	cmp #32768
   979  714d b00c               	bcs @big
   980  714f 60                 	rts
   981                          @neg:
   982  7150 a9ffff8504a9ffff...	+LDI32 -1,d1
   983  715a 60                 	rts
   984                          @big:
   985  715b a9ff7f8504a90000...	+LDI32 32767,d1
   986  7165 60                 	rts
   987                          
   988                          ; D_ET(A6) = FACC; FARG = D_ET(A6)
   989                          pk_stet:
   990  7166 a9c407             	lda #D_ET
   991  7169 a22c00             	ldx #a3
   992  716c 20b167             	jsr pk_lea
   993  716f 8045               	bra bf_st
   994                          pk_aret:
   995  7171 a9c407             	lda #D_ET
   996  7174 a22000             	ldx #a0
   997  7177 20b167             	jsr pk_lea
   998  717a 8022               	bra bf_arg
   999                          
  1000                          ; A = the sign of D1 as a word ($0000 or $ffff)
  1001                          pk_sgn:
  1002  717c a90000             	lda #0
  1003  717f a606               	ldx d1+2
  1004  7181 1001               	bpl @r
  1005  7183 3a                 	dec
  1006                          @r:
  1007  7184 60                 	rts
  1008                          
  1009                          ; D1 (32 bits, signed) -> FACC / FARG (D0 = its sign; keeps D1)
  1010                          bf_ldi:
  1011  7185 a92000             	lda #X
  1012  7188 8003               	bra pk_ild
  1013                          bf_argi:
  1014  718a a96000             	lda #XA
  1015                          pk_ild:
  1016  718d 48                 	pha
  1017  718e 207c71             	jsr pk_sgn
  1018  7191 8500               	sta d0
  1019  7193 8502               	sta d0+2
  1020  7195 204874             	jsr wrfpint
  1021  7198 68                 	pla
  1022  7199 a20700             	ldx #FP_ILOAD-FP_INIT
  1023  719c 803f               	bra pk_fv
  1024                          ; FARG = the float at A0
  1025                          bf_arg:
  1026  719e d42ed42c           	+PUSH32 a3
  1027  71a2 a9f0fc852ca91b00...	+LDI32 FPARG,a3
  1028  71ac 20c873             	jsr fcopy
  1029  71af 68852c68852e       	+POP32 a3
  1030  71b5 60                 	rts
  1031                          ; the float at A3 = FACC
  1032                          bf_st:
  1033  71b6 d422d420           	+PUSH32 a0
  1034  71ba a9e0fc8520a91b00...	+LDI32 FPACC,a0
  1035  71c4 20c873             	jsr fcopy
  1036  71c7 688520688522       	+POP32 a0
  1037  71cd 60                 	rts
  1038                          ; FACC = FACC / 2
  1039                          bf_half:
  1040  71ce a96200             	lda #XA+2
  1041  71d1 a20000             	ldx #0
  1042  71d4 20dd71             	jsr pk_fv
  1043  71d7 a20300             	ldx #FP_DIV-FP_INIT
  1044                          	; fall into pk_fx
  1045                          
  1046                          ; an FP command: A (8 bits) to FP_INIT+X; pk_fx sends X (FACC, 80 bit)
  1047                          pk_fx:
  1048  71da a92000             	lda #X
  1049                          pk_fv:
  1050  71dd e220               	+A8
  1051  71df 9f40fc1b           	sta FP_INIT,x
  1052  71e3 c220               	+A16
  1053  71e5 60                 	rts
  1054                          
  1055                          
  1056                          ; ---------------------------------------------------------------- DRAWTEXT, TEXTWIDTH
  1057                          
  1058                          ; A1 = the glyph in "font" of character A (not in the font: the box)
  1059                          pk_glyph:
  1060  71e6 38                 	sec
  1061  71e7 e92000             	sbc #32
  1062  71ea 9005               	bcc @box
  1063  71ec c95f00             	cmp #95
  1064  71ef 9003               	bcc @g
  1065                          @box:
  1066  71f1 a95f00             	lda #95
  1067                          @g:
  1068  71f4 8524               	sta a1				; * 10
  1069  71f6 0a                 	asl
  1070  71f7 0a                 	asl
  1071  71f8 6524               	adc a1
  1072  71fa 0a                 	asl
  1073  71fb 18                 	clc
  1074  71fc 6900ee             	adc #font & $ffff
  1075  71ff 8524               	sta a1
  1076  7201 a91c00             	lda #(font >> 16) & $ffff
  1077  7204 690000             	adc #0
  1078  7207 8526               	sta a1+2
  1079  7209 60                 	rts
  1080                          
  1081                          ; a whole number (32 bits) to the long at D_xxx(A6), A = xxx
  1082                          pk_crd:
  1083  720a 48                 	pha
  1084  720b 20ce7f             	jsr evalint
  1085  720e 207c71             	jsr pk_sgn
  1086  7211 c500               	cmp d0
  1087  7213 d010               	bne @fc
  1088  7215 c502               	cmp d0+2
  1089  7217 d00c               	bne @fc
  1090  7219 7a                 	ply
  1091  721a a504               	lda d1
  1092  721c 9738               	sta [a6],y
  1093  721e c8                 	iny
  1094  721f c8                 	iny
  1095  7220 a506               	lda d1+2
  1096  7222 9738               	sta [a6],y
  1097  7224 60                 	rts
  1098                          @fc:
  1099  7225 4ce880             	jmp fcerr
  1100                          
  1101                          ; D0 = the next character (peek): A = it, 8 bits
  1102                          pk_peek:
  1103  7228 208d0f             	jsr peek
  1104  722b a500               	lda d0
  1105  722d 29ff00             	and #$00ff
  1106  7230 60                 	rts
  1107                          
  1108                          ; DRAWTEXT(x, y, text$ [, color]): text in BASIC's font (see "font" at the end), the top
  1109                          ; left corner of the first letter at (x, y), in GRCOLOR or the color given. Only the
  1110                          ; letters' pixels are drawn; anything off the screen is left out
  1111                          st_drawtext:
  1112  7231 f40000             	pea 0				; parentheses?
  1113  7234 202872             	jsr pk_peek
  1114  7237 c92800             	cmp #'('
  1115  723a d00b               	bne @a
  1116  723c e634d002e636       	+INC32 a5
  1117  7242 a90100             	lda #1
  1118  7245 8301               	sta 1,s
  1119                          @a:
  1120  7247 a9c001             	lda #D_GARG
  1121  724a 200a72             	jsr pk_crd
  1122  724d a92c008500209e0f   	+EXPECT ','
  1123  7255 a9c401             	lda #D_GARG+4
  1124  7258 200a72             	jsr pk_crd
  1125  725b a92c008500209e0f   	+EXPECT ','
  1126  7263 20bd7f             	jsr evalstr
  1127  7266 a08600             	ldy #D_VA+6			; the text: pointer, then length (on top)
  1128  7269 b738               	lda [a6],y
  1129  726b 48                 	pha
  1130  726c a08400             	ldy #D_VA+4
  1131  726f b738               	lda [a6],y
  1132  7271 48                 	pha
  1133  7272 a08a00             	ldy #D_VA+10
  1134  7275 b738               	lda [a6],y
  1135  7277 48                 	pha
  1136  7278 a08800             	ldy #D_VA+8
  1137  727b b738               	lda [a6],y
  1138  727d 48                 	pha
  1139  727e a90200             	lda #2
  1140  7281 a0e0019738         	+STD D_GCNT
  1141  7286 202872             	jsr pk_peek
  1142  7289 c92c00             	cmp #','
  1143  728c d014               	bne @nc
  1144  728e e634d002e636       	+INC32 a5
  1145  7294 a9c801             	lda #D_GARG+8
  1146  7297 200a72             	jsr pk_crd
  1147  729a a90300             	lda #3
  1148  729d a0e0019738         	+STD D_GCNT
  1149                          @nc:
  1150  72a2 a309               	lda 9,s
  1151  72a4 f008               	beq @np
  1152  72a6 a929008500209e0f   	+EXPECT ')'
  1153                          @np:
  1154  72ae 20a542             	jsr gsetup			; (not a graphics mode: Illegal function call)
  1155  72b1 a90200             	lda #2
  1156  72b4 8500               	sta d0
  1157  72b6 6402               	stz d0+2
  1158  72b8 206843             	jsr gcolor			; -> D7
  1159  72bb 688510688512       	+POP32 d4			; characters
  1160  72c1 68852868852a       	+POP32 a2
  1161  72c7 68                 	pla
  1162  72c8 a0c001b7388514c8...	+LDD32 D_GARG,d5		; x
  1163  72d5 a0c401b7388518c8...	+LDD32 D_GARG+4,d6		; y
  1164                          @ch:
  1165  72e2 a5100512           	+TST32 d4
  1166  72e6 f07f               	beq @r
  1167  72e8 a510d002c612c610   	+DEC32 d4
  1168  72f0 a728               	lda [a2]
  1169  72f2 29ff00             	and #$00ff
  1170  72f5 e628d002e62a       	+INC32 a2
  1171  72fb 20e671             	jsr pk_glyph
  1172  72fe a724               	lda [a1]			; its width
  1173  7300 29ff00             	and #$00ff
  1174  7303 48                 	pha
  1175  7304 e624d002e626       	+INC32 a1
  1176  730a a518850ca51a850e   	+MOV32 d6,d3			; row by row
  1177  7312 a90800             	lda #8
  1178  7315 8530               	sta a4
  1179                          @row:
  1180  7317 a724               	lda [a1]
  1181  7319 29ff00             	and #$00ff
  1182  731c 852c               	sta a3
  1183  731e e624d002e626       	+INC32 a1
  1184  7324 a52c               	lda a3
  1185  7326 f025               	beq @rn				; nothing on this row
  1186  7328 a5148508a516850a   	+MOV32 d5,d2
  1187                          @col:
  1188  7330 a508               	lda d2
  1189  7332 38                 	sec
  1190  7333 e514               	sbc d5
  1191  7335 c301               	cmp 1,s
  1192  7337 b014               	bcs @rn
  1193  7339 062c               	asl a3				; bit 7 is the left pixel
  1194  733b a52c               	lda a3
  1195  733d 890001             	bit #$0100
  1196  7340 f003               	beq @cn
  1197  7342 20dd43             	jsr pset
  1198                          @cn:
  1199  7345 e608d002e60a       	+INC32 d2
  1200  734b 80e3               	bra @col
  1201                          @rn:
  1202  734d e60cd002e60e       	+INC32 d3
  1203  7353 c630               	dec a4
  1204  7355 10c0               	bpl @row
  1205  7357 68                 	pla
  1206  7358 38                 	sec				; on to the next letter, a pixel further
  1207  7359 6514               	adc d5
  1208  735b 8514               	sta d5
  1209  735d a516               	lda d5+2
  1210  735f 690000             	adc #0
  1211  7362 8516               	sta d5+2
  1212  7364 4ce272             	jmp @ch
  1213                          @r:
  1214  7367 60                 	rts
  1215                          
  1216                          ; TEXTWIDTH(text$): how many pixels wide DRAWTEXT draws it (the letters and the 1 pixel
  1217                          ; gaps between them; 0 for "")
  1218                          fn_textwidth:
  1219  7368 205180             	jsr pstrarg
  1220  736b a08400b7388528c8...	+LDD32 D_VA+4,a2
  1221  7378 a08800b7388510c8...	+LDD32 D_VA+8,d4
  1222  7385 64046406           	+CLR32 d1			; the width
  1223  7389 a5100512           	+TST32 d4
  1224  738d f032               	beq @r
  1225                          @l:
  1226  738f a728               	lda [a2]
  1227  7391 29ff00             	and #$00ff
  1228  7394 e628d002e62a       	+INC32 a2
  1229  739a 20e671             	jsr pk_glyph
  1230  739d a724               	lda [a1]
  1231  739f 29ff00             	and #$00ff
  1232  73a2 38                 	sec				; and the gap after it
  1233  73a3 6504               	adc d1
  1234  73a5 8504               	sta d1
  1235  73a7 9002               	bcc @n
  1236  73a9 e606               	inc d1+2
  1237                          @n:
  1238  73ab a510d002c612c610   	+DEC32 d4
  1239  73b3 a5100512           	+TST32 d4
  1240  73b7 d0d6               	bne @l
  1241  73b9 a504d002c606c604   	+DEC32 d1			; (no gap after the last one)
  1242                          @r:
  1243  73c1 64006402           	+CLR32 d0
  1244  73c5 4c6580             	jmp setint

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
    29  73c8 a00800             	ldy #8
    30  73cb b720               -	lda [a0],y
    31  73cd 972c               	sta [a3],y
    32  73cf 88                 	dey
    33  73d0 88                 	dey
    34  73d1 10f8               	bpl -
    35  73d3 60                 	rts
    36                          
    37                          ; FPACC = the 10 bytes at D_VA+4 / at A0+4; and back. They keep the pseudo registers
    38                          nm_vain:
    39  73d4 200874             	jsr nm_pva
    40                          nm_fin:
    41  73d7 a00000             	ldy #0
    42  73da bb                 -	tyx
    43  73db b780               	lda [nm_p],y
    44  73dd 9fe0fc1b           	sta FPACC,x
    45  73e1 c8                 	iny
    46  73e2 c8                 	iny
    47  73e3 c00a00             	cpy #10
    48  73e6 d0f2               	bne -
    49  73e8 60                 	rts
    50                          nm_a0in:
    51  73e9 201874             	jsr nm_pa0
    52  73ec 80e9               	bra nm_fin
    53                          nm_vaout:
    54  73ee 200874             	jsr nm_pva
    55  73f1 8003               	bra nm_fout
    56                          nm_a0out:
    57  73f3 201874             	jsr nm_pa0
    58                          nm_fout:
    59  73f6 a00000             	ldy #0
    60  73f9 bb                 -	tyx
    61  73fa bfe0fc1b           	lda FPACC,x
    62  73fe 9780               	sta [nm_p],y
    63  7400 c8                 	iny
    64  7401 c8                 	iny
    65  7402 c00a00             	cpy #10
    66  7405 d0f2               	bne -
    67  7407 60                 	rts
    68                          nm_pva:
    69  7408 18a5386984008580...	+LEAD D_VA+4,nm_p
    70  7417 60                 	rts
    71                          nm_pa0:
    72  7418 18                 	clc
    73  7419 a520               	lda a0
    74  741b 690400             	adc #4
    75  741e 8580               	sta nm_p
    76  7420 a522               	lda a0+2
    77  7422 690000             	adc #0
    78  7425 8582               	sta nm_p+2
    79  7427 60                 	rts
    80                          
    81                          ; FP_CLASS on FACC -> A = FPCOND
    82                          nm_class:
    83  7428 e220               	+A8
    84  742a a920               	lda #X
    85  742c 8f53fc1b           	sta FP_CLASS
    86  7430 afbffc1b           	lda FPCOND
    87  7434 c220               	+A16
    88  7436 29ff00             	and #$00ff
    89  7439 60                 	rts
    90                          
    91                          ; FACC after an operation: infinite -> Overflow, not a number -> Illegal function call
    92                          fcheck:
    93  743a 202874             	jsr nm_class
    94  743d 892000             	bit #$20
    95  7440 d038               	bne nm_ov
    96  7442 891000             	bit #$10
    97  7445 d039               	bne nm_fc
    98  7447 60                 	rts
    99                          
   100                          ; D0:D1 to FPINT (little endian). keeps all registers
   101                          wrfpint:
   102  7448 a504               	lda d1
   103  744a 8fd8fc1b           	sta FPINT
   104  744e a506               	lda d1+2
   105  7450 8fdafc1b           	sta FPINT+2
   106  7454 a500               	lda d0
   107  7456 8fdcfc1b           	sta FPINT+4
   108  745a a502               	lda d0+2
   109  745c 8fdefc1b           	sta FPINT+6
   110  7460 60                 	rts
   111                          
   112                          ; FPINT -> D0:D1
   113                          rdfpint:
   114  7461 afd8fc1b           	lda FPINT
   115  7465 8504               	sta d1
   116  7467 afdafc1b           	lda FPINT+2
   117  746b 8506               	sta d1+2
   118  746d afdcfc1b           	lda FPINT+4
   119  7471 8500               	sta d0
   120  7473 afdefc1b           	lda FPINT+6
   121  7477 8502               	sta d0+2
   122  7479 60                 	rts
   123                          
   124                          nm_ov:
   125  747a a904004c931c       	+ERROR E_OV
   126                          nm_fc:
   127  7480 a906004c931c       	+ERROR E_FC
   128                          nm_tm:
   129  7486 a903004c931c       	+ERROR E_TM
   130                          nm_om:
   131  748c a901004c931c       	+ERROR E_OM
   132                          nm_ls:
   133  7492 a90c004c931c       	+ERROR E_LS
   134                          
   135                          ; the value at A0 to an integer (floats are rounded), in place -> D0:D1. keeps A0-A2
   136                          toint:
   137  7498 a720               	lda [a0]
   138  749a c90100             	cmp #T_INT
   139  749d d014               	bne @f
   140  749f a00400             	ldy #4				; D0:D1 = the 8 bytes at A0+4 (high long first)
   141  74a2 a20000             	ldx #0
   142  74a5 b720               -	lda [a0],y
   143  74a7 9500               	sta d0,x
   144  74a9 c8                 	iny
   145  74aa c8                 	iny
   146  74ab e8                 	inx
   147  74ac e8                 	inx
   148  74ad e00800             	cpx #8
   149  74b0 d0f3               	bne -
   150  74b2 60                 	rts
   151                          @f:
   152  74b3 c90200             	cmp #T_FLT
   153  74b6 d0ce               	bne nm_tm
   154  74b8 20e973             	jsr nm_a0in
   155  74bb e220               	+A8
   156  74bd a927               	lda #X+7			; round
   157  74bf 8f52fc1b           	sta FP_FUNC
   158  74c3 a920               	lda #X
   159  74c5 8f54fc1b           	sta FP_ISAVEC
   160  74c9 afbffc1b           	lda FPCOND
   161  74cd c220               	+A16
   162  74cf 292000             	and #$20
   163  74d2 d0a6               	bne nm_ov
   164  74d4 206174             	jsr rdfpint
   165  74d7 a90100             	lda #T_INT
   166  74da 8720               	sta [a0]
   167  74dc a00400             	ldy #4
   168  74df a20000             	ldx #0
   169  74e2 b500               -	lda d0,x
   170  74e4 9720               	sta [a0],y
   171  74e6 c8                 	iny
   172  74e7 c8                 	iny
   173  74e8 e8                 	inx
   174  74e9 e8                 	inx
   175  74ea e00800             	cpx #8
   176  74ed d0f3               	bne -
   177  74ef 60                 	rts
   178                          
   179                          ; the value at A0 to a float, in place. keeps A0-A2 (and all the others)
   180                          toflt:
   181  74f0 a720               	lda [a0]
   182  74f2 c90200             	cmp #T_FLT
   183  74f5 f03b               	beq @r
   184  74f7 c90100             	cmp #T_INT
   185  74fa d08a               	bne nm_tm
   186  74fc a00800             	ldy #8				; FPINT = the low long, then the high long
   187  74ff b720               	lda [a0],y
   188  7501 8fd8fc1b           	sta FPINT
   189  7505 a00a00             	ldy #10
   190  7508 b720               	lda [a0],y
   191  750a 8fdafc1b           	sta FPINT+2
   192  750e a00400             	ldy #4
   193  7511 b720               	lda [a0],y
   194  7513 8fdcfc1b           	sta FPINT+4
   195  7517 a00600             	ldy #6
   196  751a b720               	lda [a0],y
   197  751c 8fdefc1b           	sta FPINT+6
   198  7520 e220               	+A8
   199  7522 a920               	lda #X
   200  7524 8f47fc1b           	sta FP_ILOAD
   201  7528 c220               	+A16
   202  752a a90200             	lda #T_FLT
   203  752d 8720               	sta [a0]
   204  752f 20f373             	jsr nm_a0out
   205                          @r:
   206  7532 60                 	rts
   207                          
   208                          ; compare D0:D1 with D2:D3 (signed) -> D4 = 1 equal, 2 less, 4 greater
   209                          cmp64:
   210  7533 a50a               	lda d2+2
   211  7535 490080             	eor #$8000
   212  7538 8598               	sta nm_s
   213  753a a502               	lda d0+2
   214  753c 490080             	eor #$8000
   215  753f c598               	cmp nm_s
   216  7541 d012               	bne @ne
   217  7543 a500               	lda d0
   218  7545 c508               	cmp d2
   219  7547 d00c               	bne @ne
   220  7549 a506               	lda d1+2
   221  754b c50e               	cmp d3+2
   222  754d d006               	bne @ne
   223  754f a504               	lda d1
   224  7551 c50c               	cmp d3
   225  7553 f00c               	beq nm_eq
   226                          @ne:
   227  7555 9005               	bcc nm_lt
   228                          nm_gt:
   229  7557 a90400             	lda #4
   230  755a 8008               	bra nm_d4
   231                          nm_lt:
   232  755c a90200             	lda #2
   233  755f 8003               	bra nm_d4
   234                          nm_eq:
   235  7561 a90100             	lda #1
   236                          nm_d4:
   237  7564 8510               	sta d4
   238  7566 6412               	stz d4+2
   239  7568 60                 	rts
   240                          
   241                          ; compare the strings VB and VA -> D4 = 1 equal, 2 less, 4 greater
   242                          strcmp:
   243  7569 a09400b7388520c8...	+LDD32 D_VB+4,a0
   244  7576 a09800b7388500c8...	+LDD32 D_VB+8,d0
   245  7583 a08400b7388524c8...	+LDD32 D_VA+4,a1
   246  7590 a08800b7388504c8...	+LDD32 D_VA+8,d1
   247  759d a502c506d004a500...	+CMP32 d1,d0			; the shorter length (strings are at most 65535 long)
   248  75a7 a600               	ldx d0
   249  75a9 9002               	bcc @m
   250  75ab a604               	ldx d1
   251                          @m:
   252  75ad a00000             	ldy #0
   253  75b0 e00000             	cpx #0
   254  75b3 f010               	beq @len
   255                          @l:
   256  75b5 e220               	+A8
   257  75b7 b720               	lda [a0],y
   258  75b9 d724               	cmp [a1],y
   259  75bb c220               	+A16
   260  75bd 909d               	bcc nm_lt
   261  75bf d096               	bne nm_gt
   262  75c1 c8                 	iny
   263  75c2 ca                 	dex
   264  75c3 d0f0               	bne @l
   265                          @len:
   266  75c5 a502c506d004a500...	+CMP32 d1,d0
   267  75cf 908b               	bcc nm_lt
   268  75d1 d084               	bne nm_gt
   269  75d3 808c               	bra nm_eq
   270                          
   271                          ; D0 = D0 * D1, the low 32 bits. keeps D1-D7
   272                          mul32lo:
   273  75d5 20f575             	jsr nm_mu
   274  75d8 a5688500a56a8502   	+MOV32 rt_r,d0
   275  75e0 60                 	rts
   276                          
   277                          ; D0:D1 = D0 * D1 (unsigned 32 x 32 -> 64). keeps D2-D7
   278                          umul32:
   279  75e1 20f575             	jsr nm_mu
   280  75e4 a5688504a56a8506   	+MOV32 rt_r,d1
   281  75ec a56c8500a56e8502   	+MOV32 rt_r+4,d0
   282  75f4 60                 	rts
   283                          
   284                          nm_mu:
   285  75f5 a5008560a5028562   	+MOV32 d0,rt_x
   286  75fd a5048564a5068566   	+MOV32 d1,rt_y
   287  7605 4cf600             	jmp rt_mulu32
   288                          
   289                          ; D0:D1 = D0:D1 * D2:D3 (the low 64 bits). keeps D2-D7
   290                          mul64:
   291  7608 a5048560a5068562   	+MOV32 d1,rt_x			; alo*blo, 64 bits
   292  7610 a50c8564a50e8566   	+MOV32 d3,rt_y
   293  7618 20f600             	jsr rt_mulu32
   294  761b a20600             	ldx #6
   295  761e b568               -	lda rt_r,x
   296  7620 9588               	sta nm_w,x
   297  7622 ca                 	dex
   298  7623 ca                 	dex
   299  7624 10f8               	bpl -
   300  7626 a5008560a5028562   	+MOV32 d0,rt_x			; + ahi*blo << 32
   301  762e a50c8564a50e8566   	+MOV32 d3,rt_y
   302  7636 205d76             	jsr nm_mad
   303  7639 a5048560a5068562   	+MOV32 d1,rt_x			; + alo*bhi << 32
   304  7641 a5088564a50a8566   	+MOV32 d2,rt_y
   305  7649 205d76             	jsr nm_mad
   306  764c a5888504a58a8506   	+MOV32 nm_w,d1
   307  7654 a58c8500a58e8502   	+MOV32 nm_w+4,d0
   308  765c 60                 	rts
   309                          
   310                          nm_mad:
   311  765d 20f600             	jsr rt_mulu32
   312  7660 18                 	clc
   313  7661 a58c               	lda nm_w+4
   314  7663 6568               	adc rt_r
   315  7665 858c               	sta nm_w+4
   316  7667 a58e               	lda nm_w+6
   317  7669 656a               	adc rt_r+2
   318  766b 858e               	sta nm_w+6
   319  766d 60                 	rts
   320                          
   321                          ; the 64 bit number at direct page X (high long), X+4 (low long) = -itself
   322                          nm_neg64:
   323  766e 38                 	sec
   324  766f a90000             	lda #0
   325  7672 f504               	sbc 4,x
   326  7674 9504               	sta 4,x
   327  7676 a90000             	lda #0
   328  7679 f506               	sbc 6,x
   329  767b 9506               	sta 6,x
   330  767d a90000             	lda #0
   331  7680 f500               	sbc 0,x
   332  7682 9500               	sta 0,x
   333  7684 a90000             	lda #0
   334  7687 f502               	sbc 2,x
   335  7689 9502               	sta 2,x
   336  768b 60                 	rts
   337                          
   338                          ; D0:D1 / D2:D3 (signed, rounding toward zero) -> D0:D1 quotient, D2:D3 remainder (with
   339                          ; the sign of the dividend). keeps D4-D7
   340                          divs64:
   341  768c a508               	lda d2
   342  768e 050a               	ora d2+2
   343  7690 050c               	ora d3
   344  7692 050e               	ora d3+2
   345  7694 d006               	bne @go
   346  7696 a905004c931c       	+ERROR E_DZ
   347                          @go:
   348  769c 6498               	stz nm_s
   349  769e a502               	lda d0+2
   350  76a0 100b               	bpl @p1
   351  76a2 a20000             	ldx #d0
   352  76a5 206e76             	jsr nm_neg64
   353  76a8 a90300             	lda #3
   354  76ab 8598               	sta nm_s
   355                          @p1:
   356  76ad a50a               	lda d2+2
   357  76af 100d               	bpl @p2
   358  76b1 a20800             	ldx #d2
   359  76b4 206e76             	jsr nm_neg64
   360  76b7 a598               	lda nm_s
   361  76b9 490100             	eor #1
   362  76bc 8598               	sta nm_s
   363                          @p2:
   364  76be 6488               	stz nm_w			; the remainder (little endian)
   365  76c0 648a               	stz nm_w+2
   366  76c2 648c               	stz nm_w+4
   367  76c4 648e               	stz nm_w+6
   368  76c6 a24000             	ldx #64
   369                          @l:
   370  76c9 0604               	asl d1
   371  76cb 2606               	rol d1+2
   372  76cd 2600               	rol d0
   373  76cf 2602               	rol d0+2
   374  76d1 2688               	rol nm_w
   375  76d3 268a               	rol nm_w+2
   376  76d5 268c               	rol nm_w+4
   377  76d7 268e               	rol nm_w+6
   378  76d9 a58e               	lda nm_w+6
   379  76db c50a               	cmp d2+2
   380  76dd d010               	bne @c
   381  76df a58c               	lda nm_w+4
   382  76e1 c508               	cmp d2
   383  76e3 d00a               	bne @c
   384  76e5 a58a               	lda nm_w+2
   385  76e7 c50e               	cmp d3+2
   386  76e9 d004               	bne @c
   387  76eb a588               	lda nm_w
   388  76ed c50c               	cmp d3
   389                          @c:
   390  76ef 901b               	bcc @nx
   391  76f1 38                 	sec
   392  76f2 a588               	lda nm_w
   393  76f4 e50c               	sbc d3
   394  76f6 8588               	sta nm_w
   395  76f8 a58a               	lda nm_w+2
   396  76fa e50e               	sbc d3+2
   397  76fc 858a               	sta nm_w+2
   398  76fe a58c               	lda nm_w+4
   399  7700 e508               	sbc d2
   400  7702 858c               	sta nm_w+4
   401  7704 a58e               	lda nm_w+6
   402  7706 e50a               	sbc d2+2
   403  7708 858e               	sta nm_w+6
   404  770a e604               	inc d1				; a quotient bit (bit 0 is clear after the shift)
   405                          @nx:
   406  770c ca                 	dex
   407  770d d0ba               	bne @l
   408  770f a588850ca58a850e   	+MOV32 nm_w,d3
   409  7717 a58c8508a58e850a   	+MOV32 nm_w+4,d2
   410  771f 4698               	lsr nm_s
   411  7721 9006               	bcc @q
   412  7723 a20000             	ldx #d0
   413  7726 206e76             	jsr nm_neg64
   414                          @q:
   415  7729 4698               	lsr nm_s
   416  772b 9006               	bcc @r
   417  772d a20800             	ldx #d2
   418  7730 206e76             	jsr nm_neg64
   419                          @r:
   420  7733 60                 	rts
   421                          
   422                          ; D0:D1 as signed decimal text -> A0 (zero terminated, in D_NUMBUF). keeps D0-D7/A1-A6
   423                          itoa:
   424  7734 a5008588a502858a   	+MOV32 d0,nm_w			; nm_w = |D0:D1| (high long first)
   425  773c a504858ca506858e   	+MOV32 d1,nm_w+4
   426  7744 6498               	stz nm_s
   427  7746 a502               	lda d0+2
   428  7748 1008               	bpl @p
   429  774a e698               	inc nm_s
   430  774c a28800             	ldx #nm_w
   431  774f 206e76             	jsr nm_neg64
   432                          @p:
   433  7752 a02801             	ldy #D_NUMBUF+40
   434  7755 a90000             	lda #0
   435                          @l:
   436  7758 e220               	+A8
   437  775a 9738               	sta [a6],y
   438  775c c220               	+A16
   439  775e a90000             	lda #0				; nm_w = nm_w / 10, A = the remainder
   440  7761 a24000             	ldx #64
   441                          @d:
   442  7764 068c               	asl nm_w+4
   443  7766 268e               	rol nm_w+6
   444  7768 2688               	rol nm_w
   445  776a 268a               	rol nm_w+2
   446  776c 2a                 	rol
   447  776d c90a00             	cmp #10
   448  7770 9005               	bcc @n
   449  7772 e90a00             	sbc #10
   450  7775 e68c               	inc nm_w+4
   451                          @n:
   452  7777 ca                 	dex
   453  7778 d0ea               	bne @d
   454  777a 093000             	ora #'0'
   455  777d 88                 	dey
   456  777e a688               	ldx nm_w
   457  7780 d0d6               	bne @l
   458  7782 a68a               	ldx nm_w+2
   459  7784 d0d2               	bne @l
   460  7786 a68c               	ldx nm_w+4
   461  7788 d0ce               	bne @l
   462  778a a68e               	ldx nm_w+6
   463  778c d0ca               	bne @l
   464  778e e220               	+A8
   465  7790 9738               	sta [a6],y
   466  7792 c220               	+A16
   467  7794 a598               	lda nm_s
   468  7796 f00a               	beq nm_a0y
   469  7798 88                 	dey
   470  7799 a92d00             	lda #'-'
   471  779c e220               	+A8
   472  779e 9738               	sta [a6],y
   473  77a0 c220               	+A16
   474                          ; A0 = A6 + Y
   475                          nm_a0y:
   476  77a2 98                 	tya
   477  77a3 18                 	clc
   478  77a4 6538               	adc a6
   479  77a6 8520               	sta a0
   480  77a8 a53a               	lda a6+2
   481  77aa 690000             	adc #0
   482  77ad 8522               	sta a0+2
   483  77af 60                 	rts
   484                          
   485                          ; VA (a number) as text -> A0 (zero terminated), no spaces added
   486                          numtext:
   487  77b0 a08000b738         	+LDD D_VA
   488  77b5 c90100             	cmp #T_INT
   489  77b8 d01d               	bne @f
   490  77ba a08400b7388500c8...	+LDD32 D_VA+4,d0
   491  77c7 a08800b7388504c8...	+LDD32 D_VA+8,d1
   492  77d4 4c3477             	jmp itoa
   493                          @f:
   494  77d7 20d473             	jsr nm_vain
   495  77da e220               	+A8
   496  77dc a932               	lda #X+18			; 18 significant digits
   497  77de 8f51fc1b           	sta FP_TOA
   498  77e2 a20000             	ldx #0
   499  77e5 a00001             	ldy #D_NUMBUF
   500  77e8 bfc0fc1b           -	lda FPASCII,x
   501  77ec 9738               	sta [a6],y
   502  77ee f00b               	beq @z
   503  77f0 e8                 	inx
   504  77f1 c8                 	iny
   505  77f2 e02000             	cpx #32
   506  77f5 d0f1               	bne -
   507  77f7 a900               	lda #0
   508  77f9 9738               	sta [a6],y
   509                          @z:
   510  77fb c220               	+A16
   511  77fd a00001             	ldy #D_NUMBUF
   512  7800 20a277             	jsr nm_a0y
   513  7803 a720               	lda [a0]			; -0 is 0
   514  7805 c92d30             	cmp #'-'+'0'*256
   515  7808 d010               	bne @r
   516  780a a00200             	ldy #2
   517  780d b720               	lda [a0],y
   518  780f 29ff00             	and #$00ff
   519  7812 d006               	bne @r
   520  7814 e620d002e622       	+INC32 a0
   521                          @r:
   522  781a 60                 	rts
   523                          
   524                          ; is the character in A (low byte) a hex digit? -> carry clear and A = its value if so
   525                          nm_hexa:
   526  781b 29ff00             	and #$00ff
   527  781e c96100             	cmp #'a'
   528  7821 9003               	bcc @u
   529  7823 e92000             	sbc #$20
   530                          @u:
   531  7826 38                 	sec
   532  7827 e93000             	sbc #'0'
   533  782a 9014               	bcc @no
   534  782c c90a00             	cmp #10
   535  782f 900d               	bcc @ok
   536  7831 e90700             	sbc #7
   537  7834 c90a00             	cmp #10
   538  7837 9007               	bcc @no
   539  7839 c91000             	cmp #16
   540  783c b001               	bcs @r
   541                          @ok:
   542  783e 18                 	clc
   543                          @r:
   544  783f 60                 	rts
   545                          @no:
   546  7840 38                 	sec
   547  7841 60                 	rts
   548                          
   549                          ; is the character in A a digit? carry clear if so. keeps A
   550                          nm_dig:
   551  7842 c93000             	cmp #'0'
   552  7845 9004               	bcc @no
   553  7847 c93a00             	cmp #'9'+1
   554  784a 60                 	rts
   555                          @no:
   556  784b 38                 	sec
   557  784c 60                 	rts
   558                          
   559                          ; is D0.B a hex digit? -> D0 = its value, carry clear if so
   560                          hexval:
   561  784d a500               	lda d0
   562  784f 201b78             	jsr nm_hexa
   563  7852 b002               	bcs @r
   564  7854 8500               	sta d0
   565                          @r:
   566  7856 60                 	rts
   567                          
   568                          ; D0:D1 = D0:D1 << 1
   569                          nm_x2:
   570  7857 0604               	asl d1
   571  7859 2606               	rol d1+2
   572  785b 2600               	rol d0
   573  785d 2602               	rol d0+2
   574  785f 60                 	rts
   575                          
   576                          ; hex digits at A0 -> D0:D1, D2 = how many. Overflow if more than 16
   577                          hexnum:
   578  7860 64006402           	+CLR32 d0
   579  7864 64046406           	+CLR32 d1
   580  7868 6408640a           	+CLR32 d2
   581                          @l:
   582  786c a720               	lda [a0]
   583  786e 201b78             	jsr nm_hexa
   584  7871 b024               	bcs @e
   585  7873 850c               	sta d3
   586  7875 640e               	stz d3+2
   587  7877 e620d002e622       	+INC32 a0
   588  787d e608               	inc d2
   589  787f a508               	lda d2
   590  7881 c91100             	cmp #17
   591  7884 b012               	bcs @ov
   592  7886 a20400             	ldx #4
   593  7889 205778             -	jsr nm_x2
   594  788c ca                 	dex
   595  788d d0fa               	bne -
   596  788f a504               	lda d1
   597  7891 050c               	ora d3
   598  7893 8504               	sta d1
   599  7895 80d5               	bra @l
   600                          @e:
   601  7897 60                 	rts
   602                          @ov:
   603  7898 4c7a74             	jmp nm_ov
   604                          
   605                          ; a number at A0 -> VA, A0 after it. N set (D0 = -1) if there isn't one. Forms: 123 (an
   606                          ; integer), 1.5 or 1E10 (a float), &HFF or 0FFh (hex, 64 bits)
   607                          parsenum:
   608  789b a720               	lda [a0]
   609  789d 29ff00             	and #$00ff
   610  78a0 c92600             	cmp #'&'
   611  78a3 d02b               	bne @h
   612  78a5 a00100             	ldy #1
   613  78a8 b720               	lda [a0],y
   614  78aa 29ff00             	and #$00ff
   615  78ad c94800             	cmp #'H'
   616  78b0 f005               	beq @amp
   617  78b2 c96800             	cmp #'h'
   618  78b5 d016               	bne @fl
   619                          @amp:
   620  78b7 18a5206902008520...	+ADDI32 2,a0
   621  78c6 206078             	jsr hexnum
   622  78c9 a508               	lda d2
   623  78cb d02d               	bne @int
   624                          @fl:
   625  78cd 828001             	brl @fail
   626                          @h:
   627  78d0 a00000             	ldy #0				; hex with an h at the end? (it has to start with a digit)
   628                          @hl:
   629  78d3 b720               	lda [a0],y
   630  78d5 201b78             	jsr nm_hexa
   631  78d8 b003               	bcs @he
   632  78da c8                 	iny
   633  78db 80f6               	bra @hl
   634                          @he:
   635  78dd c00000             	cpy #0
   636  78e0 f023               	beq @dec
   637  78e2 b720               	lda [a0],y
   638  78e4 29ff00             	and #$00ff
   639  78e7 c94800             	cmp #'H'
   640  78ea f005               	beq @hx
   641  78ec c96800             	cmp #'h'
   642  78ef d014               	bne @dec
   643                          @hx:
   644  78f1 206078             	jsr hexnum
   645  78f4 e620d002e622       	+INC32 a0			; the h
   646                          @int:
   647  78fa 206580             	jsr setint
   648  78fd a90000             	lda #0
   649  7900 8500               	sta d0
   650  7902 8502               	sta d0+2
   651  7904 60                 	rts
   652                          @dec:
   653  7905 a00000             	ldy #0				; Y: length so far
   654  7908 a20000             	ldx #0				; digits
   655  790b 649a               	stz nm_f			; float?
   656                          @d1:
   657  790d b720               	lda [a0],y
   658  790f 29ff00             	and #$00ff
   659  7912 204278             	jsr nm_dig
   660  7915 b004               	bcs @pt
   661  7917 c8                 	iny
   662  7918 e8                 	inx
   663  7919 80f2               	bra @d1
   664                          @pt:
   665  791b c92e00             	cmp #'.'
   666  791e d011               	bne @ex
   667  7920 e69a               	inc nm_f
   668  7922 c8                 	iny
   669                          @d2:
   670  7923 b720               	lda [a0],y
   671  7925 29ff00             	and #$00ff
   672  7928 204278             	jsr nm_dig
   673  792b b004               	bcs @ex
   674  792d c8                 	iny
   675  792e e8                 	inx
   676  792f 80f2               	bra @d2
   677                          @ex:
   678  7931 869c               	stx nm_n
   679  7933 8a                 	txa
   680  7934 f03b               	beq @chk			; no digits: fails below
   681  7936 b720               	lda [a0],y
   682  7938 29ff00             	and #$00ff
   683  793b c94500             	cmp #'E'
   684  793e f005               	beq @e1
   685  7940 c96500             	cmp #'e'
   686  7943 d02c               	bne @chk
   687                          @e1:
   688  7945 bb                 	tyx				; in case it isn't an exponent
   689  7946 c8                 	iny
   690  7947 b720               	lda [a0],y
   691  7949 29ff00             	and #$00ff
   692  794c c92b00             	cmp #'+'
   693  794f f005               	beq @e2
   694  7951 c92d00             	cmp #'-'
   695  7954 d001               	bne @e3
   696                          @e2:
   697  7956 c8                 	iny
   698                          @e3:
   699  7957 b720               	lda [a0],y
   700  7959 29ff00             	and #$00ff
   701  795c 204278             	jsr nm_dig
   702  795f 9003               	bcc @e4
   703  7961 9b                 	txy				; not an exponent after all
   704  7962 800d               	bra @chk
   705                          @e4:
   706  7964 e69a               	inc nm_f
   707                          @e5:
   708  7966 c8                 	iny
   709  7967 b720               	lda [a0],y
   710  7969 29ff00             	and #$00ff
   711  796c 204278             	jsr nm_dig
   712  796f 90f5               	bcc @e5
   713                          @chk:
   714  7971 849e               	sty nm_len			; nm_st = the start, A0 after the number
   715  7973 a52085a0a52285a2   	+MOV32 a0,nm_st
   716  797b 98                 	tya
   717  797c 18                 	clc
   718  797d 6520               	adc a0
   719  797f 8520               	sta a0
   720  7981 a522               	lda a0+2
   721  7983 690000             	adc #0
   722  7986 8522               	sta a0+2
   723  7988 a59c               	lda nm_n
   724  798a d003               	bne @nz
   725  798c 4c507a             	jmp @fail
   726                          @nz:
   727  798f a59a               	lda nm_f
   728  7991 d075               	bne @flt
   729  7993 a59c               	lda nm_n
   730  7995 c91400             	cmp #20
   731  7998 b06e               	bcs @flt
   732                          	; an integer of up to 19 digits (too big for 64 bits signed: a float)
   733  799a 64006402           	+CLR32 d0
   734  799e 64046406           	+CLR32 d1
   735  79a2 a00000             	ldy #0
   736                          @il:
   737  79a5 c49e               	cpy nm_len
   738  79a7 f058               	beq @ichk
   739  79a9 205778             	jsr nm_x2			; *2
   740  79ac a5008590a5028592   	+MOV32 d0,nm_t
   741  79b4 a5048594a5068596   	+MOV32 d1,nm_t+4
   742  79bc 205778             	jsr nm_x2			; *8
   743  79bf 205778             	jsr nm_x2
   744  79c2 b7a0               	lda [nm_st],y			; + the digit
   745  79c4 29ff00             	and #$00ff
   746  79c7 38                 	sec
   747  79c8 e93000             	sbc #'0'
   748  79cb 18                 	clc
   749  79cc 6504               	adc d1
   750  79ce 8504               	sta d1
   751  79d0 a506               	lda d1+2
   752  79d2 690000             	adc #0
   753  79d5 8506               	sta d1+2
   754  79d7 a500               	lda d0
   755  79d9 690000             	adc #0
   756  79dc 8500               	sta d0
   757  79de a502               	lda d0+2
   758  79e0 690000             	adc #0
   759  79e3 8502               	sta d0+2
   760  79e5 18                 	clc				; + *2
   761  79e6 a504               	lda d1
   762  79e8 6594               	adc nm_t+4
   763  79ea 8504               	sta d1
   764  79ec a506               	lda d1+2
   765  79ee 6596               	adc nm_t+6
   766  79f0 8506               	sta d1+2
   767  79f2 a500               	lda d0
   768  79f4 6590               	adc nm_t
   769  79f6 8500               	sta d0
   770  79f8 a502               	lda d0+2
   771  79fa 6592               	adc nm_t+2
   772  79fc 8502               	sta d0+2
   773  79fe c8                 	iny
   774  79ff 80a4               	bra @il
   775                          @ichk:
   776  7a01 a502               	lda d0+2
   777  7a03 3003               	bmi @flt
   778  7a05 4cfa78             	jmp @int
   779                          @flt:
   780                          	; the driver reads it
   781  7a08 a59e               	lda nm_len
   782  7a0a c92000             	cmp #32
   783  7a0d b041               	bcs @fail
   784  7a0f a00000             	ldy #0
   785  7a12 e220               	+A8
   786  7a14 c49e               -	cpy nm_len
   787  7a16 f00a               	beq +
   788  7a18 b7a0               	lda [nm_st],y
   789  7a1a bb                 	tyx
   790  7a1b 9fc0fc1b           	sta FPASCII,x
   791  7a1f c8                 	iny
   792  7a20 80f2               	bra -
   793  7a22 bb                 +	tyx
   794  7a23 a900               	lda #0
   795  7a25 9fc0fc1b           	sta FPASCII,x
   796  7a29 a920               	lda #X
   797  7a2b 8f50fc1b           	sta FP_FROMA
   798  7a2f afbffc1b           	lda FPCOND
   799  7a33 c220               	+A16
   800  7a35 294000             	and #$40
   801  7a38 d016               	bne @fail
   802  7a3a 203a74             	jsr fcheck
   803  7a3d 20ee73             	jsr nm_vaout
   804  7a40 a90200             	lda #T_FLT
   805  7a43 a080009738         	+STD D_VA
   806  7a48 a90000             	lda #0
   807  7a4b 8500               	sta d0
   808  7a4d 8502               	sta d0+2
   809  7a4f 60                 	rts
   810                          @fail:
   811  7a50 a9ffff             	lda #$ffff
   812  7a53 8500               	sta d0
   813  7a55 8502               	sta d0+2
   814  7a57 60                 	rts
   815                          
   816                          ; text at A0, length D0, to a number in VA. D0 = 0 if it was all a number (spaces around
   817                          ; it are fine), 1 if a number had other text after it, -1 if there was no number (VA = 0)
   818                          strnum:
   819  7a58 a502               	lda d0+2
   820  7a5a d007               	bne @63
   821  7a5c a500               	lda d0
   822  7a5e c94000             	cmp #64
   823  7a61 9003               	bcc @c
   824                          @63:
   825  7a63 a93f00             	lda #63
   826                          @c:
   827  7a66 aa                 	tax
   828  7a67 18a5386940018524...	+LEAD D_SCRATCH,a1
   829  7a76 a00000             	ldy #0
   830  7a79 e220               	+A8
   831  7a7b e00000             	cpx #0
   832  7a7e f008               	beq @z
   833  7a80 b720               -	lda [a0],y
   834  7a82 9724               	sta [a1],y
   835  7a84 c8                 	iny
   836  7a85 ca                 	dex
   837  7a86 d0f8               	bne -
   838                          @z:
   839  7a88 a900               	lda #0
   840  7a8a 9724               	sta [a1],y
   841  7a8c c220               	+A16
   842  7a8e a5248520a5268522   	+MOV32 a1,a0
   843  7a96 208d10             	jsr peeka0
   844  7a99 641c641e           	+CLR32 d7			; negative
   845  7a9d a500               	lda d0
   846  7a9f 29ff00             	and #$00ff
   847  7aa2 c92d00             	cmp #'-'
   848  7aa5 d004               	bne @pl
   849  7aa7 e61c               	inc d7
   850  7aa9 8005               	bra @sg
   851                          @pl:
   852  7aab c92b00             	cmp #'+'
   853  7aae d006               	bne @n
   854                          @sg:
   855  7ab0 e620d002e622       	+INC32 a0
   856                          @n:
   857  7ab6 a720               	lda [a0]
   858  7ab8 29ff00             	and #$00ff
   859  7abb c92e00             	cmp #'.'
   860  7abe f00a               	beq @p
   861  7ac0 c92600             	cmp #'&'
   862  7ac3 f005               	beq @p
   863  7ac5 204278             	jsr nm_dig
   864  7ac8 b02a               	bcs @none
   865                          @p:
   866  7aca 209b78             	jsr parsenum			; (keeps D7)
   867  7acd a502               	lda d0+2
   868  7acf 3023               	bmi @none
   869  7ad1 a51c               	lda d7
   870  7ad3 f00d               	beq @e
   871  7ad5 d422d420           	+PUSH32 a0
   872  7ad9 205a3d             	jsr negva
   873  7adc 688520688522       	+POP32 a0
   874                          @e:
   875  7ae2 208d10             	jsr peeka0
   876  7ae5 a500               	lda d0
   877  7ae7 29ff00             	and #$00ff
   878  7aea f003               	beq @s
   879  7aec a90100             	lda #1
   880                          @s:
   881  7aef 6402               	stz d0+2
   882  7af1 8500               	sta d0
   883  7af3 60                 	rts
   884                          @none:
   885  7af4 64006402           	+CLR32 d0
   886  7af8 64046406           	+CLR32 d1
   887  7afc 206580             	jsr setint
   888  7aff a9ffff             	lda #$ffff
   889  7b02 8500               	sta d0
   890  7b04 8502               	sta d0+2
   891  7b06 60                 	rts
   892                          
   893                          ; ---------------------------------------------------------------- strings
   894                          
   895                          ; D1 = (D0 + 1) and -2
   896                          nm_even:
   897  7b07 18                 	clc
   898  7b08 a500               	lda d0
   899  7b0a 690100             	adc #1
   900  7b0d 29feff             	and #$fffe
   901  7b10 8504               	sta d1
   902  7b12 a502               	lda d0+2
   903  7b14 690000             	adc #0
   904  7b17 8506               	sta d1+2
   905  7b19 60                 	rts
   906                          
   907                          ; room for D0 bytes of temporary string -> A0. keeps D0
   908                          talloc:
   909  7b1a 20077b             	jsr nm_even
   910  7b1d a02000b7388520c8...	+LDD32 D_TMPPTR,a0
   911  7b2a 38a520e5048520a5...	+SUB32 d1,a0
   912  7b37 a01e00             	ldy #D_STRTOP+2
   913  7b3a a522               	lda a0+2
   914  7b3c d738               	cmp [a6],y
   915  7b3e d007               	bne @c
   916  7b40 a01c00             	ldy #D_STRTOP
   917  7b43 a520               	lda a0
   918  7b45 d738               	cmp [a6],y
   919                          @c:
   920  7b47 b003               	bcs @ok
   921  7b49 4c8c74             	jmp nm_om
   922                          @ok:
   923  7b4c a02000a5209738c8...	+STD32 a0,D_TMPPTR
   924  7b59 60                 	rts
   925                          
   926                          ; copy D0 bytes from A0 to A1 (A0 and A1 end after them, D0 = 0)
   927                          copyb:
   928  7b5a a500               	lda d0
   929  7b5c 0502               	ora d0+2
   930  7b5e f03f               	beq @r
   931  7b60 a00000             	ldy #0
   932  7b63 a600               	ldx d0				; X: the count mod 65536, D0+2: the 64K rounds left
   933  7b65 d002               	bne @l
   934  7b67 c602               	dec d0+2
   935                          @l:
   936  7b69 e220               	+A8
   937  7b6b b720               	lda [a0],y
   938  7b6d 9724               	sta [a1],y
   939  7b6f c220               	+A16
   940  7b71 c8                 	iny
   941  7b72 d004               	bne @n
   942  7b74 e622               	inc a0+2
   943  7b76 e626               	inc a1+2
   944                          @n:
   945  7b78 ca                 	dex
   946  7b79 d0ee               	bne @l
   947  7b7b a502               	lda d0+2
   948  7b7d f004               	beq @d
   949  7b7f c602               	dec d0+2
   950  7b81 80e6               	bra @l
   951                          @d:
   952  7b83 6400               	stz d0
   953  7b85 98                 	tya
   954  7b86 18                 	clc
   955  7b87 6520               	adc a0
   956  7b89 8520               	sta a0
   957  7b8b a522               	lda a0+2
   958  7b8d 690000             	adc #0
   959  7b90 8522               	sta a0+2
   960  7b92 98                 	tya
   961  7b93 18                 	clc
   962  7b94 6524               	adc a1
   963  7b96 8524               	sta a1
   964  7b98 a526               	lda a1+2
   965  7b9a 690000             	adc #0
   966  7b9d 8526               	sta a1+2
   967                          @r:
   968  7b9f 60                 	rts
   969                          
   970                          ; VA = a new temporary string of D0 bytes -> A0 = where to put them. keeps D0
   971                          mkstr:
   972  7ba0 a502               	lda d0+2
   973  7ba2 d026               	bne nm_lsj
   974  7ba4 201a7b             	jsr talloc
   975                          nm_setstr:
   976  7ba7 a90300             	lda #T_STR
   977  7baa a080009738         	+STD D_VA
   978  7baf a08400a5209738c8...	+STD32 a0,D_VA+4
   979  7bbc a08800a5009738c8...	+STD32 d0,D_VA+8
   980  7bc9 60                 	rts
   981                          nm_lsj:
   982  7bca 4c9274             	jmp nm_ls
   983                          
   984                          ; VA = VB + VA (strings)
   985                          concat:
   986  7bcd a09800b7388500c8...	+LDD32 D_VB+8,d0
   987  7bda a08800             	ldy #D_VA+8
   988  7bdd 18                 	clc
   989  7bde a500               	lda d0
   990  7be0 7738               	adc [a6],y
   991  7be2 8500               	sta d0
   992  7be4 c8                 	iny
   993  7be5 c8                 	iny
   994  7be6 a502               	lda d0+2
   995  7be8 7738               	adc [a6],y
   996  7bea 8502               	sta d0+2
   997  7bec d0dc               	bne nm_lsj
   998  7bee 201a7b             	jsr talloc
   999  7bf1 a5208524a5228526   	+MOV32 a0,a1
  1000  7bf9 d422d420           	+PUSH32 a0
  1001  7bfd d402d400           	+PUSH32 d0
  1002  7c01 a09400b7388520c8...	+LDD32 D_VB+4,a0
  1003  7c0e a09800b7388500c8...	+LDD32 D_VB+8,d0
  1004  7c1b 205a7b             	jsr copyb
  1005  7c1e a08400b7388520c8...	+LDD32 D_VA+4,a0
  1006  7c2b a08800b7388500c8...	+LDD32 D_VA+8,d0
  1007  7c38 205a7b             	jsr copyb
  1008  7c3b 688500688502       	+POP32 d0
  1009  7c41 688520688522       	+POP32 a0
  1010  7c47 825dff             	brl nm_setstr
  1011                          
  1012                          ; nm_sz = the size of a heap block holding as many characters as the long at direct
  1013                          ; page X (BLKSIZE: ((n + 1) and -2) + 8)
  1014                          nm_bsz:
  1015  7c4a 18                 	clc
  1016  7c4b b500               	lda 0,x
  1017  7c4d 690900             	adc #9
  1018  7c50 29feff             	and #$fffe
  1019  7c53 85ac               	sta nm_sz
  1020  7c55 b502               	lda 2,x
  1021  7c57 690000             	adc #0
  1022  7c5a 85ae               	sta nm_sz+2
  1023  7c5c 60                 	rts
  1024                          
  1025                          ; D1 = BLKSIZE(D0)
  1026                          nm_blksz:
  1027  7c5d a20000             	ldx #d0
  1028  7c60 204a7c             	jsr nm_bsz
  1029  7c63 a5ac8504a5ae8506   	+MOV32 nm_sz,d1
  1030  7c6b 60                 	rts
  1031                          
  1032                          ; A0 = STRTOP, A2 = A0 + D1: carry set if A2 <= TMPPTR (it fits)
  1033                          nm_fit:
  1034  7c6c a01c00b7388520c8...	+LDD32 D_STRTOP,a0
  1035  7c79 18                 	clc
  1036  7c7a a520               	lda a0
  1037  7c7c 6504               	adc d1
  1038  7c7e 8528               	sta a2
  1039  7c80 a522               	lda a0+2
  1040  7c82 6506               	adc d1+2
  1041  7c84 852a               	sta a2+2
  1042  7c86 a02200             	ldy #D_TMPPTR+2
  1043  7c89 b738               	lda [a6],y
  1044  7c8b c52a               	cmp a2+2
  1045  7c8d d007               	bne @r
  1046  7c8f a02000             	ldy #D_TMPPTR
  1047  7c92 b738               	lda [a6],y
  1048  7c94 c528               	cmp a2
  1049                          @r:
  1050  7c96 60                 	rts
  1051                          
  1052                          ; store the string VA in the descriptor at A1 (a string variable)
  1053                          strassign:
  1054  7c97 a08800b7388500c8...	+LDD32 D_VA+8,d0
  1055  7ca4 a500               	lda d0
  1056  7ca6 0502               	ora d0+2
  1057  7ca8 d018               	bne @ne
  1058  7caa 209f7d             	jsr freestr			; empty
  1059  7cad a90000             	lda #0
  1060  7cb0 8724               	sta [a1]
  1061  7cb2 a00200             	ldy #2
  1062  7cb5 9724               	sta [a1],y
  1063  7cb7 a00400             	ldy #4
  1064  7cba 9724               	sta [a1],y
  1065  7cbc a00600             	ldy #6
  1066  7cbf 9724               	sta [a1],y
  1067  7cc1 60                 	rts
  1068                          @ne:
  1069  7cc2 205d7c             	jsr nm_blksz
  1070  7cc5 206c7c             	jsr nm_fit
  1071  7cc8 b045               	bcs @ok
  1072  7cca d402d400           	+PUSH32 d0
  1073  7cce d406d404           	+PUSH32 d1
  1074  7cd2 d426d424           	+PUSH32 a1
  1075  7cd6 18a5386984008540...	+LEAD D_VA+4,t0			; the source can move too
  1076  7ce5 a04400a5409738c8...	+STD32 t0,D_GCROOT
  1077  7cf2 20397e             	jsr gc
  1078  7cf5 688524688526       	+POP32 a1
  1079  7cfb 688504688506       	+POP32 d1
  1080  7d01 688500688502       	+POP32 d0
  1081  7d07 206c7c             	jsr nm_fit
  1082  7d0a b003               	bcs @ok
  1083  7d0c 4c8c74             	jmp nm_om
  1084                          @ok:
  1085  7d0f a01c00a5289738c8...	+STD32 a2,D_STRTOP
  1086  7d1c a524               	lda a1				; owner
  1087  7d1e 8720               	sta [a0]
  1088  7d20 a00200             	ldy #2
  1089  7d23 a526               	lda a1+2
  1090  7d25 9720               	sta [a0],y
  1091  7d27 a00400             	ldy #4				; length
  1092  7d2a a500               	lda d0
  1093  7d2c 9720               	sta [a0],y
  1094  7d2e a00600             	ldy #6
  1095  7d31 a502               	lda d0+2
  1096  7d33 9720               	sta [a0],y
  1097  7d35 18a5206908008520...	+ADDI32 8,a0
  1098  7d44 a520852ca522852e   	+MOV32 a0,a3			; the characters
  1099  7d4c d402d400           	+PUSH32 d0
  1100  7d50 d426d424           	+PUSH32 a1
  1101  7d54 d42ed42c           	+PUSH32 a3
  1102  7d58 a5208524a5228526   	+MOV32 a0,a1
  1103  7d60 a08400b7388520c8...	+LDD32 D_VA+4,a0
  1104  7d6d 205a7b             	jsr copyb
  1105  7d70 68852c68852e       	+POP32 a3
  1106  7d76 688524688526       	+POP32 a1
  1107  7d7c 688500688502       	+POP32 d0
  1108  7d82 209f7d             	jsr freestr
  1109  7d85 a52c               	lda a3
  1110  7d87 8724               	sta [a1]
  1111  7d89 a00200             	ldy #2
  1112  7d8c a52e               	lda a3+2
  1113  7d8e 9724               	sta [a1],y
  1114  7d90 a00400             	ldy #4
  1115  7d93 a500               	lda d0
  1116  7d95 9724               	sta [a1],y
  1117  7d97 a00600             	ldy #6
  1118  7d9a a502               	lda d0+2
  1119  7d9c 9724               	sta [a1],y
  1120                          nm_rts:
  1121  7d9e 60                 	rts
  1122                          
  1123                          ; the descriptor at A1 lets go of its heap block. keeps D0/A1/A3
  1124                          freestr:
  1125  7d9f a724               	lda [a1]
  1126  7da1 8508               	sta d2
  1127  7da3 a00200             	ldy #2
  1128  7da6 b724               	lda [a1],y
  1129  7da8 850a               	sta d2+2
  1130  7daa 0508               	ora d2
  1131  7dac f0f0               	beq nm_rts
  1132  7dae a508               	lda d2				; only a heap block can be let go of (a parameter can
  1133  7db0 4a                 	lsr				; point at program text or a temporary string)
  1134  7db1 b0eb               	bcs nm_rts
  1135  7db3 a01800b7388540c8...	+LDD32 D_STRBOT,t0
  1136  7dc0 a50ac542d004a508...	+CMP32 t0,d2
  1137  7dca 906c               	bcc @r
  1138  7dcc a01c00b7388540c8...	+LDD32 D_STRTOP,t0
  1139  7dd9 a50ac542d004a508...	+CMP32 t0,d2
  1140  7de3 b053               	bcs @r
  1141  7de5 38                 	sec
  1142  7de6 a508               	lda d2
  1143  7de8 e90800             	sbc #8
  1144  7deb 8528               	sta a2
  1145  7ded a50a               	lda d2+2
  1146  7def e90000             	sbc #0
  1147  7df2 852a               	sta a2+2
  1148  7df4 a728               	lda [a2]			; the block's owner must be A1
  1149  7df6 c524               	cmp a1
  1150  7df8 d03e               	bne @r
  1151  7dfa a00200             	ldy #2
  1152  7dfd b728               	lda [a2],y
  1153  7dff c526               	cmp a1+2
  1154  7e01 d035               	bne @r
  1155  7e03 a90000             	lda #0
  1156  7e06 8728               	sta [a2]
  1157  7e08 9728               	sta [a2],y
  1158  7e0a a00400             	ldy #4				; its length
  1159  7e0d b728               	lda [a2],y
  1160  7e0f 8540               	sta t0
  1161  7e11 a00600             	ldy #6
  1162  7e14 b728               	lda [a2],y
  1163  7e16 8542               	sta t0+2
  1164  7e18 a24000             	ldx #t0
  1165  7e1b 204a7c             	jsr nm_bsz
  1166  7e1e a5ac8504a5ae8506   	+MOV32 nm_sz,d1
  1167  7e26 a02400             	ldy #D_GARBAGE
  1168  7e29 18                 	clc
  1169  7e2a b738               	lda [a6],y
  1170  7e2c 6504               	adc d1
  1171  7e2e 9738               	sta [a6],y
  1172  7e30 c8                 	iny
  1173  7e31 c8                 	iny
  1174  7e32 b738               	lda [a6],y
  1175  7e34 6506               	adc d1+2
  1176  7e36 9738               	sta [a6],y
  1177                          @r:
  1178  7e38 60                 	rts
  1179                          
  1180                          ; garbage collection: slide the live strings in the heap down over the dead ones. A live
  1181                          ; block's owner still points at it. D_GCROOT, if set, is one more string pointer to update.
  1182                          ; keeps all the pseudo registers
  1183                          gc:
  1184  7e39 a05c07b7388580c8...	+LDD32 D_GCFLOOR,nm_p		; in an FN/PROC call: only what the call made
  1185  7e46 a5800582           	+TST32 nm_p
  1186  7e4a d00d               	bne @fl
  1187  7e4c a01800b7388580c8...	+LDD32 D_STRBOT,nm_p
  1188                          @fl:
  1189  7e59 a5808584a5828586   	+MOV32 nm_p,nm_q		; nm_p: from, nm_q: to
  1190  7e61 a01c00b73885a4c8...	+LDD32 D_STRTOP,nm_top
  1191  7e6e a04400b73885b4c8...	+LDD32 D_GCROOT,nm_root
  1192                          @l:
  1193  7e7b a582c5a6d004a580...	+CMP32 nm_top,nm_p
  1194  7e85 9042               	bcc @go
  1195  7e87 a01c00a5849738c8...	+STD32 nm_q,D_STRTOP
  1196  7e94 a02400a900009738...	+CLRD32 D_GARBAGE
  1197  7ea0 a04400a900009738...	+CLRD32 D_GCROOT
  1198  7eac 60                 	rts
  1199                          @same:
  1200  7ead 18a58465ac8584a5...	+ADD32 nm_sz,nm_q
  1201                          @dead:
  1202  7eba 18a58065ac8580a5...	+ADD32 nm_sz,nm_p
  1203  7ec7 80b2               	bra @l
  1204                          @go:
  1205  7ec9 a00400             	ldy #4				; the length
  1206  7ecc b780               	lda [nm_p],y
  1207  7ece 85a8               	sta nm_bl
  1208  7ed0 c8                 	iny
  1209  7ed1 c8                 	iny
  1210  7ed2 b780               	lda [nm_p],y
  1211  7ed4 85aa               	sta nm_bl+2
  1212  7ed6 a2a800             	ldx #nm_bl
  1213  7ed9 204a7c             	jsr nm_bsz
  1214  7edc a780               	lda [nm_p]			; owner
  1215  7ede 85b0               	sta nm_own
  1216  7ee0 a00200             	ldy #2
  1217  7ee3 b780               	lda [nm_p],y
  1218  7ee5 85b2               	sta nm_own+2
  1219  7ee7 05b0               	ora nm_own
  1220  7ee9 f0cf               	beq @dead
  1221  7eeb 18                 	clc				; nm_e = from + 8
  1222  7eec a580               	lda nm_p
  1223  7eee 690800             	adc #8
  1224  7ef1 85bc               	sta nm_e
  1225  7ef3 a582               	lda nm_p+2
  1226  7ef5 690000             	adc #0
  1227  7ef8 85be               	sta nm_e+2
  1228  7efa a7b0               	lda [nm_own]
  1229  7efc c5bc               	cmp nm_e
  1230  7efe d0ba               	bne @dead
  1231  7f00 b7b0               	lda [nm_own],y
  1232  7f02 c5be               	cmp nm_e+2
  1233  7f04 d0b4               	bne @dead
  1234  7f06 18                 	clc				; the owner points at the new place
  1235  7f07 a584               	lda nm_q
  1236  7f09 690800             	adc #8
  1237  7f0c 87b0               	sta [nm_own]
  1238  7f0e a586               	lda nm_q+2
  1239  7f10 690000             	adc #0
  1240  7f13 97b0               	sta [nm_own],y
  1241  7f15 a5b4               	lda nm_root
  1242  7f17 05b6               	ora nm_root+2
  1243  7f19 f04c               	beq @mv
  1244  7f1b a7b4               	lda [nm_root]			; root pointer
  1245  7f1d 85b8               	sta nm_r
  1246  7f1f b7b4               	lda [nm_root],y
  1247  7f21 85ba               	sta nm_r+2
  1248  7f23 a5bac5bed004a5b8...	+CMP32 nm_e,nm_r
  1249  7f2d 9038               	bcc @mv
  1250  7f2f 18a5bc65a885bca5...	+ADD32 nm_bl,nm_e
  1251  7f3c a5bac5bed004a5b8...	+CMP32 nm_e,nm_r
  1252  7f46 f002               	beq @rt
  1253  7f48 b01d               	bcs @mv
  1254                          @rt:
  1255  7f4a 18                 	clc
  1256  7f4b a5b8               	lda nm_r
  1257  7f4d 6584               	adc nm_q
  1258  7f4f 85b8               	sta nm_r
  1259  7f51 a5ba               	lda nm_r+2
  1260  7f53 6586               	adc nm_q+2
  1261  7f55 85ba               	sta nm_r+2
  1262  7f57 38                 	sec
  1263  7f58 a5b8               	lda nm_r
  1264  7f5a e580               	sbc nm_p
  1265  7f5c 87b4               	sta [nm_root]
  1266  7f5e a00200             	ldy #2
  1267  7f61 a5ba               	lda nm_r+2
  1268  7f63 e582               	sbc nm_p+2
  1269  7f65 97b4               	sta [nm_root],y
  1270                          @mv:
  1271  7f67 a586c582d004a584...	+CMP32 nm_p,nm_q
  1272  7f71 d003               	bne @cp
  1273  7f73 4cad7e             	jmp @same
  1274                          @cp:
  1275  7f76 a5ae               	lda nm_sz+2			; X = words to move
  1276  7f78 4a                 	lsr
  1277  7f79 a5ac               	lda nm_sz
  1278  7f7b 6a                 	ror
  1279  7f7c aa                 	tax
  1280  7f7d a00000             	ldy #0
  1281                          @c:
  1282  7f80 b780               	lda [nm_p],y
  1283  7f82 9784               	sta [nm_q],y
  1284  7f84 c8                 	iny
  1285  7f85 c8                 	iny
  1286  7f86 d004               	bne @cn
  1287  7f88 e682               	inc nm_p+2
  1288  7f8a e686               	inc nm_q+2
  1289                          @cn:
  1290  7f8c ca                 	dex
  1291  7f8d d0f1               	bne @c
  1292  7f8f 98                 	tya
  1293  7f90 18                 	clc
  1294  7f91 6580               	adc nm_p
  1295  7f93 8580               	sta nm_p
  1296  7f95 a582               	lda nm_p+2
  1297  7f97 690000             	adc #0
  1298  7f9a 8582               	sta nm_p+2
  1299  7f9c 98                 	tya
  1300  7f9d 18                 	clc
  1301  7f9e 6584               	adc nm_q
  1302  7fa0 8584               	sta nm_q
  1303  7fa2 a586               	lda nm_q+2
  1304  7fa4 690000             	adc #0
  1305  7fa7 8586               	sta nm_q+2
  1306  7fa9 82cffe             	brl @l
  1307                          
  1308                          ; ---------------------------------------------------------------- evaluation helpers
  1309                          
  1310                          evalnum:
  1311  7fac 20983b             	jsr eval
  1312  7faf a08000b738         	+LDD D_VA
  1313  7fb4 c90300             	cmp #T_STR
  1314  7fb7 f001               	beq @tm
  1315  7fb9 60                 	rts
  1316                          @tm:
  1317  7fba 4c8674             	jmp nm_tm
  1318                          
  1319                          evalstr:
  1320  7fbd 20983b             	jsr eval
  1321  7fc0 a08000b738         	+LDD D_VA
  1322  7fc5 c90300             	cmp #T_STR
  1323  7fc8 d001               	bne @tm
  1324  7fca 60                 	rts
  1325                          @tm:
  1326  7fcb 4c8674             	jmp nm_tm
  1327                          
  1328                          ; -> D0:D1
  1329                          evalint:
  1330  7fce 20ac7f             	jsr evalnum
  1331  7fd1 18a5386980008520...	+LEAD D_VA,a0
  1332  7fe0 4c9874             	jmp toint
  1333                          
  1334                          ; a 24 bit address -> D1
  1335                          evaladdr:
  1336  7fe3 20ce7f             	jsr evalint
  1337  7fe6 a506               	lda d1+2
  1338  7fe8 c90001             	cmp #$0100
  1339  7feb 800c               	bra nm_chk
  1340                          
  1341                          ; 0-255 -> D1
  1342                          evalbyte:
  1343  7fed 20ce7f             	jsr evalint
  1344  7ff0 a506               	lda d1+2
  1345  7ff2 d00e               	bne nm_fcj
  1346  7ff4 a504               	lda d1
  1347  7ff6 c90001             	cmp #256
  1348                          nm_chk:					; carry clear and D0 = 0, or Illegal function call
  1349  7ff9 b007               	bcs nm_fcj
  1350  7ffb a500               	lda d0
  1351  7ffd 0502               	ora d0+2
  1352  7fff d001               	bne nm_fcj
  1353  8001 60                 	rts
  1354                          nm_fcj:
  1355  8002 4c8074             	jmp nm_fc
  1356                          
  1357                          ; a condition -> D0 = 0 if false (Z set if so)
  1358                          evaltruth:
  1359  8005 20ac7f             	jsr evalnum
  1360  8008 a08000b738         	+LDD D_VA
  1361  800d c90100             	cmp #T_INT
  1362  8010 d021               	bne @f
  1363  8012 a08400b7388500c8...	+LDD32 D_VA+4,d0
  1364  801f a08800             	ldy #D_VA+8
  1365  8022 b738               	lda [a6],y
  1366  8024 0500               	ora d0
  1367  8026 8500               	sta d0
  1368  8028 c8                 	iny
  1369  8029 c8                 	iny
  1370  802a b738               	lda [a6],y
  1371  802c 0502               	ora d0+2
  1372  802e 8502               	sta d0+2
  1373  8030 0500               	ora d0
  1374  8032 60                 	rts
  1375                          @f:
  1376  8033 20d473             	jsr nm_vain
  1377  8036 202874             	jsr nm_class
  1378  8039 290100             	and #1
  1379  803c 490100             	eor #1
  1380  803f 6402               	stz d0+2
  1381  8041 8500               	sta d0
  1382  8043 60                 	rts
  1383                          
  1384                          ; ( number ) -> VA
  1385                          pnum:
  1386  8044 a928008500209e0f   	+EXPECT '('
  1387  804c 20ac7f             	jsr evalnum
  1388  804f 800b               	bra nm_close
  1389                          
  1390                          ; ( string ) -> VA
  1391                          pstrarg:
  1392  8051 a928008500209e0f   	+EXPECT '('
  1393  8059 20bd7f             	jsr evalstr
  1394                          nm_close:
  1395  805c a929008500209e0f   	+EXPECT ')'
  1396  8064 60                 	rts
  1397                          
  1398                          ; VA = the integer D0:D1
  1399                          setint:
  1400  8065 a90100             	lda #T_INT
  1401  8068 a080009738         	+STD D_VA
  1402  806d a08400             	ldy #D_VA+4
  1403  8070 a20000             	ldx #0
  1404  8073 b500               -	lda d0,x
  1405  8075 9738               	sta [a6],y
  1406  8077 c8                 	iny
  1407  8078 c8                 	iny
  1408  8079 e8                 	inx
  1409  807a e8                 	inx
  1410  807b e00800             	cpx #8
  1411  807e d0f3               	bne -
  1412  8080 60                 	rts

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
    16  8081 204480             	jsr pnum
    17  8084 20ee80             	jsr fu_vaflt
    18  8087 a08400             	ldy #D_VA+4
    19                          ; the float at D_Y(A6) -> FACC (fu_yarg: -> FARG). changes A, X, Y, t0
    20                          fu_yacc:
    21  808a a20000             	ldx #0
    22                          fu_yfp:
    23  808d a90500             	lda #5
    24  8090 8540               	sta t0
    25  8092 b738               -	lda [a6],y
    26  8094 9fe0fc1b           	sta FPACC,x
    27  8098 c8                 	iny
    28  8099 c8                 	iny
    29  809a e8                 	inx
    30  809b e8                 	inx
    31  809c c640               	dec t0
    32  809e d0f2               	bne -
    33  80a0 60                 	rts
    34                          fu_yarg:
    35  80a1 a21000             	ldx #FPARG-FPACC
    36  80a4 80e7               	bra fu_yfp
    37                          
    38                          ; FACC -> the float at D_Y(A6). changes A, X, Y
    39                          fu_accy:
    40  80a6 a20000             	ldx #0
    41  80a9 bfe0fc1b           -	lda FPACC,x
    42  80ad 9738               	sta [a6],y
    43  80af c8                 	iny
    44  80b0 c8                 	iny
    45  80b1 e8                 	inx
    46  80b2 e8                 	inx
    47  80b3 e00a00             	cpx #10
    48  80b6 d0f1               	bne -
    49  80b8 60                 	rts
    50                          
    51                          ; FP command: write A (8 bits) to the switch at IO+X -> A = FPCOND (16 bits, Z if 0)
    52                          fu_class:
    53  80b9 a92000             	lda #X
    54  80bc a25300             	ldx #FP_CLASS-IO
    55                          fu_fp:
    56  80bf e220               	+A8
    57  80c1 9f00fc1b           	sta IO,x
    58  80c5 c220               	+A16
    59  80c7 afbffc1b           	lda FPCOND
    60  80cb 29ff00             	and #$00ff
    61  80ce 60                 	rts
    62                          
    63                          fu_positive:
    64  80cf 20b980             	jsr fu_class
    65  80d2 290300             	and #3
    66  80d5 d011               	bne fcerr
    67  80d7 60                 	rts
    68                          
    69                          ; A = the byte limit check: D0:D1 must be 0-255 (fu_u8) or 0-65535 (fu_u16)
    70                          fu_u8:
    71  80d8 a504               	lda d1
    72  80da c90001             	cmp #256
    73  80dd b009               	bcs fcerr
    74                          fu_u16:
    75  80df a500               	lda d0
    76  80e1 0502               	ora d0+2
    77  80e3 0506               	ora d1+2
    78  80e5 d001               	bne fcerr
    79  80e7 60                 	rts
    80                          
    81                          fcerr:
    82  80e8 a906004c931c       	+ERROR E_FC
    83                          
    84                          ; VA to a float / an integer (-> D0:D1), in place
    85                          fu_vaflt:
    86  80ee 18a5386980008520...	+LEAD D_VA,a0
    87  80fd 4cf074             	jmp toflt
    88                          fu_vaint:
    89  8100 18a5386980008520...	+LEAD D_VA,a0
    90  810f 4c9874             	jmp toint
    91                          
    92                          ; VA (a string) -> A0 = its text, D0 = its length
    93                          fu_vastr:
    94  8112 a08400b7388520c8...	+LDD32 D_VA+4,a0
    95  811f a08800b7388500c8...	+LDD32 D_VA+8,d0
    96  812c 60                 	rts
    97                          
    98                          ; Z set if the next character at A5 (after spaces) is A. fu_take also takes it
    99                          fu_isnext:
   100  812d 48                 	pha
   101  812e 208d0f             	jsr peek
   102  8131 68                 	pla
   103  8132 4500               	eor d0
   104  8134 29ff00             	and #$00ff
   105  8137 60                 	rts
   106                          fu_take:
   107  8138 202d81             	jsr fu_isnext
   108  813b d009               	bne +
   109  813d e634d002e636       	+INC32 a5
   110  8143 a90000             	lda #0
   111  8146 60                 +	rts
   112                          
   113                          ; VA = an integer: fu_setsx: A (signed 16 bits); fu_set32s: D1 (signed 32 bits);
   114                          ; fu_setb: A.b; fu_setw: A.w; fu_setd1: D1 (unsigned); fu_zero: 0
   115                          fu_setsx:
   116  8147 8504               	sta d1
   117  8149 0a                 	asl
   118  814a a90000             	lda #0
   119  814d 9001               	bcc +
   120  814f 3a                 	dec
   121  8150 8506               +	sta d1+2
   122  8152 801a               	bra fu_setd0a
   123                          fu_set32s:
   124  8154 a506               	lda d1+2
   125  8156 0a                 	asl
   126  8157 a90000             	lda #0
   127  815a 9012               	bcc fu_setd0a
   128  815c 3a                 	dec
   129  815d 800f               	bra fu_setd0a
   130                          fu_zero:
   131  815f a90000             	lda #0
   132  8162 8003               	bra fu_setw
   133                          fu_setb:
   134  8164 29ff00             	and #$00ff
   135                          fu_setw:
   136  8167 8504               	sta d1
   137  8169 6406               	stz d1+2
   138                          fu_setd1:
   139  816b a90000             	lda #0
   140                          fu_setd0a:
   141  816e 8500               	sta d0
   142  8170 8502               	sta d0+2
   143  8172 4c6580             	jmp setint
   144                          
   145                          fn_sgn:
   146  8175 204480             	jsr pnum
   147  8178 a08000b738         	+LDD D_VA
   148  817d c90100             	cmp #T_INT
   149  8180 d01a               	bne @f
   150  8182 a08600             	ldy #D_VA+6
   151  8185 b738               	lda [a6],y			; the top word
   152  8187 302c               	bmi @neg
   153  8189 a08400             	ldy #D_VA+4
   154  818c 1738               	ora [a6],y
   155  818e a08800             	ldy #D_VA+8
   156  8191 1738               	ora [a6],y
   157  8193 a08a00             	ldy #D_VA+10
   158  8196 1738               	ora [a6],y
   159  8198 f0ad               	beq fu_setsx
   160  819a 800f               	bra @one
   161                          @f:
   162  819c a08400             	ldy #D_VA+4
   163  819f 208a80             	jsr fu_yacc
   164  81a2 20b980             	jsr fu_class
   165  81a5 4a                 	lsr
   166  81a6 b008               	bcs @zero
   167  81a8 4a                 	lsr
   168  81a9 b00a               	bcs @neg
   169                          @one:
   170  81ab a90100             	lda #1
   171  81ae 8097               	bra fu_setsx
   172                          @zero:
   173  81b0 a90000             	lda #0
   174  81b3 8092               	bra fu_setsx
   175                          @neg:
   176  81b5 a9ffff             	lda #$ffff
   177  81b8 808d               	bra fu_setsx
   178                          
   179                          ; INT(number or string): the largest integer not above it. A string that isn't a number is 0
   180                          ; (fn_round: A = the FP_FUNC command instead of D6)
   181                          fn_int:
   182  81ba a92400             	lda #X+4			; floor
   183                          fn_round:
   184  81bd 48                 	pha
   185  81be 20af85             	jsr pnum0
   186  81c1 a08000b738         	+LDD D_VA
   187  81c6 c90300             	cmp #T_STR
   188  81c9 d00f               	bne @n
   189  81cb 201281             	jsr fu_vastr
   190  81ce 20587a             	jsr strnum
   191  81d1 a5000502           	+TST32 d0
   192  81d5 f003               	beq @n
   193  81d7 68                 	pla
   194  81d8 8085               	bra fu_zero
   195                          @n:
   196  81da a08000b738         	+LDD D_VA
   197  81df c90100             	cmp #T_INT
   198  81e2 f021               	beq @r
   199  81e4 a08400             	ldy #D_VA+4
   200  81e7 208a80             	jsr fu_yacc
   201  81ea 68                 	pla
   202  81eb a25200             	ldx #FP_FUNC-IO
   203  81ee 20bf80             	jsr fu_fp
   204  81f1 a92000             	lda #X
   205  81f4 a25400             	ldx #FP_ISAVEC-IO
   206  81f7 20bf80             	jsr fu_fp
   207  81fa 292000             	and #$20
   208  81fd d008               	bne @ov
   209  81ff 206174             	jsr rdfpint
   210  8202 4c6580             	jmp setint
   211                          @r:
   212  8205 68                 	pla
   213  8206 60                 	rts
   214                          @ov:
   215  8207 a904004c931c       	+ERROR E_OV
   216                          
   217                          fn_fix:
   218  820d a92600             	lda #X+6			; toward zero
   219  8210 80ab               	bra fn_round
   220                          fn_cint:
   221  8212 a92700             	lda #X+7			; nearest
   222  8215 80a6               	bra fn_round
   223                          
   224                          fn_abs:
   225  8217 204480             	jsr pnum
   226  821a a08000b738         	+LDD D_VA
   227  821f c90100             	cmp #T_INT
   228  8222 d00a               	bne @f
   229  8224 a08600             	ldy #D_VA+6
   230  8227 b738               	lda [a6],y
   231  8229 100d               	bpl @r
   232  822b 4c5a3d             	jmp negva
   233                          @f:
   234  822e a08c00             	ldy #D_VA+12			; the sign and exponent word
   235  8231 b738               	lda [a6],y
   236  8233 29ff7f             	and #$7fff
   237  8236 9738               	sta [a6],y
   238                          @r:
   239  8238 60                 	rts
   240                          
   241                          fn_sqr:
   242  8239 208180             	jsr pflt
   243  823c 20b980             	jsr fu_class
   244  823f 290200             	and #2
   245  8242 f003               	beq +
   246  8244 4ce880             	jmp fcerr
   247  8247 a92100             +	lda #X+1
   248  824a 805f               	bra fu_fpfunc
   249                          
   250                          fn_log:
   251  824c 208180             	jsr pflt
   252  824f 20cf80             	+POSITIVE
   253  8252 a92000             	lda #X
   254  8255 a24600             	ldx #FP_LN-IO
   255  8258 8054               	bra fu_fpres
   256                          
   257                          fn_log10:
   258  825a 208180             	jsr pflt
   259  825d 20cf80             	+POSITIVE
   260  8260 a92000             	lda #X+0
   261  8263 8046               	bra fu_fpfunc
   262                          
   263                          fn_exp:
   264  8265 a92000             	lda #X
   265  8268 a24900             	ldx #FP_EXP-IO
   266  826b 8035               	bra fu_pfx
   267                          fn_sin:
   268  826d a92000             	lda #X
   269  8270 a24a00             	ldx #FP_SIN-IO
   270  8273 802d               	bra fu_pfx
   271                          fn_cos:
   272  8275 a92000             	lda #X
   273  8278 a24b00             	ldx #FP_COS-IO
   274  827b 8025               	bra fu_pfx
   275                          fn_tan:
   276  827d a92000             	lda #X
   277  8280 a24c00             	ldx #FP_TAN-IO
   278  8283 801d               	bra fu_pfx
   279                          fn_atn:
   280  8285 a92000             	lda #X
   281  8288 a24d00             	ldx #FP_ATN-IO
   282  828b 8015               	bra fu_pfx
   283                          fn_asn:
   284  828d a92800             	lda #X+8
   285  8290 800d               	bra fu_pffunc
   286                          fn_acs:
   287  8292 a92900             	lda #X+9
   288  8295 8008               	bra fu_pffunc
   289                          
   290                          fn_pi:
   291  8297 a93000             	lda #X+16
   292  829a a24000             	ldx #FP_INIT-IO
   293  829d 800f               	bra fu_fpres
   294                          
   295                          ; ( number ) to FACC, then the FP command A at IO+X, then fresult (fu_pffunc: an FP_FUNC)
   296                          fu_pffunc:
   297  829f a25200             	ldx #FP_FUNC-IO
   298                          fu_pfx:
   299  82a2 48                 	pha
   300  82a3 da                 	phx
   301  82a4 208180             	jsr pflt
   302  82a7 fa                 	plx
   303  82a8 68                 	pla
   304  82a9 8003               	bra fu_fpres
   305                          fu_fpfunc:
   306  82ab a25200             	ldx #FP_FUNC-IO
   307                          fu_fpres:
   308  82ae 20bf80             	jsr fu_fp
   309                          ; FACC -> VA, after checking it
   310                          fresult:
   311  82b1 203a74             	jsr fcheck
   312  82b4 a08400             	ldy #D_VA+4
   313  82b7 20a680             	jsr fu_accy
   314  82ba a90200             	lda #T_FLT
   315  82bd a080009738         	+STD D_VA
   316  82c2 60                 	rts
   317                          
   318                          ; D0:D1 = 8 random bytes
   319                          fu_rnd8:
   320  82c3 a20700             	ldx #7
   321  82c6 e220               	+A8
   322  82c8 8f21fc1b           -	sta IO_RANDBYTE			; makes a new random byte
   323  82cc af21fc1b           	lda IO_RANDBYTE
   324  82d0 9500               	sta d0,x
   325  82d2 ca                 	dex
   326  82d3 10f3               	bpl -
   327  82d5 c220               	+A16
   328  82d7 60                 	rts
   329                          
   330                          ; RND or RND(x): a random number from 0 up to (not including) 1
   331                          fn_rnd:
   332  82d8 a92800             	lda #'('
   333  82db 202d81             	jsr fu_isnext
   334  82de d003               	bne @g
   335  82e0 204480             	jsr pnum
   336                          @g:
   337  82e3 20c382             	jsr fu_rnd8
   338  82e6 a502               	lda d0+2
   339  82e8 29ff3f             	and #$3fff			; 62 bits
   340  82eb 8502               	sta d0+2
   341  82ed 204874             	jsr wrfpint
   342  82f0 a92000             	lda #X
   343  82f3 a24700             	ldx #FP_ILOAD-IO
   344  82f6 20bf80             	jsr fu_fp
   345  82f9 a900008500a90040...	+LDI32 $40000000,d0		; 2^62
   346  8303 64046406           	+CLR32 d1
   347  8307 204874             	jsr wrfpint
   348  830a a96000             	lda #XA
   349  830d a24700             	ldx #FP_ILOAD-IO
   350  8310 20bf80             	jsr fu_fp
   351  8313 a92000             	lda #X
   352  8316 a24300             	ldx #FP_DIV-IO
   353  8319 8093               	bra fu_fpres
   354                          
   355                          ; ---------------------------------------------------------------- time
   356                          
   357                          ; TIMEGET: read the clock. TIME$ and the TIME... variables all describe that moment
   358                          st_timeget:
   359  831b e220               	+A8
   360  831d 8fb2fc1b           	sta IO_CLOCK_UPDATE
   361  8321 c220               	+A16
   362  8323 60                 	rts
   363                          
   364                          ; a clock byte at A0 -> VA
   365                          tbyte:
   366  8324 a720               	lda [a0]
   367  8326 4c6481             	jmp fu_setb
   368                          ; a 16 bit little endian clock value at A0 -> D1
   369                          tword:
   370  8329 a720               	lda [a0]
   371  832b 8504               	sta d1
   372  832d 6406               	stz d1+2
   373  832f 60                 	rts
   374                          
   375                          fn_tyear:
   376  8330 afaffc1b           	lda IO_CLOCK_YEAR
   377  8334 4c6781             	jmp fu_setw
   378                          fn_tms:
   379  8337 afa8fc1b           	lda IO_CLOCK_MS
   380  833b 4c6781             	jmp fu_setw
   381                          fn_tmonth:
   382  833e afadfc1b           	lda IO_CLOCK_MONTH
   383  8342 4c6481             	jmp fu_setb
   384                          fn_tdom:
   385  8345 afaefc1b           	lda IO_CLOCK_DOM
   386  8349 4c6481             	jmp fu_setb
   387                          fn_tdow:
   388  834c afb1fc1b           	lda IO_CLOCK_DOW
   389  8350 4c6481             	jmp fu_setb
   390                          fn_thour:
   391  8353 afaafc1b           	lda IO_CLOCK_HOUR
   392  8357 4c6481             	jmp fu_setb
   393                          fn_tminute:
   394  835a afabfc1b           	lda IO_CLOCK_MINUTE
   395  835e 4c6481             	jmp fu_setb
   396                          fn_tsecond:
   397  8361 afacfc1b           	lda IO_CLOCK_SECOND
   398  8365 4c6481             	jmp fu_setb
   399                          fn_tepoch:
   400  8368 a20200             	ldx #2				; 8 bytes, little endian: low long -> D1, high -> D0
   401  836b bfa0fc1b           -	lda IO_CLOCK_EPOCH,x
   402  836f 9504               	sta d1,x
   403  8371 bfa4fc1b           	lda IO_CLOCK_EPOCH+4,x
   404  8375 9500               	sta d0,x
   405  8377 ca                 	dex
   406  8378 ca                 	dex
   407  8379 10f0               	bpl -
   408  837b 4c6580             	jmp setint
   409                          
   410                          ; D1.W as D2.W decimal digits (with leading zeros, more digits if it needs them) at A1
   411                          ; (A1 advances). keeps D0-D3/A0
   412                          tdec:
   413  837e a504               	lda d1
   414  8380 8560               	sta rt_x
   415  8382 a20000             	ldx #0				; digits (pushed on the stack, last first)
   416                          @l:
   417  8385 6462               	stz rt_x+2
   418  8387 a90a00             	lda #10
   419  838a 8564               	sta rt_y
   420  838c da                 	phx
   421  838d 206300             	jsr rt_divu16
   422  8390 fa                 	plx
   423  8391 a56a               	lda rt_r+2
   424  8393 093000             	ora #'0'
   425  8396 48                 	pha
   426  8397 e8                 	inx
   427  8398 a568               	lda rt_r
   428  839a 8560               	sta rt_x
   429  839c d0e7               	bne @l
   430                          @z:
   431  839e e408               	cpx d2
   432  83a0 b007               	bcs @c
   433  83a2 a93000             	lda #'0'
   434  83a5 48                 	pha
   435  83a6 e8                 	inx
   436  83a7 80f5               	bra @z
   437                          @c:
   438  83a9 68                 	pla
   439  83aa 20b183             	jsr fu_put1
   440  83ad ca                 	dex
   441  83ae d0f9               	bne @c
   442  83b0 60                 	rts
   443                          
   444                          ; the byte A at A1, A1 + 1
   445                          fu_put1:
   446  83b1 e220               	+A8
   447  83b3 8724               	sta [a1]
   448  83b5 c220               	+A16
   449  83b7 e624d002e626       	+INC32 a1
   450  83bd 60                 	rts
   451                          
   452                          ; TIME$: the time in ISO 8601 form, YYYY-MM-DDTHH:MM:SS.mmm (local time)
   453                          fn_time:
   454  83be 18a5386900018524...	+LEAD D_NUMBUF,a1
   455  83cd a20000             	ldx #0
   456                          @l:
   457  83d0 da                 	phx
   458  83d1 bd2e84             	lda fu_ttab+3,x			; added to it
   459  83d4 29ff00             	and #$00ff
   460  83d7 8504               	sta d1
   461  83d9 bd2c84             	lda fu_ttab+1,x			; digits
   462  83dc 29ff00             	and #$00ff
   463  83df 8508               	sta d2
   464  83e1 bd2b84             	lda fu_ttab,x			; the clock field
   465  83e4 29ff00             	and #$00ff
   466  83e7 aa                 	tax
   467  83e8 bf00fc1b           	lda IO,x
   468  83ec a408               	ldy d2
   469  83ee c00200             	cpy #2
   470  83f1 d003               	bne @w
   471  83f3 29ff00             	and #$00ff			; 2 digits: a byte
   472                          @w:
   473  83f6 18                 	clc
   474  83f7 6504               	adc d1
   475  83f9 8504               	sta d1
   476  83fb 207e83             	jsr tdec
   477  83fe fa                 	plx
   478  83ff bd2d84             	lda fu_ttab+2,x			; what follows it
   479  8402 29ff00             	and #$00ff
   480  8405 f009               	beq @e
   481  8407 20b183             	jsr fu_put1
   482  840a e8                 	inx
   483  840b e8                 	inx
   484  840c e8                 	inx
   485  840d e8                 	inx
   486  840e 80c0               	bra @l
   487                          @e:
   488  8410 18a5386900018520...	+LEAD D_NUMBUF,a0
   489  841f 38                 	sec
   490  8420 a524               	lda a1
   491  8422 e520               	sbc a0
   492  8424 8500               	sta d0
   493  8426 6402               	stz d0+2
   494  8428 4c9588             	jmp copystr
   495                          
   496                          fu_ttab:				; clock field, digits, what follows, added to it
   497  842b af042d00           	!byte IO_CLOCK_YEAR-IO, 4, '-', 0
   498  842f ad022d01           	!byte IO_CLOCK_MONTH-IO, 2, '-', 1
   499  8433 ae025400           	!byte IO_CLOCK_DOM-IO, 2, 'T', 0
   500  8437 aa023a00           	!byte IO_CLOCK_HOUR-IO, 2, ':', 0
   501  843b ab023a00           	!byte IO_CLOCK_MINUTE-IO, 2, ':', 0
   502  843f ac022e00           	!byte IO_CLOCK_SECOND-IO, 2, '.', 0
   503  8443 a8030000           	!byte IO_CLOCK_MS-IO, 3, 0, 0
   504                          
   505                          ; RNDBYTE or RNDBYTE(): a random byte, 0-255
   506                          fn_rndbyte:
   507  8447 a92800             	lda #'('
   508  844a 203881             	jsr fu_take
   509  844d d008               	bne @g
   510  844f a929008500209e0f   	+EXPECT ')'
   511                          @g:
   512  8457 e220               	+A8
   513  8459 8f21fc1b           	sta IO_RANDBYTE
   514  845d af21fc1b           	lda IO_RANDBYTE
   515  8461 c220               	+A16
   516  8463 4c6481             	jmp fu_setb
   517                          
   518                          ; IRND(limit): a random integer from 0 to limit-1 (limit 1 or more, up to 64 bits)
   519                          fn_irnd:
   520  8466 204480             	jsr pnum
   521  8469 200081             	jsr fu_vaint
   522  846c a502               	lda d0+2
   523  846e 3038               	bmi @fc
   524  8470 0500               	ora d0
   525  8472 0504               	ora d1
   526  8474 0506               	ora d1+2
   527  8476 f030               	beq @fc
   528  8478 a5008508a502850a   	+MOV32 d0,d2			; the limit
   529  8480 a504850ca506850e   	+MOV32 d1,d3
   530  8488 20c382             	jsr fu_rnd8			; 64 random bits, top bit cleared (so it's positive)
   531  848b a502               	lda d0+2
   532  848d 29ff7f             	and #$7fff
   533  8490 8502               	sta d0+2
   534  8492 208c76             	jsr divs64			; the remainder
   535  8495 a5088500a50a8502   	+MOV32 d2,d0
   536  849d a50c8504a50e8506   	+MOV32 d3,d1
   537  84a5 4c6580             	jmp setint
   538                          @fc:
   539  84a8 4ce880             	jmp fcerr
   540                          
   541                          ; ROOT(x, n): the nth root of x (an odd root of a negative number is negative)
   542                          fn_root:
   543  84ab a928008500209e0f   	+EXPECT '('
   544  84b3 20ac7f             	jsr evalnum
   545  84b6 20ee80             	jsr fu_vaflt
   546  84b9 a08e00b738488888...	+PUSHVA
   547  84c6 a92c008500209e0f   	+EXPECT ','
   548  84ce 20ac7f             	jsr evalnum
   549  84d1 a929008500209e0f   	+EXPECT ')'
   550  84d9 a09000689738c8c8...	+POPVB				; VB = x, VA = n
   551  84e6 20ee80             	jsr fu_vaflt
   552                          	; VC = 1/n
   553  84e9 a08400             	ldy #D_VA+4
   554  84ec 20a180             	jsr fu_yarg
   555  84ef a96000             	lda #XA
   556  84f2 a25300             	ldx #FP_CLASS-IO
   557  84f5 20bf80             	jsr fu_fp
   558  84f8 4a                 	lsr
   559  84f9 9003               	bcc +
   560  84fb 4ce880             	jmp fcerr
   561                          +
   562  84fe a92100             	lda #X+1
   563  8501 a24000             	ldx #FP_INIT-IO
   564  8504 20bf80             	jsr fu_fp
   565  8507 a92000             	lda #X
   566  850a a24300             	ldx #FP_DIV-IO
   567  850d 20bf80             	jsr fu_fp
   568  8510 a0a400             	ldy #D_VC+4
   569  8513 20a680             	jsr fu_accy
   570  8516 641c               	stz d7				; negate the result?
   571  8518 a09400             	ldy #D_VB+4
   572  851b 208a80             	jsr fu_yacc
   573  851e 20b980             	jsr fu_class
   574  8521 290200             	and #2
   575  8524 f049               	beq @pos
   576                          	; x < 0: n has to be an odd integer. FACC = n, FARG = n rounded
   577  8526 a08400             	ldy #D_VA+4
   578  8529 208a80             	jsr fu_yacc
   579  852c a92700             	lda #X+7
   580  852f a25200             	ldx #FP_FUNC-IO
   581  8532 20bf80             	jsr fu_fp
   582  8535 a20800             	ldx #8
   583  8538 bfe0fc1b           -	lda FPACC,x
   584  853c 9ff0fc1b           	sta FPARG,x
   585  8540 ca                 	dex
   586  8541 ca                 	dex
   587  8542 10f4               	bpl -
   588  8544 a08400             	ldy #D_VA+4
   589  8547 208a80             	jsr fu_yacc
   590  854a a92000             	lda #X
   591  854d a24f00             	ldx #FP_CMP-IO
   592  8550 20bf80             	jsr fu_fp
   593  8553 4a                 	lsr
   594  8554 9035               	bcc @fc				; not an integer
   595  8556 200081             	jsr fu_vaint
   596  8559 a504               	lda d1
   597  855b 4a                 	lsr
   598  855c 902d               	bcc @fc				; even
   599  855e a09400             	ldy #D_VB+4
   600  8561 208a80             	jsr fu_yacc
   601  8564 a92200             	lda #X+2			; |x|
   602  8567 a25200             	ldx #FP_FUNC-IO
   603  856a 20bf80             	jsr fu_fp
   604  856d e61c               	inc d7
   605                          @pos:
   606  856f a0a400             	ldy #D_VC+4
   607  8572 20a180             	jsr fu_yarg
   608  8575 a92000             	lda #X
   609  8578 a24e00             	ldx #FP_POW-IO
   610  857b 20bf80             	jsr fu_fp
   611  857e a51c               	lda d7
   612  8580 d003               	bne +
   613  8582 4cb182             	jmp fresult
   614  8585 a92300             +	lda #X+3			; negate
   615  8588 4cab82             	jmp fu_fpfunc
   616                          @fc:
   617  858b 4ce880             	jmp fcerr
   618                          
   619                          fn_peek:
   620  858e a928008500209e0f   	+EXPECT '('
   621  8596 20e37f             	jsr evaladdr
   622  8599 a929008500209e0f   	+EXPECT ')'
   623  85a1 a704               	lda [d1]
   624  85a3 4c6481             	jmp fu_setb
   625                          
   626                          fn_fre:
   627  85a6 20af85             	jsr pnum0
   628  85a9 200104             	jsr fre
   629  85ac 4c6580             	jmp setint
   630                          
   631                          ; ( anything ), ignored
   632                          pnum0:
   633  85af a928008500209e0f   	+EXPECT '('
   634  85b7 20983b             	jsr eval
   635  85ba a929008500209e0f   	+EXPECT ')'
   636  85c2 60                 	rts
   637                          
   638                          fn_pos:
   639  85c3 20af85             	jsr pnum0
   640  85c6 af14fc1b           	lda IO_CON_CURSORH		; 0 = the first column, like LOCATE
   641  85ca 4c6481             	jmp fu_setb
   642                          
   643                          fn_lomem:
   644  85cd a5388504a53a8506   	+MOV32 a6,d1
   645  85d5 4c6b81             	jmp fu_setd1
   646                          fn_himem:
   647  85d8 a00800b7388504c8...	+LDD32 D_HIMEM,d1
   648  85e5 4c6b81             	jmp fu_setd1
   649                          
   650                          ; ---------------------------------------------------------------- CALL
   651                          
   652                          ; CALL address [, A [, X [, Y]]]    (a statement)
   653                          ; CALL(address [, A ...])           (a function: X:A when it returns, X the high word)
   654                          ; JSL to the address in native mode, A/X/Y 16 bits, D = 0, DB = its bank. It returns with RTL
   655                          docall:
   656  85e8 a90000             	lda #0
   657  85eb 800b               	bra callcore
   658                          fn_call:
   659  85ed a928008500209e0f   	+EXPECT '('
   660  85f5 a90100             	lda #1
   661                          callcore:
   662  85f8 48                 	pha				; the form
   663  85f9 20e37f             	jsr evaladdr
   664  85fc d406d404           	+PUSH32 d1			; the address
   665  8600 f40000             	pea 0				; the count (in bytes)
   666  8603 f40000             	pea 0				; Y
   667  8606 f40000             	pea 0				; X
   668  8609 f40000             	pea 0				; A: the frame is S+1: A, X, Y, count, address, form
   669                          @l:
   670  860c a92c00             	lda #','
   671  860f 203881             	jsr fu_take
   672  8612 d020               	bne @e
   673  8614 20ce7f             	jsr evalint
   674  8617 a307               	lda 7,s
   675  8619 c90600             	cmp #6
   676  861c 9003               	bcc +
   677  861e 4ce880             	jmp fcerr			; more than three
   678  8621 3b                 +	tsc
   679  8622 18                 	clc
   680  8623 6307               	adc 7,s
   681  8625 aa                 	tax
   682  8626 a504               	lda d1
   683  8628 9f010000           	sta+3 1,x			; bank 0: the frame
   684  862c a307               	lda 7,s
   685  862e 1a                 	inc
   686  862f 1a                 	inc
   687  8630 8307               	sta 7,s
   688  8632 80d8               	bra @l
   689                          @e:
   690  8634 a30d               	lda 13,s
   691  8636 f008               	beq @go
   692  8638 a929008500209e0f   	+EXPECT ')'
   693                          @go:
   694  8640 d436d434           	+PUSH32 a5			; (the frame is now at S+9)
   695  8644 d43ad438           	+PUSH32 a6
   696  8648 4b                 	phk				; the return address (S+12)
   697  8649 f46b86             	pea @ret-1
   698  864c e220               	+A8
   699  864e a316               	lda 22,s			; the bank of the routine, for the RTL (S+13)
   700  8650 48                 	pha
   701  8651 c220               	+A16
   702  8653 a315               	lda 21,s			; the address - 1 (S+15)
   703  8655 3a                 	dec
   704  8656 48                 	pha
   705  8657 e220               	+A8
   706  8659 a319               	lda 25,s			; DB = the routine's bank
   707  865b 48                 	pha
   708  865c ab                 	plb
   709  865d c220               	+A16
   710  865f a90000             	lda #0
   711  8662 5b                 	tcd
   712  8663 a313               	lda 19,s			; Y
   713  8665 a8                 	tay
   714  8666 a311               	lda 17,s			; X
   715  8668 aa                 	tax
   716  8669 a30f               	lda 15,s			; A
   717  866b 6b                 	rtl				; "JSL" to the routine
   718                          @ret:
   719  866c c238               	rep #$38			; back: 16 bits, binary
   720  866e 4b                 	phk
   721  866f ab                 	plb
   722  8670 48                 	pha
   723  8671 a90002             	lda #BDP
   724  8674 5b                 	tcd
   725  8675 68                 	pla
   726  8676 8504               	sta d1
   727  8678 8606               	stx d1+2
   728  867a 68853868853a       	+POP32 a6
   729  8680 688534688536       	+POP32 a5
   730  8686 3b                 	tsc
   731  8687 18                 	clc
   732  8688 690e00             	adc #14
   733  868b 1b                 	tcs
   734  868c 4c5481             	jmp fu_set32s
   735                          
   736                          ; ---------------------------------------------------------------- string functions
   737                          
   738                          fn_len:
   739  868f 205180             	jsr pstrarg
   740  8692 a08800b7388504c8...	+LDD32 D_VA+8,d1
   741  869f 4c6b81             	jmp fu_setd1
   742                          
   743                          fn_asc:
   744  86a2 205180             	jsr pstrarg
   745  86a5 a08800b738c8c817...	+TSTD32 D_VA+8
   746  86ae d003               	bne +
   747  86b0 4ce880             	jmp fcerr
   748  86b3 201281             +	jsr fu_vastr
   749  86b6 a720               	lda [a0]
   750  86b8 4c6481             	jmp fu_setb
   751                          
   752                          ; VAL(string): the number at the start of it (0 if none)
   753                          fn_val:
   754  86bb 205180             	jsr pstrarg
   755  86be 201281             	jsr fu_vastr
   756  86c1 4c587a             	jmp strnum
   757                          
   758                          fn_chr:
   759  86c4 204480             	jsr pnum
   760  86c7 200081             	jsr fu_vaint
   761  86ca 20d880             	jsr fu_u8
   762  86cd a504               	lda d1
   763  86cf 8508               	sta d2
   764  86d1 a90100             	lda #1
   765  86d4 4cef8a             	jmp fu_fill
   766                          
   767                          fn_str:
   768  86d7 204480             	jsr pnum
   769  86da 20b077             	jsr numtext
   770  86dd 6408               	stz d2				; add a space?
   771  86df a720               	lda [a0]
   772  86e1 29ff00             	and #$00ff
   773  86e4 c92d00             	cmp #'-'
   774  86e7 f002               	beq +
   775  86e9 e608               	inc d2
   776  86eb a00000             +	ldy #0
   777  86ee b720               -	lda [a0],y
   778  86f0 29ff00             	and #$00ff
   779  86f3 f003               	beq +
   780  86f5 c8                 	iny
   781  86f6 80f6               	bra -
   782  86f8 98                 +	tya				; (the digits are copied without the 68000's extra zero)
   783  86f9 18                 	clc
   784  86fa 6508               	adc d2
   785  86fc 8500               	sta d0
   786  86fe 6402               	stz d0+2
   787  8700 a5208528a522852a   	+MOV32 a0,a2
   788  8708 20a07b             	jsr mkstr
   789  870b a5208524a5228526   	+MOV32 a0,a1
   790  8713 a508               	lda d2
   791  8715 f00e               	beq +
   792  8717 a92000             	lda #' '
   793  871a 20b183             	jsr fu_put1
   794  871d a500d002c602c600   	+DEC32 d0
   795  8725 a5288520a52a8522   +	+MOV32 a2,a0
   796  872d 4c5a7b             	jmp copyb
   797                          
   798                          ; ( string , n ) -> VA = the string, D1 = n (0-65535)
   799                          strn:
   800  8730 a928008500209e0f   	+EXPECT '('
   801  8738 20bd7f             	jsr evalstr
   802  873b a08e00b738488888...	+PUSHVA
   803  8748 a92c008500209e0f   	+EXPECT ','
   804  8750 20ce7f             	jsr evalint
   805  8753 20df80             	jsr fu_u16
   806  8756 d404               	pei (d1)
   807  8758 a929008500209e0f   	+EXPECT ')'
   808  8760 fa                 	plx
   809  8761 a08000             	ldy #D_VA			; the string back into VA (the 68000 also leaves it in VB)
   810  8764 68                 -	pla
   811  8765 9738               	sta [a6],y
   812  8767 c8                 	iny
   813  8768 c8                 	iny
   814  8769 c09000             	cpy #D_VA+16
   815  876c d0f6               	bne -
   816  876e 8604               	stx d1
   817  8770 6406               	stz d1+2
   818  8772 60                 	rts
   819                          
   820                          fn_left:
   821  8773 203087             	jsr strn
   822  8776 a08800             	ldy #D_VA+8
   823  8779 a504               	lda d1
   824  877b d738               	cmp [a6],y
   825  877d b002               	bcs +
   826  877f 9738               	sta [a6],y
   827  8781 60                 +	rts
   828                          
   829                          fn_right:
   830  8782 203087             	jsr strn
   831  8785 a08800             	ldy #D_VA+8
   832  8788 a504               	lda d1
   833  878a d738               	cmp [a6],y
   834  878c b00d               	bcs +
   835  878e b738               	lda [a6],y
   836  8790 38                 	sec
   837  8791 e504               	sbc d1
   838  8793 48                 	pha
   839  8794 a504               	lda d1
   840  8796 9738               	sta [a6],y
   841  8798 68                 	pla
   842  8799 8001               	bra fu_vaadd
   843  879b 60                 +	rts
   844                          
   845                          ; D_VA+4 (the string pointer) + A
   846                          fu_vaadd:
   847  879c 18                 	clc
   848  879d a08400             	ldy #D_VA+4
   849  87a0 7738               	adc [a6],y
   850  87a2 9738               	sta [a6],y
   851  87a4 c8                 	iny
   852  87a5 c8                 	iny
   853  87a6 b738               	lda [a6],y
   854  87a8 690000             	adc #0
   855  87ab 9738               	sta [a6],y
   856  87ad 60                 	rts
   857                          
   858                          ; MID$(string, start [, length])
   859                          fn_mid:
   860  87ae a928008500209e0f   	+EXPECT '('
   861  87b6 20bd7f             	jsr evalstr
   862  87b9 a08e00b738488888...	+PUSHVA
   863  87c6 a92c008500209e0f   	+EXPECT ','
   864  87ce 20ce7f             	jsr evalint
   865  87d1 20df80             	jsr fu_u16
   866  87d4 a504               	lda d1
   867  87d6 d003               	bne +
   868  87d8 4ce880             	jmp fcerr
   869  87db d404               +	pei (d1)			; start
   870  87dd a9ffff             	lda #65535			; the length if none is given
   871  87e0 8504               	sta d1
   872  87e2 a92c00             	lda #','
   873  87e5 203881             	jsr fu_take
   874  87e8 d006               	bne @nl
   875  87ea 20ce7f             	jsr evalint
   876  87ed 20df80             	jsr fu_u16
   877                          @nl:
   878  87f0 d404               	pei (d1)
   879  87f2 a929008500209e0f   	+EXPECT ')'
   880  87fa 68                 	pla
   881  87fb 8514               	sta d5				; length
   882  87fd 68                 	pla
   883  87fe 8518               	sta d6				; start
   884  8800 a08000             	ldy #D_VA
   885  8803 68                 -	pla
   886  8804 9738               	sta [a6],y
   887  8806 c8                 	iny
   888  8807 c8                 	iny
   889  8808 c09000             	cpy #D_VA+16
   890  880b d0f6               	bne -
   891  880d a08800             	ldy #D_VA+8
   892  8810 a518               	lda d6
   893  8812 3a                 	dec
   894  8813 d738               	cmp [a6],y
   895  8815 9006               	bcc @in
   896  8817 a90000             	lda #0				; past the end
   897  881a 9738               	sta [a6],y
   898  881c 60                 	rts
   899                          @in:
   900  881d 8504               	sta d1
   901  881f 209c87             	jsr fu_vaadd
   902  8822 a08800             	ldy #D_VA+8
   903  8825 b738               	lda [a6],y
   904  8827 38                 	sec
   905  8828 e504               	sbc d1				; what's left
   906  882a c514               	cmp d5
   907  882c 9002               	bcc +
   908  882e a514               	lda d5
   909  8830 9738               +	sta [a6],y
   910  8832 60                 	rts
   911                          
   912                          ; D0:D1 as hex digits (at least D2.W of them) -> A0 text, D0 length
   913                          hextext:
   914  8833 a02801             	ldy #D_NUMBUF+40
   915  8836 a90000             	lda #0
   916  8839 e220               	+A8
   917  883b 9738               	sta [a6],y
   918  883d c220               	+A16
   919  883f 640c               	stz d3				; digits
   920                          @l:
   921  8841 88                 	dey
   922  8842 a504               	lda d1
   923  8844 290f00             	and #15
   924  8847 aa                 	tax
   925  8848 bd8588             	lda fu_hexdig,x
   926  884b e220               	+A8
   927  884d 9738               	sta [a6],y
   928  884f c220               	+A16
   929  8851 e60c               	inc d3
   930  8853 a20400             	ldx #4
   931  8856 4602               -	lsr d0+2
   932  8858 6600               	ror d0
   933  885a 6606               	ror d1+2
   934  885c 6604               	ror d1
   935  885e ca                 	dex
   936  885f d0f5               	bne -
   937  8861 a50c               	lda d3
   938  8863 c508               	cmp d2
   939  8865 90da               	bcc @l
   940  8867 a500               	lda d0
   941  8869 0502               	ora d0+2
   942  886b 0504               	ora d1
   943  886d 0506               	ora d1+2
   944  886f d0d0               	bne @l
   945  8871 98                 	tya
   946  8872 18                 	clc
   947  8873 6538               	adc a6
   948  8875 8520               	sta a0
   949  8877 a53a               	lda a6+2
   950  8879 690000             	adc #0
   951  887c 8522               	sta a0+2
   952  887e a50c               	lda d3
   953  8880 8500               	sta d0
   954  8882 6402               	stz d0+2
   955  8884 60                 	rts
   956                          fu_hexdig:
   957  8885 3031323334353637...	!tx "0123456789ABCDEF"
   958                          
   959                          ; VA = a temporary copy of D0 bytes at A0
   960                          copystr:
   961  8895 a5208528a522852a   	+MOV32 a0,a2
   962  889d 20a07b             	jsr mkstr
   963  88a0 a5208524a5228526   	+MOV32 a0,a1
   964  88a8 a5288520a52a8522   	+MOV32 a2,a0
   965  88b0 4c5a7b             	jmp copyb
   966                          
   967                          ; HEX$(n): hex digits without leading zeros. A negative number is shown as its 64 bit
   968                          ; two's complement (HEX$(-1) = "FFFFFFFFFFFFFFFF")
   969                          fn_hex:
   970  88b3 204480             	jsr pnum
   971  88b6 200081             	jsr fu_vaint
   972  88b9 a90100             	lda #1
   973  88bc 8508               	sta d2
   974  88be 203388             	jsr hextext
   975  88c1 80d2               	bra copystr
   976                          
   977                          ; DEC(hex string): its value. A $, 0x or &H in front or an h after are allowed. Anything
   978                          ; else that isn't hex gives 0
   979                          fn_dec:
   980  88c3 205180             	jsr pstrarg
   981  88c6 201281             	jsr fu_vastr
   982  88c9 a500               	lda d0				; (a string is 65535 bytes at most)
   983  88cb c93f00             	cmp #63
   984  88ce 9003               	bcc +
   985  88d0 a93f00             	lda #63
   986  88d3 8540               +	sta t0
   987  88d5 18a5386940018524...	+LEAD D_SCRATCH,a1
   988  88e4 a00000             	ldy #0
   989  88e7 e220               	+A8
   990  88e9 c440               -	cpy t0
   991  88eb f007               	beq +
   992  88ed b720               	lda [a0],y
   993  88ef 9724               	sta [a1],y
   994  88f1 c8                 	iny
   995  88f2 80f5               	bra -
   996  88f4 a900               +	lda #0
   997  88f6 9724               	sta [a1],y
   998  88f8 c220               	+A16
   999  88fa a5248520a5268522   	+MOV32 a1,a0
  1000  8902 208d10             	jsr peeka0
  1001  8905 a500               	lda d0
  1002  8907 29ff00             	and #$00ff
  1003  890a c92400             	cmp #'$'
  1004  890d f02c               	beq @p1
  1005  890f c92600             	cmp #'&'
  1006  8912 f014               	beq @amp
  1007  8914 c93000             	cmp #'0'
  1008  8917 d028               	bne @num
  1009  8919 208189             	jsr fu_dec1
  1010  891c c97800             	cmp #'x'
  1011  891f f014               	beq @p2
  1012  8921 c95800             	cmp #'X'
  1013  8924 f00f               	beq @p2
  1014  8926 8019               	bra @num
  1015                          @amp:
  1016  8928 208189             	jsr fu_dec1
  1017  892b c94800             	cmp #'H'
  1018  892e f005               	beq @p2
  1019  8930 c96800             	cmp #'h'
  1020  8933 d049               	bne @zero
  1021                          @p2:
  1022  8935 e620d002e622       	+INC32 a0
  1023                          @p1:
  1024  893b e620d002e622       	+INC32 a0
  1025                          @num:
  1026  8941 206078             	jsr hexnum
  1027  8944 a508               	lda d2
  1028  8946 f036               	beq @zero
  1029  8948 a720               	lda [a0]
  1030  894a 29ff00             	and #$00ff
  1031  894d c96800             	cmp #'h'
  1032  8950 f005               	beq @h
  1033  8952 c94800             	cmp #'H'
  1034  8955 d006               	bne @e
  1035                          @h:
  1036  8957 e620d002e622       	+INC32 a0
  1037                          @e:
  1038  895d d402d400           	+PUSH32 d0
  1039  8961 d406d404           	+PUSH32 d1
  1040  8965 208d10             	jsr peeka0
  1041  8968 688504688506       	+POP32 d1
  1042  896e 688500688502       	+POP32 d0
  1043  8974 a720               	lda [a0]
  1044  8976 29ff00             	and #$00ff
  1045  8979 d003               	bne @zero
  1046  897b 4c6580             	jmp setint
  1047                          @zero:
  1048  897e 4c5f81             	jmp fu_zero
  1049                          ; A = the byte at 1(A0)
  1050                          fu_dec1:
  1051  8981 a00100             	ldy #1
  1052  8984 b720               	lda [a0],y
  1053  8986 29ff00             	and #$00ff
  1054  8989 60                 	rts
  1055                          
  1056                          ; INSTR([start,] string, find): where find is in string (1 = the first character), or 0
  1057                          fn_instr:
  1058  898a a928008500209e0f   	+EXPECT '('
  1059  8992 f40000             	pea 0
  1060  8995 f40100             	pea 1				; start
  1061  8998 20983b             	jsr eval
  1062  899b a08000b738         	+LDD D_VA
  1063  89a0 c90300             	cmp #T_STR
  1064  89a3 f026               	beq @s
  1065  89a5 200081             	jsr fu_vaint
  1066  89a8 a500               	lda d0
  1067  89aa 0502               	ora d0+2
  1068  89ac f003               	beq +
  1069  89ae 4ce880             	jmp fcerr
  1070                          +
  1071  89b1 a504               	lda d1
  1072  89b3 0506               	ora d1+2
  1073  89b5 d003               	bne +
  1074  89b7 4ce880             	jmp fcerr
  1075                          +
  1076  89ba 68                 	pla
  1077  89bb 68                 	pla
  1078  89bc d406d404           	+PUSH32 d1
  1079  89c0 a92c008500209e0f   	+EXPECT ','
  1080  89c8 20bd7f             	jsr evalstr
  1081                          @s:
  1082  89cb a08e00b738488888...	+PUSHVA
  1083  89d8 a92c008500209e0f   	+EXPECT ','
  1084  89e0 20bd7f             	jsr evalstr
  1085  89e3 a929008500209e0f   	+EXPECT ')'
  1086  89eb a09000689738c8c8...	+POPVB
  1087  89f8 688514688516       	+POP32 d5			; start
  1088  89fe a09400b7388520c8...	+LDD32 D_VB+4,a0		; string
  1089  8a0b a09800b7388500c8...	+LDD32 D_VB+8,d0
  1090  8a18 a08400b7388524c8...	+LDD32 D_VA+4,a1		; find
  1091  8a25 a08800b7388504c8...	+LDD32 D_VA+8,d1
  1092  8a32 38                 	sec				; last place it could start (0 based)
  1093  8a33 a500               	lda d0
  1094  8a35 e504               	sbc d1
  1095  8a37 8508               	sta d2
  1096  8a39 a502               	lda d0+2
  1097  8a3b e506               	sbc d1+2
  1098  8a3d 850a               	sta d2+2
  1099  8a3f 9056               	bcc @no
  1100  8a41 a514850ca516850e   	+MOV32 d5,d3
  1101  8a49 a50cd002c60ec60c   	+DEC32 d3			; place (0 based)
  1102                          @l:
  1103  8a51 a50ac50ed004a508...	+CMP32 d3,d2
  1104  8a5b 903a               	bcc @no
  1105  8a5d 18                 	clc
  1106  8a5e a520               	lda a0
  1107  8a60 650c               	adc d3
  1108  8a62 8528               	sta a2
  1109  8a64 a522               	lda a0+2
  1110  8a66 650e               	adc d3+2
  1111  8a68 852a               	sta a2+2
  1112  8a6a a00000             	ldy #0
  1113                          @c:
  1114  8a6d c404               	cpy d1
  1115  8a6f f00d               	beq @yes
  1116  8a71 e220               	+A8
  1117  8a73 b728               	lda [a2],y
  1118  8a75 d724               	cmp [a1],y
  1119  8a77 c220               	+A16
  1120  8a79 d014               	bne @n
  1121  8a7b c8                 	iny
  1122  8a7c 80ef               	bra @c
  1123                          @yes:
  1124  8a7e a50c8504a50e8506   	+MOV32 d3,d1
  1125  8a86 e604d002e606       	+INC32 d1
  1126  8a8c 4c6b81             	jmp fu_setd1
  1127                          @n:
  1128  8a8f e60cd002e60e       	+INC32 d3
  1129  8a95 80ba               	bra @l
  1130                          @no:
  1131  8a97 4c5f81             	jmp fu_zero
  1132                          @fc:
  1133  8a9a 4ce880             	jmp fcerr
  1134                          
  1135                          ; STRING$(n, character code or string)
  1136                          fn_string:
  1137  8a9d a928008500209e0f   	+EXPECT '('
  1138  8aa5 20ce7f             	jsr evalint
  1139  8aa8 20df80             	jsr fu_u16
  1140  8aab d404               	pei (d1)
  1141  8aad a92c008500209e0f   	+EXPECT ','
  1142  8ab5 20983b             	jsr eval
  1143  8ab8 a929008500209e0f   	+EXPECT ')'
  1144  8ac0 a08000b738         	+LDD D_VA
  1145  8ac5 c90300             	cmp #T_STR
  1146  8ac8 d01a               	bne @n
  1147  8aca a08800b738c8c817...	+TSTD32 D_VA+8
  1148  8ad3 d003               	bne +
  1149  8ad5 4ce880             	jmp fcerr
  1150  8ad8 201281             +	jsr fu_vastr
  1151  8adb a720               	lda [a0]
  1152  8add 29ff00             	and #$00ff
  1153  8ae0 8508               	sta d2
  1154  8ae2 800a               	bra @m
  1155                          @n:
  1156  8ae4 200081             	jsr fu_vaint
  1157  8ae7 20d880             	jsr fu_u8
  1158  8aea a504               	lda d1
  1159  8aec 8508               	sta d2
  1160                          @m:
  1161  8aee 68                 	pla
  1162                          ; VA = A copies of the byte D2
  1163                          fu_fill:
  1164  8aef 8500               	sta d0
  1165  8af1 6402               	stz d0+2
  1166                          ; VA = D0 copies of the byte D2
  1167                          fillstr:
  1168  8af3 20a07b             	jsr mkstr
  1169  8af6 a5000502           	+TST32 d0
  1170  8afa f010               	beq @r
  1171  8afc a00000             	ldy #0
  1172  8aff a508               	lda d2
  1173  8b01 e220               	+A8
  1174  8b03 9720               -	sta [a0],y
  1175  8b05 c8                 	iny
  1176  8b06 c400               	cpy d0
  1177  8b08 d0f9               	bne -
  1178  8b0a c220               	+A16
  1179                          @r:
  1180  8b0c 60                 	rts
  1181                          
  1182                          fn_space:
  1183  8b0d 204480             	jsr pnum
  1184  8b10 200081             	jsr fu_vaint
  1185  8b13 20df80             	jsr fu_u16
  1186  8b16 a92000             	lda #' '
  1187  8b19 8508               	sta d2
  1188  8b1b a504               	lda d1
  1189  8b1d 80d0               	bra fu_fill
  1190                          
  1191                          ; (casestr: D5 = 'a' to make capitals, 'A' for small letters)
  1192                          fn_ucase:
  1193  8b1f a96100             	lda #'a'
  1194  8b22 8003               	bra casestr
  1195                          fn_lcase:
  1196  8b24 a94100             	lda #'A'
  1197                          casestr:
  1198  8b27 48                 	pha
  1199  8b28 205180             	jsr pstrarg
  1200  8b2b 68                 	pla
  1201  8b2c 8514               	sta d5
  1202  8b2e 201281             	jsr fu_vastr
  1203  8b31 a5208528a522852a   	+MOV32 a0,a2
  1204  8b39 20a07b             	jsr mkstr
  1205  8b3c a5000502           	+TST32 d0
  1206  8b40 f020               	beq @r
  1207  8b42 a00000             	ldy #0
  1208                          @l:
  1209  8b45 b728               	lda [a2],y
  1210  8b47 29ff00             	and #$00ff
  1211  8b4a aa                 	tax
  1212  8b4b 38                 	sec
  1213  8b4c e514               	sbc d5
  1214  8b4e c91a00             	cmp #26
  1215  8b51 8a                 	txa
  1216  8b52 b003               	bcs +
  1217  8b54 492000             	eor #$20
  1218  8b57 e220               +	+A8
  1219  8b59 9720               	sta [a0],y
  1220  8b5b c220               	+A16
  1221  8b5d c8                 	iny
  1222  8b5e c400               	cpy d0
  1223  8b60 d0e3               	bne @l
  1224                          @r:
  1225  8b62 60                 	rts
  1226                          
  1227                          ; INKEY$: the key waiting, or "" if there's none
  1228                          fn_inkey:
  1229  8b63 64006402           	+CLR32 d0
  1230  8b67 e220               	+A8
  1231  8b69 af00fc1b           	lda IO_KEYQ_SIZE
  1232  8b6d c220               	+A16
  1233  8b6f 29ff00             	and #$00ff
  1234  8b72 d003               	bne +
  1235  8b74 4ca07b             	jmp mkstr
  1236  8b77 af01fc1b           +	lda IO_KEYQ_WAITING
  1237  8b7b 29ff00             	and #$00ff
  1238  8b7e 8508               	sta d2
  1239  8b80 e220               	+A8
  1240  8b82 8f02fc1b           	sta IO_KEYQ_DEQUEUE
  1241  8b86 c220               	+A16
  1242  8b88 a90100             	lda #1
  1243  8b8b 4cef8a             	jmp fu_fill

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
    24  8b8e 2b914e9290922895...	!word st_open,st_close,st_write,st_kill,st_name,st_prefix,st_catalog,st_filer
    25  8b9e da95fb95           	!word st_mkdir,st_rmdir
    26                          
    27                          ; call the MLI: A = the call number, the table at FT -> D0 = the ProDOS error, Z set if
    28                          ; none (A = it too). Keeps the other pseudo registers
    29                          mli:
    30  8ba2 e220               	+A8
    31  8ba4 8ff40f00           	sta+3 FTRAMP+4
    32  8ba8 c220               	+A16
    33  8baa a92210             	lda #$1022			; JSL $001010
    34  8bad 8ff00f00           	sta+3 FTRAMP
    35  8bb1 a91000             	lda #(MLI_ENTRY >> 8) & $ffff
    36  8bb4 8ff20f00           	sta+3 FTRAMP+2
    37  8bb8 a9000f             	lda #FT & $ffff
    38  8bbb 8ff50f00           	sta+3 FTRAMP+5
    39  8bbf a9006b             	lda #$6b00 | (FT >> 16)		; the bank, RTL
    40  8bc2 8ff70f00           	sta+3 FTRAMP+7
    41  8bc6 22f00f00           	jsl FTRAMP
    42  8bca 29ff00             	and #$00ff
    43  8bcd 8500               	sta d0
    44  8bcf 6402               	stz d0+2
    45  8bd1 60                 	rts
    46                          
    47                          ; CLOSE with ref_num 0: every file the MLI has open (a cold start: files left open before
    48                          ; a reset). Keeps all but D0
    49                          mliclose0:
    50  8bd2 a90100             	lda #1				; +0 1, +1 ref_num 0
    51  8bd5 8f000f00           	sta+3 FT
    52  8bd9 a9cc00             	lda #$cc
    53  8bdc 80c4               	bra mli
    54                          
    55                          ; store A1 as a 3 byte little endian pointer at FT+X (a parameter table field). Keeps all
    56                          ; but A
    57                          put24:
    58  8bde a524               	lda a1
    59  8be0 9f000f00           	sta+3 FT,x
    60  8be4 a525               	lda a1+1
    61  8be6 9f010f00           	sta+3 FT+1,x
    62  8bea 60                 	rts
    63                          
    64                          ; the ProDOS error D0.B as a BASIC error (doesn't return; ON ERROR can trap it)
    65                          ferr:
    66  8beb a20000             	ldx #0
    67                          @l:
    68  8bee bd0d8c             	lda fi_etab,x
    69  8bf1 29ff00             	and #$00ff
    70  8bf4 f011               	beq @io
    71  8bf6 c500               	cmp d0
    72  8bf8 f004               	beq @f
    73  8bfa e8                 	inx
    74  8bfb e8                 	inx
    75  8bfc 80f0               	bra @l
    76                          @f:
    77  8bfe bd0e8c             	lda fi_etab+1,x
    78  8c01 29ff00             	and #$00ff
    79  8c04 4c931c             	jmp error
    80                          @io:
    81  8c07 a924004c931c       	+ERROR E_IO			; $27, $52 and anything else
    82                          fi_etab:
    83  8c0d 4320462150234725...	!byte $43,E_BN,$46,E_FNF,$50,E_AO,$47,E_FE,$48,E_DK,$4c,E_IE,$40,E_NM,$4b,E_NM
    84  8c1d 42294929282a452a...	!byte $42,E_TF,$49,E_TF,$28,E_DU,$45,E_DU,$2b,E_PD,$4e,E_PD,$44,E_PN,$4d,E_FC
    85  8c2d 00                 	!byte 0
    86                          
    87                          ; Y = A + D3 (the file's byte in one of the D_F... arrays), A = that byte (Z set if 0)
    88                          fi_at:
    89  8c2e 18                 	clc
    90  8c2f 650c               	adc d3
    91  8c31 a8                 	tay
    92  8c32 b738               	lda [a6],y
    93  8c34 29ff00             	and #$00ff
    94  8c37 60                 	rts
    95                          
    96                          ; the byte at D_x+D3 (fi_at's Y) = A
    97                          fi_st:
    98  8c38 e220               	+A8
    99  8c3a 9738               	sta [a6],y
   100  8c3c c220               	+A16
   101  8c3e 60                 	rts
   102                          
   103                          ; A = the ref_num of file index D3 in the high byte, A in the low (+0 pcount, +1 ref_num)
   104                          fi_pref:
   105  8c3f 48                 	pha
   106  8c40 a9e007             	lda #D_FREF
   107  8c43 202e8c             	jsr fi_at
   108  8c46 eb                 	xba
   109  8c47 0301               	ora 1,s
   110  8c49 7a                 	ply
   111  8c4a 60                 	rts
   112                          
   113                          ; a file number D0:D1 (from evalint) -> D3.L = its index (0-7); Bad file number if it isn't
   114                          ; 1-8. Keeps all but D3
   115                          fnum:
   116  8c4b a500               	lda d0
   117  8c4d 0502               	ora d0+2
   118  8c4f 0506               	ora d1+2
   119  8c51 d00d               	bne fi_bn
   120  8c53 a504               	lda d1
   121  8c55 3a                 	dec
   122  8c56 c90800             	cmp #8
   123  8c59 b005               	bcs fi_bn
   124  8c5b 850c               	sta d3
   125  8c5d 640e               	stz d3+2
   126  8c5f 60                 	rts
   127                          fi_bn:
   128  8c60 a920004c931c       	+ERROR E_BN
   129                          
   130                          ; [#]n at A5 -> D3 = the index of file n (not checked for being open)
   131                          fi_hashn:
   132  8c66 208d0f             	jsr peek
   133  8c69 c92300             	cmp #'#'
   134  8c6c d006               	bne @n
   135  8c6e e634d002e636       	+INC32 a5
   136                          @n:
   137  8c74 20ce7f             	jsr evalint
   138  8c77 80d2               	bra fnum
   139                          
   140                          ; [#]n at A5 -> D3 = the index of file n, which must be open (else Bad file number), and
   141                          ; D2.L = its mode (1 INPUT, 2 OUTPUT)
   142                          fileno:
   143  8c79 20668c             	jsr fi_hashn
   144                          	; fall into fmode
   145                          
   146                          ; file index D3 -> D2.L = its mode (1 INPUT, 2 OUTPUT); Bad file number if it isn't open.
   147                          ; Keeps all but D2
   148                          fmode:
   149  8c7c a9e007             	lda #D_FREF
   150  8c7f 202e8c             	jsr fi_at
   151  8c82 f0dc               	beq fi_bn
   152  8c84 a9e807             	lda #D_FMODE
   153  8c87 202e8c             	jsr fi_at
   154  8c8a 290300             	and #3
   155  8c8d 8508               	sta d2
   156  8c8f 640a               	stz d2+2
   157  8c91 60                 	rts
   158                          
   159                          ; the "#n," of PRINT # and WRITE # at A5: D_FOUT = n (a file open for output, else Bad file
   160                          ; number / Bad file mode). No # there: D_FOUT = 0 (the screen)
   161                          pfile:
   162  8c92 a0f807e220a90097...	+CLRDB D_FOUT
   163  8c9d 208d0f             	jsr peek
   164  8ca0 c92300             	cmp #'#'
   165  8ca3 d023               	bne @r
   166  8ca5 20798c             	jsr fileno
   167  8ca8 a508               	lda d2
   168  8caa c90200             	cmp #2
   169  8cad d01a               	bne fi_bm
   170  8caf a50c               	lda d3
   171  8cb1 1a                 	inc
   172  8cb2 a0f807e2209738c2...	+STDB D_FOUT
   173  8cbb 209a8d             	jsr stmtend			; a comma, or nothing (PRINT #1: a new line)
   174  8cbe f008               	beq @r
   175  8cc0 a92c008500209e0f   	+EXPECT ','
   176                          @r:
   177  8cc8 60                 	rts
   178                          fi_bm:
   179  8cc9 a922004c931c       	+ERROR E_BM
   180                          
   181                          ; the column the output is at (D_FOUT's file, or the screen's cursor) -> D0.L. Keeps the rest
   182                          outcol:
   183  8ccf a0f807b73829ff00   	+LDDB D_FOUT
   184  8cd7 f009               	beq @s
   185  8cd9 18                 	clc
   186  8cda 69ef07             	adc #D_FCOL-1
   187  8cdd a8                 	tay
   188  8cde b738               	lda [a6],y
   189  8ce0 8004               	bra @r
   190                          @s:
   191  8ce2 af14fc1b           	lda IO_CON_CURSORH
   192                          @r:
   193  8ce6 29ff00             	and #$00ff
   194  8ce9 8500               	sta d0
   195  8ceb 6402               	stz d0+2
   196  8ced 60                 	rts
   197                          
   198                          ; is the word at X (code bank, upper case, zero terminated) next at A5 (after spaces), as a
   199                          ; whole word? If so A5 goes past it and Z is set, else Z is clear. For AS, OUTPUT and
   200                          ; APPEND, which aren't keywords. Keeps D1-D7/A0-A4
   201                          isword:
   202  8cee da                 	phx
   203  8cef 208d0f             	jsr peek
   204  8cf2 fa                 	plx
   205  8cf3 a00000             	ldy #0
   206                          @l:
   207  8cf6 bd0000             	lda+2 0,x
   208  8cf9 29ff00             	and #$00ff
   209  8cfc f00f               	beq @e
   210  8cfe 8540               	sta t0
   211  8d00 b734               	lda [a5],y
   212  8d02 29ff00             	and #$00ff
   213  8d05 c540               	cmp t0
   214  8d07 d02b               	bne @no
   215  8d09 e8                 	inx
   216  8d0a c8                 	iny
   217  8d0b 80e9               	bra @l
   218                          @e:
   219  8d0d b734               	lda [a5],y			; it mustn't go on as a longer name
   220  8d0f 29ff00             	and #$00ff
   221  8d12 20f20f             	jsr cr_islab
   222  8d15 901d               	bcc @no
   223  8d17 c92400             	cmp #'$'
   224  8d1a f018               	beq @no
   225  8d1c c92500             	cmp #'%'
   226  8d1f f013               	beq @no
   227  8d21 c92600             	cmp #'&'
   228  8d24 f00e               	beq @no
   229  8d26 98                 	tya
   230  8d27 18                 	clc
   231  8d28 6534               	adc a5
   232  8d2a 8534               	sta a5
   233  8d2c 9002               	bcc +
   234  8d2e e636               	inc a5+2
   235  8d30 a90000             +	lda #0
   236  8d33 60                 	rts
   237                          @no:
   238  8d34 a90100             	lda #1
   239  8d37 60                 	rts
   240                          
   241                          w_as:
   242  8d38 415300             	!tx "AS",0
   243                          w_output:
   244  8d3b 4f555450555400     	!tx "OUTPUT",0
   245                          w_append:
   246  8d42 415050454e4400     	!tx "APPEND",0
   247                          
   248                          ; a string expression at A5 -> a counted path (up to 64 characters, else Bad file name) at
   249                          ; A1 (65 bytes). Keeps A1
   250                          getpath:
   251  8d49 d426d424           	+PUSH32 a1
   252  8d4d 20bd7f             	jsr evalstr
   253  8d50 688524688526       	+POP32 a1
   254  8d56 a08800b7388500c8...	+LDD32 D_VA+8, d0
   255  8d63 a502               	lda d0+2
   256  8d65 d02d               	bne @nm
   257  8d67 a500               	lda d0
   258  8d69 c94100             	cmp #65
   259  8d6c b026               	bcs @nm
   260  8d6e a08400b7388520c8...	+LDD32 D_VA+4, a0
   261  8d7b a600               	ldx d0
   262  8d7d a00000             	ldy #0
   263  8d80 e220               	+A8
   264  8d82 a500               	lda d0
   265  8d84 8724               	sta [a1]
   266  8d86 8a                 	txa
   267  8d87 f008               	beq @r
   268                          @l:
   269  8d89 b720               	lda [a0],y
   270  8d8b c8                 	iny
   271  8d8c 9724               	sta [a1],y
   272  8d8e ca                 	dex
   273  8d8f d0f8               	bne @l
   274                          @r:
   275  8d91 c220               	+A16
   276  8d93 60                 	rts
   277                          @nm:
   278  8d94 a928004c931c       	+ERROR E_NM
   279                          
   280                          ; at the end of a statement (nothing, : or ELSE)? Z set if so. D0 = A = the next character
   281                          stmtend:
   282  8d9a 208d0f             	jsr peek
   283  8d9d f008               	beq @r
   284  8d9f c93a00             	cmp #':'
   285  8da2 f003               	beq @r
   286  8da4 c9a200             	cmp #TK_ELSE
   287                          @r:
   288  8da7 60                 	rts
   289                          
   290                          ; MLI call A with a 2 parameter table: +1 the ref_num of file index D3, +2 a 3 byte value
   291                          ; D1 -> D1.L = that value after the call (GET_MARK, SET_MARK, GET_EOF, SET_EOF), D0.B = the
   292                          ; ProDOS error, Z set if none. Keeps all but D0-D1
   293                          fcall2:
   294  8da8 48                 	pha
   295  8da9 a90200             	lda #2
   296  8dac 203f8c             	jsr fi_pref
   297  8daf 8f000f00           	sta+3 FT
   298  8db3 a504               	lda d1
   299  8db5 8f020f00           	sta+3 FT+2
   300  8db9 a505               	lda d1+1
   301  8dbb 8f030f00           	sta+3 FT+3
   302  8dbf 68                 	pla
   303  8dc0 20a28b             	jsr mli
   304  8dc3 af020f00           	lda+3 FT+2
   305  8dc7 8504               	sta d1
   306  8dc9 af040f00           	lda+3 FT+4
   307  8dcd 29ff00             	and #$00ff
   308  8dd0 8506               	sta d1+2
   309  8dd2 a500               	lda d0
   310  8dd4 60                 	rts
   311                          
   312                          ; CREATE the path at A1 (counted) with file type D1.B and storage type D2.B ($01 a file, $0D
   313                          ; a directory), access $C3, dated now -> D0.B = the ProDOS error, Z set if none. Keeps all
   314                          ; but D0
   315                          create:
   316  8dd5 a90700             	lda #7
   317  8dd8 8f000f00           	sta+3 FT
   318  8ddc a20100             	ldx #1
   319  8ddf 20de8b             	jsr put24
   320  8de2 a504               	lda d1
   321  8de4 eb                 	xba
   322  8de5 2900ff             	and #$ff00
   323  8de8 09c300             	ora #$c3
   324  8deb 8f040f00           	sta+3 FT+4			; +4 access, +5 file_type
   325  8def a90000             	lda #0
   326  8df2 8f060f00           	sta+3 FT+6			; aux_type
   327  8df6 8f0a0f00           	sta+3 FT+10
   328  8dfa 8f0b0f00           	sta+3 FT+11			; the dates
   329  8dfe a508               	lda d2
   330  8e00 29ff00             	and #$00ff
   331  8e03 8f080f00           	sta+3 FT+8			; storage_type, +9 0
   332  8e07 a9c000             	lda #$c0
   333  8e0a 4ca28b             	jmp mli
   334                          
   335                          ; close file index D3 (if it's open) -> D0.B = the ProDOS error, Z set if none. The number
   336                          ; is free afterwards even if the CLOSE failed. Keeps all but D0
   337                          closef:
   338  8e0d 6400               	stz d0
   339  8e0f 6402               	stz d0+2
   340  8e11 a9e807             	lda #D_FMODE
   341  8e14 202e8c             	jsr fi_at
   342  8e17 a90000             	lda #0
   343  8e1a 20388c             	jsr fi_st
   344  8e1d a9e007             	lda #D_FREF
   345  8e20 202e8c             	jsr fi_at
   346  8e23 f016               	beq @r
   347  8e25 48                 	pha
   348  8e26 a90000             	lda #0
   349  8e29 20388c             	jsr fi_st
   350  8e2c 68                 	pla
   351  8e2d eb                 	xba
   352  8e2e 090100             	ora #1
   353  8e31 8f000f00           	sta+3 FT
   354  8e35 a9cc00             	lda #$cc
   355  8e38 20a28b             	jsr mli
   356                          @r:
   357  8e3b a500               	lda d0
   358  8e3d 60                 	rts
   359                          
   360                          ; close every file (RUN, NEW, CLEAR, END, LOMEM, editing the program); errors are ignored.
   361                          ; Keeps all registers
   362                          closeall:
   363  8e3e d402d400           	+PUSH32 d0
   364  8e42 d40ed40c           	+PUSH32 d3
   365  8e46 a0f807e220a90097...	+CLRDB D_FOUT
   366  8e51 a90700             	lda #7
   367  8e54 850c               	sta d3
   368  8e56 640e               	stz d3+2
   369                          @l:
   370  8e58 200d8e             	jsr closef
   371  8e5b c60c               	dec d3
   372  8e5d 10f9               	bpl @l
   373  8e5f 68850c68850e       	+POP32 d3
   374  8e65 688500688502       	+POP32 d0
   375  8e6b 60                 	rts
   376                          
   377                          ; write D2.L bytes at A0 to file index D3 (open for output), counting its column (a CR
   378                          ; makes it 0; it stops at 255). ProDOS errors are BASIC errors. Keeps all but D0
   379                          fwrite:
   380  8e6c d40ad408           	+PUSH32 d2
   381  8e70 d412d410           	+PUSH32 d4
   382  8e74 d422d420           	+PUSH32 a0
   383                          @l:
   384  8e78 a508               	lda d2
   385  8e7a 050a               	ora d2+2
   386  8e7c f07c               	beq @x
   387  8e7e a50a               	lda d2+2			; at most 32K at a time
   388  8e80 d007               	bne @big
   389  8e82 a508               	lda d2
   390  8e84 c90180             	cmp #$8001
   391  8e87 9003               	bcc @c
   392                          @big:
   393  8e89 a90080             	lda #$8000
   394                          @c:
   395  8e8c 8510               	sta d4
   396  8e8e 8f050f00           	sta+3 FT+5
   397  8e92 a90400             	lda #4
   398  8e95 203f8c             	jsr fi_pref
   399  8e98 8f000f00           	sta+3 FT
   400  8e9c a520               	lda a0
   401  8e9e 8f020f00           	sta+3 FT+2
   402  8ea2 a521               	lda a0+1
   403  8ea4 8f030f00           	sta+3 FT+3
   404  8ea8 a9cb00             	lda #$cb
   405  8eab 20a28b             	jsr mli
   406  8eae f003               	beq @ok
   407  8eb0 4ceb8b             	jmp ferr
   408                          @ok:
   409  8eb3 a9f007             	lda #D_FCOL			; the column
   410  8eb6 202e8c             	jsr fi_at
   411  8eb9 5a                 	phy
   412  8eba 8540               	sta t0
   413  8ebc a00000             	ldy #0
   414                          @cl:
   415  8ebf b720               	lda [a0],y
   416  8ec1 29ff00             	and #$00ff
   417  8ec4 c90d00             	cmp #13
   418  8ec7 d004               	bne @cn
   419  8ec9 6440               	stz t0
   420  8ecb 8009               	bra @ce
   421                          @cn:
   422  8ecd a540               	lda t0
   423  8ecf c9ff00             	cmp #$ff
   424  8ed2 f002               	beq @ce
   425  8ed4 e640               	inc t0
   426                          @ce:
   427  8ed6 c8                 	iny
   428  8ed7 c410               	cpy d4
   429  8ed9 d0e4               	bne @cl
   430  8edb 7a                 	ply
   431  8edc a540               	lda t0
   432  8ede 20388c             	jsr fi_st
   433  8ee1 18                 	clc
   434  8ee2 a520               	lda a0
   435  8ee4 6510               	adc d4
   436  8ee6 8520               	sta a0
   437  8ee8 9002               	bcc +
   438  8eea e622               	inc a0+2
   439  8eec 38                 +	sec
   440  8eed a508               	lda d2
   441  8eef e510               	sbc d4
   442  8ef1 8508               	sta d2
   443  8ef3 b083               	bcs @l
   444  8ef5 c60a               	dec d2+2
   445  8ef7 827eff             	brl @l
   446                          @x:
   447  8efa 688520688522       	+POP32 a0
   448  8f00 688510688512       	+POP32 d4
   449  8f06 68850868850a       	+POP32 d2
   450  8f0c 60                 	rts
   451                          
   452                          ; go back D0.L bytes in file index D3 (INPUT # read further than it used), and forget the
   453                          ; CR at the end of the last line (D_FMODE bit 7) -> D0.B = the ProDOS error, Z set if none.
   454                          ; Keeps all but D0-D1
   455                          fback:
   456  8f0d d402d400           	+PUSH32 d0
   457  8f11 a9cf00             	lda #$cf			; GET_MARK
   458  8f14 20a88d             	jsr fcall2
   459  8f17 d018               	bne @r
   460  8f19 38                 	sec
   461  8f1a a504               	lda d1
   462  8f1c e301               	sbc 1,s
   463  8f1e 8504               	sta d1
   464  8f20 a506               	lda d1+2
   465  8f22 e303               	sbc 3,s
   466  8f24 8506               	sta d1+2
   467  8f26 a9ce00             	lda #$ce			; SET_MARK
   468  8f29 20a88d             	jsr fcall2
   469  8f2c d003               	bne @r
   470  8f2e 20368f             	jsr fi_nocr
   471                          @r:
   472  8f31 68                 	pla
   473  8f32 68                 	pla
   474  8f33 a500               	lda d0
   475  8f35 60                 	rts
   476                          
   477                          ; clear D_FMODE bit 7 of file index D3
   478                          fi_nocr:
   479  8f36 a9e807             	lda #D_FMODE
   480  8f39 202e8c             	jsr fi_at
   481  8f3c 297f00             	and #$7f
   482  8f3f 4c388c             	jmp fi_st
   483                          
   484                          ; read the next line of file index D3 (open for INPUT: NEWLINE stops a READ at a CR) into a
   485                          ; temporary string -> A0 = the text (a zero after it), D1.L = its length, D2.L = how many
   486                          ; bytes ended it (1: a CR or a LF; 0: the end of the file). Carry set (D1 = 0) if the file
   487                          ; was already at its end. A LF right after a CR is skipped (D_FMODE bit 7 says the last line
   488                          ; ended with a CR); if a READ went past a LF, the mark goes back to just after it. Lines
   489                          ; can be up to 65535 characters (else String too long). Keeps D3-D7/A1-A4
   490                          ;   D4 the bytes in the buffer, D5 its size, D6 the bytes read, D7 the request, A4 the buffer
   491                          frdline:
   492  8f42 d412d410           	+PUSH32 d4
   493  8f46 d416d414           	+PUSH32 d5
   494  8f4a d41ad418           	+PUSH32 d6
   495  8f4e d41ed41c           	+PUSH32 d7
   496  8f52 d426d424           	+PUSH32 a1
   497  8f56 d432d430           	+PUSH32 a4
   498  8f5a a90001             	lda #256
   499  8f5d 8514               	sta d5
   500  8f5f 6416               	stz d5+2
   501  8f61 1a                 	inc
   502  8f62 8500               	sta d0
   503  8f64 6402               	stz d0+2
   504  8f66 201a7b             	jsr talloc
   505  8f69 a5208530a5228532   	+MOV32 a0, a4
   506  8f71 6410               	stz d4
   507  8f73 6412               	stz d4+2
   508  8f75 641a               	stz d6+2
   509  8f77 641e               	stz d7+2
   510                          @rd:
   511  8f79 a90400             	lda #4
   512  8f7c 203f8c             	jsr fi_pref
   513  8f7f 8f000f00           	sta+3 FT
   514  8f83 18                 	clc
   515  8f84 a530               	lda a4
   516  8f86 6510               	adc d4
   517  8f88 8f020f00           	sta+3 FT+2
   518  8f8c a532               	lda a4+2
   519  8f8e 690000             	adc #0
   520  8f91 e220               	+A8
   521  8f93 8f040f00           	sta+3 FT+4
   522  8f97 c220               	+A16
   523  8f99 38                 	sec
   524  8f9a a514               	lda d5
   525  8f9c e510               	sbc d4
   526  8f9e 851c               	sta d7				; the request
   527  8fa0 8f050f00           	sta+3 FT+5
   528  8fa4 a9ca00             	lda #$ca
   529  8fa7 20a28b             	jsr mli
   530  8faa f01c               	beq @got
   531  8fac c94c00             	cmp #$4c
   532  8faf f003               	beq @eof
   533  8fb1 4ceb8b             	jmp ferr
   534                          @eof:
   535  8fb4 6408               	stz d2				; the end of the file
   536  8fb6 640a               	stz d2+2
   537  8fb8 a510               	lda d4
   538  8fba f003               	beq +
   539  8fbc 820c01             	brl @fin
   540  8fbf 6404               +	stz d1				; nothing at all
   541  8fc1 6406               	stz d1+2
   542  8fc3 20ef90             	jsr fi_pop
   543  8fc6 38                 	sec
   544  8fc7 60                 	rts
   545                          @got:
   546  8fc8 af070f00           	lda+3 FT+7
   547  8fcc 8518               	sta d6				; the bytes read
   548  8fce a9e807             	lda #D_FMODE
   549  8fd1 202e8c             	jsr fi_at
   550  8fd4 898000             	bit #$80
   551  8fd7 f037               	beq @nsk
   552  8fd9 20368f             	jsr fi_nocr
   553  8fdc a730               	lda [a4]
   554  8fde 29ff00             	and #$00ff
   555  8fe1 c90a00             	cmp #10				; the LF of a CR LF: drop it
   556  8fe4 d02a               	bne @nsk
   557  8fe6 c618               	dec d6
   558  8fe8 c61c               	dec d7
   559  8fea a5308524a5328526   	+MOV32 a4, a1
   560  8ff2 a5308520a5328522   	+MOV32 a4, a0
   561  8ffa e620d002e622       	+INC32 a0
   562  9000 a518               	lda d6
   563  9002 8500               	sta d0
   564  9004 6402               	stz d0+2
   565  9006 205a7b             	jsr copyb
   566  9009 a518               	lda d6
   567  900b d003               	bne @nsk
   568  900d 8269ff             	brl @rd
   569                          @nsk:
   570  9010 18                 	clc				; a LF in what was read?
   571  9011 a530               	lda a4
   572  9013 6510               	adc d4
   573  9015 8520               	sta a0
   574  9017 a532               	lda a4+2
   575  9019 690000             	adc #0
   576  901c 8522               	sta a0+2
   577  901e a00000             	ldy #0
   578                          @lf:
   579  9021 c418               	cpy d6
   580  9023 b029               	bcs @nolf
   581  9025 b720               	lda [a0],y
   582  9027 29ff00             	and #$00ff
   583  902a c90a00             	cmp #10
   584  902d f003               	beq @islf
   585  902f c8                 	iny
   586  9030 80ef               	bra @lf
   587                          @islf:
   588  9032 98                 	tya				; the line ends there
   589  9033 18                 	clc
   590  9034 6510               	adc d4
   591  9036 8510               	sta d4
   592  9038 8440               	sty t0
   593  903a a518               	lda d6
   594  903c 38                 	sec
   595  903d e540               	sbc t0
   596  903f 3a                 	dec				; the bytes read after the LF: go back
   597  9040 f02f               	beq @one
   598  9042 8500               	sta d0
   599  9044 6402               	stz d0+2
   600  9046 200d8f             	jsr fback
   601  9049 f026               	beq @one
   602  904b 4ceb8b             	jmp ferr
   603                          @nolf:
   604  904e a518               	lda d6
   605  9050 f075               	beq @short
   606  9052 a418               	ldy d6
   607  9054 88                 	dey
   608  9055 b720               	lda [a0],y
   609  9057 29ff00             	and #$00ff
   610  905a c90d00             	cmp #13
   611  905d d01b               	bne @nocr
   612  905f 98                 	tya				; a CR (the NEWLINE stop)
   613  9060 18                 	clc
   614  9061 6510               	adc d4
   615  9063 8510               	sta d4
   616  9065 a9e807             	lda #D_FMODE
   617  9068 202e8c             	jsr fi_at
   618  906b 098000             	ora #$80
   619  906e 20388c             	jsr fi_st
   620                          @one:
   621  9071 a90100             	lda #1
   622  9074 8508               	sta d2
   623  9076 640a               	stz d2+2
   624  9078 8051               	bra @fin
   625                          @nocr:
   626  907a a510               	lda d4
   627  907c 18                 	clc
   628  907d 6518               	adc d6
   629  907f 8510               	sta d4
   630  9081 a518               	lda d6
   631  9083 c51c               	cmp d7
   632  9085 9040               	bcc @short			; less than asked for: the end of the file
   633  9087 a514               	lda d5				; the buffer is full: twice the size
   634  9089 c9ffff             	cmp #$ffff
   635  908c b05b               	bcs @ls
   636  908e 0a                 	asl
   637  908f 9003               	bcc +
   638  9091 a9ffff             	lda #$ffff
   639  9094 8514               +	sta d5
   640  9096 8500               	sta d0
   641  9098 6402               	stz d0+2
   642  909a e600d002e602       	+INC32 d0
   643  90a0 201a7b             	jsr talloc
   644  90a3 a5208524a5228526   	+MOV32 a0, a1
   645  90ab a5308520a5328522   	+MOV32 a4, a0
   646  90b3 a5248530a5268532   	+MOV32 a1, a4
   647  90bb a510               	lda d4
   648  90bd 8500               	sta d0
   649  90bf 6402               	stz d0+2
   650  90c1 205a7b             	jsr copyb
   651  90c4 82b2fe             	brl @rd
   652                          @short:
   653  90c7 6408               	stz d2
   654  90c9 640a               	stz d2+2
   655                          @fin:
   656  90cb a410               	ldy d4
   657  90cd a90000             	lda #0
   658  90d0 e220               	+A8
   659  90d2 9730               	sta [a4],y
   660  90d4 c220               	+A16
   661  90d6 a5308520a5328522   	+MOV32 a4, a0
   662  90de a510               	lda d4
   663  90e0 8504               	sta d1
   664  90e2 6406               	stz d1+2
   665  90e4 20ef90             	jsr fi_pop
   666  90e7 18                 	clc
   667  90e8 60                 	rts
   668                          @ls:
   669  90e9 a90c004c931c       	+ERROR E_LS
   670                          
   671                          ; frdline's end: pull what it kept (the return address is under them)
   672                          fi_pop:
   673  90ef fa                 	plx				; (this routine's return address)
   674  90f0 688530688532       	+POP32 a4
   675  90f6 688524688526       	+POP32 a1
   676  90fc 68851c68851e       	+POP32 d7
   677  9102 68851868851a       	+POP32 d6
   678  9108 688514688516       	+POP32 d5
   679  910e 688510688512       	+POP32 d4
   680  9114 da                 	phx
   681  9115 60                 	rts
   682                          
   683                          ; S -> A1 (bank 0): the space a statement just took on the stack (tsc, sbc, tcs)
   684                          fi_sa1:
   685  9116 3b                 	tsc
   686  9117 1a                 	inc
   687  9118 1a                 	inc
   688  9119 1a                 	inc				; (above this call's return address)
   689  911a 8524               	sta a1
   690  911c 6426               	stz a1+2
   691  911e 60                 	rts
   692                          
   693                          fi_sn:
   694  911f a900004c931c       	+ERROR E_SN
   695                          fi_ao:
   696  9125 a923004c931c       	+ERROR E_AO
   697                          
   698                          ; OPEN path$ FOR INPUT|OUTPUT|APPEND AS [#]n
   699                          ;   INPUT: the file must be there. OUTPUT: made if it isn't (TXT), emptied if it is.
   700                          ;   APPEND: made if it isn't, written at its end
   701                          st_open:
   702  912b 3b                 	tsc				; 66 bytes: the path
   703  912c 38                 	sec
   704  912d e94200             	sbc #66
   705  9130 1b                 	tcs
   706  9131 201691             	jsr fi_sa1
   707  9134 20498d             	jsr getpath
   708  9137 a981008500209e0f   	+EXPECT TK_FOR
   709  913f a90100             	lda #1				; the mode: 1 INPUT, 2 OUTPUT, 3 APPEND
   710  9142 8510               	sta d4
   711  9144 6412               	stz d4+2
   712  9146 208d0f             	jsr peek
   713  9149 c98400             	cmp #TK_INPUT
   714  914c d008               	bne @o
   715  914e e634d002e636       	+INC32 a5
   716  9154 8014               	bra @as
   717                          @o:
   718  9156 e610               	inc d4
   719  9158 a23b8d             	ldx #w_output
   720  915b 20ee8c             	jsr isword
   721  915e f00a               	beq @as
   722  9160 e610               	inc d4
   723  9162 a2428d             	ldx #w_append
   724  9165 20ee8c             	jsr isword
   725  9168 d0b5               	bne fi_sn
   726                          @as:
   727  916a a2388d             	ldx #w_as
   728  916d 20ee8c             	jsr isword
   729  9170 d0ad               	bne fi_sn
   730  9172 d410               	pei (d4)
   731  9174 20668c             	jsr fi_hashn
   732  9177 68                 	pla
   733  9178 8510               	sta d4
   734  917a a9e007             	lda #D_FREF
   735  917d 202e8c             	jsr fi_at
   736  9180 d0a3               	bne fi_ao
   737  9182 201691             	jsr fi_sa1
   738  9185 a510               	lda d4
   739  9187 c90100             	cmp #1
   740  918a f017               	beq @open
   741  918c a90400             	lda #$04			; OUTPUT, APPEND: make it if it isn't there (TXT)
   742  918f 8504               	sta d1
   743  9191 a90100             	lda #$01
   744  9194 8508               	sta d2
   745  9196 20d58d             	jsr create
   746  9199 f008               	beq @open
   747  919b c94700             	cmp #$47			; (it's there already)
   748  919e f003               	beq @open
   749  91a0 4ceb8b             	jmp ferr
   750                          @open:
   751  91a3 a90300             	lda #3
   752  91a6 8f000f00           	sta+3 FT
   753  91aa a20100             	ldx #1
   754  91ad 20de8b             	jsr put24			; +1 the path
   755  91b0 a90000             	lda #0
   756  91b3 8f030f00           	sta+3 FT+3
   757  91b7 a50c               	lda d3				; +4 the I/O buffer
   758  91b9 0a                 	asl
   759  91ba 0a                 	asl
   760  91bb 698017             	adc #(MLI_FBUFS >> 8) & $ffff
   761  91be 8f050f00           	sta+3 FT+5
   762  91c2 a9c800             	lda #$c8
   763  91c5 20a28b             	jsr mli
   764  91c8 f003               	beq +
   765  91ca 4ceb8b             	jmp ferr
   766  91cd af070f00           +	lda+3 FT+7			; +7 the ref_num
   767  91d1 29ff00             	and #$00ff
   768  91d4 8514               	sta d5
   769  91d6 a9e007             	lda #D_FREF
   770  91d9 202e8c             	jsr fi_at
   771  91dc a514               	lda d5
   772  91de 20388c             	jsr fi_st
   773  91e1 a9f007             	lda #D_FCOL
   774  91e4 202e8c             	jsr fi_at
   775  91e7 a90000             	lda #0
   776  91ea 20388c             	jsr fi_st
   777  91ed a9e807             	lda #D_FMODE
   778  91f0 202e8c             	jsr fi_at
   779  91f3 a510               	lda d4
   780  91f5 c90100             	cmp #1
   781  91f8 f026               	beq @in
   782  91fa a90200             	lda #2
   783  91fd 20388c             	jsr fi_st
   784  9200 6404               	stz d1
   785  9202 6406               	stz d1+2
   786  9204 a9d000             	lda #$d0			; OUTPUT: SET_EOF 0
   787  9207 a610               	ldx d4
   788  9209 e00200             	cpx #2
   789  920c f00b               	beq @set
   790  920e a9d100             	lda #$d1			; APPEND: GET_EOF, then SET_MARK there
   791  9211 20a88d             	jsr fcall2
   792  9214 d02d               	bne @cerr
   793  9216 a9ce00             	lda #$ce
   794                          @set:
   795  9219 20a88d             	jsr fcall2
   796  921c d025               	bne @cerr
   797  921e 801c               	bra @done
   798                          @in:
   799  9220 20388c             	jsr fi_st			; INPUT: NEWLINE on, at a CR
   800  9223 a90300             	lda #3
   801  9226 203f8c             	jsr fi_pref
   802  9229 8f000f00           	sta+3 FT
   803  922d a9ff0d             	lda #$0dff
   804  9230 8f020f00           	sta+3 FT+2
   805  9234 a9c900             	lda #$c9
   806  9237 20a28b             	jsr mli
   807  923a d007               	bne @cerr
   808                          @done:
   809  923c 3b                 	tsc
   810  923d 18                 	clc
   811  923e 694200             	adc #66
   812  9241 1b                 	tcs
   813  9242 60                 	rts
   814                          @cerr:
   815  9243 d400               	pei (d0)			; close it again
   816  9245 200d8e             	jsr closef
   817  9248 68                 	pla
   818  9249 8500               	sta d0
   819  924b 4ceb8b             	jmp ferr
   820                          
   821                          ; CLOSE [[#]n [, [#]n ...]]: no numbers, every file. Closing a number that isn't open is
   822                          ; nothing
   823                          st_close:
   824  924e 209a8d             	jsr stmtend
   825  9251 f01b               	beq @all
   826                          @l:
   827  9253 20668c             	jsr fi_hashn
   828  9256 200d8e             	jsr closef
   829  9259 f003               	beq +
   830  925b 4ceb8b             	jmp ferr
   831  925e 208d0f             +	jsr peek
   832  9261 c92c00             	cmp #','
   833  9264 d029               	bne @r
   834  9266 e634d002e636       	+INC32 a5
   835  926c 80e5               	bra @l
   836                          @all:
   837  926e 6410               	stz d4				; the first error
   838  9270 a90700             	lda #7
   839  9273 850c               	sta d3
   840  9275 640e               	stz d3+2
   841                          @a:
   842  9277 200d8e             	jsr closef
   843  927a f006               	beq @an
   844  927c a610               	ldx d4
   845  927e d002               	bne @an
   846  9280 8510               	sta d4
   847                          @an:
   848  9282 c60c               	dec d3
   849  9284 10f1               	bpl @a
   850  9286 a510               	lda d4
   851  9288 f005               	beq @r
   852  928a 8500               	sta d0
   853  928c 4ceb8b             	jmp ferr
   854                          @r:
   855  928f 60                 	rts
   856                          
   857                          ; WRITE [#n,] items: strings in quotes, numbers without spaces, commas between them, then
   858                          ; a CR (to file n, or the screen)
   859                          st_write:
   860  9290 20928c             	jsr pfile
   861                          @l:
   862  9293 209a8d             	jsr stmtend
   863  9296 f059               	beq @end
   864  9298 20272f             	jsr evalp
   865  929b a08000b738         	+LDD D_VA
   866  92a0 c90300             	cmp #T_STR
   867  92a3 d02b               	bne @num
   868  92a5 a92200             	lda #'"'
   869  92a8 20db0d             	jsr cr_putca
   870  92ab a08400b7388520c8...	+LDD32 D_VA+4, a0
   871  92b8 a08800b7388504c8...	+LDD32 D_VA+8, d1
   872  92c5 206a0e             	jsr putn
   873  92c8 a92200             	lda #'"'
   874  92cb 20db0d             	jsr cr_putca
   875  92ce 8006               	bra @sep
   876                          @num:
   877  92d0 20b077             	jsr numtext
   878  92d3 201f0e             	jsr puts
   879                          @sep:
   880  92d6 208d0f             	jsr peek
   881  92d9 c92c00             	cmp #','
   882  92dc f005               	beq @c
   883  92de c93b00             	cmp #';'
   884  92e1 d00e               	bne @end
   885                          @c:
   886  92e3 e634d002e636       	+INC32 a5
   887  92e9 a92c00             	lda #','
   888  92ec 20db0d             	jsr cr_putca
   889  92ef 80a2               	bra @l
   890                          @end:
   891  92f1 20d30d             	jsr crlf
   892  92f4 a0f807e220a90097...	+CLRDB D_FOUT
   893  92ff 60                 	rts
   894                          
   895                          ; [#]n of INPUT #/LINE INPUT # -> D3: a file open for INPUT (else Bad file mode), then the
   896                          ; comma
   897                          fi_infile:
   898  9300 20798c             	jsr fileno
   899  9303 a508               	lda d2
   900  9305 c90100             	cmp #1
   901  9308 f003               	beq +
   902  930a 4cc98c             	jmp fi_bm
   903  930d a92c008500209e0f   +	+EXPECT ','
   904  9315 60                 	rts
   905                          
   906                          fi_ie:
   907  9316 a927004c931c       	+ERROR E_IE
   908                          
   909                          ; INPUT #n, var [, var ...]: fields as INPUT reads them (a quoted string, or text up to a
   910                          ; comma), from as many lines as it takes: a field that ends a line without a comma after
   911                          ; it makes the next one start on a new line, and empty lines are skipped there. An empty
   912                          ; field is "" or 0; one that isn't a number for a numeric variable is a Type mismatch.
   913                          ; What's left of the last line is read by the next INPUT # (the file goes back to it)
   914                          ;   on the stack: 1,s where it is in the line (0: no line yet), 5,s the line's end,
   915                          ;   9,s the bytes that ended it, 13,s the index
   916                          st_finput:
   917  931c 200093             	jsr fi_infile
   918  931f d40e               	pei (d3+2)
   919  9321 d40c               	pei (d3)
   920  9323 a20600             	ldx #6
   921  9326 f40000             -	pea 0
   922  9329 ca                 	dex
   923  932a d0fa               	bne -
   924                          @var:
   925  932c 200039             	jsr target			; -> A1, D7
   926  932f a301               	lda 1,s
   927  9331 0303               	ora 3,s
   928  9333 f01d               	beq @rl
   929  9335 200694             	jsr fi_posa0
   930  9338 208d10             	jsr peeka0
   931  933b d04b               	bne @fld
   932  933d 200694             	jsr fi_posa0			; the end of the line: after a comma, an empty field
   933  9340 a520d002c622c620   	+DEC32 a0
   934  9348 a72029ff00         	+GETC a0
   935  934d c92c00             	cmp #','
   936  9350 f036               	beq @fld
   937                          @rl:
   938  9352 a30d               	lda 13,s
   939  9354 850c               	sta d3
   940  9356 a30f               	lda 15,s
   941  9358 850e               	sta d3+2
   942  935a 20428f             	jsr frdline			; (keeps A1, D7)
   943  935d b0b7               	bcs fi_ie
   944  935f a520               	lda a0
   945  9361 8301               	sta 1,s
   946  9363 a522               	lda a0+2
   947  9365 8303               	sta 3,s
   948  9367 18a52065048520a5...	+ADD32 d1, a0
   949  9374 a520               	lda a0
   950  9376 8305               	sta 5,s
   951  9378 a522               	lda a0+2
   952  937a 8307               	sta 7,s
   953  937c a508               	lda d2
   954  937e 8309               	sta 9,s
   955  9380 200694             	jsr fi_posa0
   956  9383 208d10             	jsr peeka0
   957  9386 f0ca               	beq @rl				; an empty line
   958                          @fld:
   959  9388 200694             	jsr fi_posa0
   960  938b 20fa30             	jsr field			; -> A0, D1, A3 after it
   961  938e a52c               	lda a3
   962  9390 8301               	sta 1,s
   963  9392 a52e               	lda a3+2
   964  9394 8303               	sta 3,s
   965  9396 a51c               	lda d7
   966  9398 c90400             	cmp #K_STR
   967  939b f00f               	beq @val
   968  939d a504               	lda d1
   969  939f 0506               	ora d1+2
   970  93a1 d009               	bne @val
   971  93a3 6400               	stz d0				; an empty field: 0
   972  93a5 6402               	stz d0+2
   973  93a7 206580             	jsr setint
   974  93aa 8005               	bra @set
   975                          @val:
   976  93ac 20a530             	jsr io_val
   977  93af d04f               	bne @tm
   978                          @set:
   979  93b1 209b3a             	jsr assign
   980  93b4 208d0f             	jsr peek
   981  93b7 c92c00             	cmp #','
   982  93ba d009               	bne @done
   983  93bc e634d002e636       	+INC32 a5
   984  93c2 8267ff             	brl @var
   985                          @done:
   986  93c5 a301               	lda 1,s				; anything left on the line? the file goes back to it
   987  93c7 0303               	ora 3,s
   988  93c9 f02e               	beq @x
   989  93cb 200694             	jsr fi_posa0
   990  93ce 208d10             	jsr peeka0
   991  93d1 f026               	beq @x
   992  93d3 38                 	sec
   993  93d4 a305               	lda 5,s
   994  93d6 e301               	sbc 1,s
   995  93d8 8500               	sta d0
   996  93da a307               	lda 7,s
   997  93dc e303               	sbc 3,s
   998  93de 8502               	sta d0+2
   999  93e0 18                 	clc
  1000  93e1 a500               	lda d0
  1001  93e3 6309               	adc 9,s
  1002  93e5 8500               	sta d0
  1003  93e7 9002               	bcc +
  1004  93e9 e602               	inc d0+2
  1005  93eb a30d               +	lda 13,s
  1006  93ed 850c               	sta d3
  1007  93ef 640e               	stz d3+2
  1008  93f1 200d8f             	jsr fback
  1009  93f4 f003               	beq @x
  1010  93f6 4ceb8b             	jmp ferr
  1011                          @x:
  1012  93f9 3b                 	tsc
  1013  93fa 18                 	clc
  1014  93fb 691000             	adc #16
  1015  93fe 1b                 	tcs
  1016  93ff 60                 	rts
  1017                          @tm:
  1018  9400 a903004c931c       	+ERROR E_TM
  1019                          
  1020                          ; A0 = st_finput's position in the line (3,s after this call's return address)
  1021                          fi_posa0:
  1022  9406 a303               	lda 3,s
  1023  9408 8520               	sta a0
  1024  940a a305               	lda 5,s
  1025  940c 8522               	sta a0+2
  1026  940e 60                 	rts
  1027                          
  1028                          ; LINE INPUT #n, var$: the next line, as it is
  1029                          st_flinput:
  1030  940f 200093             	jsr fi_infile
  1031  9412 d40c               	pei (d3)
  1032  9414 200039             	jsr target
  1033  9417 68                 	pla
  1034  9418 850c               	sta d3
  1035  941a 640e               	stz d3+2
  1036  941c a51c               	lda d7
  1037  941e c90400             	cmp #K_STR
  1038  9421 d00e               	bne @tm
  1039  9423 20428f             	jsr frdline			; (keeps A1, D7)
  1040  9426 9003               	bcc +
  1041  9428 4c1693             	jmp fi_ie
  1042                          +
  1043  942b 20d530             	jsr io_vstr
  1044  942e 4c9b3a             	jmp assign
  1045                          @tm:
  1046  9431 a903004c931c       	+ERROR E_TM
  1047                          
  1048                          ; ( [#]n ) -> D3 = the index of open file n, D2 = its mode
  1049                          fparen:
  1050  9437 a928008500209e0f   	+EXPECT '('
  1051  943f 20798c             	jsr fileno
  1052  9442 a929008500209e0f   	+EXPECT ')'
  1053  944a 60                 	rts
  1054                          
  1055                          fi_ferr:
  1056  944b 4ceb8b             	jmp ferr
  1057                          
  1058                          ; EOF(n): -1 if file n is at its end (nothing more to read), else 0
  1059                          fn_eof:
  1060  944e 203794             	jsr fparen
  1061  9451 a9d100             	lda #$d1			; GET_EOF
  1062  9454 20a88d             	jsr fcall2
  1063  9457 d0f2               	bne fi_ferr
  1064  9459 a5048510a5068512   	+MOV32 d1, d4
  1065  9461 a9cf00             	lda #$cf			; GET_MARK
  1066  9464 20a88d             	jsr fcall2
  1067  9467 d0e2               	bne fi_ferr
  1068  9469 a506c512d004a504...	+CMP32 d4, d1
  1069  9473 b075               	bcs @yes
  1070  9475 a9e807             	lda #D_FMODE			; one byte left after a line that ended with a CR: the
  1071  9478 202e8c             	jsr fi_at			; end, if it's the LF of a CR LF
  1072  947b 298000             	and #$80
  1073  947e f065               	beq @no
  1074  9480 a5048514a5068516   	+MOV32 d1, d5
  1075  9488 e604d002e606       	+INC32 d1
  1076  948e a506c512d004a504...	+CMP32 d4, d1
  1077  9498 d04b               	bne @no
  1078  949a a90400             	lda #4				; READ it (into FBYTE)
  1079  949d 203f8c             	jsr fi_pref
  1080  94a0 8f000f00           	sta+3 FT
  1081  94a4 a9e00f             	lda #FBYTE & $ffff
  1082  94a7 8f020f00           	sta+3 FT+2
  1083  94ab a90000             	lda #FBYTE >> 16
  1084  94ae 8f040f00           	sta+3 FT+4
  1085  94b2 a90100             	lda #1
  1086  94b5 8f050f00           	sta+3 FT+5
  1087  94b9 a9ca00             	lda #$ca
  1088  94bc 20a28b             	jsr mli
  1089  94bf d08a               	bne fi_ferr
  1090  94c1 afe00f00           	lda+3 FBYTE
  1091  94c5 29ff00             	and #$00ff
  1092  94c8 c90a00             	cmp #10
  1093  94cb d005               	bne @back
  1094  94cd 20368f             	jsr fi_nocr
  1095  94d0 8018               	bra @yes
  1096                          @back:
  1097  94d2 a5148504a5168506   	+MOV32 d5, d1			; not a LF: back to it
  1098  94da a9ce00             	lda #$ce
  1099  94dd 20a88d             	jsr fcall2
  1100  94e0 f003               	beq +
  1101  94e2 4ceb8b             	jmp ferr
  1102                          +
  1103                          @no:
  1104  94e5 a90000             	lda #0
  1105  94e8 8003               	bra @set
  1106                          @yes:
  1107  94ea a9ffff             	lda #$ffff
  1108                          @set:
  1109  94ed 8500               	sta d0
  1110  94ef 8502               	sta d0+2
  1111  94f1 8504               	sta d1
  1112  94f3 8506               	sta d1+2
  1113  94f5 4c6580             	jmp setint
  1114                          
  1115                          ; LOF(n): the length of file n in bytes
  1116                          fn_lof:
  1117  94f8 203794             	jsr fparen
  1118  94fb a9d100             	lda #$d1			; GET_EOF
  1119  94fe 20a88d             	jsr fcall2
  1120  9501 f003               	beq +
  1121  9503 4ceb8b             	jmp ferr
  1122  9506 6400               +	stz d0
  1123  9508 6402               	stz d0+2
  1124  950a 4c6580             	jmp setint
  1125                          
  1126                          ; MLI call D4 with a path from A5 and a 1 parameter table: +1 the path (KILL, PREFIX)
  1127                          pathop:
  1128  950d 3b                 	tsc				; 66 bytes: the path
  1129  950e 38                 	sec
  1130  950f e94200             	sbc #66
  1131  9512 1b                 	tcs
  1132  9513 201691             	jsr fi_sa1
  1133  9516 d410               	pei (d4)
  1134  9518 20498d             	jsr getpath
  1135  951b 68                 	pla
  1136  951c 8510               	sta d4
  1137  951e 207595             	jsr fi_call1x
  1138                          	; fall into fi_drop
  1139                          
  1140                          ; a statement's end: drop the 66 bytes it took on the stack (reached with a branch)
  1141                          fi_drop:
  1142  9521 3b                 	tsc
  1143  9522 18                 	clc
  1144  9523 694200             	adc #66
  1145  9526 1b                 	tcs
  1146  9527 60                 	rts
  1147                          
  1148                          ; KILL path$: delete a file (or an empty directory)
  1149                          st_kill:
  1150  9528 a9c100             	lda #$c1			; DESTROY
  1151  952b 8510               	sta d4
  1152  952d 80de               	bra pathop
  1153                          
  1154                          ; PREFIX [path$]: set the prefix (a full path, or partial: from the prefix). Alone: print it
  1155                          st_prefix:
  1156  952f 209a8d             	jsr stmtend
  1157  9532 f007               	beq @show
  1158  9534 a9c600             	lda #$c6			; SET_PREFIX
  1159  9537 8510               	sta d4
  1160  9539 80d2               	bra pathop
  1161                          @show:
  1162  953b 3b                 	tsc				; 66 bytes: the prefix
  1163  953c 38                 	sec
  1164  953d e94200             	sbc #66
  1165  9540 1b                 	tcs
  1166  9541 201691             	jsr fi_sa1
  1167  9544 a90000             	lda #0
  1168  9547 e220               	+A8
  1169  9549 8724               	sta [a1]
  1170  954b c220               	+A16
  1171  954d a9c700             	lda #$c7			; GET_PREFIX
  1172  9550 8510               	sta d4
  1173  9552 207595             	jsr fi_call1x
  1174  9555 a724               	lda [a1]
  1175  9557 29ff00             	and #$00ff
  1176  955a 8504               	sta d1
  1177  955c 6406               	stz d1+2
  1178  955e a5248520a5268522   	+MOV32 a1, a0
  1179  9566 e620d002e622       	+INC32 a0
  1180  956c 206a0e             	jsr putn
  1181  956f 20d30d             	jsr crlf
  1182  9572 4c2195             	jmp fi_drop
  1183                          
  1184                          ; the 1 parameter table with A1, MLI call D4 (errors: ferr)
  1185                          fi_call1x:
  1186  9575 a90100             	lda #1
  1187  9578 8f000f00           	sta+3 FT
  1188  957c a20100             	ldx #1
  1189  957f 20de8b             	jsr put24
  1190  9582 a510               	lda d4
  1191  9584 20a28b             	jsr mli
  1192  9587 f003               	beq +
  1193  9589 4ceb8b             	jmp ferr
  1194  958c 60                 +	rts
  1195                          
  1196                          ; NAME old$ AS new$: rename a file or directory (in the same directory)
  1197                          st_name:
  1198  958d 3b                 	tsc				; 132 bytes: the old path, the new one (+66)
  1199  958e 38                 	sec
  1200  958f e98400             	sbc #132
  1201  9592 1b                 	tcs
  1202  9593 201691             	jsr fi_sa1
  1203  9596 20498d             	jsr getpath
  1204  9599 a2388d             	ldx #w_as
  1205  959c 20ee8c             	jsr isword
  1206  959f f003               	beq +
  1207  95a1 4c1f91             	jmp fi_sn
  1208                          +
  1209  95a4 201691             	jsr fi_sa1
  1210  95a7 a524               	lda a1
  1211  95a9 18                 	clc
  1212  95aa 694200             	adc #66
  1213  95ad 8524               	sta a1
  1214  95af 20498d             	jsr getpath
  1215  95b2 a90200             	lda #2
  1216  95b5 8f000f00           	sta+3 FT
  1217  95b9 a20400             	ldx #4
  1218  95bc 20de8b             	jsr put24			; +4 the new path
  1219  95bf 201691             	jsr fi_sa1
  1220  95c2 a20100             	ldx #1
  1221  95c5 20de8b             	jsr put24			; +1 the old one
  1222  95c8 a9c200             	lda #$c2			; RENAME
  1223  95cb 20a28b             	jsr mli
  1224  95ce f003               	beq +
  1225  95d0 4ceb8b             	jmp ferr
  1226  95d3 3b                 +	tsc
  1227  95d4 18                 	clc
  1228  95d5 698400             	adc #132
  1229  95d8 1b                 	tcs
  1230  95d9 60                 	rts
  1231                          
  1232                          ; MKDIR path$: make a directory
  1233                          st_mkdir:
  1234  95da 3b                 	tsc				; 66 bytes: the path
  1235  95db 38                 	sec
  1236  95dc e94200             	sbc #66
  1237  95df 1b                 	tcs
  1238  95e0 201691             	jsr fi_sa1
  1239  95e3 20498d             	jsr getpath
  1240  95e6 a90f00             	lda #$0f			; DIR
  1241  95e9 8504               	sta d1
  1242  95eb a90d00             	lda #$0d
  1243  95ee 8508               	sta d2
  1244  95f0 20d58d             	jsr create
  1245  95f3 d003               	bne +
  1246  95f5 4c2195             	jmp fi_drop
  1247  95f8 4ceb8b             +	jmp ferr
  1248                          
  1249                          ; RMDIR path$: delete an empty directory (Path not found if it isn't a directory)
  1250                          st_rmdir:
  1251  95fb 3b                 	tsc				; 66 bytes: the path
  1252  95fc 38                 	sec
  1253  95fd e94200             	sbc #66
  1254  9600 1b                 	tcs
  1255  9601 201691             	jsr fi_sa1
  1256  9604 20498d             	jsr getpath
  1257  9607 a90a00             	lda #$0a
  1258  960a 8f000f00           	sta+3 FT
  1259  960e a20100             	ldx #1
  1260  9611 20de8b             	jsr put24
  1261  9614 a9c400             	lda #$c4			; GET_FILE_INFO
  1262  9617 20a28b             	jsr mli
  1263  961a f003               	beq +
  1264  961c 4ceb8b             	jmp ferr
  1265  961f af080f00           +	lda+3 FT+8			; the storage type
  1266  9623 29ff00             	and #$00ff
  1267  9626 c90d00             	cmp #$0d
  1268  9629 d00b               	bne @pn
  1269  962b a9c100             	lda #$c1			; DESTROY
  1270  962e 8510               	sta d4
  1271  9630 207595             	jsr fi_call1x
  1272  9633 4c2195             	jmp fi_drop
  1273                          @pn:
  1274  9636 a92c004c931c       	+ERROR E_PN
  1275                          
  1276                          ; CATALOG [path$]: as the filer's C command (the prefix's directory if no path)
  1277                          st_catalog:
  1278  963c 3b                 	tsc				; 66 bytes: the path
  1279  963d 38                 	sec
  1280  963e e94200             	sbc #66
  1281  9641 1b                 	tcs
  1282  9642 6424               	stz a1
  1283  9644 6426               	stz a1+2
  1284  9646 209a8d             	jsr stmtend
  1285  9649 f006               	beq @p
  1286  964b 201691             	jsr fi_sa1
  1287  964e 20498d             	jsr getpath
  1288                          @p:
  1289  9651 20e60d             	jsr col0
  1290  9654 a524               	lda a1
  1291  9656 a626               	ldx a1+2
  1292  9658 22201000           	jsl MLI_CATALOG
  1293  965c 29ff00             	and #$00ff
  1294  965f 8500               	sta d0
  1295  9661 6402               	stz d0+2
  1296  9663 d003               	bne +
  1297  9665 4c2195             	jmp fi_drop
  1298  9668 4ceb8b             +	jmp ferr
  1299                          
  1300                          ; FILER: the ROM filer's command line; back here when it quits
  1301                          st_filer:
  1302  966b 20e60d             	jsr col0
  1303  966e 22181000           	jsl MLI_FILER
  1304  9672 60                 	rts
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
  1315  9673 3b                 	tsc				; 132 bytes: SAVETEMP's path, then the path
  1316  9674 38                 	sec
  1317  9675 e98400             	sbc #132
  1318  9678 1b                 	tcs
  1319  9679 201691             	jsr fi_sa1
  1320  967c 203398             	jsr sv_a1p
  1321  967f 20498d             	jsr getpath
  1322  9682 201691             	jsr fi_sa1			; a final / is allowed
  1323  9685 203398             	jsr sv_a1p
  1324  9688 a724               	lda [a1]
  1325  968a 29ff00             	and #$00ff
  1326  968d c90200             	cmp #2
  1327  9690 9014               	bcc +
  1328  9692 a8                 	tay
  1329  9693 b724               	lda [a1],y
  1330  9695 29ff00             	and #$00ff
  1331  9698 c92f00             	cmp #'/'
  1332  969b d009               	bne +
  1333  969d e220               	+A8
  1334  969f a724               	lda [a1]
  1335  96a1 3a                 	dec
  1336  96a2 8724               	sta [a1]
  1337  96a4 c220               	+A16
  1338  96a6 20496b             +	jsr pklen			; D3 = the lines' length, D4 the pack's
  1339  96a9 20799b             	jsr lsroom
  1340  96ac a01c00b7388524c8...	+LDD32 D_STRTOP,a1		; the pack goes in the free memory
  1341  96b9 208a6b             	jsr packto
  1342  96bc a9fc00851ca90000...	+LDI32 $fc,d7			; BAS
  1343                          	; fall into savecommon
  1344                          
  1345                          ; (SAVE, SAVETEXT, in their 132 byte frame: SAVETEMP's path, then the path) write the D4
  1346                          ; bytes at D_STRTOP as the file, type D7: through SAVETEMP in the same directory, which
  1347                          ; is then renamed to the name (a file there before is replaced; a directory: File
  1348                          ; already exists)
  1349                          savecommon:
  1350  96c6 a90a00             	lda #$0a			; GET_FILE_INFO: not a directory
  1351  96c9 8f000f00           	sta+3 FT
  1352  96cd 201691             	jsr fi_sa1
  1353  96d0 203398             	jsr sv_a1p
  1354  96d3 a20100             	ldx #1
  1355  96d6 20de8b             	jsr put24
  1356  96d9 a9c400             	lda #$c4
  1357  96dc 20a28b             	jsr mli
  1358  96df f008               	beq @gi
  1359  96e1 c94600             	cmp #$46			; (not there is fine)
  1360  96e4 f01e               	beq @tp
  1361  96e6 4ceb8b             	jmp ferr
  1362                          @gi:
  1363  96e9 af080f00           	lda+3 FT+8
  1364  96ed 29ff00             	and #$00ff
  1365  96f0 c90d00             	cmp #$0d
  1366  96f3 f005               	beq @fe
  1367  96f5 c90f00             	cmp #$0f
  1368  96f8 d00a               	bne @tp
  1369                          @fe:
  1370  96fa a94700             	lda #$47			; a directory: File already exists
  1371  96fd 8500               	sta d0
  1372  96ff 6402               	stz d0+2
  1373  9701 4ceb8b             	jmp ferr
  1374                          @tp:
  1375  9704 201691             	jsr fi_sa1			; SAVETEMP's path: the path's directory (up to its
  1376  9707 a524               	lda a1				; last /), then the name
  1377  9709 18                 	clc
  1378  970a 694200             	adc #66
  1379  970d 8520               	sta a0
  1380  970f 6422               	stz a0+2
  1381  9711 a720               	lda [a0]
  1382  9713 29ff00             	and #$00ff
  1383  9716 a8                 	tay
  1384                          @ld:
  1385  9717 c00000             	cpy #0
  1386  971a f00d               	beq @ld2
  1387  971c b720               	lda [a0],y
  1388  971e 29ff00             	and #$00ff
  1389  9721 c92f00             	cmp #'/'
  1390  9724 f003               	beq @ld2
  1391  9726 88                 	dey
  1392  9727 80ee               	bra @ld
  1393                          @ld2:
  1394  9729 8404               	sty d1
  1395  972b 98                 	tya
  1396  972c 18                 	clc
  1397  972d 690800             	adc #8
  1398  9730 c94100             	cmp #65
  1399  9733 900a               	bcc +
  1400  9735 a94000             	lda #$40			; too long: Bad file name
  1401  9738 8500               	sta d0
  1402  973a 6402               	stz d0+2
  1403  973c 4ceb8b             	jmp ferr
  1404  973f 8508               +	sta d2
  1405  9741 a00000             	ldy #0
  1406                          @c0:
  1407  9744 c404               	cpy d1
  1408  9746 f00b               	beq @c1
  1409  9748 c8                 	iny
  1410  9749 e220               	+A8
  1411  974b b720               	lda [a0],y
  1412  974d 9724               	sta [a1],y
  1413  974f c220               	+A16
  1414  9751 80f1               	bra @c0
  1415                          @c1:
  1416  9753 a20000             	ldx #0
  1417                          @c2:
  1418  9756 e00800             	cpx #8
  1419  9759 f00d               	beq @c3
  1420  975b c8                 	iny
  1421  975c e220               	+A8
  1422  975e bd3c98             	lda savetemp,x
  1423  9761 9724               	sta [a1],y
  1424  9763 c220               	+A16
  1425  9765 e8                 	inx
  1426  9766 80ee               	bra @c2
  1427                          @c3:
  1428  9768 e220               	+A8
  1429  976a a508               	lda d2
  1430  976c 8724               	sta [a1]
  1431  976e c220               	+A16
  1432  9770 a90100             	lda #1				; DESTROY one left behind (not there is fine)
  1433  9773 8f000f00           	sta+3 FT
  1434  9777 a20100             	ldx #1
  1435  977a 20de8b             	jsr put24
  1436  977d a9c100             	lda #$c1
  1437  9780 20a28b             	jsr mli
  1438  9783 f008               	beq +
  1439  9785 c94600             	cmp #$46
  1440  9788 f003               	beq +
  1441  978a 4ceb8b             	jmp ferr
  1442  978d 201691             +	jsr fi_sa1
  1443  9790 a51c               	lda d7				; the file type
  1444  9792 8504               	sta d1
  1445  9794 6406               	stz d1+2
  1446  9796 a901008508a90000...	+LDI32 1,d2
  1447  97a0 20d58d             	jsr create
  1448  97a3 f003               	beq +
  1449  97a5 4ceb8b             	jmp ferr
  1450  97a8 201691             +	jsr fi_sa1
  1451  97ab 20b39b             	jsr lsopen
  1452  97ae d060               	bne @fail
  1453  97b0 a01c00b7388528c8...	+LDD32 D_STRTOP,a2
  1454  97bd a9cb01             	lda #$1cb			; WRITE (and CLOSE), errors back here
  1455  97c0 20e79b             	jsr lsxfer
  1456  97c3 d04b               	bne @fail
  1457  97c5 a90100             	lda #1				; DESTROY the old file (not there is fine)
  1458  97c8 8f000f00           	sta+3 FT
  1459  97cc 201691             	jsr fi_sa1
  1460  97cf 203398             	jsr sv_a1p
  1461  97d2 a20100             	ldx #1
  1462  97d5 20de8b             	jsr put24
  1463  97d8 a9c100             	lda #$c1
  1464  97db 20a28b             	jsr mli
  1465  97de f005               	beq +
  1466  97e0 c94600             	cmp #$46
  1467  97e3 d02b               	bne @fail
  1468  97e5 a90200             +	lda #2				; RENAME SAVETEMP to the name (if that fails, the
  1469  97e8 8f000f00           	sta+3 FT			; program is in SAVETEMP)
  1470  97ec 201691             	jsr fi_sa1
  1471  97ef a20100             	ldx #1
  1472  97f2 20de8b             	jsr put24
  1473  97f5 203398             	jsr sv_a1p
  1474  97f8 a20400             	ldx #4
  1475  97fb 20de8b             	jsr put24
  1476  97fe a9c200             	lda #$c2
  1477  9801 20a28b             	jsr mli
  1478  9804 f003               	beq +
  1479  9806 4ceb8b             	jmp ferr
  1480  9809 3b                 +	tsc
  1481  980a 18                 	clc
  1482  980b 698400             	adc #132
  1483  980e 1b                 	tcs
  1484  980f 60                 	rts
  1485                          @fail:
  1486  9810 201691             	jsr fi_sa1			; DESTROY SAVETEMP, then the error
  1487  9813 d402d400           	+PUSH32 d0
  1488  9817 a90100             	lda #1
  1489  981a 8f000f00           	sta+3 FT
  1490  981e a20100             	ldx #1
  1491  9821 20de8b             	jsr put24
  1492  9824 a9c100             	lda #$c1
  1493  9827 20a28b             	jsr mli
  1494  982a 688500688502       	+POP32 d0
  1495  9830 4ceb8b             	jmp ferr
  1496                          
  1497                          ; A1 += 66: from SAVETEMP's path to the path (st_save's stack frame)
  1498                          sv_a1p:
  1499  9833 a524               	lda a1
  1500  9835 18                 	clc
  1501  9836 694200             	adc #66
  1502  9839 8524               	sta a1
  1503  983b 60                 	rts
  1504                          savetemp:
  1505  983c 5341564554454d50   	!tx "SAVETEMP"
  1506                          
  1507                          ; SAVETEXT path$: the program as a text file (TXT): as LIST shows it, each line ending
  1508                          ; with a return. Saved as SAVE does (through SAVETEMP)
  1509                          st_savetext:
  1510  9844 3b                 	tsc				; (the same frame as SAVE's)
  1511  9845 38                 	sec
  1512  9846 e98400             	sbc #132
  1513  9849 1b                 	tcs
  1514  984a 201691             	jsr fi_sa1
  1515  984d 203398             	jsr sv_a1p
  1516  9850 20498d             	jsr getpath
  1517  9853 201691             	jsr fi_sa1			; a final / is allowed
  1518  9856 203398             	jsr sv_a1p
  1519  9859 a724               	lda [a1]
  1520  985b 29ff00             	and #$00ff
  1521  985e c90200             	cmp #2
  1522  9861 9014               	bcc +
  1523  9863 a8                 	tay
  1524  9864 b724               	lda [a1],y
  1525  9866 29ff00             	and #$00ff
  1526  9869 c92f00             	cmp #'/'
  1527  986c d009               	bne +
  1528  986e e220               	+A8
  1529  9870 a724               	lda [a1]
  1530  9872 3a                 	dec
  1531  9873 8724               	sta [a1]
  1532  9875 c220               	+A16
  1533  9877 200467             +	jsr mltlen			; D4 = the listing's length, with its zero
  1534  987a 20799b             	jsr lsroom
  1535  987d a01c00b7388524c8...	+LDD32 D_STRTOP,a1		; the listing goes in the free memory
  1536  988a 202867             	jsr mlistto
  1537  988d a510d002c612c610   	+DEC32 d4			; (not the zero)
  1538  9895 a01c00b7388520c8...	+LDD32 D_STRTOP,a0		; line feeds become returns
  1539  98a2 a5108540a5128542   	+MOV32 d4,t0
  1540  98aa a5400542           -	+TST32 t0
  1541  98ae f022               	beq +
  1542  98b0 a720               	lda [a0]
  1543  98b2 29ff00             	and #$00ff
  1544  98b5 c90a00             	cmp #10
  1545  98b8 d008               	bne ++
  1546  98ba e220               	+A8
  1547  98bc a90d               	lda #13
  1548  98be 8720               	sta [a0]
  1549  98c0 c220               	+A16
  1550  98c2 e620d002e622       ++	+INC32 a0
  1551  98c8 a540d002c642c640   	+DEC32 t0
  1552  98d0 80d8               	bra -
  1553  98d2 a90400851ca90000...+	+LDI32 $04,d7			; TXT
  1554  98dc 4cc696             	jmp savecommon
  1555                          
  1556                          ; LOADTEXT path$: replace the program with a text file (TXT; SAVETEXT's, or any): it's
  1557                          ; taken in a line at a time as INGEST does (numbered lines go in, blank lines are skipped;
  1558                          ; lines end with a return, a line feed or both). The variables are cleared and the files
  1559                          ; closed; a running program stops. Lines can be up to LTMAX characters (else Line too
  1560                          ; long). A file that isn't TXT: Bad file mode
  1561                          st_loadtext:
  1562  98df 3b                 	tsc				; 68 bytes: the path, then (67,s) the last line ended
  1563  98e0 38                 	sec				; with a return
  1564  98e1 e94400             	sbc #68
  1565  98e4 1b                 	tcs
  1566  98e5 201691             	jsr fi_sa1
  1567  98e8 20498d             	jsr getpath
  1568  98eb a90a00             	lda #$0a			; GET_FILE_INFO: is it a text file?
  1569  98ee 8f000f00           	sta+3 FT
  1570  98f2 a20100             	ldx #1
  1571  98f5 20de8b             	jsr put24
  1572  98f8 a9c400             	lda #$c4
  1573  98fb 20a28b             	jsr mli
  1574  98fe f003               	beq +
  1575  9900 4ceb8b             	jmp ferr
  1576  9903 af050f00           +	lda+3 FT+5
  1577  9907 29ff00             	and #$00ff
  1578  990a c90400             	cmp #$04
  1579  990d d00c               	bne @bm
  1580  990f af080f00           	lda+3 FT+8
  1581  9913 29ff00             	and #$00ff
  1582  9916 c90d00             	cmp #$0d
  1583  9919 9006               	bcc +
  1584                          @bm:
  1585  991b a922004c931c       	+ERROR E_BM
  1586  9921 201691             +	jsr fi_sa1
  1587  9924 20b39b             	jsr lsopen
  1588  9927 f003               	beq +
  1589  9929 4ceb8b             	jmp ferr
  1590  992c a514               +	lda d5
  1591  992e a0f907e2209738c2...	+STDB D_LSREF			; (an error now closes it: lsabort)
  1592  9937 a90300             	lda #3				; NEWLINE: a READ stops at $08-$0F (CR, LF ... tab)
  1593  993a 8f000f00           	sta+3 FT
  1594  993e e220               	+A8
  1595  9940 a514               	lda d5
  1596  9942 8f010f00           	sta+3 FT+1
  1597  9946 a9f8               	lda #$f8
  1598  9948 8f020f00           	sta+3 FT+2
  1599  994c a908               	lda #$08
  1600  994e 8f030f00           	sta+3 FT+3
  1601  9952 c220               	+A16
  1602  9954 a9c900             	lda #$c9
  1603  9957 20a28b             	jsr mli
  1604  995a f003               	beq +
  1605  995c 4ceb8b             	jmp ferr
  1606  995f 20920c             +	jsr do_new			; the old program goes
  1607  9962 a0d807a900009738...	+CLRD32 D_INGN
  1608  996e a0dc07a900009738...	+CLRD32 D_INGL
  1609  997a a90000             	lda #0
  1610  997d 8343               	sta 67,s
  1611                          @line:
  1612  997f 640c               	stz d3				; a line into MLI_LTBUF: its length
  1613                          @rd:
  1614  9981 a9ff07             	lda #LTMAX
  1615  9984 38                 	sec
  1616  9985 e50c               	sbc d3
  1617  9987 d006               	bne +
  1618  9989 a914004c931c       	+ERROR E_LL			; full, and no end yet
  1619  998f 8508               +	sta d2
  1620  9991 a90400             	lda #4				; READ (ingline changes D5: the ref is in D_LSREF)
  1621  9994 8f000f00           	sta+3 FT
  1622  9998 a0f907b73829ff00   	+LDDB D_LSREF
  1623  99a0 e220               	+A8
  1624  99a2 8f010f00           	sta+3 FT+1
  1625  99a6 a917               	lda #MLI_LTBUF >> 16
  1626  99a8 8f040f00           	sta+3 FT+4
  1627  99ac c220               	+A16
  1628  99ae a900a8             	lda #MLI_LTBUF & $ffff
  1629  99b1 18                 	clc
  1630  99b2 650c               	adc d3
  1631  99b4 8f020f00           	sta+3 FT+2
  1632  99b8 a508               	lda d2
  1633  99ba 8f050f00           	sta+3 FT+5
  1634  99be a9ca00             	lda #$ca
  1635  99c1 20a28b             	jsr mli
  1636  99c4 f00e               	beq @got
  1637  99c6 c94c00             	cmp #$4c
  1638  99c9 f003               	beq +
  1639  99cb 4ceb8b             	jmp ferr
  1640  99ce a50c               +	lda d3
  1641  99d0 f05f               	beq @eof			; the end, after a whole line
  1642  99d2 8036               	bra @end			; the last line, without an end
  1643                          @got:
  1644  99d4 af070f00           	lda+3 FT+7
  1645  99d8 18                 	clc
  1646  99d9 650c               	adc d3
  1647  99db 850c               	sta d3
  1648  99dd aa                 	tax
  1649  99de ca                 	dex
  1650  99df bf00a817           	lda+3 MLI_LTBUF,x		; what it stopped at
  1651  99e3 29ff00             	and #$00ff
  1652  99e6 c90d00             	cmp #13
  1653  99e9 f016               	beq @cr
  1654  99eb c90a00             	cmp #10
  1655  99ee d091               	bne @rd				; a tab or the like (or the end of the file): read on
  1656  99f0 c60c               	dec d3				; a line feed: right after a return it ends nothing
  1657  99f2 a343               	lda 67,s
  1658  99f4 f014               	beq @end
  1659  99f6 a90000             	lda #0
  1660  99f9 8343               	sta 67,s
  1661  99fb a50c               	lda d3
  1662  99fd f080               	beq @line
  1663  99ff 8009               	bra @end
  1664                          @cr:
  1665  9a01 c60c               	dec d3
  1666  9a03 a90100             	lda #1
  1667  9a06 8343               	sta 67,s
  1668  9a08 8005               	bra @end1
  1669                          @end:
  1670  9a0a a90000             	lda #0
  1671  9a0d 8343               	sta 67,s
  1672                          @end1:
  1673  9a0f a60c               	ldx d3
  1674  9a11 e220               	+A8
  1675  9a13 a900               	lda #0
  1676  9a15 9f00a817           	sta+3 MLI_LTBUF,x
  1677  9a19 c220               	+A16
  1678  9a1b a0dc07             	ldy #D_INGL
  1679  9a1e 20126a             	jsr pk_incd
  1680  9a21 a900a88528a91700...	+LDI32 MLI_LTBUF,a2
  1681  9a2b 209c68             	jsr ingline
  1682  9a2e 824eff             	brl @line
  1683                          @eof:
  1684  9a31 a0f907b73829ff00   	+LDDB D_LSREF
  1685  9a39 8514               	sta d5
  1686  9a3b 6416               	stz d5+2
  1687  9a3d a90000             	lda #0
  1688  9a40 a0f907e2209738c2...	+STDB D_LSREF
  1689  9a49 208b9c             	jsr lsclose
  1690  9a4c f003               	beq +
  1691  9a4e 4ceb8b             	jmp ferr
  1692  9a51 20216a             +	jsr pk_clr
  1693  9a54 3b                 	tsc
  1694  9a55 18                 	clc
  1695  9a56 694400             	adc #68
  1696  9a59 1b                 	tcs
  1697  9a5a 4c3704             	jmp ready
  1698                          
  1699                          ; an error stopped LOADTEXT while it had its file open: close it
  1700                          lsabort:
  1701  9a5d a0f907b73829ff00   	+LDDB D_LSREF
  1702  9a65 f013               	beq +
  1703  9a67 8514               	sta d5
  1704  9a69 6416               	stz d5+2
  1705  9a6b a90000             	lda #0
  1706  9a6e a0f907e2209738c2...	+STDB D_LSREF
  1707  9a77 208b9c             	jsr lsclose
  1708  9a7a 60                 +	rts
  1709                          
  1710                          ; LOAD path$: replace the program with a BAS file SAVE made (as UNPACK: the variables are
  1711                          ; cleared and the files closed; a running program stops). A file of another type is a Bad
  1712                          ; file mode
  1713                          st_load:
  1714  9a7b 3b                 	tsc				; 66 bytes: the path
  1715  9a7c 38                 	sec
  1716  9a7d e94200             	sbc #66
  1717  9a80 1b                 	tcs
  1718  9a81 201691             	jsr fi_sa1
  1719  9a84 20498d             	jsr getpath
  1720  9a87 a90a00             	lda #$0a			; GET_FILE_INFO: is it a BAS file?
  1721  9a8a 8f000f00           	sta+3 FT
  1722  9a8e a20100             	ldx #1
  1723  9a91 20de8b             	jsr put24
  1724  9a94 a9c400             	lda #$c4
  1725  9a97 20a28b             	jsr mli
  1726  9a9a f003               	beq +
  1727  9a9c 4ceb8b             	jmp ferr
  1728  9a9f af050f00           +	lda+3 FT+5
  1729  9aa3 29ff00             	and #$00ff
  1730  9aa6 c9fc00             	cmp #$fc
  1731  9aa9 f006               	beq +
  1732  9aab a922004c931c       	+ERROR E_BM
  1733  9ab1 201691             +	jsr fi_sa1
  1734  9ab4 20b39b             	jsr lsopen
  1735  9ab7 f003               	beq +
  1736  9ab9 4ceb8b             	jmp ferr
  1737  9abc a90200             +	lda #2				; GET_EOF: its length -> D4
  1738  9abf 8f000f00           	sta+3 FT
  1739  9ac3 a514               	lda d5
  1740  9ac5 e220               	+A8
  1741  9ac7 8f010f00           	sta+3 FT+1
  1742  9acb c220               	+A16
  1743  9acd a9d100             	lda #$d1
  1744  9ad0 20a28b             	jsr mli
  1745  9ad3 f003               	beq +
  1746  9ad5 828800             	brl @ce
  1747  9ad8 af020f00           +	lda+3 FT+2
  1748  9adc 8510               	sta d4
  1749  9ade af040f00           	lda+3 FT+4
  1750  9ae2 29ff00             	and #$00ff
  1751  9ae5 8512               	sta d4+2
  1752  9ae7 a02000b7388540c8...	+LDD32 D_TMPPTR,t0		; room for it in the free memory?
  1753  9af4 a01c00b7388544c8...	+LDD32 D_STRTOP,t1
  1754  9b01 38a540e5448540a5...	+SUB32 t1,t0
  1755  9b0e a542c512d004a540...	+CMP32 d4,t0
  1756  9b18 9056               	bcc @om
  1757  9b1a a01c00b7388528c8...	+LDD32 D_STRTOP,a2
  1758  9b27 a9ca00             	lda #$ca			; READ
  1759  9b2a 20e79b             	jsr lsxfer
  1760  9b2d f003               	beq +
  1761  9b2f 4ceb8b             	jmp ferr
  1762  9b32 a01c00b7388528c8...+	+LDD32 D_STRTOP,a2
  1763  9b3f a528851ca52a851e   	+MOV32 a2,d7
  1764  9b47 18a51c6510851ca5...	+ADD32 d4,d7			; (the pack can't go past what was read)
  1765  9b54 3b                 	tsc
  1766  9b55 18                 	clc
  1767  9b56 694200             	adc #66
  1768  9b59 1b                 	tcs
  1769  9b5a 20316c             	jsr unpackfrom
  1770  9b5d 4c3704             	jmp ready
  1771                          @ce:
  1772  9b60 d402d400           	+PUSH32 d0			; an error with the file open: close it first
  1773  9b64 208b9c             	jsr lsclose
  1774  9b67 688500688502       	+POP32 d0
  1775  9b6d 4ceb8b             	jmp ferr
  1776                          @om:
  1777  9b70 208b9c             	jsr lsclose
  1778  9b73 a901004c931c       	+ERROR E_OM
  1779                          
  1780                          ; is there room for D4.L bytes in the free memory (from D_STRTOP up to the temporary
  1781                          ; strings)? Out of memory if not
  1782                          lsroom:
  1783  9b79 a02000b7388540c8...	+LDD32 D_TMPPTR,t0
  1784  9b86 a01c00b7388544c8...	+LDD32 D_STRTOP,t1
  1785  9b93 38a540e5448540a5...	+SUB32 t1,t0
  1786  9ba0 a542c512d004a540...	+CMP32 d4,t0
  1787  9baa b006               	bcs +
  1788  9bac a901004c931c       	+ERROR E_OM
  1789  9bb2 60                 +	rts
  1790                          
  1791                          ; OPEN the counted path at A1 with the LOAD/SAVE I/O buffer -> D5 = the ref_num, D0 = the
  1792                          ; error (Z set if none)
  1793                          lsopen:
  1794  9bb3 a90300             	lda #3
  1795  9bb6 8f000f00           	sta+3 FT
  1796  9bba a20100             	ldx #1
  1797  9bbd 20de8b             	jsr put24
  1798  9bc0 a900a48524a91700...	+LDI32 MLI_LSBUF,a1
  1799  9bca a20400             	ldx #4
  1800  9bcd 20de8b             	jsr put24
  1801  9bd0 a9c800             	lda #$c8
  1802  9bd3 20a28b             	jsr mli
  1803  9bd6 d00e               	bne +
  1804  9bd8 af070f00           	lda+3 FT+7
  1805  9bdc 29ff00             	and #$00ff
  1806  9bdf 8514               	sta d5
  1807  9be1 6416               	stz d5+2
  1808  9be3 a90000             	lda #0
  1809  9be6 60                 +	rts
  1810                          
  1811                          ; READ (A = $CA) or WRITE ($CB) D4.L bytes at A2 with ref_num D5, 32K at a time, then CLOSE
  1812                          ; -> D0 = the CLOSE's error, Z set if none. Another ProDOS error (or a READ that comes up
  1813                          ; short) closes the file and is a BASIC error, or with bit 8 of A set, comes back in D0 (Z
  1814                          ; clear). Keeps D4/D5/A2
  1815                          lsxfer:
  1816  9be7 8518               	sta d6
  1817  9be9 d412d410           	+PUSH32 d4
  1818  9bed a528852ca52a852e   	+MOV32 a2,a3
  1819                          @l:
  1820  9bf5 a5100512           	+TST32 d4
  1821  9bf9 d003               	bne +
  1822  9bfb 828700             	brl @c
  1823  9bfe a512               +	lda d4+2
  1824  9c00 d007               	bne @big
  1825  9c02 a510               	lda d4
  1826  9c04 c90080             	cmp #$8000
  1827  9c07 9003               	bcc @n
  1828                          @big:
  1829  9c09 a90080             	lda #$8000
  1830                          @n:
  1831  9c0c 8508               	sta d2				; this piece
  1832  9c0e a90400             	lda #4
  1833  9c11 8f000f00           	sta+3 FT
  1834  9c15 a514               	lda d5
  1835  9c17 e220               	+A8
  1836  9c19 8f010f00           	sta+3 FT+1
  1837  9c1d c220               	+A16
  1838  9c1f a52c8524a52e8526   	+MOV32 a3,a1
  1839  9c27 a20200             	ldx #2
  1840  9c2a 20de8b             	jsr put24
  1841  9c2d a508               	lda d2
  1842  9c2f 8f050f00           	sta+3 FT+5
  1843  9c33 a518               	lda d6
  1844  9c35 20a28b             	jsr mli
  1845  9c38 d02b               	bne @e
  1846  9c3a af070f00           	lda+3 FT+7
  1847  9c3e f01e               	beq @eof
  1848  9c40 8508               	sta d2
  1849  9c42 18                 	clc
  1850  9c43 652c               	adc a3
  1851  9c45 852c               	sta a3
  1852  9c47 a52e               	lda a3+2
  1853  9c49 690000             	adc #0
  1854  9c4c 852e               	sta a3+2
  1855  9c4e 38                 	sec
  1856  9c4f a510               	lda d4
  1857  9c51 e508               	sbc d2
  1858  9c53 8510               	sta d4
  1859  9c55 a512               	lda d4+2
  1860  9c57 e90000             	sbc #0
  1861  9c5a 8512               	sta d4+2
  1862  9c5c 8097               	bra @l
  1863                          @eof:
  1864  9c5e a94c00             	lda #$4c			; (shorter than it said)
  1865  9c61 8500               	sta d0
  1866  9c63 6402               	stz d0+2
  1867                          @e:
  1868  9c65 d402d400           	+PUSH32 d0
  1869  9c69 208b9c             	jsr lsclose
  1870  9c6c 688500688502       	+POP32 d0
  1871  9c72 a518               	lda d6
  1872  9c74 290001             	and #$0100
  1873  9c77 d003               	bne +
  1874  9c79 4ceb8b             	jmp ferr
  1875  9c7c 688510688512       +	+POP32 d4
  1876  9c82 a500               	lda d0
  1877  9c84 60                 	rts
  1878                          @c:
  1879  9c85 688510688512       	+POP32 d4
  1880                          	; fall into lsclose
  1881                          
  1882                          ; CLOSE ref_num D5 -> D0 = the error, Z set if none
  1883                          lsclose:
  1884  9c8b a90100             	lda #1
  1885  9c8e 8f000f00           	sta+3 FT
  1886  9c92 a514               	lda d5
  1887  9c94 e220               	+A8
  1888  9c96 8f010f00           	sta+3 FT+1
  1889  9c9a c220               	+A16
  1890  9c9c a9cc00             	lda #$cc
  1891  9c9f 4ca28b             	jmp mli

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
    11  9ca2 205742             	jsr textback			; (in a graphics mode the text wouldn't show)
    12  9ca5 20619f             	jsr pgstart
    13  9ca8 208d0f             	jsr peek
    14  9cab f00f               	beq @manual
    15  9cad a500               	lda d0
    16  9caf 29ff00             	and #$00ff
    17  9cb2 c93a00             	cmp #':'
    18  9cb5 f005               	beq @manual
    19  9cb7 c9a200             	cmp #TK_ELSE
    20  9cba d00d               	bne @topic
    21                          @manual:
    22  9cbc a9f0548520a91c00...	+LDI32 manual, a0
    23  9cc6 4c6a9f             	jmp pager
    24                          @topic:
    25                          	; the topic: a keyword (a token) or a word
    26  9cc9 18a5386980018524...	+LEAD D_WORD, a1
    27  9cd8 a500               	lda d0
    28  9cda 29ff00             	and #$00ff
    29  9cdd c98000             	cmp #$80
    30  9ce0 9032               	bcc @word
    31  9ce2 e634d002e636       	+INC32 a5
    32  9ce8 c9ff00             	cmp #TK_EXT
    33  9ceb d012               	bne @tk
    34  9ced a73429ff00         	+GETC a5
    35  9cf2 8500               	sta d0
    36  9cf4 e634d002e636       	+INC32 a5
    37  9cfa 20419f             	jsr kwname2
    38  9cfd 8003               	bra @cp
    39                          @tk:
    40  9cff 20369f             	jsr kwname
    41                          @cp:
    42  9d02 a00000             	ldy #0
    43  9d05 e220               	+A8
    44                          @cpl:
    45  9d07 b720               	lda [a0],y
    46  9d09 9724               	sta [a1],y
    47  9d0b f003               	beq @cpe
    48  9d0d c8                 	iny
    49  9d0e 80f7               	bra @cpl
    50                          @cpe:
    51  9d10 c220               	+A16
    52  9d12 8062               	bra @find
    53                          @word:
    54  9d14 a73429ff00         	+GETC a5
    55  9d19 8500               	sta d0
    56  9d1b c92400             	cmp #'$'
    57  9d1e f014               	beq @wc
    58  9d20 c92500             	cmp #'%'
    59  9d23 f00f               	beq @wc
    60  9d25 c92600             	cmp #'&'
    61  9d28 f00a               	beq @wc
    62  9d2a 20ed0f             	jsr islabel
    63  9d2d b03f               	bcs @we
    64  9d2f a500               	lda d0
    65  9d31 29ff00             	and #$00ff
    66                          @wc:
    67  9d34 c96100             	cmp #'a'
    68  9d37 9008               	bcc @wu
    69  9d39 c97b00             	cmp #'z'+1
    70  9d3c b003               	bcs @wu
    71  9d3e e91f00             	sbc #$20-1			; (carry clear)
    72                          @wu:
    73  9d41 e220               	+A8
    74  9d43 8724               	sta [a1]
    75  9d45 c220               	+A16
    76  9d47 e624d002e626       	+INC32 a1
    77  9d4d e634d002e636       	+INC32 a5
    78  9d53 18a53869a8018520...	+LEAD D_WORD+40, a0
    79  9d62 a526c522d004a524...	+CMP32 a0, a1
    80  9d6c 90a6               	bcc @word
    81                          @we:
    82  9d6e e220               	+A8
    83  9d70 a900               	lda #0
    84  9d72 8724               	sta [a1]
    85  9d74 c220               	+A16
    86                          @find:
    87  9d76 a5348520a5368522   	+MOV32 a5, a0			; whatever else is on the statement (HELP FNX: FN)
    88  9d7e 20fe0f             	jsr skipstmt
    89  9d81 a5208534a5228536   	+MOV32 a0, a5
    90  9d89 18a5386980018520...	+LEAD D_WORD, a0
    91  9d98 a72029ff00         	+GETC a0
    92  9d9d f068               	beq @none
    93  9d9f a9fb9e8524a91d00...	+LEAC hp_kws, a1
    94  9da9 20239f             	jsr strsame
    95  9dac d003               	bne +
    96  9dae 82b300             	brl @list
    97                          +
    98                          	; the help table: names, an empty name, the text
    99  9db1 a9161a8528a91c00...	+LDI32 helptab, a2
   100                          @l:
   101  9dbb 20049f             	jsr hp_a2b
   102  9dbe f047               	beq @none			; the end of the table
   103  9dc0 640c               	stz d3				; matched
   104                          @n:
   105  9dc2 20049f             	jsr hp_a2b
   106  9dc5 f026               	beq @ne
   107  9dc7 18a5386980018520...	+LEAD D_WORD, a0
   108  9dd6 a5288524a52a8526   	+MOV32 a2, a1
   109  9dde 20239f             	jsr strsame
   110  9de1 d005               	bne @ns
   111  9de3 a90100             	lda #1
   112  9de6 850c               	sta d3
   113                          @ns:
   114  9de8 200a9f             	jsr hp_skip
   115  9deb 80d5               	bra @n
   116                          @ne:
   117  9ded e628d002e62a       	+INC32 a2			; the text
   118  9df3 a50c               	lda d3
   119  9df5 d005               	bne @show
   120  9df7 200a9f             	jsr hp_skip
   121  9dfa 80bf               	bra @l
   122                          @show:
   123  9dfc a5288520a52a8522   	+MOV32 a2, a0
   124  9e04 4c6a9f             	jmp pager
   125                          @none:
   126  9e07 20f00d             	jsr pstr
   127  9e0a 4e6f2068656c7020...	!tx "No help for ",0
   128  9e17 18a5386980018520...	+LEAD D_WORD, a0
   129  9e26 201f0e             	jsr puts
   130  9e29 20f00d             	jsr pstr
   131  9e2c 2e2048454c50204b...	!tx ". HELP KEYWORDS lists what there is, HELP the manual.",13,0
   132  9e63 60                 	rts
   133                          @list:
   134                          	; HELP KEYWORDS: every name in the help table, in columns
   135  9e64 20f00d             	jsr pstr
   136  9e67 48454c5020697320...	!tx "HELP is there for these (HELP name):",13,0
   137  9e8d a9161a8528a91c00...	+LDI32 helptab, a2
   138  9e97 6410               	stz d4				; column
   139  9e99 a24200             	ldx #66				; the last column a name can start in
   140  9e9c 20189f             	jsr hp_vm9
   141  9e9f f003               	beq +
   142  9ea1 a21a00             	ldx #26
   143  9ea4 861c               +	stx d7
   144                          @ll:
   145  9ea6 20049f             	jsr hp_a2b
   146  9ea9 f04d               	beq @le
   147                          @ln:
   148  9eab 20049f             	jsr hp_a2b
   149  9eae f03d               	beq @lt
   150  9eb0 a5288520a52a8522   	+MOV32 a2, a0
   151  9eb8 a51c               	lda d7				; a new row?
   152  9eba c510               	cmp d4
   153  9ebc b005               	bcs @lp
   154  9ebe 20d30d             	jsr crlf
   155  9ec1 6410               	stz d4
   156                          @lp:
   157  9ec3 201f0e             	jsr puts
   158                          @lsk:
   159  9ec6 e610               	inc d4
   160  9ec8 20049f             	jsr hp_a2b
   161  9ecb 08                 	php
   162  9ecc e628d002e62a       	+INC32 a2
   163  9ed2 28                 	plp
   164  9ed3 d0f1               	bne @lsk
   165                          @lpad:
   166  9ed5 a510               	lda d4				; to the next 13 column stop
   167                          @lm:
   168  9ed7 c90d00             	cmp #13
   169  9eda 9005               	bcc @lr
   170  9edc e90d00             	sbc #13
   171  9edf 80f6               	bra @lm
   172                          @lr:
   173  9ee1 c90000             	cmp #0
   174  9ee4 f0c5               	beq @ln
   175  9ee6 20d80d             	jsr space
   176  9ee9 e610               	inc d4
   177  9eeb 80e8               	bra @lpad
   178                          @lt:
   179  9eed e628d002e62a       	+INC32 a2			; skip the text
   180  9ef3 200a9f             	jsr hp_skip
   181  9ef6 80ae               	bra @ll
   182                          @le:
   183  9ef8 4cd30d             	jmp crlf
   184                          
   185                          hp_kws:
   186  9efb 4b4559574f524453...	!tx "KEYWORDS",0
   187                          
   188                          ; A = the byte at A2 (Z set if it's 0)
   189                          hp_a2b:
   190  9f04 a728               	lda [a2]
   191  9f06 29ff00             	and #$00ff
   192  9f09 60                 	rts
   193                          
   194                          ; move A2 past the zero that ends the string at A2
   195                          hp_skip:
   196  9f0a a728               	lda [a2]
   197  9f0c e628d002e62a       	+INC32 a2
   198  9f12 29ff00             	and #$00ff
   199  9f15 d0f3               	bne hp_skip
   200  9f17 60                 	rts
   201                          
   202                          ; Z set if IO_VIDMODE is 9 (80 columns)
   203                          hp_vm9:
   204  9f18 e220               	+A8
   205  9f1a af20fc1b           	lda IO_VIDMODE
   206  9f1e c909               	cmp #9
   207  9f20 c220               	+A16
   208  9f22 60                 	rts
   209                          
   210                          ; are the zero terminated strings at A0 and A1 the same? Z set if so. keeps A2
   211                          ; (A0 and A1 are kept too)
   212                          strsame:
   213  9f23 a00000             	ldy #0
   214  9f26 e220               	+A8
   215                          @l:
   216  9f28 b720               	lda [a0],y
   217  9f2a d724               	cmp [a1],y
   218  9f2c d005               	bne @r
   219  9f2e c8                 	iny
   220  9f2f c900               	cmp #0
   221  9f31 d0f5               	bne @l
   222                          @r:
   223  9f33 c220               	+A16
   224  9f35 60                 	rts
   225                          
   226                          ; the name of token D0 -> A0
   227                          kwname:
   228  9f36 a500               	lda d0
   229  9f38 297f00             	and #$7f
   230  9f3b aa                 	tax
   231  9f3c a06b14             	ldy #kwtab
   232  9f3f 800a               	bra hp_kwn
   233                          ; the name of two byte token D0 (the TX_ number) -> A0
   234                          kwname2:
   235  9f41 a500               	lda d0
   236  9f43 291f00             	and #$1f
   237  9f46 3a                 	dec
   238  9f47 aa                 	tax
   239  9f48 a07c13             	ldy #kwtab2
   240                          ; A0 = the address of string X (from 0) of the table at Y (in the code bank)
   241                          hp_kwn:
   242  9f4b ca                 	dex
   243  9f4c 300b               	bmi @d
   244                          @s:
   245  9f4e b90000             	lda+2 0,y
   246  9f51 c8                 	iny
   247  9f52 29ff00             	and #$00ff
   248  9f55 d0f7               	bne @s
   249  9f57 80f2               	bra hp_kwn
   250                          @d:
   251  9f59 8420               	sty a0
   252  9f5b a91d00             	lda #CB >> 16
   253  9f5e 8522               	sta a0+2
   254  9f60 60                 	rts
   255                          
   256                          ; the pager: start counting rows (D_PGROW) for a new piece of text
   257                          pgstart:
   258  9f61 a90000             	lda #0
   259  9f64 a064079738         	+STD D_PGROW
   260  9f69 60                 	rts
   261                          
   262                          ; print the text at A0 (lines end with 10, the text with 0), word wrapped to the screen
   263                          ; width (a long line's next lines keep its indent), stopping every screenful for a key:
   264                          ; space goes on, anything else stops
   265                          pager:
   266  9f6a a5208528a522852a   	+MOV32 a0, a2
   267  9f72 a24f00             	ldx #79				; the width we fill (one less than the screen's)
   268  9f75 20189f             	jsr hp_vm9
   269  9f78 f003               	beq +
   270  9f7a a22700             	ldx #39
   271  9f7d 8614               +	stx d5
   272                          @line:
   273  9f7f 20049f             	jsr hp_a2b
   274  9f82 d001               	bne +
   275  9f84 60                 	rts
   276                          +
   277                          	; the indent
   278  9f85 6410               	stz d4
   279                          @in:
   280  9f87 20049f             	jsr hp_a2b
   281  9f8a c92000             	cmp #' '
   282  9f8d d00a               	bne @ie
   283  9f8f e628d002e62a       	+INC32 a2
   284  9f95 e610               	inc d4
   285  9f97 80ee               	bra @in
   286                          @ie:
   287  9f99 a514               	lda d5
   288  9f9b 4a                 	lsr
   289  9f9c c510               	cmp d4				; at most half the width
   290  9f9e b002               	bcs @is
   291  9fa0 8510               	sta d4
   292                          @is:
   293  9fa2 a510               	lda d4
   294  9fa4 850c               	sta d3				; column
   295  9fa6 203ca0             	jsr @indent
   296                          @w:
   297                          	; spaces before the next word
   298  9fa9 6404               	stz d1
   299                          @sp:
   300  9fab 20049f             	jsr hp_a2b
   301  9fae c92000             	cmp #' '
   302  9fb1 d00a               	bne @wl
   303  9fb3 e628d002e62a       	+INC32 a2
   304  9fb9 e604               	inc d1
   305  9fbb 80ee               	bra @sp
   306                          @wl:
   307                          	; the word's length
   308  9fbd a00000             	ldy #0
   309                          @wlc:
   310  9fc0 b728               	lda [a2],y
   311  9fc2 29ff00             	and #$00ff
   312  9fc5 f00d               	beq @wle
   313  9fc7 c90a00             	cmp #10
   314  9fca f008               	beq @wle
   315  9fcc c92000             	cmp #' '
   316  9fcf f003               	beq @wle
   317  9fd1 c8                 	iny
   318  9fd2 80ec               	bra @wlc
   319                          @wle:
   320  9fd4 8408               	sty d2
   321  9fd6 98                 	tya
   322  9fd7 f04c               	beq @eol			; the end of the line
   323  9fd9 18                 	clc
   324  9fda 650c               	adc d3
   325  9fdc 6504               	adc d1
   326  9fde c514               	cmp d5
   327  9fe0 f016               	beq @fit
   328  9fe2 9014               	bcc @fit
   329  9fe4 a50c               	lda d3				; doesn't fit: on the next line (unless it's the first word)
   330  9fe6 c510               	cmp d4
   331  9fe8 f00e               	beq @fit
   332  9fea 204ca0             	jsr @nl
   333  9fed 304c               	bmi @stop
   334  9fef a510               	lda d4
   335  9ff1 850c               	sta d3
   336  9ff3 203ca0             	jsr @indent
   337  9ff6 6404               	stz d1
   338                          @fit:
   339  9ff8 a50c               	lda d3
   340  9ffa 18                 	clc
   341  9ffb 6504               	adc d1
   342  9ffd 850c               	sta d3
   343                          @fs:
   344  9fff a504               	lda d1
   345  a001 f007               	beq @fw
   346  a003 c604               	dec d1
   347  a005 20d80d             	jsr space
   348  a008 80f5               	bra @fs
   349                          @fw:
   350  a00a a50c               	lda d3
   351  a00c 18                 	clc
   352  a00d 6508               	adc d2
   353  a00f 850c               	sta d3
   354                          @fc:
   355  a011 20049f             	jsr hp_a2b
   356  a014 8500               	sta d0
   357  a016 e628d002e62a       	+INC32 a2
   358  a01c 20360d             	jsr putc
   359  a01f c608               	dec d2
   360  a021 d0ee               	bne @fc
   361  a023 8084               	bra @w
   362                          @eol:
   363  a025 20049f             	jsr hp_a2b
   364  a028 c90a00             	cmp #10
   365  a02b d006               	bne @el
   366  a02d e628d002e62a       	+INC32 a2
   367                          @el:
   368  a033 204ca0             	jsr @nl
   369  a036 3003               	bmi @stop
   370  a038 8244ff             	brl @line
   371                          @stop:
   372  a03b 60                 	rts
   373                          ; the indent: D4 spaces
   374                          @indent:
   375  a03c a510               	lda d4
   376  a03e 8500               	sta d0
   377                          @ii:
   378  a040 a500               	lda d0
   379  a042 f007               	beq @ir
   380  a044 c600               	dec d0
   381  a046 20d80d             	jsr space
   382  a049 80f5               	bra @ii
   383                          @ir:
   384  a04b 60                 	rts
   385                          ; a new line, and a pause when the screen is full. N set if the reader wants to stop
   386                          @nl:
   387  a04c 20d30d             	jsr crlf
   388  a04f a90100             	lda #1
   389  a052 8500               	sta d0
   390  a054 6402               	stz d0+2
   391                          	; (falls into pgrows)
   392                          
   393                          ; D0 more rows have been printed: pause if that fills the screen. N set (D0 = -1) if
   394                          ; the reader wants to stop. keeps D1-D7/A0-A6
   395                          pgrows:
   396  a056 a06407b738         	+LDD D_PGROW
   397  a05b 18                 	clc
   398  a05c 6500               	adc d0
   399  a05e 9738               	sta [a6],y
   400  a060 a22100             	ldx #33				; rows before a pause
   401  a063 20189f             	jsr hp_vm9
   402  a066 f003               	beq +
   403  a068 a21000             	ldx #16
   404  a06b a06407b738         +	+LDD D_PGROW			; (doesn't change X)
   405  a070 8600               	stx d0
   406  a072 c500               	cmp d0
   407  a074 9047               	bcc pg_ok
   408  a076 a90000             	lda #0
   409  a079 9738               	sta [a6],y
   410                          ; "-- press space for more --": N set (D0 = -1) if a key other than space was pressed
   411                          pgpause:
   412  a07b d422d420           	+PUSH32 a0
   413  a07f a9cda08520a91d00...	+LEAC pg_more, a0
   414  a089 201f0e             	jsr puts
   415  a08c 20cf0e             	jsr getkey
   416  a08f d400               	pei (d0)
   417  a091 a9cda08520a91d00...	+LEAC pg_more, a0		; rub the prompt out
   418                          @rub:
   419  a09b a72029ff00         	+GETC a0
   420  a0a0 f00b               	beq @rd
   421  a0a2 20f00d             	jsr pstr
   422  a0a5 08200800           	!tx 8," ",8,0
   423  a0a9 e620               	inc a0
   424  a0ab 80ee               	bra @rub
   425                          @rd:
   426  a0ad fa                 	plx
   427  a0ae 688520688522       	+POP32 a0
   428  a0b4 8a                 	txa
   429  a0b5 29ff00             	and #$00ff
   430  a0b8 c92000             	cmp #' '
   431  a0bb d008               	bne pg_no
   432                          pg_ok:
   433  a0bd 6400               	stz d0
   434  a0bf 6402               	stz d0+2
   435  a0c1 a90000             	lda #0
   436  a0c4 60                 	rts
   437                          pg_no:
   438  a0c5 a9ffff             	lda #$ffff
   439  a0c8 8500               	sta d0
   440  a0ca 8502               	sta d0+2
   441  a0cc 60                 	rts
   442                          pg_more:
   443  a0cd 2d2d207072657373...	!tx "-- press space for more --",0

; ******** Source: b816.a
    35                          	; HELP
    36                          
    37                          codeend
    38                          !if codeend > $10000 {
    39                          	!error "the code doesn't fit in bank $1D"
    40                          }
