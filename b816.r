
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
    41                          
    42                          FP_INIT = IO+$40	; FP commands: bit 6 = 0 FACC / 1 FARG, $20 = 80 bit
    43                          FP_MUL = IO+$42
    44                          FP_DIV = IO+$43
    45                          FP_ADD = IO+$44
    46                          FP_SUB = IO+$45
    47                          FP_LN = IO+$46
    48                          FP_ILOAD = IO+$47
    49                          FP_EXP = IO+$49
    50                          FP_SIN = IO+$4a
    51                          FP_COS = IO+$4b
    52                          FP_TAN = IO+$4c
    53                          FP_ATN = IO+$4d
    54                          FP_POW = IO+$4e
    55                          FP_CMP = IO+$4f
    56                          FP_FROMA = IO+$50
    57                          FP_TOA = IO+$51
    58                          FP_FUNC = IO+$52	; low bits: 0 log10 1 sqrt 2 abs 3 neg 4 floor 5 ceil 6 trunc 7 round 8 asin 9 acos
    59                          FP_CLASS = IO+$53	; FPCOND: 1 zero, 2 negative, $10 NaN, $20 infinite
    60                          FP_ISAVEC = IO+$54	; to FPINT, FPCOND $20 if out of range
    61                          FP_TOAF = IO+$55	; fixed point text, low bits = decimals
    62                          FP_TOAE = IO+$56	; exponent text
    63                          FPCOND = $1bfcbf
    64                          FPASCII = $1bfcc0
    65                          FPINT = $1bfcd8
    66                          FPACC = $1bfce0
    67                          FPARG = $1bfcf0
    68                          X = $20	; extended (80 bit) operation on FACC
    69                          XA = $60	; extended operation on FARG
    70                          
    71                          BRKKEY = 26	; Ctrl-Z stops a program (Ctrl-C belongs to tconsole)
    72                          DEF_LOMEM = $10000
    73                          DEF_HIMEM = $16ffff
    74                          RAMTOP = $180000	; video memory starts here
    75                          X1CEND = $200000	; the end of memory (UNPACK can read the ROM too)
    76                          
    77                          ; ---------------------------------------------------------------- internal variables (at LOMEM, A6)
    78                          
    79                          D_MAGIC = 0
    80                          D_LOMEM = 4	; where this block was set up (checked by the warm start)
    81                          D_HIMEM = 8	; HIMEM as given (last usable byte)
    82                          D_MEMTOP = 12	; HIMEM+1, even: the variable table grows down from here
    83                          D_PRGEND = 16	; the zero word that ends the program
    84                          D_VARBOT = 20	; bottom of the variable table
    85                          D_STRBOT = 24	; string heap: start
    86                          D_STRTOP = 28	; string heap: next free byte
    87                          D_TMPPTR = 32	; temporary strings: grow down from VARBOT, reset every statement
    88                          D_GARBAGE = 36	; bytes of dead strings in the heap
    89                          D_CURLIN = 40	; line being run (D_DIRBUF for a direct command)
    90                          D_STMT = 44	; start of the statement being run
    91                          D_CSP = 48	; control stack pointer (grows down)
    92                          D_DATLIN = 52	; READ position: line,
    93                          D_DATPTR = 56	; and text pointer
    94                          D_CONTLIN = 60	; CONT: line,
    95                          D_CONTPTR = 64	; and text pointer (0 = can't continue)
    96                          D_GCROOT = 68	; garbage collection: one more string pointer to update
    97                          D_FORVAR = 72	; FOR: variable address
    98                          D_INSAVE = 76	; INPUT: start of the statement, to redo it
    99                          D_SWDEFP = 80	; SWITCH: DEFAULT text pointer (0 = none),
   100                          D_SWDEFL = 84	; and line
   101                          D_SLIF = 88	; .b running the THEN part of a one line IF
   102                          D_TRACE = 89	; .b TRON
   103                          D_DATIN = 90	; .b READ: 0 = find a DATA statement, 1 = at its first item, 2 = after an item
   104                          D_FORKIND = 92	; .w FOR: variable kind
   105                          D_NAMELEN = 94	; .w name just parsed
   106                          D_NAME = 96	; 32 bytes
   107                          D_VA = 128	; value accumulator (16 bytes)
   108                          D_VB = 144	; left operand
   109                          D_VC = 160	; scratch value
   110                          D_VZERO = 176	; 16 zero bytes: the value of a missing array element
   111                          D_SWVAL = 192	; SWITCH value
   112                          D_FORLIM = 208	; FOR limit
   113                          D_FORSTEP = 224	; FOR step
   114                          D_WORK = 240	; 8 bytes
   115                          D_NUMBUF = 256	; 64 bytes: number to text
   116                          D_SCRATCH = 320	; 64 bytes: text to number
   117                          D_WORD = 384	; 64 bytes: keyword being crunched
   118                          D_GARG = 448	; 8 longs: graphics statement arguments
   119                          D_GCNT = 480	; .w how many
   120                          D_GRCOLOR = 482	; .w GRCOLOR
   121                          D_GW = 484	; .w screen width in pixels
   122                          D_GH = 486	; .w height
   123                          D_GROW = 488	; .w bytes per row
   124                          D_GDEEP = 490	; .b 1 = 4096 colors (2 bytes per pixel)
   125                          D_INBUF = 512	; 256 bytes: input line
   126                          D_ONERR = 1800	; ON ERROR GOTO line
   127                          D_ERRLIN = 1804	; the line (pointer) of the last trapped error
   128                          D_ERRSTMT = 1808	; and its statement
   129                          D_FNFRAME = 1812	; the innermost FN call's parameters (0 = none)
   130                          D_UFMT = 1816	; PRINT USING: the format,
   131                          D_UFLEN = 1820	; its length,
   132                          D_UPOS = 1824	; where we are in it
   133                          D_ERRNUM = 1828	; ERR
   134                          D_ERRLINE = 1832	; ERL
   135                          D_ERRCODE = 1836	; .w the error (our number)
   136                          D_ONERRF = 1838	; .b ON ERROR is set
   137                          D_INERR = 1839	; .b running an error handler
   138                          D_UNL = 1840	; .b PRINT USING: no new line at the end
   139                          D_UTYPE = 1841	; .b field: 1 number, 2 !, 3 \ \, 4 &
   140                          D_UBEF = 1842	; .w positions before the point
   141                          D_UDIG = 1844	; .w # positions before the point
   142                          D_UDEC = 1846	; .w digits after the point
   143                          D_UPT = 1848	; .b there is a point
   144                          D_UCOMMA = 1849	; .b commas
   145                          D_UPLUS = 1850	; .b leading +
   146                          D_UTRAIL = 1851	; .b trailing sign: 1 -, 2 +
   147                          D_USTAR = 1852	; .b ** fill
   148                          D_UDOLLAR = 1853	; .b $
   149                          D_UEXP = 1854	; .b ^^^^
   150                          D_UWID = 1856	; .w \ \ width
   151                          D_RNEW = 1860	; RENUM: new first number,
   152                          D_RFROM = 1864	; from this old line,
   153                          D_RSTEP = 1868	; step
   154                          D_LBLCNT = 1872	; .w labels in the cache
   155                          D_LBLOK = 1874	; .b 0 = no cache, 1 = all labels in it, 2 = too many for it
   156                          D_STMTSP = 1876	; the stack pointer each statement starts with
   157                          D_TMPBASE = 1880	; temporary strings start here (0 = at VARBOT)
   158                          D_GCFLOOR = 1884	; garbage collection leaves the heap below this alone (0 = none)
   159                          D_CALLFR = 1888	; the innermost multi-line FN/PROC call's frame (0 = none)
   160                          D_PGROW = 1892	; .w HELP's pager: rows since the last pause
   161                          D_GRAD = 1894	; .b drawing a gradient: pset works out each pixel's color
   162                          D_GDX = 1896	; gradient: the change along x (fixed point, 4096 = 1)
   163                          D_GDY = 1898	; .w and along y
   164                          D_GMIN = 1924	; the value at the start color (64 bits)
   165                          D_GRANGE = 1932	; from there to the end color (64 bits)
   166                          D_ECX = 1940	; big ellipses: the middle x (a float, 10 bytes),
   167                          D_ECY = 1952	; the middle y,
   168                          D_EA = 1964	; half the width,
   169                          D_EB = 1976	; half the height,
   170                          D_ET = 1988	; and a scratch value
   171                          D_OUTPTR = 2000	; when not 0, putc writes here instead (MLIST)
   172                          D_INGP = 2004	; INGEST: where it is in the text,
   173                          D_INGN = 2008	; lines taken in,
   174                          D_INGL = 2012	; and the text line it's on
   175                          D_FREF = 2016	; 8 bytes: files #1-#8: the ProDOS ref_num (0 = not open)
   176                          D_FMODE = 2024	; 8 bytes: 0 closed, 1 INPUT, 2 OUTPUT or APPEND; bit 7 (INPUT):
   177                          					; the last line ended with a CR (a LF next is skipped)
   178                          D_FCOL = 2032	; 8 bytes: the column PRINT # is at in each file (stops at 255)
   179                          D_FOUT = 2040	; .b putc writes to this file (1-8; PRINT #, WRITE #), 0 = screen
   180                          					; (2041-2047 free)
   181                          D_GSHIFT = 1908	; .w shift that brings the range under 65536
   182                          D_GRNG16 = 1910	; .w the range shifted
   183                          D_GC1 = 1912	; 3 bytes: the start color's red, green, blue
   184                          D_GDR = 1916	; .w end - start: red
   185                          D_GDG = 1918	; .w green
   186                          D_GDB = 1920	; .w blue
   187                          D_NODITHER = 1922	; .b DITHER 0 (zero, the start: gradients are dithered)
   188                          D_CRUNCH = 768	; 512 bytes: crunched program line
   189                          D_DIRBUF = 1280	; a direct command as a line: length, $ffff, text, then a zero word
   190                          D_CSTBOT = 2048	; control stack
   191                          D_CSTTOP = 10240
   192                          D_LBLTAB = 10240	; label cache: LBLMAX entries of LB_SIZE
   193                          D_SIZE = 16384	; the program starts here
   194                          
   195                          ; label cache entries (built when a label is first looked up, dropped when the program
   196                          ; or the variables are cleared)
   197                          LB_NAME = 0	; the name, in the program text (after the *)
   198                          LB_LINE = 4	; the line it starts
   199                          LB_HASH = 8	; .w
   200                          LB_LEN = 10	; .w
   201                          LB_SIZE = 12
   202                          LBLMAX = (D_SIZE-D_LBLTAB)/LB_SIZE
   203                          
   204                          MAXLINE = 500	; crunched line length limit
   205                          
   206                          ; an FN call's parameters, on the stack: entries are laid out like variables
   207                          FN_PREV = 0	; the call outside this one
   208                          FN_CNT = 4	; .w parameters
   209                          FN_KIND = 6	; .w the function's kind
   210                          FN_CALLER = 8	; the caller's text pointer
   211                          FN_EXPR = 12	; the definition's expression
   212                          FN_ENT = 16
   213                          FN_ESIZE = 56	; size.l, kind.b, namelen.b, name (32), data (16)
   214                          FN_MAX = 8
   215                          FN_SIZE = FN_ENT+FN_MAX*FN_ESIZE
   216                          
   217                          ; a program line: length.w (whole line, even), number.l, the crunched text, a zero
   218                          LNUM = 2	; offset of the line number
   219                          LH = 6	; offset of the text
   220                          DIRECT = $ffffffff	; the line number of a direct command
   221                          
   222                          ; values: a 16 byte block. +0 type.w, +4 data: int64 (hi.l, lo.l), 80 bit float (Intel
   223                          ; byte order, 10 bytes), or string (pointer.l, length.l)
   224                          T_INT = 1
   225                          T_FLT = 2
   226                          T_STR = 3
   227                          
   228                          ; variable kinds (the suffix): %, &, none, $. Bit 7 set = array
   229                          K_INT = 1	; 32 bit integer (4 bytes)
   230                          K_LONG = 2	; 64 bit integer (8 bytes)
   231                          K_FLT = 3	; 80 bit float (10 bytes)
   232                          K_STR = 4	; string descriptor: pointer.l, length.l (8 bytes)
   233                          
   234                          ; variable table entry: size.l, kind.b, namelen.b, name (padded to even), data
   235                          ; array data: ndims.w, count.l * ndims, elements
   236                          ; string heap block: owner.l (the descriptor), length.l, the characters (padded to even)
   237                          
   238                          ; control stack frames
   239                          FRAME = 52
   240                          F_FOR = 1
   241                          F_GOSUB = 2
   242                          F_WHILE = 3
   243                          F_REPEAT = 4
   244                          F_CALL = 5	; a multi-line FN/PROC is running (RETURN, NEXT, FOR stop here)
   245                          FR_TYPE = 0	; .w
   246                          FR_KIND = 2	; .w FOR: variable kind
   247                          FR_VAR = 4	; FOR: variable address
   248                          FR_LINE = 8
   249                          FR_TEXT = 12
   250                          FR_LIMIT = 16	; FOR: limit value (16)
   251                          FR_STEP = 32	; FOR: step value (16)
   252                          FR_SLIF = 48	; .b
   253                          
   254                          ; operators for binop
   255                          OP_ADD = 1
   256                          OP_SUB = 2
   257                          OP_MUL = 3
   258                          OP_DIV = 4
   259                          OP_IDIV = 5
   260                          OP_MOD = 6
   261                          OP_POW = 7
   262                          OP_AND = 8
   263                          OP_OR = 9
   264                          OP_XOR = 10
   265                          OP_REL = 16	; relational: OP_REL + mask of 1 = equal, 2 = less, 4 = greater
   266                          OP_EQ = OP_REL+1
   267                          OP_LT = OP_REL+2
   268                          OP_LE = OP_REL+3
   269                          OP_GT = OP_REL+4
   270                          OP_GE = OP_REL+5
   271                          OP_NE = OP_REL+6
   272                          
   273                          ; error numbers (index into errmsgs)
   274                          E_SN = 0	; syntax
   275                          E_OM = 1	; out of memory
   276                          E_US = 2	; undefined statement (line)
   277                          E_TM = 3	; type mismatch
   278                          E_OV = 4	; overflow
   279                          E_DZ = 5	; division by zero
   280                          E_FC = 6	; illegal function call
   281                          E_NF = 7	; NEXT without FOR
   282                          E_RG = 8	; RETURN without GOSUB
   283                          E_OD = 9	; out of data
   284                          E_BS = 10	; bad subscript
   285                          E_DD = 11	; redimensioned array
   286                          E_LS = 12	; string too long
   287                          E_CN = 13	; can't continue
   288                          E_ST = 14	; formula too complex
   289                          E_WW = 15	; WEND without WHILE
   290                          E_UR = 16	; UNTIL without REPEAT
   291                          E_WH = 17	; WHILE without WEND
   292                          E_IF = 18	; IF without ENDIF
   293                          E_SW = 19	; SWITCH without ENDSWITCH
   294                          E_LL = 20	; line too long
   295                          E_UF = 21	; undefined function
   296                          E_RW = 22	; RESUME without error
   297                          E_UP = 23	; unprintable error (ERROR n with a number BASIC doesn't use)
   298                          E_ID = 24	; illegal direct
   299                          E_UL = 25	; undefined label
   300                          E_AN = 26	; array not dimensioned
   301                          E_DF = 27	; DEF without END FN/END PROC
   302                          E_EF = 28	; END FN without RETURN
   303                          E_EP = 29	; END PROC without PROC
   304                          E_NP = 30	; not a packed program (or a damaged one)
   305                          E_PV = 31	; packed by a different version of BASIC
   306                          E_BN = 32	; bad file number (not 1-8, or not open)
   307                          E_FNF = 33	; file not found
   308                          E_BM = 34	; bad file mode (INPUT # from an output file, ...)
   309                          E_AO = 35	; file already open
   310                          E_IO = 36	; device I/O error (and any other ProDOS error)
   311                          E_FE = 37	; file already exists
   312                          E_DK = 38	; disk full
   313                          E_IE = 39	; input past end
   314                          E_NM = 40	; bad file name
   315                          E_TF = 41	; too many files
   316                          E_DU = 42	; device unavailable
   317                          E_PD = 43	; permission denied
   318                          E_PN = 44	; path not found
   319                          E_LAST = 44	; the last error number
   320                          
   321                          ; ---------------------------------------------------------------- tokens
   322                          
   323                          TK_END = $80	; statements, in the order of stmttab
   324                          TK_FOR = $81
   325                          TK_NEXT = $82
   326                          TK_DATA = $83
   327                          TK_INPUT = $84
   328                          TK_DIM = $85
   329                          TK_READ = $86
   330                          TK_LET = $87
   331                          TK_GOTO = $88
   332                          TK_RUN = $89
   333                          TK_IF = $8a
   334                          TK_RESTORE = $8b
   335                          TK_GOSUB = $8c
   336                          TK_RETURN = $8d
   337                          TK_REM = $8e
   338                          TK_STOP = $8f
   339                          TK_ON = $90
   340                          TK_POKE = $91
   341                          TK_PRINT = $92
   342                          TK_CONT = $93
   343                          TK_LIST = $94
   344                          TK_CLEAR = $95
   345                          TK_NEW = $96
   346                          TK_CLS = $97
   347                          TK_LOCATE = $98
   348                          TK_COLOR = $99
   349                          TK_WHILE = $9a
   350                          TK_WEND = $9b
   351                          TK_REPEAT = $9c
   352                          TK_UNTIL = $9d
   353                          TK_SWITCH = $9e
   354                          TK_CASE = $9f
   355                          TK_DEFAULT = $a0
   356                          TK_ENDSWITCH = $a1
   357                          TK_ELSE = $a2
   358                          TK_ENDIF = $a3
   359                          TK_CALL = $a4
   360                          TK_MONITOR = $a5
   361                          TK_BYE = $a6
   362                          TK_DELETE = $a7
   363                          TK_RANDOMIZE = $a8
   364                          TK_TRON = $a9
   365                          TK_TROFF = $aa
   366                          TK_LINE = $ab
   367                          TK_APOS = $ac	; ' (a REM)
   368                          TK_LOMEM = $ad
   369                          TK_HIMEM = $ae
   370                          TK_GR = $af
   371                          TK_TEXT = $b0
   372                          TK_GRCLS = $b1
   373                          TK_PLOT = $b2
   374                          TK_GRCOLOR = $b3
   375                          TK_RECTANGLE = $b4
   376                          TK_CIRCLE = $b5
   377                          TK_FILLRECT = $b6
   378                          TK_FILLCIRCLE = $b7
   379                          TK_DEF = $b8
   380                          TK_SWAP = $b9
   381                          TK_RENUM = $ba
   382                          TK_RESUME = $bb
   383                          TK_ERROR = $bc
   384                          TK_ELSEIF = $bd
   385                          TK_LABELS = $be
   386                          TK_ARRAYS = $bf
   387                          TK_PROC = $c0
   388                          TK_LASTST = $c0	; last statement token
   389                          TK_THEN = $c1	; other keywords
   390                          TK_TO = $c2
   391                          TK_STEP = $c3
   392                          TK_AND = $c4
   393                          TK_OR = $c5
   394                          TK_XOR = $c6
   395                          TK_NOT = $c7
   396                          TK_MOD = $c8
   397                          TK_TAB = $c9
   398                          TK_SPC = $ca
   399                          TK_USING = $cb
   400                          TK_FN = $cc
   401                          TK_FIRSTFN = $cd	; functions, in the order of fntab
   402                          TK_EXT = $ff	; a two byte token: $ff, then TX_... (1-31, so it never
   403                          					; looks like another token, a quote, a colon or an end of line)
   404                          TX_TIMEGET = 1	; the statement
   405                          TX_FIRSTFN = 2	; then functions, in the order of fntab2
   406                          TX_LASTFN = 11
   407                          TX_HELP = 12	; a statement
   408                          TX_PACK = 13	; a statement
   409                          TX_UNPACK = 14	; a statement
   410                          TX_GRADRECT = 15	; a statement
   411                          TX_GRADCIRCLE = 16	; a statement
   412                          TX_DITHER = 17	; a statement
   413                          TX_DRAWTEXT = 18	; a statement
   414                          TX_TEXTWIDTH = 19	; a function
   415                          TX_MLIST = 20	; a statement
   416                          TX_INGEST = 21	; a statement
   417                          TX_OPEN = 22	; statements: files (OPEN ... RMDIR, in the order of fsttab)
   418                          TX_CLOSE = 23
   419                          TX_WRITE = 24
   420                          TX_KILL = 25
   421                          TX_NAME = 26
   422                          TX_PREFIX = 27
   423                          TX_CATALOG = 28
   424                          TX_FILER = 29
   425                          TX_MKDIR = 30
   426                          TX_RMDIR = 31
   427                          
   428                          ; PACK/UNPACK: a packed program starts with "IMLBPROG", then this (change it whenever
   429                          ; keywords are renumbered, so a pack from an older BASIC isn't misread), the length of
   430                          ; the lines and their checksum, then the lines as they are stored
   431                          PACKVER = 1
   432                          PK_HDR = 20	; header size
   433                          TK_MID = TK_FIRSTFN+27
   434                          TK_EOF = $f7
   435                          TK_LOF = $f8
   436                          TK_SAVE = $f9	; statements after the functions (newstmt checks for them)
   437                          TK_LOAD = $fa
   438                          TK_LASTFN = $f8
   439                          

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
     2                          font = $1c0000 + $e600
     3                          fontend = $1c0000 + $e9c0
     4                          helptab = $1c0000 + $1a16
     5                          dataend = $1c0000 + $e9c0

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
    34  018f 203803             	jsr setup
    35  0192 20588b             	jsr mliclose0			; (files left open before a reset)
    36  0195 20790c             	jsr do_new
    37  0198 20b903             	jsr banner
    38  019b 4c1e04             	jmp ready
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
    55  01c8 20a702             	jsr checkprog			; the program could have been changed from outside
    56  01cb f02a               	beq @same
    57  01cd 20d70d             	jsr pstr
    58  01d0 50726f6772616d20...	!tx "Program changed: variables cleared",13,0
    59  01f4 20990c             	jsr clear_all
    60                          @same:
    61  01f7 a05207e220a90097...	+CLRDB D_LBLOK
    62  0202 a04000             	ldy #D_CONTPTR
    63  0205 204602             	jsr cr_sty0
    64  0208 201e02             	jsr cr_cspinit
    65  020b 20b903             	jsr banner
    66  020e 4c1e04             	jmp ready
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
   126  0264 b03d               	bcs @no
   127  0266 a53ac90100d005a5...	+CMPI32 DEF_LOMEM, a6
   128  0272 902f               	bcc @no
   129  0274 a53ac91700d005a5...	+CMPI32 RAMTOP-D_SIZE, a6
   130  0280 b021               	bcs @no
   131  0282 a738               	lda [a6]
   132  0284 c9494d             	cmp #MAGIC_LO
   133  0287 d019               	bne @r
   134  0289 a00200             	ldy #D_MAGIC+2
   135  028c b738               	lda [a6],y
   136  028e c94c36             	cmp #MAGIC_HI
   137  0291 d00f               	bne @r
   138  0293 a00400             	ldy #D_LOMEM
   139  0296 b738               	lda [a6],y
   140  0298 c538               	cmp a6
   141  029a d006               	bne @r
   142  029c c8                 	iny
   143  029d c8                 	iny
   144  029e b738               	lda [a6],y
   145  02a0 c53a               	cmp a6+2
   146                          @r:
   147  02a2 60                 	rts
   148                          @no:
   149  02a3 a90100             	lda #1				; clear Z
   150  02a6 60                 	rts
   151                          
   152                          ; walk the program: Z set if it's intact and ends at D_PRGEND. Otherwise it's cut off at
   153                          ; the first bad line (or emptied), D_PRGEND is updated and Z is clear
   154                          checkprog:
   155  02a7 18a5386900408520...	+LEAD D_SIZE, a0
   156  02b6 640c640e           	+CLR32 d3			; the next line number must be at least this
   157                          @l:
   158  02ba a720               	lda [a0]
   159  02bc f05f               	beq @end
   160  02be 858e               	sta cr_t
   161  02c0 4a                 	lsr
   162  02c1 b055               	bcs @bad
   163  02c3 a58e               	lda cr_t
   164  02c5 c90700             	cmp #LH+1
   165  02c8 904e               	bcc @bad
   166  02ca a00200             	ldy #LNUM
   167  02cd b720               	lda [a0],y
   168  02cf 8504               	sta d1
   169  02d1 c8                 	iny
   170  02d2 c8                 	iny
   171  02d3 b720               	lda [a0],y
   172  02d5 8506               	sta d1+2
   173  02d7 2504               	and d1
   174  02d9 c9ffff             	cmp #$ffff			; DIRECT
   175  02dc f03a               	beq @bad
   176  02de a506c50ed004a504...	+CMP32 d3, d1
   177  02e8 902e               	bcc @bad
   178  02ea a504850ca506850e   	+MOV32 d1, d3
   179  02f2 e60cd002e60e       	+INC32 d3
   180  02f8 18                 	clc
   181  02f9 a520               	lda a0
   182  02fb 658e               	adc cr_t
   183  02fd 8524               	sta a1
   184  02ff a522               	lda a0+2
   185  0301 690000             	adc #0
   186  0304 8526               	sta a1+2
   187  0306 a22400             	ldx #a1
   188  0309 205002             	jsr cr_cmpmt
   189  030c b00a               	bcs @bad
   190  030e a5248520a5268522   	+MOV32 a1, a0
   191  0316 80a2               	bra @l
   192                          @bad:
   193  0318 a90000             	lda #0
   194  031b 8720               	sta [a0]
   195                          @end:
   196  031d a01000             	ldy #D_PRGEND
   197  0320 b738               	lda [a6],y
   198  0322 c520               	cmp a0
   199  0324 d008               	bne @ch
   200  0326 c8                 	iny
   201  0327 c8                 	iny
   202  0328 b738               	lda [a6],y
   203  032a c522               	cmp a0+2
   204  032c f009               	beq @r
   205                          @ch:
   206  032e a01000             	ldy #D_PRGEND
   207  0331 203002             	jsr cr_puta0
   208  0334 a90100             	lda #1				; changed: clear Z
   209                          @r:
   210  0337 60                 	rts
   211                          
   212                          ; set up an empty block at A6 with HIMEM D0
   213                          setup:
   214  0338 201102             	jsr cr_setbptr
   215  033b a9494d             	lda #MAGIC_LO
   216  033e 8738               	sta [a6]
   217  0340 a00200             	ldy #D_MAGIC+2
   218  0343 a94c36             	lda #MAGIC_HI
   219  0346 9738               	sta [a6],y
   220  0348 a00400             	ldy #D_LOMEM
   221  034b a538               	lda a6
   222  034d 9738               	sta [a6],y
   223  034f c8                 	iny
   224  0350 c8                 	iny
   225  0351 a53a               	lda a6+2
   226  0353 9738               	sta [a6],y
   227  0355 a00800a5009738c8...	+STD32 d0, D_HIMEM
   228  0362 e600d002e602       	+INC32 d0
   229  0368 a500               	lda d0
   230  036a 29feff             	and #$fffe
   231  036d 8500               	sta d0
   232  036f a00c00a5009738c8...	+STD32 d0, D_MEMTOP
   233  037c a05900e220a90097...	+CLRDB D_TRACE
   234  0387 a9ff0f             	lda #$fff			; white in every mode
   235  038a a0e2019738         	+STD D_GRCOLOR
   236  038f a08207e220a90097...	+CLRDB D_NODITHER		; gradients dithered
   237  039a a0e007             	ldy #D_FREF			; no files open (D_FREF ... D_FOUT)
   238  039d a90000             	lda #0
   239  03a0 9738               -	sta [a6],y
   240  03a2 c8                 	iny
   241  03a3 c8                 	iny
   242  03a4 c00008             	cpy #D_FREF+32
   243  03a7 d0f7               	bne -
   244  03a9 a0b000             	ldy #D_VZERO
   245  03ac a90000             	lda #0
   246  03af 9738               -	sta [a6],y
   247  03b1 c8                 	iny
   248  03b2 c8                 	iny
   249  03b3 c0c000             	cpy #D_VZERO+16
   250  03b6 d0f7               	bne -
   251  03b8 60                 	rts
   252                          
   253                          banner:
   254  03b9 20d70d             	jsr pstr
   255  03bc 494d4c2042415349...	!tx "IML BASIC 65816 1.0",13,0
   256  03d1 20e803             	jsr fre
   257  03d4 20b00e             	jsr pint
   258  03d7 20d70d             	jsr pstr
   259  03da 2062797465732066...	!tx " bytes free",13,0
   260  03e7 60                 	rts
   261                          
   262                          ; free bytes in D0:D1 (as an int64)
   263                          fre:
   264  03e8 a02000             	ldy #D_TMPPTR
   265  03eb b738               	lda [a6],y
   266  03ed 8504               	sta d1
   267  03ef c8                 	iny
   268  03f0 c8                 	iny
   269  03f1 b738               	lda [a6],y
   270  03f3 8506               	sta d1+2
   271  03f5 a01c00             	ldy #D_STRTOP
   272  03f8 38                 	sec
   273  03f9 a504               	lda d1
   274  03fb f738               	sbc [a6],y
   275  03fd 8504               	sta d1
   276  03ff c8                 	iny
   277  0400 c8                 	iny
   278  0401 a506               	lda d1+2
   279  0403 f738               	sbc [a6],y
   280  0405 8506               	sta d1+2
   281  0407 a02400             	ldy #D_GARBAGE
   282  040a 18                 	clc
   283  040b a504               	lda d1
   284  040d 7738               	adc [a6],y
   285  040f 8504               	sta d1
   286  0411 c8                 	iny
   287  0412 c8                 	iny
   288  0413 a506               	lda d1+2
   289  0415 7738               	adc [a6],y
   290  0417 8506               	sta d1+2
   291  0419 64006402           	+CLR32 d0
   292  041d 60                 	rts
   293                          
   294                          ; ---------------------------------------------------------------- command loop
   295                          
   296                          ready:
   297  041e a2ffdf             	ldx #STACKTOP
   298  0421 9a                 	txs
   299  0422 200a05             	jsr toplevel
   300  0425 20cd0d             	jsr col0
   301  0428 20d70d             	jsr pstr
   302  042b 52656164790d00     	!tx "Ready",13,0
   303                          main:
   304  0432 a2ffdf             	ldx #STACKTOP
   305  0435 9a                 	txs
   306  0436 200a05             	jsr toplevel
   307  0439 a01400             	ldy #D_VARBOT
   308  043c 203b02             	jsr cr_geta0
   309  043f a02000             	ldy #D_TMPPTR
   310  0442 203002             	jsr cr_puta0
   311  0445 20d30e             	jsr inputline
   312  0448 30e8               	bmi main			; Ctrl-Z
   313  044a a5208534a5228536   	+MOV32 a0, a5
   314  0452 20740f             	jsr peek
   315  0455 f0db               	beq main
   316  0457 c93000             	cmp #'0'
   317  045a 9005               	bcc @direct
   318  045c c93a00             	cmp #'9'+1
   319  045f 9065               	bcc @number
   320                          @direct:
   321  0461 18a5386906058524...	+LEAD D_DIRBUF+LH, a1
   322  0470 20db10             	jsr crunch
   323  0473 18a5386900058520...	+LEAD D_DIRBUF, a0
   324  0482 a524               	lda a1
   325  0484 38                 	sec
   326  0485 e520               	sbc a0
   327  0487 1a                 	inc
   328  0488 29feff             	and #$fffe
   329  048b 8500               	sta d0
   330  048d 6402               	stz d0+2
   331  048f 8720               	sta [a0]
   332  0491 a8                 	tay
   333  0492 a90000             	lda #0
   334  0495 9720               	sta [a0],y			; no line after it
   335  0497 a00200             	ldy #LNUM
   336  049a a9ffff             	lda #$ffff			; DIRECT
   337  049d 9720               	sta [a0],y
   338  049f c8                 	iny
   339  04a0 c8                 	iny
   340  04a1 9720               	sta [a0],y
   341  04a3 a02800             	ldy #D_CURLIN
   342  04a6 203002             	jsr cr_puta0
   343  04a9 18                 	clc
   344  04aa a520               	lda a0
   345  04ac 690600             	adc #LH
   346  04af 8534               	sta a5
   347  04b1 a522               	lda a0+2
   348  04b3 690000             	adc #0
   349  04b6 8536               	sta a5+2
   350  04b8 a05800e220a90097...	+CLRDB D_SLIF
   351  04c3 4cbb19             	jmp newstmt
   352                          
   353                          @number:
   354  04c6 204205             	jsr linenum
   355  04c9 a500851ca502851e   	+MOV32 d0, d7
   356  04d1 20610f             	jsr skipsp
   357  04d4 18a5386900038524...	+LEAD D_CRUNCH, a1
   358  04e3 20db10             	jsr crunch
   359  04e6 a524               	lda a1				; length with the final zero
   360  04e8 38                 	sec
   361  04e9 e538               	sbc a6
   362  04eb 38                 	sec
   363  04ec e90003             	sbc #D_CRUNCH
   364  04ef c90100             	cmp #1
   365  04f2 d003               	bne +
   366  04f4 a90000             	lda #0				; no text: delete the line
   367  04f7 8518               +	sta d6
   368  04f9 641a               	stz d6+2
   369  04fb 20fe0a             	jsr edit_line
   370  04fe 20990c             	jsr clear_all
   371  0501 a04000             	ldy #D_CONTPTR
   372  0504 204602             	jsr cr_sty0
   373  0507 8228ff             	brl main
   374                          
   375                          ; back at the top level: no FN/PROC is running
   376                          toplevel:
   377  050a a06607e220a90097...	+CLRDB D_GRAD
   378  0515 a0d007             	ldy #D_OUTPTR			; output back on the screen
   379  0518 204602             	jsr cr_sty0
   380  051b a0f807e220a90097...	+CLRDB D_FOUT
   381  0526 a05407             	ldy #D_STMTSP
   382  0529 a9ffdf             	lda #STACKTOP
   383  052c 9738               	sta [a6],y
   384  052e a90000             	lda #0				; and D_TMPBASE, D_GCFLOOR, D_CALLFR = 0
   385  0531 c8                 	iny
   386  0532 c8                 	iny
   387  0533 9738               -	sta [a6],y
   388  0535 c8                 	iny
   389  0536 c8                 	iny
   390  0537 c06407             	cpy #D_CALLFR+4
   391  053a d0f7               	bne -
   392  053c a01407             	ldy #D_FNFRAME
   393  053f 4c4602             	jmp cr_sty0
   394                          
   395                          ; parse a line number at A5 into D0 (0-4294967294). keeps D2-D7
   396                          linenum:
   397  0542 20740f             	jsr peek
   398  0545 c93000             	cmp #'0'
   399  0548 906a               	bcc @sn
   400  054a c93a00             	cmp #'9'+1
   401  054d b065               	bcs @sn
   402  054f 64006402           	+CLR32 d0
   403                          @l:
   404  0553 a73429ff00         	+GETC a5
   405  0558 38                 	sec
   406  0559 e93000             	sbc #'0'
   407  055c 905c               	bcc @e
   408  055e c90a00             	cmp #10
   409  0561 b057               	bcs @e
   410  0563 8504               	sta d1
   411  0565 6406               	stz d1+2
   412  0567 e634d002e636       	+INC32 a5
   413  056d a502c99919d005a5...	+CMPI32 429496729, d0		; *10 would overflow
   414  0579 f002               	beq +
   415  057b b037               	bcs @sn
   416  057d a5008590a5028592   +	+MOV32 d0, cr_u
   417  0585 06002602           	+LSL32 d0
   418  0589 06002602           	+LSL32 d0
   419  058d 18a50065908500a5...	+ADD32 cr_u, d0
   420  059a 06002602           	+LSL32 d0
   421  059e 18a50065048500a5...	+ADD32 d1, d0
   422  05ab b007               	bcs @sn
   423  05ad 2500               	and d0
   424  05af c9ffff             	cmp #$ffff			; DIRECT
   425  05b2 d09f               	bne @l
   426                          @sn:
   427  05b4 a900004c4f1c       	+ERROR E_SN
   428                          @e:
   429  05ba 60                 	rts
   430                          
   431                          ; a line number or a *label at A5 -> D0 = the line number. keeps D2-D7 (and A0-A2)
   432                          jumpline:
   433  05bb 20740f             	jsr peek
   434  05be c92a00             	cmp #'*'
   435  05c1 f003               	beq +
   436  05c3 4c4205             	jmp linenum
   437  05c6 d40ad408           +	+PUSH32 d2
   438  05ca d422d420           	+PUSH32 a0
   439  05ce d42ad428           	+PUSH32 a2
   440  05d2 e634d002e636       	+INC32 a5
   441  05d8 a5348528a536852a   	+MOV32 a5, a2			; the name
   442                          @n:
   443  05e0 a73429ff00         	+GETC a5
   444  05e5 8500               	sta d0
   445  05e7 20d90f             	jsr cr_islab
   446  05ea b008               	bcs @e
   447  05ec e634d002e636       	+INC32 a5
   448  05f2 80ec               	bra @n
   449                          @e:
   450  05f4 a534               	lda a5
   451  05f6 38                 	sec
   452  05f7 e528               	sbc a2
   453  05f9 8508               	sta d2				; its length
   454  05fb 640a               	stz d2+2
   455  05fd f02f               	beq @sn
   456  05ff 203406             	jsr lblfind
   457  0602 a5200522           	+TST32 a0
   458  0606 f020               	beq @ul
   459  0608 a00200             	ldy #LNUM
   460  060b b720               	lda [a0],y
   461  060d 8500               	sta d0
   462  060f c8                 	iny
   463  0610 c8                 	iny
   464  0611 b720               	lda [a0],y
   465  0613 8502               	sta d0+2
   466  0615 68852868852a       	+POP32 a2
   467  061b 688520688522       	+POP32 a0
   468  0621 68850868850a       	+POP32 d2
   469  0627 60                 	rts
   470                          @ul:
   471  0628 a919004c4f1c       	+ERROR E_UL
   472                          @sn:
   473  062e a900004c4f1c       	+ERROR E_SN
   474                          
   475                          ; the line that label A2 (D2 characters) starts -> A0, or 0. keeps D2/A2 (and the rest)
   476                          lblfind:
   477  0634 a05207b73829ff00   	+LDDB D_LBLOK
   478  063c d003               	bne +
   479  063e 207907             	jsr lblbuild
   480  0641 209a06             +	jsr cr_hash
   481  0644 20bb06             	jsr cr_lookup
   482  0647 b00e               	bcs @nf
   483  0649 a00400             	ldy #LB_LINE
   484  064c b780               	lda [cr_p],y
   485  064e 8520               	sta a0
   486  0650 c8                 	iny
   487  0651 c8                 	iny
   488  0652 b780               	lda [cr_p],y
   489  0654 8522               	sta a0+2
   490  0656 60                 	rts
   491                          @nf:
   492  0657 64206422           	+CLR32 a0
   493  065b a05207b73829ff00   	+LDDB D_LBLOK
   494  0663 c90200             	cmp #2
   495  0666 f001               	beq lblscan			; the cache is full: look through the program
   496  0668 60                 	rts
   497                          
   498                          ; look through the program for label A2 (D2 characters) -> A0 line, or 0. keeps D2/A2
   499                          lblscan:
   500  0669 18a5386900408520...	+LEAD D_SIZE, a0
   501                          @l:
   502  0678 a720               	lda [a0]
   503  067a f011               	beq @no
   504  067c 203407             	jsr cr_lblat
   505  067f c508               	cmp d2
   506  0681 d005               	bne @n
   507  0683 201007             	jsr cr_cmpn
   508  0686 f009               	beq @r
   509                          @n:
   510  0688 206d07             	jsr cr_nextline
   511  068b 80eb               	bra @l
   512                          @no:
   513  068d 64206422           	+CLR32 a0
   514                          @r:
   515  0691 60                 	rts
   516                          
   517                          ; hash of the label A2 (D2 characters) -> D3.W. keeps the rest
   518                          lblhash:
   519  0692 209a06             	jsr cr_hash
   520  0695 850c               	sta d3
   521  0697 640e               	stz d3+2
   522  0699 60                 	rts
   523                          
   524                          ; the hash of label A2 (D2 characters) -> A and cr_h. keeps the pseudo registers
   525                          cr_hash:
   526  069a 6488               	stz cr_h
   527  069c a00000             	ldy #0
   528  069f b728               -	lda [a2],y
   529  06a1 29ff00             	and #$ff
   530  06a4 858e               	sta cr_t
   531  06a6 a588               	lda cr_h
   532  06a8 0a                 	asl
   533  06a9 0a                 	asl
   534  06aa 0a                 	asl
   535  06ab 0a                 	asl
   536  06ac 0a                 	asl
   537  06ad 38                 	sec
   538  06ae e588               	sbc cr_h			; * 31
   539  06b0 18                 	clc
   540  06b1 658e               	adc cr_t
   541  06b3 8588               	sta cr_h
   542  06b5 c8                 	iny
   543  06b6 c408               	cpy d2
   544  06b8 d0e5               	bne -
   545  06ba 60                 	rts
   546                          
   547                          ; look for label A2 (D2 characters, hash cr_h) in the cache: carry clear and cr_p = its
   548                          ; entry if it's there, else carry set and cr_p = the entry after the last one
   549                          cr_lookup:
   550  06bb 18a5386900288580...	+LEAD D_LBLTAB, cr_p
   551  06ca a05007b738         	+LDD D_LBLCNT
   552  06cf 858a               	sta cr_c
   553                          @l:
   554  06d1 a58a               	lda cr_c
   555  06d3 f039               	beq @no
   556  06d5 c68a               	dec cr_c
   557  06d7 a00800             	ldy #LB_HASH
   558  06da b780               	lda [cr_p],y
   559  06dc c588               	cmp cr_h
   560  06de d01d               	bne @n
   561  06e0 a00a00             	ldy #LB_LEN
   562  06e3 b780               	lda [cr_p],y
   563  06e5 c508               	cmp d2
   564  06e7 d014               	bne @n
   565  06e9 a00000             	ldy #LB_NAME
   566  06ec b780               	lda [cr_p],y
   567  06ee 8584               	sta cr_q
   568  06f0 c8                 	iny
   569  06f1 c8                 	iny
   570  06f2 b780               	lda [cr_p],y
   571  06f4 8586               	sta cr_q+2
   572  06f6 201007             	jsr cr_cmpn
   573  06f9 d002               	bne @n
   574  06fb 18                 	clc
   575  06fc 60                 	rts
   576                          @n:
   577  06fd 18a580690c008580...	+ADDI32 LB_SIZE, cr_p
   578  070c 80c3               	bra @l
   579                          @no:
   580  070e 38                 	sec
   581  070f 60                 	rts
   582                          
   583                          ; compare the D2 characters at cr_q and A2: Z set if they're the same
   584                          cr_cmpn:
   585  0710 a00000             	ldy #0
   586  0713 b784               -	lda [cr_q],y
   587  0715 5728               	eor [a2],y
   588  0717 29ff00             	and #$ff
   589  071a d005               	bne +
   590  071c c8                 	iny
   591  071d c408               	cpy d2
   592  071f d0f2               	bne -
   593  0721 60                 +	rts
   594                          
   595                          ; the label at the start of line A0 -> A1 = its name, D0 = its length (0 if none)
   596                          lblat:
   597  0722 203407             	jsr cr_lblat
   598  0725 8500               	sta d0
   599  0727 6402               	stz d0+2
   600  0729 a5848524a5868526   	+MOV32 cr_q, a1
   601  0731 a500               	lda d0
   602  0733 60                 	rts
   603                          
   604                          ; the same -> cr_q = the name, A = its length (Z set if none). keeps the pseudo registers
   605                          cr_lblat:
   606  0734 a00600             	ldy #LH
   607  0737 b720               -	lda [a0],y
   608  0739 29ff00             	and #$ff
   609  073c c8                 	iny
   610  073d c92000             	cmp #' '
   611  0740 f0f5               	beq -
   612  0742 c92a00             	cmp #'*'
   613  0745 d022               	bne @none
   614  0747 848c               	sty cr_s
   615  0749 b720               -	lda [a0],y
   616  074b 29ff00             	and #$ff
   617  074e 20d90f             	jsr cr_islab
   618  0751 b003               	bcs +
   619  0753 c8                 	iny
   620  0754 80f3               	bra -
   621  0756 18                 +	clc
   622  0757 a520               	lda a0
   623  0759 658c               	adc cr_s
   624  075b 8584               	sta cr_q
   625  075d a522               	lda a0+2
   626  075f 690000             	adc #0
   627  0762 8586               	sta cr_q+2
   628  0764 98                 	tya
   629  0765 38                 	sec
   630  0766 e58c               	sbc cr_s
   631  0768 60                 	rts
   632                          @none:
   633  0769 a90000             	lda #0
   634  076c 60                 	rts
   635                          
   636                          ; A0 = the next line
   637                          cr_nextline:
   638  076d a720               	lda [a0]
   639  076f 18                 	clc
   640  0770 6520               	adc a0
   641  0772 8520               	sta a0
   642  0774 9002               	bcc +
   643  0776 e622               	inc a0+2
   644  0778 60                 +	rts
   645                          
   646                          ; build the label cache from the program (the first line with a label wins). keeps all
   647                          lblbuild:
   648  0779 d422d420           	+PUSH32 a0
   649  077d d42ad428           	+PUSH32 a2
   650  0781 d40ad408           	+PUSH32 d2
   651  0785 a05007             	ldy #D_LBLCNT
   652  0788 a90000             	lda #0
   653  078b 9738               	sta [a6],y
   654  078d a90100             	lda #1
   655  0790 a05207e2209738c2...	+STDB D_LBLOK
   656  0799 18a5386900408520...	+LEAD D_SIZE, a0
   657                          @l:
   658  07a8 a720               	lda [a0]
   659  07aa f066               	beq @done
   660  07ac 203407             	jsr cr_lblat
   661  07af f05c               	beq @nx
   662  07b1 8508               	sta d2
   663  07b3 640a               	stz d2+2
   664  07b5 a5848528a586852a   	+MOV32 cr_q, a2
   665  07bd 209a06             	jsr cr_hash
   666  07c0 20bb06             	jsr cr_lookup			; already there?
   667  07c3 9048               	bcc @nx				; a duplicate: the first one counts
   668  07c5 a05007b738         	+LDD D_LBLCNT
   669  07ca c90002             	cmp #LBLMAX
   670  07cd 900e               	bcc @add
   671  07cf a90200             	lda #2				; full: the rest are found by looking
   672  07d2 a05207e2209738c2...	+STDB D_LBLOK
   673  07db 8030               	bra @nx
   674                          @add:
   675  07dd a00000             	ldy #LB_NAME
   676  07e0 a528               	lda a2
   677  07e2 9780               	sta [cr_p],y
   678  07e4 c8                 	iny
   679  07e5 c8                 	iny
   680  07e6 a52a               	lda a2+2
   681  07e8 9780               	sta [cr_p],y
   682  07ea a00400             	ldy #LB_LINE
   683  07ed a520               	lda a0
   684  07ef 9780               	sta [cr_p],y
   685  07f1 c8                 	iny
   686  07f2 c8                 	iny
   687  07f3 a522               	lda a0+2
   688  07f5 9780               	sta [cr_p],y
   689  07f7 a00800             	ldy #LB_HASH
   690  07fa a588               	lda cr_h
   691  07fc 9780               	sta [cr_p],y
   692  07fe a00a00             	ldy #LB_LEN
   693  0801 a508               	lda d2
   694  0803 9780               	sta [cr_p],y
   695  0805 a05007b738         	+LDD D_LBLCNT
   696  080a 1a                 	inc
   697  080b 9738               	sta [a6],y
   698                          @nx:
   699  080d 206d07             	jsr cr_nextline
   700  0810 8096               	bra @l
   701                          @done:
   702  0812 68850868850a       	+POP32 d2
   703  0818 68852868852a       	+POP32 a2
   704  081e 688520688522       	+POP32 a0
   705  0824 60                 	rts
   706                          
   707                          ; A0 = the next variable entry
   708                          cr_nextvar:
   709  0825 a00200             	ldy #2
   710  0828 b720               	lda [a0],y
   711  082a aa                 	tax
   712  082b a720               	lda [a0]
   713  082d 18                 	clc
   714  082e 6520               	adc a0
   715  0830 8520               	sta a0
   716  0832 8a                 	txa
   717  0833 6522               	adc a0+2
   718  0835 8522               	sta a0+2
   719                          	; fall into cr_isarr
   720                          
   721                          ; Z clear if the variable entry at A0 is an array
   722                          cr_isarr:
   723  0837 a00400             	ldy #4
   724  083a b720               	lda [a0],y
   725  083c 298000             	and #$80
   726  083f 60                 	rts
   727                          
   728                          ; A0 = D_VARBOT
   729                          cr_vbot:
   730  0840 a01400             	ldy #D_VARBOT
   731  0843 4c3b02             	jmp cr_geta0
   732                          
   733                          ; ARRAYS: list the arrays (in the order they were made): name(largest indexes),
   734                          ; elements, bytes
   735                          st_arrays:
   736                          	; count them first, then show the oldest (highest in memory) first
   737  0846 64146416           	+CLR32 d5
   738  084a 204008             	jsr cr_vbot
   739                          @c:
   740  084d a22000             	ldx #a0
   741  0850 205002             	jsr cr_cmpmt
   742  0853 b010               	bcs @show
   743  0855 203708             	jsr cr_isarr
   744  0858 f006               	beq @cn
   745  085a e614d002e616       	+INC32 d5
   746                          @cn:
   747  0860 202508             	jsr cr_nextvar
   748  0863 80e8               	bra @c
   749                          @show:
   750  0865 a5140516           	+TST32 d5
   751  0869 d001               	bne +
   752  086b 60                 	rts
   753  086c a514d002c616c614   +	+DEC32 d5			; the one to show: number D5 from the bottom
   754  0874 204008             	jsr cr_vbot
   755  0877 a5148510a5168512   	+MOV32 d5, d4
   756  087f 203708             	jsr cr_isarr
   757                          @f:
   758  0882 f00e               	beq @fn
   759  0884 a5100512           	+TST32 d4
   760  0888 f00d               	beq @got
   761  088a a510d002c612c610   	+DEC32 d4
   762                          @fn:
   763  0892 202508             	jsr cr_nextvar
   764  0895 80eb               	bra @f
   765                          @got:
   766  0897 a520851ca522851e   	+MOV32 a0, d7			; the entry (A4 on the 68000)
   767                          	; the name and its suffix
   768  089f a00500             	ldy #5
   769  08a2 b720               	lda [a0],y
   770  08a4 29ff00             	and #$ff
   771  08a7 8504               	sta d1
   772  08a9 6406               	stz d1+2
   773  08ab 18a5206906008520...	+ADDI32 6, a0
   774  08ba 20510e             	jsr putn
   775  08bd 20f709             	jsr cr_kind
   776  08c0 bd090a             	lda cr_sfx,x
   777  08c3 29ff00             	and #$ff
   778  08c6 f003               	beq +
   779  08c8 20c20d             	jsr cr_putca
   780  08cb a92800             +	lda #'('
   781  08ce 20c20d             	jsr cr_putca
   782  08d1 a51c8520a51e8522   	+MOV32 d7, a0
   783  08d9 203a36             	jsr vardata			; A1 = ndims.w, counts
   784  08dc a724               	lda [a1]
   785  08de 3a                 	dec
   786  08df 850c               	sta d3
   787  08e1 18                 	clc
   788  08e2 a524               	lda a1
   789  08e4 690200             	adc #2
   790  08e7 8508               	sta d2				; D2 = the counts
   791  08e9 a526               	lda a1+2
   792  08eb 690000             	adc #0
   793  08ee 850a               	sta d2+2
   794  08f0 a901008518a90000...	+LDI32 1, d6			; elements
   795                          @d:
   796  08fa a708               	lda [d2]
   797  08fc 8504               	sta d1
   798  08fe a00200             	ldy #2
   799  0901 b708               	lda [d2],y
   800  0903 8506               	sta d1+2
   801  0905 18a5086904008508...	+ADDI32 4, d2
   802  0914 d406d404           	+PUSH32 d1
   803  0918 a504d002c606c604   	+DEC32 d1			; the largest index
   804  0920 64006402           	+CLR32 d0
   805  0924 20b00e             	jsr pint
   806  0927 688504688506       	+POP32 d1
   807  092d a5188500a51a8502   	+MOV32 d6, d0
   808  0935 205b75             	jsr mul32lo
   809  0938 a5008518a502851a   	+MOV32 d0, d6
   810  0940 a50c               	lda d3
   811  0942 f006               	beq +
   812  0944 a92c00             	lda #','
   813  0947 20c20d             	jsr cr_putca
   814  094a c60c               +	dec d3
   815  094c 10ac               	bpl @d
   816  094e a92900             	lda #')'
   817  0951 20c20d             	jsr cr_putca
   818  0954 20bf0d             -	jsr space
   819  0957 af14fc1b           	lda IO_CON_CURSORH
   820  095b 29ff00             	and #$ff
   821  095e c91800             	cmp #24
   822  0961 90f1               	bcc -
   823  0963 64006402           	+CLR32 d0
   824  0967 a5188504a51a8506   	+MOV32 d6, d1
   825  096f 20b00e             	jsr pint
   826  0972 20d70d             	jsr pstr
   827  0975 20656c656d656e74...	!tx " elements, ",0
   828  0981 20f709             	jsr cr_kind			; bytes: elements * size + the header
   829  0984 bd5a36             	lda ksize,x
   830  0987 29ff00             	and #$ff
   831  098a 8504               	sta d1
   832  098c 6406               	stz d1+2
   833  098e a5188500a51a8502   	+MOV32 d6, d0
   834  0996 205b75             	jsr mul32lo
   835  0999 d402d400           	+PUSH32 d0			; (vardata changes D0)
   836  099d a51c8520a51e8522   	+MOV32 d7, a0
   837  09a5 203a36             	jsr vardata
   838  09a8 688500688502       	+POP32 d0
   839  09ae a724               	lda [a1]
   840  09b0 0a                 	asl
   841  09b1 0a                 	asl
   842  09b2 18                 	clc
   843  09b3 690200             	adc #2
   844  09b6 18                 	clc
   845  09b7 6500               	adc d0
   846  09b9 8500               	sta d0
   847  09bb a502               	lda d0+2
   848  09bd 690000             	adc #0
   849  09c0 8502               	sta d0+2
   850  09c2 38                 	sec				; D1 = A1 - the entry + D0
   851  09c3 a524               	lda a1
   852  09c5 e51c               	sbc d7
   853  09c7 8504               	sta d1
   854  09c9 a526               	lda a1+2
   855  09cb e51e               	sbc d7+2
   856  09cd 8506               	sta d1+2
   857  09cf 18a50465008504a5...	+ADD32 d0, d1
   858  09dc 64006402           	+CLR32 d0
   859  09e0 20b00e             	jsr pint
   860  09e3 20d70d             	jsr pstr
   861  09e6 2062797465730d00   	!tx " bytes",13,0
   862  09ee 203019             	jsr brkkey
   863  09f1 d003               	bne +
   864  09f3 826ffe             	brl @show
   865  09f6 60                 +	rts
   866                          
   867                          ; X = the kind of the variable entry at D7 (without the array bit)
   868                          cr_kind:
   869  09f7 a51c8520a51e8522   	+MOV32 d7, a0
   870  09ff a00400             	ldy #4
   871  0a02 b720               	lda [a0],y
   872  0a04 297f00             	and #$7f
   873  0a07 aa                 	tax
   874  0a08 60                 	rts
   875                          
   876                          cr_sfx:
   877  0a09 0025260024         	!by 0,'%','&',0,'$'
   878                          
   879                          ; LABELS: list the labels and their lines
   880                          st_labels:
   881  0a0e 18a5386900408520...	+LEAD D_SIZE, a0
   882                          @l:
   883  0a1d a720               	lda [a0]
   884  0a1f d001               	bne +
   885  0a21 60                 	rts
   886  0a22 203407             +	jsr cr_lblat
   887  0a25 d003               	bne +
   888  0a27 829a00             	brl @nx
   889                          +
   890  0a2a 8508               	sta d2				; D2 = the length, D6 = the name, D7 = the line
   891  0a2c 640a               	stz d2+2
   892  0a2e a520851ca522851e   	+MOV32 a0, d7
   893  0a36 a5848518a586851a   	+MOV32 cr_q, d6
   894  0a3e a92a00             	lda #'*'
   895  0a41 20c20d             	jsr cr_putca
   896  0a44 a5188520a51a8522   	+MOV32 d6, a0
   897  0a4c a5088504a50a8506   	+MOV32 d2, d1
   898  0a54 20510e             	jsr putn
   899  0a57 20bf0d             -	jsr space			; the line number in column 20 (or after a space)
   900  0a5a af14fc1b           	lda IO_CON_CURSORH
   901  0a5e 29ff00             	and #$ff
   902  0a61 c91400             	cmp #20
   903  0a64 90f1               	bcc -
   904  0a66 a51c8520a51e8522   	+MOV32 d7, a0
   905  0a6e 64006402           	+CLR32 d0
   906  0a72 a00200             	ldy #LNUM
   907  0a75 b720               	lda [a0],y
   908  0a77 8504               	sta d1
   909  0a79 c8                 	iny
   910  0a7a c8                 	iny
   911  0a7b b720               	lda [a0],y
   912  0a7d 8506               	sta d1+2
   913  0a7f 20b00e             	jsr pint
   914  0a82 a5188528a51a852a   	+MOV32 d6, a2
   915  0a8a 203406             	jsr lblfind			; the one a jump would go to
   916  0a8d a522c51ed004a520...	+CMP32 d7, a0
   917  0a97 f01b               	beq +
   918  0a99 20d70d             	jsr pstr
   919  0a9c 2020286475706c69...	!tx "  (duplicate: not used)",0
   920  0ab4 20ba0d             +	jsr crlf
   921  0ab7 203019             	jsr brkkey
   922  0aba d00e               	bne @r
   923  0abc a51c8520a51e8522   	+MOV32 d7, a0
   924                          @nx:
   925  0ac4 206d07             	jsr cr_nextline
   926  0ac7 8253ff             	brl @l
   927                          @r:
   928  0aca 60                 	rts
   929                          
   930                          ; ---------------------------------------------------------------- program lines
   931                          
   932                          ; line D0 -> A0 = the first line with that number or above (or the end of the program).
   933                          ; D1 = 1 if it's that line exactly. keeps D0
   934                          findline:
   935  0acb 18a5386900408520...	+LEAD D_SIZE, a0
   936                          findfrom:
   937  0ada 64046406           	+CLR32 d1
   938                          @l:
   939  0ade a720               	lda [a0]
   940  0ae0 f01b               	beq @r
   941  0ae2 a00400             	ldy #LNUM+2
   942  0ae5 b720               	lda [a0],y
   943  0ae7 c502               	cmp d0+2
   944  0ae9 d007               	bne +
   945  0aeb a00200             	ldy #LNUM
   946  0aee b720               	lda [a0],y
   947  0af0 c500               	cmp d0
   948  0af2 b005               +	bcs @f				; LNUM >= D0
   949  0af4 206d07             	jsr cr_nextline
   950  0af7 80e5               	bra @l
   951                          @f:
   952  0af9 d002               	bne @r
   953  0afb e604               	inc d1
   954                          @r:
   955  0afd 60                 	rts
   956                          
   957                          ; replace, insert or delete line D7 with the D6 bytes at D_CRUNCH (D6 = 0: delete)
   958                          edit_line:
   959  0afe a51c8500a51e8502   	+MOV32 d7, d0
   960  0b06 20cb0a             	jsr findline
   961  0b09 a504               	lda d1
   962  0b0b f049               	beq @ins
   963                          	; delete the old line
   964  0b0d a720               	lda [a0]
   965  0b0f 8500               	sta d0
   966  0b11 6402               	stz d0+2
   967  0b13 20040c             	jsr cr_pe2			; A1 = D_PRGEND + 2
   968  0b16 18                 	clc				; cr_u = the end of the line
   969  0b17 a520               	lda a0
   970  0b19 6500               	adc d0
   971  0b1b 8590               	sta cr_u
   972  0b1d a522               	lda a0+2
   973  0b1f 690000             	adc #0
   974  0b22 8592               	sta cr_u+2
   975  0b24 38                 	sec				; bytes to move
   976  0b25 a524               	lda a1
   977  0b27 e590               	sbc cr_u
   978  0b29 8504               	sta d1
   979  0b2b a526               	lda a1+2
   980  0b2d e592               	sbc cr_u+2
   981  0b2f 8506               	sta d1+2
   982  0b31 a5908524a5928526   	+MOV32 cr_u, a1			; from
   983  0b39 a5208528a522852a   	+MOV32 a0, a2
   984  0b41 20190c             	jsr movedown
   985  0b44 a01000             	ldy #D_PRGEND
   986  0b47 38                 	sec
   987  0b48 b738               	lda [a6],y
   988  0b4a e500               	sbc d0
   989  0b4c 9738               	sta [a6],y
   990  0b4e c8                 	iny
   991  0b4f c8                 	iny
   992  0b50 b738               	lda [a6],y
   993  0b52 e502               	sbc d0+2
   994  0b54 9738               	sta [a6],y
   995                          @ins:
   996  0b56 a518051a           	+TST32 d6
   997  0b5a d001               	bne +
   998  0b5c 60                 	rts
   999                          +
  1000  0b5d a518               	lda d6
  1001  0b5f 18                 	clc
  1002  0b60 690700             	adc #LH+1
  1003  0b63 29feff             	and #$fffe			; new line size
  1004  0b66 8514               	sta d5
  1005  0b68 6416               	stz d5+2
  1006  0b6a 20040c             	jsr cr_pe2
  1007  0b6d 18                 	clc
  1008  0b6e a524               	lda a1
  1009  0b70 6514               	adc d5
  1010  0b72 8590               	sta cr_u
  1011  0b74 a526               	lda a1+2
  1012  0b76 690000             	adc #0
  1013  0b79 8592               	sta cr_u+2
  1014  0b7b 18a5906900048590...	+ADDI32 1024, cr_u
  1015  0b8a a29000             	ldx #cr_u
  1016  0b8d 205002             	jsr cr_cmpmt
  1017  0b90 b06c               	bcs @om
  1018                          	; open a gap
  1019  0b92 38                 	sec				; A1 = the end of the block to move
  1020  0b93 a524               	lda a1
  1021  0b95 e520               	sbc a0
  1022  0b97 8504               	sta d1				; bytes
  1023  0b99 a526               	lda a1+2
  1024  0b9b e522               	sbc a0+2
  1025  0b9d 8506               	sta d1+2
  1026  0b9f 20410c             	jsr moveup			; moves [A0, A1) up by D5
  1027  0ba2 a01000             	ldy #D_PRGEND
  1028  0ba5 18                 	clc
  1029  0ba6 b738               	lda [a6],y
  1030  0ba8 6514               	adc d5
  1031  0baa 9738               	sta [a6],y
  1032  0bac c8                 	iny
  1033  0bad c8                 	iny
  1034  0bae b738               	lda [a6],y
  1035  0bb0 690000             	adc #0
  1036  0bb3 9738               	sta [a6],y
  1037  0bb5 a514               	lda d5
  1038  0bb7 8720               	sta [a0]
  1039  0bb9 a00200             	ldy #LNUM
  1040  0bbc a51c               	lda d7
  1041  0bbe 9720               	sta [a0],y
  1042  0bc0 c8                 	iny
  1043  0bc1 c8                 	iny
  1044  0bc2 a51e               	lda d7+2
  1045  0bc4 9720               	sta [a0],y
  1046  0bc6 18a5206906008520...	+ADDI32 LH, a0
  1047  0bd5 18a5386900038524...	+LEAD D_CRUNCH, a1
  1048  0be4 a00000             	ldy #0
  1049  0be7 e220               	+A8
  1050  0be9 b724               -	lda [a1],y
  1051  0beb 9720               	sta [a0],y
  1052  0bed c8                 	iny
  1053  0bee c418               	cpy d6
  1054  0bf0 d0f7               	bne -
  1055  0bf2 a518               	lda d6				; LH + an odd length: there's a padding byte
  1056  0bf4 4a                 	lsr
  1057  0bf5 9004               	bcc +
  1058  0bf7 a900               	lda #0
  1059  0bf9 9720               	sta [a0],y
  1060  0bfb c220               +	+A16
  1061                          @r:
  1062  0bfd 60                 	rts
  1063                          @om:
  1064  0bfe a901004c4f1c       	+ERROR E_OM
  1065                          
  1066                          ; A1 = D_PRGEND + 2
  1067                          cr_pe2:
  1068  0c04 a01000             	ldy #D_PRGEND
  1069  0c07 18                 	clc
  1070  0c08 b738               	lda [a6],y
  1071  0c0a 690200             	adc #2
  1072  0c0d 8524               	sta a1
  1073  0c0f c8                 	iny
  1074  0c10 c8                 	iny
  1075  0c11 b738               	lda [a6],y
  1076  0c13 690000             	adc #0
  1077  0c16 8526               	sta a1+2
  1078  0c18 60                 	rts
  1079                          
  1080                          ; copy D1 bytes from A1 down to A2 (A2 < A1), word aligned. keeps D0/D5
  1081                          movedown:
  1082  0c19 46066604           	+LSR32 d1
  1083  0c1d a5040506           	+TST32 d1
  1084  0c21 f01d               	beq @r
  1085  0c23 a00000             	ldy #0
  1086  0c26 b724               -	lda [a1],y
  1087  0c28 9728               	sta [a2],y
  1088  0c2a c8                 	iny
  1089  0c2b c8                 	iny
  1090  0c2c d004               	bne +
  1091  0c2e e626               	inc a1+2			; on to the next 64K
  1092  0c30 e62a               	inc a2+2
  1093  0c32 a504d002c606c604   +	+DEC32 d1
  1094  0c3a a5040506           	+TST32 d1
  1095  0c3e d0e6               	bne -
  1096                          @r:
  1097  0c40 60                 	rts
  1098                          
  1099                          ; move the D1 bytes ending at A1 up by D5 bytes (word aligned). keeps A0/D5
  1100                          moveup:
  1101  0c41 18                 	clc
  1102  0c42 a524               	lda a1
  1103  0c44 6514               	adc d5
  1104  0c46 8528               	sta a2
  1105  0c48 a526               	lda a1+2
  1106  0c4a 6516               	adc d5+2
  1107  0c4c 852a               	sta a2+2
  1108  0c4e 46066604           	+LSR32 d1
  1109  0c52 a5040506           	+TST32 d1
  1110  0c56 f020               	beq @r
  1111  0c58 a00000             	ldy #0
  1112  0c5b c00000             -	cpy #0
  1113  0c5e d004               	bne +
  1114  0c60 c626               	dec a1+2			; Y wraps: down to the 64K below
  1115  0c62 c62a               	dec a2+2
  1116  0c64 88                 +	dey
  1117  0c65 88                 	dey
  1118  0c66 b724               	lda [a1],y
  1119  0c68 9728               	sta [a2],y
  1120  0c6a a504d002c606c604   	+DEC32 d1
  1121  0c72 a5040506           	+TST32 d1
  1122  0c76 d0e3               	bne -
  1123                          @r:
  1124  0c78 60                 	rts
  1125                          
  1126                          ; NEW: no program, nothing else either
  1127                          do_new:
  1128  0c79 18a5386900408520...	+LEAD D_SIZE, a0
  1129  0c88 a90000             	lda #0
  1130  0c8b 8720               	sta [a0]
  1131  0c8d a01000             	ldy #D_PRGEND
  1132  0c90 203002             	jsr cr_puta0
  1133  0c93 a04000             	ldy #D_CONTPTR
  1134  0c96 204602             	jsr cr_sty0
  1135                          	; fall into clear_all
  1136                          
  1137                          ; CLEAR: forget the variables, strings, the control stack and the READ position, and
  1138                          ; close the files
  1139                          clear_all:
  1140  0c99 20c48d             	jsr closeall
  1141  0c9c a00c00             	ldy #D_MEMTOP
  1142  0c9f 203b02             	jsr cr_geta0
  1143  0ca2 a01400             	ldy #D_VARBOT
  1144  0ca5 203002             	jsr cr_puta0
  1145  0ca8 a02000             	ldy #D_TMPPTR
  1146  0cab 203002             	jsr cr_puta0
  1147  0cae 20040c             	jsr cr_pe2
  1148  0cb1 a5248520a5268522   	+MOV32 a1, a0
  1149  0cb9 a01800             	ldy #D_STRBOT
  1150  0cbc 203002             	jsr cr_puta0
  1151  0cbf a01c00             	ldy #D_STRTOP
  1152  0cc2 203002             	jsr cr_puta0
  1153  0cc5 a02400             	ldy #D_GARBAGE
  1154  0cc8 204602             	jsr cr_sty0
  1155  0ccb a04400             	ldy #D_GCROOT
  1156  0cce 204602             	jsr cr_sty0
  1157  0cd1 a02e07             	ldy #D_ONERRF			; and D_INERR
  1158  0cd4 a90000             	lda #0
  1159  0cd7 9738               	sta [a6],y
  1160  0cd9 a05207e220a90097...	+CLRDB D_LBLOK
  1161  0ce4 201e02             	jsr cr_cspinit
  1162  0ce7 18a5386900408520...	+LEAD D_SIZE, a0
  1163                          	; fall into restore_at
  1164                          
  1165                          ; RESTORE to the line at A0
  1166                          restore_at:
  1167  0cf6 a03400             	ldy #D_DATLIN
  1168  0cf9 203002             	jsr cr_puta0
  1169  0cfc 18a5206906008520...	+ADDI32 LH, a0
  1170  0d0b a03800             	ldy #D_DATPTR
  1171  0d0e 203002             	jsr cr_puta0
  1172  0d11 a05a00e220a90097...	+CLRDB D_DATIN
  1173  0d1c 60                 	rts
  1174                          
  1175                          ; ---------------------------------------------------------------- console
  1176                          
  1177                          ; print D0.B. keeps all registers
  1178                          putc:
  1179  0d1d a0d007             	ldy #D_OUTPTR
  1180  0d20 b738               	lda [a6],y
  1181  0d22 c8                 	iny
  1182  0d23 c8                 	iny
  1183  0d24 1738               	ora [a6],y
  1184  0d26 d067               	bne @mem
  1185  0d28 a0f807b73829ff00   	+LDDB D_FOUT
  1186  0d30 d00f               	bne @file
  1187  0d32 e220               	+A8
  1188  0d34 a500               	lda d0
  1189  0d36 8f12fc1b           	sta IO_CON_CHAROUT
  1190  0d3a 8f13fc1b           	sta IO_CON_REGISTER
  1191  0d3e c220               	+A16
  1192  0d40 60                 	rts
  1193                          @file:
  1194  0d41 da                 	phx
  1195  0d42 d402d400           	+PUSH32 d0
  1196  0d46 d40ad408           	+PUSH32 d2
  1197  0d4a d40ed40c           	+PUSH32 d3
  1198  0d4e d422d420           	+PUSH32 a0
  1199  0d52 3a                 	dec
  1200  0d53 850c               	sta d3
  1201  0d55 640e               	stz d3+2
  1202  0d57 a500               	lda d0
  1203  0d59 e220               	+A8
  1204  0d5b 8fe00f00           	sta+3 FBYTE
  1205  0d5f c220               	+A16
  1206  0d61 a9e00f8520a90000...	+LDI32 FBYTE, a0
  1207  0d6b a90100             	lda #1
  1208  0d6e 8508               	sta d2
  1209  0d70 640a               	stz d2+2
  1210  0d72 20f28d             	jsr fwrite
  1211  0d75 688520688522       	+POP32 a0
  1212  0d7b 68850c68850e       	+POP32 d3
  1213  0d81 68850868850a       	+POP32 d2
  1214  0d87 688500688502       	+POP32 d0
  1215  0d8d fa                 	plx
  1216  0d8e 60                 	rts
  1217                          @mem:
  1218  0d8f d422d420           	+PUSH32 a0
  1219  0d93 a0d007             	ldy #D_OUTPTR
  1220  0d96 203b02             	jsr cr_geta0
  1221  0d99 e220               	+A8
  1222  0d9b a500               	lda d0
  1223  0d9d c90d               	cmp #13
  1224  0d9f d002               	bne +
  1225  0da1 a90a               	lda #10				; lines end with a line feed in memory
  1226  0da3 8720               +	sta [a0]
  1227  0da5 c220               	+A16
  1228  0da7 e620d002e622       	+INC32 a0
  1229  0dad a0d007             	ldy #D_OUTPTR
  1230  0db0 203002             	jsr cr_puta0
  1231  0db3 688520688522       	+POP32 a0
  1232  0db9 60                 	rts
  1233                          
  1234                          crlf:
  1235  0dba a90d00             	lda #13
  1236  0dbd 8003               	bra cr_putca
  1237                          
  1238                          space:
  1239  0dbf a92000             	lda #' '
  1240                          	; fall into cr_putca
  1241                          
  1242                          ; print A.B. keeps all the pseudo registers (and X)
  1243                          cr_putca:
  1244  0dc2 d400               	pei (d0)
  1245  0dc4 8500               	sta d0
  1246  0dc6 201d0d             	jsr putc
  1247  0dc9 68                 	pla
  1248  0dca 8500               	sta d0
  1249  0dcc 60                 	rts
  1250                          
  1251                          ; start a new line unless the cursor is at the left edge
  1252                          col0:
  1253  0dcd af14fc1b           	lda IO_CON_CURSORH
  1254  0dd1 29ff00             	and #$ff
  1255  0dd4 d0e4               	bne crlf
  1256  0dd6 60                 	rts
  1257                          
  1258                          ; print the zero terminated string after the call. keeps all registers
  1259                          pstr:
  1260  0dd7 a301               	lda 1,s				; the JSR's last byte
  1261  0dd9 aa                 	tax
  1262  0dda e8                 -	inx
  1263  0ddb bd0000             	lda+2 0,x			; (DB = the code bank)
  1264  0dde 29ff00             	and #$ff
  1265  0de1 f005               	beq +
  1266  0de3 20c20d             	jsr cr_putca
  1267  0de6 80f2               	bra -
  1268  0de8 8a                 +	txa				; return after the zero
  1269  0de9 8301               	sta 1,s
  1270  0deb 60                 	rts
  1271                          
  1272                          ; is putc writing to a file (D_FOUT, and D_OUTPTR is 0)? carry set if so, A = the file
  1273                          ; index
  1274                          cr_tofile:
  1275  0dec a0d007b738c8c817...	+TSTD32 D_OUTPTR
  1276  0df5 d00d               	bne @no
  1277  0df7 a0f807b73829ff00   	+LDDB D_FOUT
  1278  0dff f003               	beq @no
  1279  0e01 3a                 	dec
  1280  0e02 38                 	sec
  1281  0e03 60                 	rts
  1282                          @no:
  1283  0e04 18                 	clc
  1284  0e05 60                 	rts
  1285                          
  1286                          ; print the zero terminated string at A0. keeps all registers
  1287                          puts:
  1288  0e06 20ec0d             	jsr cr_tofile			; to a file: in one WRITE
  1289  0e09 9033               	bcc @c
  1290  0e0b d402d400           	+PUSH32 d0
  1291  0e0f d406d404           	+PUSH32 d1
  1292  0e13 d422d420           	+PUSH32 a0
  1293  0e17 a00000             	ldy #0
  1294  0e1a b720               -	lda [a0],y
  1295  0e1c 29ff00             	and #$ff
  1296  0e1f f003               	beq +
  1297  0e21 c8                 	iny
  1298  0e22 80f6               	bra -
  1299  0e24 8404               +	sty d1
  1300  0e26 6406               	stz d1+2
  1301  0e28 20510e             	jsr putn
  1302  0e2b 688520688522       	+POP32 a0
  1303  0e31 688504688506       	+POP32 d1
  1304  0e37 688500688502       	+POP32 d0
  1305  0e3d 60                 	rts
  1306                          @c:
  1307  0e3e a00000             	ldy #0
  1308  0e41 b720               -	lda [a0],y
  1309  0e43 29ff00             	and #$ff
  1310  0e46 f008               	beq +
  1311  0e48 5a                 	phy
  1312  0e49 20c20d             	jsr cr_putca
  1313  0e4c 7a                 	ply
  1314  0e4d c8                 	iny
  1315  0e4e 80f1               	bra -
  1316  0e50 60                 +	rts
  1317                          
  1318                          ; print D1 bytes at A0 (-> A0 after them, D1 = 0)
  1319                          putn:
  1320  0e51 a5040506           	+TST32 d1
  1321  0e55 f058               	beq @r
  1322  0e57 20ec0d             	jsr cr_tofile			; to a file: in one WRITE
  1323  0e5a 9035               	bcc @l
  1324  0e5c d40ad408           	+PUSH32 d2
  1325  0e60 d40ed40c           	+PUSH32 d3
  1326  0e64 850c               	sta d3
  1327  0e66 640e               	stz d3+2
  1328  0e68 a5048508a506850a   	+MOV32 d1, d2
  1329  0e70 20f28d             	jsr fwrite
  1330  0e73 18a52065048520a5...	+ADD32 d1, a0
  1331  0e80 6404               	stz d1
  1332  0e82 6406               	stz d1+2
  1333  0e84 68850c68850e       	+POP32 d3
  1334  0e8a 68850868850a       	+POP32 d2
  1335  0e90 60                 	rts
  1336                          @l:
  1337  0e91 a72029ff00         -	+GETC a0
  1338  0e96 8500               	sta d0
  1339  0e98 201d0d             	jsr putc
  1340  0e9b e620d002e622       	+INC32 a0
  1341  0ea1 a504d002c606c604   	+DEC32 d1
  1342  0ea9 a5040506           	+TST32 d1
  1343  0ead d0e2               	bne -
  1344                          @r:
  1345  0eaf 60                 	rts
  1346                          
  1347                          ; print D0:D1 as a signed decimal number
  1348                          pint:
  1349  0eb0 20ba76             	jsr itoa
  1350  0eb3 4c060e             	jmp puts
  1351                          
  1352                          ; wait for a key -> D0 (Z set if it's 0)
  1353                          getkey:
  1354  0eb6 af00fc1b           	lda IO_KEYQ_SIZE
  1355  0eba 29ff00             	and #$ff
  1356  0ebd f0f7               	beq getkey
  1357  0ebf e220               	+A8
  1358  0ec1 af01fc1b           	lda IO_KEYQ_WAITING
  1359  0ec5 8f02fc1b           	sta IO_KEYQ_DEQUEUE
  1360  0ec9 c220               	+A16
  1361  0ecb 29ff00             	and #$ff
  1362  0ece 8500               	sta d0
  1363  0ed0 6402               	stz d0+2
  1364  0ed2 60                 	rts
  1365                          
  1366                          ; read a line into D_INBUF -> A0. N set (D0 = -1) if Ctrl-Z was pressed
  1367                          inputline:
  1368  0ed3 18a5386900028520...	+LEAD D_INBUF, a0
  1369  0ee2 64046406           	+CLR32 d1
  1370                          @l:
  1371  0ee6 20b60e             	jsr getkey
  1372  0ee9 c90d00             	cmp #13
  1373  0eec f042               	beq @cr
  1374  0eee c90800             	cmp #8
  1375  0ef1 f026               	beq @bs
  1376  0ef3 c91a00             	cmp #BRKKEY
  1377  0ef6 f05a               	beq @brk
  1378  0ef8 c92000             	cmp #' '
  1379  0efb 90e9               	bcc @l
  1380  0efd a504               	lda d1
  1381  0eff c9fa00             	cmp #250
  1382  0f02 b0e2               	bcs @l
  1383  0f04 e220               	+A8
  1384  0f06 a500               	lda d0
  1385  0f08 8720               	sta [a0]
  1386  0f0a c220               	+A16
  1387  0f0c e620d002e622       	+INC32 a0
  1388  0f12 e604               	inc d1
  1389  0f14 201d0d             	jsr putc
  1390  0f17 80cd               	bra @l
  1391                          @bs:
  1392  0f19 a504               	lda d1
  1393  0f1b f0c9               	beq @l
  1394  0f1d c604               	dec d1
  1395  0f1f a520d002c622c620   	+DEC32 a0
  1396  0f27 20d70d             	jsr pstr
  1397  0f2a 08200800           	!by 8,' ',8,0
  1398  0f2e 80b6               	bra @l
  1399                          @cr:
  1400  0f30 e220               	+A8
  1401  0f32 a900               	lda #0
  1402  0f34 8720               	sta [a0]
  1403  0f36 c220               	+A16
  1404  0f38 20ba0d             	jsr crlf
  1405  0f3b 18a5386900028520...	+LEAD D_INBUF, a0
  1406  0f4a 64006402           	+CLR32 d0
  1407  0f4e a90000             	lda #0				; Z set, N clear
  1408  0f51 60                 	rts
  1409                          @brk:
  1410  0f52 20d70d             	jsr pstr
  1411  0f55 5e5a0d00           	!tx "^Z",13,0
  1412  0f59 a9ffff             	lda #$ffff
  1413  0f5c 8500               	sta d0
  1414  0f5e 8502               	sta d0+2			; N set
  1415  0f60 60                 	rts
  1416                          
  1417                          ; ---------------------------------------------------------------- text scanning
  1418                          
  1419                          ; skip spaces at A5 (A = the next character)
  1420                          skipsp:
  1421  0f61 a73429ff00         	+GETC a5
  1422  0f66 c92000             	cmp #' '
  1423  0f69 d008               	bne +
  1424  0f6b e634d002e636       	+INC32 a5
  1425  0f71 80ee               	bra skipsp
  1426  0f73 60                 +	rts
  1427                          
  1428                          ; skip spaces at A5, then D0 = the next character (not taken). Z set at the end of the line
  1429                          peek:
  1430  0f74 20610f             	jsr skipsp
  1431  0f77 c9ac00             	cmp #TK_APOS			; a ' comment counts as the end of the line (D0 = 0),
  1432  0f7a d003               	bne cr_setd0			; so it can follow any statement
  1433  0f7c a90000             	lda #0
  1434                          cr_setd0:
  1435  0f7f 8500               	sta d0
  1436  0f81 6402               	stz d0+2
  1437  0f83 aa                 	tax				; Z set if it's 0
  1438  0f84 60                 	rts
  1439                          
  1440                          ; the next character must be D0, take it
  1441                          expect:
  1442  0f85 a500               	lda d0
  1443  0f87 48                 	pha
  1444  0f88 20740f             	jsr peek
  1445  0f8b 68                 	pla
  1446  0f8c 4500               	eor d0
  1447  0f8e 29ff00             	and #$ff
  1448  0f91 d007               	bne +
  1449  0f93 e634d002e636       	+INC32 a5
  1450  0f99 60                 	rts
  1451  0f9a a900004c4f1c       +	+ERROR E_SN
  1452                          
  1453                          ; is D0.B a letter? carry clear if so
  1454                          isalpha:
  1455  0fa0 a500               	lda d0
  1456  0fa2 29ff00             	and #$ff
  1457                          ; the same for A (keeps A, X, Y)
  1458                          cr_isal:
  1459  0fa5 c94100             	cmp #'A'
  1460  0fa8 900e               	bcc cr_no
  1461  0faa c95b00             	cmp #'Z'+1
  1462  0fad 9008               	bcc +
  1463  0faf c96100             	cmp #'a'
  1464  0fb2 9004               	bcc cr_no
  1465  0fb4 c97b00             	cmp #'z'+1			; carry clear if below
  1466  0fb7 60                 +	rts
  1467                          cr_no:
  1468  0fb8 38                 	sec
  1469  0fb9 60                 	rts
  1470                          
  1471                          ; is D0.B a digit? carry clear if so
  1472                          isdigit:
  1473  0fba a500               	lda d0
  1474  0fbc 29ff00             	and #$ff
  1475                          ; the same for A (keeps A, X, Y)
  1476                          cr_isdg:
  1477  0fbf c93000             	cmp #'0'
  1478  0fc2 90f4               	bcc cr_no
  1479  0fc4 c93a00             	cmp #'9'+1			; carry clear if below
  1480  0fc7 60                 	rts
  1481                          
  1482                          ; is D0.B the start of a jump target (a digit or the * of a label)? carry clear if so
  1483                          isjump:
  1484  0fc8 a500               	lda d0
  1485  0fca 29ff00             	and #$ff
  1486  0fcd c92a00             	cmp #'*'
  1487  0fd0 d0ed               	bne cr_isdg
  1488  0fd2 18                 	clc
  1489  0fd3 60                 	rts
  1490                          
  1491                          ; can D0.B be in a label (letters, digits, _)? carry clear if so
  1492                          islabel:
  1493  0fd4 a500               	lda d0
  1494  0fd6 29ff00             	and #$ff
  1495                          ; the same for A (keeps A, X, Y)
  1496                          cr_islab:
  1497  0fd9 c95f00             	cmp #'_'
  1498  0fdc f005               	beq +
  1499  0fde 20a50f             	jsr cr_isal
  1500  0fe1 b0dc               	bcs cr_isdg
  1501  0fe3 18                 +	clc
  1502  0fe4 60                 	rts
  1503                          
  1504                          ; A0 at a statement: move it to the ':' or the zero that ends it (keeps D1-D7/A1-A4)
  1505                          skipstmt:
  1506                          @l:
  1507  0fe5 a72029ff00         	+GETC a0
  1508  0fea f036               	beq @e
  1509  0fec c93a00             	cmp #':'
  1510  0fef f031               	beq @e
  1511  0ff1 c92200             	cmp #34
  1512  0ff4 d01a               	bne @t
  1513  0ff6 e620d002e622       	+INC32 a0
  1514                          @q:
  1515  0ffc a72029ff00         	+GETC a0
  1516  1001 f01f               	beq @e
  1517  1003 e620d002e622       	+INC32 a0
  1518  1009 c92200             	cmp #34
  1519  100c d0ee               	bne @q
  1520  100e 80d5               	bra @l
  1521                          @t:
  1522  1010 c98e00             	cmp #TK_REM
  1523  1013 f012               	beq skipeol
  1524  1015 c9ac00             	cmp #TK_APOS
  1525  1018 f00d               	beq skipeol
  1526  101a e620d002e622       	+INC32 a0
  1527  1020 80c3               	bra @l
  1528                          @e:
  1529  1022 8500               	sta d0
  1530  1024 6402               	stz d0+2
  1531  1026 60                 	rts
  1532                          
  1533                          ; A0 to the zero at the end of the line
  1534                          skipeol:
  1535  1027 a72029ff00         	+GETC a0
  1536  102c f008               	beq +
  1537  102e e620d002e622       	+INC32 a0
  1538  1034 80f1               	bra skipeol
  1539  1036 60                 +	rts
  1540                          
  1541                          ; A0 at the ':' or zero after a statement in line A1: go to the start of the next statement
  1542                          ; (into the next line if need be). N set (D0 = -1) at the end of the program
  1543                          nextstmt:
  1544  1037 a72029ff00         	+GETC a0
  1545  103c f008               	beq @nl
  1546  103e e620d002e622       	+INC32 a0
  1547  1044 801e               	bra @ok
  1548                          @nl:
  1549  1046 a724               	lda [a1]
  1550  1048 18                 	clc
  1551  1049 6524               	adc a1
  1552  104b 8524               	sta a1
  1553  104d 9002               	bcc +
  1554  104f e626               	inc a1+2
  1555  1051 a724               +	lda [a1]
  1556  1053 f017               	beq @end
  1557  1055 18                 	clc
  1558  1056 a524               	lda a1
  1559  1058 690600             	adc #LH
  1560  105b 8520               	sta a0
  1561  105d a526               	lda a1+2
  1562  105f 690000             	adc #0
  1563  1062 8522               	sta a0+2
  1564                          @ok:
  1565  1064 64006402           	+CLR32 d0
  1566  1068 a90000             	lda #0
  1567  106b 60                 	rts
  1568                          @end:
  1569  106c a9ffff             	lda #$ffff
  1570  106f 8500               	sta d0
  1571  1071 8502               	sta d0+2
  1572  1073 60                 	rts
  1573                          
  1574                          ; skip spaces at A0, D0 = the next byte (Z set if it's 0)
  1575                          peeka0:
  1576  1074 a72029ff00         	+GETC a0
  1577  1079 c92000             	cmp #' '
  1578  107c d008               	bne +
  1579  107e e620d002e622       	+INC32 a0
  1580  1084 80ee               	bra peeka0
  1581  1086 4c7f0f             +	jmp cr_setd0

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
     9  1089 a734               	lda [a5]
    10  108b e634d002e636       	+INC32 a5
    11  1091 29ff00             	and #$00ff
    12  1094 8500               	sta d0
    13  1096 60                 	rts
    14                          tk_peek5:				; A = d0 = the byte at A5 (not taken), Z set if 0
    15  1097 a734               	lda [a5]
    16  1099 29ff00             	and #$00ff
    17  109c 8500               	sta d0
    18  109e 60                 	rts
    19                          tk_put:					; the byte at A1 = A, A1 + 1. keeps A
    20  109f e220               	+A8
    21  10a1 8724               	sta [a1]
    22  10a3 c220               	+A16
    23  10a5 e624d002e626       	+INC32 a1
    24  10ab 60                 	rts
    25                          tk_g1:					; A = the byte at A1 (taken), Z set if 0
    26  10ac a724               	lda [a1]
    27  10ae e624d002e626       	+INC32 a1
    28  10b4 29ff00             	and #$00ff
    29  10b7 60                 	rts
    30                          tk_chk:					; Line too long unless A1 - A3 < MAXLINE
    31  10b8 a524               	lda a1
    32  10ba 38                 	sec
    33  10bb e52c               	sbc a3
    34  10bd c9f401             	cmp #MAXLINE
    35  10c0 b001               	bcs +
    36  10c2 60                 	rts
    37  10c3 a914004c4f1c       +	+ERROR E_LL
    38                          tk_wput:				; D_WORD(A6) + D2 = A (a byte), D2 + 1
    39  10c9 48                 	pha
    40  10ca a508               	lda d2
    41  10cc 18                 	clc
    42  10cd 698001             	adc #D_WORD
    43  10d0 a8                 	tay
    44  10d1 68                 	pla
    45  10d2 e220               	+A8
    46  10d4 9738               	sta [a6],y
    47  10d6 c220               	+A16
    48  10d8 e608               	inc d2
    49  10da 60                 	rts
    50                          
    51                          ; crunch the text at A5 into tokens at A1. Keywords are whole words, so they have to be
    52                          ; separated from names (FOR I=1 TO 10, not FORI=1TO10). Letters outside strings, REM and
    53                          ; DATA are made upper case. Returns A1 after the final zero
    54                          crunch:
    55  10db a524852ca526852e   	+MOV32 a1,a3			; start, for the length check
    56                          @l:
    57  10e3 20b810             	jsr tk_chk
    58  10e6 208910             	jsr tk_get5
    59  10e9 d003               	bne +
    60  10eb 82d901             	brl @end
    61  10ee c92200             +	cmp #'"'
    62  10f1 f02f               	beq @str
    63  10f3 c93f00             	cmp #'?'
    64  10f6 f019               	beq @print
    65  10f8 c92700             	cmp #$27
    66  10fb f01c               	beq @apos
    67  10fd c92a00             	cmp #'*'
    68  1100 f035               	beq @star
    69  1102 20a00f             	jsr isalpha
    70  1105 b003               	bcs +
    71  1107 829100             	brl @word
    72  110a a500               +	lda d0
    73  110c 209f10             	jsr tk_put
    74  110f 80d2               	bra @l
    75                          @print:
    76  1111 a99200             	lda #TK_PRINT
    77  1114 209f10             	jsr tk_put
    78  1117 80ca               	bra @l
    79                          @apos:
    80  1119 a9ac00             	lda #TK_APOS
    81  111c 209f10             	jsr tk_put
    82  111f 826101             	brl @raw
    83                          @str:
    84  1122 209f10             	jsr tk_put
    85                          @sl:
    86  1125 208910             	jsr tk_get5
    87  1128 d003               	bne +
    88  112a 829a01             	brl @end
    89  112d 209f10             +	jsr tk_put
    90  1130 c92200             	cmp #'"'
    91  1133 d0f0               	bne @sl
    92  1135 80ac               	bra @l
    93                          @star:
    94                          	; *name is a label at the start of a statement or after GOTO, GOSUB, THEN, ELSE,
    95                          	; RESTORE, RUN, RESUME or a comma (ON ... GOTO); anywhere else * multiplies
    96  1137 209f10             	jsr tk_put
    97  113a 209710             	jsr tk_peek5
    98  113d 20a00f             	jsr isalpha
    99  1140 b0a1               	bcs @l
   100  1142 a524               	lda a1
   101  1144 18                 	clc				; Y = the offset of the * from the start, minus 1
   102  1145 e52c               	sbc a3
   103  1147 a8                 	tay
   104                          @sb:
   105  1148 c00000             	cpy #0
   106  114b f020               	beq @lab			; the start of the line
   107  114d 88                 	dey
   108  114e b72c               	lda [a3],y
   109  1150 29ff00             	and #$00ff
   110  1153 c92000             	cmp #' '
   111  1156 f0f0               	beq @sb
   112  1158 8540               	sta t0
   113  115a a20800             	ldx #@aftere-@after-1
   114  115d bd9211             -	lda @after,x
   115  1160 29ff00             	and #$00ff
   116  1163 c540               	cmp t0
   117  1165 f006               	beq @lab
   118  1167 ca                 	dex
   119  1168 10f3               	bpl -
   120  116a 8276ff             	brl @l
   121                          @lab:
   122  116d 209710             	jsr tk_peek5
   123  1170 20d40f             	jsr islabel
   124  1173 9003               	bcc +
   125  1175 826bff             	brl @l
   126  1178 e634d002e636       +	+INC32 a5
   127  117e a500               	lda d0
   128  1180 c96100             	cmp #'a'
   129  1183 9008               	bcc @lu
   130  1185 c97b00             	cmp #'z'+1
   131  1188 b003               	bcs @lu
   132  118a 29df00             	and #$00df
   133                          @lu:
   134  118d 209f10             	jsr tk_put
   135  1190 80db               	bra @lab
   136                          @after:
   137  1192 3a2c888cc1a28b89...	!byte ':',',',TK_GOTO,TK_GOSUB,TK_THEN,TK_ELSE,TK_RESTORE,TK_RUN,TK_RESUME
   138                          @aftere:
   139                          @word:
   140                          	; a name or a keyword: letters and digits, then maybe $ % &
   141  119b 6408               	stz d2				; length
   142  119d a534d002c636c634   	+DEC32 a5
   143                          @wl:
   144  11a5 209710             	jsr tk_peek5
   145  11a8 20a00f             	jsr isalpha
   146  11ab 9005               	bcc @wc
   147  11ad 20ba0f             	jsr isdigit
   148  11b0 b01c               	bcs @wsfx
   149                          @wc:
   150  11b2 a500               	lda d0
   151  11b4 c96100             	cmp #'a'
   152  11b7 9003               	bcc @wu
   153  11b9 e92000             	sbc #$20
   154                          @wu:
   155  11bc e634d002e636       	+INC32 a5
   156  11c2 a608               	ldx d2
   157  11c4 e02800             	cpx #40
   158  11c7 b0dc               	bcs @wl				; much too long to be anything; the name check catches it
   159  11c9 20c910             	jsr tk_wput
   160  11cc 80d7               	bra @wl
   161                          @wsfx:
   162  11ce a500               	lda d0
   163  11d0 c92400             	cmp #'$'
   164  11d3 f01c               	beq @ws
   165  11d5 c92500             	cmp #'%'
   166  11d8 f017               	beq @ws
   167  11da c92600             	cmp #'&'
   168  11dd d01d               	bne @we
   169  11df a00100             	ldy #1
   170  11e2 b734               	lda [a5],y
   171  11e4 29ff00             	and #$00ff
   172  11e7 c94800             	cmp #'H'			; A&H.. would be odd; &H after a name is not a suffix
   173  11ea f010               	beq @we
   174  11ec c96800             	cmp #'h'
   175  11ef f00b               	beq @we
   176                          @ws:
   177  11f1 e634d002e636       	+INC32 a5
   178  11f7 a500               	lda d0
   179  11f9 20c910             	jsr tk_wput
   180                          @we:
   181  11fc a90000             	lda #0
   182  11ff 20c910             	jsr tk_wput
   183  1202 20d712             	jsr findkw
   184  1205 a500               	lda d0
   185  1207 d03f               	bne @kw
   186                          	; FNname / PROCname: the FN or PROC keyword, then the name
   187  1209 a08001             	ldy #D_WORD
   188  120c b738               	lda [a6],y
   189  120e c9464e             	cmp #'F'+'N'*256
   190  1211 d013               	bne @pr
   191  1213 a08201             	ldy #D_WORD+2
   192  1216 20cd12             	jsr tk_isal
   193  1219 b050               	bcs @name
   194  121b a9cc00             	lda #TK_FN
   195  121e 209f10             	jsr tk_put
   196  1221 a98201             	lda #D_WORD+2
   197  1224 8048               	bra @nl0
   198                          @pr:
   199  1226 c95052             	cmp #'P'+'R'*256
   200  1229 d040               	bne @name
   201  122b a08201             	ldy #D_WORD+2
   202  122e b738               	lda [a6],y
   203  1230 c94f43             	cmp #'O'+'C'*256
   204  1233 d036               	bne @name
   205  1235 a08401             	ldy #D_WORD+4
   206  1238 20cd12             	jsr tk_isal
   207  123b b02e               	bcs @name
   208  123d a9c000             	lda #TK_PROC
   209  1240 209f10             	jsr tk_put
   210  1243 a98401             	lda #D_WORD+4
   211  1246 8026               	bra @nl0
   212                          @kw:
   213  1248 c900ff             	cmp #TK_EXT*256
   214  124b 900e               	bcc @k1
   215  124d 48                 	pha
   216  124e a9ff00             	lda #TK_EXT			; a two byte token
   217  1251 209f10             	jsr tk_put
   218  1254 68                 	pla
   219  1255 209f10             	jsr tk_put
   220  1258 8288fe             	brl @l
   221                          @k1:
   222  125b 209f10             	jsr tk_put
   223  125e c98e00             	cmp #TK_REM
   224  1261 f020               	beq @raw
   225  1263 c98300             	cmp #TK_DATA
   226  1266 f028               	beq @data
   227  1268 8278fe             	brl @l
   228                          @name:
   229  126b a98001             	lda #D_WORD
   230                          @nl0:
   231  126e 8508               	sta d2
   232                          @nl:
   233  1270 a408               	ldy d2
   234  1272 b738               	lda [a6],y
   235  1274 29ff00             	and #$00ff
   236  1277 d003               	bne +
   237  1279 8267fe             	brl @l
   238  127c 209f10             +	jsr tk_put
   239  127f e608               	inc d2
   240  1281 80ed               	bra @nl
   241                          @raw:
   242                          	; the rest of the line as it is
   243  1283 20b810             	jsr tk_chk
   244  1286 208910             	jsr tk_get5
   245  1289 f03c               	beq @end
   246  128b 209f10             	jsr tk_put
   247  128e 80f3               	bra @raw
   248                          @data:
   249                          	; as it is, up to a ':' outside quotes
   250  1290 6404               	stz d1				; in quotes
   251                          @dl:
   252  1292 20b810             	jsr tk_chk
   253  1295 209710             	jsr tk_peek5
   254  1298 f027               	beq @end0
   255  129a c92200             	cmp #'"'
   256  129d d007               	bne @dq
   257  129f a504               	lda d1
   258  12a1 49ff00             	eor #$00ff
   259  12a4 8504               	sta d1
   260                          @dq:
   261  12a6 a504               	lda d1
   262  12a8 d00a               	bne @dc
   263  12aa a500               	lda d0
   264  12ac c93a00             	cmp #':'
   265  12af d003               	bne @dc
   266  12b1 822ffe             	brl @l
   267                          @dc:
   268  12b4 e634d002e636       	+INC32 a5
   269  12ba a500               	lda d0
   270  12bc 209f10             	jsr tk_put
   271  12bf 80d1               	bra @dl
   272                          @end0:
   273  12c1 e634d002e636       	+INC32 a5
   274                          @end:
   275  12c7 a90000             	lda #0
   276  12ca 4c9f10             	jmp tk_put
   277                          
   278                          ; is the byte at D_WORD+Y(A6) a letter? carry clear if so (d0 = it)
   279                          tk_isal:
   280  12cd b738               	lda [a6],y
   281  12cf 29ff00             	and #$00ff
   282  12d2 8500               	sta d0
   283  12d4 4ca00f             	jmp isalpha
   284                          
   285                          ; look up the word at D_WORD. D0 = its token, or 0. keeps the pseudo registers but d0
   286                          findkw:
   287  12d7 a25214             	ldx #kwtab
   288  12da a98000             	lda #$80
   289  12dd 20ec12             	jsr tk_find
   290  12e0 d009               	bne @r
   291  12e2 a26313             	ldx #kwtab2
   292  12e5 a901ff             	lda #TK_EXT*256+1		; two byte tokens
   293  12e8 20ec12             	jsr tk_find
   294                          @r:
   295  12eb 60                 	rts
   296                          
   297                          ; look in table X (numbered from A): D0 = the token, Z clear if found
   298                          tk_find:
   299  12ec 8540               	sta t0
   300                          @l:
   301  12ee bd0000             	lda+2 0,x
   302  12f1 29ff00             	and #$00ff
   303  12f4 f02a               	beq @no				; end of the table
   304  12f6 a08001             	ldy #D_WORD
   305  12f9 e220               	+A8
   306                          @c:
   307  12fb bd0000             	lda+2 0,x
   308  12fe d738               	cmp [a6],y
   309  1300 d00f               	bne @skip
   310  1302 e8                 	inx
   311  1303 c8                 	iny
   312  1304 c900               	cmp #0
   313  1306 d0f3               	bne @c
   314  1308 c220               	+A16
   315  130a a540               	lda t0
   316  130c 8500               	sta d0
   317  130e 6402               	stz d0+2
   318  1310 60                 	rts
   319                          @skip:
   320  1311 c220               	+A16
   321                          @s:
   322  1313 bd0000             	lda+2 0,x
   323  1316 e8                 	inx
   324  1317 29ff00             	and #$00ff
   325  131a d0f7               	bne @s
   326  131c e640               	inc t0
   327  131e 80ce               	bra @l
   328                          @no:
   329  1320 6400               	stz d0
   330  1322 6402               	stz d0+2
   331  1324 a90000             	lda #0
   332  1327 60                 	rts
   333                          
   334                          ; X = the address of string A (0 = the first) of the zero separated table X. uses A, Y
   335                          tk_nth:
   336  1328 a8                 	tay
   337  1329 f00c               	beq @r
   338                          @s:
   339  132b bd0000             	lda+2 0,x
   340  132e e8                 	inx
   341  132f 29ff00             	and #$00ff
   342  1332 d0f7               	bne @s
   343  1334 88                 	dey
   344  1335 d0f4               	bne @s
   345                          @r:
   346  1337 60                 	rts
   347                          
   348                          ; print keyword D0 (a token). keeps the pseudo registers
   349                          putkw:
   350  1338 a500               	lda d0
   351  133a 297f00             	and #$007f
   352  133d a25214             	ldx #kwtab
   353  1340 8009               	bra tk_putn
   354                          
   355                          ; print two byte keyword D0 (the TX_ number). keeps the pseudo registers
   356                          putkwx:
   357  1342 a500               	lda d0
   358  1344 291f00             	and #$001f
   359  1347 3a                 	dec
   360  1348 a26313             	ldx #kwtab2
   361                          ; print string A of table X (code bank). keeps the pseudo registers
   362                          tk_putn:
   363  134b 202813             	jsr tk_nth
   364  134e d422d420           	+PUSH32 a0
   365  1352 8620               	stx a0
   366  1354 a91d00             	lda #CB>>16
   367  1357 8522               	sta a0+2
   368  1359 20060e             	jsr puts
   369  135c 688520688522       	+POP32 a0
   370  1362 60                 	rts
   371                          
   372                          ; the keywords with two byte tokens ($ff, then 1, 2, ...)
   373                          kwtab2:
   374  1363 54494d4547455400...	!tx "TIMEGET",0,"TIME$",0,"TIMEYEAR",0,"TIMEMONTH",0,"TIMEDOM",0,"TIMEDOW",0
   375  1394 54494d45484f5552...	!tx "TIMEHOUR",0,"TIMEMINUTE",0,"TIMESECOND",0,"TIMEMS",0,"TIMEEPOCH",0
   376  13c4 48454c5000504143...	!tx "HELP",0,"PACK",0,"UNPACK",0,"GRADRECTANGLE",0,"GRADCIRCLE",0,"DITHER",0,"DRAWTEXT",0,"TEXTWIDTH",0,"MLIST",0,"INGEST",0
   377  1415 4f50454e00434c4f...	!tx "OPEN",0,"CLOSE",0,"WRITE",0,"KILL",0,"NAME",0,"PREFIX",0,"CATALOG",0,"FILER",0
   378  1445 4d4b44495200524d...	!tx "MKDIR",0,"RMDIR",0
   379  1451 00                 	!byte 0
   380                          
   381                          ; the keywords in token order (from $80). A word is a keyword only if it matches exactly
   382                          kwtab:
   383  1452 454e4400464f5200...	!tx "END",0,"FOR",0,"NEXT",0,"DATA",0,"INPUT",0,"DIM",0,"READ",0,"LET",0
   384  1477 474f544f0052554e...	!tx "GOTO",0,"RUN",0,"IF",0,"RESTORE",0,"GOSUB",0,"RETURN",0,"REM",0,"STOP",0
   385  14a1 4f4e00504f4b4500...	!tx "ON",0,"POKE",0,"PRINT",0,"CONT",0,"LIST",0,"CLEAR",0,"NEW",0,"CLS",0
   386  14c7 4c4f434154450043...	!tx "LOCATE",0,"COLOR",0,"WHILE",0,"WEND",0,"REPEAT",0,"UNTIL",0,"SWITCH",0,"CASE",0
   387  14f8 44454641554c5400...	!tx "DEFAULT",0,"ENDSWITCH",0,"ELSE",0,"ENDIF",0,"CALL",0,"MONITOR",0,"BYE",0,"DELETE",0
   388  152d 52414e444f4d495a...	!tx "RANDOMIZE",0,"TRON",0,"TROFF",0,"LINE",0,"'",0,"LOMEM",0,"HIMEM",0
   389  1555 4752005445585400...	!tx "GR",0,"TEXT",0,"GRCLS",0,"PLOT",0,"GRCOLOR",0,"RECTANGLE",0,"CIRCLE",0
   390  1581 46494c4c52454354...	!tx "FILLRECTANGLE",0,"FILLCIRCLE",0
   391  159a 4445460053574150...	!tx "DEF",0,"SWAP",0,"RENUM",0,"RESUME",0,"ERROR",0,"ELSEIF",0,"LABELS",0,"ARRAYS",0,"PROC",0
   392                          	; $c1
   393  15d0 5448454e00544f00...	!tx "THEN",0,"TO",0,"STEP",0,"AND",0,"OR",0,"XOR",0,"NOT",0,"MOD",0,"TAB",0,"SPC",0
   394  15f8 5553494e4700464e...	!tx "USING",0,"FN",0
   395                          	; $cd: functions
   396  1601 53474e00494e5400...	!tx "SGN",0,"INT",0,"FIX",0,"ABS",0,"SQR",0,"RND",0,"LOG",0,"LN",0
   397  1620 4c4f473130004558...	!tx "LOG10",0,"EXP",0,"SIN",0,"COS",0,"TAN",0,"ATN",0,"ASN",0,"ACS",0
   398  1642 504900524f4f5400...	!tx "PI",0,"ROOT",0,"PEEK",0,"FRE",0,"LEN",0,"ASC",0,"VAL",0,"CHR$",0
   399  1664 53545224004c4546...	!tx "STR$",0,"LEFT$",0,"RIGHT$",0,"MID$",0,"HEX$",0,"DEC",0,"INSTR",0
   400  168a 535452494e472400...	!tx "STRING$",0,"SPACE$",0,"UCASE$",0,"LCASE$",0,"INKEY$",0,"POS",0,"CINT",0
   401  16b7 4552520045524c00...	!tx "ERR",0,"ERL",0,"RNDBYTE",0,"IRND",0,"EOF",0,"LOF",0,"SAVE",0,"LOAD",0
   402  16de 00                 	!byte 0
   403                          
   404                          ; ---------------------------------------------------------------- LIST, DELETE
   405                          
   406                          ; parse a line range at A5: [n][-[m]] -> D6 = from, D7 = to. D5 = 1 if anything was given
   407                          range:
   408  16df 6418641a           	+CLR32 d6
   409  16e3 a9feff851ca9ffff...	+LDI32 DIRECT-1,d7
   410  16ed 64146416           	+CLR32 d5
   411  16f1 20740f             	jsr peek
   412  16f4 20ba0f             	jsr isdigit
   413  16f7 b01b               	bcs @dash
   414  16f9 204205             	jsr linenum
   415  16fc a5008518a502851a   	+MOV32 d0,d6
   416  1704 a500851ca502851e   	+MOV32 d0,d7
   417  170c a90100             	lda #1
   418  170f 8514               	sta d5
   419  1711 20740f             	jsr peek
   420                          @dash:
   421  1714 a500               	lda d0
   422  1716 29ff00             	and #$00ff
   423  1719 c92d00             	cmp #'-'
   424  171c d028               	bne @r
   425  171e e634d002e636       	+INC32 a5
   426  1724 a90100             	lda #1
   427  1727 8514               	sta d5
   428  1729 a9feff851ca9ffff...	+LDI32 DIRECT-1,d7
   429  1733 20740f             	jsr peek
   430  1736 20ba0f             	jsr isdigit
   431  1739 b00b               	bcs @r
   432  173b 204205             	jsr linenum
   433  173e a500851ca502851e   	+MOV32 d0,d7
   434                          @r:
   435  1746 60                 	rts
   436                          
   437                          ; d0:d1 = 0:the number of line A0. Z set if it's DIRECT (a direct command)
   438                          tk_lnum:
   439  1747 6400               	stz d0
   440  1749 6402               	stz d0+2
   441  174b a00200             	ldy #LNUM
   442  174e b720               	lda [a0],y
   443  1750 8504               	sta d1
   444  1752 c8                 	iny
   445  1753 c8                 	iny
   446  1754 b720               	lda [a0],y
   447  1756 8506               	sta d1+2
   448  1758 2504               	and d1
   449  175a c9ffff             	cmp #$ffff
   450  175d 60                 	rts
   451                          
   452                          ; A0 = the next line (A0 + its length). A = the next line's length, Z set if it's the end
   453                          tk_nxl:
   454  175e 18                 	clc
   455  175f a720               	lda [a0]
   456  1761 6520               	adc a0
   457  1763 8520               	sta a0
   458  1765 a522               	lda a0+2
   459  1767 690000             	adc #0
   460  176a 8522               	sta a0+2
   461  176c a720               	lda [a0]
   462  176e 60                 	rts
   463                          
   464                          st_list:
   465  176f 20df16             	jsr range
   466  1772 a5188500a51a8502   	+MOV32 d6,d0
   467  177a 20cb0a             	jsr findline
   468  177d 20499b             	jsr pgstart
   469                          @l:
   470  1780 a720               	lda [a0]
   471  1782 f054               	beq @done
   472  1784 204717             	jsr tk_lnum
   473  1787 a51ec506d004a51c...	+CMP32 d1,d7			; past the end of the range?
   474  1791 9045               	bcc @done
   475  1793 20ac18             	jsr listline
   476  1796 20db17             	jsr linelen			; the rows it took (a long line wraps)
   477  1799 a25000             	ldx #80
   478  179c af20fc1b           	lda IO_VIDMODE
   479  17a0 29ff00             	and #$00ff
   480  17a3 c90900             	cmp #9
   481  17a6 f003               	beq +
   482  17a8 a22800             	ldx #40
   483  17ab 8640               +	stx t0
   484  17ad a20100             	ldx #1
   485  17b0 a500               	lda d0
   486  17b2 c540               -	cmp t0
   487  17b4 9005               	bcc +
   488  17b6 e540               	sbc t0
   489  17b8 e8                 	inx
   490  17b9 80f7               	bra -
   491  17bb 8600               +	stx d0
   492  17bd 6402               	stz d0+2
   493  17bf d422d420           	+PUSH32 a0
   494  17c3 203e9c             	jsr pgrows			; a full screen: wait for space
   495  17c6 688520688522       	+POP32 a0
   496  17cc a500               	lda d0				; (-1: stop)
   497  17ce 3008               	bmi @done
   498  17d0 205e17             	jsr tk_nxl
   499  17d3 203019             	jsr brkkey
   500  17d6 f0a8               	beq @l
   501                          @done:
   502  17d8 4c1e04             	jmp ready
   503                          
   504                          ; how many characters LIST prints for line A0 -> D0. keeps everything else
   505                          linelen:
   506  17db d406d404           	+PUSH32 d1
   507  17df d40ad408           	+PUSH32 d2
   508  17e3 d40ed40c           	+PUSH32 d3
   509  17e7 d422d420           	+PUSH32 a0
   510  17eb d42ad428           	+PUSH32 a2
   511  17ef a5208528a522852a   	+MOV32 a0,a2
   512  17f7 204717             	jsr tk_lnum
   513  17fa 20ba76             	jsr itoa			; the number
   514  17fd a90100             	lda #1				; and the space after it
   515  1800 850c               	sta d3
   516  1802 a00000             	ldy #0
   517                          @n:
   518  1805 b720               	lda [a0],y
   519  1807 29ff00             	and #$00ff
   520  180a f005               	beq @t
   521  180c e60c               	inc d3
   522  180e c8                 	iny
   523  180f 80f4               	bra @n
   524                          @t:
   525  1811 a90600             	lda #LH
   526  1814 8544               	sta t1
   527  1816 6408               	stz d2				; in quotes
   528  1818 6404               	stz d1				; the last keyword
   529                          @l:
   530  181a a444               	ldy t1
   531  181c b728               	lda [a2],y
   532  181e 29ff00             	and #$00ff
   533  1821 f064               	beq @e
   534  1823 e644               	inc t1
   535  1825 c92200             	cmp #'"'
   536  1828 d009               	bne @q
   537  182a 48                 	pha
   538  182b a508               	lda d2
   539  182d 49ff00             	eor #$00ff
   540  1830 8508               	sta d2
   541  1832 68                 	pla
   542                          @q:
   543  1833 a608               	ldx d2
   544  1835 d04c               	bne @one
   545  1837 c98000             	cmp #$80
   546  183a 9047               	bcc @one
   547  183c c9ff00             	cmp #TK_EXT
   548  183f d00f               	bne @kw
   549  1841 a444               	ldy t1
   550  1843 b728               	lda [a2],y
   551  1845 e644               	inc t1
   552  1847 291f00             	and #$001f
   553  184a 3a                 	dec
   554  184b a26313             	ldx #kwtab2
   555  184e 8008               	bra @kn
   556                          @kw:
   557  1850 8504               	sta d1
   558  1852 297f00             	and #$007f
   559  1855 a25214             	ldx #kwtab
   560                          @kn:
   561  1858 202813             	jsr tk_nth
   562                          @kl:
   563  185b bd0000             	lda+2 0,x
   564  185e e8                 	inx
   565  185f 29ff00             	and #$00ff
   566  1862 f004               	beq @kd
   567  1864 e60c               	inc d3
   568  1866 80f3               	bra @kl
   569                          @kd:
   570  1868 a504               	lda d1
   571  186a c98e00             	cmp #TK_REM
   572  186d f005               	beq @raw
   573  186f c9ac00             	cmp #TK_APOS
   574  1872 d0a6               	bne @l
   575                          @raw:
   576  1874 a444               	ldy t1
   577  1876 b728               	lda [a2],y
   578  1878 29ff00             	and #$00ff
   579  187b f00a               	beq @e
   580  187d e644               	inc t1
   581  187f e60c               	inc d3
   582  1881 80f1               	bra @raw
   583                          @one:
   584  1883 e60c               	inc d3
   585  1885 8093               	bra @l
   586                          @e:
   587  1887 a50c               	lda d3
   588  1889 8500               	sta d0
   589  188b 6402               	stz d0+2
   590  188d 68852868852a       	+POP32 a2
   591  1893 688520688522       	+POP32 a0
   592  1899 68850c68850e       	+POP32 d3
   593  189f 68850868850a       	+POP32 d2
   594  18a5 688504688506       	+POP32 d1
   595  18ab 60                 	rts
   596                          
   597                          ; print line A0 (number, a space, the text). keeps A0
   598                          listline:
   599  18ac d422d420           	+PUSH32 a0
   600  18b0 d426d424           	+PUSH32 a1
   601  18b4 18                 	clc
   602  18b5 a520               	lda a0
   603  18b7 690600             	adc #LH
   604  18ba 8524               	sta a1
   605  18bc a522               	lda a0+2
   606  18be 690000             	adc #0
   607  18c1 8526               	sta a1+2
   608  18c3 204717             	jsr tk_lnum
   609  18c6 20b00e             	jsr pint
   610  18c9 20bf0d             	jsr space
   611  18cc 6404               	stz d1				; in quotes
   612                          @l:
   613  18ce 20ac10             	jsr tk_g1
   614  18d1 f048               	beq @e
   615  18d3 c92200             	cmp #'"'
   616  18d6 d009               	bne @t
   617  18d8 48                 	pha
   618  18d9 a504               	lda d1
   619  18db 49ff00             	eor #$00ff
   620  18de 8504               	sta d1
   621  18e0 68                 	pla
   622                          @t:
   623  18e1 a604               	ldx d1
   624  18e3 d027               	bne @c
   625  18e5 c98000             	cmp #$80
   626  18e8 9022               	bcc @c
   627  18ea c9ff00             	cmp #TK_EXT
   628  18ed d00a               	bne @k
   629  18ef 20ac10             	jsr tk_g1
   630  18f2 8500               	sta d0
   631  18f4 204213             	jsr putkwx
   632  18f7 80d5               	bra @l
   633                          @k:
   634  18f9 8500               	sta d0
   635  18fb 203813             	jsr putkw
   636  18fe a500               	lda d0
   637  1900 c98e00             	cmp #TK_REM
   638  1903 f00c               	beq @raw
   639  1905 c9ac00             	cmp #TK_APOS
   640  1908 f007               	beq @raw
   641  190a 80c2               	bra @l
   642                          @c:
   643  190c 202b19             	jsr tk_putc
   644  190f 80bd               	bra @l
   645                          @raw:
   646  1911 20ac10             	jsr tk_g1
   647  1914 f005               	beq @e
   648  1916 202b19             	jsr tk_putc
   649  1919 80f6               	bra @raw
   650                          @e:
   651  191b 20ba0d             	jsr crlf
   652  191e 688524688526       	+POP32 a1
   653  1924 688520688522       	+POP32 a0
   654  192a 60                 	rts
   655                          
   656                          ; print the byte in A (d0 = it)
   657                          tk_putc:
   658  192b 8500               	sta d0
   659  192d 4c1d0d             	jmp putc
   660                          
   661                          ; Ctrl-Z (the break key) waiting? Z clear (and the key taken) if so
   662                          brkkey:
   663  1930 af00fc1b           	lda IO_KEYQ_SIZE
   664  1934 29ff00             	and #$00ff
   665  1937 f015               	beq @r
   666  1939 e220               	+A8
   667  193b a91a               	lda #BRKKEY
   668  193d 8f04fc1b           	sta IO_KEYQ_FIND		; anywhere in the queue
   669  1941 c220               	+A16
   670  1943 6402               	stz d0+2
   671  1945 af05fc1b           	lda IO_KEYQ_FOUND
   672  1949 29ff00             	and #$00ff
   673  194c 8500               	sta d0
   674                          @r:
   675  194e 60                 	rts
   676                          
   677                          st_delete:
   678  194f 20df16             	jsr range
   679  1952 a5140516           	+TST32 d5
   680  1956 f05d               	beq @sn
   681                          @l:
   682  1958 a5188500a51a8502   	+MOV32 d6,d0
   683  1960 20cb0a             	jsr findline
   684  1963 a720               	lda [a0]
   685  1965 f03c               	beq @done
   686  1967 204717             	jsr tk_lnum
   687  196a a51ec506d004a51c...	+CMP32 d1,d7
   688  1974 902d               	bcc @done
   689  1976 a5048518a506851a   	+MOV32 d1,d6			; delete this one
   690  197e d41ad418           	+PUSH32 d6
   691  1982 d41ed41c           	+PUSH32 d7
   692  1986 a504851ca506851e   	+MOV32 d1,d7
   693  198e 6418641a           	+CLR32 d6
   694  1992 20fe0a             	jsr edit_line
   695  1995 68851c68851e       	+POP32 d7
   696  199b 68851868851a       	+POP32 d6
   697  19a1 80b5               	bra @l
   698                          @done:
   699  19a3 20990c             	jsr clear_all
   700  19a6 a04000a900009738...	+CLRD32 D_CONTPTR
   701  19b2 4c1e04             	jmp ready
   702                          @sn:
   703  19b5 a900004c4f1c       	+ERROR E_SN
   704                          
   705                          ; ---------------------------------------------------------------- running
   706                          
   707                          ; start the statement at A5 (or the ':' or end of line before it)
   708                          newstmt:
   709  19bb a05407             	ldy #D_STMTSP			; (STACKTOP, or the base of an FN/PROC call)
   710  19be b738               	lda [a6],y
   711  19c0 1b                 	tcs
   712  19c1 203019             	jsr brkkey			; Ctrl-Z? (even behind keys typed ahead)
   713  19c4 f003               	beq @nb
   714  19c6 4cef20             	jmp do_break
   715                          @nb:
   716  19c9 a01400b7388500c8...	+LDD32 D_VARBOT,d0		; temporaries start again (below the caller's, in a call)
   717  19d6 a05807b7388504c8...	+LDD32 D_TMPBASE,d1
   718  19e3 0504               	ora d1
   719  19e5 f014               	beq @tb
   720  19e7 a506c502d004a504...	+CMP32 d0,d1
   721  19f1 b008               	bcs @tb
   722  19f3 a5048500a5068502   	+MOV32 d1,d0
   723                          @tb:
   724  19fb a02000a5009738c8...	+STD32 d0,D_TMPPTR
   725                          	; low on space and some of the heap is dead: compact it now, while no temporary
   726                          	; string can be pointing into it
   727  1a08 a02400b738c8c817...	+TSTD32 D_GARBAGE
   728  1a11 f023               	beq @s
   729  1a13 a01c00             	ldy #D_STRTOP
   730  1a16 38                 	sec
   731  1a17 a500               	lda d0
   732  1a19 f738               	sbc [a6],y
   733  1a1b 8500               	sta d0
   734  1a1d c8                 	iny
   735  1a1e c8                 	iny
   736  1a1f a502               	lda d0+2
   737  1a21 f738               	sbc [a6],y
   738  1a23 8502               	sta d0+2
   739  1a25 a502c90200d005a5...	+CMPI32 $22000,d0
   740  1a31 b003               	bcs @s
   741  1a33 20bf7d             	jsr gc
   742                          @s:
   743  1a36 208910             	jsr tk_get5
   744  1a39 d003               	bne +
   745  1a3b 4cb51b             	jmp nextline
   746  1a3e c92000             +	cmp #' '
   747  1a41 f0f3               	beq @s
   748  1a43 c93a00             	cmp #':'
   749  1a46 f0ee               	beq @s
   750  1a48 a02c00             	ldy #D_STMT
   751  1a4b a534               	lda a5
   752  1a4d 38                 	sec
   753  1a4e e90100             	sbc #1
   754  1a51 9738               	sta [a6],y
   755  1a53 c8                 	iny
   756  1a54 c8                 	iny
   757  1a55 a536               	lda a5+2
   758  1a57 e90000             	sbc #0
   759  1a5a 9738               	sta [a6],y
   760  1a5c a500               	lda d0
   761  1a5e c98000             	cmp #$80
   762  1a61 907d               	bcc ns_let
   763  1a63 c9e800             	cmp #TK_MID
   764  1a66 d005               	bne @nm
   765  1a68 201c57             	jsr st_midset
   766  1a6b 8056               	bra after_stmt
   767                          @nm:
   768  1a6d c9f900             	cmp #TK_SAVE
   769  1a70 d006               	bne @nl
   770  1a72 20f995             	jsr st_save
   771  1a75 824b00             	brl after_stmt
   772                          @nl:
   773  1a78 c9fa00             	cmp #TK_LOAD
   774  1a7b d006               	bne @nk
   775  1a7d 207b96             	jsr st_load
   776  1a80 824000             	brl after_stmt
   777                          @nk:
   778  1a83 c9ff00             	cmp #TK_EXT
   779  1a86 d02e               	bne @nx
   780  1a88 208910             	jsr tk_get5			; a two byte token: TIMEGET, HELP... are statements
   781  1a8b c91600             	cmp #TX_OPEN			; the file statements: from a table
   782  1a8e 900f               	bcc @xs
   783  1a90 c92000             	cmp #TX_RMDIR+1
   784  1a93 b045               	bcs ns_sn
   785  1a95 e91500             	sbc #TX_OPEN-1			; (carry clear)
   786  1a98 0a                 	asl
   787  1a99 aa                 	tax
   788  1a9a fc148b             	jsr (fsttab,x)
   789  1a9d 8024               	bra after_stmt
   790                          @xs:
   791  1a9f a20000             	ldx #0
   792                          @xl:
   793  1aa2 bd091b             	lda tk_xst,x
   794  1aa5 f033               	beq ns_sn
   795  1aa7 c500               	cmp d0
   796  1aa9 f006               	beq @xf
   797  1aab e8                 	inx
   798  1aac e8                 	inx
   799  1aad e8                 	inx
   800  1aae e8                 	inx
   801  1aaf 80f1               	bra @xl
   802                          @xf:
   803  1ab1 fc0b1b             	jsr (tk_xst+2,x)
   804  1ab4 800d               	bra after_stmt
   805                          @nx:
   806  1ab6 c9c100             	cmp #TK_LASTST+1
   807  1ab9 b01f               	bcs ns_sn
   808  1abb 297f00             	and #$007f
   809  1abe 0a                 	asl
   810  1abf aa                 	tax
   811  1ac0 fc331b             	jsr (stmttab,x)
   812                          after_stmt:
   813  1ac3 20740f             	jsr peek
   814  1ac6 f00f               	beq @ns
   815  1ac8 a500               	lda d0
   816  1aca 29ff00             	and #$00ff
   817  1acd c93a00             	cmp #':'
   818  1ad0 f005               	beq @ns
   819  1ad2 c9a200             	cmp #TK_ELSE
   820  1ad5 d003               	bne ns_sn
   821                          @ns:
   822  1ad7 4cbb19             	jmp newstmt
   823                          ns_sn:
   824  1ada a900004c4f1c       	+ERROR E_SN
   825                          ns_let:
   826  1ae0 a500               	lda d0
   827  1ae2 c92a00             	cmp #'*'			; *label: nothing to do
   828  1ae5 d010               	bne @nl
   829                          @lb:
   830  1ae7 209710             	jsr tk_peek5
   831  1aea 20d40f             	jsr islabel
   832  1aed b0d4               	bcs after_stmt
   833  1aef e634d002e636       	+INC32 a5
   834  1af5 80f0               	bra @lb
   835                          @nl:
   836  1af7 a534d002c636c634   	+DEC32 a5
   837  1aff 20a00f             	jsr isalpha
   838  1b02 b0d6               	bcs ns_sn
   839  1b04 20bd2d             	jsr st_let
   840  1b07 80ba               	bra after_stmt
   841                          
   842                          ; the two byte statements: TX_ number, routine
   843                          tk_xst:
   844  1b09 0c008a980d009b6a...	!word TX_HELP,st_help,TX_PACK,st_pack,TX_UNPACK,st_unpack
   845  1b15 0f00084a10000e4a...	!word TX_GRADRECT,st_gradrect,TX_GRADCIRCLE,st_gradcircle,TX_DITHER,st_dither
   846  1b21 1200b77114006a66...	!word TX_DRAWTEXT,st_drawtext,TX_MLIST,st_mlist,TX_INGEST,st_ingest
   847  1b2d 0100a1820000       	!word TX_TIMEGET,st_timeget,0
   848                          
   849                          stmttab:
   850  1b33 1623832ac32be123...	!word st_end,st_for,st_next,st_data,st_input,st_dim,st_read,st_let
   851  1b43 85254b25c226b932...	!word st_goto,st_run,st_if,st_restore,st_gosub,st_return,st_rem,st_stop
   852  1b53 32262625dd2d8123...	!word st_on,st_poke,st_print,st_cont,st_list,st_clear,st_new,st_cls
   853  1b63 5c24ce245628d328...	!word st_locate,st_color,st_while,st_wend,st_repeat,st_until,st_switch,st_case
   854  1b73 5b2a55286b275528...	!word st_case,st_endsw,st_else,st_endif,st_call,st_monitor,st_monitor,st_delete
   855  1b83 1224f92306245431...	!word st_randomize,st_tron,st_troff,st_line,st_rem,st_lomem,st_himem
   856  1b91 09422542ab422d46...	!word st_gr,st_text,st_grcls,st_plot,st_grcolor,st_rect,st_circle,st_fillrect,st_fillcircle
   857  1ba3 474f6756b85f1c59...	!word st_def,st_swap,st_renum,st_resume,st_error,st_elseif,st_labels,st_arrays,st_proc
   858                          
   859                          ; the end of a line: go on to the next one
   860                          nextline:
   861  1bb5 a02800b7388520c8...	+LDD32 D_CURLIN,a0
   862  1bc2 204717             	jsr tk_lnum
   863  1bc5 f01f               	beq @direct
   864  1bc7 205e17             	jsr tk_nxl
   865  1bca f006               	beq @end
   866  1bcc 20e91b             	jsr enterline
   867  1bcf 4cbb19             	jmp newstmt
   868                          @end:
   869  1bd2 a06007b738c8c817...	+TSTD32 D_CALLFR		; the end of the program in an FN/PROC body
   870  1bdb f006               	beq @pend
   871  1bdd a91b004c4f1c       	+ERROR E_DF
   872                          @pend:
   873  1be3 20c48d             	jsr closeall			; the program ended: as END
   874                          @direct:
   875  1be6 4c1e04             	jmp ready
   876                          
   877                          ; make A0 the current line, A5 its start
   878                          enterline:
   879  1be9 a02800a5209738c8...	+STD32 a0,D_CURLIN
   880  1bf6 18                 	clc
   881  1bf7 a520               	lda a0
   882  1bf9 690600             	adc #LH
   883  1bfc 8534               	sta a5
   884  1bfe a522               	lda a0+2
   885  1c00 690000             	adc #0
   886  1c03 8536               	sta a5+2
   887  1c05 a05800e220a90097...	+CLRDB D_SLIF
   888  1c10 a05900b73829ff00   	+LDDB D_TRACE
   889  1c18 f01f               	beq @r
   890  1c1a a95b00             	lda #'['
   891  1c1d 202b19             	jsr tk_putc
   892  1c20 204717             	jsr tk_lnum
   893  1c23 20b00e             	jsr pint
   894  1c26 a95d00             	lda #']'
   895  1c29 202b19             	jsr tk_putc
   896  1c2c a02800b7388520c8...	+LDD32 D_CURLIN,a0
   897                          @r:
   898  1c39 60                 	rts
   899                          
   900                          ; go to line D0
   901                          goline:
   902  1c3a 20cb0a             	jsr findline
   903  1c3d a5040506           	+TST32 d1
   904  1c41 f006               	beq @us
   905  1c43 20e91b             	jsr enterline
   906  1c46 4cbb19             	jmp newstmt
   907                          @us:
   908  1c49 a902004c4f1c       	+ERROR E_US
   909                          
   910                          ; ---------------------------------------------------------------- errors and break
   911                          
   912                          ; error A (16 bits)
   913                          error:
   914  1c4f a2ffdf             	ldx #STACKTOP
   915  1c52 9a                 	txs
   916  1c53 48                 	pha				; the error
   917  1c54 a06007b738c8c817...	+TSTD32 D_CALLFR		; inside an FN/PROC body: not trapped
   918  1c5d 48                 	pha
   919  1c5e 200a05             	jsr toplevel
   920  1c61 68                 	pla
   921  1c62 8508               	sta d2
   922  1c64 68                 	pla
   923  1c65 8500               	sta d0
   924  1c67 6402               	stz d0+2
   925  1c69 c91700             	cmp #E_UP
   926  1c6c f013               	beq @num
   927  1c6e aa                 	tax
   928  1c6f bdc220             	lda gwnum,x
   929  1c72 29ff00             	and #$00ff
   930  1c75 a02407             	ldy #D_ERRNUM
   931  1c78 9738               	sta [a6],y
   932  1c7a c8                 	iny
   933  1c7b c8                 	iny
   934  1c7c a90000             	lda #0
   935  1c7f 9738               	sta [a6],y
   936                          @num:
   937  1c81 a500               	lda d0
   938  1c83 a02c079738         	+STD D_ERRCODE
   939  1c88 a02800b7388520c8...	+LDD32 D_CURLIN,a0
   940  1c95 204717             	jsr tk_lnum
   941  1c98 08                 	php
   942  1c99 a02807a5049738c8...	+STD32 d1,D_ERRLINE
   943  1ca6 28                 	plp
   944  1ca7 d00e               	bne @p
   945  1ca9 a02807a900009738...	+CLRD32 D_ERRLINE
   946  1cb5 806f               	bra @show			; direct commands aren't trapped
   947                          @p:
   948  1cb7 a508               	lda d2
   949  1cb9 d06b               	bne @show
   950  1cbb a02e07b73829ff00   	+LDDB D_ONERRF
   951  1cc3 f061               	beq @show
   952  1cc5 a02f07b73829ff00   	+LDDB D_INERR
   953  1ccd d057               	bne @show			; an error in the handler stops the program
   954  1ccf a00c07a5209738c8...	+STD32 a0,D_ERRLIN
   955  1cdc a02c00b7388540c8...	+LDD32 D_STMT,t0
   956  1ce9 a01007a5409738c8...	+STD32 t0,D_ERRSTMT
   957  1cf6 a500               	lda d0
   958  1cf8 851c               	sta d7
   959  1cfa a00807b7388500c8...	+LDD32 D_ONERR,d0
   960  1d07 20cb0a             	jsr findline
   961  1d0a a5040506           	+TST32 d1
   962  1d0e f012               	beq @nh
   963  1d10 a9ff00             	lda #$ff
   964  1d13 a02f07e2209738c2...	+STDB D_INERR
   965  1d1c 20e91b             	jsr enterline
   966  1d1f 4cbb19             	jmp newstmt
   967                          @nh:
   968  1d22 a51c               	lda d7
   969  1d24 8500               	sta d0
   970                          @show:
   971  1d26 a02f07e220a90097...	+CLRDB D_INERR
   972  1d31 a02c07b738         	+LDD D_ERRCODE			; (d0 was changed by tk_lnum)
   973  1d36 48                 	pha
   974  1d37 20f341             	jsr textback
   975  1d3a 20cd0d             	jsr col0
   976  1d3d a93f00             	lda #'?'
   977  1d40 202b19             	jsr tk_putc
   978  1d43 68                 	pla
   979  1d44 a2c41d             	ldx #errmsgs
   980  1d47 204b13             	jsr tk_putn
   981  1d4a a02c07b738         	+LDD D_ERRCODE
   982  1d4f c91700             	cmp #E_UP
   983  1d52 d017               	bne @e
   984  1d54 64006402           	+CLR32 d0
   985  1d58 a02407b7388504c8...	+LDD32 D_ERRNUM,d1
   986  1d65 20bf0d             	jsr space
   987  1d68 20b00e             	jsr pint
   988                          @e:
   989  1d6b 20d70d             	jsr pstr
   990  1d6e 206572726f7200     	!tx " error",0
   991                          ; " in <line>", a new line, no CONT, the control stack empty, and back to Ready
   992                          tk_stop:
   993  1d75 20a61d             	jsr inline
   994  1d78 20ba0d             	jsr crlf
   995  1d7b a04000a900009738...	+CLRD32 D_CONTPTR
   996  1d87 18a5386900288540...	+LEAD D_CSTTOP,t0
   997  1d96 a03000a5409738c8...	+STD32 t0,D_CSP
   998  1da3 4c1e04             	jmp ready
   999                          
  1000                          ; print " in <line>" unless it was a direct command
  1001                          inline:
  1002  1da6 a02800b7388520c8...	+LDD32 D_CURLIN,a0
  1003  1db3 204717             	jsr tk_lnum
  1004  1db6 f00b               	beq @r
  1005  1db8 20d70d             	jsr pstr
  1006  1dbb 20696e2000         	!tx " in ",0
  1007  1dc0 4cb00e             	jmp pint
  1008                          @r:
  1009  1dc3 60                 	rts
  1010                          
  1011                          errmsgs:
  1012  1dc4 53796e746178004f...	!tx "Syntax",0,"Out of memory",0,"Undefined line",0,"Type mismatch",0
  1013  1df6 4f766572666c6f77...	!tx "Overflow",0,"Division by zero",0,"Illegal function call",0
  1014  1e26 4e45585420776974...	!tx "NEXT without FOR",0,"RETURN without GOSUB",0,"Out of DATA",0
  1015  1e58 4261642073756273...	!tx "Bad subscript",0,"Redimensioned array",0,"String too long",0
  1016  1e8a 43616e277420636f...	!tx "Can't continue",0,"Formula too complex",0,"WEND without WHILE",0
  1017  1ec0 554e54494c207769...	!tx "UNTIL without REPEAT",0,"WHILE without WEND",0,"IF without ENDIF",0
  1018  1ef9 5357495443482077...	!tx "SWITCH without ENDSWITCH",0,"Line too long",0,"Undefined function",0
  1019  1f33 524553554d452077...	!tx "RESUME without",0,"Unprintable",0,"Illegal direct",0,"Undefined label",0,"Array not dimensioned",0
  1020  1f83 4445462077697468...	!tx "DEF without END",0,"END FN without RETURN",0,"END PROC without PROC",0
  1021  1fbf 4e6f742061207061...	!tx "Not a packed program",0,"Packed by another BASIC version",0
  1022  1ff4 4261642066696c65...	!tx "Bad file number",0,"File not found",0,"Bad file mode",0,"File already open",0
  1023  2033 4465766963652049...	!tx "Device I/O error",0,"File already exists",0,"Disk full",0,"Input past end",0
  1024  2071 4261642066696c65...	!tx "Bad file name",0,"Too many files",0,"Device unavailable",0,"Permission denied",0
  1025  20b3 50617468206e6f74...	!tx "Path not found",0
  1026                          
  1027                          ; the error numbers ERR gives (the GW-BASIC numbers where there is one), by error
  1028                          gwnum:
  1029  20c2 0207080d060b0501...	!byte 2,7,8,13,6,11,5,1,3,4,9,10,15,17,16,30,31,29,32,33,23,18,20,0,12,8,35,36,37,38
  1030  20e0 2728               	!byte 39,40
  1031  20e2 34353637393a3d3e...	!byte 52,53,54,55,57,58,61,62,64,67,68,70,76
  1032                          
  1033                          ; Ctrl-Z: stop, remembering where for CONT
  1034                          do_break:
  1035  20ef 20f341             	jsr textback
  1036  20f2 20cd0d             	jsr col0
  1037  20f5 a06007b738c8c817...	+TSTD32 D_CALLFR
  1038  20fe f009               	beq @top
  1039  2100 200a05             	jsr toplevel			; stopped inside an FN/PROC: no CONT
  1040  2103 204d21             	jsr tk_break
  1041  2106 4c751d             	jmp tk_stop
  1042                          @top:
  1043  2109 a04000a5349738c8...	+STD32 a5,D_CONTPTR
  1044  2116 a02800b7388520c8...	+LDD32 D_CURLIN,a0
  1045  2123 a03c00a5209738c8...	+STD32 a0,D_CONTLIN
  1046  2130 204717             	jsr tk_lnum
  1047  2133 d00c               	bne @p
  1048  2135 a04000a900009738...	+CLRD32 D_CONTPTR		; can't continue a direct command
  1049                          @p:
  1050  2141 204d21             	jsr tk_break
  1051  2144 20a61d             	jsr inline
  1052  2147 20ba0d             	jsr crlf
  1053  214a 4c1e04             	jmp ready
  1054                          
  1055                          tk_break:
  1056  214d 20d70d             	jsr pstr
  1057  2150 427265616b00       	!tx "Break",0
  1058  2156 60                 	rts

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
    12  2157 20740f             	jsr peek
    13  215a a500               	lda d0
    14  215c 29ff00             	and #$00ff
    15  215f 60                 	rts
    16                          
    17                          ; A = the byte at A0, A0 + 1, Z set if it's 0
    18                          fl_getb:
    19  2160 a720               	lda [a0]
    20  2162 e620d002e622       	+INC32 a0
    21  2168 29ff00             	and #$00ff
    22  216b 60                 	rts
    23                          
    24                          ; A0 to the next token outside strings: A = it, carry clear. carry set at the end of the
    25                          ; line, or at REM or '
    26                          fl_tok:
    27  216c 206021             	jsr fl_getb
    28  216f f01d               	beq @no
    29  2171 c92200             	cmp #34
    30  2174 d00c               	bne @t
    31                          @q:
    32  2176 206021             	jsr fl_getb
    33  2179 f013               	beq @no
    34  217b c92200             	cmp #34
    35  217e d0f6               	bne @q
    36  2180 80ea               	bra fl_tok
    37                          @t:
    38  2182 c98e00             	cmp #TK_REM
    39  2185 f007               	beq @no
    40  2187 c9ac00             	cmp #TK_APOS
    41  218a f002               	beq @no
    42  218c 18                 	clc
    43  218d 60                 	rts
    44                          @no:
    45  218e 38                 	sec
    46  218f 60                 	rts
    47                          
    48                          ; t0 = the long at [A0],Y
    49                          fl_ld0:
    50  2190 b720               	lda [a0],y
    51  2192 8540               	sta t0
    52  2194 c8                 	iny
    53  2195 c8                 	iny
    54  2196 b720               	lda [a0],y
    55  2198 8542               	sta t0+2
    56  219a 60                 	rts
    57                          
    58                          ; the long at [A0],Y = t0
    59                          fl_st0:
    60  219b a540               	lda t0
    61  219d 9720               	sta [a0],y
    62  219f c8                 	iny
    63  21a0 c8                 	iny
    64  21a1 a542               	lda t0+2
    65  21a3 9720               	sta [a0],y
    66  21a5 60                 	rts
    67                          
    68                          ; the long at [A2],Y to the pseudo register at X (a direct page address). Y + 4
    69                          fl_ldl:
    70  21a6 b728               	lda [a2],y
    71  21a8 9500               	sta 0,x
    72  21aa c8                 	iny
    73  21ab c8                 	iny
    74  21ac b728               	lda [a2],y
    75  21ae 9502               	sta 2,x
    76  21b0 c8                 	iny
    77  21b1 c8                 	iny
    78  21b2 60                 	rts
    79                          
    80                          ; copy 16 bytes (fl_cpv) or A words (fl_cpn) in the block: from D_x (X) to D_y (Y)
    81                          fl_cpv:
    82  21b3 a90800             	lda #8
    83                          fl_cpn:
    84  21b6 8540               	sta t0
    85                          @l:
    86  21b8 5a                 	phy
    87  21b9 9b                 	txy
    88  21ba b738               	lda [a6],y
    89  21bc 7a                 	ply
    90  21bd 9738               	sta [a6],y
    91  21bf e8                 	inx
    92  21c0 e8                 	inx
    93  21c1 c8                 	iny
    94  21c2 c8                 	iny
    95  21c3 c640               	dec t0
    96  21c5 d0f1               	bne @l
    97  21c7 60                 	rts
    98                          
    99                          ; A = the type of the innermost multi-line FN/PROC call (FN_TYPE), 0 if none. -> A0 frame
   100                          fl_calltype:
   101  21c8 a06007b7388520c8...	+LDD32 D_CALLFR, a0
   102  21d5 0520               	ora a0
   103  21d7 f005               	beq @r
   104  21d9 a0d001             	ldy #FN_TYPE
   105  21dc b720               	lda [a0],y
   106                          @r:
   107  21de 60                 	rts
   108                          
   109                          ; A0 = D_CSP, A1 = the top of the control stack
   110                          fl_csp:
   111  21df a03000b7388520c8...	+LDD32 D_CSP, a0
   112  21ec 18a5386900288524...	+LEAD D_CSTTOP, a1
   113  21fb 60                 	rts
   114                          
   115                          ; A = the type of the frame on top of the control stack (A0), 0 (Z set) if it's empty
   116                          fl_toptype:
   117  21fc 20df21             	jsr fl_csp
   118                          ; A = the type of the frame at A0, 0 (Z set) if A0 is at the top (A1)
   119                          fl_type:
   120  21ff a522c526d004a520...	+CMP32 a1, a0
   121  2209 b003               	bcs @e
   122  220b a720               	lda [a0]			; FR_TYPE
   123  220d 60                 	rts
   124                          @e:
   125  220e a90000             	lda #0
   126  2211 60                 	rts
   127                          
   128                          ; A0 to the next frame
   129                          fl_skip:
   130  2212 18a5206934008520...	+ADDI32 FRAME, a0
   131  2221 60                 	rts
   132                          
   133                          ; drop the frame at A0 and everything above it: D_CSP = A0 + FRAME
   134                          fl_pop:
   135  2222 201222             	jsr fl_skip
   136  2225 a03000a5209738c8...	+STD32 a0, D_CSP
   137  2232 60                 	rts
   138                          
   139                          ; the frame at A0 -> D_CURLIN, A5, D_SLIF
   140                          fl_resume:
   141  2233 a00800             	ldy #FR_LINE
   142  2236 209021             	jsr fl_ld0
   143  2239 a02800a5409738c8...	+STD32 t0, D_CURLIN
   144  2246 a00c00             	ldy #FR_TEXT
   145  2249 b720               	lda [a0],y
   146  224b 8534               	sta a5
   147  224d c8                 	iny
   148  224e c8                 	iny
   149  224f b720               	lda [a0],y
   150  2251 8536               	sta a5+2
   151  2253 a03000             	ldy #FR_SLIF
   152  2256 b720               	lda [a0],y
   153  2258 a05800e2209738c2...	+STDB D_SLIF
   154  2261 60                 	rts
   155                          
   156                          ; push a frame of type A that comes back to A5 in this line -> A0
   157                          fl_pushf:
   158  2262 48                 	pha
   159  2263 20a425             	jsr pushframe
   160  2266 68                 	pla
   161  2267 8720               	sta [a0]			; FR_TYPE
   162  2269 a02800b7388540c8...	+LDD32 D_CURLIN, t0
   163  2276 a00800             	ldy #FR_LINE
   164  2279 209b21             	jsr fl_st0
   165  227c a5348540a5368542   	+MOV32 a5, t0
   166  2284 a00c00             	ldy #FR_TEXT
   167  2287 209b21             	jsr fl_st0
   168  228a a05800b73829ff00   	+LDDB D_SLIF
   169  2292 a03000             	ldy #FR_SLIF
   170  2295 e220               	+A8
   171  2297 9720               	sta [a0],y
   172  2299 c220               	+A16
   173  229b 60                 	rts
   174                          
   175                          ; Z set if FR_VAR of the frame at A0 is D7
   176                          fl_isvar:
   177  229c a00400             	ldy #FR_VAR
   178  229f b720               	lda [a0],y
   179  22a1 c51c               	cmp d7
   180  22a3 d006               	bne @r
   181  22a5 c8                 	iny
   182  22a6 c8                 	iny
   183  22a7 b720               	lda [a0],y
   184  22a9 c51e               	cmp d7+2
   185                          @r:
   186  22ab 60                 	rts
   187                          
   188                          ; start scanning statements: A0 = A5, A1 = D_CURLIN, D5 = 0 (nesting), past this statement
   189                          fl_scan0:
   190  22ac a5348520a5368522   	+MOV32 a5, a0
   191  22b4 a02800b7388524c8...	+LDD32 D_CURLIN, a1
   192  22c1 6414               	stz d5
   193  22c3 6416               	stz d5+2
   194  22c5 4ce50f             	jmp skipstmt
   195                          
   196                          ; the next statement (nextstmt), then its first byte (peeka0): A = it, carry clear.
   197                          ; carry set at the end of the program
   198                          fl_nextpk:
   199  22c8 203710             	jsr nextstmt
   200  22cb 300a               	bmi @e
   201  22cd 207410             	jsr peeka0
   202  22d0 a500               	lda d0
   203  22d2 29ff00             	and #$00ff
   204  22d5 18                 	clc
   205  22d6 60                 	rts
   206                          @e:
   207  22d7 38                 	sec
   208  22d8 60                 	rts
   209                          
   210                          ; carry on at A0 + 1 in line A1 (past the keyword found): after_stmt
   211                          fl_past:
   212  22d9 e620d002e622       	+INC32 a0
   213  22df 20e522             	jsr fl_go
   214  22e2 4cc31a             	jmp after_stmt
   215                          
   216                          ; A5 = A0, D_CURLIN = A1, not in a one line IF
   217                          fl_go:
   218  22e5 a5208534a5228536   	+MOV32 a0, a5
   219  22ed a02800a5249738c8...	+STD32 a1, D_CURLIN
   220  22fa a05800e220a90097...	+CLRDB D_SLIF
   221  2305 60                 	rts
   222                          
   223                          ; RUN: clear everything, no CONT
   224                          fl_clr:
   225  2306 20990c             	jsr clear_all
   226  2309 a04000a900009738...	+CLRD32 D_CONTPTR
   227  2315 60                 	rts
   228                          
   229                          ; ---------------------------------------------------------------- simple statements
   230                          
   231                          st_end:
   232  2316 205721             	jsr fl_peek
   233  2319 c9c000             	cmp #TK_PROC
   234  231c f017               	beq @proc
   235  231e c9cc00             	cmp #TK_FN
   236  2321 f026               	beq @fn
   237  2323 a04000a900009738...	+CLRD32 D_CONTPTR
   238  232f 20c48d             	jsr closeall
   239  2332 4c1e04             	jmp ready
   240                          @proc:
   241  2335 e634d002e636       	+INC32 a5
   242  233b 20c821             	jsr fl_calltype
   243  233e c90200             	cmp #2
   244  2341 f00c               	beq endcall
   245  2343 a91d004c4f1c       	+ERROR E_EP
   246                          @fn:
   247  2349 a91c004c4f1c       	+ERROR E_EF			; an FN has to end with RETURN value
   248                          
   249                          ; the end of a multi-line FN/PROC: drop its control stack, back to ucall
   250                          endcall:
   251  234f 20df21             	jsr fl_csp
   252                          @l:
   253  2352 20ff21             	jsr fl_type
   254  2355 f017               	beq @r
   255  2357 c90500             	cmp #F_CALL
   256  235a 08                 	php
   257  235b 201222             	jsr fl_skip
   258  235e 28                 	plp
   259  235f d0f1               	bne @l
   260  2361 a03000a5209738c8...	+STD32 a0, D_CSP
   261                          @r:
   262  236e a05407             	ldy #D_STMTSP
   263  2371 b738               	lda [a6],y
   264  2373 1b                 	tcs
   265  2374 60                 	rts
   266                          
   267                          st_stop:
   268  2375 4cef20             	jmp do_break
   269                          
   270                          st_new:
   271  2378 20790c             	jsr do_new
   272  237b 4c1e04             	jmp ready
   273                          
   274                          st_clear:
   275  237e 4c990c             	jmp clear_all
   276                          
   277                          st_cont:
   278  2381 a04000b7388540c8...	+LDD32 D_CONTPTR, t0
   279  238e 0540               	ora t0
   280  2390 f03c               	beq @cn
   281  2392 a5408534a5428536   	+MOV32 t0, a5
   282  239a a04000a900009738...	+CLRD32 D_CONTPTR
   283  23a6 a03c00b7388540c8...	+LDD32 D_CONTLIN, t0
   284  23b3 a02800a5409738c8...	+STD32 t0, D_CURLIN
   285  23c0 a05800e220a90097...	+CLRDB D_SLIF
   286  23cb 4cbb19             	jmp newstmt
   287                          @cn:
   288  23ce a90d004c4f1c       	+ERROR E_CN
   289                          
   290                          st_rem:
   291  23d4 a5348520a5368522   	+MOV32 a5, a0
   292  23dc 202710             	jsr skipeol
   293  23df 800b               	bra fl_seta5
   294                          
   295                          st_data:
   296  23e1 a5348520a5368522   	+MOV32 a5, a0
   297  23e9 20e50f             	jsr skipstmt
   298                          fl_seta5:
   299  23ec a5208534a5228536   	+MOV32 a0, a5
   300  23f4 60                 	rts
   301                          
   302                          st_monitor:
   303  23f5 5c03001c           	jml $1c0003
   304                          
   305                          st_tron:
   306  23f9 a9ff00             	lda #$ff
   307  23fc a05900e2209738c2...	+STDB D_TRACE
   308  2405 60                 	rts
   309                          st_troff:
   310  2406 a05900e220a90097...	+CLRDB D_TRACE
   311  2411 60                 	rts
   312                          
   313                          st_randomize:
   314  2412 205721             	jsr fl_peek			; the random numbers come from the machine: nothing to seed
   315  2415 f008               	beq @r
   316  2417 c93a00             	cmp #':'
   317  241a f003               	beq @r
   318  241c 4c343b             	jmp eval
   319                          @r:
   320  241f 60                 	rts
   321                          
   322                          st_cls:
   323  2420 e220               	+A8
   324  2422 a920               	lda #' '
   325  2424 8f12fc1b           	sta IO_CON_CHAROUT
   326  2428 a500               	lda d0
   327  242a 8f10fc1b           	sta IO_CON_CLS
   328  242e a900               	lda #0
   329  2430 8f14fc1b           	sta IO_CON_CURSORH
   330  2434 8f15fc1b           	sta IO_CON_CURSORV
   331  2438 c220               	+A16
   332  243a 60                 	rts
   333                          
   334                          ; D0 = 1, D1 = 2: gargs
   335                          fl_g12:
   336  243b a90100             	lda #1
   337  243e 8500               	sta d0
   338  2440 6402               	stz d0+2
   339  2442 1a                 	inc
   340  2443 8504               	sta d1
   341  2445 6406               	stz d1+2
   342  2447 4c3e41             	jmp gargs
   343                          
   344                          ; D1 must be below 16
   345                          fl_lt16:
   346  244a a506               	lda d1+2
   347  244c d008               	bne fl_fc
   348  244e a504               	lda d1
   349  2450 c91000             	cmp #16
   350  2453 b001               	bcs fl_fc
   351  2455 60                 	rts
   352                          
   353                          fl_fc:
   354  2456 a906004c4f1c       	+ERROR E_FC
   355                          
   356                          ; LOCATE(column, row) or LOCATE(row): move the text cursor (0 based)
   357                          st_locate:
   358  245c 203b24             	jsr fl_g12
   359  245f a0c001b738850cc8...	+LDD32 D_GARG, d3		; column
   360  246c a0c401b7388508c8...	+LDD32 D_GARG+4, d2		; row
   361  2479 a0e001b738         	+LDD D_GCNT
   362  247e c90100             	cmp #1
   363  2481 d00c               	bne @chk
   364  2483 a50c8508a50e850a   	+MOV32 d3, d2			; just a row: column 0
   365  248b 640c640e           	+CLR32 d3
   366                          @chk:
   367  248f a25000             	ldx #80
   368  2492 a02200             	ldy #34
   369  2495 e220               	+A8
   370  2497 af20fc1b           	lda IO_VIDMODE
   371  249b c909               	cmp #9
   372  249d c220               	+A16
   373  249f f006               	beq @s
   374  24a1 a22800             	ldx #40
   375  24a4 a01100             	ldy #17
   376                          @s:
   377  24a7 8640               	stx t0
   378  24a9 8444               	sty t1
   379  24ab a50e               	lda d3+2
   380  24ad 050a               	ora d2+2
   381  24af d0a5               	bne fl_fc
   382  24b1 a50c               	lda d3
   383  24b3 c540               	cmp t0
   384  24b5 b09f               	bcs fl_fc
   385  24b7 a508               	lda d2
   386  24b9 c544               	cmp t1
   387  24bb b099               	bcs fl_fc
   388  24bd e220               	+A8
   389  24bf a50c               	lda d3
   390  24c1 8f14fc1b           	sta IO_CON_CURSORH
   391  24c5 a508               	lda d2
   392  24c7 8f15fc1b           	sta IO_CON_CURSORV
   393  24cb c220               	+A16
   394  24cd 60                 	rts
   395                          
   396                          ; COLOR(foreground [, background]): text colors, 0-15
   397                          st_color:
   398  24ce 203b24             	jsr fl_g12
   399  24d1 a0c001b7388504c8...	+LDD32 D_GARG, d1
   400  24de 204a24             	jsr fl_lt16
   401  24e1 e220               	+A8
   402  24e3 af11fc1b           	lda IO_CON_COLOR
   403  24e7 c220               	+A16
   404  24e9 29f000             	and #$f0
   405  24ec 0504               	ora d1
   406  24ee 8508               	sta d2
   407  24f0 a0e001b738         	+LDD D_GCNT
   408  24f5 c90200             	cmp #2
   409  24f8 d021               	bne @set
   410  24fa a0c401b7388504c8...	+LDD32 D_GARG+4, d1
   411  2507 204a24             	jsr fl_lt16
   412  250a a504               	lda d1
   413  250c 0a                 	asl
   414  250d 0a                 	asl
   415  250e 0a                 	asl
   416  250f 0a                 	asl
   417  2510 8540               	sta t0
   418  2512 a508               	lda d2
   419  2514 290f00             	and #$0f
   420  2517 0540               	ora t0
   421  2519 8508               	sta d2
   422                          @set:
   423  251b e220               	+A8
   424  251d a508               	lda d2
   425  251f 8f11fc1b           	sta IO_CON_COLOR
   426  2523 c220               	+A16
   427  2525 60                 	rts
   428                          
   429                          ; POKE address, byte
   430                          st_poke:
   431  2526 20697f             	jsr evaladdr
   432  2529 d406d404           	+PUSH32 d1
   433  252d a92c00850020850f   	+EXPECT ','
   434  2535 20737f             	jsr evalbyte
   435  2538 688520688522       	+POP32 a0
   436  253e e220               	+A8
   437  2540 a504               	lda d1
   438  2542 8720               	sta [a0]
   439  2544 c220               	+A16
   440  2546 60                 	rts
   441                          
   442                          ; CALL address [, D0 [, D1 ...]]
   443                          st_call:
   444  2547 206e85             	jsr docall
   445  254a 60                 	rts
   446                          
   447                          ; ---------------------------------------------------------------- RUN, GOTO, GOSUB, ON
   448                          
   449                          st_run:
   450  254b 205721             	jsr fl_peek
   451  254e 20c80f             	jsr isjump
   452  2551 b013               	bcs @top
   453  2553 20bb05             	jsr jumpline
   454  2556 d402d400           	+PUSH32 d0
   455  255a 200623             	jsr fl_clr
   456  255d 688500688502       	+POP32 d0
   457  2563 4c3a1c             	jmp goline
   458                          @top:
   459  2566 200623             	jsr fl_clr
   460  2569 18a5386900408520...	+LEAD D_SIZE, a0
   461  2578 a720               	lda [a0]
   462  257a f006               	beq @r
   463  257c 20e91b             	jsr enterline
   464  257f 4cbb19             	jmp newstmt
   465                          @r:
   466  2582 4c1e04             	jmp ready
   467                          
   468                          st_goto:
   469  2585 20bb05             	jsr jumpline
   470  2588 4c3a1c             	jmp goline
   471                          
   472                          st_gosub:
   473  258b 20bb05             	jsr jumpline
   474  258e d402d400           	+PUSH32 d0
   475  2592 209e25             	jsr gosubframe
   476  2595 688500688502       	+POP32 d0
   477  259b 4c3a1c             	jmp goline
   478                          
   479                          ; push a GOSUB frame returning to A5
   480                          gosubframe:
   481  259e a90200             	lda #F_GOSUB
   482  25a1 4c6222             	jmp fl_pushf
   483                          
   484                          ; make room for a frame on the control stack -> A0
   485                          pushframe:
   486  25a4 a03000b7388520c8...	+LDD32 D_CSP, a0
   487  25b1 38a520e934008520...	+SUBI32 FRAME, a0
   488  25c0 18a5386900088524...	+LEAD D_CSTBOT, a1
   489  25cf a522c526d004a520...	+CMP32 a1, a0
   490  25d9 900e               	bcc @om
   491  25db a03000a5209738c8...	+STD32 a0, D_CSP
   492  25e8 60                 	rts
   493                          @om:
   494  25e9 a901004c4f1c       	+ERROR E_OM
   495                          
   496                          st_return:
   497  25ef 205721             	jsr fl_peek			; RETURN value: the end of an FN
   498  25f2 f018               	beq @g
   499  25f4 c93a00             	cmp #':'
   500  25f7 f013               	beq @g
   501  25f9 c9a200             	cmp #TK_ELSE
   502  25fc f00e               	beq @g
   503  25fe 20c821             	jsr fl_calltype
   504  2601 c90100             	cmp #1
   505  2604 d026               	bne @rg
   506  2606 20343b             	jsr eval
   507  2609 4c4f23             	jmp endcall
   508                          @g:
   509  260c 20df21             	jsr fl_csp
   510                          @l:
   511  260f 20ff21             	jsr fl_type
   512  2612 f018               	beq @rg
   513  2614 c90200             	cmp #F_GOSUB
   514  2617 f00a               	beq @f
   515  2619 c90500             	cmp #F_CALL
   516  261c f00e               	beq @rg
   517  261e 201222             	jsr fl_skip
   518  2621 80ec               	bra @l
   519                          @f:
   520  2623 203322             	jsr fl_resume
   521  2626 202222             	jsr fl_pop
   522  2629 4cc31a             	jmp after_stmt
   523                          @rg:
   524  262c a908004c4f1c       	+ERROR E_RG
   525                          
   526                          ; ON expr GOTO/GOSUB line, line, ...
   527                          st_on:
   528  2632 205721             	jsr fl_peek
   529  2635 c9bc00             	cmp #TK_ERROR
   530  2638 d003               	bne @ne
   531  263a 4c9c58             	jmp st_onerror
   532                          @ne:
   533  263d 20547f             	jsr evalint
   534  2640 a504851ca506851e   	+MOV32 d1, d7			; the choice (only the low long matters if the high is 0)
   535  2648 a5000502           	+TST32 d0
   536  264c f004               	beq @k
   537  264e 641c641e           	+CLR32 d7			; way out of range: nothing chosen
   538                          @k:
   539  2652 205721             	jsr fl_peek
   540  2655 8518               	sta d6
   541  2657 c98800             	cmp #TK_GOTO
   542  265a f00b               	beq @ok
   543  265c c98c00             	cmp #TK_GOSUB
   544  265f f006               	beq @ok
   545  2661 a900004c4f1c       	+ERROR E_SN
   546                          @ok:
   547  2667 e634d002e636       	+INC32 a5
   548  266d 64146416           	+CLR32 d5			; the line chosen, if any
   549  2671 6410               	stz d4				; found one
   550                          @l:
   551  2673 20bb05             	jsr jumpline
   552  2676 a51cd002c61ec61c   	+DEC32 d7
   553  267e a51c051e           	+TST32 d7
   554  2682 d00a               	bne @n
   555  2684 a5008514a5028516   	+MOV32 d0, d5
   556  268c e610               	inc d4
   557                          @n:
   558  268e 205721             	jsr fl_peek
   559  2691 c92c00             	cmp #','
   560  2694 d008               	bne @e
   561  2696 e634d002e636       	+INC32 a5
   562  269c 80d5               	bra @l
   563                          @e:
   564  269e a510               	lda d4
   565  26a0 f01f               	beq @r
   566  26a2 a518               	lda d6
   567  26a4 c98c00             	cmp #TK_GOSUB
   568  26a7 d00d               	bne @g
   569  26a9 d416d414           	+PUSH32 d5
   570  26ad 209e25             	jsr gosubframe
   571  26b0 688514688516       	+POP32 d5
   572                          @g:
   573  26b6 a5148500a5168502   	+MOV32 d5, d0
   574  26be 4c3a1c             	jmp goline
   575                          @r:
   576  26c1 60                 	rts
   577                          
   578                          ; ---------------------------------------------------------------- IF, ELSE, ENDIF
   579                          
   580                          ; IF cond THEN stmts [ELSE stmts]      on one line
   581                          ; IF cond THEN line [ELSE line]
   582                          ; IF cond GOTO line [ELSE ...]
   583                          ; IF cond THEN                         with nothing after THEN: a block, up to ENDIF,
   584                          ;   ... [ELSE ...] ENDIF               with an optional ELSE on a line of its own
   585                          st_if:
   586  26c2 208b7f             	jsr evaltruth
   587  26c5 a500               	lda d0
   588  26c7 0502               	ora d0+2
   589  26c9 851c               	sta d7				; not 0 if true
   590  26cb 205721             	jsr fl_peek
   591  26ce c98800             	cmp #TK_GOTO
   592  26d1 f038               	beq @goto
   593  26d3 c9c100             	cmp #TK_THEN
   594  26d6 f006               	beq @then
   595  26d8 a900004c4f1c       	+ERROR E_SN
   596                          @then:
   597  26de e634d002e636       	+INC32 a5
   598  26e4 205721             	jsr fl_peek
   599  26e7 f032               	beq @block
   600  26e9 c98e00             	cmp #TK_REM
   601  26ec f02d               	beq @block
   602  26ee c9ac00             	cmp #TK_APOS
   603  26f1 f028               	beq @block
   604  26f3 a51c               	lda d7
   605  26f5 f03d               	beq @false
   606  26f7 20c80f             	jsr isjump
   607  26fa 9019               	bcc @jl
   608  26fc a9ff00             	lda #$ff			; THEN statements
   609  26ff a05800e2209738c2...	+STDB D_SLIF
   610  2708 4cbb19             	jmp newstmt
   611                          @goto:
   612  270b e634d002e636       	+INC32 a5
   613  2711 a51c               	lda d7
   614  2713 f01f               	beq @false
   615                          @jl:
   616  2715 20bb05             	jsr jumpline
   617  2718 4c3a1c             	jmp goline
   618                          @block:
   619  271b a51c               	lda d7
   620  271d f00e               	beq @bfalse
   621  271f a5348520a5368522   	+MOV32 a5, a0			; true: on to the next line
   622  2727 202710             	jsr skipeol
   623  272a 4cec23             	jmp fl_seta5
   624                          @bfalse:
   625  272d 6418               	stz d6				; find ELSE or ENDIF
   626  272f 641a               	stz d6+2
   627  2731 4c8a27             	jmp skipblock
   628                          @false:
   629                          	; find this IF's ELSE on the same line (IFs nested on the line have their own ELSEs)
   630  2734 a5348520a5368522   	+MOV32 a5, a0
   631  273c 6404               	stz d1
   632                          @fl:
   633  273e 206c21             	jsr fl_tok
   634  2741 b025               	bcs @none
   635  2743 c98a00             	cmp #TK_IF
   636  2746 d004               	bne @fe
   637  2748 e604               	inc d1
   638  274a 80f2               	bra @fl
   639                          @fe:
   640  274c c9a200             	cmp #TK_ELSE
   641  274f d0ed               	bne @fl
   642  2751 c604               	dec d1
   643  2753 10e9               	bpl @fl
   644  2755 a5208534a5228536   	+MOV32 a0, a5			; after the ELSE
   645  275d 205721             	jsr fl_peek
   646  2760 20c80f             	jsr isjump
   647  2763 90b0               	bcc @jl
   648  2765 4cbb19             	jmp newstmt
   649                          @none:
   650  2768 4cb51b             	jmp nextline
   651                          
   652                          ; ELSE reached by running: the end of a THEN part
   653                          st_else:
   654  276b a05800b73829ff00   	+LDDB D_SLIF
   655  2773 f00e               	beq @block
   656  2775 a05800e220a90097...	+CLRDB D_SLIF
   657  2780 4cb51b             	jmp nextline
   658                          @block:
   659  2783 a90100             	lda #1				; find ENDIF
   660  2786 8518               	sta d6
   661  2788 641a               	stz d6+2
   662                          	; fall into skipblock
   663                          
   664                          ; skip the rest of an IF block from A5: D6 = 0 to stop after ELSE or ENDIF, 1 for ENDIF only
   665                          skipblock:
   666  278a 20ac22             	jsr fl_scan0
   667                          @l:
   668  278d 20c822             	jsr fl_nextpk
   669  2790 b078               	bcs @if
   670  2792 c98a00             	cmp #TK_IF
   671  2795 f04d               	beq @nif
   672  2797 c9a300             	cmp #TK_ENDIF
   673  279a f054               	beq @end
   674  279c c9a200             	cmp #TK_ELSE
   675  279f f05d               	beq @else
   676  27a1 c9bd00             	cmp #TK_ELSEIF
   677  27a4 f005               	beq @elseif
   678                          @sk:
   679  27a6 20e50f             	jsr skipstmt
   680  27a9 80e2               	bra @l
   681                          @elseif:
   682  27ab a514               	lda d5
   683  27ad 0518               	ora d6
   684  27af d045               	bne @sk1
   685                          	; test it: true runs this part, false keeps looking
   686  27b1 201028             	jsr fl_past1
   687  27b4 208b7f             	jsr evaltruth
   688  27b7 a500               	lda d0
   689  27b9 0502               	ora d0+2
   690  27bb 851c               	sta d7
   691  27bd 205721             	jsr fl_peek
   692  27c0 c9c100             	cmp #TK_THEN
   693  27c3 d006               	bne @et
   694  27c5 e634d002e636       	+INC32 a5
   695                          @et:
   696  27cb a05800e220a90097...	+CLRDB D_SLIF
   697  27d6 a51c               	lda d7
   698  27d8 f003               	beq @ef
   699  27da 4cbb19             	jmp newstmt
   700                          @ef:
   701  27dd 6418               	stz d6
   702  27df 20ac22             	jsr fl_scan0			; (A0 = A5, A1 = the line, D5 = 0, skipstmt)
   703  27e2 80a9               	bra @l
   704                          @nif:
   705  27e4 201928             	jsr isblockif
   706  27e7 d002               	bne @nb
   707  27e9 e614               	inc d5
   708                          @nb:
   709  27eb 202710             	jsr skipeol
   710  27ee 809d               	bra @l
   711                          @end:
   712  27f0 c614               	dec d5
   713  27f2 1002               	bpl @sk1
   714  27f4 800e               	bra @fd				; found: carry on after ENDIF
   715                          @sk1:
   716  27f6 e620d002e622       	+INC32 a0
   717  27fc 80a8               	bra @sk
   718                          @else:
   719  27fe a514               	lda d5
   720  2800 0518               	ora d6
   721  2802 d0f2               	bne @sk1
   722                          @fd:
   723  2804 201028             	jsr fl_past1
   724  2807 4cbb19             	jmp newstmt
   725                          @if:
   726  280a a912004c4f1c       	+ERROR E_IF
   727                          
   728                          ; A5 = A0 + 1, D_CURLIN = A1, not in a one line IF
   729                          fl_past1:
   730  2810 e620d002e622       	+INC32 a0
   731  2816 4ce522             	jmp fl_go
   732                          
   733                          ; is the IF at A0 the start of a block (nothing after its THEN)? Z set if so. keeps A0
   734                          isblockif:
   735  2819 a5208528a522852a   	+MOV32 a0, a2
   736                          @l:
   737  2821 206c21             	jsr fl_tok
   738  2824 b019               	bcs @no
   739  2826 c9c100             	cmp #TK_THEN
   740  2829 d0f6               	bne @l
   741                          @s:
   742  282b 206021             	jsr fl_getb
   743  282e f014               	beq @yes
   744  2830 c92000             	cmp #' '
   745  2833 f0f6               	beq @s
   746  2835 c98e00             	cmp #TK_REM
   747  2838 f00a               	beq @yes
   748  283a c9ac00             	cmp #TK_APOS
   749  283d f005               	beq @yes
   750                          @no:
   751  283f a20100             	ldx #1
   752  2842 8003               	bra @r
   753                          @yes:
   754  2844 a20000             	ldx #0
   755                          @r:
   756  2847 a5288520a52a8522   	+MOV32 a2, a0
   757  284f 6402               	stz d0+2
   758  2851 8600               	stx d0
   759  2853 8a                 	txa
   760  2854 60                 	rts
   761                          
   762                          st_endif:
   763                          st_endsw:
   764  2855 60                 	rts
   765                          
   766                          ; ---------------------------------------------------------------- WHILE, REPEAT
   767                          
   768                          st_while:
   769  2856 208b7f             	jsr evaltruth
   770  2859 a500               	lda d0
   771  285b 0502               	ora d0+2
   772  285d f01f               	beq @skip
   773                          	; true: push a frame that comes back to this WHILE, unless it's already there
   774  285f 20ae28             	jsr fl_topwh
   775  2862 f019               	beq @r
   776  2864 a90300             	lda #F_WHILE
   777  2867 206222             	jsr fl_pushf
   778  286a a02c00b7388540c8...	+LDD32 D_STMT, t0
   779  2877 a00c00             	ldy #FR_TEXT
   780  287a 4c9b21             	jmp fl_st0
   781                          @r:
   782  287d 60                 	rts
   783                          @skip:
   784                          	; false: drop this WHILE's frame if it's on top, then go past the matching WEND
   785  287e 20ae28             	jsr fl_topwh
   786  2881 d003               	bne @s
   787  2883 202222             	jsr fl_pop
   788                          @s:
   789  2886 20ac22             	jsr fl_scan0
   790                          @l:
   791  2889 20c822             	jsr fl_nextpk
   792  288c b01a               	bcs @wh
   793  288e c99a00             	cmp #TK_WHILE
   794  2891 d004               	bne @w
   795  2893 e614               	inc d5
   796  2895 800c               	bra @n
   797                          @w:
   798  2897 c99b00             	cmp #TK_WEND
   799  289a d007               	bne @n
   800  289c c614               	dec d5
   801  289e 1003               	bpl @n
   802  28a0 4cd922             	jmp fl_past
   803                          @n:
   804  28a3 20e50f             	jsr skipstmt
   805  28a6 80e1               	bra @l
   806                          @wh:
   807  28a8 a911004c4f1c       	+ERROR E_WH
   808                          
   809                          ; Z set if the frame on top of the control stack (A0) is this WHILE's (FR_TEXT = D_STMT)
   810                          fl_topwh:
   811  28ae 20fc21             	jsr fl_toptype
   812  28b1 c90300             	cmp #F_WHILE
   813  28b4 d01c               	bne @r
   814  28b6 a02c00b7388540c8...	+LDD32 D_STMT, t0
   815  28c3 a00c00             	ldy #FR_TEXT
   816  28c6 b720               	lda [a0],y
   817  28c8 c540               	cmp t0
   818  28ca d006               	bne @r
   819  28cc c8                 	iny
   820  28cd c8                 	iny
   821  28ce b720               	lda [a0],y
   822  28d0 c542               	cmp t0+2
   823                          @r:
   824  28d2 60                 	rts
   825                          
   826                          ; WEND: back to the WHILE, which tests again
   827                          st_wend:
   828  28d3 20fc21             	jsr fl_toptype
   829  28d6 c90300             	cmp #F_WHILE
   830  28d9 d006               	bne @ww
   831  28db 203322             	jsr fl_resume
   832  28de 4cbb19             	jmp newstmt
   833                          @ww:
   834  28e1 a90f004c4f1c       	+ERROR E_WW
   835                          
   836                          st_repeat:
   837  28e7 a90400             	lda #F_REPEAT
   838  28ea 4c6222             	jmp fl_pushf
   839                          
   840                          st_until:
   841  28ed 20fc21             	jsr fl_toptype
   842  28f0 c90400             	cmp #F_REPEAT
   843  28f3 d01f               	bne @ur
   844  28f5 208b7f             	jsr evaltruth
   845  28f8 a03000b7388520c8...	+LDD32 D_CSP, a0
   846  2905 a500               	lda d0
   847  2907 0502               	ora d0+2
   848  2909 f003               	beq @again
   849  290b 4c2222             	jmp fl_pop
   850                          @again:
   851  290e 203322             	jsr fl_resume
   852  2911 4cbb19             	jmp newstmt
   853                          @ur:
   854  2914 a910004c4f1c       	+ERROR E_UR
   855                          
   856                          ; ---------------------------------------------------------------- SWITCH
   857                          
   858                          ; SWITCH expr
   859                          ; CASE value [, value ...]     (statements for the case; the next CASE/DEFAULT ends them)
   860                          ; DEFAULT                      (statements when no CASE matches)
   861                          ; ENDSWITCH
   862                          st_switch:
   863  291a 20343b             	jsr eval
   864  291d a28000             	ldx #D_VA
   865  2920 a0c000             	ldy #D_SWVAL
   866  2923 20b321             	jsr fl_cpv
   867  2926 a05000a900009738...	+CLRD32 D_SWDEFP
   868  2932 20ac22             	jsr fl_scan0
   869                          @l:
   870  2935 20c822             	jsr fl_nextpk
   871  2938 9006               	bcc @c
   872  293a a913004c4f1c       	+ERROR E_SW
   873                          @c:
   874  2940 c99e00             	cmp #TK_SWITCH
   875  2943 f018               	beq @nest
   876  2945 c9a100             	cmp #TK_ENDSWITCH
   877  2948 f017               	beq @endsw
   878  294a a614               	ldx d5
   879  294c d00a               	bne @n
   880  294e c9a000             	cmp #TK_DEFAULT
   881  2951 f04c               	beq @def
   882  2953 c99f00             	cmp #TK_CASE
   883  2956 f07c               	beq @case
   884                          @n:
   885  2958 20e50f             	jsr skipstmt
   886  295b 80d8               	bra @l
   887                          @nest:
   888  295d e614               	inc d5
   889  295f 80f7               	bra @n
   890                          @endsw:
   891  2961 c614               	dec d5
   892  2963 1032               	bpl @n1
   893                          	; no CASE matched
   894  2965 a05000b7388540c8...	+LDD32 D_SWDEFP, t0
   895  2972 0540               	ora t0
   896  2974 f01b               	beq @past
   897  2976 a5408520a5428522   	+MOV32 t0, a0
   898  297e a05400b7388524c8...	+LDD32 D_SWDEFL, a1
   899  298b 20e522             	jsr fl_go
   900  298e 4cbb19             	jmp newstmt
   901                          @past:
   902  2991 201028             	jsr fl_past1
   903  2994 4cbb19             	jmp newstmt
   904                          @n1:
   905  2997 e620d002e622       	+INC32 a0
   906  299d 80b9               	bra @n
   907                          @def:
   908  299f a05000b738c8c817...	+TSTD32 D_SWDEFP
   909  29a8 d0ed               	bne @n1
   910  29aa a5208540a5228542   	+MOV32 a0, t0
   911  29b2 e640d002e642       	+INC32 t0
   912  29b8 a05000a5409738c8...	+STD32 t0, D_SWDEFP
   913  29c5 a05400a5249738c8...	+STD32 a1, D_SWDEFL
   914  29d2 80c3               	bra @n1
   915                          @case:
   916  29d4 a5208534a5228536   	+MOV32 a0, a5
   917  29dc e634d002e636       	+INC32 a5
   918  29e2 a02800a5249738c8...	+STD32 a1, D_CURLIN		; for errors in the values
   919                          @cl:
   920  29ef 20343b             	jsr eval
   921  29f2 a2c000             	ldx #D_SWVAL
   922  29f5 a09000             	ldy #D_VB
   923  29f8 20b321             	jsr fl_cpv
   924  29fb a91100             	lda #OP_EQ
   925  29fe 8500               	sta d0
   926  2a00 6402               	stz d0+2
   927  2a02 20173f             	jsr binop
   928  2a05 a08800b738c8c817...	+TSTD32 D_VA+8
   929  2a0e d02a               	bne @match
   930  2a10 205721             	jsr fl_peek
   931  2a13 c92c00             	cmp #','
   932  2a16 d008               	bne @cn
   933  2a18 e634d002e636       	+INC32 a5
   934  2a1e 80cf               	bra @cl
   935                          @cn:
   936  2a20 a5348520a5368522   	+MOV32 a5, a0
   937  2a28 a02800b7388524c8...	+LDD32 D_CURLIN, a1
   938  2a35 6414               	stz d5
   939  2a37 821eff             	brl @n
   940                          @match:
   941  2a3a a5348520a5368522   	+MOV32 a5, a0
   942  2a42 20e50f             	jsr skipstmt			; past the rest of the values
   943  2a45 a5208534a5228536   	+MOV32 a0, a5
   944  2a4d a05800e220a90097...	+CLRDB D_SLIF
   945  2a58 4cbb19             	jmp newstmt
   946                          
   947                          ; CASE or DEFAULT reached by running: the end of a case. Go past ENDSWITCH
   948                          st_case:
   949  2a5b 20ac22             	jsr fl_scan0
   950                          @l:
   951  2a5e 20c822             	jsr fl_nextpk
   952  2a61 b01a               	bcs @sw
   953  2a63 c99e00             	cmp #TK_SWITCH
   954  2a66 d004               	bne @e
   955  2a68 e614               	inc d5
   956  2a6a 800c               	bra @n
   957                          @e:
   958  2a6c c9a100             	cmp #TK_ENDSWITCH
   959  2a6f d007               	bne @n
   960  2a71 c614               	dec d5
   961  2a73 1003               	bpl @n
   962  2a75 4cd922             	jmp fl_past
   963                          @n:
   964  2a78 20e50f             	jsr skipstmt
   965  2a7b 80e1               	bra @l
   966                          @sw:
   967  2a7d a913004c4f1c       	+ERROR E_SW
   968                          
   969                          ; ---------------------------------------------------------------- FOR, NEXT
   970                          
   971                          st_for:
   972  2a83 20af34             	jsr getname
   973  2a86 a73429ff00         	+GETC a5
   974  2a8b c92800             	cmp #'('
   975  2a8e f04e               	beq @sn
   976  2a90 a51c               	lda d7
   977  2a92 c90400             	cmp #K_STR
   978  2a95 d006               	bne @nt
   979  2a97 a903004c4f1c       	+ERROR E_TM
   980                          @nt:
   981  2a9d 205f36             	jsr scalar			; -> A1
   982  2aa0 a04800a5249738c8...	+STD32 a1, D_FORVAR
   983  2aad a51c               	lda d7
   984  2aaf a05c009738         	+STD D_FORKIND
   985  2ab4 a93d00850020850f   	+EXPECT '='
   986  2abc 20327f             	jsr evalnum
   987  2abf a04800b7388524c8...	+LDD32 D_FORVAR, a1
   988  2acc a05c00b738         	+LDD D_FORKIND
   989  2ad1 851c               	sta d7
   990  2ad3 20373a             	jsr assign
   991  2ad6 205721             	jsr fl_peek
   992  2ad9 c9c200             	cmp #TK_TO
   993  2adc f006               	beq @to
   994                          @sn:
   995  2ade a900004c4f1c       	+ERROR E_SN
   996                          @to:
   997  2ae4 e634d002e636       	+INC32 a5
   998  2aea 20327f             	jsr evalnum
   999  2aed 20a42b             	jsr forconv
  1000  2af0 a28000             	ldx #D_VA
  1001  2af3 a0d000             	ldy #D_FORLIM
  1002  2af6 20b321             	jsr fl_cpv
  1003  2af9 205721             	jsr fl_peek
  1004  2afc c9c300             	cmp #TK_STEP
  1005  2aff d00b               	bne @one
  1006  2b01 e634d002e636       	+INC32 a5
  1007  2b07 20327f             	jsr evalnum
  1008  2b0a 8028               	bra @st
  1009                          @one:
  1010  2b0c a90100             	lda #T_INT
  1011  2b0f a080009738         	+STD D_VA
  1012  2b14 a08400a900009738...	+CLRD32 D_VA+4
  1013  2b20 a08800a900009738...	+CLRD32 D_VA+8
  1014  2b2c a90100             	lda #1
  1015  2b2f a088009738         	+STD D_VA+8
  1016                          @st:
  1017  2b34 20a42b             	jsr forconv
  1018  2b37 a28000             	ldx #D_VA
  1019  2b3a a0e000             	ldy #D_FORSTEP
  1020  2b3d 20b321             	jsr fl_cpv
  1021                          	; a FOR for the same variable that's still on the stack goes, with everything above it
  1022  2b40 20df21             	jsr fl_csp
  1023  2b43 a04800b738851cc8...	+LDD32 D_FORVAR, d7
  1024                          @fl:
  1025  2b50 20ff21             	jsr fl_type
  1026  2b53 f019               	beq @push
  1027  2b55 c90500             	cmp #F_CALL
  1028  2b58 f014               	beq @push
  1029  2b5a c90100             	cmp #F_FOR
  1030  2b5d d00a               	bne @fn
  1031  2b5f 209c22             	jsr fl_isvar
  1032  2b62 d005               	bne @fn
  1033  2b64 202222             	jsr fl_pop
  1034  2b67 8005               	bra @push
  1035                          @fn:
  1036  2b69 201222             	jsr fl_skip
  1037  2b6c 80e2               	bra @fl
  1038                          @push:
  1039  2b6e a90100             	lda #F_FOR
  1040  2b71 206222             	jsr fl_pushf
  1041  2b74 a05c00b738         	+LDD D_FORKIND
  1042  2b79 a00200             	ldy #FR_KIND
  1043  2b7c 9720               	sta [a0],y
  1044  2b7e a04800b7388540c8...	+LDD32 D_FORVAR, t0
  1045  2b8b a00400             	ldy #FR_VAR
  1046  2b8e 209b21             	jsr fl_st0
  1047  2b91 38                 	sec				; limit and step (they're next to each other)
  1048  2b92 a520               	lda a0
  1049  2b94 e538               	sbc a6
  1050  2b96 18                 	clc
  1051  2b97 691000             	adc #FR_LIMIT
  1052  2b9a a8                 	tay
  1053  2b9b a2d000             	ldx #D_FORLIM
  1054  2b9e a91000             	lda #16
  1055  2ba1 4cb621             	jmp fl_cpn
  1056                          
  1057                          ; the FOR limit or step in VA to the type of the loop variable
  1058                          forconv:
  1059  2ba4 18a5386980008520...	+LEAD D_VA, a0
  1060  2bb3 a05c00b738         	+LDD D_FORKIND
  1061  2bb8 c90300             	cmp #K_FLT
  1062  2bbb d003               	bne @i
  1063  2bbd 4c7674             	jmp toflt
  1064                          @i:
  1065  2bc0 4c1e74             	jmp toint
  1066                          
  1067                          st_next:
  1068  2bc3 641c641e           	+CLR32 d7			; variable address, 0 = any
  1069  2bc7 205721             	jsr fl_peek
  1070  2bca 20a00f             	jsr isalpha
  1071  2bcd b017               	bcs @find
  1072  2bcf 20af34             	jsr getname
  1073  2bd2 208c35             	jsr findvar
  1074  2bd5 a5200522           	+TST32 a0
  1075  2bd9 f034               	beq @nf
  1076  2bdb 203a36             	jsr vardata
  1077  2bde a524851ca526851e   	+MOV32 a1, d7
  1078                          @find:
  1079  2be6 20df21             	jsr fl_csp
  1080                          @l:
  1081  2be9 20ff21             	jsr fl_type
  1082  2bec f021               	beq @nf
  1083  2bee c90100             	cmp #F_FOR
  1084  2bf1 d00b               	bne @skip
  1085  2bf3 a51c051e           	+TST32 d7
  1086  2bf7 f01c               	beq @found
  1087  2bf9 209c22             	jsr fl_isvar
  1088  2bfc f017               	beq @found
  1089                          @skip:
  1090  2bfe a720               	lda [a0]
  1091  2c00 c90200             	cmp #F_GOSUB
  1092  2c03 f00a               	beq @nf
  1093  2c05 c90500             	cmp #F_CALL
  1094  2c08 f005               	beq @nf
  1095  2c0a 201222             	jsr fl_skip
  1096  2c0d 80da               	bra @l
  1097                          @nf:
  1098  2c0f a907004c4f1c       	+ERROR E_NF
  1099                          @found:
  1100  2c15 a03000a5209738c8...	+STD32 a0, D_CSP
  1101  2c22 a5208528a522852a   	+MOV32 a0, a2			; the frame
  1102  2c2a a00400             	ldy #FR_VAR
  1103  2c2d a22400             	ldx #a1
  1104  2c30 20a621             	jsr fl_ldl
  1105  2c33 a00200             	ldy #FR_KIND
  1106  2c36 b728               	lda [a2],y
  1107  2c38 c90300             	cmp #K_FLT
  1108  2c3b d003               	bne @int
  1109  2c3d 4cc82c             	jmp @flt
  1110                          @int:
  1111                          	; integer: var += step, compare with the limit
  1112  2c40 c90100             	cmp #K_INT
  1113  2c43 d010               	bne @long
  1114  2c45 a724               	lda [a1]
  1115  2c47 8504               	sta d1
  1116  2c49 a00200             	ldy #2
  1117  2c4c b724               	lda [a1],y
  1118  2c4e 8506               	sta d1+2
  1119  2c50 20962d             	jsr fl_sx
  1120  2c53 800f               	bra @ia
  1121                          @long:
  1122  2c55 a00000             	ldy #0
  1123  2c58 a20000             	ldx #d0
  1124  2c5b 20a32d             	jsr fl_lda1
  1125  2c5e a20400             	ldx #d1
  1126  2c61 20a32d             	jsr fl_lda1
  1127                          @ia:
  1128  2c64 18                 	clc
  1129  2c65 a02800             	ldy #FR_STEP+8
  1130  2c68 a504               	lda d1
  1131  2c6a 7728               	adc [a2],y
  1132  2c6c 8504               	sta d1
  1133  2c6e c8                 	iny
  1134  2c6f c8                 	iny
  1135  2c70 a506               	lda d1+2
  1136  2c72 7728               	adc [a2],y
  1137  2c74 8506               	sta d1+2
  1138  2c76 a02400             	ldy #FR_STEP+4
  1139  2c79 a500               	lda d0
  1140  2c7b 7728               	adc [a2],y
  1141  2c7d 8500               	sta d0
  1142  2c7f c8                 	iny
  1143  2c80 c8                 	iny
  1144  2c81 a502               	lda d0+2
  1145  2c83 7728               	adc [a2],y
  1146  2c85 8502               	sta d0+2
  1147  2c87 a00200             	ldy #FR_KIND
  1148  2c8a b728               	lda [a2],y
  1149  2c8c c90100             	cmp #K_INT
  1150  2c8f d010               	bne @sl
  1151  2c91 a504               	lda d1
  1152  2c93 8724               	sta [a1]
  1153  2c95 a00200             	ldy #2
  1154  2c98 a506               	lda d1+2
  1155  2c9a 9724               	sta [a1],y
  1156  2c9c 20962d             	jsr fl_sx			; compare the 32 bit value, sign extended
  1157  2c9f 800f               	bra @ic
  1158                          @sl:
  1159  2ca1 a00000             	ldy #0
  1160  2ca4 a20000             	ldx #d0
  1161  2ca7 20b02d             	jsr fl_sta1
  1162  2caa a20400             	ldx #d1
  1163  2cad 20b02d             	jsr fl_sta1
  1164                          @ic:
  1165  2cb0 a01400             	ldy #FR_LIMIT+4
  1166  2cb3 a20800             	ldx #d2
  1167  2cb6 20a621             	jsr fl_ldl
  1168  2cb9 a20c00             	ldx #d3
  1169  2cbc 20a621             	jsr fl_ldl
  1170  2cbf 20b974             	jsr cmp64			; D4 = 1 equal, 2 less, 4 greater (var vs limit)
  1171  2cc2 a02600             	ldy #FR_STEP+6			; the sign of the step
  1172  2cc5 829700             	brl @test
  1173                          @flt:
  1174  2cc8 a5248520a5268522   	+MOV32 a1, a0
  1175  2cd0 a9e0fc852ca91b00...	+LDI32 FPACC, a3
  1176  2cda 204e73             	jsr fcopy
  1177  2cdd a5288520a52a8522   	+MOV32 a2, a0
  1178  2ce5 18a5206924008520...	+ADDI32 FR_STEP+4, a0
  1179  2cf4 a9f0fc852ca91b00...	+LDI32 FPARG, a3
  1180  2cfe 204e73             	jsr fcopy
  1181  2d01 e220               	+A8
  1182  2d03 a920               	lda #X
  1183  2d05 8f44fc1b           	sta FP_ADD
  1184  2d09 c220               	+A16
  1185  2d0b 20c073             	jsr fcheck
  1186  2d0e a9e0fc8520a91b00...	+LDI32 FPACC, a0
  1187  2d18 a524852ca526852e   	+MOV32 a1, a3
  1188  2d20 204e73             	jsr fcopy
  1189  2d23 a5288520a52a8522   	+MOV32 a2, a0
  1190  2d2b 18a5206914008520...	+ADDI32 FR_LIMIT+4, a0
  1191  2d3a a9f0fc852ca91b00...	+LDI32 FPARG, a3
  1192  2d44 204e73             	jsr fcopy
  1193  2d47 e220               	+A8
  1194  2d49 a920               	lda #X
  1195  2d4b 8f4ffc1b           	sta FP_CMP
  1196  2d4f afbffc1b           	lda FPCOND
  1197  2d53 c220               	+A16
  1198  2d55 29ff00             	and #$00ff
  1199  2d58 8510               	sta d4
  1200  2d5a 6412               	stz d4+2
  1201  2d5c a02c00             	ldy #FR_STEP+12			; the sign of the step (the byte at +13)
  1202                          @test:
  1203  2d5f b728               	lda [a2],y
  1204  2d61 3007               	bmi @neg
  1205  2d63 a510               	lda d4
  1206  2d65 290300             	and #3				; step >= 0: go on while var <= limit
  1207  2d68 8005               	bra @t
  1208                          @neg:
  1209  2d6a a510               	lda d4
  1210  2d6c 290500             	and #5				; step < 0: go on while var >= limit
  1211                          @t:
  1212  2d6f aa                 	tax
  1213  2d70 a5288520a52a8522   	+MOV32 a2, a0
  1214  2d78 8a                 	txa
  1215  2d79 f006               	beq @done
  1216  2d7b 203322             	jsr fl_resume
  1217  2d7e 4cbb19             	jmp newstmt
  1218                          @done:
  1219  2d81 202222             	jsr fl_pop
  1220  2d84 205721             	jsr fl_peek
  1221  2d87 c92c00             	cmp #','
  1222  2d8a d009               	bne @r
  1223  2d8c e634d002e636       	+INC32 a5
  1224  2d92 4cc32b             	jmp st_next
  1225                          @r:
  1226  2d95 60                 	rts
  1227                          
  1228                          ; D0 = the sign of D1, extended
  1229                          fl_sx:
  1230  2d96 a20000             	ldx #0
  1231  2d99 a506               	lda d1+2
  1232  2d9b 1001               	bpl @p
  1233  2d9d ca                 	dex
  1234                          @p:
  1235  2d9e 8600               	stx d0
  1236  2da0 8602               	stx d0+2
  1237  2da2 60                 	rts
  1238                          
  1239                          ; the long at [A1],Y to the pseudo register at X (fl_lda1), or back (fl_sta1). Y + 4
  1240                          fl_lda1:
  1241  2da3 b724               	lda [a1],y
  1242  2da5 9500               	sta 0,x
  1243  2da7 c8                 	iny
  1244  2da8 c8                 	iny
  1245  2da9 b724               	lda [a1],y
  1246  2dab 9502               	sta 2,x
  1247  2dad c8                 	iny
  1248  2dae c8                 	iny
  1249  2daf 60                 	rts
  1250                          fl_sta1:
  1251  2db0 b500               	lda 0,x
  1252  2db2 9724               	sta [a1],y
  1253  2db4 c8                 	iny
  1254  2db5 c8                 	iny
  1255  2db6 b502               	lda 2,x
  1256  2db8 9724               	sta [a1],y
  1257  2dba c8                 	iny
  1258  2dbb c8                 	iny
  1259  2dbc 60                 	rts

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
    11  2dbd 209c38             	jsr target			; -> A1, D7
    12  2dc0 d426d424           	+PUSH32 a1
    13  2dc4 d41c               	pei (d7)
    14  2dc6 a93d00850020850f   	+EXPECT '='
    15  2dce 20343b             	jsr eval
    16  2dd1 68                 	pla
    17  2dd2 851c               	sta d7
    18  2dd4 688524688526       	+POP32 a1
    19  2dda 4c373a             	jmp assign
    20                          
    21                          ; PRINT [#n,] items: to file n if there's a #n (D_FOUT, for putc), else to the screen
    22                          st_print:
    23  2ddd 20188c             	jsr pfile
    24  2de0 20442f             	jsr io_peek
    25  2de3 c9cb00             	cmp #TK_USING
    26  2de6 d005               	bne @p
    27  2de8 20cb59             	jsr st_using
    28  2deb 800f               	bra @r
    29                          @p:
    30  2ded 641c               	stz d7				; 1: the last item was ; or , (no new line)
    31  2def 641e               	stz d7+2
    32  2df1 8015               	bra @l
    33                          @end:
    34  2df3 a51c051e           	+TST32 d7
    35  2df7 d003               	bne @r
    36  2df9 20ba0d             	jsr crlf
    37                          @r:
    38  2dfc a0f807e220a90097...	+CLRDB D_FOUT			; output back on the screen
    39  2e07 60                 	rts
    40                          @l:
    41  2e08 20442f             	jsr io_peek
    42  2e0b f0e6               	beq @end
    43  2e0d c93a00             	cmp #':'
    44  2e10 f0e1               	beq @end
    45  2e12 c9a200             	cmp #TK_ELSE
    46  2e15 f0dc               	beq @end
    47  2e17 a20100             	ldx #1
    48  2e1a 861c               	stx d7
    49  2e1c 641e               	stz d7+2
    50  2e1e c93b00             	cmp #';'
    51  2e21 d008               	bne @c
    52  2e23 e634d002e636       	+INC32 a5
    53  2e29 80dd               	bra @l
    54                          @c:
    55  2e2b c92c00             	cmp #','
    56  2e2e d04a               	bne @t
    57  2e30 e634d002e636       	+INC32 a5
    58  2e36 a0f807b73829ff00   	+LDDB D_FOUT
    59  2e3e d019               	bne @fz
    60                          @z:
    61  2e40 20bf0d             	jsr space			; to the next 14 column zone
    62  2e43 af14fc1b           	lda IO_CON_CURSORH
    63  2e47 29ff00             	and #$00ff
    64                          @m:
    65  2e4a c90e00             	cmp #14
    66  2e4d 9005               	bcc @mz
    67  2e4f e90e00             	sbc #14
    68  2e52 80f6               	bra @m
    69                          @mz:
    70  2e54 aa                 	tax
    71  2e55 d0e9               	bne @z
    72  2e57 80af               	bra @l
    73                          @fz:
    74  2e59 20558c             	jsr outcol			; a file: 14 - column MOD 14 spaces
    75  2e5c a500               	lda d0
    76                          @fm:
    77  2e5e c90e00             	cmp #14
    78  2e61 9005               	bcc @fmz
    79  2e63 e90e00             	sbc #14
    80  2e66 80f6               	bra @fm
    81                          @fmz:
    82  2e68 49ffff             	eor #$ffff
    83  2e6b 38                 	sec
    84  2e6c 690e00             	adc #14
    85  2e6f 8504               	sta d1
    86                          @fzl:
    87  2e71 20bf0d             	jsr space
    88  2e74 c604               	dec d1
    89  2e76 d0f9               	bne @fzl
    90  2e78 808e               	bra @l
    91                          @t:
    92  2e7a c9c900             	cmp #TK_TAB
    93  2e7d d017               	bne @s
    94  2e7f e634d002e636       	+INC32 a5
    95  2e85 20d62e             	jsr parenbytep			; TAB(0) is the first column
    96                          @tl:
    97  2e88 20558c             	jsr outcol
    98  2e8b a500               	lda d0
    99  2e8d c504               	cmp d1
   100  2e8f b021               	bcs @gl
   101  2e91 20bf0d             	jsr space
   102  2e94 80f2               	bra @tl
   103                          @s:
   104  2e96 c9ca00             	cmp #TK_SPC
   105  2e99 d01a               	bne @e
   106  2e9b e634d002e636       	+INC32 a5
   107  2ea1 20d62e             	jsr parenbytep
   108                          @sl:
   109  2ea4 a504               	lda d1
   110  2ea6 29ff00             	and #$00ff
   111  2ea9 f007               	beq @gl
   112  2eab 20bf0d             	jsr space
   113  2eae c604               	dec d1
   114  2eb0 80f2               	bra @sl
   115                          @gl:
   116  2eb2 8253ff             	brl @l
   117                          @e:
   118  2eb5 20de2e             	jsr evalp
   119  2eb8 20072f             	jsr printva
   120  2ebb 641c               	stz d7
   121  2ebd 641e               	stz d7+2
   122  2ebf 8246ff             	brl @l
   123                          
   124                          ; ( byte expression ) -> D1
   125                          parenbyte:
   126  2ec2 a92800850020850f   	+EXPECT '('
   127  2eca 20737f             	jsr evalbyte
   128  2ecd a92900850020850f   	+EXPECT ')'
   129  2ed5 60                 	rts
   130                          
   131                          ; parenbyte while printing to a file: as evalp
   132                          parenbytep:
   133  2ed6 20ef2e             	jsr io_fsave
   134  2ed9 20c22e             	jsr parenbyte
   135  2edc 8006               	bra io_frest
   136                          
   137                          ; eval while printing (PRINT, WRITE): the expression could call a function that prints
   138                          ; (to the screen or another file), so D_FOUT is 0 while it runs and put back after it
   139                          evalp:
   140  2ede 20ef2e             	jsr io_fsave
   141  2ee1 20343b             	jsr eval
   142                          	; fall into io_frest
   143                          
   144                          ; (branch here) D_FOUT = what io_fsave kept on the stack, then return
   145                          io_frest:
   146  2ee4 68                 	pla
   147  2ee5 a0f807e2209738c2...	+STDB D_FOUT
   148  2eee 60                 	rts
   149                          
   150                          ; D_FOUT on the stack (under the return address: the caller pulls it with io_frest), then 0
   151                          io_fsave:
   152  2eef a0f807b73829ff00   	+LDDB D_FOUT
   153  2ef7 aa                 	tax
   154  2ef8 68                 	pla
   155  2ef9 da                 	phx
   156  2efa 48                 	pha
   157  2efb a0f807e220a90097...	+CLRDB D_FOUT
   158  2f06 60                 	rts
   159                          
   160                          ; print VA: strings as they are, numbers with a space (or -) in front and a space after
   161                          printva:
   162  2f07 a08000b738         	+LDD D_VA
   163  2f0c c90300             	cmp #T_STR
   164  2f0f d01d               	bne @n
   165  2f11 a08400b7388520c8...	+LDD32 D_VA+4, a0
   166  2f1e a08800b7388504c8...	+LDD32 D_VA+8, d1
   167  2f2b 4c510e             	jmp putn
   168                          @n:
   169  2f2e 203677             	jsr numtext			; -> A0
   170  2f31 a720               	lda [a0]
   171  2f33 29ff00             	and #$00ff
   172  2f36 c92d00             	cmp #'-'
   173  2f39 f003               	beq @p
   174  2f3b 20bf0d             	jsr space
   175                          @p:
   176  2f3e 20060e             	jsr puts
   177  2f41 4cbf0d             	jmp space
   178                          
   179                          ; peek, -> A = the character (high byte 0), Z set at the end of the line
   180                          io_peek:
   181  2f44 20740f             	jsr peek
   182  2f47 a500               	lda d0
   183  2f49 29ff00             	and #$00ff
   184  2f4c 60                 	rts
   185                          
   186                          ; peeka0 (skip spaces at A0) for the text at A3: A0 = A3 first
   187                          io_pka3:
   188  2f4d a52c8520a52e8522   	+MOV32 a3, a0
   189                          ; skip spaces at A0 -> A = the next byte (high byte 0), Z set if it's 0. keeps all but A0
   190                          io_pka0:
   191  2f55 a720               	lda [a0]
   192  2f57 29ff00             	and #$00ff
   193  2f5a c92000             	cmp #' '
   194  2f5d d008               	bne @r
   195  2f5f e620d002e622       	+INC32 a0
   196  2f65 80ee               	bra io_pka0
   197                          @r:
   198  2f67 29ff00             	and #$00ff			; Z
   199  2f6a 60                 	rts
   200                          
   201                          ; ---------------------------------------------------------------- INPUT, LINE INPUT
   202                          
   203                          ; an optional "prompt" followed by ; or , : print it. carry set if it ended with a comma
   204                          io_prompt:
   205  2f6b 20442f             	jsr io_peek
   206  2f6e c92200             	cmp #'"'
   207  2f71 d01e               	bne @n
   208  2f73 20343b             	jsr eval			; the prompt
   209  2f76 20072f             	jsr printva
   210  2f79 20442f             	jsr io_peek
   211  2f7c c92c00             	cmp #','
   212  2f7f d008               	bne @s
   213  2f81 e634d002e636       	+INC32 a5
   214  2f87 38                 	sec
   215  2f88 60                 	rts
   216                          @s:
   217  2f89 a93b00850020850f   	+EXPECT ';'
   218                          @n:
   219  2f91 18                 	clc
   220  2f92 60                 	rts
   221                          
   222                          ; Ctrl-Z in INPUT / LINE INPUT
   223                          io_brk:
   224  2f93 a02c00b7388534c8...	+LDD32 D_STMT, a5
   225  2fa0 4cef20             	jmp do_break
   226                          
   227                          st_input:
   228  2fa3 20442f             	jsr io_peek
   229  2fa6 c92300             	cmp #'#'
   230  2fa9 d003               	bne @nf
   231  2fab 4ca292             	jmp st_finput
   232                          @nf:
   233  2fae a04c00a5349738c8...	+STD32 a5, D_INSAVE
   234                          @again:
   235  2fbb 206b2f             	jsr io_prompt
   236  2fbe b006               	bcs @read
   237  2fc0 20d70d             	jsr pstr
   238  2fc3 3f2000             	!tx "? ",0
   239                          @read:
   240  2fc6 d436d434           	+PUSH32 a5
   241  2fca 20d30e             	jsr inputline
   242  2fcd a500               	lda d0
   243  2fcf 30c2               	bmi io_brk
   244  2fd1 688534688536       	+POP32 a5
   245  2fd7 a520852ca522852e   	+MOV32 a0, a3			; the typed line
   246                          @var:
   247  2fdf d42ed42c           	+PUSH32 a3
   248  2fe3 209c38             	jsr target			; -> A1, D7
   249  2fe6 68852c68852e       	+POP32 a3
   250  2fec a52c8520a52e8522   	+MOV32 a3, a0
   251  2ff4 20b130             	jsr field			; -> A0 = text, D1 = length, A3 after the field (keeps A1, D7)
   252  2ff7 205c30             	jsr io_val
   253  2ffa d03b               	bne @redo
   254  2ffc d42ed42c           	+PUSH32 a3
   255  3000 20373a             	jsr assign
   256  3003 68852c68852e       	+POP32 a3
   257  3009 20442f             	jsr io_peek
   258  300c c92c00             	cmp #','
   259  300f d00d               	bne @done
   260  3011 e634d002e636       	+INC32 a5
   261  3017 204d2f             	jsr io_pka3
   262  301a f01b               	beq @redo			; not enough typed
   263  301c 80c1               	bra @var
   264                          @done:
   265  301e 204d2f             	jsr io_pka3
   266  3021 f013               	beq @r
   267  3023 20d70d             	jsr pstr
   268  3026 3f45787472612069...	!tx "?Extra ignored",13,0
   269                          @r:
   270  3036 60                 	rts
   271                          @redo:
   272  3037 20d70d             	jsr pstr
   273  303a 3f5265646f206672...	!tx "?Redo from start",13,0
   274  304c a04c00b7388534c8...	+LDD32 D_INSAVE, a5
   275  3059 825fff             	brl @again
   276                          
   277                          ; the text at A0 (length D1) into VA for a variable of kind D7: a string as it is, or a
   278                          ; number (strnum). Z set if fine, clear if the text isn't a number. keeps A1, A3, D7
   279                          io_val:
   280  305c a51c               	lda d7
   281  305e c90400             	cmp #K_STR
   282  3061 f029               	beq io_vstr
   283  3063 a5048500a5068502   	+MOV32 d1, d0
   284  306b d426d424           	+PUSH32 a1
   285  306f d42ed42c           	+PUSH32 a3
   286  3073 d41c               	pei (d7)
   287  3075 20de79             	jsr strnum
   288  3078 68                 	pla
   289  3079 851c               	sta d7
   290  307b 68852c68852e       	+POP32 a3
   291  3081 688524688526       	+POP32 a1
   292  3087 a5000502           	+TST32 d0
   293  308b 60                 	rts
   294                          ; VA = the string at A0, length D1. Z set
   295                          io_vstr:
   296  308c a08400             	ldy #D_VA+4
   297  308f a520               	lda a0
   298  3091 9738               	sta [a6],y
   299  3093 c8                 	iny
   300  3094 c8                 	iny
   301  3095 a522               	lda a0+2
   302  3097 9738               	sta [a6],y
   303  3099 c8                 	iny
   304  309a c8                 	iny
   305  309b a504               	lda d1
   306  309d 9738               	sta [a6],y
   307  309f c8                 	iny
   308  30a0 c8                 	iny
   309  30a1 a506               	lda d1+2
   310  30a3 9738               	sta [a6],y
   311  30a5 a90300             	lda #T_STR
   312  30a8 a080009738         	+STD D_VA
   313  30ad a90000             	lda #0
   314  30b0 60                 	rts
   315                          
   316                          ; the next field of an INPUT line at A0: a quoted string, or text up to a comma (spaces
   317                          ; around it removed). -> A0 = start, D1 = length, A3 = after it (and after its comma)
   318                          field:
   319  30b1 20552f             	jsr io_pka0
   320  30b4 c92200             	cmp #'"'
   321  30b7 d00e               	bne @u
   322  30b9 e620d002e622       	+INC32 a0
   323  30bf 20ee30             	jsr io_scanq
   324  30c2 20552f             	jsr io_pka0
   325  30c5 8006               	bra @comma
   326                          @u:
   327  30c7 a92c00             	lda #','
   328  30ca 201d31             	jsr io_scanu
   329                          @comma:
   330  30cd a720               	lda [a0]
   331  30cf 29ff00             	and #$00ff
   332  30d2 c92c00             	cmp #','
   333  30d5 d006               	bne @r
   334  30d7 e620d002e622       	+INC32 a0
   335                          @r:
   336  30dd a520852ca522852e   	+MOV32 a0, a3
   337  30e5 a5288520a52a8522   	+MOV32 a2, a0
   338  30ed 60                 	rts
   339                          
   340                          ; A0 just after an opening quote: A2 = A0, D1 = the length up to the closing quote (or the
   341                          ; end of the line), A0 after the closing quote (or at the zero)
   342                          io_scanq:
   343  30ee a5208528a522852a   	+MOV32 a0, a2
   344  30f6 a00000             	ldy #0
   345                          @l:
   346  30f9 b728               	lda [a2],y
   347  30fb 29ff00             	and #$00ff
   348  30fe f00a               	beq @e
   349  3100 c8                 	iny
   350  3101 c92200             	cmp #'"'
   351  3104 d0f3               	bne @l
   352  3106 98                 	tya
   353  3107 3a                 	dec
   354  3108 8001               	bra @s
   355                          @e:
   356  310a 98                 	tya
   357                          @s:
   358  310b 8504               	sta d1
   359  310d 6406               	stz d1+2
   360                          ; A0 = A2 + Y
   361                          io_a0y:
   362  310f 98                 	tya
   363  3110 18                 	clc
   364  3111 6528               	adc a2
   365  3113 8520               	sta a0
   366  3115 a52a               	lda a2+2
   367  3117 690000             	adc #0
   368  311a 8522               	sta a0+2
   369  311c 60                 	rts
   370                          
   371                          ; text at A0 up to a zero, a comma or the character A: A2 = A0, A0 at the end, D1 = the
   372                          ; length without the spaces at the end
   373                          io_scanu:
   374  311d 8580               	sta io_stop
   375  311f a5208528a522852a   	+MOV32 a0, a2
   376  3127 a00000             	ldy #0
   377                          @l:
   378  312a b728               	lda [a2],y
   379  312c 29ff00             	and #$00ff
   380  312f f00c               	beq @e
   381  3131 c92c00             	cmp #','
   382  3134 f007               	beq @e
   383  3136 c580               	cmp io_stop
   384  3138 f003               	beq @e
   385  313a c8                 	iny
   386  313b 80ed               	bra @l
   387                          @e:
   388  313d 200f31             	jsr io_a0y
   389                          @t:
   390  3140 98                 	tya				; trim spaces off the end
   391  3141 f00c               	beq @z
   392  3143 88                 	dey
   393  3144 b728               	lda [a2],y
   394  3146 29ff00             	and #$00ff
   395  3149 c92000             	cmp #' '
   396  314c f0f2               	beq @t
   397  314e c8                 	iny
   398                          @z:
   399  314f 8404               	sty d1
   400  3151 6406               	stz d1+2
   401  3153 60                 	rts
   402                          
   403                          ; LINE INPUT ["prompt";] string variable: the whole line
   404                          st_line:
   405  3154 20442f             	jsr io_peek
   406  3157 c98400             	cmp #TK_INPUT
   407  315a f003               	beq @i
   408  315c 4c3946             	jmp st_gline
   409                          @i:
   410  315f e634d002e636       	+INC32 a5
   411  3165 20442f             	jsr io_peek
   412  3168 c92300             	cmp #'#'
   413  316b d003               	bne @nf
   414  316d 4c9593             	jmp st_flinput
   415                          @nf:
   416  3170 206b2f             	jsr io_prompt
   417  3173 209c38             	jsr target
   418  3176 a51c               	lda d7
   419  3178 c90400             	cmp #K_STR
   420  317b d03c               	bne @tm
   421  317d d426d424           	+PUSH32 a1
   422  3181 d436d434           	+PUSH32 a5
   423  3185 20d30e             	jsr inputline
   424  3188 a500               	lda d0
   425  318a 1003               	bpl @ok
   426  318c 4c932f             	jmp io_brk
   427                          @ok:
   428  318f 688534688536       	+POP32 a5
   429  3195 688524688526       	+POP32 a1
   430  319b a00000             	ldy #0
   431                          @len:
   432  319e b720               	lda [a0],y
   433  31a0 29ff00             	and #$00ff
   434  31a3 f003               	beq @le
   435  31a5 c8                 	iny
   436  31a6 80f6               	bra @len
   437                          @le:
   438  31a8 8404               	sty d1
   439  31aa 6406               	stz d1+2
   440  31ac 208c30             	jsr io_vstr
   441  31af a90400             	lda #K_STR
   442  31b2 851c               	sta d7
   443  31b4 641e               	stz d7+2
   444  31b6 4c373a             	jmp assign
   445                          @tm:
   446  31b9 a903004c4f1c       	+ERROR E_TM
   447                          
   448                          ; ---------------------------------------------------------------- READ, DATA, RESTORE
   449                          
   450                          st_read:
   451                          @l:
   452  31bf 209c38             	jsr target			; -> A1, D7
   453  31c2 d426d424           	+PUSH32 a1
   454  31c6 d41c               	pei (d7)
   455  31c8 200d32             	jsr dataitem			; -> A0, D1
   456  31cb 68                 	pla
   457  31cc 851c               	sta d7
   458  31ce 688524688526       	+POP32 a1
   459  31d4 205c30             	jsr io_val
   460  31d7 d014               	bne @sn
   461  31d9 20373a             	jsr assign
   462  31dc 20442f             	jsr io_peek
   463  31df c92c00             	cmp #','
   464  31e2 d008               	bne @r
   465  31e4 e634d002e636       	+INC32 a5
   466  31ea 80d3               	bra @l
   467                          @r:
   468  31ec 60                 	rts
   469                          @sn:
   470  31ed a03400b7388540c8...	+LDD32 D_DATLIN, t0		; the error is in the DATA line
   471  31fa a02800a5409738c8...	+STD32 t0, D_CURLIN
   472  3207 a900004c4f1c       	+ERROR E_SN
   473                          
   474                          ; the next DATA item -> A0 = text, D1 = length
   475                          dataitem:
   476  320d a03800b7388520c8...	+LDD32 D_DATPTR, a0
   477  321a a03400b7388524c8...	+LDD32 D_DATLIN, a1
   478  3227 a05a00b73829ff00   	+LDDB D_DATIN
   479  322f f015               	beq @search
   480  3231 c90100             	cmp #1
   481  3234 f035               	beq @item
   482  3236 20552f             	jsr io_pka0			; after an item: a comma, or the end of the statement
   483  3239 c92c00             	cmp #','
   484  323c d008               	bne @search
   485  323e e620d002e622       	+INC32 a0
   486  3244 8025               	bra @item
   487                          @search:
   488  3246 a724               	lda [a1]			; no program at all
   489  3248 f069               	beq @od
   490                          @sl:
   491  324a 20552f             	jsr io_pka0
   492  324d f00d               	beq @next
   493  324f c93a00             	cmp #':'
   494  3252 f008               	beq @next
   495  3254 c98300             	cmp #TK_DATA
   496  3257 f00c               	beq @found
   497  3259 20e50f             	jsr skipstmt
   498                          @next:
   499  325c 203710             	jsr nextstmt
   500  325f a500               	lda d0
   501  3261 3050               	bmi @od
   502  3263 80e5               	bra @sl
   503                          @found:
   504  3265 e620d002e622       	+INC32 a0
   505                          @item:
   506  326b 20552f             	jsr io_pka0
   507  326e c92200             	cmp #'"'
   508  3271 d00b               	bne @u
   509  3273 e620d002e622       	+INC32 a0
   510  3279 20ee30             	jsr io_scanq
   511  327c 8006               	bra @save
   512                          @u:
   513  327e a93a00             	lda #':'
   514  3281 201d31             	jsr io_scanu
   515                          @save:
   516  3284 a03800a5209738c8...	+STD32 a0, D_DATPTR
   517  3291 a03400a5249738c8...	+STD32 a1, D_DATLIN
   518  329e a90200             	lda #2
   519  32a1 a05a00e2209738c2...	+STDB D_DATIN
   520  32aa a5288520a52a8522   	+MOV32 a2, a0
   521  32b2 60                 	rts
   522                          @od:
   523  32b3 a909004c4f1c       	+ERROR E_OD
   524                          
   525                          ; RESTORE [line]
   526                          st_restore:
   527  32b9 20740f             	jsr peek
   528  32bc 20c80f             	jsr isjump
   529  32bf b00f               	bcs @top
   530  32c1 20bb05             	jsr jumpline
   531  32c4 20cb0a             	jsr findline
   532  32c7 a5040506           	+TST32 d1
   533  32cb f015               	beq @us
   534  32cd 4cf60c             	jmp restore_at
   535                          @top:
   536  32d0 18a5386900408520...	+LEAD D_SIZE, a0
   537  32df 4cf60c             	jmp restore_at
   538                          @us:
   539  32e2 a902004c4f1c       	+ERROR E_US
   540                          
   541                          ; ---------------------------------------------------------------- DIM
   542                          
   543                          ; the SUBBLK bytes on the stack (as the caller sees them at S+1) are at A2 (bank 0)
   544                          st_dim:
   545  32e8 20af34             	jsr getname
   546  32eb a734               	lda [a5]
   547  32ed 29ff00             	and #$00ff
   548  32f0 c92800             	cmp #'('
   549  32f3 d054               	bne @sn
   550  32f5 3b                 	tsc
   551  32f6 38                 	sec
   552  32f7 e94800             	sbc #SUBBLK
   553  32fa 1b                 	tcs
   554  32fb 20b937             	jsr subscripts			; -> D6 = number of dimensions, the largest indexes at S+1
   555  32fe 205533             	jsr io_sub
   556  3301 a618               	ldx d6
   557  3303 a00000             	ldy #0
   558                          @c:
   559  3306 18                 	clc				; counts are one more than the largest index
   560  3307 b728               	lda [a2],y
   561  3309 690100             	adc #1
   562  330c 9728               	sta [a2],y
   563  330e c8                 	iny
   564  330f c8                 	iny
   565  3310 b728               	lda [a2],y
   566  3312 690000             	adc #0
   567  3315 9728               	sta [a2],y
   568  3317 c8                 	iny
   569  3318 c8                 	iny
   570  3319 ca                 	dex
   571  331a d0ea               	bne @c
   572  331c a51c               	lda d7
   573  331e 098000             	ora #$80
   574  3321 851c               	sta d7
   575  3323 208c35             	jsr findvar
   576  3326 a5200522           	+TST32 a0
   577  332a d023               	bne @dd
   578  332c 205533             	jsr io_sub
   579  332f 207839             	jsr makearray
   580  3332 3b                 	tsc
   581  3333 18                 	clc
   582  3334 694800             	adc #SUBBLK
   583  3337 1b                 	tcs
   584  3338 20442f             	jsr io_peek
   585  333b c92c00             	cmp #','
   586  333e d008               	bne @r
   587  3340 e634d002e636       	+INC32 a5
   588  3346 80a0               	bra st_dim
   589                          @r:
   590  3348 60                 	rts
   591                          @sn:
   592  3349 a900004c4f1c       	+ERROR E_SN
   593                          @dd:
   594  334f a90b004c4f1c       	+ERROR E_DD
   595                          
   596                          ; A2 = the caller's S+1 (S+3 here)
   597                          io_sub:
   598  3355 3b                 	tsc
   599  3356 1a                 	inc
   600  3357 1a                 	inc
   601  3358 1a                 	inc
   602  3359 8528               	sta a2
   603  335b 642a               	stz a2+2
   604  335d 60                 	rts
   605                          
   606                          ; ---------------------------------------------------------------- LOMEM, HIMEM
   607                          
   608                          ; HIMEM address: the last byte the variables can use. Clears the variables
   609                          st_himem:
   610  335e 20697f             	jsr evaladdr
   611  3361 a5048500a5068502   	+MOV32 d1, d0
   612  3369 a502c91800d005a5...	+CMPI32 RAMTOP, d0
   613  3375 b052               	bcs io_fc
   614  3377 a01000b7388508c8...	+LDD32 D_PRGEND, d2
   615  3384 18a5086900048508...	+ADDI32 1024, d2
   616  3393 a502c50ad004a500...	+CMP32 d2, d0
   617  339d 902a               	bcc io_fc
   618  339f a00800a5009738c8...	+STD32 d0, D_HIMEM
   619  33ac e600d002e602       	+INC32 d0
   620  33b2 a500               	lda d0
   621  33b4 29feff             	and #$fffe
   622  33b7 8500               	sta d0
   623  33b9 a00c00a5009738c8...	+STD32 d0, D_MEMTOP
   624  33c6 4c990c             	jmp clear_all
   625                          io_fc:
   626  33c9 a906004c4f1c       	+ERROR E_FC
   627                          
   628                          ; LOMEM address: use the BASIC buffer there, or start a new empty one there
   629                          st_lomem:
   630  33cf 20697f             	jsr evaladdr
   631  33d2 a5048500a5068502   	+MOV32 d1, d0
   632  33da a500               	lda d0
   633  33dc 4a                 	lsr
   634  33dd b0ea               	bcs io_fc
   635  33df a502c90100d005a5...	+CMPI32 DEF_LOMEM, d0
   636  33eb 90dc               	bcc io_fc
   637  33ed 20c48d             	jsr closeall			; (the files belong to this block)
   638  33f0 d43ad438           	+PUSH32 a6
   639  33f4 a5008538a502853a   	+MOV32 d0, a6
   640  33fc 206102             	jsr checkblock
   641  33ff f062               	beq @use
   642                          	; nothing there: a new buffer, up to the same HIMEM (or the default HIMEM if the
   643                          	; current one is below the new buffer)
   644  3401 a301               	lda 1,s
   645  3403 8520               	sta a0
   646  3405 a303               	lda 3,s
   647  3407 8522               	sta a0+2
   648  3409 a00800             	ldy #D_HIMEM
   649  340c b720               	lda [a0],y
   650  340e 8500               	sta d0
   651  3410 c8                 	iny
   652  3411 c8                 	iny
   653  3412 b720               	lda [a0],y
   654  3414 8502               	sta d0+2
   655  3416 a5388504a53a8506   	+MOV32 a6, d1
   656  341e 18a5046900448504...	+ADDI32 D_SIZE+1024, d1
   657  342d a502c506d004a500...	+CMP32 d1, d0
   658  3437 b01f               	bcs @hm
   659  3439 a9ffff8500a91600...	+LDI32 DEF_HIMEM, d0
   660  3443 a502c506d004a500...	+CMP32 d1, d0
   661  344d b009               	bcs @hm
   662  344f 68853868853a       	+POP32 a6
   663  3455 8271ff             	brl io_fc
   664                          @hm:
   665  3458 203803             	jsr setup
   666  345b 20790c             	jsr do_new
   667  345e 68                 	pla
   668  345f 68                 	pla
   669  3460 4c1e04             	jmp ready
   670                          @use:
   671  3463 68                 	pla
   672  3464 68                 	pla
   673  3465 a538               	lda a6
   674  3467 8f001000           	sta+3 BPTR
   675  346b a53a               	lda a6+2
   676  346d 8f021000           	sta+3 BPTR+2
   677  3471 a05207e220a90097...	+CLRDB D_LBLOK
   678  347c 20a702             	jsr checkprog
   679  347f f003               	beq @ok
   680  3481 20990c             	jsr clear_all
   681                          @ok:
   682  3484 a04000a900009738...	+CLRD32 D_CONTPTR
   683  3490 18a5386900288520...	+LEAD D_CSTTOP, a0
   684  349f a03000a5209738c8...	+STD32 a0, D_CSP
   685  34ac 4c1e04             	jmp ready
   686                          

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
    13  34af 20740f             	jsr peek
    14  34b2 a500               	lda d0
    15  34b4 29ff00             	and #$00ff
    16  34b7 203335             	jsr xp_alpha
    17  34ba b071               	bcs @sn
    18  34bc a06000             	ldy #D_NAME
    19                          @l:
    20  34bf a734               	lda [a5]
    21  34c1 29ff00             	and #$00ff
    22  34c4 203335             	jsr xp_alpha
    23  34c7 9005               	bcc @c
    24  34c9 204035             	jsr xp_digit
    25  34cc b01c               	bcs @sfx
    26                          @c:
    27  34ce c96100             	cmp #'a'			; (crunch made it upper case already, apart from DATA/INPUT text)
    28  34d1 9003               	bcc @u
    29  34d3 e92000             	sbc #$20
    30                          @u:
    31  34d6 e634d002e636       	+INC32 a5
    32  34dc c08000             	cpy #D_NAME+32
    33  34df b04c               	bcs @sn
    34  34e1 e220               	+A8
    35  34e3 9738               	sta [a6],y
    36  34e5 c220               	+A16
    37  34e7 c8                 	iny
    38  34e8 80d5               	bra @l
    39                          @sfx:
    40  34ea aa                 	tax				; the character after the name
    41  34eb 98                 	tya
    42  34ec 38                 	sec
    43  34ed e96000             	sbc #D_NAME
    44  34f0 a05e009738         	+STD D_NAMELEN
    45  34f5 8a                 	txa
    46  34f6 a20300             	ldx #K_FLT
    47  34f9 c92400             	cmp #'$'
    48  34fc d005               	bne @i
    49  34fe a20400             	ldx #K_STR
    50  3501 801f               	bra @t
    51                          @i:
    52  3503 c92500             	cmp #'%'
    53  3506 d005               	bne @lg
    54  3508 a20100             	ldx #K_INT
    55  350b 8015               	bra @t
    56                          @lg:
    57  350d c92600             	cmp #'&'
    58  3510 d016               	bne @r
    59  3512 a00100             	ldy #1
    60  3515 b734               	lda [a5],y
    61  3517 29ff00             	and #$00ff
    62  351a c94800             	cmp #'H'			; &H after a name starts a number, not a suffix
    63  351d f009               	beq @r
    64  351f a20200             	ldx #K_LONG
    65                          @t:
    66  3522 e634d002e636       	+INC32 a5
    67                          @r:
    68  3528 861c               	stx d7
    69  352a 641e               	stz d7+2
    70  352c 60                 	rts
    71                          @sn:
    72  352d a900004c4f1c       	+ERROR E_SN
    73                          
    74                          ; A = a character (high byte 0): carry clear if it's a letter. keeps A, X and Y
    75                          xp_alpha:
    76  3533 48                 	pha
    77  3534 29dfff             	and #$ffdf
    78  3537 38                 	sec
    79  3538 e94100             	sbc #'A'
    80  353b c91a00             	cmp #26
    81  353e 68                 	pla
    82  353f 60                 	rts
    83                          
    84                          ; A = a character (high byte 0): carry clear if it's a digit. keeps A, X and Y
    85                          xp_digit:
    86  3540 48                 	pha
    87  3541 38                 	sec
    88  3542 e93000             	sbc #'0'
    89  3545 c90a00             	cmp #10
    90  3548 68                 	pla
    91  3549 60                 	rts
    92                          
    93                          ; xp_key = D7.b | D_NAMELEN.b << 8, t0 = A6+D_NAME-6 (so [t0],y lines up with [entry],y)
    94                          ; -> X = the name length
    95                          xp_mkkey:
    96  354a a05e00b738         	+LDD D_NAMELEN
    97  354f aa                 	tax
    98  3550 eb                 	xba
    99  3551 8580               	sta xp_key
   100  3553 a51c               	lda d7
   101  3555 29ff00             	and #$00ff
   102  3558 0580               	ora xp_key
   103  355a 8580               	sta xp_key
   104  355c 18a538695a008540...	+LEAD D_NAME-6, t0
   105  356b 60                 	rts
   106                          
   107                          ; the entry at A0: Z set if it's D7/D_NAME (xp_mkkey made the key)
   108                          xp_match:
   109  356c a00400             	ldy #4
   110  356f b720               	lda [a0],y
   111  3571 c580               	cmp xp_key
   112  3573 d016               	bne @r
   113  3575 eb                 	xba
   114  3576 29ff00             	and #$00ff
   115  3579 aa                 	tax
   116  357a a00600             	ldy #6
   117  357d e220               	+A8
   118                          @c:
   119  357f b720               	lda [a0],y
   120  3581 d740               	cmp [t0],y
   121  3583 d004               	bne @x
   122  3585 c8                 	iny
   123  3586 ca                 	dex
   124  3587 d0f6               	bne @c
   125                          @x:
   126  3589 c220               	+A16
   127                          @r:
   128  358b 60                 	rts
   129                          
   130                          ; find the variable D_NAME of kind D7 (bit 7 = array) -> A0 entry, or 0 (Z set if 0).
   131                          ; keeps D7
   132                          findvar:
   133  358c 204a35             	jsr xp_mkkey
   134  358f a01407b738c8c817...	+TSTD32 D_FNFRAME
   135  3598 f059               	beq @vars
   136  359a a51c               	lda d7
   137  359c 29ff00             	and #$00ff
   138  359f c94000             	cmp #$40
   139  35a2 b04f               	bcs @vars
   140  35a4 a01407b7388528c8...	+LDD32 D_FNFRAME, a2
   141                          @fr:
   142  35b1 a00400             	ldy #FN_CNT
   143  35b4 b728               	lda [a2],y
   144  35b6 8582               	sta xp_cnt
   145  35b8 18                 	clc
   146  35b9 a528               	lda a2
   147  35bb 691000             	adc #FN_ENT
   148  35be 8520               	sta a0
   149  35c0 a52a               	lda a2+2
   150  35c2 690000             	adc #0
   151  35c5 8522               	sta a0+2
   152                          @fl:
   153  35c7 a582               	lda xp_cnt
   154  35c9 f018               	beq @fn
   155  35cb c682               	dec xp_cnt
   156  35cd 206c35             	jsr xp_match
   157  35d0 f063               	beq @ok				; a parameter: A0 is laid out like a variable
   158  35d2 18a5206938008520...	+ADDI32 FN_ESIZE, a0
   159  35e1 80e4               	bra @fl
   160                          @fn:
   161  35e3 a00200             	ldy #FN_PREV+2			; the next call out
   162  35e6 b728               	lda [a2],y
   163  35e8 aa                 	tax
   164  35e9 a728               	lda [a2]
   165  35eb 8528               	sta a2
   166  35ed 862a               	stx a2+2
   167  35ef 052a               	ora a2+2
   168  35f1 d0be               	bne @fr
   169                          @vars:
   170  35f3 a01400b7388520c8...	+LDD32 D_VARBOT, a0
   171  3600 a00c00b7388528c8...	+LDD32 D_MEMTOP, a2
   172                          @l:
   173  360d a522c52ad004a520...	+CMP32 a2, a0
   174  3617 b018               	bcs @nf
   175  3619 206c35             	jsr xp_match
   176  361c f017               	beq @ok
   177  361e 18                 	clc
   178  361f a520               	lda a0
   179  3621 6720               	adc [a0]
   180  3623 aa                 	tax
   181  3624 a00200             	ldy #2
   182  3627 a522               	lda a0+2
   183  3629 7720               	adc [a0],y
   184  362b 8522               	sta a0+2
   185  362d 8620               	stx a0
   186  362f 80dc               	bra @l
   187                          @nf:
   188  3631 64206422           	+CLR32 a0
   189                          @ok:
   190  3635 a5200522           	+TST32 a0
   191  3639 60                 	rts
   192                          
   193                          ; A0 = a variable entry -> A1 = its data (D0 = the name length rounded up to even)
   194                          vardata:
   195  363a a00500             	ldy #5
   196  363d b720               	lda [a0],y
   197  363f 29ff00             	and #$00ff
   198  3642 1a                 	inc
   199  3643 29feff             	and #$fffe
   200  3646 8500               	sta d0
   201  3648 6402               	stz d0+2
   202  364a 18                 	clc
   203  364b 690600             	adc #6
   204  364e 6520               	adc a0				; (no carry out of the add above)
   205  3650 8524               	sta a1
   206  3652 a522               	lda a0+2
   207  3654 690000             	adc #0
   208  3657 8526               	sta a1+2
   209  3659 60                 	rts
   210                          
   211                          ; sizes of the kinds
   212                          ksize:
   213  365a 0004080a08         	!byte 0,4,8,10,8
   214                          
   215                          ; the scalar D_NAME of kind D7: find it or make it -> A1 data. keeps D7
   216                          scalar:
   217  365f 208c35             	jsr findvar
   218  3662 f003               	beq @new
   219  3664 4c3a36             	jmp vardata
   220                          @new:
   221  3667 a51c               	lda d7
   222  3669 29ff00             	and #$00ff
   223  366c aa                 	tax
   224  366d bd5a36             	lda ksize,x
   225  3670 29ff00             	and #$00ff
   226  3673 8518               	sta d6
   227  3675 641a               	stz d6+2
   228                          	; fall into newvar
   229                          
   230                          ; make a variable D_NAME of kind D7 with D6 bytes of data (even) -> A0 entry, A1 data
   231                          ; (zeroed). Only done when no temporary strings are in use. keeps D7
   232                          newvar:
   233  3677 a05e00b738         	+LDD D_NAMELEN
   234  367c 1a                 	inc
   235  367d 29feff             	and #$fffe
   236  3680 18                 	clc
   237  3681 690600             	adc #6
   238  3684 8500               	sta d0
   239  3686 6402               	stz d0+2
   240  3688 18a50065188500a5...	+ADD32 d6, d0			; entry size
   241  3695 207937             	jsr @room
   242  3698 9037               	bcc @ok
   243  369a a02400b738c8c817...	+TSTD32 D_GARBAGE
   244  36a3 f026               	beq @om
   245  36a5 d402d400           	+PUSH32 d0
   246  36a9 d41ad418           	+PUSH32 d6
   247  36ad d41ed41c           	+PUSH32 d7
   248  36b1 20bf7d             	jsr gc
   249  36b4 68851c68851e       	+POP32 d7
   250  36ba 68851868851a       	+POP32 d6
   251  36c0 688500688502       	+POP32 d0
   252  36c6 207937             	jsr @room
   253  36c9 9006               	bcc @ok
   254                          @om:
   255  36cb a901004c4f1c       	+ERROR E_OM
   256                          @ok:
   257                          	; the new entry goes below any temporary strings still in use (an FN body making a
   258                          	; variable while the caller is half way through an expression); its size then covers
   259                          	; them too, so the table can still be walked
   260  36d1 a02000b7388520c8...	+LDD32 D_TMPPTR, a0
   261  36de 38a520e5008520a5...	+SUB32 d0, a0
   262  36eb a01400b7388504c8...	+LDD32 D_VARBOT, d1
   263  36f8 38a504e5208504a5...	+SUB32 a0, d1
   264  3705 a01400a5209738c8...	+STD32 a0, D_VARBOT
   265  3712 a02000a5209738c8...	+STD32 a0, D_TMPPTR
   266  371f a504               	lda d1
   267  3721 8720               	sta [a0]
   268  3723 a00200             	ldy #2
   269  3726 a506               	lda d1+2
   270  3728 9720               	sta [a0],y
   271  372a 204a35             	jsr xp_mkkey			; -> X = the name length
   272  372d a00400             	ldy #4
   273  3730 a580               	lda xp_key
   274  3732 9720               	sta [a0],y			; kind, name length
   275  3734 a00600             	ldy #6
   276  3737 e220               	+A8
   277                          @n:
   278  3739 b740               	lda [t0],y
   279  373b 9720               	sta [a0],y
   280  373d c8                 	iny
   281  373e ca                 	dex
   282  373f d0f8               	bne @n
   283  3741 c220               	+A16
   284  3743 203a36             	jsr vardata
   285  3746 a5248540a5268542   	+MOV32 a1, t0
   286  374e a5188544a51a8546   	+MOV32 d6, t1			; bytes to clear
   287  3756 a00000             	ldy #0
   288                          @z:
   289  3759 a90000             	lda #0
   290  375c a646               	ldx t1+2
   291  375e f00c               	beq @lo
   292                          @zk:					; 64K at a time
   293  3760 9740               	sta [t0],y
   294  3762 c8                 	iny
   295  3763 c8                 	iny
   296  3764 d0fa               	bne @zk
   297  3766 e642               	inc t0+2
   298  3768 c646               	dec t1+2
   299  376a 80ed               	bra @z
   300                          @lo:
   301  376c a644               	ldx t1
   302  376e f008               	beq @r
   303                          @zl:
   304  3770 9740               	sta [t0],y
   305  3772 c8                 	iny
   306  3773 c8                 	iny
   307  3774 ca                 	dex
   308  3775 ca                 	dex
   309  3776 d0f8               	bne @zl
   310                          @r:
   311  3778 60                 	rts
   312                          @room:					; carry set if D0 bytes don't fit below the variables
   313  3779 a02000b7388504c8...	+LDD32 D_TMPPTR, d1
   314  3786 a01c00             	ldy #D_STRTOP
   315  3789 38                 	sec
   316  378a a504               	lda d1
   317  378c f738               	sbc [a6],y
   318  378e 8504               	sta d1
   319  3790 c8                 	iny
   320  3791 c8                 	iny
   321  3792 a506               	lda d1+2
   322  3794 f738               	sbc [a6],y
   323  3796 8506               	sta d1+2
   324  3798 38a504e900018504...	+SUBI32 256, d1
   325  37a7 900e               	bcc @no
   326  37a9 a506c502d004a504...	+CMP32 d0, d1
   327  37b3 9002               	bcc @no
   328  37b5 18                 	clc
   329  37b6 60                 	rts
   330                          @no:
   331  37b7 38                 	sec
   332  37b8 60                 	rts
   333                          
   334                          ; subscripts in parentheses at A5, for the array D_NAME of kind D7. The caller makes
   335                          ; SUBBLK bytes on the stack: the values go there (up to 8, longs, at S+1 for the caller).
   336                          ; D6 = how many. Keeps the name and D7 (expressions in the subscripts can use other
   337                          ; variables). Block: +0 the values, +32 name length, +34 kind, +36 name, +68 count
   338                          SUBBLK		= 72
   339                          subscripts:
   340  37b9 a05e00b738         	+LDD D_NAMELEN
   341  37be 8323               	sta 3+32,s
   342  37c0 a51c               	lda d7
   343  37c2 8325               	sta 3+34,s
   344  37c4 206738             	jsr xp_blk
   345  37c7 a02400             	ldy #36
   346                          @sv:
   347  37ca b744               	lda [t1],y
   348  37cc 9740               	sta [t0],y
   349  37ce c8                 	iny
   350  37cf c8                 	iny
   351  37d0 c04400             	cpy #68
   352  37d3 d0f5               	bne @sv
   353  37d5 a90000             	lda #0
   354  37d8 8347               	sta 3+68,s
   355  37da e634d002e636       	+INC32 a5			; the (
   356                          @l:
   357  37e0 20343b             	jsr eval
   358  37e3 18a5386980008520...	+LEAD D_VA, a0
   359  37f2 201e74             	jsr toint
   360  37f5 a5000502           	+TST32 d0
   361  37f9 d00e               	bne @bs
   362  37fb a506               	lda d1+2
   363  37fd c90001             	cmp #$0100
   364  3800 b007               	bcs @bs
   365  3802 a347               	lda 3+68,s
   366  3804 c90800             	cmp #8
   367  3807 9006               	bcc @k
   368                          @bs:
   369  3809 a90a004c4f1c       	+ERROR E_BS
   370                          @k:
   371  380f 206738             	jsr xp_blk
   372  3812 a347               	lda 3+68,s
   373  3814 0a                 	asl
   374  3815 0a                 	asl
   375  3816 a8                 	tay
   376  3817 a504               	lda d1
   377  3819 9740               	sta [t0],y
   378  381b c8                 	iny
   379  381c c8                 	iny
   380  381d a506               	lda d1+2
   381  381f 9740               	sta [t0],y
   382  3821 a347               	lda 3+68,s
   383  3823 1a                 	inc
   384  3824 8347               	sta 3+68,s
   385  3826 20740f             	jsr peek
   386  3829 e634d002e636       	+INC32 a5
   387  382f a500               	lda d0
   388  3831 29ff00             	and #$00ff
   389  3834 c92c00             	cmp #','
   390  3837 f0a7               	beq @l
   391  3839 c92900             	cmp #')'
   392  383c d023               	bne @sn
   393  383e a323               	lda 3+32,s
   394  3840 a05e009738         	+STD D_NAMELEN
   395  3845 a325               	lda 3+34,s
   396  3847 851c               	sta d7
   397  3849 206738             	jsr xp_blk
   398  384c a02400             	ldy #36
   399                          @rs:
   400  384f b740               	lda [t0],y
   401  3851 9744               	sta [t1],y
   402  3853 c8                 	iny
   403  3854 c8                 	iny
   404  3855 c04400             	cpy #68
   405  3858 d0f5               	bne @rs
   406  385a a347               	lda 3+68,s
   407  385c 8518               	sta d6
   408  385e 641a               	stz d6+2
   409  3860 60                 	rts
   410                          @sn:
   411  3861 a900004c4f1c       	+ERROR E_SN
   412                          
   413                          ; (called by subscripts only) t0 = subscripts' block on the stack, t1 = A6+D_NAME-36
   414                          xp_blk:
   415  3867 3b                 	tsc
   416  3868 18                 	clc
   417  3869 690500             	adc #5
   418  386c 8540               	sta t0
   419  386e 6442               	stz t0+2
   420  3870 18a538693c008544...	+LEAD D_NAME-36, t1
   421  387f 60                 	rts
   422                          
   423                          ; D0 = D0 * D1 (the low 32 bits). keeps the other registers
   424                          xp_mullo:
   425  3880 a5008560a5028562   	+MOV32 d0, rt_x
   426  3888 a5048564a5068566   	+MOV32 d1, rt_y
   427  3890 20f600             	jsr rt_mulu32
   428  3893 a5688500a56a8502   	+MOV32 rt_r, d0
   429  389b 60                 	rts
   430                          
   431                          ; an assignment target at A5 (variable or array element) -> A1 data, D7 kind
   432                          target:
   433  389c 20af34             	jsr getname
   434  389f a734               	lda [a5]
   435  38a1 29ff00             	and #$00ff
   436  38a4 c92800             	cmp #'('
   437  38a7 f003               	beq @a
   438  38a9 4c5f36             	jmp scalar
   439                          @a:
   440  38ac a90100             	lda #1				; make the array if it isn't there
   441  38af 8514               	sta d5
   442  38b1 6416               	stz d5+2
   443                          	; fall into arrayref
   444                          
   445                          ; an array element: D_NAME, kind D7, A5 at the (. The array has to have been made with
   446                          ; DIM (D5 isn't used any more)
   447                          ; -> A1 element, D7 kind
   448                          arrayref:
   449  38b3 a514               	lda d5
   450  38b5 48                 	pha
   451  38b6 3b                 	tsc
   452  38b7 38                 	sec
   453  38b8 e94800             	sbc #SUBBLK
   454  38bb 1b                 	tcs
   455  38bc 20b937             	jsr subscripts
   456  38bf a349               	lda SUBBLK+1,s
   457  38c1 8514               	sta d5
   458  38c3 a51c               	lda d7
   459  38c5 098000             	ora #$80
   460  38c8 851c               	sta d7
   461  38ca 208c35             	jsr findvar
   462  38cd d006               	bne @have
   463  38cf a91a004c4f1c       	+ERROR E_AN			; no DIM for it
   464                          @have:
   465  38d5 203a36             	jsr vardata			; A1 = ndims.w, counts
   466  38d8 a724               	lda [a1]
   467  38da c518               	cmp d6
   468  38dc f006               	beq @nd
   469                          @bs:
   470  38de a90a004c4f1c       	+ERROR E_BS
   471                          @nd:
   472  38e4 18a5246902008524...	+ADDI32 2, a1
   473                          	; offset = ((i0 * c1 + i1) * c2 + i2) ...
   474  38f3 64006402           	+CLR32 d0
   475  38f7 3b                 	tsc
   476  38f8 1a                 	inc
   477  38f9 8548               	sta t2				; the indexes
   478  38fb 644a               	stz t2+2
   479  38fd 644c               	stz t3
   480                          @o:
   481  38ff a724               	lda [a1]			; count
   482  3901 8504               	sta d1
   483  3903 a00200             	ldy #2
   484  3906 b724               	lda [a1],y
   485  3908 8506               	sta d1+2
   486  390a 18a5246904008524...	+ADDI32 4, a1
   487  3919 a44c               	ldy t3				; index
   488  391b b748               	lda [t2],y
   489  391d 8508               	sta d2
   490  391f c8                 	iny
   491  3920 c8                 	iny
   492  3921 b748               	lda [t2],y
   493  3923 850a               	sta d2+2
   494  3925 a50ac506d004a508...	+CMP32 d1, d2
   495  392f b0ad               	bcs @bs
   496  3931 208038             	jsr xp_mullo
   497  3934 18a50065088500a5...	+ADD32 d2, d0
   498  3941 a54c               	lda t3
   499  3943 18                 	clc
   500  3944 690400             	adc #4
   501  3947 854c               	sta t3
   502  3949 4a                 	lsr
   503  394a 4a                 	lsr
   504  394b c518               	cmp d6
   505  394d d0b0               	bne @o
   506  394f a51c               	lda d7
   507  3951 297f00             	and #$007f
   508  3954 851c               	sta d7
   509  3956 aa                 	tax
   510  3957 bd5a36             	lda ksize,x
   511  395a 29ff00             	and #$00ff
   512  395d 8504               	sta d1
   513  395f 6406               	stz d1+2
   514  3961 208038             	jsr xp_mullo
   515  3964 18a52465008524a5...	+ADD32 d0, a1
   516  3971 3b                 	tsc
   517  3972 18                 	clc
   518  3973 694a00             	adc #SUBBLK+2
   519  3976 1b                 	tcs
   520  3977 60                 	rts
   521                          
   522                          ; make array D_NAME of kind D7 (bit 7 set or not) with D6 dimensions, counts at A2
   523                          makearray:
   524  3978 a51c               	lda d7
   525  397a 098000             	ora #$80
   526  397d 851c               	sta d7
   527  397f a90100             	lda #1				; elements
   528  3982 8510               	sta d4
   529  3984 6412               	stz d4+2
   530  3986 644c               	stz t3
   531                          @t:
   532  3988 a44c               	ldy t3
   533  398a b728               	lda [a2],y
   534  398c 8564               	sta rt_y
   535  398e c8                 	iny
   536  398f c8                 	iny
   537  3990 b728               	lda [a2],y
   538  3992 8566               	sta rt_y+2
   539  3994 0564               	ora rt_y
   540  3996 f018               	beq @fc
   541  3998 a5108560a5128562   	+MOV32 d4, rt_x
   542  39a0 20f600             	jsr rt_mulu32
   543  39a3 a56c               	lda rt_r+4
   544  39a5 056e               	ora rt_r+6
   545  39a7 d007               	bne @fc
   546  39a9 a56a               	lda rt_r+2
   547  39ab c90001             	cmp #$0100
   548  39ae 9006               	bcc @k
   549                          @fc:
   550  39b0 a906004c4f1c       	+ERROR E_FC
   551                          @k:
   552  39b6 a5688510a56a8512   	+MOV32 rt_r, d4
   553  39be a54c               	lda t3
   554  39c0 18                 	clc
   555  39c1 690400             	adc #4
   556  39c4 854c               	sta t3
   557  39c6 4a                 	lsr
   558  39c7 4a                 	lsr
   559  39c8 c518               	cmp d6
   560  39ca d0bc               	bne @t
   561  39cc a51c               	lda d7
   562  39ce 297f00             	and #$007f
   563  39d1 aa                 	tax
   564  39d2 bd5a36             	lda ksize,x
   565  39d5 29ff00             	and #$00ff
   566  39d8 8504               	sta d1
   567  39da 6406               	stz d1+2
   568  39dc a5108500a5128502   	+MOV32 d4, d0
   569  39e4 208038             	jsr xp_mullo			; bytes of elements
   570  39e7 d41ad418           	+PUSH32 d6
   571  39eb d42ad428           	+PUSH32 a2
   572  39ef a518               	lda d6
   573  39f1 0a                 	asl
   574  39f2 0a                 	asl
   575  39f3 1a                 	inc
   576  39f4 1a                 	inc
   577  39f5 18                 	clc
   578  39f6 6500               	adc d0
   579  39f8 8518               	sta d6				; data size
   580  39fa a502               	lda d0+2
   581  39fc 690000             	adc #0
   582  39ff 851a               	sta d6+2
   583  3a01 207736             	jsr newvar
   584  3a04 68852868852a       	+POP32 a2
   585  3a0a 68851868851a       	+POP32 d6
   586  3a10 a518               	lda d6
   587  3a12 8724               	sta [a1]
   588  3a14 18a5246902008524...	+ADDI32 2, a1
   589  3a23 a518               	lda d6
   590  3a25 0a                 	asl
   591  3a26 0a                 	asl
   592  3a27 854c               	sta t3
   593  3a29 a00000             	ldy #0
   594                          @c:
   595  3a2c b728               	lda [a2],y
   596  3a2e 9724               	sta [a1],y
   597  3a30 c8                 	iny
   598  3a31 c8                 	iny
   599  3a32 c44c               	cpy t3
   600  3a34 d0f6               	bne @c
   601  3a36 60                 	rts
   602                          
   603                          ; store VA in the variable at A1 of kind D7
   604                          assign:
   605  3a37 a51c               	lda d7
   606  3a39 c90400             	cmp #K_STR
   607  3a3c f079               	beq @str
   608  3a3e a08000b738         	+LDD D_VA
   609  3a43 c90300             	cmp #T_STR
   610  3a46 f07c               	beq @tm
   611  3a48 18a5386980008520...	+LEAD D_VA, a0
   612  3a57 a51c               	lda d7
   613  3a59 c90300             	cmp #K_FLT
   614  3a5c f03a               	beq @flt
   615  3a5e d426d424           	+PUSH32 a1
   616  3a62 d41ed41c           	+PUSH32 d7
   617  3a66 201e74             	jsr toint
   618  3a69 68851c68851e       	+POP32 d7
   619  3a6f 688524688526       	+POP32 a1
   620  3a75 a00000             	ldy #0
   621  3a78 a51c               	lda d7
   622  3a7a c90100             	cmp #K_INT
   623  3a7d f00e               	beq @i32
   624  3a7f a500               	lda d0
   625  3a81 8724               	sta [a1]
   626  3a83 a00200             	ldy #2
   627  3a86 a502               	lda d0+2
   628  3a88 9724               	sta [a1],y
   629  3a8a a00400             	ldy #4
   630                          @i32:
   631  3a8d a504               	lda d1
   632  3a8f 9724               	sta [a1],y
   633  3a91 c8                 	iny
   634  3a92 c8                 	iny
   635  3a93 a506               	lda d1+2
   636  3a95 9724               	sta [a1],y
   637  3a97 60                 	rts
   638                          @flt:
   639  3a98 d426d424           	+PUSH32 a1
   640  3a9c 207674             	jsr toflt
   641  3a9f 68852c68852e       	+POP32 a3
   642  3aa5 18a5386984008520...	+LEAD D_VA+4, a0
   643  3ab4 4c4e73             	jmp fcopy
   644                          @str:
   645  3ab7 a08000b738         	+LDD D_VA
   646  3abc c90300             	cmp #T_STR
   647  3abf d003               	bne @tm
   648  3ac1 4c1d7c             	jmp strassign
   649                          @tm:
   650  3ac4 a903004c4f1c       	+ERROR E_TM
   651                          
   652                          ; load the variable at A1 of kind D7 into VA
   653                          loadvar:
   654  3aca 18a5386980008520...	+LEAD D_VA, a0
   655  3ad9 a51c               	lda d7
   656  3adb c90100             	cmp #K_INT
   657  3ade f039               	beq @i32
   658  3ae0 a20800             	ldx #8
   659  3ae3 a00100             	ldy #T_INT
   660  3ae6 c90400             	cmp #K_STR
   661  3ae9 d003               	bne @nf
   662  3aeb a00300             	ldy #T_STR
   663                          @nf:
   664  3aee c90300             	cmp #K_FLT
   665  3af1 d006               	bne @cp
   666  3af3 a00200             	ldy #T_FLT
   667  3af6 a20a00             	ldx #10
   668                          @cp:
   669  3af9 98                 	tya
   670  3afa 8720               	sta [a0]			; the type
   671  3afc 18a5386984008540...	+LEAD D_VA+4, t0
   672  3b0b a00000             	ldy #0
   673                          @l:
   674  3b0e b724               	lda [a1],y
   675  3b10 9740               	sta [t0],y
   676  3b12 c8                 	iny
   677  3b13 c8                 	iny
   678  3b14 ca                 	dex
   679  3b15 ca                 	dex
   680  3b16 d0f6               	bne @l
   681  3b18 60                 	rts
   682                          @i32:
   683  3b19 a724               	lda [a1]
   684  3b1b 8504               	sta d1
   685  3b1d a00200             	ldy #2
   686  3b20 b724               	lda [a1],y
   687  3b22 8506               	sta d1+2
   688  3b24 a20000             	ldx #0
   689  3b27 c90080             	cmp #$8000
   690  3b2a 9001               	bcc @p
   691  3b2c ca                 	dex
   692                          @p:
   693  3b2d 8600               	stx d0
   694  3b2f 8602               	stx d0+2
   695  3b31 4ceb7f             	jmp setint
   696                          
   697                          ; ---------------------------------------------------------------- expressions
   698                          
   699                          ; evaluate the expression at A5 into VA
   700                          eval:
   701  3b34 3b                 	tsc
   702  3b35 c90020             	cmp #STKLIMIT
   703  3b38 b006               	bcs ex_xor
   704  3b3a a90e004c4f1c       	+ERROR E_ST
   705                          
   706                          ex_xor:
   707  3b40 a20000             	ldx #xp_dxor-xp_d
   708  3b43 8021               	bra xp_level
   709                          ex_or:
   710  3b45 a20800             	ldx #xp_dor-xp_d
   711  3b48 801c               	bra xp_level
   712                          ex_and:
   713  3b4a a21000             	ldx #xp_dand-xp_d
   714  3b4d 8017               	bra xp_level
   715                          ex_add:
   716  3b4f a21800             	ldx #xp_dadd-xp_d
   717  3b52 8012               	bra xp_level
   718                          ex_mod:
   719  3b54 a22000             	ldx #xp_dmod-xp_d
   720  3b57 800d               	bra xp_level
   721                          ex_idiv:
   722  3b59 a22800             	ldx #xp_didiv-xp_d
   723  3b5c 8008               	bra xp_level
   724                          ex_mul:
   725  3b5e a23000             	ldx #xp_dmul-xp_d
   726  3b61 8003               	bra xp_level
   727                          ex_pow:
   728  3b63 a23800             	ldx #xp_dpow-xp_d
   729                          	; fall into xp_level
   730                          
   731                          ; a level of binary operators: X = its descriptor in xp_d. left operand, then while one of
   732                          ; the level's operators follows: push VA, the right operand, VA = VB op VA
   733                          xp_level:
   734  3b66 da                 	phx
   735  3b67 fcc93b             	jsr (xp_d,x)
   736                          @l:
   737  3b6a 20740f             	jsr peek
   738  3b6d a301               	lda 1,s
   739  3b6f aa                 	tax
   740  3b70 a500               	lda d0
   741  3b72 29ff00             	and #$00ff
   742  3b75 8540               	sta t0
   743  3b77 bdcd3b             	lda xp_d+4,x
   744  3b7a 29ff00             	and #$00ff
   745  3b7d c540               	cmp t0
   746  3b7f f00f               	beq @o1
   747  3b81 bdcf3b             	lda xp_d+6,x
   748  3b84 29ff00             	and #$00ff
   749  3b87 c540               	cmp t0
   750  3b89 d03c               	bne @r
   751  3b8b bdd03b             	lda xp_d+7,x
   752  3b8e 8003               	bra @o
   753                          @o1:
   754  3b90 bdce3b             	lda xp_d+5,x
   755                          @o:
   756  3b93 29ff00             	and #$00ff
   757  3b96 48                 	pha				; the operator
   758  3b97 e634d002e636       	+INC32 a5
   759  3b9d a08e00b738488888...	+PUSHVA
   760  3baa a313               	lda 16+2+1,s			; the level (under VA and the operator)
   761  3bac aa                 	tax
   762  3bad fccb3b             	jsr (xp_d+2,x)
   763  3bb0 a09000689738c8c8...	+POPVB
   764  3bbd 68                 	pla
   765  3bbe 8500               	sta d0
   766  3bc0 6402               	stz d0+2
   767  3bc2 20173f             	jsr binop
   768  3bc5 80a3               	bra @l
   769                          @r:
   770  3bc7 fa                 	plx
   771  3bc8 60                 	rts
   772                          
   773                          ; the levels: left operand, right operand, then two operator characters with their
   774                          ; OP_ codes (the same one twice when the level has one operator)
   775                          xp_d:
   776                          xp_dxor:
   777  3bc9 453b453b           	!word ex_or, ex_or
   778  3bcd c60ac60a           	!byte TK_XOR, OP_XOR, TK_XOR, OP_XOR
   779                          xp_dor:
   780  3bd1 4a3b4a3b           	!word ex_and, ex_and
   781  3bd5 c509c509           	!byte TK_OR, OP_OR, TK_OR, OP_OR
   782                          xp_dand:
   783  3bd9 093c093c           	!word ex_not, ex_not
   784  3bdd c408c408           	!byte TK_AND, OP_AND, TK_AND, OP_AND
   785                          xp_dadd:
   786  3be1 543b543b           	!word ex_mod, ex_mod
   787  3be5 2b012d02           	!byte '+', OP_ADD, '-', OP_SUB
   788                          xp_dmod:
   789  3be9 593b593b           	!word ex_idiv, ex_idiv
   790  3bed c806c806           	!byte TK_MOD, OP_MOD, TK_MOD, OP_MOD
   791                          xp_didiv:
   792  3bf1 5e3b5e3b           	!word ex_mul, ex_mul
   793  3bf5 5c055c05           	!byte 92, OP_IDIV, 92, OP_IDIV	; backslash
   794                          xp_dmul:
   795  3bf9 c33cc33c           	!word ex_neg, ex_neg
   796  3bfd 2a032f04           	!byte '*', OP_MUL, '/', OP_DIV
   797                          xp_dpow:
   798  3c01 4b3dc83c           	!word primary, powarg		; the right side of ^ can have a sign (2^-1)
   799  3c05 5e075e07           	!byte '^', OP_POW, '^', OP_POW
   800                          
   801                          ex_not:
   802  3c09 20740f             	jsr peek
   803  3c0c a500               	lda d0
   804  3c0e 29ff00             	and #$00ff
   805  3c11 c9c700             	cmp #TK_NOT
   806  3c14 d03a               	bne ex_rel
   807  3c16 e634d002e636       	+INC32 a5
   808  3c1c 20093c             	jsr ex_not
   809  3c1f 18a5386980008520...	+LEAD D_VA, a0
   810  3c2e 201e74             	jsr toint
   811  3c31 a50049ffff8500a5...	+NOT32 d0
   812  3c3f a50449ffff8504a5...	+NOT32 d1
   813  3c4d 4ceb7f             	jmp setint
   814                          
   815                          ex_rel:
   816  3c50 204f3b             	jsr ex_add
   817                          @l:
   818  3c53 20740f             	jsr peek
   819  3c56 a20000             	ldx #0				; mask
   820  3c59 a500               	lda d0
   821                          @o:
   822  3c5b 29ff00             	and #$00ff
   823  3c5e c93d00             	cmp #'='
   824  3c61 d006               	bne @lt
   825  3c63 8a                 	txa
   826  3c64 090100             	ora #1
   827  3c67 8014               	bra @n
   828                          @lt:
   829  3c69 c93c00             	cmp #'<'
   830  3c6c d006               	bne @gt
   831  3c6e 8a                 	txa
   832  3c6f 090200             	ora #2
   833  3c72 8009               	bra @n
   834                          @gt:
   835  3c74 c93e00             	cmp #'>'
   836  3c77 d00f               	bne @e
   837  3c79 8a                 	txa
   838  3c7a 090400             	ora #4
   839                          @n:
   840  3c7d aa                 	tax
   841  3c7e e634d002e636       	+INC32 a5
   842  3c84 a734               	lda [a5]
   843  3c86 80d3               	bra @o
   844                          @e:
   845  3c88 8a                 	txa
   846  3c89 f031               	beq @r
   847  3c8b c90700             	cmp #7				; <=> isn't an operator
   848  3c8e f02d               	beq @sn
   849  3c90 48                 	pha
   850  3c91 a08e00b738488888...	+PUSHVA
   851  3c9e 204f3b             	jsr ex_add
   852  3ca1 a09000689738c8c8...	+POPVB
   853  3cae 68                 	pla
   854  3caf 18                 	clc
   855  3cb0 691000             	adc #OP_REL
   856  3cb3 8500               	sta d0
   857  3cb5 6402               	stz d0+2
   858  3cb7 20173f             	jsr binop
   859  3cba 8097               	bra @l
   860                          @r:
   861  3cbc 60                 	rts
   862                          @sn:
   863  3cbd a900004c4f1c       	+ERROR E_SN
   864                          
   865                          ; unary minus binds less tightly than ^ (-2^2 is -4)
   866                          ex_neg:
   867  3cc3 a2633b             	ldx #ex_pow
   868  3cc6 8003               	bra xp_sign
   869                          powarg:					; the right side of ^ can have a sign (2^-1)
   870  3cc8 a24b3d             	ldx #primary
   871                          	; fall into xp_sign
   872                          
   873                          ; signs, then the operand: X = the routine for the operand without a sign
   874                          xp_sign:
   875  3ccb ca                 	dex
   876  3ccc da                 	phx				; rts goes to it
   877                          @l:
   878  3ccd 20740f             	jsr peek
   879  3cd0 a500               	lda d0
   880  3cd2 29ff00             	and #$00ff
   881  3cd5 c92b00             	cmp #'+'
   882  3cd8 d008               	bne @m
   883  3cda e634d002e636       	+INC32 a5
   884  3ce0 80eb               	bra @l
   885                          @m:
   886  3ce2 c92d00             	cmp #'-'
   887  3ce5 f001               	beq @n
   888  3ce7 60                 	rts				; to the routine
   889                          @n:
   890  3ce8 e634d002e636       	+INC32 a5
   891  3cee a301               	lda 1,s
   892  3cf0 aa                 	tax
   893  3cf1 e8                 	inx
   894  3cf2 20cb3c             	jsr xp_sign
   895  3cf5 68                 	pla
   896                          	; fall into negva
   897                          
   898                          ; VA = -VA
   899                          negva:
   900  3cf6 a08000b738         	+LDD D_VA
   901  3cfb c90100             	cmp #T_INT
   902  3cfe d032               	bne @f
   903  3d00 18a5386980008520...	+LEAD D_VA, a0
   904  3d0f 201e74             	jsr toint
   905  3d12 38                 	sec
   906  3d13 a90000             	lda #0
   907  3d16 e504               	sbc d1
   908  3d18 8504               	sta d1
   909  3d1a a90000             	lda #0
   910  3d1d e506               	sbc d1+2
   911  3d1f 8506               	sta d1+2
   912  3d21 a90000             	lda #0
   913  3d24 e500               	sbc d0
   914  3d26 8500               	sta d0
   915  3d28 a90000             	lda #0
   916  3d2b e502               	sbc d0+2
   917  3d2d 8502               	sta d0+2
   918  3d2f 4ceb7f             	jmp setint
   919                          @f:
   920  3d32 c90200             	cmp #T_FLT
   921  3d35 d00e               	bne @tm
   922  3d37 a08d00             	ldy #D_VA+13			; the sign is the top bit of the last byte
   923  3d3a e220               	+A8
   924  3d3c b738               	lda [a6],y
   925  3d3e 4980               	eor #$80
   926  3d40 9738               	sta [a6],y
   927  3d42 c220               	+A16
   928  3d44 60                 	rts
   929                          @tm:
   930  3d45 a903004c4f1c       	+ERROR E_TM
   931                          
   932                          primary:
   933  3d4b 3b                 	tsc
   934  3d4c c90020             	cmp #STKLIMIT
   935  3d4f 9029               	bcc @st
   936  3d51 20740f             	jsr peek
   937  3d54 a500               	lda d0
   938  3d56 29ff00             	and #$00ff
   939  3d59 204035             	jsr xp_digit
   940  3d5c 9028               	bcc @num
   941  3d5e c92e00             	cmp #'.'
   942  3d61 f023               	beq @num
   943  3d63 c92600             	cmp #'&'
   944  3d66 f01e               	beq @num
   945  3d68 c92200             	cmp #34
   946  3d6b f031               	beq @str
   947  3d6d c92800             	cmp #'('
   948  3d70 f067               	beq @par
   949  3d72 203335             	jsr xp_alpha
   950  3d75 9073               	bcc @var
   951  3d77 4c1e3e             	jmp xp_ptok
   952                          @st:
   953  3d7a a90e004c4f1c       	+ERROR E_ST
   954                          @sn:
   955  3d80 a900004c4f1c       	+ERROR E_SN
   956                          @num:
   957  3d86 a5348520a5368522   	+MOV32 a5, a0
   958  3d8e 202178             	jsr parsenum
   959  3d91 a500               	lda d0
   960  3d93 30eb               	bmi @sn				; D0 = -1: not a number
   961  3d95 a5208534a5228536   	+MOV32 a0, a5
   962  3d9d 60                 	rts
   963                          @str:
   964  3d9e e634d002e636       	+INC32 a5
   965  3da4 a5348500a5368502   	+MOV32 a5, d0			; the pointer
   966  3dac a00000             	ldy #0
   967                          @sl:
   968  3daf b734               	lda [a5],y
   969  3db1 29ff00             	and #$00ff
   970  3db4 f00c               	beq @se
   971  3db6 c8                 	iny
   972  3db7 c92200             	cmp #34
   973  3dba d0f3               	bne @sl
   974  3dbc 88                 	dey				; the closing quote isn't part of it
   975  3dbd 8404               	sty d1
   976  3dbf c8                 	iny
   977  3dc0 8002               	bra @sz
   978                          @se:
   979  3dc2 8404               	sty d1
   980                          @sz:
   981  3dc4 6406               	stz d1+2
   982  3dc6 98                 	tya
   983  3dc7 18                 	clc
   984  3dc8 6534               	adc a5
   985  3dca 8534               	sta a5
   986  3dcc a536               	lda a5+2
   987  3dce 690000             	adc #0
   988  3dd1 8536               	sta a5+2
   989  3dd3 a90300             	lda #T_STR
   990  3dd6 4c923e             	jmp xp_setv
   991                          @par:
   992  3dd9 e634d002e636       	+INC32 a5
   993  3ddf 20343b             	jsr eval
   994  3de2 a92900             	lda #')'
   995  3de5 8500               	sta d0
   996  3de7 4c850f             	jmp expect
   997                          @var:
   998  3dea 20af34             	jsr getname
   999  3ded a734               	lda [a5]
  1000  3def 29ff00             	and #$00ff
  1001  3df2 c92800             	cmp #'('
  1002  3df5 d00a               	bne @scalar
  1003  3df7 6414               	stz d5
  1004  3df9 6416               	stz d5+2
  1005  3dfb 20b338             	jsr arrayref
  1006  3dfe 4cca3a             	jmp loadvar
  1007                          @scalar:
  1008  3e01 208c35             	jsr findvar
  1009  3e04 f006               	beq @zero
  1010  3e06 203a36             	jsr vardata
  1011  3e09 4cca3a             	jmp loadvar
  1012                          @zero:
  1013  3e0c 18a53869b0008524...	+LEAD D_VZERO, a1		; a variable that doesn't exist yet reads as 0 or ""
  1014  3e1b 4cca3a             	jmp loadvar
  1015                          
  1016                          ; primary: a token (a function, CALL, LOMEM, HIMEM, FN, a two byte token)
  1017                          xp_ptok:
  1018  3e1e c9cd00             	cmp #TK_FIRSTFN
  1019  3e21 9013               	bcc @kw
  1020  3e23 c9f900             	cmp #TK_LASTFN+1
  1021  3e26 b03a               	bcs @ext
  1022  3e28 e634d002e636       	+INC32 a5
  1023  3e2e e9cc00             	sbc #TK_FIRSTFN-1		; carry is clear
  1024  3e31 0a                 	asl
  1025  3e32 aa                 	tax
  1026  3e33 7cbf3e             	jmp (fntab,x)
  1027                          @kw:
  1028  3e36 e634d002e636       	+INC32 a5
  1029  3e3c c9a400             	cmp #TK_CALL
  1030  3e3f d003               	bne @k1
  1031  3e41 4c7385             	jmp fn_call
  1032                          @k1:
  1033  3e44 c9ad00             	cmp #TK_LOMEM
  1034  3e47 d003               	bne @k2
  1035  3e49 4c5385             	jmp fn_lomem
  1036                          @k2:
  1037  3e4c c9ae00             	cmp #TK_HIMEM
  1038  3e4f d003               	bne @k3
  1039  3e51 4c5e85             	jmp fn_himem
  1040                          @k3:
  1041  3e54 c9cc00             	cmp #TK_FN
  1042  3e57 d003               	bne @sn
  1043  3e59 4c2a52             	jmp fn_user
  1044                          @sn:
  1045  3e5c a900004c4f1c       	+ERROR E_SN
  1046                          ; a two byte token in an expression
  1047                          @ext:
  1048  3e62 c9ff00             	cmp #TK_EXT
  1049  3e65 d0f5               	bne @sn
  1050  3e67 e634d002e636       	+INC32 a5
  1051  3e6d a734               	lda [a5]
  1052  3e6f 29ff00             	and #$00ff
  1053  3e72 e634d002e636       	+INC32 a5
  1054  3e78 c91300             	cmp #TX_TEXTWIDTH
  1055  3e7b d003               	bne @x1
  1056  3e7d 4cee72             	jmp fn_textwidth
  1057                          @x1:
  1058  3e80 c90200             	cmp #TX_FIRSTFN
  1059  3e83 90d7               	bcc @sn
  1060  3e85 c90c00             	cmp #TX_LASTFN+1
  1061  3e88 b0d2               	bcs @sn
  1062  3e8a e90100             	sbc #TX_FIRSTFN-1		; carry is clear
  1063  3e8d 0a                 	asl
  1064  3e8e aa                 	tax
  1065  3e8f 7cab3e             	jmp (fntab2,x)
  1066                          
  1067                          
  1068                          ; VA = type A, data D0:D1 (8 bytes)
  1069                          xp_setv:
  1070  3e92 a08000             	ldy #D_VA
  1071  3e95 9738               	sta [a6],y
  1072  3e97 a20000             	ldx #0
  1073  3e9a a08400             	ldy #D_VA+4
  1074                          @l:
  1075  3e9d b500               	lda d0,x
  1076  3e9f 9738               	sta [a6],y
  1077  3ea1 c8                 	iny
  1078  3ea2 c8                 	iny
  1079  3ea3 e8                 	inx
  1080  3ea4 e8                 	inx
  1081  3ea5 e00800             	cpx #8
  1082  3ea8 d0f3               	bne @l
  1083  3eaa 60                 	rts
  1084                          
  1085                          fntab2:
  1086  3eab 4483b682c482cb82...	!word fn_time,fn_tyear,fn_tmonth,fn_tdom,fn_tdow,fn_thour,fn_tminute,fn_tsecond
  1087  3ebb bd82ee82           	!word fn_tms,fn_tepoch
  1088                          
  1089                          fntab:
  1090  3ebf fb80408193819d81...	!word fn_sgn,fn_int,fn_fix,fn_abs,fn_sqr,fn_rnd,fn_log,fn_log
  1091  3ecf e081eb81f381fb81...	!word fn_log10,fn_exp,fn_sin,fn_cos,fn_tan,fn_atn,fn_asn,fn_acs
  1092  3edf 1d82318414852c85...	!word fn_pi,fn_root,fn_peek,fn_fre,fn_len,fn_asc,fn_val,fn_chr
  1093  3eef 5d86f98608873487...	!word fn_str,fn_left,fn_right,fn_mid,fn_hex,fn_dec,fn_instr
  1094  3efd 238a938aa58aaa8a...	!word fn_string,fn_space,fn_ucase,fn_lcase,fn_inkey,fn_pos,fn_cint,fn_err,fn_erl,fn_rndbyte,fn_irnd
  1095  3f13 d4937e94           	!word fn_eof,fn_lof
  1096                          
  1097                          ; ---------------------------------------------------------------- operators
  1098                          
  1099                          ; VA = VB op VA, D0 = the operator (D7 = it too, as on the 68000). The operator stays on
  1100                          ; the stack (3,s in xp_bop) so no callee has to keep D7
  1101                          binop:
  1102  3f17 a500               	lda d0
  1103  3f19 851c               	sta d7
  1104  3f1b 641e               	stz d7+2
  1105  3f1d 48                 	pha
  1106  3f1e 20233f             	jsr xp_bop
  1107  3f21 68                 	pla
  1108  3f22 60                 	rts
  1109                          
  1110                          xp_bop:
  1111  3f23 a08000b738         	+LDD D_VA
  1112  3f28 aa                 	tax
  1113  3f29 a09000b738         	+LDD D_VB
  1114  3f2e c90300             	cmp #T_STR
  1115  3f31 d003               	bne @ns
  1116  3f33 4c6d40             	jmp @str
  1117                          @ns:
  1118  3f36 e00300             	cpx #T_STR
  1119  3f39 d003               	bne @nt
  1120  3f3b 4c8d40             	jmp @tm
  1121                          @nt:
  1122  3f3e 8544               	sta t1				; VB's type
  1123  3f40 8640               	stx t0				; VA's
  1124  3f42 a303               	lda 3,s
  1125  3f44 c91000             	cmp #OP_REL
  1126  3f47 b00e               	bcs @mixed
  1127  3f49 aa                 	tax
  1128  3f4a bda640             	lda xp_cls-1,x
  1129  3f4d 29ff00             	and #$00ff
  1130  3f50 f005               	beq @mixed
  1131  3f52 4a                 	lsr
  1132  3f53 b06d               	bcs @float
  1133  3f55 800e               	bra @int
  1134                          @mixed:
  1135  3f57 a540               	lda t0				; + - * and comparisons: integers if both are
  1136  3f59 c90100             	cmp #T_INT
  1137  3f5c d064               	bne @float
  1138  3f5e a544               	lda t1
  1139  3f60 c90100             	cmp #T_INT
  1140  3f63 d05d               	bne @float
  1141                          @int:
  1142  3f65 18a5386990008520...	+LEAD D_VB, a0
  1143  3f74 201e74             	jsr toint
  1144  3f77 d402d400           	+PUSH32 d0
  1145  3f7b d406d404           	+PUSH32 d1
  1146  3f7f 18a5386980008520...	+LEAD D_VA, a0
  1147  3f8e 201e74             	jsr toint
  1148  3f91 a5008508a502850a   	+MOV32 d0, d2
  1149  3f99 a504850ca506850e   	+MOV32 d1, d3
  1150  3fa1 688504688506       	+POP32 d1
  1151  3fa7 688500688502       	+POP32 d0
  1152                          	; D0:D1 = left, D2:D3 = right
  1153  3fad a303               	lda 3,s
  1154  3faf c91000             	cmp #OP_REL
  1155  3fb2 b008               	bcs @icmp
  1156  3fb4 0a                 	asl
  1157  3fb5 aa                 	tax
  1158  3fb6 fcb640             	jsr (xp_it-2,x)
  1159  3fb9 4ceb7f             	jmp setint
  1160                          @icmp:
  1161  3fbc 20b974             	jsr cmp64
  1162  3fbf 829300             	brl @relres
  1163                          @float:
  1164  3fc2 18a5386990008520...	+LEAD D_VB, a0
  1165  3fd1 207674             	jsr toflt
  1166  3fd4 18a5386980008520...	+LEAD D_VA, a0
  1167  3fe3 207674             	jsr toflt
  1168  3fe6 a09400             	ldy #D_VB+4
  1169  3fe9 a20000             	ldx #0
  1170  3fec 209340             	jsr xp_tofp
  1171  3fef a08400             	ldy #D_VA+4
  1172  3ff2 a21000             	ldx #FPARG-FPACC
  1173  3ff5 209340             	jsr xp_tofp
  1174  3ff8 a303               	lda 3,s
  1175  3ffa c91000             	cmp #OP_REL
  1176  3ffd b043               	bcs @fcmp
  1177  3fff aa                 	tax
  1178  4000 bdb040             	lda xp_ft-1,x
  1179  4003 29ff00             	and #$00ff
  1180  4006 aa                 	tax
  1181  4007 e220               	+A8
  1182  4009 a920               	lda #X
  1183  400b 9f00fc1b           	sta IO,x
  1184  400f c220               	+A16
  1185  4011 a303               	lda 3,s
  1186  4013 c90400             	cmp #OP_DIV
  1187  4016 d009               	bne @fk
  1188  4018 afbffc1b           	lda FPCOND
  1189  401c 298000             	and #$0080
  1190  401f d066               	bne @dz
  1191                          @fk:
  1192  4021 20c073             	jsr fcheck
  1193  4024 a20000             	ldx #0
  1194  4027 a08400             	ldy #D_VA+4
  1195                          @fc:
  1196  402a bfe0fc1b           	lda FPACC,x
  1197  402e 9738               	sta [a6],y
  1198  4030 c8                 	iny
  1199  4031 c8                 	iny
  1200  4032 e8                 	inx
  1201  4033 e8                 	inx
  1202  4034 e00a00             	cpx #10
  1203  4037 d0f1               	bne @fc
  1204  4039 a90200             	lda #T_FLT
  1205  403c a080009738         	+STD D_VA
  1206  4041 60                 	rts
  1207                          @fcmp:
  1208  4042 e220               	+A8
  1209  4044 a920               	lda #X
  1210  4046 8f4ffc1b           	sta FP_CMP
  1211  404a c220               	+A16
  1212  404c afbffc1b           	lda FPCOND
  1213  4050 29ff00             	and #$00ff
  1214  4053 8510               	sta d4
  1215                          @relres:
  1216                          	; D4 = what was found (1 equal, 2 less, 4 greater); the operator wants op-OP_REL
  1217  4055 a303               	lda 3,s
  1218  4057 38                 	sec
  1219  4058 e91000             	sbc #OP_REL
  1220  405b 2510               	and d4
  1221  405d f003               	beq @z
  1222  405f a9ffff             	lda #$ffff
  1223                          @z:
  1224  4062 8500               	sta d0
  1225  4064 8502               	sta d0+2
  1226  4066 8504               	sta d1
  1227  4068 8506               	sta d1+2
  1228  406a 4ceb7f             	jmp setint
  1229                          @str:
  1230  406d e00300             	cpx #T_STR
  1231  4070 d01b               	bne @tm
  1232  4072 a303               	lda 3,s
  1233  4074 c90100             	cmp #OP_ADD
  1234  4077 d003               	bne @s1
  1235  4079 4c537b             	jmp concat
  1236                          @s1:
  1237  407c c91000             	cmp #OP_REL
  1238  407f 900c               	bcc @tm
  1239  4081 20ef74             	jsr strcmp
  1240  4084 82ceff             	brl @relres
  1241                          @dz:
  1242  4087 a905004c4f1c       	+ERROR E_DZ
  1243                          @tm:
  1244  408d a903004c4f1c       	+ERROR E_TM
  1245                          
  1246                          ; 10 bytes from D_xx(A6) (Y) to FPACC+X (X = 0 or 16 for FPARG)
  1247                          xp_tofp:
  1248  4093 b738               	lda [a6],y
  1249  4095 9fe0fc1b           	sta FPACC,x
  1250  4099 c8                 	iny
  1251  409a c8                 	iny
  1252  409b e8                 	inx
  1253  409c e8                 	inx
  1254  409d 8a                 	txa
  1255  409e 290f00             	and #$000f
  1256  40a1 c90a00             	cmp #10
  1257  40a4 d0ed               	bne xp_tofp
  1258  40a6 60                 	rts
  1259                          
  1260                          ; how each operator 1-10 is done: 0 integers if both are, 1 float, 2 integers
  1261                          xp_cls:
  1262  40a7 0000000102020102...	!byte 0,0,0,1,2,2,1,2,2,2
  1263                          
  1264                          ; the FP command for + - * / and ^ (the low byte of its address)
  1265                          xp_ft:
  1266  40b1 4445424300004e     	!byte <FP_ADD,<FP_SUB,<FP_MUL,<FP_DIV,0,0,<FP_POW
  1267                          
  1268                          ; integer operations: D0:D1 = D0:D1 op D2:D3
  1269                          xp_it:
  1270  40b8 cc40e6408e750000...	!word xp_iadd,xp_isub,mul64,0,divs64,xp_imod,0,xp_iand,xp_ior,xp_ixor
  1271                          
  1272                          xp_iadd:
  1273  40cc 18                 	clc
  1274  40cd a504               	lda d1
  1275  40cf 650c               	adc d3
  1276  40d1 8504               	sta d1
  1277  40d3 a506               	lda d1+2
  1278  40d5 650e               	adc d3+2
  1279  40d7 8506               	sta d1+2
  1280  40d9 a500               	lda d0
  1281  40db 6508               	adc d2
  1282  40dd 8500               	sta d0
  1283  40df a502               	lda d0+2
  1284  40e1 650a               	adc d2+2
  1285  40e3 8502               	sta d0+2
  1286  40e5 60                 	rts
  1287                          xp_isub:
  1288  40e6 38                 	sec
  1289  40e7 a504               	lda d1
  1290  40e9 e50c               	sbc d3
  1291  40eb 8504               	sta d1
  1292  40ed a506               	lda d1+2
  1293  40ef e50e               	sbc d3+2
  1294  40f1 8506               	sta d1+2
  1295  40f3 a500               	lda d0
  1296  40f5 e508               	sbc d2
  1297  40f7 8500               	sta d0
  1298  40f9 a502               	lda d0+2
  1299  40fb e50a               	sbc d2+2
  1300  40fd 8502               	sta d0+2
  1301  40ff 60                 	rts
  1302                          xp_imod:
  1303  4100 201276             	jsr divs64
  1304  4103 a5088500a50a8502   	+MOV32 d2, d0
  1305  410b a50c8504a50e8506   	+MOV32 d3, d1
  1306  4113 60                 	rts
  1307                          xp_iand:
  1308  4114 a20600             	ldx #6
  1309                          @l:
  1310  4117 b500               	lda d0,x
  1311  4119 3508               	and d2,x
  1312  411b 9500               	sta d0,x
  1313  411d ca                 	dex
  1314  411e ca                 	dex
  1315  411f 10f6               	bpl @l
  1316  4121 60                 	rts
  1317                          xp_ior:
  1318  4122 a20600             	ldx #6
  1319                          @l:
  1320  4125 b500               	lda d0,x
  1321  4127 1508               	ora d2,x
  1322  4129 9500               	sta d0,x
  1323  412b ca                 	dex
  1324  412c ca                 	dex
  1325  412d 10f6               	bpl @l
  1326  412f 60                 	rts
  1327                          xp_ixor:
  1328  4130 a20600             	ldx #6
  1329                          @l:
  1330  4133 b500               	lda d0,x
  1331  4135 5508               	eor d2,x
  1332  4137 9500               	sta d0,x
  1333  4139 ca                 	dex
  1334  413a ca                 	dex
  1335  413b 10f6               	bpl @l
  1336  413d 60                 	rts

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
    65  413e a504               	lda d1
    66  4140 48                 	pha
    67  4141 a500               	lda d0
    68  4143 48                 	pha
    69  4144 a90000             	lda #0
    70  4147 a0e001             	ldy #D_GCNT
    71  414a 9738               	sta [a6],y
    72  414c a92800             	lda #'('
    73  414f 209141             	jsr gf_skip
    74  4152 48                 	pha				; S+1 parentheses?, S+3 fewest, S+5 most
    75                          @l:
    76  4153 20ab41             	jsr gf_int32
    77  4156 a0e001             	ldy #D_GCNT
    78  4159 b738               	lda [a6],y
    79  415b c305               	cmp 5,s
    80  415d b02c               	bcs @sn				; too many
    81  415f 1a                 	inc
    82  4160 9738               	sta [a6],y
    83  4162 3a                 	dec
    84  4163 0a                 	asl
    85  4164 0a                 	asl
    86  4165 69c001             	adc #D_GARG
    87  4168 a8                 	tay
    88  4169 20c341             	jsr gf_std1
    89  416c a92c00             	lda #','
    90  416f 209141             	jsr gf_skip
    91  4172 d0df               	bne @l
    92  4174 68                 	pla
    93  4175 f008               	beq @c
    94  4177 a92900850020850f   	+EXPECT ')'
    95                          @c:
    96  417f a0e001             	ldy #D_GCNT
    97  4182 b738               	lda [a6],y
    98  4184 c301               	cmp 1,s
    99  4186 fa                 	plx
   100  4187 fa                 	plx
   101  4188 9001               	bcc @sn
   102  418a 60                 	rts
   103                          @sn:
   104  418b a900004c4f1c       	+ERROR E_SN
   105                          
   106                          ; A = a character: if it's next (after spaces), take it and return A = 1 (Z clear),
   107                          ; otherwise A = 0 (Z set)
   108                          gf_skip:
   109  4191 48                 	pha
   110  4192 20740f             	jsr peek
   111  4195 68                 	pla
   112  4196 4500               	eor d0
   113  4198 29ff00             	and #$00ff
   114  419b d00a               	bne @n
   115  419d e634d002e636       	+INC32 a5
   116  41a3 a90100             	lda #1
   117  41a6 60                 	rts
   118                          @n:
   119  41a7 a90000             	lda #0
   120  41aa 60                 	rts
   121                          
   122                          ; a whole number that fits in 32 bits (signed) -> D1
   123                          gf_int32:
   124  41ab 20547f             	jsr evalint
   125  41ae a506               	lda d1+2
   126  41b0 0a                 	asl
   127  41b1 a90000             	lda #0
   128  41b4 9001               	bcc @p
   129  41b6 3a                 	dec
   130                          @p:
   131  41b7 c500               	cmp d0
   132  41b9 d005               	bne @fc
   133  41bb c502               	cmp d0+2
   134  41bd d001               	bne @fc
   135  41bf 60                 	rts
   136                          @fc:
   137  41c0 4c6e80             	jmp fcerr
   138                          
   139                          ; the long at D_xx(A6) (Y = xx) = D1
   140                          gf_std1:
   141  41c3 a504               	lda d1
   142  41c5 9738               	sta [a6],y
   143  41c7 c8                 	iny
   144  41c8 c8                 	iny
   145  41c9 a506               	lda d1+2
   146  41cb 9738               	sta [a6],y
   147  41cd 60                 	rts
   148                          
   149                          ; gargs with D0 = A, D1 = X
   150                          gf_ga:
   151  41ce 8500               	sta d0
   152  41d0 8604               	stx d1
   153  41d2 4c3e41             	jmp gargs
   154                          
   155                          ; one argument -> D0
   156                          gf_arg1:
   157  41d5 a90100             	lda #1
   158  41d8 aa                 	tax
   159  41d9 20ce41             	jsr gf_ga
   160  41dc a0c001b7388500c8...	+LDD32 D_GARG,d0
   161  41e9 60                 	rts
   162                          
   163                          ; the video mode = A
   164                          gf_setmode:
   165  41ea e220               	+A8
   166  41ec 8f20fc1b           	sta IO_VIDMODE
   167  41f0 c220               	+A16
   168  41f2 60                 	rts
   169                          
   170                          ; after an error or Ctrl-Z in a graphics mode, go back to text so the message shows
   171                          textback:
   172  41f3 af20fc1b           	lda IO_VIDMODE
   173  41f7 29ff00             	and #$00ff
   174  41fa c90800             	cmp #8
   175  41fd b009               	bcs @r
   176  41ff a90900             	lda #9
   177  4202 20ea41             	jsr gf_setmode
   178  4205 4c2024             	jmp st_cls
   179                          @r:
   180  4208 60                 	rts
   181                          
   182                          ; GR(mode): 0, 1, 2 (16 colors) or 4, 5, 6 (4096 colors). Clears the screen
   183                          st_gr:
   184  4209 20d541             	jsr gf_arg1
   185  420c a502               	lda d0+2
   186  420e d012               	bne @fc
   187  4210 a500               	lda d0
   188  4212 c90700             	cmp #7
   189  4215 b00b               	bcs @fc
   190  4217 c90300             	cmp #3
   191  421a f006               	beq @fc
   192  421c 20ea41             	jsr gf_setmode
   193  421f 4cab42             	jmp st_grcls
   194                          @fc:
   195  4222 4c6e80             	jmp fcerr
   196                          
   197                          ; TEXT(mode): 8 (40 columns) or 9 (80 columns). Clears the screen
   198                          st_text:
   199  4225 20d541             	jsr gf_arg1
   200  4228 a502               	lda d0+2
   201  422a d012               	bne @fc
   202  422c a500               	lda d0
   203  422e c90800             	cmp #8
   204  4231 f005               	beq @ok
   205  4233 c90900             	cmp #9
   206  4236 d006               	bne @fc
   207                          @ok:
   208  4238 20ea41             	jsr gf_setmode
   209  423b 4c2024             	jmp st_cls
   210                          @fc:
   211  423e 4c6e80             	jmp fcerr
   212                          
   213                          ; the size of the graphics mode now in use -> D_GW, D_GH, D_GROW, D_GDEEP. Not a
   214                          ; graphics mode: Illegal function call
   215                          gsetup:
   216  4241 af20fc1b           	lda IO_VIDMODE
   217  4245 29ff00             	and #$00ff
   218  4248 c90700             	cmp #7
   219  424b b023               	bcs @fc
   220  424d c90300             	cmp #3
   221  4250 f01e               	beq @fc
   222  4252 0a                 	asl
   223  4253 0a                 	asl
   224  4254 0a                 	asl
   225  4255 aa                 	tax
   226  4256 a0e401             	ldy #D_GW
   227                          @l:
   228  4259 bd7342             	lda gf_modes,x
   229  425c c0ea01             	cpy #D_GDEEP
   230  425f f008               	beq @b
   231  4261 9738               	sta [a6],y
   232  4263 e8                 	inx
   233  4264 e8                 	inx
   234  4265 c8                 	iny
   235  4266 c8                 	iny
   236  4267 80f0               	bra @l
   237                          @b:
   238  4269 e220               	+A8
   239  426b 9738               	sta [a6],y
   240  426d c220               	+A16
   241  426f 60                 	rts
   242                          @fc:
   243  4270 4c6e80             	jmp fcerr
   244                          gf_modes:
   245  4273 780044003c000000...	!word 120,68,60,0, 240,136,120,0, 480,272,240,0, 0,0,0,0
   246  4293 78004400f0000100...	!word 120,68,240,1, 240,136,480,1, 480,272,960,1
   247                          
   248                          ; GRCLS: clear the graphics screen to black
   249                          st_grcls:
   250  42ab 204142             	jsr gsetup
   251  42ae a0e601             	ldy #D_GH
   252  42b1 b738               	lda [a6],y
   253  42b3 8560               	sta rt_x
   254  42b5 a0e801             	ldy #D_GROW
   255  42b8 b738               	lda [a6],y
   256  42ba 8564               	sta rt_y
   257  42bc 200800             	jsr rt_mulu16
   258  42bf a5688540a56a8542   	+MOV32 rt_r,t0
   259  42c7 46426640           	+LSR32 t0			; words
   260  42cb a900008520a91800...	+LDI32 VIDSTART,a0
   261  42d5 a00000             	ldy #0
   262                          @c:
   263  42d8 a90000             	lda #0
   264  42db 9720               	sta [a0],y
   265  42dd c8                 	iny
   266  42de c8                 	iny
   267  42df d002               	bne @n
   268  42e1 e622               	inc a0+2
   269                          @n:
   270  42e3 a540d002c642c640   	+DEC32 t0
   271  42eb a5400542           	+TST32 t0
   272  42ef d0e7               	bne @c
   273  42f1 60                 	rts
   274                          
   275                          ; GRCOLOR(color): the color for drawing when none is given
   276                          st_grcolor:
   277  42f2 20d541             	jsr gf_arg1
   278  42f5 a502               	lda d0+2
   279  42f7 d008               	bne @fc
   280  42f9 a500               	lda d0
   281  42fb a0e201             	ldy #D_GRCOLOR
   282  42fe 9738               	sta [a6],y
   283  4300 60                 	rts
   284                          @fc:
   285  4301 4c6e80             	jmp fcerr
   286                          
   287                          ; D7 = the color to draw with: argument D0 if there are more than D0 arguments, otherwise
   288                          ; GRCOLOR. 16 color modes: 0-15 (GRCOLOR uses its low 4 bits), put in both nibbles.
   289                          ; 4096 color modes: 16 bits (not swapped here: see the top)
   290                          gcolor:
   291  4304 a500               	lda d0
   292  4306 a0e001             	ldy #D_GCNT
   293  4309 d738               	cmp [a6],y
   294  430b b025               	bcs @def
   295  430d 0a                 	asl
   296  430e 0a                 	asl
   297  430f 69c001             	adc #D_GARG
   298  4312 a8                 	tay
   299  4313 b738               	lda [a6],y
   300  4315 851c               	sta d7
   301  4317 c8                 	iny
   302  4318 c8                 	iny
   303  4319 b738               	lda [a6],y
   304  431b 851e               	sta d7+2
   305  431d d036               	bne @fc
   306  431f a0ea01b73829ff00   	+LDDB D_GDEEP
   307  4327 d02b               	bne @r
   308  4329 a51c               	lda d7
   309  432b c91000             	cmp #16
   310  432e b025               	bcs @fc
   311  4330 801a               	bra @nib
   312                          @def:
   313  4332 641e               	stz d7+2
   314  4334 a0e201             	ldy #D_GRCOLOR
   315  4337 b738               	lda [a6],y
   316  4339 851c               	sta d7
   317  433b a0ea01b73829ff00   	+LDDB D_GDEEP
   318  4343 d00f               	bne @r
   319  4345 a51c               	lda d7
   320  4347 290f00             	and #15
   321  434a 851c               	sta d7
   322                          @nib:
   323  434c 0a                 	asl
   324  434d 0a                 	asl
   325  434e 0a                 	asl
   326  434f 0a                 	asl
   327  4350 051c               	ora d7
   328  4352 851c               	sta d7
   329                          @r:
   330  4354 60                 	rts
   331                          @fc:
   332  4355 4c6e80             	jmp fcerr
   333                          
   334                          ; coordinates in D_GARG must be within -32768..32767
   335                          gcoords:
   336  4358 a0e001             	ldy #D_GCNT
   337  435b b738               	lda [a6],y
   338  435d aa                 	tax
   339  435e a0c001             	ldy #D_GARG
   340                          @l:
   341  4361 b738               	lda [a6],y
   342  4363 0a                 	asl
   343  4364 a90000             	lda #0
   344  4367 9001               	bcc @p
   345  4369 3a                 	dec
   346                          @p:
   347  436a c8                 	iny
   348  436b c8                 	iny
   349  436c d738               	cmp [a6],y
   350  436e d006               	bne @fc
   351  4370 c8                 	iny
   352  4371 c8                 	iny
   353  4372 ca                 	dex
   354  4373 d0ec               	bne @l
   355  4375 60                 	rts
   356                          @fc:
   357  4376 4c6e80             	jmp fcerr
   358                          
   359                          ; plot (D2, D3) in color D7 (off the screen: nothing). keeps everything but D0/D1/A0
   360                          pset:
   361  4379 a50a               	lda d2+2			; whole coordinates: anything off the screen (however
   362  437b d053               	bne @r				; far) is left out, never wrapped around onto it
   363  437d a50e               	lda d3+2
   364  437f d04f               	bne @r
   365  4381 a0e401             	ldy #D_GW
   366  4384 a508               	lda d2
   367  4386 d738               	cmp [a6],y
   368  4388 b046               	bcs @r
   369  438a a0e601             	ldy #D_GH
   370  438d a50c               	lda d3
   371  438f d738               	cmp [a6],y
   372  4391 b03d               	bcs @r
   373  4393 8560               	sta rt_x
   374  4395 a0e801             	ldy #D_GROW
   375  4398 b738               	lda [a6],y
   376  439a 8564               	sta rt_y
   377  439c 200800             	jsr rt_mulu16
   378  439f a568               	lda rt_r
   379  43a1 8520               	sta a0
   380  43a3 a56a               	lda rt_r+2
   381  43a5 18                 	clc
   382  43a6 691800             	adc #VIDSTART >> 16
   383  43a9 8522               	sta a0+2
   384  43ab a0ea01b73829ff00   	+LDDB D_GDEEP
   385  43b3 f01c               	beq @n
   386  43b5 a06607b73829ff00   	+LDDB D_GRAD
   387  43bd f007               	beq @p
   388  43bf 20014e             	jsr gradpix			; -> D0, the pixel
   389  43c2 a500               	lda d0
   390  43c4 8002               	bra @s
   391                          @p:
   392  43c6 a51c               	lda d7
   393                          @s:
   394  43c8 48                 	pha
   395  43c9 a508               	lda d2
   396  43cb 0a                 	asl
   397  43cc a8                 	tay
   398  43cd 68                 	pla
   399  43ce 9720               	sta [a0],y
   400                          @r:
   401  43d0 60                 	rts
   402                          @n:
   403  43d1 a508               	lda d2
   404  43d3 4a                 	lsr
   405  43d4 a8                 	tay				; carry: the odd pixel
   406  43d5 e220               	+A8
   407  43d7 a9f0               	lda #$f0			; the even pixel is the high nibble
   408  43d9 9002               	bcc @e
   409  43db a90f               	lda #$0f
   410                          @e:
   411  43dd 8582               	sta gf_m
   412  43df b720               	lda [a0],y
   413  43e1 451c               	eor d7
   414  43e3 2582               	and gf_m
   415  43e5 5720               	eor [a0],y
   416  43e7 9720               	sta [a0],y
   417  43e9 c220               	+A16
   418  43eb 60                 	rts
   419                          
   420                          ; the long at X (d2 or d3) at least 0 and the one at X+8 (d4 or d5) at most the word at
   421                          ; D_xx(A6) - 1 (Y = xx: D_GW or D_GH)
   422                          gf_clip:
   423  43ec b502               	lda 2,x
   424  43ee 1004               	bpl @a
   425  43f0 7400               	stz 0,x
   426  43f2 7402               	stz 2,x
   427                          @a:
   428  43f4 b738               	lda [a6],y
   429  43f6 3a                 	dec
   430  43f7 8540               	sta t0
   431  43f9 d508               	cmp 8,x
   432  43fb a90000             	lda #0
   433  43fe f50a               	sbc 10,x
   434  4400 5003               	bvc @v
   435  4402 490080             	eor #$8000
   436                          @v:
   437  4405 1006               	bpl @r
   438  4407 a540               	lda t0
   439  4409 9508               	sta 8,x
   440  440b 740a               	stz 10,x
   441                          @r:
   442  440d 60                 	rts
   443                          
   444                          ; a horizontal line from D2 to D4 on row D3 (D2 <= D4). keeps D2-D7
   445                          hline:
   446  440e a50e               	lda d3+2			; (unsigned: a row above the screen is huge)
   447  4410 d040               	bne @r
   448  4412 a0e601             	ldy #D_GH
   449  4415 a50c               	lda d3
   450  4417 d738               	cmp [a6],y
   451  4419 b037               	bcs @r
   452  441b d40ad408           	+PUSH32 d2
   453  441f d412d410           	+PUSH32 d4
   454  4423 a20800             	ldx #d2
   455  4426 a0e401             	ldy #D_GW
   456  4429 20ec43             	jsr gf_clip
   457                          @b:
   458  442c a510c508a512e50a...	+gf_slt d4,d2
   459  4439 300b               	bmi @e
   460  443b 207943             	jsr pset
   461  443e e608d002e60a       	+INC32 d2
   462  4444 80e6               	bra @b
   463                          @e:
   464  4446 688510688512       	+POP32 d4
   465  444c 68850868850a       	+POP32 d2
   466                          @r:
   467  4452 60                 	rts
   468                          
   469                          ; carry set if the longs at X and X+8 are both negative, or both at least the word at
   470                          ; D_xx(A6) (Y = xx)
   471                          gf_off:
   472  4453 b738               	lda [a6],y
   473  4455 8580               	sta gf_k
   474  4457 b502               	lda 2,x
   475  4459 350a               	and 10,x
   476  445b 3016               	bmi @y
   477  445d 206844             	jsr @ge
   478  4460 9014               	bcc @r
   479  4462 8a                 	txa
   480  4463 18                 	clc
   481  4464 690800             	adc #8
   482  4467 aa                 	tax
   483                          @ge:
   484  4468 b502               	lda 2,x
   485  446a 3009               	bmi @n
   486  446c d005               	bne @y
   487  446e b500               	lda 0,x
   488  4470 c580               	cmp gf_k
   489  4472 60                 	rts
   490                          @y:
   491  4473 38                 	sec
   492  4474 60                 	rts
   493                          @n:
   494  4475 18                 	clc
   495                          @r:
   496  4476 60                 	rts
   497                          
   498                          ; D0 = the middle of the longs at X and X+8, worked out without overflowing
   499                          gf_mid:
   500  4477 b502               	lda 2,x
   501  4479 c90080             	cmp #$8000
   502  447c 6a                 	ror
   503  447d 8502               	sta d0+2
   504  447f b500               	lda 0,x
   505  4481 6a                 	ror
   506  4482 8500               	sta d0
   507  4484 b50a               	lda 10,x
   508  4486 c90080             	cmp #$8000
   509  4489 6a                 	ror
   510  448a 8542               	sta t0+2
   511  448c b508               	lda 8,x
   512  448e 6a                 	ror
   513  448f 8540               	sta t0
   514  4491 b500               	lda 0,x
   515  4493 3508               	and 8,x
   516  4495 290100             	and #1
   517  4498 18                 	clc
   518  4499 6540               	adc t0
   519  449b 8540               	sta t0
   520  449d 9002               	bcc @n
   521  449f e642               	inc t0+2
   522                          @n:
   523  44a1 18a50065408500a5...	+ADD32 t0,d0
   524  44ae 60                 	rts
   525                          
   526                          ; Z set if the longs at X and X+8 are equal
   527                          gf_eq:
   528  44af b500               	lda 0,x
   529  44b1 d508               	cmp 8,x
   530  44b3 d004               	bne @r
   531  44b5 b502               	lda 2,x
   532  44b7 d50a               	cmp 10,x
   533                          @r:
   534  44b9 60                 	rts
   535                          
   536                          ; a line from (D2, D3) to (D4, D5) in color D7 (Bresenham)
   537                          dline:
   538                          	; wholly to one side of the screen: nothing to draw
   539  44ba a20800             	ldx #d2
   540  44bd a0e401             	ldy #D_GW
   541  44c0 205344             	jsr gf_off
   542  44c3 b075               	bcs @r
   543  44c5 a20c00             	ldx #d3
   544  44c8 a0e601             	ldy #D_GH
   545  44cb 205344             	jsr gf_off
   546  44ce b06a               	bcs @r
   547                          	; short enough to step along (every end within +-16384)?
   548  44d0 a20800             	ldx #d2
   549                          @k:
   550  44d3 b500               	lda 0,x
   551  44d5 18                 	clc
   552  44d6 690040             	adc #16384
   553  44d9 a8                 	tay
   554  44da b502               	lda 2,x
   555  44dc 690000             	adc #0
   556  44df d00f               	bne @split
   557  44e1 98                 	tya
   558  44e2 300c               	bmi @split
   559  44e4 e8                 	inx
   560  44e5 e8                 	inx
   561  44e6 e8                 	inx
   562  44e7 e8                 	inx
   563  44e8 e01800             	cpx #d5+4
   564  44eb d0e6               	bne @k
   565  44ed 4c5d45             	jmp dline_raw
   566                          @split:
   567                          	; in two at the middle (worked out without overflowing)
   568  44f0 d416d414           	+PUSH32 d5
   569  44f4 d412d410           	+PUSH32 d4
   570  44f8 a20c00             	ldx #d3
   571  44fb 207744             	jsr gf_mid
   572  44fe a5008514a5028516   	+MOV32 d0,d5			; the middle y
   573  4506 d402d400           	+PUSH32 d0
   574  450a a20800             	ldx #d2
   575  450d 207744             	jsr gf_mid
   576  4510 a5008510a5028512   	+MOV32 d0,d4			; the middle x
   577  4518 d402d400           	+PUSH32 d0
   578  451c 20ba44             	jsr dline			; (x0, y0) to the middle
   579  451f 68850868850a       	+POP32 d2
   580  4525 68850c68850e       	+POP32 d3
   581  452b 688510688512       	+POP32 d4
   582  4531 688514688516       	+POP32 d5
   583  4537 4cba44             	jmp dline			; the middle to (x1, y1)
   584                          @r:
   585  453a 60                 	rts
   586                          
   587                          ; the long at X = its absolute value, the long at X+8 = 1 or -1 (its sign)
   588                          gf_abss:
   589  453b a90100             	lda #1
   590  453e 9508               	sta 8,x
   591  4540 740a               	stz 10,x
   592  4542 b502               	lda 2,x
   593  4544 1016               	bpl @r
   594  4546 a9ffff             	lda #$ffff
   595  4549 9508               	sta 8,x
   596  454b 950a               	sta 10,x
   597  454d 38                 	sec
   598  454e a90000             	lda #0
   599  4551 f500               	sbc 0,x
   600  4553 9500               	sta 0,x
   601  4555 a90000             	lda #0
   602  4558 f502               	sbc 2,x
   603  455a 9502               	sta 2,x
   604                          @r:
   605  455c 60                 	rts
   606                          
   607                          ; a line from (D2, D3) to (D4, D5), every end within +-16384 (Bresenham)
   608                          dline_raw:
   609  455d 38                 	sec
   610  455e a510               	lda d4
   611  4560 e508               	sbc d2
   612  4562 8524               	sta a1
   613  4564 a512               	lda d4+2
   614  4566 e50a               	sbc d2+2
   615  4568 8526               	sta a1+2
   616  456a a22400             	ldx #a1
   617  456d 203b45             	jsr gf_abss			; a1 = dx, a3 = sx
   618  4570 38                 	sec
   619  4571 a514               	lda d5
   620  4573 e50c               	sbc d3
   621  4575 8528               	sta a2
   622  4577 a516               	lda d5+2
   623  4579 e50e               	sbc d3+2
   624  457b 852a               	sta a2+2
   625  457d a22800             	ldx #a2
   626  4580 203b45             	jsr gf_abss			; a4 = sy
   627  4583 38a90000e5288528...	+NEG32 a2			; -dy
   628  4592 a5248518a526851a   	+MOV32 a1,d6
   629  459a 18a51865288518a5...	+ADD32 a2,d6			; err
   630                          @l:
   631  45a7 207943             	jsr pset
   632  45aa a20800             	ldx #d2
   633  45ad 20af44             	jsr gf_eq
   634  45b0 d008               	bne @s
   635  45b2 a20c00             	ldx #d3
   636  45b5 20af44             	jsr gf_eq
   637  45b8 f05e               	beq @r
   638                          @s:
   639  45ba a518               	lda d6
   640  45bc 0a                 	asl
   641  45bd 8500               	sta d0
   642  45bf a51a               	lda d6+2
   643  45c1 2a                 	rol
   644  45c2 8502               	sta d0+2			; e2
   645  45c4 a500c528a502e52a...	+gf_slt d0,a2
   646  45d1 301a               	bmi @n1
   647  45d3 18a51865288518a5...	+ADD32 a2,d6
   648  45e0 18a508652c8508a5...	+ADD32 a3,d2
   649                          @n1:
   650  45ed a524c500a526e502...	+gf_slt a1,d0
   651  45fa 30ab               	bmi @l
   652  45fc 18a51865248518a5...	+ADD32 a1,d6
   653  4609 18a50c6530850ca5...	+ADD32 a4,d3
   654  4616 808f               	bra @l
   655                          @r:
   656  4618 60                 	rts
   657                          
   658                          ; d2-d5 = the first four arguments
   659                          gf_ldargs:
   660  4619 a20000             	ldx #0
   661  461c a0c001             	ldy #D_GARG
   662                          @l:
   663  461f b738               	lda [a6],y
   664  4621 9508               	sta d2,x
   665  4623 c8                 	iny
   666  4624 c8                 	iny
   667  4625 e8                 	inx
   668  4626 e8                 	inx
   669  4627 e01000             	cpx #16
   670  462a d0f3               	bne @l
   671  462c 60                 	rts
   672                          
   673                          ; PLOT(x, y [, color])
   674                          st_plot:
   675  462d a90200             	lda #2
   676  4630 a20300             	ldx #3
   677  4633 204546             	jsr gf_gac
   678  4636 4c7943             	jmp pset
   679                          
   680                          ; LINE(x1, y1, x2, y2 [, color])
   681                          st_gline:
   682  4639 203f46             	jsr gfour
   683  463c 4cba44             	jmp dline
   684                          
   685                          ; the four corners and the color of LINE, RECTANGLE and CIRCLE -> D2-D5, D7
   686                          gfour:
   687  463f a90400             	lda #4
   688  4642 a20500             	ldx #5
   689                          ; A to X arguments, the last one the color: gsetup, D7 = the color, D2-D5 = the arguments
   690                          gf_gac:
   691  4645 48                 	pha
   692  4646 20ce41             	jsr gf_ga
   693  4649 204142             	jsr gsetup
   694  464c 68                 	pla
   695  464d 8500               	sta d0
   696  464f 200443             	jsr gcolor
   697  4652 4c1946             	jmp gf_ldargs
   698                          
   699                          ; put the corners in order: D2 <= D4, D3 <= D5
   700                          gorder:
   701  4655 a20800             	ldx #d2
   702  4658 205e46             	jsr gf_ord
   703  465b a20c00             	ldx #d3
   704                          ; swap the longs at X and X+8 if the one at X+8 is less (signed)
   705                          gf_ord:
   706  465e b508               	lda 8,x
   707  4660 d500               	cmp 0,x
   708  4662 b50a               	lda 10,x
   709  4664 f502               	sbc 2,x
   710  4666 5003               	bvc @v
   711  4668 490080             	eor #$8000
   712                          @v:
   713  466b 3001               	bmi gf_swap
   714  466d 60                 	rts
   715                          ; swap the longs at X and X+8
   716                          gf_swap:
   717  466e b500               	lda 0,x
   718  4670 b408               	ldy 8,x
   719  4672 9508               	sta 8,x
   720  4674 9400               	sty 0,x
   721  4676 b502               	lda 2,x
   722  4678 b40a               	ldy 10,x
   723  467a 950a               	sta 10,x
   724  467c 9402               	sty 2,x
   725  467e 60                 	rts
   726                          
   727                          ; RECTANGLE(x1, y1, x2, y2 [, color])
   728                          st_rect:
   729  467f 203f46             	jsr gfour
   730  4682 205546             	jsr gorder
   731  4685 200e44             	jsr hline			; top
   732  4688 a20c00             	ldx #d3
   733  468b 206e46             	jsr gf_swap
   734  468e 200e44             	jsr hline			; bottom
   735  4691 a20c00             	ldx #d3
   736  4694 206e46             	jsr gf_swap
   737  4697 d416d414           	+PUSH32 d5
   738  469b d412d410           	+PUSH32 d4
   739  469f d40ed40c           	+PUSH32 d3
   740  46a3 d40ad408           	+PUSH32 d2
   741  46a7 a5088510a50a8512   	+MOV32 d2,d4
   742  46af 20ba44             	jsr dline			; left
   743  46b2 68850868850a       	+POP32 d2
   744  46b8 68850c68850e       	+POP32 d3
   745  46be 688510688512       	+POP32 d4
   746  46c4 688514688516       	+POP32 d5
   747  46ca a5108508a512850a   	+MOV32 d4,d2
   748  46d2 4cba44             	jmp dline			; right
   749                          
   750                          ; FILLRECTANGLE(x1, y1, x2, y2 [, color])
   751                          st_fillrect:
   752  46d5 203f46             	jsr gfour
   753                          fillrect_core:
   754  46d8 205546             	jsr gorder
   755  46db a20c00             	ldx #d3				; only the rows on the screen
   756  46de a0e601             	ldy #D_GH
   757  46e1 20ec43             	jsr gf_clip
   758                          @l:
   759  46e4 a514c50ca516e50e...	+gf_slt d5,d3
   760  46f1 300b               	bmi @r
   761  46f3 200e44             	jsr hline
   762  46f6 e60cd002e60e       	+INC32 d3
   763  46fc 80e6               	bra @l
   764                          @r:
   765  46fe 60                 	rts
   766                          
   767                          ; CIRCLE(x1, y1, x2, y2 [, color]): the circle (or ellipse) that fits in the rectangle
   768                          st_circle:
   769  46ff 6418               	stz d6
   770  4701 641a               	stz d6+2
   771  4703 8007               	bra ellipse
   772                          ; FILLCIRCLE(x1, y1, x2, y2 [, color])
   773                          st_fillcircle:
   774  4705 a90100             	lda #1
   775  4708 8518               	sta d6
   776  470a 641a               	stz d6+2
   777                          
   778                          ; Alois Zingl's ellipse in a rectangle. D6 = 1 to fill. The rectangle can be at most 512
   779                          ; pixels wide and high (to keep the arithmetic in 32 bits)
   780                          ellipse:
   781  470c d41ad418           	+PUSH32 d6
   782  4710 203f46             	jsr gfour
   783  4713 68851868851a       	+POP32 d6
   784                          ellipse_core:
   785  4719 205546             	jsr gorder
   786  471c a518               	lda d6
   787  471e 85d8               	sta gf_efill
   788  4720 38                 	sec
   789  4721 a510               	lda d4
   790  4723 e508               	sbc d2
   791  4725 85c0               	sta gf_ea			; a
   792  4727 a512               	lda d4+2
   793  4729 e50a               	sbc d2+2
   794  472b d01f               	bne @big
   795  472d a5c0               	lda gf_ea
   796  472f c90102             	cmp #513
   797  4732 b018               	bcs @big
   798  4734 38                 	sec
   799  4735 a514               	lda d5
   800  4737 e50c               	sbc d3
   801  4739 85c4               	sta gf_eb			; b
   802  473b a516               	lda d5+2
   803  473d e50e               	sbc d3+2
   804  473f d00b               	bne @big
   805  4741 64c2               	stz gf_ea+2
   806  4743 64c6               	stz gf_eb+2
   807  4745 a5c4               	lda gf_eb
   808  4747 c90102             	cmp #513
   809  474a 9003               	bcc @ok
   810                          @big:
   811  474c 4c6c6e             	jmp bigellipse			; more than 512 across: row by row instead
   812                          @ok:
   813  474f 290100             	and #1
   814  4752 8518               	sta d6				; b1 = b & 1
   815  4754 641a               	stz d6+2
   816                          	; dx = 4*(1-a)*b*b
   817  4756 a5c4               	lda gf_eb
   818  4758 8560               	sta rt_x
   819  475a 8564               	sta rt_y
   820  475c 200800             	jsr rt_mulu16			; b*b
   821  475f a56885c8a56a85ca   	+MOV32 rt_r,gf_eb1
   822  4767 a5688560a56a8562   	+MOV32 rt_r,rt_x
   823  476f a5c0               	lda gf_ea
   824  4771 38                 	sec
   825  4772 e90100             	sbc #1
   826  4775 8564               	sta rt_y
   827  4777 a90000             	lda #0
   828  477a e90000             	sbc #0
   829  477d 8566               	sta rt_y+2			; a-1
   830  477f 20f600             	jsr rt_mulu32			; (the low 32 bits)
   831  4782 a56885cca56a85ce   	+MOV32 rt_r,gf_edx
   832  478a 06cc26ce           	+LSL32 gf_edx
   833  478e 06cc26ce           	+LSL32 gf_edx
   834  4792 38a90000e5cc85cc...	+NEG32 gf_edx
   835                          	; dy = 4*(b1+1)*a*a
   836  47a1 a5c0               	lda gf_ea
   837  47a3 8560               	sta rt_x
   838  47a5 8564               	sta rt_y
   839  47a7 200800             	jsr rt_mulu16			; a*a
   840  47aa a56885dca56a85de   	+MOV32 rt_r,gf_eaa
   841  47b2 a56885d0a56a85d2   	+MOV32 rt_r,gf_edy
   842  47ba 06d026d2           	+LSL32 gf_edy
   843  47be 06d026d2           	+LSL32 gf_edy
   844  47c2 a518               	lda d6
   845  47c4 f004               	beq @d1
   846  47c6 06d026d2           	+LSL32 gf_edy
   847                          @d1:
   848                          	; err = dx + dy + b1*a*a
   849  47ca a5cc85d4a5ce85d6   	+MOV32 gf_edx,gf_eerr
   850  47d2 18a5d465d085d4a5...	+ADD32 gf_edy,gf_eerr
   851  47df a518               	lda d6
   852  47e1 f00d               	beq @e1
   853  47e3 18a5d465dc85d4a5...	+ADD32 gf_eaa,gf_eerr
   854                          @e1:
   855                          	; y0 += (b+1)/2, y1 = y0 - b1
   856  47f0 a5c4               	lda gf_eb
   857  47f2 1a                 	inc
   858  47f3 4a                 	lsr
   859  47f4 18                 	clc
   860  47f5 650c               	adc d3
   861  47f7 850c               	sta d3
   862  47f9 a50e               	lda d3+2
   863  47fb 690000             	adc #0
   864  47fe 850e               	sta d3+2
   865  4800 38                 	sec
   866  4801 a50c               	lda d3
   867  4803 e518               	sbc d6
   868  4805 8514               	sta d5
   869  4807 a50e               	lda d3+2
   870  4809 e90000             	sbc #0
   871  480c 8516               	sta d5+2
   872                          	; a = 8*a*a, b1 = 8*b*b
   873  480e a5dc85c0a5de85c2   	+MOV32 gf_eaa,gf_ea
   874  4816 a20300             	ldx #3
   875                          @sh:
   876  4819 06c026c2           	+LSL32 gf_ea
   877  481d 06c826ca           	+LSL32 gf_eb1
   878  4821 ca                 	dex
   879  4822 d0f5               	bne @sh
   880  4824 a20e00             	ldx #14
   881                          @c:
   882  4827 b508               	lda d2,x
   883  4829 95b0               	sta gf_ex0,x
   884  482b ca                 	dex
   885  482c ca                 	dex
   886  482d 10f8               	bpl @c
   887                          @loop:
   888  482f 202f49             	jsr gf_eld			; d2 = x0, d3 = y0, d4 = x1
   889  4832 203b49             	jsr gf_row
   890  4835 a5bc850ca5be850e   	+MOV32 gf_ey1,d3
   891  483d 203b49             	jsr gf_row
   892  4840 a5d4               	lda gf_eerr
   893  4842 0a                 	asl
   894  4843 8500               	sta d0
   895  4845 a5d6               	lda gf_eerr+2
   896  4847 2a                 	rol
   897  4848 8502               	sta d0+2			; e2
   898  484a a5d0c500a5d2e502...	+gf_slt gf_edy,d0
   899  4857 3028               	bmi @nx
   900  4859 e6b4d002e6b6       	+INC32 gf_ey0			; y step
   901  485f a5bcd002c6bec6bc   	+DEC32 gf_ey1
   902  4867 18a5d065c085d0a5...	+ADD32 gf_ea,gf_edy
   903  4874 18a5d465d085d4a5...	+ADD32 gf_edy,gf_eerr
   904                          @nx:
   905  4881 a500c5cca502e5ce...	+gf_slt d0,gf_edx
   906  488e 1019               	bpl @xs
   907  4890 a5d4               	lda gf_eerr
   908  4892 0a                 	asl
   909  4893 8504               	sta d1
   910  4895 a5d6               	lda gf_eerr+2
   911  4897 2a                 	rol
   912  4898 8506               	sta d1+2
   913  489a a5d0c504a5d2e506...	+gf_slt gf_edy,d1
   914  48a7 1028               	bpl @ny
   915                          @xs:
   916  48a9 e6b0d002e6b2       	+INC32 gf_ex0			; x step
   917  48af a5b8d002c6bac6b8   	+DEC32 gf_ex1
   918  48b7 18a5cc65c885cca5...	+ADD32 gf_eb1,gf_edx
   919  48c4 18a5d465cc85d4a5...	+ADD32 gf_edx,gf_eerr
   920                          @ny:
   921  48d1 a5b8c5b0a5bae5b2...	+gf_slt gf_ex1,gf_ex0
   922  48de 3003               	bmi @tip
   923  48e0 4c2f48             	jmp @loop
   924                          	; flat ellipses: finish the tips
   925                          @tip:
   926  48e3 38                 	sec
   927  48e4 a5b4               	lda gf_ey0
   928  48e6 e5bc               	sbc gf_ey1
   929  48e8 8500               	sta d0
   930  48ea a5b6               	lda gf_ey0+2
   931  48ec e5be               	sbc gf_ey1+2
   932  48ee 8502               	sta d0+2
   933  48f0 a500c5c4a502e5c6...	+gf_slt d0,gf_eb
   934  48fd 102f               	bpl @done
   935  48ff 202f49             	jsr gf_eld
   936  4902 a508d002c60ac608   	+DEC32 d2
   937  490a e610d002e612       	+INC32 d4
   938  4910 203b49             	jsr gf_row
   939  4913 e6b4d002e6b6       	+INC32 gf_ey0
   940  4919 a5bc850ca5be850e   	+MOV32 gf_ey1,d3
   941  4921 203b49             	jsr gf_row
   942  4924 a5bcd002c6bec6bc   	+DEC32 gf_ey1
   943  492c 80b5               	bra @tip
   944                          @done:
   945  492e 60                 	rts
   946                          
   947                          ; d2-d5 = the ellipse's x0, y0, x1, y1
   948                          gf_eld:
   949  492f a20e00             	ldx #14
   950                          @l:
   951  4932 b5b0               	lda gf_ex0,x
   952  4934 9508               	sta d2,x
   953  4936 ca                 	dex
   954  4937 ca                 	dex
   955  4938 10f8               	bpl @l
   956  493a 60                 	rts
   957                          
   958                          ; row D3: the points D2 and D4, or everything between them
   959                          gf_row:
   960  493b a5d8               	lda gf_efill
   961  493d f003               	beq @p
   962  493f 4c0e44             	jmp hline
   963                          @p:
   964  4942 207943             	jsr pset
   965  4945 a20800             	ldx #d2
   966  4948 206e46             	jsr gf_swap
   967  494b 207943             	jsr pset
   968  494e a20800             	ldx #d2
   969  4951 4c6e46             	jmp gf_swap
   970                          
   971                          ; ---------------------------------------------------------------- FP unit helpers
   972                          
   973                          ; FARG = A (a positive integer)
   974                          gf_argn:
   975  4954 8504               	sta d1
   976  4956 6406               	stz d1+2
   977  4958 206349             	jsr gf_wri
   978  495b a96000             	lda #XA
   979  495e a24700             	ldx #FP_ILOAD-IO
   980  4961 8021               	bra gf_fa
   981                          ; FPINT = D1, sign extended
   982                          gf_wri:
   983  4963 a504               	lda d1
   984  4965 8fd8fc1b           	sta FPINT
   985  4969 a506               	lda d1+2
   986  496b 8fdafc1b           	sta FPINT+2
   987  496f c90080             	cmp #$8000
   988  4972 a90000             	lda #0
   989  4975 9001               	bcc @p
   990  4977 3a                 	dec
   991                          @p:
   992  4978 8fdcfc1b           	sta FPINT+4
   993  497c 8fdefc1b           	sta FPINT+6
   994  4980 60                 	rts
   995                          
   996                          ; FP command: X = the soft switch (FP_xxx - IO), the command X (gf_fx) or A (gf_fa)
   997                          gf_fx:
   998  4981 a92000             	lda #X
   999                          gf_fa:
  1000  4984 e220               	+A8
  1001  4986 9f00fc1b           	sta IO,x
  1002  498a c220               	+A16
  1003  498c 60                 	rts
  1004                          
  1005                          ; FARG (A = xx) = the float at D_xx(A6)
  1006                          gf_argD:
  1007  498d 20c149             	jsr gf_ptr
  1008  4990 a91000             	lda #FPARG-FPACC
  1009  4993 8006               	bra gf_get
  1010                          ; FACC = the float at D_xx(A6) (A = xx)
  1011                          gf_accD:
  1012  4995 20c149             	jsr gf_ptr
  1013  4998 a90000             	lda #0
  1014                          ; FACC (A = 0) or FARG (A = 16) = the float at (gf_p)
  1015                          gf_get:
  1016  499b 8580               	sta gf_k
  1017  499d a00800             	ldy #8
  1018                          @l:
  1019  49a0 98                 	tya
  1020  49a1 0580               	ora gf_k
  1021  49a3 aa                 	tax
  1022  49a4 b798               	lda [gf_p],y
  1023  49a6 9fe0fc1b           	sta FPACC,x
  1024  49aa 88                 	dey
  1025  49ab 88                 	dey
  1026  49ac 10f2               	bpl @l
  1027  49ae 60                 	rts
  1028                          
  1029                          ; the float at D_xx(A6) (A = xx) = FACC
  1030                          gf_stD:
  1031  49af 20c149             	jsr gf_ptr
  1032  49b2 a00800             	ldy #8
  1033                          @l:
  1034  49b5 bb                 	tyx
  1035  49b6 bfe0fc1b           	lda FPACC,x
  1036  49ba 9798               	sta [gf_p],y
  1037  49bc 88                 	dey
  1038  49bd 88                 	dey
  1039  49be 10f5               	bpl @l
  1040  49c0 60                 	rts
  1041                          
  1042                          ; gf_p = the address of D_xx(A6) (A = xx)
  1043                          gf_ptr:
  1044  49c1 18                 	clc
  1045  49c2 6538               	adc a6
  1046  49c4 8598               	sta gf_p
  1047  49c6 a53a               	lda a6+2
  1048  49c8 690000             	adc #0
  1049  49cb 859a               	sta gf_p+2
  1050  49cd 60                 	rts
  1051                          
  1052                          ; FARG = FACC
  1053                          gf_a2r:
  1054  49ce a20800             	ldx #8
  1055                          @l:
  1056  49d1 bfe0fc1b           	lda FPACC,x
  1057  49d5 9ff0fc1b           	sta FPARG,x
  1058  49d9 ca                 	dex
  1059  49da ca                 	dex
  1060  49db 10f4               	bpl @l
  1061  49dd 60                 	rts
  1062                          
  1063                          ; Z clear if FACC is negative
  1064                          gf_neg:
  1065  49de a25300             	ldx #FP_CLASS-IO
  1066  49e1 208149             	jsr gf_fx
  1067  49e4 afbffc1b           	lda FPCOND
  1068  49e8 290200             	and #2
  1069  49eb 60                 	rts
  1070                          
  1071                          ; ---------------------------------------------------------------- gradients
  1072                          
  1073                          ; DITHER(0 or 1): gradients dithered (1, the start) or in plain bands (0)
  1074                          st_dither:
  1075  49ec 20d541             	jsr gf_arg1
  1076  49ef a502               	lda d0+2
  1077  49f1 d012               	bne @fc
  1078  49f3 a500               	lda d0
  1079  49f5 c90200             	cmp #2
  1080  49f8 b00b               	bcs @fc
  1081  49fa 3a                 	dec				; 0: $ff, no dither
  1082  49fb a08207e2209738c2...	+STDB D_NODITHER
  1083  4a04 60                 	rts
  1084                          @fc:
  1085  4a05 4c6e80             	jmp fcerr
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
  1096  4a08 6418               	stz d6
  1097  4a0a 641a               	stz d6+2
  1098  4a0c 8007               	bra grad
  1099                          st_gradcircle:
  1100  4a0e a90100             	lda #1
  1101  4a11 8518               	sta d6
  1102  4a13 641a               	stz d6+2
  1103                          grad:
  1104  4a15 a518               	lda d6
  1105  4a17 48                 	pha
  1106  4a18 a92800             	lda #'('
  1107  4a1b 209141             	jsr gf_skip
  1108  4a1e 48                 	pha				; parentheses?
  1109  4a1f a90000             	lda #0
  1110  4a22 48                 	pha				; the argument
  1111                          @al:
  1112  4a23 20ab41             	jsr gf_int32
  1113  4a26 a301               	lda 1,s
  1114  4a28 c90400             	cmp #4
  1115  4a2b 900d               	bcc @st				; a coordinate
  1116  4a2d a506               	lda d1+2			; a color: 12 bits, $RGB
  1117  4a2f d076               	bne @fc
  1118  4a31 a504               	lda d1
  1119  4a33 c90010             	cmp #$1000
  1120  4a36 b06f               	bcs @fc
  1121  4a38 a301               	lda 1,s
  1122                          @st:
  1123  4a3a 0a                 	asl
  1124  4a3b 0a                 	asl
  1125  4a3c 69c001             	adc #D_GARG
  1126  4a3f a8                 	tay
  1127  4a40 20c341             	jsr gf_std1
  1128  4a43 a92c00850020850f   	+EXPECT ','
  1129  4a4b 68                 	pla
  1130  4a4c 1a                 	inc
  1131  4a4d 48                 	pha
  1132  4a4e c90600             	cmp #6
  1133  4a51 90d0               	bcc @al
  1134  4a53 68                 	pla
  1135                          	; the angle: 0-360
  1136  4a54 20327f             	jsr evalnum
  1137  4a57 18a5386980008520...	+LEAD D_VA,a0
  1138  4a66 207674             	jsr toflt
  1139  4a69 a98400             	lda #D_VA+4
  1140  4a6c 209549             	jsr gf_accD
  1141  4a6f 20de49             	jsr gf_neg
  1142  4a72 d033               	bne @fc				; negative
  1143  4a74 a96801             	lda #360
  1144  4a77 205449             	jsr gf_argn
  1145  4a7a a24f00             	ldx #FP_CMP-IO
  1146  4a7d 208149             	jsr gf_fx
  1147  4a80 afbffc1b           	lda FPCOND
  1148  4a84 290400             	and #4
  1149  4a87 d01e               	bne @fc				; over 360
  1150  4a89 68                 	pla
  1151  4a8a f008               	beq @np
  1152  4a8c a92900850020850f   	+EXPECT ')'
  1153                          @np:
  1154  4a94 204142             	jsr gsetup			; (not a graphics mode: Illegal function call)
  1155  4a97 68                 	pla
  1156  4a98 8518               	sta d6
  1157  4a9a 641a               	stz d6+2
  1158  4a9c a0ea01b73829ff00   	+LDDB D_GDEEP
  1159  4aa4 d004               	bne @go
  1160  4aa6 60                 	rts				; modes 0-2: nothing to do
  1161                          @fc:
  1162  4aa7 4c6e80             	jmp fcerr
  1163                          @go:
  1164                          	; the direction: the start color at bearing a (0 = up, clockwise) means values grow
  1165                          	; toward the opposite side, along (-sin a, cos a) on the screen (y goes down). In
  1166                          	; fixed point, 4096 = 1
  1167  4aaa a98400             	lda #D_VA+4
  1168  4aad 209549             	jsr gf_accD
  1169  4ab0 a97000             	lda #XA+16			; FARG = pi
  1170  4ab3 a24000             	ldx #FP_INIT-IO
  1171  4ab6 208449             	jsr gf_fa
  1172  4ab9 a24200             	ldx #FP_MUL-IO
  1173  4abc 208149             	jsr gf_fx
  1174  4abf a9b400             	lda #180
  1175  4ac2 205449             	jsr gf_argn
  1176  4ac5 a24300             	ldx #FP_DIV-IO
  1177  4ac8 208149             	jsr gf_fx			; radians
  1178  4acb a9a400             	lda #D_VC+4
  1179  4ace 20af49             	jsr gf_stD
  1180  4ad1 a24a00             	ldx #FP_SIN-IO
  1181  4ad4 208149             	jsr gf_fx
  1182  4ad7 20934c             	jsr @fix
  1183  4ada a90000             	lda #0
  1184  4add 38                 	sec
  1185  4ade e504               	sbc d1
  1186  4ae0 a06807             	ldy #D_GDX
  1187  4ae3 9738               	sta [a6],y
  1188  4ae5 a9a400             	lda #D_VC+4
  1189  4ae8 209549             	jsr gf_accD
  1190  4aeb a24b00             	ldx #FP_COS-IO
  1191  4aee 208149             	jsr gf_fx
  1192  4af1 20934c             	jsr @fix
  1193  4af4 a504               	lda d1
  1194  4af6 a06a07             	ldy #D_GDY
  1195  4af9 9738               	sta [a6],y
  1196                          	; the colors: $RGB, each channel 0-15 made 0-255 (so the blend can be dithered)
  1197  4afb a0d001             	ldy #D_GARG+16
  1198  4afe b738               	lda [a6],y
  1199  4b00 8592               	sta gf_c0			; start
  1200  4b02 a0d401             	ldy #D_GARG+20
  1201  4b05 b738               	lda [a6],y
  1202  4b07 8594               	sta gf_c1			; end
  1203  4b09 a20000             	ldx #0				; red, then green, then blue
  1204                          @cl:
  1205  4b0c a592               	lda gf_c0
  1206  4b0e 20bb4c             	jsr @n17
  1207  4b11 8580               	sta gf_k
  1208  4b13 8a                 	txa
  1209  4b14 18                 	clc
  1210  4b15 697807             	adc #D_GC1
  1211  4b18 a8                 	tay
  1212  4b19 a580               	lda gf_k
  1213  4b1b e220               	+A8
  1214  4b1d 9738               	sta [a6],y
  1215  4b1f c220               	+A16
  1216  4b21 a594               	lda gf_c1
  1217  4b23 20bb4c             	jsr @n17
  1218  4b26 38                 	sec
  1219  4b27 e580               	sbc gf_k
  1220  4b29 48                 	pha
  1221  4b2a 8a                 	txa
  1222  4b2b 0a                 	asl
  1223  4b2c 697c07             	adc #D_GDR
  1224  4b2f a8                 	tay
  1225  4b30 68                 	pla
  1226  4b31 9738               	sta [a6],y
  1227  4b33 a00400             	ldy #4
  1228                          @c4:
  1229  4b36 0692               	asl gf_c0
  1230  4b38 0694               	asl gf_c1
  1231  4b3a 88                 	dey
  1232  4b3b d0f9               	bne @c4
  1233  4b3d e8                 	inx
  1234  4b3e e00300             	cpx #3
  1235  4b41 d0c9               	bne @cl
  1236                          	; the corners, in order
  1237  4b43 201946             	jsr gf_ldargs
  1238  4b46 205546             	jsr gorder
  1239                          	; x and y parts of the value at the corners, 64 bits each: x0*dx x1*dx y0*dy y1*dy
  1240  4b49 a20800             	ldx #d2
  1241  4b4c a06807             	ldy #D_GDX
  1242  4b4f 20084d             	jsr gf_m64
  1243  4b52 a2b000             	ldx #gf_p0
  1244  4b55 20734d             	jsr gf_stq
  1245  4b58 a21000             	ldx #d4
  1246  4b5b a06807             	ldy #D_GDX
  1247  4b5e 20084d             	jsr gf_m64
  1248  4b61 a2b800             	ldx #gf_p1
  1249  4b64 20734d             	jsr gf_stq
  1250  4b67 a20c00             	ldx #d3
  1251  4b6a a06a07             	ldy #D_GDY
  1252  4b6d 20084d             	jsr gf_m64
  1253  4b70 a2c000             	ldx #gf_p2
  1254  4b73 20734d             	jsr gf_stq
  1255  4b76 a21400             	ldx #d5
  1256  4b79 a06a07             	ldy #D_GDY
  1257  4b7c 20084d             	jsr gf_m64
  1258  4b7f a2c800             	ldx #gf_p3
  1259  4b82 20734d             	jsr gf_stq
  1260  4b85 a518               	lda d6
  1261  4b87 d016               	bne @ell
  1262                          	; a rectangle: the smallest and largest of the corners' sums
  1263  4b89 6496               	stz gf_mf
  1264  4b8b 20c84c             	jsr @mm
  1265  4b8e a2d000             	ldx #gf_mn
  1266  4b91 20734d             	jsr gf_stq			; the min
  1267  4b94 a90080             	lda #$8000
  1268  4b97 8596               	sta gf_mf
  1269  4b99 20c84c             	jsr @mm				; the max
  1270  4b9c 829400             	brl @range
  1271                          @ell:
  1272                          	; an ellipse: the middle +- sqrt(A^2 + B^2), A and B half the x and y spans
  1273  4b9f a2b800             	ldx #gf_p1
  1274  4ba2 20624d             	jsr gf_ldq
  1275  4ba5 a2b000             	ldx #gf_p0
  1276  4ba8 209e4d             	jsr gf_subq
  1277  4bab 20cf4d             	jsr gf_asrq			; A
  1278  4bae 20ec4c             	jsr @sq
  1279  4bb1 a9a400             	lda #D_VC+4
  1280  4bb4 20af49             	jsr gf_stD
  1281  4bb7 a2c800             	ldx #gf_p3
  1282  4bba 20624d             	jsr gf_ldq
  1283  4bbd a2c000             	ldx #gf_p2
  1284  4bc0 209e4d             	jsr gf_subq
  1285  4bc3 20cf4d             	jsr gf_asrq			; B
  1286  4bc6 20ec4c             	jsr @sq
  1287  4bc9 a9a400             	lda #D_VC+4
  1288  4bcc 208d49             	jsr gf_argD
  1289  4bcf a24400             	ldx #FP_ADD-IO
  1290  4bd2 208149             	jsr gf_fx
  1291  4bd5 a92100             	lda #X+1			; sqrt
  1292  4bd8 a25200             	ldx #FP_FUNC-IO
  1293  4bdb 208449             	jsr gf_fa
  1294  4bde a92700             	lda #X+7			; rounded
  1295  4be1 a25200             	ldx #FP_FUNC-IO
  1296  4be4 208449             	jsr gf_fa
  1297  4be7 a25400             	ldx #FP_ISAVEC-IO
  1298  4bea 208149             	jsr gf_fx
  1299  4bed a20600             	ldx #6
  1300                          @fq:
  1301  4bf0 bfd8fc1b           	lda FPINT,x
  1302  4bf4 95a8               	sta gf_t,x			; e
  1303  4bf6 ca                 	dex
  1304  4bf7 ca                 	dex
  1305  4bf8 10f6               	bpl @fq
  1306  4bfa a2b000             	ldx #gf_p0			; the middle: the sum of all four, halved
  1307  4bfd 20624d             	jsr gf_ldq
  1308  4c00 a2b800             	ldx #gf_p1
  1309  4c03 20844d             	jsr gf_addq
  1310  4c06 a2c000             	ldx #gf_p2
  1311  4c09 20844d             	jsr gf_addq
  1312  4c0c a2c800             	ldx #gf_p3
  1313  4c0f 20844d             	jsr gf_addq
  1314  4c12 20cf4d             	jsr gf_asrq
  1315  4c15 a2d800             	ldx #gf_mx
  1316  4c18 20734d             	jsr gf_stq
  1317  4c1b a2a800             	ldx #gf_t
  1318  4c1e 209e4d             	jsr gf_subq			; middle - e
  1319  4c21 a2d000             	ldx #gf_mn
  1320  4c24 20734d             	jsr gf_stq
  1321  4c27 a2d800             	ldx #gf_mx
  1322  4c2a 20624d             	jsr gf_ldq
  1323  4c2d a2a800             	ldx #gf_t
  1324  4c30 20844d             	jsr gf_addq			; middle + e
  1325                          @range:
  1326                          	; Q = the max: the range is max - min
  1327  4c33 a2d000             	ldx #gf_mn
  1328  4c36 209e4d             	jsr gf_subq
  1329  4c39 a08c07             	ldy #D_GRANGE
  1330  4c3c a2a000             	ldx #gf_q
  1331  4c3f 20dd4d             	jsr gf_xput
  1332  4c42 a08407             	ldy #D_GMIN
  1333  4c45 a2d000             	ldx #gf_mn
  1334  4c48 20dd4d             	jsr gf_xput
  1335  4c4b 6480               	stz gf_k			; the shift that brings it under 65536
  1336                          @sh:
  1337  4c4d a5a2               	lda gf_q+2
  1338  4c4f 05a4               	ora gf_q+4
  1339  4c51 05a6               	ora gf_q+6
  1340  4c53 f00c               	beq @sd
  1341  4c55 46a6               	lsr gf_q+6
  1342  4c57 66a4               	ror gf_q+4
  1343  4c59 66a2               	ror gf_q+2
  1344  4c5b 66a0               	ror gf_q
  1345  4c5d e680               	inc gf_k
  1346  4c5f 80ec               	bra @sh
  1347                          @sd:
  1348  4c61 a580               	lda gf_k
  1349  4c63 a07407             	ldy #D_GSHIFT
  1350  4c66 9738               	sta [a6],y
  1351  4c68 a5a0               	lda gf_q
  1352  4c6a a07607             	ldy #D_GRNG16
  1353  4c6d 9738               	sta [a6],y
  1354  4c6f a9ff00             	lda #$ff
  1355  4c72 a06607e2209738c2...	+STDB D_GRAD
  1356  4c7b a518               	lda d6
  1357  4c7d d005               	bne @c
  1358  4c7f 20d846             	jsr fillrect_core
  1359  4c82 8003               	bra @done
  1360                          @c:
  1361  4c84 201947             	jsr ellipse_core		; (D6 = 1: filled)
  1362                          @done:
  1363  4c87 a06607e220a90097...	+CLRDB D_GRAD
  1364  4c92 60                 	rts
  1365                          ; FACC * 4096, rounded -> D1
  1366                          @fix:
  1367  4c93 a90010             	lda #4096
  1368  4c96 205449             	jsr gf_argn
  1369  4c99 a24200             	ldx #FP_MUL-IO
  1370  4c9c 208149             	jsr gf_fx
  1371  4c9f a92700             	lda #X+7
  1372  4ca2 a25200             	ldx #FP_FUNC-IO
  1373  4ca5 208449             	jsr gf_fa
  1374  4ca8 a25400             	ldx #FP_ISAVEC-IO
  1375  4cab 208149             	jsr gf_fx
  1376  4cae afd8fc1b           	lda FPINT
  1377  4cb2 8504               	sta d1
  1378  4cb4 afdafc1b           	lda FPINT+2
  1379  4cb8 8506               	sta d1+2
  1380  4cba 60                 	rts
  1381                          ; the channel in bits 8-11 of A, 0-15, made 0-255
  1382                          @n17:
  1383  4cbb eb                 	xba
  1384  4cbc 290f00             	and #15
  1385  4cbf 8584               	sta gf_sg
  1386  4cc1 0a                 	asl
  1387  4cc2 0a                 	asl
  1388  4cc3 0a                 	asl
  1389  4cc4 0a                 	asl
  1390  4cc5 0584               	ora gf_sg
  1391  4cc7 60                 	rts
  1392                          ; Q = the min (gf_mf = 0) or max ($8000) of x0*dx and x1*dx, plus that of y0*dy and y1*dy
  1393                          @mm:
  1394  4cc8 a2b000             	ldx #gf_p0
  1395  4ccb 20624d             	jsr gf_ldq
  1396  4cce a2b800             	ldx #gf_p1
  1397  4cd1 205a4d             	jsr gf_mmq
  1398  4cd4 a2a800             	ldx #gf_t
  1399  4cd7 20734d             	jsr gf_stq
  1400  4cda a2c000             	ldx #gf_p2
  1401  4cdd 20624d             	jsr gf_ldq
  1402  4ce0 a2c800             	ldx #gf_p3
  1403  4ce3 205a4d             	jsr gf_mmq
  1404  4ce6 a2a800             	ldx #gf_t
  1405  4ce9 4c844d             	jmp gf_addq
  1406                          ; Q (a 64 bit integer) squared, as a float in FACC
  1407                          @sq:
  1408  4cec a20600             	ldx #6
  1409                          @sl:
  1410  4cef b5a0               	lda gf_q,x
  1411  4cf1 9fd8fc1b           	sta FPINT,x
  1412  4cf5 ca                 	dex
  1413  4cf6 ca                 	dex
  1414  4cf7 10f6               	bpl @sl
  1415  4cf9 a24700             	ldx #FP_ILOAD-IO
  1416  4cfc 208149             	jsr gf_fx
  1417  4cff 20ce49             	jsr gf_a2r
  1418  4d02 a24200             	ldx #FP_MUL-IO
  1419  4d05 4c8149             	jmp gf_fx
  1420                          
  1421                          ; Q (gf_q, 64 bits) = the long at X (32 bits, signed) * the word at D_yy(A6) (Y = yy,
  1422                          ; signed)
  1423                          gf_m64:
  1424  4d08 6484               	stz gf_sg
  1425  4d0a b500               	lda 0,x
  1426  4d0c 8560               	sta rt_x
  1427  4d0e b502               	lda 2,x
  1428  4d10 8562               	sta rt_x+2
  1429  4d12 1011               	bpl @a
  1430  4d14 38a90000e5608560...	+NEG32 rt_x
  1431  4d23 e684               	inc gf_sg
  1432                          @a:
  1433  4d25 6466               	stz rt_y+2
  1434  4d27 b738               	lda [a6],y
  1435  4d29 1006               	bpl @b
  1436  4d2b 49ffff             	eor #$ffff
  1437  4d2e 1a                 	inc
  1438  4d2f e684               	inc gf_sg
  1439                          @b:
  1440  4d31 8564               	sta rt_y
  1441  4d33 20f600             	jsr rt_mulu32
  1442  4d36 a20600             	ldx #6
  1443                          @c:
  1444  4d39 b568               	lda rt_r,x
  1445  4d3b 95a0               	sta gf_q,x
  1446  4d3d ca                 	dex
  1447  4d3e ca                 	dex
  1448  4d3f 10f8               	bpl @c
  1449  4d41 a584               	lda gf_sg
  1450  4d43 4a                 	lsr
  1451  4d44 9013               	bcc @r
  1452  4d46 a20000             	ldx #0				; Q = -Q
  1453  4d49 38                 	sec
  1454                          @n:
  1455  4d4a a90000             	lda #0
  1456  4d4d f5a0               	sbc gf_q,x
  1457  4d4f 95a0               	sta gf_q,x
  1458  4d51 e8                 	inx
  1459  4d52 e8                 	inx
  1460  4d53 8a                 	txa
  1461  4d54 290800             	and #8
  1462  4d57 f0f1               	beq @n
  1463                          @r:
  1464  4d59 60                 	rts
  1465                          
  1466                          ; Q = the smaller (gf_mf = 0) or the larger (gf_mf = $8000) of Q and the 64 bits at X
  1467                          ; (signed)
  1468                          gf_mmq:
  1469  4d5a 20b84d             	jsr gf_cmpq
  1470  4d5d 4596               	eor gf_mf
  1471  4d5f 1001               	bpl gf_ldq
  1472  4d61 60                 	rts
  1473                          ; Q = the 64 bits at X (direct page)
  1474                          gf_ldq:
  1475  4d62 b500               	lda 0,x
  1476  4d64 85a0               	sta gf_q
  1477  4d66 b502               	lda 2,x
  1478  4d68 85a2               	sta gf_q+2
  1479  4d6a b504               	lda 4,x
  1480  4d6c 85a4               	sta gf_q+4
  1481  4d6e b506               	lda 6,x
  1482  4d70 85a6               	sta gf_q+6
  1483  4d72 60                 	rts
  1484                          ; the 64 bits at X = Q
  1485                          gf_stq:
  1486  4d73 a5a0               	lda gf_q
  1487  4d75 9500               	sta 0,x
  1488  4d77 a5a2               	lda gf_q+2
  1489  4d79 9502               	sta 2,x
  1490  4d7b a5a4               	lda gf_q+4
  1491  4d7d 9504               	sta 4,x
  1492  4d7f a5a6               	lda gf_q+6
  1493  4d81 9506               	sta 6,x
  1494  4d83 60                 	rts
  1495                          ; Q = Q + the 64 bits at X
  1496                          gf_addq:
  1497  4d84 18                 	clc
  1498  4d85 a5a0               	lda gf_q
  1499  4d87 7500               	adc 0,x
  1500  4d89 85a0               	sta gf_q
  1501  4d8b a5a2               	lda gf_q+2
  1502  4d8d 7502               	adc 2,x
  1503  4d8f 85a2               	sta gf_q+2
  1504  4d91 a5a4               	lda gf_q+4
  1505  4d93 7504               	adc 4,x
  1506  4d95 85a4               	sta gf_q+4
  1507  4d97 a5a6               	lda gf_q+6
  1508  4d99 7506               	adc 6,x
  1509  4d9b 85a6               	sta gf_q+6
  1510  4d9d 60                 	rts
  1511                          ; Q = Q - the 64 bits at X
  1512                          gf_subq:
  1513  4d9e 38                 	sec
  1514  4d9f a5a0               	lda gf_q
  1515  4da1 f500               	sbc 0,x
  1516  4da3 85a0               	sta gf_q
  1517  4da5 a5a2               	lda gf_q+2
  1518  4da7 f502               	sbc 2,x
  1519  4da9 85a2               	sta gf_q+2
  1520  4dab a5a4               	lda gf_q+4
  1521  4dad f504               	sbc 4,x
  1522  4daf 85a4               	sta gf_q+4
  1523  4db1 a5a6               	lda gf_q+6
  1524  4db3 f506               	sbc 6,x
  1525  4db5 85a6               	sta gf_q+6
  1526  4db7 60                 	rts
  1527                          ; N set (and bit 15 of A) if Q < the 64 bits at X (signed)
  1528                          gf_cmpq:
  1529  4db8 38                 	sec
  1530  4db9 a5a0               	lda gf_q
  1531  4dbb f500               	sbc 0,x
  1532  4dbd a5a2               	lda gf_q+2
  1533  4dbf f502               	sbc 2,x
  1534  4dc1 a5a4               	lda gf_q+4
  1535  4dc3 f504               	sbc 4,x
  1536  4dc5 a5a6               	lda gf_q+6
  1537  4dc7 f506               	sbc 6,x
  1538  4dc9 5003               	bvc @v
  1539  4dcb 490080             	eor #$8000
  1540                          @v:
  1541  4dce 60                 	rts
  1542                          ; Q = Q / 2 (signed)
  1543                          gf_asrq:
  1544  4dcf a5a6               	lda gf_q+6
  1545  4dd1 c90080             	cmp #$8000
  1546  4dd4 66a6               	ror gf_q+6
  1547  4dd6 66a4               	ror gf_q+4
  1548  4dd8 66a2               	ror gf_q+2
  1549  4dda 66a0               	ror gf_q
  1550  4ddc 60                 	rts
  1551                          ; the 64 bits at D_yy(A6) (Y = yy) = the 64 bits at X (direct page)
  1552                          gf_xput:
  1553  4ddd a90400             	lda #4
  1554  4de0 8584               	sta gf_sg
  1555                          @l:
  1556  4de2 b500               	lda 0,x
  1557  4de4 9738               	sta [a6],y
  1558  4de6 e8                 	inx
  1559  4de7 e8                 	inx
  1560  4de8 c8                 	iny
  1561  4de9 c8                 	iny
  1562  4dea c684               	dec gf_sg
  1563  4dec d0f4               	bne @l
  1564  4dee 60                 	rts
  1565                          ; the 64 bits at X (direct page) = the 64 bits at D_yy(A6) (Y = yy)
  1566                          gf_xget:
  1567  4def a90400             	lda #4
  1568  4df2 8584               	sta gf_sg
  1569                          @l:
  1570  4df4 b738               	lda [a6],y
  1571  4df6 9500               	sta 0,x
  1572  4df8 e8                 	inx
  1573  4df9 e8                 	inx
  1574  4dfa c8                 	iny
  1575  4dfb c8                 	iny
  1576  4dfc c684               	dec gf_sg
  1577  4dfe d0f4               	bne @l
  1578  4e00 60                 	rts
  1579                          
  1580                          ; the gradient's color at (D2, D3) -> D0 (a 4096 color pixel, not swapped: see the top).
  1581                          ; keeps everything else
  1582                          gradpix:
  1583  4e01 a508               	lda d2
  1584  4e03 8560               	sta rt_x
  1585  4e05 a06807             	ldy #D_GDX
  1586  4e08 b738               	lda [a6],y
  1587  4e0a 8564               	sta rt_y
  1588  4e0c 203100             	jsr rt_muls16
  1589  4e0f a56885a0a56a85a2   	+MOV32 rt_r,gf_q
  1590  4e17 a50c               	lda d3
  1591  4e19 8560               	sta rt_x
  1592  4e1b a06a07             	ldy #D_GDY
  1593  4e1e b738               	lda [a6],y
  1594  4e20 8564               	sta rt_y
  1595  4e22 203100             	jsr rt_muls16
  1596  4e25 18a5a0656885a0a5...	+ADD32 rt_r,gf_q		; the value here (64 bits)
  1597  4e32 a5a2               	lda gf_q+2
  1598  4e34 c90080             	cmp #$8000
  1599  4e37 a90000             	lda #0
  1600  4e3a 9001               	bcc @x
  1601  4e3c 3a                 	dec
  1602                          @x:
  1603  4e3d 85a4               	sta gf_q+4
  1604  4e3f 85a6               	sta gf_q+6
  1605  4e41 a20000             	ldx #0				; how far along from the start
  1606  4e44 a08407             	ldy #D_GMIN
  1607  4e47 38                 	sec
  1608                          @s:
  1609  4e48 b5a0               	lda gf_q,x
  1610  4e4a f738               	sbc [a6],y
  1611  4e4c 95a0               	sta gf_q,x
  1612  4e4e c8                 	iny
  1613  4e4f c8                 	iny
  1614  4e50 e8                 	inx
  1615  4e51 e8                 	inx
  1616  4e52 8a                 	txa
  1617  4e53 290800             	and #8
  1618  4e56 f0f0               	beq @s
  1619  4e58 a5a6               	lda gf_q+6
  1620  4e5a 1008               	bpl @p
  1621  4e5c 64a0               	stz gf_q
  1622  4e5e 64a2               	stz gf_q+2
  1623  4e60 64a4               	stz gf_q+4
  1624  4e62 64a6               	stz gf_q+6
  1625                          @p:
  1626  4e64 a20000             	ldx #0				; no further than the end
  1627  4e67 a08c07             	ldy #D_GRANGE
  1628  4e6a 38                 	sec
  1629                          @c:
  1630  4e6b b738               	lda [a6],y
  1631  4e6d f5a0               	sbc gf_q,x
  1632  4e6f c8                 	iny
  1633  4e70 c8                 	iny
  1634  4e71 e8                 	inx
  1635  4e72 e8                 	inx
  1636  4e73 8a                 	txa
  1637  4e74 290800             	and #8
  1638  4e77 f0f2               	beq @c
  1639  4e79 b009               	bcs @q
  1640  4e7b a08c07             	ldy #D_GRANGE
  1641  4e7e a2a000             	ldx #gf_q
  1642  4e81 20ef4d             	jsr gf_xget
  1643                          @q:
  1644  4e84 6486               	stz gf_f			; the fraction, 0-256
  1645  4e86 a07607             	ldy #D_GRNG16
  1646  4e89 b738               	lda [a6],y
  1647  4e8b f033               	beq @f
  1648  4e8d 8564               	sta rt_y
  1649  4e8f a07407             	ldy #D_GSHIFT			; shift right: then it's under 65536
  1650  4e92 b738               	lda [a6],y
  1651  4e94 aa                 	tax
  1652                          @sl:
  1653  4e95 ca                 	dex
  1654  4e96 300a               	bmi @sd
  1655  4e98 46a6               	lsr gf_q+6
  1656  4e9a 66a4               	ror gf_q+4
  1657  4e9c 66a2               	ror gf_q+2
  1658  4e9e 66a0               	ror gf_q
  1659  4ea0 80f3               	bra @sl
  1660                          @sd:
  1661  4ea2 a5a0               	lda gf_q			; (that, 16 bits) << 8 / the range
  1662  4ea4 eb                 	xba
  1663  4ea5 aa                 	tax
  1664  4ea6 2900ff             	and #$ff00
  1665  4ea9 8560               	sta rt_x
  1666  4eab 8a                 	txa
  1667  4eac 29ff00             	and #$00ff
  1668  4eaf 8562               	sta rt_x+2
  1669  4eb1 206300             	jsr rt_divu16
  1670  4eb4 a568               	lda rt_r
  1671  4eb6 c90101             	cmp #257
  1672  4eb9 9003               	bcc @fs
  1673  4ebb a90001             	lda #256
  1674                          @fs:
  1675  4ebe 8586               	sta gf_f
  1676                          @f:
  1677                          	; the dither for this pixel
  1678  4ec0 a50c               	lda d3
  1679  4ec2 290300             	and #3
  1680  4ec5 0a                 	asl
  1681  4ec6 0a                 	asl
  1682  4ec7 8580               	sta gf_k
  1683  4ec9 a508               	lda d2
  1684  4ecb 290300             	and #3
  1685  4ece 0580               	ora gf_k
  1686  4ed0 aa                 	tax
  1687  4ed1 a90800             	lda #8				; no dither: round to the nearest level
  1688  4ed4 8588               	sta gf_dt
  1689  4ed6 a08207b73829ff00   	+LDDB D_NODITHER
  1690  4ede d008               	bne @nd
  1691  4ee0 bd374f             	lda gf_bayer,x
  1692  4ee3 29ff00             	and #$00ff
  1693  4ee6 8588               	sta gf_dt
  1694                          @nd:
  1695                          	; each channel: start + (end - start) * f / 256, then 8 bits -> 4
  1696  4ee8 6400               	stz d0				; the pixel
  1697  4eea 6402               	stz d0+2
  1698  4eec a20000             	ldx #0
  1699                          @ch:
  1700  4eef da                 	phx
  1701  4ef0 8a                 	txa
  1702  4ef1 0a                 	asl
  1703  4ef2 697c07             	adc #D_GDR
  1704  4ef5 a8                 	tay
  1705  4ef6 b738               	lda [a6],y
  1706  4ef8 8560               	sta rt_x
  1707  4efa a586               	lda gf_f
  1708  4efc 8564               	sta rt_y
  1709  4efe 203100             	jsr rt_muls16
  1710  4f01 a569               	lda rt_r+1			; (asr 8, the low word)
  1711  4f03 8580               	sta gf_k
  1712  4f05 a301               	lda 1,s
  1713  4f07 18                 	clc
  1714  4f08 697807             	adc #D_GC1
  1715  4f0b a8                 	tay
  1716  4f0c b738               	lda [a6],y
  1717  4f0e 29ff00             	and #$00ff
  1718  4f11 18                 	clc
  1719  4f12 6580               	adc gf_k
  1720  4f14 18                 	clc
  1721  4f15 6588               	adc gf_dt			; dither
  1722  4f17 4a                 	lsr
  1723  4f18 4a                 	lsr
  1724  4f19 4a                 	lsr
  1725  4f1a 4a                 	lsr
  1726  4f1b c91000             	cmp #16
  1727  4f1e 9003               	bcc @cc
  1728  4f20 a90f00             	lda #15
  1729                          @cc:
  1730  4f23 8580               	sta gf_k
  1731  4f25 a500               	lda d0
  1732  4f27 0a                 	asl
  1733  4f28 0a                 	asl
  1734  4f29 0a                 	asl
  1735  4f2a 0a                 	asl
  1736  4f2b 0580               	ora gf_k
  1737  4f2d 8500               	sta d0
  1738  4f2f fa                 	plx
  1739  4f30 e8                 	inx
  1740  4f31 e00300             	cpx #3
  1741  4f34 d0b9               	bne @ch
  1742  4f36 60                 	rts
  1743                          gf_bayer:
  1744  4f37 0008020a0c040e06...	!byte 0,8,2,10, 12,4,14,6, 3,11,1,9, 15,7,13,5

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
    37  4f47 a02800b7388520c8...	+LDD32 D_CURLIN,a0
    38  4f54 a00200             	ldy #LNUM
    39  4f57 b720               	lda [a0],y
    40  4f59 c8                 	iny
    41  4f5a c8                 	iny
    42  4f5b 3720               	and [a0],y
    43  4f5d 1a                 	inc				; DIRECT ($ffffffff)?
    44  4f5e d006               	bne +
    45  4f60 a918004c4f1c       	+ERROR E_ID
    46  4f66 205556             +	jsr df_peek
    47  4f69 a2cc00             	ldx #TK_FN
    48  4f6c c9cc00             	cmp #TK_FN
    49  4f6f f00e               	beq @ok
    50  4f71 a2c000             	ldx #TK_PROC
    51  4f74 c9c000             	cmp #TK_PROC
    52  4f77 f006               	beq @ok
    53                          @sn:
    54  4f79 a900004c4f1c       	+ERROR E_SN
    55                          @ok:
    56  4f7f 8618               	stx d6
    57  4f81 641a               	stz d6+2
    58  4f83 e634d002e636       	+INC32 a5
    59  4f89 d418               	pei (d6)
    60  4f8b 20af34             	jsr getname
    61  4f8e 68                 	pla
    62  4f8f 8518               	sta d6
    63  4f91 641a               	stz d6+2
    64  4f93 c9c000             	cmp #TK_PROC
    65  4f96 d007               	bne @k
    66  4f98 a90500             	lda #K_PROC
    67  4f9b 851c               	sta d7
    68  4f9d 641e               	stz d7+2
    69                          @k:
    70  4f9f a51c               	lda d7
    71  4fa1 094000             	ora #$40
    72  4fa4 851c               	sta d7
    73  4fa6 d418               	pei (d6)
    74  4fa8 208c35             	jsr findvar
    75  4fab a5200522           	+TST32 a0
    76  4faf f005               	beq @new
    77  4fb1 203a36             	jsr vardata
    78  4fb4 800d               	bra @set
    79                          @new:
    80  4fb6 a908008518a90000...	+LDI32 8,d6
    81  4fc0 207736             	jsr newvar
    82                          @set:
    83  4fc3 68                 	pla
    84  4fc4 8518               	sta d6
    85  4fc6 641a               	stz d6+2
    86  4fc8 a534               	lda a5				; the parameters, then = expression or the body
    87  4fca 8724               	sta [a1]
    88  4fcc a00200             	ldy #2
    89  4fcf a536               	lda a5+2
    90  4fd1 9724               	sta [a1],y
    91  4fd3 a02800             	ldy #D_CURLIN
    92  4fd6 b738               	lda [a6],y
    93  4fd8 aa                 	tax
    94  4fd9 c8                 	iny
    95  4fda c8                 	iny
    96  4fdb b738               	lda [a6],y
    97  4fdd a00600             	ldy #6
    98  4fe0 9724               	sta [a1],y
    99  4fe2 88                 	dey
   100  4fe3 88                 	dey
   101  4fe4 8a                 	txa
   102  4fe5 9724               	sta [a1],y
   103                          	; past the parameters
   104  4fe7 205556             	jsr df_peek
   105  4fea c92800             	cmp #'('
   106  4fed d014               	bne @np
   107                          @pp:
   108  4fef a73429ff00         	+GETC a5
   109  4ff4 aa                 	tax
   110  4ff5 e634d002e636       	+INC32 a5
   111  4ffb 8a                 	txa
   112  4ffc f028               	beq @sn1
   113  4ffe c92900             	cmp #')'
   114  5001 d0ec               	bne @pp
   115                          @np:
   116  5003 205556             	jsr df_peek
   117  5006 c93d00             	cmp #'='
   118  5009 d021               	bne @multi
   119  500b a518               	lda d6
   120  500d c9c000             	cmp #TK_PROC
   121  5010 f014               	beq @sn1
   122  5012 a5348520a5368522   	+MOV32 a5,a0			; one line: nothing to run here
   123  501a 20e50f             	jsr skipstmt
   124  501d a5208534a5228536   	+MOV32 a0,a5
   125  5025 60                 	rts
   126                          @sn1:
   127  5026 a900004c4f1c       	+ERROR E_SN
   128                          @multi:
   129                          	; running into a multi-line definition: go past its END FN / END PROC
   130  502c a5348520a5368522   	+MOV32 a5,a0
   131  5034 a02800b7388524c8...	+LDD32 D_CURLIN,a1
   132  5041 64146416           	+CLR32 d5			; block IF depth
   133  5045 20e50f             	jsr skipstmt
   134                          @l:
   135  5048 203710             	jsr nextstmt
   136  504b a500               	lda d0
   137  504d 3077               	bmi @df
   138  504f 205e56             	jsr df_pk0
   139  5052 c98a00             	cmp #TK_IF
   140  5055 f04a               	beq @if
   141  5057 c9a300             	cmp #TK_ENDIF
   142  505a f057               	beq @endif
   143  505c c98000             	cmp #TK_END
   144  505f d060               	bne @n
   145  5061 a5140516           	+TST32 d5
   146  5065 d05a               	bne @n
   147  5067 a00100             	ldy #1
   148                          @e:
   149  506a b720               	lda [a0],y
   150  506c 29ff00             	and #$00ff
   151  506f c8                 	iny
   152  5070 c92000             	cmp #' '
   153  5073 f0f5               	beq @e
   154  5075 c518               	cmp d6
   155  5077 d048               	bne @n
   156  5079 98                 	tya				; found: carry on after it
   157  507a 18                 	clc
   158  507b 6520               	adc a0
   159  507d 8534               	sta a5
   160  507f a522               	lda a0+2
   161  5081 690000             	adc #0
   162  5084 8536               	sta a5+2
   163  5086 a02800a5249738c8...	+STD32 a1,D_CURLIN
   164  5093 a05800e220a90097...	+CLRDB D_SLIF
   165  509e 4cc31a             	jmp after_stmt
   166                          @if:
   167  50a1 201928             	jsr isblockif
   168  50a4 a500               	lda d0
   169  50a6 d006               	bne @ie
   170  50a8 e614d002e616       	+INC32 d5
   171                          @ie:
   172  50ae 202710             	jsr skipeol
   173  50b1 8095               	bra @l
   174                          @endif:
   175  50b3 a5140516           	+TST32 d5
   176  50b7 f008               	beq @n
   177  50b9 a514d002c616c614   	+DEC32 d5
   178                          @n:
   179  50c1 20e50f             	jsr skipstmt
   180  50c4 8082               	bra @l
   181                          @df:
   182  50c6 a91b004c4f1c       	+ERROR E_DF
   183                          
   184                          ; the definition of FN/PROC D_NAME of kind D7 ($40 set) -> A1 = its data (pointer to the
   185                          ; parameters, line). If it hasn't been DEFined yet, it's looked for in the program
   186                          udef:
   187  50cc 208c35             	jsr findvar
   188  50cf a5200522           	+TST32 a0
   189  50d3 f003               	beq +
   190  50d5 4c3a36             	jmp vardata
   191  50d8 d41ad418           +	+PUSH32 d6
   192  50dc d41ed41c           	+PUSH32 d7
   193  50e0 a9cc00             	lda #TK_FN
   194  50e3 a61c               	ldx d7
   195  50e5 e04500             	cpx #$40+K_PROC
   196  50e8 d003               	bne +
   197  50ea a9c000             	lda #TK_PROC
   198  50ed 8518               +	sta d6
   199  50ef 641a               	stz d6+2
   200  50f1 18a5386900408524...	+LEAD D_SIZE,a1
   201                          @l:
   202  5100 a724               	lda [a1]
   203  5102 d012               	bne +
   204  5104 68851c68851e       	+POP32 d7
   205  510a 68851868851a       	+POP32 d6
   206  5110 a915004c4f1c       	+ERROR E_UF
   207  5116 18                 +	clc
   208  5117 a524               	lda a1
   209  5119 690600             	adc #LH
   210  511c 8520               	sta a0
   211  511e a526               	lda a1+2
   212  5120 690000             	adc #0
   213  5123 8522               	sta a0+2
   214  5125 205e56             	jsr df_pk0
   215  5128 c9b800             	cmp #TK_DEF
   216  512b d018               	bne @nx
   217  512d e620d002e622       	+INC32 a0
   218  5133 205e56             	jsr df_pk0
   219  5136 c518               	cmp d6
   220  5138 d00b               	bne @nx
   221  513a e620d002e622       	+INC32 a0
   222  5140 205e56             	jsr df_pk0
   223  5143 800e               	bra @nm
   224                          @nx:
   225  5145 a724               	lda [a1]
   226  5147 18                 	clc
   227  5148 6524               	adc a1
   228  514a 8524               	sta a1
   229  514c 9002               	bcc +
   230  514e e626               	inc a1+2
   231  5150 4c0051             +	jmp @l
   232                          @nm:
   233                          	; the same name? (a3 = a0 - D_NAME, so [a3],y and [a6],y go side by side)
   234  5153 38                 	sec
   235  5154 a520               	lda a0
   236  5156 e96000             	sbc #D_NAME
   237  5159 852c               	sta a3
   238  515b a522               	lda a0+2
   239  515d e90000             	sbc #0
   240  5160 852e               	sta a3+2
   241  5162 a05e00b738         	+LDD D_NAMELEN
   242  5167 18                 	clc
   243  5168 696000             	adc #D_NAME
   244  516b 858e               	sta df_t
   245  516d a06000             	ldy #D_NAME
   246                          @c:
   247  5170 b72c               	lda [a3],y
   248  5172 5738               	eor [a6],y
   249  5174 29ff00             	and #$00ff
   250  5177 d0cc               	bne @nx
   251  5179 c8                 	iny
   252  517a c48e               	cpy df_t
   253  517c d0f2               	bne @c
   254  517e 98                 	tya
   255  517f 18                 	clc
   256  5180 652c               	adc a3
   257  5182 8520               	sta a0
   258  5184 a52e               	lda a3+2
   259  5186 690000             	adc #0
   260  5189 8522               	sta a0+2
   261  518b a72029ff00         	+GETC a0			; the name has to end here
   262  5190 8500               	sta d0
   263  5192 20a00f             	jsr isalpha
   264  5195 90ae               	bcc @nx
   265  5197 a72029ff00         	+GETC a0
   266  519c 8500               	sta d0
   267  519e 20ba0f             	jsr isdigit
   268  51a1 90a2               	bcc @nx
   269                          	; and have the same type
   270  51a3 a72029ff00         	+GETC a0
   271  51a8 a20400             	ldx #K_STR
   272  51ab c92400             	cmp #'$'
   273  51ae f015               	beq @s3
   274  51b0 a20100             	ldx #K_INT
   275  51b3 c92500             	cmp #'%'
   276  51b6 f00d               	beq @s3
   277  51b8 a20200             	ldx #K_LONG
   278  51bb c92600             	cmp #'&'
   279  51be f005               	beq @s3
   280  51c0 a20300             	ldx #K_FLT
   281  51c3 8006               	bra @s4
   282                          @s3:
   283  51c5 e620d002e622       	+INC32 a0			; past the suffix
   284                          @s4:
   285  51cb a518               	lda d6
   286  51cd c9c000             	cmp #TK_PROC
   287  51d0 d008               	bne @s5
   288  51d2 e00300             	cpx #K_FLT			; a PROC name has no suffix
   289  51d5 d00b               	bne @nx2
   290  51d7 a20500             	ldx #K_PROC
   291                          @s5:
   292  51da 8a                 	txa
   293  51db 094000             	ora #$40
   294  51de c51c               	cmp d7
   295  51e0 f003               	beq +
   296                          @nx2:
   297  51e2 4c4551             	jmp @nx
   298                          +	; found: remember it
   299  51e5 d422d420           	+PUSH32 a0
   300  51e9 d426d424           	+PUSH32 a1
   301  51ed a908008518a90000...	+LDI32 8,d6
   302  51f7 207736             	jsr newvar
   303  51fa 68852868852a       	+POP32 a2
   304  5200 688520688522       	+POP32 a0
   305  5206 a520               	lda a0
   306  5208 8724               	sta [a1]
   307  520a a00200             	ldy #2
   308  520d a522               	lda a0+2
   309  520f 9724               	sta [a1],y
   310  5211 c8                 	iny
   311  5212 c8                 	iny
   312  5213 a528               	lda a2
   313  5215 9724               	sta [a1],y
   314  5217 c8                 	iny
   315  5218 c8                 	iny
   316  5219 a52a               	lda a2+2
   317  521b 9724               	sta [a1],y
   318  521d 68851c68851e       	+POP32 d7
   319  5223 68851868851a       	+POP32 d6
   320  5229 60                 	rts
   321                          
   322                          ; FNname[(arg, ...)]: a user function
   323                          fn_user:
   324  522a 20af34             	jsr getname
   325  522d a51c               	lda d7
   326  522f 094000             	ora #$40
   327  5232 851c               	sta d7
   328  5234 a90100             	lda #1
   329  5237 801a               	bra df_uc
   330                          
   331                          ; PROCname[(arg, ...)]: run a procedure
   332                          st_proc:
   333  5239 20af34             	jsr getname
   334  523c a51c               	lda d7
   335  523e c90300             	cmp #K_FLT			; no suffix
   336  5241 f006               	beq +
   337  5243 a900004c4f1c       	+ERROR E_SN
   338  5249 a94500             +	lda #$40+K_PROC
   339  524c 851c               	sta d7
   340  524e 641e               	stz d7+2
   341  5250 a90200             	lda #2
   342                          df_uc:
   343  5253 8514               	sta d5
   344  5255 6416               	stz d5+2
   345                          	; fall into ucall
   346                          
   347                          ; call FN/PROC D_NAME (kind D7, $40 set; D5 = 1 FN, 2 PROC), A5 at its arguments
   348                          ucall:
   349  5257 d414               	pei (d5)
   350  5259 20cc50             	jsr udef			; -> A1
   351  525c 68                 	pla
   352  525d 8514               	sta d5
   353  525f 3b                 	tsc				; the frame
   354  5260 38                 	sec
   355  5261 e98802             	sbc #FN_XSIZE
   356  5264 1b                 	tcs
   357  5265 208c55             	jsr df_setfp
   358  5268 a0d001             	ldy #FN_TYPE
   359  526b a514               	lda d5
   360  526d 9780               	sta [df_fp],y
   361  526f a00400             	ldy #FN_CNT
   362  5272 a90000             	lda #0
   363  5275 9780               	sta [df_fp],y
   364  5277 a51c               	lda d7
   365  5279 293f00             	and #$3f
   366  527c a00600             	ldy #FN_KIND
   367  527f 9780               	sta [df_fp],y
   368  5281 a23400             	ldx #a5
   369  5284 a00800             	ldy #FN_CALLER
   370  5287 20b655             	jsr df_putl
   371  528a a00400             	ldy #4
   372  528d b724               	lda [a1],y
   373  528f 8540               	sta t0
   374  5291 c8                 	iny
   375  5292 c8                 	iny
   376  5293 b724               	lda [a1],y
   377  5295 8542               	sta t0+2
   378  5297 a24000             	ldx #t0
   379  529a a0d401             	ldy #FN_LINE
   380  529d 20b655             	jsr df_putl
   381  52a0 a724               	lda [a1]			; the definition
   382  52a2 8534               	sta a5
   383  52a4 a00200             	ldy #2
   384  52a7 b724               	lda [a1],y
   385  52a9 8536               	sta a5+2
   386                          	; the parameter names
   387  52ab 205556             	jsr df_peek
   388  52ae c92800             	cmp #'('
   389  52b1 d064               	bne @np
   390  52b3 e634d002e636       	+INC32 a5
   391                          @pl:
   392  52b9 209a55             	jsr df_cnt
   393  52bc c90800             	cmp #FN_MAX
   394  52bf b078               	bcs @sn
   395  52c1 20af34             	jsr getname
   396  52c4 208c55             	jsr df_setfp
   397  52c7 209a55             	jsr df_cnt
   398  52ca 20a055             	jsr df_ent			; A0 = the entry
   399  52cd a05e00b738         	+LDD D_NAMELEN
   400  52d2 eb                 	xba				; kind.b, namelen.b
   401  52d3 051c               	ora d7
   402  52d5 a00400             	ldy #4
   403  52d8 9720               	sta [a0],y
   404  52da a05e00b738         	+LDD D_NAMELEN			; the name (padded to even: the pad is before the data)
   405  52df 18                 	clc
   406  52e0 696000             	adc #D_NAME
   407  52e3 858e               	sta df_t
   408  52e5 18                 	clc
   409  52e6 a520               	lda a0
   410  52e8 69a6ff             	adc #6-D_NAME
   411  52eb 852c               	sta a3
   412  52ed 642e               	stz a3+2
   413  52ef a06000             	ldy #D_NAME
   414  52f2 b738               -	lda [a6],y
   415  52f4 972c               	sta [a3],y
   416  52f6 c8                 	iny
   417  52f7 c8                 	iny
   418  52f8 c48e               	cpy df_t
   419  52fa 90f6               	bcc -
   420  52fc 209a55             	jsr df_cnt
   421  52ff 1a                 	inc
   422  5300 9780               	sta [df_fp],y
   423  5302 205556             	jsr df_peek
   424  5305 aa                 	tax
   425  5306 e634d002e636       	+INC32 a5
   426  530c 8a                 	txa
   427  530d c92c00             	cmp #','
   428  5310 f0a7               	beq @pl
   429  5312 c92900             	cmp #')'
   430  5315 d022               	bne @sn
   431                          @np:
   432  5317 a0d201             	ldy #FN_MULTI
   433  531a a90000             	lda #0
   434  531d 9780               	sta [df_fp],y
   435  531f 205556             	jsr df_peek
   436  5322 c93d00             	cmp #'='
   437  5325 d01e               	bne @mul
   438  5327 a0d001             	ldy #FN_TYPE
   439  532a b780               	lda [df_fp],y
   440  532c c90200             	cmp #2
   441  532f f008               	beq @sn
   442  5331 e634d002e636       	+INC32 a5
   443  5337 8014               	bra @ex
   444                          @sn:
   445  5339 a900004c4f1c       	+ERROR E_SN
   446                          @tm:
   447  533f a903004c4f1c       	+ERROR E_TM
   448                          @mul:
   449  5345 a90100             	lda #1				; the body starts after the DEF statement
   450  5348 a0d201             	ldy #FN_MULTI
   451  534b 9780               	sta [df_fp],y
   452                          @ex:
   453  534d a23400             	ldx #a5
   454  5350 a00c00             	ldy #FN_EXPR
   455  5353 20b655             	jsr df_putl
   456                          	; the arguments, worked out where the function is used
   457  5356 a23400             	ldx #a5
   458  5359 a00800             	ldy #FN_CALLER
   459  535c 20c155             	jsr df_getl
   460  535f 209a55             	jsr df_cnt
   461  5362 d003               	bne +
   462  5364 4cec53             	jmp @go
   463  5367 a92800850020850f   +	+EXPECT '('
   464  536f a90000             	lda #0
   465                          @al:
   466  5372 48                 	pha				; the argument's number
   467  5373 20343b             	jsr eval
   468  5376 208755             	jsr df_setfp2
   469  5379 a301               	lda 1,s
   470  537b 20a055             	jsr df_ent			; A0 = the parameter
   471  537e a00400             	ldy #4
   472  5381 b720               	lda [a0],y
   473  5383 29ff00             	and #$00ff
   474  5386 851c               	sta d7
   475  5388 641e               	stz d7+2
   476  538a 203a36             	jsr vardata			; A1 = the parameter's data
   477  538d a90000             	lda #0				; (a fresh parameter: nothing to free)
   478  5390 a00600             	ldy #6
   479  5393 9724               -	sta [a1],y
   480  5395 88                 	dey
   481  5396 88                 	dey
   482  5397 10fa               	bpl -
   483  5399 a51c               	lda d7
   484  539b c90400             	cmp #K_STR
   485  539e d029               	bne @an
   486  53a0 a08000b738         	+LDD D_VA
   487  53a5 c90300             	cmp #T_STR
   488  53a8 d095               	bne @tm
   489  53aa 38                 	sec				; strings are passed as they are
   490  53ab a524               	lda a1
   491  53ad e98400             	sbc #D_VA+4
   492  53b0 852c               	sta a3
   493  53b2 a526               	lda a1+2
   494  53b4 e90000             	sbc #0
   495  53b7 852e               	sta a3+2
   496  53b9 a08400             	ldy #D_VA+4
   497  53bc b738               -	lda [a6],y
   498  53be 972c               	sta [a3],y
   499  53c0 c8                 	iny
   500  53c1 c8                 	iny
   501  53c2 c08c00             	cpy #D_VA+12
   502  53c5 d0f5               	bne -
   503  53c7 8003               	bra @ad
   504                          @an:
   505  53c9 20373a             	jsr assign
   506                          @ad:
   507  53cc 208755             	jsr df_setfp2
   508  53cf 68                 	pla
   509  53d0 1a                 	inc
   510  53d1 a00400             	ldy #FN_CNT
   511  53d4 d780               	cmp [df_fp],y
   512  53d6 f00c               	beq @ae
   513  53d8 48                 	pha
   514  53d9 a92c00850020850f   	+EXPECT ','
   515  53e1 68                 	pla
   516  53e2 808e               	bra @al
   517                          @ae:
   518  53e4 a92900850020850f   	+EXPECT ')'
   519                          @go:
   520  53ec 208c55             	jsr df_setfp
   521  53ef a01407b7388540c8...	+LDD32 D_FNFRAME,t0
   522  53fc a24000             	ldx #t0
   523  53ff a00000             	ldy #FN_PREV
   524  5402 20b655             	jsr df_putl
   525  5405 a01407a5809738c8...	+STD32 df_fp,D_FNFRAME
   526  5412 a23400             	ldx #a5
   527  5415 a00800             	ldy #FN_CALLER
   528  5418 20b655             	jsr df_putl
   529  541b a0d201             	ldy #FN_MULTI
   530  541e b780               	lda [df_fp],y
   531  5420 d01c               	bne @body
   532                          	; one line: the expression
   533  5422 a23400             	ldx #a5
   534  5425 a00c00             	ldy #FN_EXPR
   535  5428 20c155             	jsr df_getl
   536  542b 20343b             	jsr eval
   537  542e 205556             	jsr df_peek			; the definition has to end there
   538  5431 f008               	beq +
   539  5433 c93a00             	cmp #':'
   540  5436 f003               	beq +
   541  5438 82fefe             	brl @sn
   542  543b 82a700             +	brl @end
   543                          @body:
   544                          	; run the body like a program, until RETURN value or END PROC
   545  543e a90000             	lda #0
   546  5441 200656             	jsr df_xfer			; save the caller's state
   547  5444 20a425             	jsr pushframe
   548  5447 a90500             	lda #F_CALL
   549  544a a00000             	ldy #FR_TYPE
   550  544d 9720               	sta [a0],y
   551  544f 208c55             	jsr df_setfp
   552  5452 a06007a5809738c8...	+STD32 df_fp,D_CALLFR
   553  545f a22000             	ldx #D_TMPPTR			; the caller's temporaries stay put
   554  5462 a05807             	ldy #D_TMPBASE
   555  5465 20cc55             	jsr df_dd
   556  5468 a21c00             	ldx #D_STRTOP			; and so do the strings it can see
   557  546b a05c07             	ldy #D_GCFLOOR
   558  546e 20cc55             	jsr df_dd
   559  5471 a24000             	ldx #t0
   560  5474 a0d401             	ldy #FN_LINE
   561  5477 20c155             	jsr df_getl
   562  547a a02800a5409738c8...	+STD32 t0,D_CURLIN
   563  5487 a23400             	ldx #a5
   564  548a a00c00             	ldy #FN_EXPR
   565  548d 20c155             	jsr df_getl
   566  5490 a05800e220a90097...	+CLRDB D_SLIF
   567  549b 207755             	jsr @run			; comes back at RETURN value / END PROC
   568  549e 208c55             	jsr df_setfp
   569  54a1 a90100             	lda #1
   570  54a4 200656             	jsr df_xfer			; and put it back
   571                          	; string parameters given new values in the body own heap blocks: let them go
   572  54a7 a00400             	ldy #FN_CNT
   573  54aa b780               	lda [df_fp],y
   574  54ac 850c               	sta d3
   575  54ae 18                 	clc
   576  54af a580               	lda df_fp
   577  54b1 691000             	adc #FN_ENT
   578  54b4 8520               	sta a0
   579  54b6 6422               	stz a0+2
   580                          @fp:
   581  54b8 c60c               	dec d3
   582  54ba 3029               	bmi @end
   583  54bc a00400             	ldy #4
   584  54bf b720               	lda [a0],y
   585  54c1 29ff00             	and #$00ff
   586  54c4 c90400             	cmp #K_STR
   587  54c7 d012               	bne @fx
   588  54c9 d40c               	pei (d3)
   589  54cb d420               	pei (a0)
   590  54cd 203a36             	jsr vardata
   591  54d0 20257d             	jsr freestr
   592  54d3 68                 	pla
   593  54d4 8520               	sta a0
   594  54d6 6422               	stz a0+2
   595  54d8 68                 	pla
   596  54d9 850c               	sta d3
   597                          @fx:
   598  54db 18                 	clc
   599  54dc a520               	lda a0
   600  54de 693800             	adc #FN_ESIZE
   601  54e1 8520               	sta a0
   602  54e3 80d3               	bra @fp
   603                          @end:
   604  54e5 208c55             	jsr df_setfp
   605  54e8 a24000             	ldx #t0
   606  54eb a00000             	ldy #FN_PREV
   607  54ee 20c155             	jsr df_getl
   608  54f1 a01407a5409738c8...	+STD32 t0,D_FNFRAME
   609  54fe a23400             	ldx #a5
   610  5501 a00800             	ldy #FN_CALLER
   611  5504 20c155             	jsr df_getl
   612  5507 a00600             	ldy #FN_KIND
   613  550a b780               	lda [df_fp],y
   614  550c 851c               	sta d7
   615  550e 641e               	stz d7+2
   616  5510 a0d001             	ldy #FN_TYPE
   617  5513 b780               	lda [df_fp],y
   618  5515 8514               	sta d5
   619  5517 6416               	stz d5+2
   620  5519 3b                 	tsc				; drop the frame
   621  551a 18                 	clc
   622  551b 698802             	adc #FN_XSIZE
   623  551e 1b                 	tcs
   624  551f a514               	lda d5
   625  5521 c90200             	cmp #2
   626  5524 f04a               	beq @rts			; a PROC gives nothing back
   627                          	; the result as the function's type
   628  5526 a08000b738         	+LDD D_VA
   629  552b a61c               	ldx d7
   630  552d e00400             	cpx #K_STR
   631  5530 d006               	bne @rn
   632  5532 c90300             	cmp #T_STR
   633  5535 d03a               	bne @tm2
   634  5537 60                 	rts
   635                          @rn:
   636  5538 c90300             	cmp #T_STR
   637  553b f034               	beq @tm2
   638  553d 18a5386980008520...	+LEAD D_VA,a0
   639  554c a51c               	lda d7
   640  554e c90300             	cmp #K_FLT
   641  5551 d003               	bne +
   642  5553 4c7674             	jmp toflt
   643  5556 d41c               +	pei (d7)
   644  5558 201e74             	jsr toint
   645  555b 68                 	pla
   646  555c c90100             	cmp #K_INT
   647  555f d00f               	bne @rts
   648  5561 a90000             	lda #0				; 32 bits
   649  5564 a606               	ldx d1+2
   650  5566 1001               	bpl +
   651  5568 3a                 	dec
   652  5569 8500               +	sta d0
   653  556b 8502               	sta d0+2
   654  556d 4ceb7f             	jmp setint
   655                          @rts:
   656  5570 60                 	rts
   657                          @tm2:
   658  5571 a903004c4f1c       	+ERROR E_TM
   659                          @run:
   660  5577 3b                 	tsc				; each statement in the body starts from here
   661  5578 a05407             	ldy #D_STMTSP
   662  557b 9738               	sta [a6],y
   663  557d c8                 	iny
   664  557e c8                 	iny
   665  557f a90000             	lda #0
   666  5582 9738               	sta [a6],y
   667  5584 4cbb19             	jmp newstmt
   668                          
   669                          ; df_fp = the frame of the call being set up: called from ucall with nothing else on the
   670                          ; stack (df_setfp), or with one word on it (df_setfp2)
   671                          df_setfp2:
   672  5587 a90500             	lda #5
   673  558a 8003               	bra +
   674                          df_setfp:
   675  558c a90300             	lda #3
   676  558f 8580               +	sta df_fp
   677  5591 3b                 	tsc
   678  5592 18                 	clc
   679  5593 6580               	adc df_fp
   680  5595 8580               	sta df_fp
   681  5597 6482               	stz df_fp+2
   682  5599 60                 	rts
   683                          
   684                          ; A = FN_CNT of the frame at df_fp (Z set if 0; Y = FN_CNT)
   685                          df_cnt:
   686  559a a00400             	ldy #FN_CNT
   687  559d b780               	lda [df_fp],y
   688  559f 60                 	rts
   689                          
   690                          ; A = a parameter's number -> A0 = its entry in the frame at df_fp
   691                          df_ent:
   692  55a0 0a                 	asl
   693  55a1 0a                 	asl
   694  55a2 0a                 	asl
   695  55a3 858e               	sta df_t			; * 8
   696  55a5 0a                 	asl
   697  55a6 0a                 	asl
   698  55a7 0a                 	asl				; * 64
   699  55a8 38                 	sec
   700  55a9 e58e               	sbc df_t			; * 56
   701  55ab 18                 	clc
   702  55ac 691000             	adc #FN_ENT
   703  55af 6580               	adc df_fp
   704  55b1 8520               	sta a0
   705  55b3 6422               	stz a0+2
   706  55b5 60                 	rts
   707                          
   708                          ; the long at frame offset Y = the direct page long at X / the other way round
   709                          df_putl:
   710  55b6 b500               	lda 0,x
   711  55b8 9780               	sta [df_fp],y
   712  55ba c8                 	iny
   713  55bb c8                 	iny
   714  55bc b502               	lda 2,x
   715  55be 9780               	sta [df_fp],y
   716  55c0 60                 	rts
   717                          df_getl:
   718  55c1 b780               	lda [df_fp],y
   719  55c3 9500               	sta 0,x
   720  55c5 c8                 	iny
   721  55c6 c8                 	iny
   722  55c7 b780               	lda [df_fp],y
   723  55c9 9502               	sta 2,x
   724  55cb 60                 	rts
   725                          
   726                          ; the long at D_x(A6) (X = x) to D_y(A6) (Y = y)
   727                          df_dd:
   728  55cc 848e               	sty df_t
   729  55ce 9b                 	txy
   730  55cf b738               	lda [a6],y
   731  55d1 aa                 	tax
   732  55d2 c8                 	iny
   733  55d3 c8                 	iny
   734  55d4 b738               	lda [a6],y
   735  55d6 a48e               	ldy df_t
   736  55d8 c8                 	iny
   737  55d9 c8                 	iny
   738  55da 9738               	sta [a6],y
   739  55dc 88                 	dey
   740  55dd 88                 	dey
   741  55de 8a                 	txa
   742  55df 9738               	sta [a6],y
   743  55e1 60                 	rts
   744                          
   745                          ; what a multi-line call saves: D_xxx offset, frame offset, bytes
   746                          df_xtab:
   747  55e2 2800d8010800       	!word D_CURLIN, FN_SCURL, 8	; D_CURLIN, D_STMT
   748  55e8 5407e0011000       	!word D_STMTSP, FN_SSP, 16	; D_STMTSP, D_TMPBASE, D_GCFLOOR, D_CALLFR
   749  55ee 5800f0010100       	!word D_SLIF, FN_SSLIF, 1
   750  55f4 4800f4013800       	!word 72, FN_SAVE1, 56
   751  55fa c0002c023000       	!word D_SWVAL, FN_SAVE2, 48
   752  5600 18075c022c00       	!word D_UFMT, FN_SAVE3, 44
   753                          df_xend:
   754                          
   755                          ; A = 0: copy the caller's state (df_xtab) into the frame at df_fp; A <> 0: put it back
   756                          df_xfer:
   757  5606 858c               	sta df_dir
   758  5608 a20000             	ldx #0
   759                          @e:
   760  560b 18                 	clc
   761  560c a538               	lda a6
   762  560e 7de255             	adc df_xtab,x
   763  5611 8584               	sta df_src
   764  5613 a53a               	lda a6+2
   765  5615 690000             	adc #0
   766  5618 8586               	sta df_src+2
   767  561a 18                 	clc
   768  561b a580               	lda df_fp
   769  561d 7de455             	adc df_xtab+2,x
   770  5620 8588               	sta df_dst
   771  5622 648a               	stz df_dst+2
   772  5624 a58c               	lda df_dir
   773  5626 f010               	beq @c
   774  5628 a584               	lda df_src			; the other way round
   775  562a a488               	ldy df_dst
   776  562c 8588               	sta df_dst
   777  562e 8484               	sty df_src
   778  5630 a586               	lda df_src+2
   779  5632 a48a               	ldy df_dst+2
   780  5634 858a               	sta df_dst+2
   781  5636 8486               	sty df_src+2
   782                          @c:
   783  5638 bce655             	ldy df_xtab+4,x
   784  563b e220               	+A8
   785  563d 88                 -	dey
   786  563e b784               	lda [df_src],y
   787  5640 9788               	sta [df_dst],y
   788  5642 c00000             	cpy #0
   789  5645 d0f6               	bne -
   790  5647 c220               	+A16
   791  5649 8a                 	txa
   792  564a 18                 	clc
   793  564b 690600             	adc #6
   794  564e aa                 	tax
   795  564f e02400             	cpx #df_xend-df_xtab
   796  5652 d0b7               	bne @e
   797  5654 60                 	rts
   798                          
   799                          ; peek, with A = the character (high byte 0, Z set if it's 0)
   800                          df_peek:
   801  5655 20740f             	jsr peek
   802  5658 a500               	lda d0
   803  565a 29ff00             	and #$00ff
   804  565d 60                 	rts
   805                          
   806                          ; peeka0, the same way
   807                          df_pk0:
   808  565e 207410             	jsr peeka0
   809  5661 a500               	lda d0
   810  5663 29ff00             	and #$00ff
   811  5666 60                 	rts
   812                          
   813                          ; ---------------------------------------------------------------- SWAP, MID$ =
   814                          
   815                          ; SWAP var, var (the same type)
   816                          st_swap:
   817  5667 209c38             	jsr target
   818  566a d426d424           	+PUSH32 a1
   819  566e d41c               	pei (d7)
   820  5670 a92c00850020850f   	+EXPECT ','
   821  5678 209c38             	jsr target
   822  567b 68                 	pla
   823  567c 8518               	sta d6
   824  567e 68852868852a       	+POP32 a2
   825  5684 a518               	lda d6
   826  5686 c51c               	cmp d7
   827  5688 d07c               	bne @tm
   828  568a a61c               	ldx d7
   829  568c bd5a36             	lda ksize,x
   830  568f 29ff00             	and #$00ff
   831  5692 aa                 	tax
   832  5693 a00000             	ldy #0
   833                          @s:
   834  5696 b724               	lda [a1],y
   835  5698 48                 	pha
   836  5699 b728               	lda [a2],y
   837  569b 9724               	sta [a1],y
   838  569d 68                 	pla
   839  569e 9728               	sta [a2],y
   840  56a0 c8                 	iny
   841  56a1 c8                 	iny
   842  56a2 ca                 	dex
   843  56a3 ca                 	dex
   844  56a4 d0f0               	bne @s
   845  56a6 a51c               	lda d7
   846  56a8 c90400             	cmp #K_STR
   847  56ab d058               	bne @r
   848                          	; the heap blocks know who owns them
   849  56ad a5248520a5268522   	+MOV32 a1,a0
   850  56b5 a528852ca52a852e   	+MOV32 a2,a3
   851  56bd 20d056             	jsr @own
   852  56c0 a5288520a52a8522   	+MOV32 a2,a0
   853  56c8 a524852ca526852e   	+MOV32 a1,a3
   854                          @own:					; A0 now holds what A3 had
   855  56d0 a720               	lda [a0]
   856  56d2 8530               	sta a4
   857  56d4 a00200             	ldy #2
   858  56d7 b720               	lda [a0],y
   859  56d9 8532               	sta a4+2
   860  56db 0530               	ora a4
   861  56dd f026               	beq @r
   862  56df 38a530e908008530...	+SUBI32 8,a4
   863  56ee a730               	lda [a4]
   864  56f0 c52c               	cmp a3
   865  56f2 d011               	bne @r
   866  56f4 a00200             	ldy #2
   867  56f7 b730               	lda [a4],y
   868  56f9 c52e               	cmp a3+2
   869  56fb d008               	bne @r
   870  56fd a520               	lda a0
   871  56ff 8730               	sta [a4]
   872  5701 a522               	lda a0+2
   873  5703 9730               	sta [a4],y
   874                          @r:
   875  5705 60                 	rts
   876                          @tm:
   877  5706 a903004c4f1c       	+ERROR E_TM
   878                          
   879                          ; evalint, which has to fit in 32 bits (D0 = 0) -> D1
   880                          df_eint:
   881  570c 20547f             	jsr evalint
   882  570f a5000502           	+TST32 d0
   883  5713 d001               	bne df_fc
   884  5715 60                 	rts
   885                          df_fc:
   886  5716 a906004c4f1c       	+ERROR E_FC
   887                          
   888                          ; MID$(var$, start [, n]) = string: replace characters (the length doesn't change)
   889                          st_midset:
   890  571c a92800850020850f   	+EXPECT '('
   891  5724 209c38             	jsr target
   892  5727 a51c               	lda d7
   893  5729 c90400             	cmp #K_STR
   894  572c f006               	beq +
   895  572e a903004c4f1c       	+ERROR E_TM
   896  5734 d426d424           +	+PUSH32 a1
   897  5738 a92c00850020850f   	+EXPECT ','
   898  5740 200c57             	jsr df_eint
   899  5743 a5040506           	+TST32 d1
   900  5747 f0cd               	beq df_fc
   901  5749 d406d404           	+PUSH32 d1
   902  574d a9ffff8504a90000...	+LDI32 65535,d1
   903  5757 205556             	jsr df_peek
   904  575a c92c00             	cmp #','
   905  575d d009               	bne @nn
   906  575f e634d002e636       	+INC32 a5
   907  5765 200c57             	jsr df_eint
   908                          @nn:
   909  5768 d406d404           	+PUSH32 d1
   910  576c a92900850020850f   	+EXPECT ')'
   911  5774 a93d00850020850f   	+EXPECT '='
   912  577c 20437f             	jsr evalstr
   913  577f 68850868850a       	+POP32 d2			; n
   914  5785 688504688506       	+POP32 d1			; start
   915  578b 688524688526       	+POP32 a1			; the variable
   916  5791 a00400             	ldy #4				; its length
   917  5794 b724               	lda [a1],y
   918  5796 850c               	sta d3
   919  5798 c8                 	iny
   920  5799 c8                 	iny
   921  579a b724               	lda [a1],y
   922  579c 850e               	sta d3+2
   923  579e a50ec506d004a50c...	+CMP32 d1,d3
   924  57a8 b003               	bcs +
   925  57aa 4c1657             	jmp df_fc
   926  57ad 38a50ce504850ca5...+	+SUB32 d1,d3
   927  57ba e60cd002e60e       	+INC32 d3			; room from start to the end
   928  57c0 a08800b7388500c8...	+LDD32 D_VA+8,d0
   929  57cd a502c50ad004a500...	+CMP32 d2,d0
   930  57d7 9008               	bcc +
   931  57d9 a5088500a50a8502   	+MOV32 d2,d0
   932  57e1 a502c50ed004a500...+	+CMP32 d3,d0
   933  57eb 9008               	bcc +
   934  57ed a50c8500a50e8502   	+MOV32 d3,d0
   935  57f5 a724               +	lda [a1]
   936  57f7 18                 	clc
   937  57f8 6504               	adc d1
   938  57fa aa                 	tax
   939  57fb a00200             	ldy #2
   940  57fe b724               	lda [a1],y
   941  5800 6506               	adc d1+2
   942  5802 8526               	sta a1+2
   943  5804 8624               	stx a1
   944  5806 a524d002c626c624   	+DEC32 a1
   945  580e a08400b7388520c8...	+LDD32 D_VA+4,a0
   946  581b 4c1e58             	jmp movebytes
   947                          
   948                          ; copy D0 bytes from A0 to A1, the right way round if they overlap
   949                          movebytes:
   950  581e a5000502           	+TST32 d0
   951  5822 f06d               	beq @r
   952  5824 a526c522d004a524...	+CMP32 a0,a1
   953  582e b003               	bcs +
   954  5830 4ce07a             	jmp copyb
   955  5833 f05c               +	beq @r
   956  5835 18a52065008520a5...	+ADD32 d0,a0
   957  5842 18a52465008524a5...	+ADD32 d0,a1
   958                          @c:					; backwards, up to 32K at a time
   959  584f a500               	lda d0
   960  5851 a602               	ldx d0+2
   961  5853 f003               	beq +
   962  5855 a90080             	lda #$8000
   963  5858 8590               +	sta df_n
   964  585a 38                 	sec
   965  585b a520               	lda a0
   966  585d e590               	sbc df_n
   967  585f 8520               	sta a0
   968  5861 b002               	bcs +
   969  5863 c622               	dec a0+2
   970  5865 38                 +	sec
   971  5866 a524               	lda a1
   972  5868 e590               	sbc df_n
   973  586a 8524               	sta a1
   974  586c b002               	bcs +
   975  586e c626               	dec a1+2
   976  5870 38                 +	sec
   977  5871 a500               	lda d0
   978  5873 e590               	sbc df_n
   979  5875 8500               	sta d0
   980  5877 b002               	bcs +
   981  5879 c602               	dec d0+2
   982  587b a490               +	ldy df_n
   983  587d e220               	+A8
   984  587f 88                 -	dey
   985  5880 b720               	lda [a0],y
   986  5882 9724               	sta [a1],y
   987  5884 c00000             	cpy #0
   988  5887 d0f6               	bne -
   989  5889 c220               	+A16
   990  588b a5000502           	+TST32 d0
   991  588f d0be               	bne @c
   992                          @r:
   993  5891 60                 	rts
   994                          
   995                          ; ELSEIF reached by running: the end of a THEN part, go past ENDIF
   996                          st_elseif:
   997  5892 a90100             	lda #1
   998  5895 8518               	sta d6
   999  5897 641a               	stz d6+2
  1000  5899 4c8a27             	jmp skipblock
  1001                          
  1002                          ; ---------------------------------------------------------------- ON ERROR, RESUME, ERROR
  1003                          
  1004                          ; ON ERROR GOTO line (0 = off)
  1005                          st_onerror:
  1006  589c e634d002e636       	+INC32 a5
  1007  58a2 205556             	jsr df_peek
  1008  58a5 c98800             	cmp #TK_GOTO
  1009  58a8 d04a               	bne @sn
  1010  58aa e634d002e636       	+INC32 a5
  1011  58b0 20bb05             	jsr jumpline
  1012  58b3 a5000502           	+TST32 d0
  1013  58b7 f01a               	beq @off
  1014  58b9 a00807a5009738c8...	+STD32 d0,D_ONERR
  1015  58c6 a9ff00             	lda #$ff
  1016  58c9 a02e07e2209738c2...	+STDB D_ONERRF
  1017  58d2 60                 	rts
  1018                          @off:
  1019  58d3 a02e07e220a90097...	+CLRDB D_ONERRF
  1020  58de a02f07b73829ff00   	+LDDB D_INERR
  1021  58e6 f00b               	beq @r
  1022                          	; inside the handler: stop with the error after all
  1023  58e8 20fa58             	jsr df_rsm
  1024  58eb a02c07b738         	+LDD D_ERRCODE
  1025  58f0 4c4f1c             	jmp error
  1026                          @r:
  1027  58f3 60                 	rts
  1028                          @sn:
  1029  58f4 a900004c4f1c       	+ERROR E_SN
  1030                          
  1031                          ; leave the handler: back in the line of the error -> A0 = its statement
  1032                          df_rsm:
  1033  58fa a02f07e220a90097...	+CLRDB D_INERR
  1034  5905 a20c07             	ldx #D_ERRLIN
  1035  5908 a02800             	ldy #D_CURLIN
  1036  590b 20cc55             	jsr df_dd
  1037  590e a01007b7388520c8...	+LDD32 D_ERRSTMT,a0
  1038  591b 60                 	rts
  1039                          
  1040                          ; RESUME [0 | NEXT | line]
  1041                          st_resume:
  1042  591c a02f07b73829ff00   	+LDDB D_INERR
  1043  5924 f04c               	beq @rw
  1044  5926 205556             	jsr df_peek
  1045  5929 f026               	beq @same
  1046  592b c93a00             	cmp #':'
  1047  592e f021               	beq @same
  1048  5930 c9a200             	cmp #TK_ELSE
  1049  5933 f01c               	beq @same
  1050  5935 c98200             	cmp #TK_NEXT
  1051  5938 f01c               	beq @next
  1052  593a 20bb05             	jsr jumpline
  1053  593d a5000502           	+TST32 d0
  1054  5941 f00e               	beq @same
  1055  5943 a02f07e220a90097...	+CLRDB D_INERR
  1056  594e 4c3a1c             	jmp goline
  1057                          @same:
  1058  5951 20fa58             	jsr df_rsm
  1059  5954 8006               	bra @go
  1060                          @next:
  1061  5956 20fa58             	jsr df_rsm
  1062  5959 20e50f             	jsr skipstmt
  1063                          @go:
  1064  595c a5208534a5228536   	+MOV32 a0,a5
  1065  5964 a05800e220a90097...	+CLRDB D_SLIF
  1066  596f 4cbb19             	jmp newstmt
  1067                          @rw:
  1068  5972 a916004c4f1c       	+ERROR E_RW
  1069                          
  1070                          ; ERROR n: cause error n (1-255)
  1071                          st_error:
  1072  5978 200c57             	jsr df_eint
  1073  597b a506               	lda d1+2
  1074  597d d030               	bne @fc
  1075  597f a504               	lda d1
  1076  5981 f02c               	beq @fc
  1077  5983 c90001             	cmp #256
  1078  5986 b027               	bcs @fc
  1079  5988 a20000             	ldx #0
  1080                          @l:
  1081  598b bdc220             	lda gwnum,x
  1082  598e 29ff00             	and #$00ff
  1083  5991 c504               	cmp d1
  1084  5993 f016               	beq @e
  1085  5995 e8                 	inx
  1086  5996 e02d00             	cpx #E_LAST+1
  1087  5999 90f0               	bcc @l
  1088  599b a02407a5049738c8...	+STD32 d1,D_ERRNUM
  1089  59a8 a21700             	ldx #E_UP
  1090                          @e:
  1091  59ab 8a                 	txa
  1092  59ac 4c4f1c             	jmp error
  1093                          @fc:
  1094  59af 4c1657             	jmp df_fc
  1095                          
  1096                          fn_err:
  1097  59b2 a02407             	ldy #D_ERRNUM
  1098  59b5 8003               	bra +
  1099                          fn_erl:
  1100  59b7 a02807             	ldy #D_ERRLINE
  1101  59ba b738               +	lda [a6],y
  1102  59bc 8504               	sta d1
  1103  59be c8                 	iny
  1104  59bf c8                 	iny
  1105  59c0 b738               	lda [a6],y
  1106  59c2 8506               	sta d1+2
  1107  59c4 64006402           	+CLR32 d0
  1108  59c8 4ceb7f             	jmp setint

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
    24  59cb e634d002e636       	+INC32 a5
    25  59d1 a0f807b73829ff00   	+LDDB D_FOUT			; (as evalp)
    26  59d9 48                 	pha
    27  59da a0f807e220a90097...	+CLRDB D_FOUT
    28  59e5 20437f             	jsr evalstr
    29  59e8 68                 	pla
    30  59e9 a0f807e2209738c2...	+STDB D_FOUT
    31  59f2 a08400b7388540c8...	+LDD32 D_VA+4, t0
    32  59ff a01807a5409738c8...	+STD32 t0, D_UFMT
    33  5a0c a08800b7388540c8...	+LDD32 D_VA+8, t0
    34  5a19 a01c07a5409738c8...	+STD32 t0, D_UFLEN
    35  5a26 a5400542           	+TST32 t0
    36  5a2a d006               	bne +
    37  5a2c a906004c4f1c       	+ERROR E_FC
    38  5a32 a02007a900009738...+	+CLRD32 D_UPOS
    39  5a3e a03007e220a90097...	+CLRDB D_UNL
    40  5a49 20ea5a             	jsr us_peek
    41  5a4c c93b00             	cmp #';'
    42  5a4f f00b               	beq @s
    43  5a51 c92c00             	cmp #','
    44  5a54 f006               	beq @s
    45  5a56 a900004c4f1c       	+ERROR E_SN
    46                          @s:
    47  5a5c e634d002e636       	+INC32 a5
    48                          @item:
    49  5a62 20ea5a             	jsr us_peek
    50  5a65 f06a               	beq @fin
    51  5a67 c93a00             	cmp #':'
    52  5a6a f065               	beq @fin
    53  5a6c c9a200             	cmp #TK_ELSE
    54  5a6f f060               	beq @fin
    55  5a71 a90100             	lda #1				; print up to the next field, going round if need be
    56  5a74 8500               	sta d0
    57  5a76 20fc5a             	jsr ufield
    58  5a79 20de2e             	jsr evalp
    59  5a7c a03107b73829ff00   	+LDDB D_UTYPE
    60  5a84 c90100             	cmp #1
    61  5a87 f00f               	beq @num
    62  5a89 a08000b738         	+LDD D_VA
    63  5a8e c90300             	cmp #T_STR
    64  5a91 d051               	bne @tm
    65  5a93 205f5d             	jsr ustr
    66  5a96 800d               	bra @sep
    67                          @num:
    68  5a98 a08000b738         	+LDD D_VA
    69  5a9d c90300             	cmp #T_STR
    70  5aa0 f042               	beq @tm
    71  5aa2 20dd5d             	jsr unum
    72                          @sep:
    73  5aa5 a03007e220a90097...	+CLRDB D_UNL
    74  5ab0 20ea5a             	jsr us_peek
    75  5ab3 c93b00             	cmp #';'
    76  5ab6 f005               	beq @more
    77  5ab8 c92c00             	cmp #','
    78  5abb d014               	bne @fin
    79                          @more:
    80  5abd e634d002e636       	+INC32 a5
    81  5ac3 a9ff00             	lda #$ff
    82  5ac6 a03007e2209738c2...	+STDB D_UNL
    83  5acf 8091               	bra @item
    84                          @fin:
    85  5ad1 6400               	stz d0				; the text after the last field
    86  5ad3 20fc5a             	jsr ufield
    87  5ad6 a03007b73829ff00   	+LDDB D_UNL
    88  5ade d003               	bne @r
    89  5ae0 20ba0d             	jsr crlf
    90                          @r:
    91  5ae3 60                 	rts
    92                          @tm:
    93  5ae4 a903004c4f1c       	+ERROR E_TM
    94                          
    95                          ; peek, then A = the character (high byte 0), Z set at the end of the line
    96                          us_peek:
    97  5aea 20740f             	jsr peek
    98  5aed a500               	lda d0
    99  5aef 29ff00             	and #$00ff
   100  5af2 60                 	rts
   101                          
   102                          ; D_UPOS = D_UPOS + 1 -> A (the format is at most 65535 bytes: the high word stays 0)
   103                          us_incpos:
   104  5af3 a02007             	ldy #D_UPOS
   105  5af6 b738               	lda [a6],y
   106  5af8 1a                 	inc
   107  5af9 9738               	sta [a6],y
   108  5afb 60                 	rts
   109                          
   110                          ; print the format's text from D_UPOS up to the next field and read that field into D_U...
   111                          ; D0 = 1: go round to the start at the end (there must be a field somewhere); 0: stop at
   112                          ; the end
   113                          ufield:
   114  5afc a500               	lda d0
   115  5afe 8510               	sta d4
   116  5b00 6414               	stz d5				; went round already
   117  5b02 a01807b7388528c8...	+LDD32 D_UFMT, a2
   118                          @l:
   119  5b0f a02007b738         	+LDD D_UPOS
   120  5b14 850c               	sta d3
   121  5b16 a01c07             	ldy #D_UFLEN
   122  5b19 d738               	cmp [a6],y
   123  5b1b 9018               	bcc @c
   124  5b1d a510               	lda d4
   125  5b1f f052               	beq @none
   126  5b21 a514               	lda d5
   127  5b23 d05a               	bne @fc
   128  5b25 e614               	inc d5
   129  5b27 a02007a900009738...	+CLRD32 D_UPOS
   130  5b33 80da               	bra @l
   131                          @c:
   132  5b35 18                 	clc				; A0 = the format + D_UPOS
   133  5b36 a528               	lda a2
   134  5b38 650c               	adc d3
   135  5b3a 8520               	sta a0
   136  5b3c a52a               	lda a2+2
   137  5b3e 690000             	adc #0
   138  5b41 8522               	sta a0+2
   139  5b43 209b5b             	jsr ustart			; a field here?
   140  5b46 a03107b73829ff00   	+LDDB D_UTYPE
   141  5b4e d02e               	bne @r
   142  5b50 a72029ff00         	+GETC a0
   143  5b55 c95f00             	cmp #'_'			; _ prints the next character as it is
   144  5b58 d00f               	bne @p
   145  5b5a 20f35a             	jsr us_incpos
   146  5b5d a01c07             	ldy #D_UFLEN
   147  5b60 d738               	cmp [a6],y
   148  5b62 b0ab               	bcs @l
   149  5b64 a00100             	ldy #1
   150  5b67 b720               	lda [a0],y
   151                          @p:
   152  5b69 8500               	sta d0
   153  5b6b 201d0d             	jsr putc
   154  5b6e 20f35a             	jsr us_incpos
   155  5b71 809c               	bra @l
   156                          @none:
   157  5b73 a03107e220a90097...	+CLRDB D_UTYPE
   158                          @r:
   159  5b7e 60                 	rts
   160                          @fc:
   161  5b7f a906004c4f1c       	+ERROR E_FC
   162                          
   163                          ; D_UTYPE = A, D_UPOS = D_UPOS + Y
   164                          us_settype:
   165  5b85 8482               	sty us_tmp
   166  5b87 a03107e2209738c2...	+STDB D_UTYPE
   167  5b90 a02007             	ldy #D_UPOS
   168  5b93 b738               	lda [a6],y
   169  5b95 18                 	clc
   170  5b96 6582               	adc us_tmp
   171  5b98 9738               	sta [a6],y
   172  5b9a 60                 	rts
   173                          
   174                          ; is there a field at A0 (position D_UPOS)? sets D_UTYPE (0 = no) and moves D_UPOS past it
   175                          ; (Y below is the 68000's A3 - A0, us_rem is A1 - A0)
   176                          ustart:
   177  5b9b a03107e220a90097...	+CLRDB D_UTYPE
   178  5ba6 a01c07             	ldy #D_UFLEN
   179  5ba9 b738               	lda [a6],y
   180  5bab a02007             	ldy #D_UPOS
   181  5bae 38                 	sec
   182  5baf f738               	sbc [a6],y
   183  5bb1 8580               	sta us_rem
   184  5bb3 a72029ff00         	+GETC a0
   185  5bb8 c92100             	cmp #'!'
   186  5bbb d005               	bne @bs
   187  5bbd a90200             	lda #2
   188  5bc0 8008               	bra @one
   189                          @bs:
   190  5bc2 c92600             	cmp #'&'
   191  5bc5 d008               	bne @bk
   192  5bc7 a90400             	lda #4
   193                          @one:
   194  5bca a00100             	ldy #1
   195  5bcd 80b6               	bra us_settype
   196                          @bk:
   197  5bcf c95c00             	cmp #92				; backslash
   198  5bd2 d023               	bne @n
   199  5bd4 a00100             	ldy #1
   200                          @bl:
   201  5bd7 20025d             	jsr us_chr
   202  5bda b01a               	bcs @no				; no closing \: just text
   203  5bdc c92000             	cmp #' '
   204  5bdf d003               	bne @be
   205  5be1 c8                 	iny
   206  5be2 80f3               	bra @bl
   207                          @be:
   208  5be4 c95c00             	cmp #92
   209  5be7 d00d               	bne @no
   210  5be9 c8                 	iny
   211  5bea 98                 	tya
   212  5beb a040079738         	+STD D_UWID
   213  5bf0 a8                 	tay
   214  5bf1 a90300             	lda #3
   215  5bf4 808f               	bra us_settype
   216                          @no:
   217  5bf6 60                 	rts
   218                          @n:
   219                          	; a number field? + # . $$ ** **$
   220  5bf7 a20c00             	ldx #12
   221  5bfa 7484               -	stz us_f,x			; UBEF UDIG UDEC UPT UCOMMA UPLUS UTRAIL USTAR UDOLLAR UEXP
   222  5bfc ca                 	dex
   223  5bfd ca                 	dex
   224  5bfe 10fa               	bpl -
   225  5c00 a00000             	ldy #0
   226  5c03 c92b00             	cmp #'+'
   227  5c06 d00e               	bne @st
   228                          	; + only starts a field if # or . (then #) or $$ or ** follows
   229  5c08 c8                 	iny
   230  5c09 20165d             	jsr us_numahead
   231  5c0c b0e8               	bcs @no
   232  5c0e a28c00             	ldx #us_plus
   233  5c11 200c5d             	jsr us_setff
   234  5c14 e684               	inc us_bef
   235                          @st:
   236  5c16 204f5d             	jsr us_is2star
   237  5c19 d018               	bne @dl
   238  5c1b a28e00             	ldx #us_star
   239  5c1e 200c5d             	jsr us_setff
   240  5c21 e684               	inc us_bef
   241  5c23 e684               	inc us_bef
   242  5c25 c8                 	iny
   243  5c26 c8                 	iny
   244  5c27 20025d             	jsr us_chr
   245  5c2a b02c               	bcs @digs
   246  5c2c c92400             	cmp #'$'
   247  5c2f d027               	bne @digs
   248  5c31 8015               	bra @dol1
   249                          @dl:
   250  5c33 20025d             	jsr us_chr
   251  5c36 c92400             	cmp #'$'
   252  5c39 d018               	bne @digs0
   253  5c3b c8                 	iny
   254  5c3c 20025d             	jsr us_chr
   255  5c3f b0b5               	bcs @no
   256  5c41 c92400             	cmp #'$'
   257  5c44 d0b0               	bne @no
   258  5c46 e684               	inc us_bef
   259                          @dol1:
   260  5c48 a28f00             	ldx #us_dollar
   261  5c4b 200c5d             	jsr us_setff
   262  5c4e e684               	inc us_bef
   263  5c50 c8                 	iny
   264  5c51 8005               	bra @digs
   265                          @digs0:
   266                          	; it has to start with # or .#
   267  5c53 20165d             	jsr us_numahead
   268  5c56 b09e               	bcs @no
   269                          @digs:
   270  5c58 20025d             	jsr us_chr
   271  5c5b 9003               	bcc +
   272  5c5d 828700             	brl @end
   273  5c60 c92300             +	cmp #'#'
   274  5c63 d007               	bne @cm
   275  5c65 e684               	inc us_bef
   276  5c67 e686               	inc us_dig
   277  5c69 c8                 	iny
   278  5c6a 80ec               	bra @digs
   279                          @cm:
   280  5c6c c92c00             	cmp #','
   281  5c6f d00f               	bne @pt
   282  5c71 a584               	lda us_bef			; a comma only counts inside the digits
   283  5c73 f072               	beq @end
   284  5c75 a28b00             	ldx #us_comma
   285  5c78 200c5d             	jsr us_setff
   286  5c7b e684               	inc us_bef
   287  5c7d c8                 	iny
   288  5c7e 80d8               	bra @digs
   289                          @pt:
   290  5c80 c92e00             	cmp #'.'
   291  5c83 d016               	bne @ex
   292  5c85 a28a00             	ldx #us_pt
   293  5c88 200c5d             	jsr us_setff
   294  5c8b c8                 	iny
   295                          @dd:
   296  5c8c 20025d             	jsr us_chr
   297  5c8f b056               	bcs @end
   298  5c91 c92300             	cmp #'#'
   299  5c94 d005               	bne @ex
   300  5c96 e688               	inc us_dec
   301  5c98 c8                 	iny
   302  5c99 80f1               	bra @dd
   303                          @ex:
   304                          	; ^^^^
   305  5c9b 98                 	tya
   306  5c9c 18                 	clc
   307  5c9d 690400             	adc #4
   308  5ca0 c580               	cmp us_rem
   309  5ca2 f002               	beq +
   310  5ca4 b01c               	bcs @tr
   311  5ca6 bb                 +	tyx
   312  5ca7 b720               	lda [a0],y
   313  5ca9 c95e5e             	cmp #'^'+'^'*256
   314  5cac d013               	bne @tr0
   315  5cae c8                 	iny
   316  5caf c8                 	iny
   317  5cb0 b720               	lda [a0],y
   318  5cb2 c95e5e             	cmp #'^'+'^'*256
   319  5cb5 d00a               	bne @tr0
   320  5cb7 a29000             	ldx #us_exp
   321  5cba 200c5d             	jsr us_setff
   322  5cbd c8                 	iny
   323  5cbe c8                 	iny
   324  5cbf 8001               	bra @tr
   325                          @tr0:
   326  5cc1 9b                 	txy
   327                          @tr:
   328  5cc2 20025d             	jsr us_chr
   329  5cc5 b020               	bcs @end
   330  5cc7 c92d00             	cmp #'-'
   331  5cca d005               	bne @tp
   332  5ccc a90100             	lda #1
   333  5ccf 800f               	bra @tset
   334                          @tp:
   335  5cd1 c92b00             	cmp #'+'
   336  5cd4 d011               	bne @end
   337  5cd6 a58c               	lda us_plus
   338  5cd8 29ff00             	and #$00ff
   339  5cdb d00a               	bne @end
   340  5cdd a90200             	lda #2
   341                          @tset:
   342  5ce0 a28d00             	ldx #us_trail
   343  5ce3 200f5d             	jsr us_setb
   344  5ce6 c8                 	iny
   345                          @end:
   346  5ce7 a20000             	ldx #0				; the field's description to D_UBEF..D_UEXP
   347  5cea 5a                 	phy
   348  5ceb a03207             	ldy #D_UBEF
   349  5cee b584               -	lda us_f,x
   350  5cf0 9738               	sta [a6],y
   351  5cf2 e8                 	inx
   352  5cf3 e8                 	inx
   353  5cf4 c8                 	iny
   354  5cf5 c8                 	iny
   355  5cf6 e00e00             	cpx #14
   356  5cf9 d0f3               	bne -
   357  5cfb 7a                 	ply
   358  5cfc a90100             	lda #1
   359  5cff 4c855b             	jmp us_settype
   360                          
   361                          ; the format byte at A0+Y -> A (carry clear), or carry set at the end of the format
   362                          us_chr:
   363  5d02 c480               	cpy us_rem
   364  5d04 b005               	bcs +
   365  5d06 b720               	lda [a0],y
   366  5d08 29ff00             	and #$00ff
   367  5d0b 60                 +	rts
   368                          
   369                          ; the byte at direct page X = $ff (us_setff) or A (us_setb)
   370                          us_setff:
   371  5d0c a9ff00             	lda #$ff
   372                          us_setb:
   373  5d0f e220               	+A8
   374  5d11 9500               	sta 0,x
   375  5d13 c220               	+A16
   376  5d15 60                 	rts
   377                          
   378                          ; does a number field start at A0+Y? (# or .# or $$ or **) carry clear if so. keeps Y
   379                          us_numahead:
   380  5d16 5a                 	phy
   381  5d17 20025d             	jsr us_chr
   382  5d1a b02d               	bcs @nah
   383  5d1c c92300             	cmp #'#'
   384  5d1f f02b               	beq @yes
   385  5d21 c92e00             	cmp #'.'
   386  5d24 d00d               	bne @na2
   387  5d26 c8                 	iny
   388  5d27 20025d             	jsr us_chr
   389  5d2a b01d               	bcs @nah
   390  5d2c c92300             	cmp #'#'
   391  5d2f f01b               	beq @yes
   392  5d31 8016               	bra @nah
   393                          @na2:
   394  5d33 c92400             	cmp #'$'
   395  5d36 f005               	beq @na3
   396  5d38 c92a00             	cmp #'*'
   397  5d3b d00c               	bne @nah
   398                          @na3:
   399  5d3d 8582               	sta us_tmp
   400  5d3f c8                 	iny
   401  5d40 20025d             	jsr us_chr
   402  5d43 b004               	bcs @nah
   403  5d45 c582               	cmp us_tmp
   404  5d47 f003               	beq @yes
   405                          @nah:
   406  5d49 7a                 	ply
   407  5d4a 38                 	sec
   408  5d4b 60                 	rts
   409                          @yes:
   410  5d4c 7a                 	ply
   411  5d4d 18                 	clc
   412  5d4e 60                 	rts
   413                          
   414                          ; ** at A0+Y? Z set if so. keeps Y
   415                          us_is2star:
   416  5d4f 98                 	tya
   417  5d50 1a                 	inc
   418  5d51 c580               	cmp us_rem
   419  5d53 b006               	bcs +
   420  5d55 b720               	lda [a0],y
   421  5d57 c92a2a             	cmp #'*'+'*'*256
   422  5d5a 60                 	rts
   423  5d5b a90100             +	lda #1
   424  5d5e 60                 	rts
   425                          
   426                          ; print the string VA in the field just read
   427                          ustr:
   428  5d5f a08400b7388520c8...	+LDD32 D_VA+4, a0
   429  5d6c a08800b7388504c8...	+LDD32 D_VA+8, d1
   430  5d79 a03107b73829ff00   	+LDDB D_UTYPE
   431  5d81 c90400             	cmp #4
   432  5d84 d003               	bne +
   433  5d86 4c510e             	jmp putn			; & all of it
   434  5d89 a20100             +	ldx #1				; ! one character
   435  5d8c c90200             	cmp #2
   436  5d8f f006               	beq @w
   437  5d91 a04007b738         	+LDD D_UWID
   438  5d96 aa                 	tax
   439                          @w:
   440  5d97 8608               	stx d2
   441  5d99 640a               	stz d2+2
   442  5d9b a50ac506d004a508...	+CMP32 d1, d2			; D1 <= D2: all of it
   443  5da5 b008               	bcs @p
   444  5da7 a5088504a50a8506   	+MOV32 d2, d1
   445                          @p:
   446  5daf 38a508e5048508a5...	+SUB32 d1, d2			; padding
   447  5dbc d408               	pei (d2)
   448  5dbe 20510e             	jsr putn
   449  5dc1 68                 	pla
   450  5dc2 8508               	sta d2
   451                          @sp:
   452  5dc4 a508               	lda d2
   453  5dc6 f007               	beq @r
   454  5dc8 20bf0d             	jsr space
   455  5dcb c608               	dec d2
   456  5dcd 80f5               	bra @sp
   457                          @r:
   458  5dcf 60                 	rts
   459                          
   460                          ; A (low byte) to (A1)+, for unum. keeps X and Y
   461                          us_out:
   462  5dd0 e220               	+A8
   463  5dd2 8724               	sta [a1]
   464  5dd4 c220               	+A16
   465  5dd6 e624d002e626       	+INC32 a1
   466  5ddc 60                 	rts
   467                          
   468                          ; print the number VA in the field just read
   469                          unum:
   470  5ddd 18a5386980008520...	+LEAD D_VA, a0
   471  5dec 207674             	jsr toflt
   472  5def a20000             	ldx #0				; the float to FPACC (both little endian)
   473  5df2 a08400             	ldy #D_VA+4
   474  5df5 b738               -	lda [a6],y
   475  5df7 9fe0fc1b           	sta FPACC,x
   476  5dfb c8                 	iny
   477  5dfc c8                 	iny
   478  5dfd e8                 	inx
   479  5dfe e8                 	inx
   480  5dff e00a00             	cpx #10
   481  5e02 d0f1               	bne -
   482  5e04 e220               	+A8
   483  5e06 a920               	lda #X
   484  5e08 8f53fc1b           	sta FP_CLASS
   485  5e0c c220               	+A16
   486  5e0e afbffc1b           	lda FPCOND
   487  5e12 290200             	and #2
   488  5e15 851c               	sta d7				; D7 = negative
   489  5e17 641e               	stz d7+2
   490  5e19 e220               	+A8
   491  5e1b a922               	lda #X+2			; |x|
   492  5e1d 8f52fc1b           	sta FP_FUNC
   493  5e21 c220               	+A16
   494  5e23 a03e07b73829ff00   	+LDDB D_UEXP
   495  5e2b aa                 	tax
   496  5e2c a03607b738         	+LDD D_UDEC
   497  5e31 c91400             	cmp #20
   498  5e34 9003               	bcc +
   499  5e36 a91300             	lda #19
   500  5e39 092000             +	ora #X
   501  5e3c e220               	+A8
   502  5e3e e00000             	cpx #0
   503  5e41 d006               	bne @e
   504  5e43 8f55fc1b           	sta FP_TOAF
   505  5e47 8004               	bra @t
   506                          @e:
   507  5e49 8f56fc1b           	sta FP_TOAE
   508                          @t:
   509  5e4d afbffc1b           	lda FPCOND
   510  5e51 c220               	+A16
   511  5e53 292000             	and #$20
   512  5e56 f003               	beq +
   513  5e58 824f01             	brl @over
   514                          +	; the digits before the point (or the mantissa's one digit), then the rest
   515  5e5b a20000             	ldx #0				; integer digits
   516  5e5e a04001             	ldy #D_SCRATCH
   517  5e61 e220               	+A8
   518                          @i:
   519  5e63 bfc0fc1b           	lda FPASCII,x
   520  5e67 f00e               	beq @ie
   521  5e69 c92e               	cmp #'.'
   522  5e6b f00a               	beq @ie
   523  5e6d c945               	cmp #'E'
   524  5e6f f006               	beq @ie
   525  5e71 9738               	sta [a6],y
   526  5e73 e8                 	inx
   527  5e74 c8                 	iny
   528  5e75 80ec               	bra @i
   529                          @ie:
   530  5e77 c220               	+A16
   531  5e79 860c               	stx d3
   532  5e7b 8a                 	txa				; A4 = the rest: .digits and/or E+nn
   533  5e7c 18                 	clc
   534  5e7d 69c0fc             	adc #FPASCII & $ffff
   535  5e80 8530               	sta a4
   536  5e82 a91b00             	lda #FPASCII >> 16
   537  5e85 8532               	sta a4+2
   538                          	; "0" with no # before the point prints nothing there
   539  5e87 e00100             	cpx #1
   540  5e8a d016               	bne @bl
   541  5e8c a04001b73829ff00   	+LDDB D_SCRATCH
   542  5e94 c93000             	cmp #'0'
   543  5e97 d009               	bne @bl
   544  5e99 a03407b738         	+LDD D_UDIG
   545  5e9e d002               	bne @bl
   546  5ea0 640c               	stz d3
   547                          @bl:
   548                          	; build the left part at D_NUMBUF: sign, $, digits with commas
   549  5ea2 18a5386900018524...	+LEAD D_NUMBUF, a1
   550  5eb1 a03a07b73829ff00   	+LDDB D_UPLUS
   551  5eb9 f00f               	beq @ns
   552  5ebb a92b00             	lda #'+'
   553  5ebe a61c               	ldx d7
   554  5ec0 f003               	beq @ps
   555  5ec2 a92d00             	lda #'-'
   556                          @ps:
   557  5ec5 20d05d             	jsr us_out
   558  5ec8 8014               	bra @dol
   559                          @ns:
   560  5eca a03b07b73829ff00   	+LDDB D_UTRAIL
   561  5ed2 d00a               	bne @dol
   562  5ed4 a51c               	lda d7
   563  5ed6 f006               	beq @dol
   564  5ed8 a92d00             	lda #'-'
   565  5edb 20d05d             	jsr us_out
   566                          @dol:
   567  5ede a03d07b73829ff00   	+LDDB D_UDOLLAR
   568  5ee6 f006               	beq @dg
   569  5ee8 a92400             	lda #'$'
   570  5eeb 20d05d             	jsr us_out
   571                          @dg:
   572  5eee a03907b73829ff00   	+LDDB D_UCOMMA
   573  5ef6 8544               	sta t1
   574  5ef8 a50c               	lda d3
   575  5efa 8510               	sta d4				; digits left
   576  5efc a04001             	ldy #D_SCRATCH
   577  5eff 8020               	bra @de
   578                          @dl:
   579  5f01 b738               	lda [a6],y
   580  5f03 c8                 	iny
   581  5f04 20d05d             	jsr us_out
   582  5f07 c610               	dec d4
   583  5f09 f016               	beq @de
   584  5f0b a544               	lda t1
   585  5f0d f012               	beq @de
   586  5f0f a510               	lda d4				; a comma when the digits left are a multiple of 3
   587  5f11 38                 	sec
   588  5f12 e90300             -	sbc #3
   589  5f15 f004               	beq +
   590  5f17 b0f9               	bcs -
   591  5f19 8006               	bra @de
   592  5f1b a92c00             +	lda #','
   593  5f1e 20d05d             	jsr us_out
   594                          @de:
   595  5f21 a510               	lda d4
   596  5f23 d0dc               	bne @dl
   597                          	; pad to the width
   598  5f25 a524               	lda a1
   599  5f27 38                 	sec
   600  5f28 e538               	sbc a6
   601  5f2a 38                 	sec
   602  5f2b e90001             	sbc #D_NUMBUF
   603  5f2e 8540               	sta t0				; length
   604  5f30 a90000             	lda #0
   605  5f33 20d05d             	jsr us_out
   606  5f36 a03207b738         	+LDD D_UBEF
   607  5f3b 38                 	sec
   608  5f3c e540               	sbc t0
   609  5f3e b00b               	bcs @pad
   610  5f40 a92500             	lda #'%'			; too wide: % and all of it
   611  5f43 8500               	sta d0
   612  5f45 201d0d             	jsr putc
   613  5f48 a90000             	lda #0
   614                          @pad:
   615  5f4b 8508               	sta d2
   616  5f4d a22000             	ldx #' '
   617  5f50 a03c07b73829ff00   	+LDDB D_USTAR
   618  5f58 f003               	beq +
   619  5f5a a22a00             	ldx #'*'
   620  5f5d 8600               +	stx d0
   621                          @pl:
   622  5f5f a508               	lda d2
   623  5f61 f007               	beq @pp
   624  5f63 201d0d             	jsr putc
   625  5f66 c608               	dec d2
   626  5f68 80f5               	bra @pl
   627                          @pp:
   628  5f6a 18a5386900018520...	+LEAD D_NUMBUF, a0
   629  5f79 20060e             	jsr puts
   630                          	; the point, the decimals and the exponent
   631  5f7c a5308520a5328522   	+MOV32 a4, a0
   632  5f84 20060e             	jsr puts
   633                          	; a trailing sign
   634  5f87 a03b07b73829ff00   	+LDDB D_UTRAIL
   635  5f8f f018               	beq @r
   636  5f91 aa                 	tax
   637  5f92 a92d00             	lda #'-'
   638  5f95 a41c               	ldy d7
   639  5f97 d00b               	bne @tc
   640  5f99 a92000             	lda #' '
   641  5f9c e00200             	cpx #2
   642  5f9f d003               	bne @tc
   643  5fa1 a92b00             	lda #'+'
   644                          @tc:
   645  5fa4 8500               	sta d0
   646  5fa6 4c1d0d             	jmp putc
   647                          @r:
   648  5fa9 60                 	rts
   649                          @over:
   650  5faa a92500             	lda #'%'			; doesn't fit at all
   651  5fad 8500               	sta d0
   652  5faf 201d0d             	jsr putc
   653  5fb2 203677             	jsr numtext
   654  5fb5 4c060e             	jmp puts
   655                          
   656                          ; ---------------------------------------------------------------- RENUM
   657                          
   658                          ; RENUM [new [, from [, step]]]: renumber the lines from line "from" on (default: all),
   659                          ; starting at new (default 10), step apart (default 10), and change the line numbers in
   660                          ; GOTO, GOSUB, THEN, ELSE, ON ... GOTO/GOSUB, RESTORE, RUN and RESUME to match
   661                          st_renum:
   662  5fb8 a90000             	lda #0				; D_RNEW, D_RFROM, D_RSTEP
   663  5fbb a04407             	ldy #D_RNEW
   664  5fbe 9738               -	sta [a6],y
   665  5fc0 c8                 	iny
   666  5fc1 c8                 	iny
   667  5fc2 c05007             	cpy #D_RNEW+12
   668  5fc5 d0f7               	bne -
   669  5fc7 a90a00             	lda #10
   670  5fca a04407             	ldy #D_RNEW
   671  5fcd 9738               	sta [a6],y
   672  5fcf a04c07             	ldy #D_RSTEP
   673  5fd2 9738               	sta [a6],y
   674  5fd4 a94407             	lda #D_RNEW
   675  5fd7 8508               	sta d2
   676  5fd9 202361             	jsr us_optnum
   677  5fdc d02d               	bne @go
   678  5fde e634d002e636       	+INC32 a5
   679  5fe4 a94807             	lda #D_RFROM
   680  5fe7 8508               	sta d2
   681  5fe9 202361             	jsr us_optnum
   682  5fec d01d               	bne @go
   683  5fee e634d002e636       	+INC32 a5
   684  5ff4 204205             	jsr linenum
   685  5ff7 a5000502           	+TST32 d0
   686  5ffb d006               	bne +
   687  5ffd a906004c4f1c       	+ERROR E_FC
   688  6003 a94c07             +	lda #D_RSTEP
   689  6006 8508               	sta d2
   690  6008 203d61             	jsr us_stnum
   691                          @go:
   692                          	; the line before "from" has to stay below the new numbers, and the last new number
   693                          	; has to fit
   694  600b 64106412           	+CLR32 d4			; lines being renumbered
   695  600f a9ffff             	lda #$ffff			; the line before "from" (none)
   696  6012 8514               	sta d5
   697  6014 8516               	sta d5+2
   698  6016 204a61             	jsr us_first
   699                          @c:
   700  6019 f020               	beq @ce
   701  601b 206961             	jsr us_cmpfrom
   702  601e b010               	bcs @in
   703  6020 a00200             	ldy #LNUM
   704  6023 b720               	lda [a0],y
   705  6025 8514               	sta d5
   706  6027 a00400             	ldy #LNUM+2
   707  602a b720               	lda [a0],y
   708  602c 8516               	sta d5+2
   709  602e 8006               	bra @cn
   710                          @in:
   711  6030 e610d002e612       	+INC32 d4
   712                          @cn:
   713  6036 205b61             	jsr us_next
   714  6039 80de               	bra @c
   715                          @ce:
   716  603b a5100512           	+TST32 d4
   717  603f d003               	bne +
   718  6041 82cd00             	brl @done
   719  6044 a514               +	lda d5
   720  6046 2516               	and d5+2
   721  6048 c9ffff             	cmp #$ffff
   722  604b f019               	beq @lo
   723  604d a04407b7388540c8...	+LDD32 D_RNEW, t0
   724  605a a516c542d004a514...	+CMP32 t0, d5
   725  6064 b062               	bcs @fc
   726                          @lo:
   727  6066 a5108500a5128502   	+MOV32 d4, d0
   728  606e a500d002c602c600   	+DEC32 d0
   729  6076 a04c07b7388504c8...	+LDD32 D_RSTEP, d1
   730  6083 206775             	jsr umul32
   731  6086 a5000502           	+TST32 d0
   732  608a d03c               	bne @fc
   733  608c a04407b7388540c8...	+LDD32 D_RNEW, t0
   734  6099 18a50465408504a5...	+ADD32 t0, d1
   735  60a6 b020               	bcs @fc
   736  60a8 a504               	lda d1
   737  60aa 2506               	and d1+2
   738  60ac c9ffff             	cmp #$ffff			; DIRECT
   739  60af f017               	beq @fc
   740                          	; pass 1: the references (the line numbers aren't changed yet)
   741  60b1 204a61             	jsr us_first
   742                          @p1:
   743  60b4 f018               	beq @p2
   744  60b6 d422d420           	+PUSH32 a0
   745  60ba 201d62             	jsr rnline
   746  60bd 688520688522       	+POP32 a0
   747  60c3 205b61             	jsr us_next
   748  60c6 80ec               	bra @p1
   749                          @fc:
   750  60c8 a906004c4f1c       	+ERROR E_FC
   751                          @p2:
   752                          	; pass 2: the line numbers
   753  60ce a04407b7388504c8...	+LDD32 D_RNEW, d1
   754  60db 204a61             	jsr us_first
   755                          @q:
   756  60de f031               	beq @done
   757  60e0 206961             	jsr us_cmpfrom
   758  60e3 9027               	bcc @qn
   759  60e5 a00200             	ldy #LNUM
   760  60e8 a504               	lda d1
   761  60ea 9720               	sta [a0],y
   762  60ec c8                 	iny
   763  60ed c8                 	iny
   764  60ee a506               	lda d1+2
   765  60f0 9720               	sta [a0],y
   766  60f2 a04c07b7388540c8...	+LDD32 D_RSTEP, t0
   767  60ff 18a50465408504a5...	+ADD32 t0, d1
   768                          @qn:
   769  610c 205b61             	jsr us_next
   770  610f 80cd               	bra @q
   771                          @done:
   772  6111 20990c             	jsr clear_all
   773  6114 a04000a900009738...	+CLRD32 D_CONTPTR
   774  6120 4c1e04             	jmp ready
   775                          
   776                          ; an optional line number at A5 to the long at D2(A6), then Z set if a comma follows
   777                          us_optnum:
   778  6123 20ea5a             	jsr us_peek
   779  6126 20ba0f             	jsr isdigit
   780  6129 b009               	bcs +
   781  612b 204205             	jsr linenum
   782  612e 203d61             	jsr us_stnum
   783  6131 20740f             	jsr peek
   784  6134 a500               +	lda d0
   785  6136 29ff00             	and #$00ff
   786  6139 c92c00             	cmp #','
   787  613c 60                 	rts
   788                          
   789                          ; the long at D2(A6) = D0
   790                          us_stnum:
   791  613d a408               	ldy d2
   792  613f a500               	lda d0
   793  6141 9738               	sta [a6],y
   794  6143 c8                 	iny
   795  6144 c8                 	iny
   796  6145 a502               	lda d0+2
   797  6147 9738               	sta [a6],y
   798  6149 60                 	rts
   799                          
   800                          ; A0 = the first program line, then as us_next
   801                          us_first:
   802  614a 18a5386900408520...	+LEAD D_SIZE, a0
   803  6159 800b               	bra +
   804                          ; A0 = the next line; A = its length word, Z set at the end of the program
   805                          us_next:
   806  615b 18                 	clc
   807  615c a720               	lda [a0]
   808  615e 6520               	adc a0
   809  6160 8520               	sta a0
   810  6162 9002               	bcc +
   811  6164 e622               	inc a0+2
   812  6166 a720               +	lda [a0]
   813  6168 60                 	rts
   814                          
   815                          ; compare line A0's number with D_RFROM: carry set if LNUM(A0) >= D_RFROM. keeps X
   816                          us_cmpfrom:
   817  6169 a00400             	ldy #LNUM+2
   818  616c b720               	lda [a0],y
   819  616e a04a07             	ldy #D_RFROM+2
   820  6171 d738               	cmp [a6],y
   821  6173 d00a               	bne +
   822  6175 a00200             	ldy #LNUM
   823  6178 b720               	lda [a0],y
   824  617a a04807             	ldy #D_RFROM
   825  617d d738               	cmp [a6],y
   826  617f 60                 +	rts
   827                          
   828                          ; the new number for old line D0 -> D1, carry set if there's no such line
   829                          rnmap:
   830  6180 d40ad408           	+PUSH32 d2
   831  6184 d422d420           	+PUSH32 a0
   832  6188 6408640a           	+CLR32 d2			; index among the renumbered lines
   833  618c 204a61             	jsr us_first
   834                          @l:
   835  618f f064               	beq @no
   836  6191 a00200             	ldy #LNUM
   837  6194 b720               	lda [a0],y
   838  6196 c500               	cmp d0
   839  6198 d04b               	bne @n
   840  619a a00400             	ldy #LNUM+2
   841  619d b720               	lda [a0],y
   842  619f c502               	cmp d0+2
   843  61a1 d042               	bne @n
   844  61a3 a5008504a5028506   	+MOV32 d0, d1			; found; it keeps its number if it's before "from"
   845  61ab 206961             	jsr us_cmpfrom
   846  61ae 9032               	bcc @yes
   847  61b0 a5088500a50a8502   	+MOV32 d2, d0
   848  61b8 a04c07b7388504c8...	+LDD32 D_RSTEP, d1
   849  61c5 205b75             	jsr mul32lo
   850  61c8 a04407b7388504c8...	+LDD32 D_RNEW, d1
   851  61d5 18a50465008504a5...	+ADD32 d0, d1
   852                          @yes:
   853  61e2 18                 	clc
   854  61e3 8011               	bra +
   855                          @n:
   856  61e5 206961             	jsr us_cmpfrom
   857  61e8 9006               	bcc @nx
   858  61ea e608d002e60a       	+INC32 d2
   859                          @nx:
   860  61f0 205b61             	jsr us_next
   861  61f3 809a               	bra @l
   862                          @no:
   863  61f5 38                 	sec
   864  61f6 688520688522       +	+POP32 a0			; (POP32 keeps the carry)
   865  61fc 68850868850a       	+POP32 d2
   866  6202 60                 	rts
   867                          
   868                          ; (A2)+ -> (A3)+ and A, Z set if it's 0
   869                          us_mv:
   870  6203 a728               	lda [a2]
   871  6205 29ff00             	and #$00ff
   872  6208 e628d002e62a       	+INC32 a2
   873                          ; A (low byte) -> (A3)+. keeps A and gives Z for it
   874                          us_st3:
   875  620e aa                 	tax
   876  620f e220               	+A8
   877  6211 872c               	sta [a3]
   878  6213 c220               	+A16
   879  6215 e62cd002e62e       	+INC32 a3
   880  621b 8a                 	txa
   881  621c 60                 	rts
   882                          
   883                          ; rewrite the references in line A0 (into D_CRUNCH, then back into the line)
   884                          rnline:
   885  621d a5208530a5228532   	+MOV32 a0, a4			; the line
   886  6225 18                 	clc				; from
   887  6226 a520               	lda a0
   888  6228 690600             	adc #LH
   889  622b 8528               	sta a2
   890  622d a522               	lda a0+2
   891  622f 690000             	adc #0
   892  6232 852a               	sta a2+2
   893  6234 18a538690003852c...	+LEAD D_CRUNCH, a3		; to
   894                          @l:
   895  6243 200362             	jsr us_mv
   896  6246 d003               	bne +
   897  6248 82f701             	brl @end
   898  624b c92200             +	cmp #34
   899  624e f05a               	beq @str
   900  6250 c98e00             	cmp #TK_REM
   901  6253 f064               	beq @raw
   902  6255 c9ac00             	cmp #TK_APOS
   903  6258 f05f               	beq @raw
   904  625a c98300             	cmp #TK_DATA
   905  625d f065               	beq @data
   906  625f c98800             	cmp #TK_GOTO
   907  6262 f023               	beq @list
   908  6264 c98c00             	cmp #TK_GOSUB
   909  6267 f01e               	beq @list
   910  6269 c9c100             	cmp #TK_THEN
   911  626c f014               	beq @one
   912  626e c9a200             	cmp #TK_ELSE
   913  6271 f00f               	beq @one
   914  6273 c98b00             	cmp #TK_RESTORE
   915  6276 f00a               	beq @one
   916  6278 c98900             	cmp #TK_RUN
   917  627b f005               	beq @one
   918  627d c9bb00             	cmp #TK_RESUME
   919  6280 d0c1               	bne @l
   920                          @one:
   921  6282 20e962             	jsr @num
   922  6285 80bc               	bra @l
   923                          @list:
   924  6287 20e962             	jsr @num
   925  628a b0b7               	bcs @l
   926                          @ll:
   927  628c a728               	lda [a2]			; , another number (ON ... GOTO)
   928  628e 29ff00             	and #$00ff
   929  6291 c92000             	cmp #' '
   930  6294 d005               	bne @lc
   931  6296 200362             	jsr us_mv
   932  6299 80f1               	bra @ll
   933                          @lc:
   934  629b c92c00             	cmp #','
   935  629e d0a3               	bne @l
   936  62a0 200362             	jsr us_mv
   937  62a3 20e962             	jsr @num
   938  62a6 90e4               	bcc @ll
   939  62a8 8099               	bra @l
   940                          @str:
   941  62aa 200362             	jsr us_mv
   942  62ad d003               	bne +
   943  62af 829001             	brl @end
   944  62b2 c92200             +	cmp #34
   945  62b5 d0f3               	bne @str
   946  62b7 808a               	bra @l
   947                          @raw:
   948  62b9 200362             	jsr us_mv
   949  62bc d0fb               	bne @raw
   950  62be 828101             	brl @end
   951                          @tol:
   952  62c1 827fff             	brl @l
   953                          @data:
   954  62c4 6404               	stz d1
   955                          @dl:
   956  62c6 a728               	lda [a2]
   957  62c8 29ff00             	and #$00ff
   958  62cb f0f4               	beq @tol
   959  62cd c92200             	cmp #34
   960  62d0 d009               	bne @dq
   961  62d2 aa                 	tax
   962  62d3 a504               	lda d1
   963  62d5 490100             	eor #1
   964  62d8 8504               	sta d1
   965  62da 8a                 	txa
   966                          @dq:
   967  62db a604               	ldx d1
   968  62dd d005               	bne @dc
   969  62df c93a00             	cmp #':'
   970  62e2 f0dd               	beq @tol
   971                          @dc:
   972  62e4 200362             	jsr us_mv
   973  62e7 80dd               	bra @dl
   974                          ; spaces, then a line number to change. carry set if there was no number
   975                          @num:
   976  62e9 a728               	lda [a2]
   977  62eb 29ff00             	and #$00ff
   978  62ee c92000             	cmp #' '
   979  62f1 d005               	bne @nd
   980  62f3 200362             	jsr us_mv
   981  62f6 80f1               	bra @num
   982                          @nd:
   983  62f8 8500               	sta d0
   984  62fa 20ba0f             	jsr isdigit
   985  62fd 9001               	bcc +
   986  62ff 60                 	rts				; carry set: no number
   987                          +	; read it (an overflowing number is left alone)
   988  6300 a5288524a52a8526   	+MOV32 a2, a1
   989  6308 64006402           	+CLR32 d0
   990                          @nr:
   991  630c a728               	lda [a2]
   992  630e 29ff00             	and #$00ff
   993  6311 38                 	sec
   994  6312 e93000             	sbc #'0'
   995  6315 9055               	bcc @ne
   996  6317 c90a00             	cmp #10
   997  631a b050               	bcs @ne
   998  631c 8504               	sta d1
   999  631e e628d002e62a       	+INC32 a2
  1000  6324 a502c99919d005a5...	+CMPI32 429496730, d0
  1001  6330 b031               	bcs @nbig
  1002  6332 a5008540a5028542   	+MOV32 d0, t0			; D0 = D0 * 10 + the digit
  1003  633a 06002602           	+LSL32 d0
  1004  633e 06002602           	+LSL32 d0
  1005  6342 18a50065408500a5...	+ADD32 t0, d0
  1006  634f 06002602           	+LSL32 d0
  1007  6353 18                 	clc
  1008  6354 a500               	lda d0
  1009  6356 6504               	adc d1
  1010  6358 8500               	sta d0
  1011  635a a502               	lda d0+2
  1012  635c 690000             	adc #0
  1013  635f 8502               	sta d0+2
  1014  6361 90a9               	bcc @nr
  1015                          @nbig:
  1016  6363 a9ffff             	lda #$ffff
  1017  6366 8500               	sta d0
  1018  6368 8502               	sta d0+2
  1019  636a 80a0               	bra @nr
  1020                          @ne:
  1021  636c a5008514a5028516   	+MOV32 d0, d5
  1022  6374 208061             	jsr rnmap
  1023  6377 b039               	bcs @nf
  1024                          	; write the new number
  1025  6379 64006402           	+CLR32 d0
  1026  637d d42ad428           	+PUSH32 a2
  1027  6381 d42ed42c           	+PUSH32 a3
  1028  6385 d432d430           	+PUSH32 a4
  1029  6389 20ba76             	jsr itoa
  1030  638c 688530688532       	+POP32 a4
  1031  6392 68852c68852e       	+POP32 a3
  1032  6398 68852868852a       	+POP32 a2
  1033                          @nw:
  1034  639e a72029ff00         	+GETC a0
  1035  63a3 f00b               	beq @nok
  1036  63a5 200e62             	jsr us_st3
  1037  63a8 e620d002e622       	+INC32 a0
  1038  63ae 80ee               	bra @nw
  1039                          @nok:
  1040  63b0 18                 	clc
  1041  63b1 60                 	rts
  1042                          @nf:
  1043                          	; no such line: leave it, and say so
  1044  63b2 d426d424           	+PUSH32 a1
  1045  63b6 d42ad428           	+PUSH32 a2
  1046  63ba d42ed42c           	+PUSH32 a3
  1047  63be d432d430           	+PUSH32 a4
  1048  63c2 20d70d             	jsr pstr
  1049  63c5 556e646566696e65...	!tx "Undefined line ",0
  1050  63d5 64006402           	+CLR32 d0
  1051  63d9 a5148504a5168506   	+MOV32 d5, d1
  1052  63e1 20b00e             	jsr pint
  1053  63e4 20d70d             	jsr pstr
  1054  63e7 20696e2000         	!tx " in ",0
  1055  63ec a301               	lda 1,s				; A4 again (pint can change it)
  1056  63ee 8530               	sta a4
  1057  63f0 a303               	lda 3,s
  1058  63f2 8532               	sta a4+2
  1059  63f4 64006402           	+CLR32 d0
  1060  63f8 a00200             	ldy #LNUM
  1061  63fb b730               	lda [a4],y
  1062  63fd 8504               	sta d1
  1063  63ff a00400             	ldy #LNUM+2
  1064  6402 b730               	lda [a4],y
  1065  6404 8506               	sta d1+2
  1066  6406 20b00e             	jsr pint
  1067  6409 20ba0d             	jsr crlf
  1068  640c 688530688532       	+POP32 a4
  1069  6412 68852c68852e       	+POP32 a3
  1070  6418 68852868852a       	+POP32 a2
  1071  641e 688524688526       	+POP32 a1
  1072                          @nc:
  1073  6424 a526c52ad004a524...	+CMP32 a2, a1
  1074  642e b010               	bcs @nok2
  1075  6430 a72429ff00         	+GETC a1
  1076  6435 200e62             	jsr us_st3
  1077  6438 e624d002e626       	+INC32 a1
  1078  643e 80e4               	bra @nc
  1079                          @nok2:
  1080  6440 18                 	clc
  1081  6441 60                 	rts
  1082                          @end:
  1083                          	; put it back in the line, which may be longer or shorter now
  1084  6442 a52c               	lda a3
  1085  6444 38                 	sec
  1086  6445 e538               	sbc a6
  1087  6447 38                 	sec
  1088  6448 e90003             	sbc #D_CRUNCH
  1089  644b 8518               	sta d6				; the text with its zero
  1090  644d 641a               	stz d6+2
  1091  644f c9f501             	cmp #MAXLINE+1
  1092  6452 9006               	bcc +
  1093  6454 a914004c4f1c       	+ERROR E_LL
  1094  645a 18                 +	clc
  1095  645b 690700             	adc #LH+1
  1096  645e 29feff             	and #$fffe
  1097  6461 8514               	sta d5				; the new size
  1098  6463 6416               	stz d5+2
  1099  6465 a730               	lda [a4]
  1100  6467 8510               	sta d4				; the old size
  1101  6469 6412               	stz d4+2
  1102  646b a514               	lda d5
  1103  646d 38                 	sec
  1104  646e e510               	sbc d4
  1105  6470 8504               	sta d1				; how much longer
  1106  6472 a90000             	lda #0
  1107  6475 e90000             	sbc #0
  1108  6478 8506               	sta d1+2
  1109  647a a504               	lda d1
  1110  647c d003               	bne +
  1111  647e 824701             	brl @copy
  1112  6481 d406d404           +	+PUSH32 d1
  1113  6485 d416d414           	+PUSH32 d5
  1114  6489 d41ad418           	+PUSH32 d6
  1115  648d d432d430           	+PUSH32 a4
  1116  6491 a506               	lda d1+2
  1117  6493 1003               	bpl +
  1118  6495 829b00             	brl @shrink
  1119  6498 a01000b7388524c8...+	+LDD32 D_PRGEND, a1
  1120  64a5 18a52465048524a5...	+ADD32 d1, a1
  1121  64b2 18a5246902048524...	+ADDI32 2+1024, a1
  1122  64c1 a00c00b7388540c8...	+LDD32 D_MEMTOP, t0
  1123  64ce a526c542d004a524...	+CMP32 t0, a1
  1124  64d8 9006               	bcc +
  1125  64da a901004c4f1c       	+ERROR E_OM
  1126  64e0 a5308520a5328522   +	+MOV32 a4, a0			; the rest of the program moves up
  1127  64e8 18a52065108520a5...	+ADD32 d4, a0
  1128  64f5 a01000b7388524c8...	+LDD32 D_PRGEND, a1
  1129  6502 18a5246902008524...	+ADDI32 2, a1
  1130  6511 a5048514a5068516   	+MOV32 d1, d5
  1131  6519 a5248504a5268506   	+MOV32 a1, d1
  1132  6521 38a504e5208504a5...	+SUB32 a0, d1
  1133  652e 20410c             	jsr moveup
  1134  6531 8056               	bra @moved
  1135                          @shrink:
  1136  6533 a5308524a5328526   	+MOV32 a4, a1			; the rest of the program moves down
  1137  653b 18a52465108524a5...	+ADD32 d4, a1
  1138  6548 a5308528a532852a   	+MOV32 a4, a2
  1139  6550 18a52865148528a5...	+ADD32 d5, a2
  1140  655d a01000b7388504c8...	+LDD32 D_PRGEND, d1
  1141  656a 18a5046902008504...	+ADDI32 2, d1
  1142  6579 38a504e5248504a5...	+SUB32 a1, d1
  1143  6586 20190c             	jsr movedown
  1144                          @moved:
  1145  6589 688530688532       	+POP32 a4
  1146  658f 68851868851a       	+POP32 d6
  1147  6595 688514688516       	+POP32 d5
  1148  659b 688504688506       	+POP32 d1
  1149  65a1 a01000b7388540c8...	+LDD32 D_PRGEND, t0
  1150  65ae 18a54065048540a5...	+ADD32 d1, t0
  1151  65bb a01000a5409738c8...	+STD32 t0, D_PRGEND
  1152                          @copy:
  1153  65c8 a514               	lda d5
  1154  65ca 8730               	sta [a4]
  1155  65cc 18a53869fa028540...	+LEAD D_CRUNCH-LH, t0		; D_CRUNCH to LH(A4), D6 bytes
  1156  65db a518               	lda d6
  1157  65dd 18                 	clc
  1158  65de 690600             	adc #LH
  1159  65e1 8544               	sta t1
  1160  65e3 a00600             	ldy #LH
  1161  65e6 e220               	+A8
  1162  65e8 b740               -	lda [t0],y
  1163  65ea 9730               	sta [a4],y
  1164  65ec c8                 	iny
  1165  65ed c444               	cpy t1
  1166  65ef d0f7               	bne -
  1167  65f1 a518               	lda d6				; LH + an odd length: there's a padding byte
  1168  65f3 4a                 	lsr
  1169  65f4 9004               	bcc +
  1170  65f6 a900               	lda #0
  1171  65f8 9730               	sta [a4],y
  1172  65fa c220               +	+A16
  1173  65fc 60                 	rts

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
    12  65fd 200f66             	jsr pk_inblk
    13  6600 a542c91800d005a5...	+CMPI32 RAMTOP+1,t0		; ends above RAMTOP?
    14  660c b04a               	bcs pk_fc
    15  660e 60                 	rts
    16                          
    17                          ; [A1, A1+D4) at or above DEF_LOMEM and not in the block (else Illegal function call).
    18                          ; t0 = A1+D4 afterwards. keeps everything else
    19                          pk_inblk:
    20  660f a526c90100d005a5...	+CMPI32 DEF_LOMEM,a1
    21  661b 903b               	bcc pk_fc
    22  661d 18                 	clc
    23  661e a524               	lda a1
    24  6620 6510               	adc d4
    25  6622 8540               	sta t0
    26  6624 a526               	lda a1+2
    27  6626 6512               	adc d4+2
    28  6628 8542               	sta t0+2
    29  662a a00800b7388544c8...	+LDD32 D_HIMEM,t1
    30  6637 e644d002e646       	+INC32 t1			; the block is [LOMEM, HIMEM+1)
    31  663d a526c546d004a524...	+CMP32 t1,a1
    32  6647 b00e               	bcs @ok				; starts above it
    33  6649 a542c53ad004a540...	+CMP32 a6,t0
    34  6653 f002               	beq @ok
    35  6655 b001               	bcs pk_fc			; ends inside or above its start
    36                          @ok:
    37  6657 60                 	rts
    38                          pk_fc:
    39  6658 a906004c4f1c       	+ERROR E_FC
    40                          
    41                          ; A0 = A0 + the word at (A0): the next line
    42                          pk_nxt:
    43  665e a720               	lda [a0]
    44  6660 18                 	clc
    45  6661 6520               	adc a0
    46  6663 8520               	sta a0
    47  6665 9002               	bcc @r
    48  6667 e622               	inc a0+2
    49                          @r:
    50  6669 60                 	rts
    51                          
    52                          ; MLIST address: the program listing (as LIST shows it, each line ending with a line
    53                          ; feed) at address, then a zero byte. Says how long that is, the zero included
    54                          st_mlist:
    55  666a 20697f             	jsr evaladdr
    56  666d a5048524a5068526   	+MOV32 d1,a1
    57  6675 a90100             	lda #1				; the length: the zero, and every line with its line feed
    58  6678 8510               	sta d4
    59  667a 6412               	stz d4+2
    60  667c 203267             	jsr pk_first
    61                          @n:
    62  667f a720               	lda [a0]
    63  6681 f015               	beq @ne
    64  6683 20db17             	jsr linelen
    65  6686 38                 	sec				; + 1
    66  6687 a510               	lda d4
    67  6689 6500               	adc d0
    68  668b 8510               	sta d4
    69  668d a512               	lda d4+2
    70  668f 6502               	adc d0+2
    71  6691 8512               	sta d4+2
    72  6693 205e66             	jsr pk_nxt
    73  6696 80e7               	bra @n
    74                          @ne:
    75  6698 20fd65             	jsr memrange
    76  669b d412d410           	+PUSH32 d4
    77  669f d426d424           	+PUSH32 a1
    78  66a3 a0d007a5249738c8...	+STD32 a1,D_OUTPTR		; putc writes there now
    79  66b0 203267             	jsr pk_first
    80                          @l:
    81  66b3 a720               	lda [a0]
    82  66b5 f008               	beq @e
    83  66b7 20ac18             	jsr listline
    84  66ba 205e66             	jsr pk_nxt
    85  66bd 80f4               	bra @l
    86                          @e:
    87  66bf a0d007b7388520c8...	+LDD32 D_OUTPTR,a0
    88  66cc e220               	+A8
    89  66ce a900               	lda #0
    90  66d0 8720               	sta [a0]
    91  66d2 c220               	+A16
    92  66d4 a0d007a900009738...	+CLRD32 D_OUTPTR		; back on the screen
    93  66e0 20d70d             	jsr pstr
    94  66e3 4c69737465642000   	!tx "Listed ",0
    95  66eb 688514688516       	+POP32 d5
    96  66f1 688510688512       	+POP32 d4
    97                          	; fall into pk_tail
    98                          
    99                          ; print D4 as pdechex does, then " bytes at $" and D5 in 6 hex digits, a new line
   100                          pk_tail:
   101  66f7 d416d414           	+PUSH32 d5
   102  66fb a5108504a5128506   	+MOV32 d4,d1
   103  6703 20316a             	jsr pdechex
   104  6706 20d70d             	jsr pstr
   105  6709 2062797465732061...	!tx " bytes at $",0
   106  6715 688504688506       	+POP32 d1
   107  671b a90600             	lda #6
   108  671e 202467             	jsr pk_hex
   109  6721 4cba0d             	jmp crlf
   110                          
   111                          ; print D1 in hex, at least A digits
   112                          pk_hex:
   113  6724 8508               	sta d2
   114  6726 640a               	stz d2+2
   115  6728 64006402           	+CLR32 d0
   116  672c 20b987             	jsr hextext
   117  672f 4c060e             	jmp puts
   118                          
   119                          ; A0 = the first line (D_SIZE(A6))
   120                          pk_first:
   121  6732 a90040             	lda #D_SIZE
   122  6735 a22000             	ldx #a0
   123                          	; fall into pk_lea
   124                          
   125                          ; the pseudo register at X = A6 + A
   126                          pk_lea:
   127  6738 18                 	clc
   128  6739 6538               	adc a6
   129  673b 9500               	sta 0,x
   130  673d a53a               	lda a6+2
   131  673f 690000             	adc #0
   132  6742 9502               	sta 2,x
   133  6744 60                 	rts
   134                          
   135                          ; INGEST address: the text at address, up to a zero byte, is merged into the program a
   136                          ; line at a time, as if it had been typed: a numbered line goes in (replacing one with
   137                          ; that number), a number on its own deletes that line. Blank lines are skipped; lines
   138                          ; end with a line feed, a carriage return, or both. The variables are cleared afterwards
   139                          st_ingest:
   140  6745 20697f             	jsr evaladdr
   141  6748 a5048528a506852a   	+MOV32 d1,a2
   142  6750 a5048520a5068522   	+MOV32 d1,a0			; find the end
   143                          @z:
   144  6758 a522c92000d005a5...	+CMPI32 X1CEND,a0
   145  6764 9003               	bcc @z1
   146  6766 4c5866             	jmp pk_fc			; no zero before the end of memory
   147                          @z1:
   148  6769 a720               	lda [a0]
   149  676b e620d002e622       	+INC32 a0
   150  6771 29ff00             	and #$00ff
   151  6774 d0e2               	bne @z
   152  6776 a5208510a5228512   	+MOV32 a0,d4
   153  677e 38a510e5288510a5...	+SUB32 a2,d4			; its length (with the zero)
   154  678b a5288524a52a8526   	+MOV32 a2,a1
   155  6793 200f66             	jsr pk_inblk			; it mustn't be where the program goes (or in low memory)
   156  6796 a0d407a5289738c8...	+STD32 a2,D_INGP
   157  67a3 a0d807a900009738...	+CLRD32 D_INGN
   158  67af a0dc07a900009738...	+CLRD32 D_INGL
   159                          @line:
   160  67bb a0dc07             	ldy #D_INGL
   161  67be 209869             	jsr pk_incd
   162  67c1 a0d407b7388528c8...	+LDD32 D_INGP,a2
   163                          @sp:
   164  67ce a728               	lda [a2]			; leading spaces and tabs
   165  67d0 29ff00             	and #$00ff
   166  67d3 c92000             	cmp #' '
   167  67d6 f005               	beq @sk
   168  67d8 c90900             	cmp #9
   169  67db d008               	bne @se
   170                          @sk:
   171  67dd e628d002e62a       	+INC32 a2
   172  67e3 80e9               	bra @sp
   173                          @se:
   174  67e5 c90000             	cmp #0
   175  67e8 d003               	bne @s1
   176  67ea 4c2069             	jmp @done
   177                          @s1:
   178  67ed c90d00             	cmp #13
   179  67f0 f005               	beq @e1				; a blank line
   180  67f2 c90a00             	cmp #10
   181  67f5 d003               	bne @s2
   182                          @e1:
   183  67f7 4cee68             	jmp @eol
   184                          @s2:
   185                          	; the line, up to its end, into a temporary copy (tabs made spaces)
   186  67fa a00000             	ldy #0
   187                          @ll:
   188  67fd b728               	lda [a2],y
   189  67ff 29ff00             	and #$00ff
   190  6802 f013               	beq @le
   191  6804 c90d00             	cmp #13
   192  6807 f00e               	beq @le
   193  6809 c90a00             	cmp #10
   194  680c f009               	beq @le
   195  680e c8                 	iny
   196  680f d0ec               	bne @ll				; (65536 or more: too long)
   197                          @ls:
   198  6811 a914004c4f1c       	+ERROR E_LL
   199                          @le:
   200  6817 c0ffff             	cpy #$ffff
   201  681a f0f5               	beq @ls				; (with the zero, more than 65535)
   202  681c 840c               	sty d3
   203  681e 640e               	stz d3+2
   204  6820 c8                 	iny
   205  6821 8400               	sty d0
   206  6823 6402               	stz d0+2
   207  6825 d42ad428           	+PUSH32 a2
   208  6829 d40ed40c           	+PUSH32 d3
   209  682d 20a07a             	jsr talloc			; -> A0
   210  6830 68850c68850e       	+POP32 d3
   211  6836 68852868852a       	+POP32 a2
   212  683c a5208534a5228536   	+MOV32 a0,a5
   213  6844 a00000             	ldy #0
   214  6847 e220               	+A8
   215                          @cl:
   216  6849 c40c               	cpy d3
   217  684b f00d               	beq @ce
   218  684d b728               	lda [a2],y
   219  684f c909               	cmp #9
   220  6851 d002               	bne @cs
   221  6853 a920               	lda #' '
   222                          @cs:
   223  6855 9720               	sta [a0],y
   224  6857 c8                 	iny
   225  6858 80ef               	bra @cl
   226                          @ce:
   227  685a a900               	lda #0
   228  685c 9720               	sta [a0],y
   229  685e c220               	+A16
   230  6860 18a528650c8528a5...	+ADD32 d3,a2
   231  686d a0d407a5289738c8...	+STD32 a2,D_INGP		; (at the end of this line)
   232  687a a73429ff00         	+GETC a5
   233  687f 8500               	sta d0
   234  6881 6402               	stz d0+2
   235  6883 20ba0f             	jsr isdigit
   236  6886 9003               	bcc @dg
   237  6888 4c3f69             	jmp @nonum
   238                          @dg:
   239                          	; the same as a line typed in
   240  688b 204205             	jsr linenum
   241  688e a500851ca502851e   	+MOV32 d0,d7
   242  6896 20610f             	jsr skipsp
   243  6899 a90003             	lda #D_CRUNCH
   244  689c a22400             	ldx #a1
   245  689f 203867             	jsr pk_lea
   246  68a2 20db10             	jsr crunch
   247  68a5 a5248518a526851a   	+MOV32 a1,d6
   248  68ad a90003             	lda #D_CRUNCH
   249  68b0 a22000             	ldx #a0
   250  68b3 203867             	jsr pk_lea
   251  68b6 38a518e5208518a5...	+SUB32 a0,d6
   252  68c3 a51ac90000d005a5...	+CMPI32 1,d6
   253  68cf d004               	bne @ins
   254  68d1 6418641a           	+CLR32 d6			; just a number: delete that line
   255                          @ins:
   256  68d5 20fe0a             	jsr edit_line
   257  68d8 20990c             	jsr clear_all
   258  68db a0d807             	ldy #D_INGN
   259  68de 209869             	jsr pk_incd
   260  68e1 a0d407b7388528c8...	+LDD32 D_INGP,a2
   261                          @eol:
   262  68ee a728               	lda [a2]			; past the line end: CR, LF or CR LF
   263  68f0 29ff00             	and #$00ff
   264  68f3 f02b               	beq @done
   265  68f5 e628d002e62a       	+INC32 a2
   266  68fb c90d00             	cmp #13
   267  68fe d010               	bne @nx
   268  6900 a728               	lda [a2]
   269  6902 29ff00             	and #$00ff
   270  6905 c90a00             	cmp #10
   271  6908 d006               	bne @nx
   272  690a e628d002e62a       	+INC32 a2
   273                          @nx:
   274  6910 a0d407a5289738c8...	+STD32 a2,D_INGP
   275  691d 4cbb67             	jmp @line
   276                          @done:
   277  6920 20a769             	jsr pk_clr
   278  6923 20d70d             	jsr pstr
   279  6926 496e676573746564...	!tx "Ingested ",0
   280  6930 a0d807b7388504c8...	+LDD32 D_INGN,d1
   281  693d 8078               	bra pk_lines
   282                          @nonum:
   283  693f 20a769             	jsr pk_clr
   284  6942 20d70d             	jsr pstr
   285  6945 4c696e652000       	!tx "Line ",0
   286  694b 64006402           	+CLR32 d0
   287  694f a0dc07b7388504c8...	+LDD32 D_INGL,d1
   288  695c 20b00e             	jsr pint
   289  695f 20d70d             	jsr pstr
   290  6962 206f662074686520...	!tx " of the text has no line number: ",0
   291  6984 a5348520a5368522   	+MOV32 a5,a0
   292  698c 20060e             	jsr puts
   293  698f 20ba0d             	jsr crlf
   294  6992 a900004c4f1c       	+ERROR E_SN
   295                          
   296                          ; the long at D_x(A6) (Y = x) plus one
   297                          pk_incd:
   298  6998 b738               	lda [a6],y
   299  699a 1a                 	inc
   300  699b 9738               	sta [a6],y
   301  699d d007               	bne @r
   302  699f c8                 	iny
   303  69a0 c8                 	iny
   304  69a1 b738               	lda [a6],y
   305  69a3 1a                 	inc
   306  69a4 9738               	sta [a6],y
   307                          @r:
   308  69a6 60                 	rts
   309                          
   310                          ; the program has changed: clear the variables, can't CONTinue
   311                          pk_clr:
   312  69a7 20990c             	jsr clear_all
   313  69aa a04000a900009738...	+CLRD32 D_CONTPTR
   314  69b6 60                 	rts
   315                          
   316                          ; print D1 (unsigned), then " lines", a new line, and back to Ready
   317                          pk_lines:
   318  69b7 64006402           	+CLR32 d0
   319  69bb 20b00e             	jsr pint
   320  69be 20d70d             	jsr pstr
   321  69c1 206c696e65730d00   	!tx " lines",13,0
   322  69c9 4c1e04             	jmp ready			; (the program has changed: anything running stops)
   323                          
   324                          ; ---------------------------------------------------------------- PACK, UNPACK
   325                          
   326                          ; a big endian long at A0 (any address) -> D0, A0 after it
   327                          getlong:
   328  69cc a00200             	ldy #2
   329  69cf b720               	lda [a0],y
   330  69d1 eb                 	xba
   331  69d2 8500               	sta d0
   332  69d4 a720               	lda [a0]
   333  69d6 eb                 	xba
   334  69d7 8502               	sta d0+2
   335  69d9 18a5206904008520...	+ADDI32 4,a0
   336  69e8 60                 	rts
   337                          ; D0 as a big endian long at A1 (any address), A1 after it. keeps D0
   338                          putlong:
   339  69e9 a502               	lda d0+2
   340  69eb eb                 	xba
   341  69ec 8724               	sta [a1]
   342  69ee a00200             	ldy #2
   343  69f1 a500               	lda d0
   344  69f3 eb                 	xba
   345  69f4 9724               	sta [a1],y
   346  69f6 18a5246904008524...	+ADDI32 4,a1
   347  6a05 60                 	rts
   348                          
   349                          ; the sum of D1 bytes at A0 -> D0 (a byte sum: the same whichever way round the words
   350                          ; and longs are). changes A0, D1
   351                          cksum:
   352  6a06 64006402           	+CLR32 d0
   353  6a0a a00000             	ldy #0
   354                          @l:
   355  6a0d a5040506           	+TST32 d1
   356  6a11 f01d               	beq @r
   357  6a13 b720               	lda [a0],y
   358  6a15 29ff00             	and #$00ff
   359  6a18 18                 	clc
   360  6a19 6500               	adc d0
   361  6a1b 8500               	sta d0
   362  6a1d 9002               	bcc @n
   363  6a1f e602               	inc d0+2
   364                          @n:
   365  6a21 c8                 	iny
   366  6a22 d002               	bne @d
   367  6a24 e622               	inc a0+2			; on to the next 64K
   368                          @d:
   369  6a26 a504d002c606c604   	+DEC32 d1
   370  6a2e 80dd               	bra @l
   371                          @r:
   372  6a30 60                 	rts
   373                          
   374                          ; print D1 as decimal, then " ($hex)"
   375                          pdechex:
   376  6a31 d406d404           	+PUSH32 d1
   377  6a35 64006402           	+CLR32 d0
   378  6a39 20b00e             	jsr pint
   379  6a3c 20d70d             	jsr pstr
   380  6a3f 20282400           	!tx " ($",0
   381  6a43 688504688506       	+POP32 d1
   382  6a49 a90100             	lda #1
   383  6a4c 202467             	jsr pk_hex
   384  6a4f a92900             	lda #')'
   385  6a52 8500               	sta d0
   386  6a54 4c1d0d             	jmp putc
   387                          
   388                          ; one line header from A0 to A1 with its words and long the other way round (A0 = A1
   389                          ; is fine): little endian <-> big endian. -> X = the length word as it was at A0, A =
   390                          ; that word swapped
   391                          pk_swl:
   392  6a57 a00400             	ldy #4
   393  6a5a b720               	lda [a0],y
   394  6a5c eb                 	xba
   395  6a5d 48                 	pha
   396  6a5e a00200             	ldy #2
   397  6a61 b720               	lda [a0],y
   398  6a63 eb                 	xba
   399  6a64 a00400             	ldy #4
   400  6a67 9724               	sta [a1],y			; (the high and low words change places too)
   401  6a69 68                 	pla
   402  6a6a a00200             	ldy #2
   403  6a6d 9724               	sta [a1],y
   404  6a6f a720               	lda [a0]
   405  6a71 aa                 	tax
   406  6a72 eb                 	xba
   407  6a73 8724               	sta [a1]
   408  6a75 60                 	rts
   409                          
   410                          ; the line headers from A0 to A1 (the text is already there), up to the zero word.
   411                          ; Carry set: A0 is little endian (PACK); clear: A0 is big endian (UNPACK). A0 ends at
   412                          ; the zero word
   413                          pk_conv:
   414  6a76 08                 	php
   415                          @l:
   416  6a77 a720               	lda [a0]
   417  6a79 f01e               	beq @d
   418  6a7b 20576a             	jsr pk_swl
   419  6a7e 28                 	plp
   420  6a7f 08                 	php
   421  6a80 9001               	bcc @a
   422  6a82 8a                 	txa
   423                          @a:
   424  6a83 48                 	pha
   425  6a84 18                 	clc
   426  6a85 6520               	adc a0
   427  6a87 8520               	sta a0
   428  6a89 9002               	bcc @b
   429  6a8b e622               	inc a0+2
   430                          @b:
   431  6a8d 68                 	pla
   432  6a8e 18                 	clc
   433  6a8f 6524               	adc a1
   434  6a91 8524               	sta a1
   435  6a93 90e2               	bcc @l
   436  6a95 e626               	inc a1+2
   437  6a97 80de               	bra @l
   438                          @d:
   439  6a99 28                 	plp
   440  6a9a 60                 	rts
   441                          
   442                          ; PACK address: the program, packed (see PACKVER) at address
   443                          st_pack:
   444  6a9b 20697f             	jsr evaladdr
   445  6a9e a5048524a5068526   	+MOV32 d1,a1			; where
   446  6aa6 20cf6a             	jsr pklen
   447                          	; it has to be in RAM, not in the stack's low memory, not in BASIC's own block
   448  6aa9 20fd65             	jsr memrange
   449  6aac d426d424           	+PUSH32 a1
   450  6ab0 20106b             	jsr packto
   451  6ab3 688514688516       	+POP32 d5
   452  6ab9 20d70d             	jsr pstr
   453  6abc 5061636b65642000   	!tx "Packed ",0
   454  6ac4 4cf766             	jmp pk_tail
   455                          pk_sig:
   456  6ac7 494d4c4250524f47   	!tx "IMLBPROG"
   457                          
   458                          ; D3.L = the program's lines' length (with the zero word), D4.L = the length of a pack of
   459                          ; them. Keeps the rest
   460                          pklen:
   461  6acf a01000b738850cc8...	+LDD32 D_PRGEND,d3
   462  6adc 18a50c6902c0850c...	+ADDI32 2-D_SIZE,d3
   463  6aeb 38a50ce538850ca5...	+SUB32 a6,d3
   464  6af8 a50c8510a50e8512   	+MOV32 d3,d4
   465  6b00 18a5106914008510...	+ADDI32 PK_HDR,d4
   466  6b0f 60                 	rts
   467                          
   468                          ; pack the program (D3 from pklen) at A1: the header, then the lines, their headers big
   469                          ; endian as the 68000 has them. Keeps D3-D7/A2-A6
   470                          packto:
   471  6b10 d426d424           	+PUSH32 a1
   472  6b14 a00600             	ldy #6
   473                          @s:
   474  6b17 b9c76a             	lda pk_sig,y
   475  6b1a 9724               	sta [a1],y
   476  6b1c 88                 	dey
   477  6b1d 88                 	dey
   478  6b1e 10f7               	bpl @s
   479  6b20 18a5246908008524...	+ADDI32 8,a1
   480  6b2f a901008500a90000...	+LDI32 PACKVER,d0
   481  6b39 20e969             	jsr putlong
   482  6b3c a50c8500a50e8502   	+MOV32 d3,d0
   483  6b44 20e969             	jsr putlong
   484  6b47 203267             	jsr pk_first
   485  6b4a a50c8504a50e8506   	+MOV32 d3,d1
   486  6b52 20066a             	jsr cksum
   487  6b55 20e969             	jsr putlong
   488  6b58 203267             	jsr pk_first			; the lines
   489  6b5b a50c8500a50e8502   	+MOV32 d3,d0
   490  6b63 20e07a             	jsr copyb
   491                          	; their headers big endian, as the 68000 has them
   492  6b66 a301               	lda 1,s
   493  6b68 8524               	sta a1
   494  6b6a a303               	lda 3,s
   495  6b6c 8526               	sta a1+2
   496  6b6e 18a5246914008524...	+ADDI32 PK_HDR,a1
   497  6b7d 203267             	jsr pk_first
   498  6b80 38                 	sec
   499  6b81 20766a             	jsr pk_conv
   500  6b84 68                 	pla
   501  6b85 68                 	pla
   502  6b86 60                 	rts
   503                          
   504                          ; UNPACK address: replace the program with the one packed at address (the variables
   505                          ; are cleared). Everything is checked before the program is touched
   506                          st_unpack:
   507  6b87 20697f             	jsr evaladdr
   508  6b8a a5048528a506852a   	+MOV32 d1,a2			; the pack
   509  6b92 a90000851ca92000...	+LDI32 X1CEND,d7		; (it can be anywhere in memory)
   510  6b9c 20b76b             	jsr unpackfrom
   511  6b9f 20d70d             	jsr pstr
   512  6ba2 556e7061636b6564...	!tx "Unpacked ",0
   513  6bac a5148504a5168506   	+MOV32 d5,d1
   514  6bb4 4cb769             	jmp pk_lines
   515                          
   516                          ; replace the program with the pack at A2, which can't go past D7 (the variables are
   517                          ; cleared, the files closed) -> D5.L = the lines. Everything is checked before the program
   518                          ; is touched: Not a packed program, Packed by another BASIC version, Out of memory
   519                          unpackfrom:
   520  6bb7 a5288500a52a8502   	+MOV32 a2,d0
   521  6bbf 18a5006914008500...	+ADDI32 PK_HDR,d0
   522  6bce a502c51ed004a500...	+CMP32 d7,d0
   523  6bd8 f002               	beq +
   524  6bda b03c               	bcs @np
   525                          +
   526  6bdc a00600             	ldy #6
   527                          @s:
   528  6bdf b728               	lda [a2],y
   529  6be1 d9c76a             	cmp pk_sig,y
   530  6be4 d032               	bne @np
   531  6be6 88                 	dey
   532  6be7 88                 	dey
   533  6be8 10f5               	bpl @s
   534  6bea a5288520a52a8522   	+MOV32 a2,a0
   535  6bf2 18a5206908008520...	+ADDI32 8,a0
   536  6c01 20cc69             	jsr getlong
   537  6c04 a502c90000d005a5...	+CMPI32 PACKVER,d0
   538  6c10 f012               	beq @v
   539  6c12 a91f004c4f1c       	+ERROR E_PV
   540                          @np:
   541  6c18 a91e004c4f1c       	+ERROR E_NP
   542                          @om:
   543  6c1e a901004c4f1c       	+ERROR E_OM
   544                          @v:
   545  6c24 20cc69             	jsr getlong
   546  6c27 a500850ca502850e   	+MOV32 d0,d3			; the lines' length
   547  6c2f 20cc69             	jsr getlong
   548  6c32 a5008510a5028512   	+MOV32 d0,d4			; their checksum
   549                          	; a sensible length that fits (with room to spare) in this block
   550  6c3a a50ec90000d005a5...	+CMPI32 LH+1+2,d3
   551  6c46 90d0               	bcc @np
   552  6c48 a50c               	lda d3
   553  6c4a 4a                 	lsr
   554  6c4b b0cb               	bcs @np
   555  6c4d a5288500a52a8502   	+MOV32 a2,d0
   556  6c55 18a5006914008500...	+ADDI32 PK_HDR,d0
   557  6c64 18a500650c8500a5...	+ADD32 d3,d0
   558  6c71 a502c51ed004a500...	+CMP32 d7,d0
   559  6c7b f002               	beq +
   560  6c7d b099               	bcs @np
   561                          +
   562  6c7f a90044             	lda #D_SIZE+1024
   563  6c82 a22000             	ldx #a0
   564  6c85 203867             	jsr pk_lea
   565  6c88 18a520650c8520a5...	+ADD32 d3,a0
   566  6c95 a00c00b7388540c8...	+LDD32 D_MEMTOP,t0
   567  6ca2 a522c542d004a520...	+CMP32 t0,a0
   568  6cac 9003               	bcc @o1
   569  6cae 4c1e6c             	jmp @om
   570                          @o1:
   571  6cb1 20e16d             	jsr pk_pkl			; A0 = the pack's lines
   572  6cb4 a50c8504a50e8506   	+MOV32 d3,d1
   573  6cbc 20066a             	jsr cksum
   574  6cbf a502c512d004a500...	+CMP32 d4,d0
   575  6cc9 f003               	beq @c1
   576  6ccb 4c186c             	jmp @np
   577                          @c1:
   578                          	; the lines: each one's length is even and big enough, the numbers go up, the
   579                          	; text ends with a zero, and the zero word comes right at the end
   580  6cce 20e16d             	jsr pk_pkl			; this line
   581  6cd1 a520852ca522852e   	+MOV32 a0,a3
   582  6cd9 18a52c650c852ca5...	+ADD32 d3,a3
   583  6ce6 38a52ce90200852c...	+SUBI32 2,a3			; where the zero word has to be
   584  6cf5 64146416           	+CLR32 d5			; lines
   585  6cf9 6418641a           	+CLR32 d6			; the next number has to be at least this
   586                          @ln:
   587  6cfd a720               	lda [a0]			; the length (big endian)
   588  6cff eb                 	xba
   589  6d00 8500               	sta d0
   590  6d02 6402               	stz d0+2
   591  6d04 a500               	lda d0				; (xba sets Z from 8 bits only)
   592  6d06 d003               	bne @nz
   593  6d08 4c946d             	jmp @end
   594                          @nz:
   595  6d0b 4a                 	lsr
   596  6d0c b072               	bcs @np2
   597  6d0e a500               	lda d0
   598  6d10 c90700             	cmp #LH+1
   599  6d13 906b               	bcc @np2
   600  6d15 a5208524a5228526   	+MOV32 a0,a1
   601  6d1d 18a52465008524a5...	+ADD32 d0,a1			; the next line
   602  6d2a a526c52ed004a524...	+CMP32 a3,a1
   603  6d34 f002               	beq @in
   604  6d36 b048               	bcs @np2
   605                          @in:
   606  6d38 a00200             	ldy #2				; the number (big endian)
   607  6d3b b720               	lda [a0],y
   608  6d3d eb                 	xba
   609  6d3e 8506               	sta d1+2
   610  6d40 a00400             	ldy #4
   611  6d43 b720               	lda [a0],y
   612  6d45 eb                 	xba
   613  6d46 8504               	sta d1
   614  6d48 a506c9ffffd005a5...	+CMPI32 DIRECT,d1
   615  6d54 b02a               	bcs @np2
   616  6d56 a506c51ad004a504...	+CMP32 d6,d1
   617  6d60 901e               	bcc @np2
   618  6d62 a5048518a506851a   	+MOV32 d1,d6
   619  6d6a e618d002e61a       	+INC32 d6
   620  6d70 a400               	ldy d0				; the text's zero (or the padding after it)
   621  6d72 88                 	dey
   622  6d73 88                 	dey
   623  6d74 b720               	lda [a0],y
   624  6d76 8900ff             	bit #$ff00
   625  6d79 f008               	beq @zok
   626  6d7b 89ff00             	bit #$00ff
   627  6d7e f003               	beq @zok
   628                          @np2:
   629  6d80 4c186c             	jmp @np
   630                          @zok:
   631  6d83 e614d002e616       	+INC32 d5
   632  6d89 a5248520a5268522   	+MOV32 a1,a0
   633  6d91 4cfd6c             	jmp @ln
   634                          @end:
   635  6d94 a522c52ed004a520...	+CMP32 a3,a0
   636  6d9e d0e0               	bne @np2
   637                          	; all good: in it goes
   638  6da0 d416d414           	+PUSH32 d5
   639  6da4 20e16d             	jsr pk_pkl
   640  6da7 a90040             	lda #D_SIZE
   641  6daa a22400             	ldx #a1
   642  6dad 203867             	jsr pk_lea
   643  6db0 a50c8500a50e8502   	+MOV32 d3,d0
   644  6db8 201e58             	jsr movebytes
   645  6dbb 203267             	jsr pk_first			; the headers little endian
   646  6dbe a5208524a5228526   	+MOV32 a0,a1
   647  6dc6 18                 	clc
   648  6dc7 20766a             	jsr pk_conv
   649  6dca a01000a5209738c8...	+STD32 a0,D_PRGEND		; (the zero word)
   650  6dd7 20a769             	jsr pk_clr
   651  6dda 688514688516       	+POP32 d5
   652  6de0 60                 	rts
   653                          
   654                          ; A0 = the pack's lines (A2 + PK_HDR)
   655                          pk_pkl:
   656  6de1 a5288520a52a8522   	+MOV32 a2,a0
   657  6de9 18a5206914008520...	+ADDI32 PK_HDR,a0
   658  6df8 60                 	rts
   659                          
   660                          ; ---------------------------------------------------------------- big ellipses
   661                          
   662                          ; FACC (or FARG) = ((the long at X) op (the long at Y)) / 2, op: carry clear +, set -;
   663                          ; then stored at D_xxx(A6), A = xxx
   664                          pk_eh:
   665  6df9 48                 	pha
   666  6dfa 08                 	php
   667  6dfb 5a                 	phy
   668  6dfc 20206e             	jsr pk_ldx
   669  6dff 200b71             	jsr bf_ldi
   670  6e02 fa                 	plx
   671  6e03 20206e             	jsr pk_ldx
   672  6e06 201071             	jsr bf_argi
   673  6e09 a20400             	ldx #FP_ADD-FP_INIT
   674  6e0c 28                 	plp
   675  6e0d 9001               	bcc @a
   676  6e0f e8                 	inx				; FP_SUB
   677                          @a:
   678  6e10 206071             	jsr pk_fx
   679  6e13 205471             	jsr bf_half
   680  6e16 68                 	pla
   681  6e17 a22c00             	ldx #a3
   682  6e1a 203867             	jsr pk_lea
   683  6e1d 4c3c71             	jmp bf_st
   684                          
   685                          ; D1 = the pseudo register at X
   686                          pk_ldx:
   687  6e20 b500               	lda 0,x
   688  6e22 8504               	sta d1
   689  6e24 b502               	lda 2,x
   690  6e26 8506               	sta d1+2
   691  6e28 60                 	rts
   692                          
   693                          ; A1-A4 = the four D_E.. addresses from pk_etab+Y (Y = 0 rows, 8 columns)
   694                          pk_ld4:
   695  6e29 a22400             	ldx #a1
   696                          @l:
   697  6e2c b93e6e             	lda pk_etab,y
   698  6e2f 203867             	jsr pk_lea
   699  6e32 c8                 	iny
   700  6e33 c8                 	iny
   701  6e34 e8                 	inx
   702  6e35 e8                 	inx
   703  6e36 e8                 	inx
   704  6e37 e8                 	inx
   705  6e38 e03400             	cpx #a1+16
   706  6e3b d0ef               	bne @l
   707  6e3d 60                 	rts
   708                          pk_etab:
   709  6e3e a007b8079407ac07   	!word D_ECY, D_EB, D_ECX, D_EA	; rows
   710  6e46 9407ac07a007b807   	!word D_ECX, D_EA, D_ECY, D_EB	; columns
   711                          
   712                          ; is the loop over: the pseudo register at X (not negative) >= A (the screen size), or
   713                          ; greater than D0 (signed)? carry set if so
   714                          pk_lim:
   715  6e4e 8540               	sta t0
   716  6e50 b502               	lda 2,x
   717  6e52 d016               	bne @y
   718  6e54 b500               	lda 0,x
   719  6e56 c540               	cmp t0
   720  6e58 b010               	bcs @y
   721  6e5a 38                 	sec
   722  6e5b a500               	lda d0
   723  6e5d f500               	sbc 0,x
   724  6e5f a502               	lda d0+2
   725  6e61 f502               	sbc 2,x
   726  6e63 5003               	bvc @v
   727  6e65 490080             	eor #$8000
   728                          @v:
   729  6e68 0a                 	asl				; carry = the sign of D0 - it
   730  6e69 60                 	rts
   731                          @y:
   732  6e6a 38                 	sec
   733  6e6b 60                 	rts
   734                          
   735                          ; an ellipse in the rectangle D2-D5 (in order) more than 512 pixels across: worked out a
   736                          ; row (and, for the outline, a column) at a time on the screen, with floats. D6 = fill
   737                          ; (stack, after the pushes: D2 at 1,s, D3 5, D4 9, D5 13, D6 17, D7 21)
   738                          bigellipse:
   739  6e6c a50ac512d004a508...	+CMP32 d4,d2
   740  6e76 d003               	bne @w
   741  6e78 4cba44             	jmp dline			; no width: a line (D4 = D2 already)
   742                          @w:
   743  6e7b a50ec516d004a50c...	+CMP32 d5,d3
   744  6e85 d003               	bne @h
   745  6e87 4c0e44             	jmp hline			; no height
   746                          @h:
   747  6e8a d41ed41c           	+PUSH32 d7
   748  6e8e d41ad418           	+PUSH32 d6
   749  6e92 d416d414           	+PUSH32 d5
   750  6e96 d412d410           	+PUSH32 d4
   751  6e9a d40ed40c           	+PUSH32 d3
   752  6e9e d40ad408           	+PUSH32 d2
   753                          	; the middle and the half sizes
   754  6ea2 a20800             	ldx #d2
   755  6ea5 a01000             	ldy #d4
   756  6ea8 a99407             	lda #D_ECX
   757  6eab 18                 	clc
   758  6eac 20f96d             	jsr pk_eh
   759  6eaf a21000             	ldx #d4
   760  6eb2 a00800             	ldy #d2
   761  6eb5 a9ac07             	lda #D_EA
   762  6eb8 38                 	sec
   763  6eb9 20f96d             	jsr pk_eh
   764  6ebc a20c00             	ldx #d3
   765  6ebf a01400             	ldy #d5
   766  6ec2 a9a007             	lda #D_ECY
   767  6ec5 18                 	clc
   768  6ec6 20f96d             	jsr pk_eh
   769  6ec9 a21400             	ldx #d5
   770  6ecc a00c00             	ldy #d3
   771  6ecf a9b807             	lda #D_EB
   772  6ed2 38                 	sec
   773  6ed3 20f96d             	jsr pk_eh
   774                          	; the rows on the screen: x = middle +- a * sqrt(1 - ((y - middle) / b)^2)
   775  6ed6 a305               	lda 5,s
   776  6ed8 850c               	sta d3
   777  6eda a307               	lda 7,s
   778  6edc 850e               	sta d3+2
   779  6ede 1004               	bpl @rl
   780  6ee0 640c640e           	+CLR32 d3
   781                          @rl:
   782  6ee4 a30d               	lda 13,s
   783  6ee6 8500               	sta d0
   784  6ee8 a30f               	lda 15,s
   785  6eea 8502               	sta d0+2
   786  6eec a0e601b738         	+LDD D_GH
   787  6ef1 a20c00             	ldx #d3
   788  6ef4 204e6e             	jsr pk_lim
   789  6ef7 b044               	bcs @rd
   790  6ef9 a50c8504a50e8506   	+MOV32 d3,d1
   791  6f01 a00000             	ldy #0
   792  6f04 20296e             	jsr pk_ld4
   793  6f07 20d66f             	jsr bf_span			; -> D2, D4 (or N set: no span)
   794  6f0a 3029               	bmi @rn
   795  6f0c a315               	lda 21,s			; the color
   796  6f0e 851c               	sta d7
   797  6f10 a317               	lda 23,s
   798  6f12 851e               	sta d7+2
   799  6f14 a311               	lda 17,s			; fill?
   800  6f16 0313               	ora 19,s
   801  6f18 d018               	bne @rf
   802  6f1a 207943             	jsr pset
   803  6f1d a508               	lda d2				; exg d2,d4
   804  6f1f a610               	ldx d4
   805  6f21 8510               	sta d4
   806  6f23 8608               	stx d2
   807  6f25 a50a               	lda d2+2
   808  6f27 a612               	ldx d4+2
   809  6f29 8512               	sta d4+2
   810  6f2b 860a               	stx d2+2
   811  6f2d 207943             	jsr pset
   812  6f30 8003               	bra @rn
   813                          @rf:
   814  6f32 200e44             	jsr hline
   815                          @rn:
   816  6f35 e60cd002e60e       	+INC32 d3
   817  6f3b 80a7               	bra @rl
   818                          @rd:
   819  6f3d a311               	lda 17,s
   820  6f3f 0313               	ora 19,s
   821  6f41 d06e               	bne @done
   822                          	; the outline needs the columns too (where it's steep, rows leave gaps)
   823  6f43 a301               	lda 1,s
   824  6f45 8508               	sta d2
   825  6f47 a303               	lda 3,s
   826  6f49 850a               	sta d2+2
   827  6f4b 1004               	bpl @cl
   828  6f4d 6408640a           	+CLR32 d2
   829                          @cl:
   830  6f51 a309               	lda 9,s
   831  6f53 8500               	sta d0
   832  6f55 a30b               	lda 11,s
   833  6f57 8502               	sta d0+2
   834  6f59 a0e401b738         	+LDD D_GW
   835  6f5e a20800             	ldx #d2
   836  6f61 204e6e             	jsr pk_lim
   837  6f64 b04b               	bcs @done
   838  6f66 a5088504a50a8506   	+MOV32 d2,d1
   839  6f6e d40ad408           	+PUSH32 d2
   840  6f72 a00800             	ldy #8
   841  6f75 20296e             	jsr pk_ld4
   842  6f78 20d66f             	jsr bf_span			; -> D2, D4: the top and bottom
   843  6f7b 3026               	bmi @cn
   844  6f7d a508850ca50a850e   	+MOV32 d2,d3
   845  6f85 a301               	lda 1,s
   846  6f87 8508               	sta d2
   847  6f89 a303               	lda 3,s
   848  6f8b 850a               	sta d2+2
   849  6f8d a319               	lda 25,s
   850  6f8f 851c               	sta d7
   851  6f91 a31b               	lda 27,s
   852  6f93 851e               	sta d7+2
   853  6f95 207943             	jsr pset
   854  6f98 a510850ca512850e   	+MOV32 d4,d3
   855  6fa0 207943             	jsr pset
   856                          @cn:
   857  6fa3 68850868850a       	+POP32 d2
   858  6fa9 e608d002e60a       	+INC32 d2
   859  6faf 80a0               	bra @cl
   860                          @done:
   861  6fb1 68850868850a       	+POP32 d2
   862  6fb7 68850c68850e       	+POP32 d3
   863  6fbd 688510688512       	+POP32 d4
   864  6fc3 688514688516       	+POP32 d5
   865  6fc9 68851868851a       	+POP32 d6
   866  6fcf 68851c68851e       	+POP32 d7
   867  6fd5 60                 	rts
   868                          
   869                          ; for row (or column) D1 of an ellipse with middle (A1) and half size (A2) that way,
   870                          ; and middle (A3) and half size (A4) the other way: the two ends of the span across it
   871                          ; -> D2, D4 (clamped to -1..32767). N set (D0 = -1) if it doesn't reach that row. keeps
   872                          ; D3, D5-D7, A1-A4
   873                          bf_span:
   874  6fd6 d42ed42c           	+PUSH32 a3			; the other middle
   875  6fda 200b71             	jsr bf_ldi			; ((D1 - middle) / half) ^ 2
   876  6fdd a5248520a5268522   	+MOV32 a1,a0
   877  6fe5 202471             	jsr bf_arg
   878  6fe8 a20500             	ldx #FP_SUB-FP_INIT
   879  6feb 206071             	jsr pk_fx
   880  6fee a5288520a52a8522   	+MOV32 a2,a0
   881  6ff6 202471             	jsr bf_arg
   882  6ff9 a20300             	ldx #FP_DIV-FP_INIT
   883  6ffc 206071             	jsr pk_fx
   884  6fff a9e0fc8520a91b00...	+LDI32 FPACC,a0
   885  7009 202471             	jsr bf_arg
   886  700c a20200             	ldx #FP_MUL-FP_INIT
   887  700f 206071             	jsr pk_fx
   888  7012 20ec70             	jsr pk_stet
   889  7015 a92100             	lda #X+1			; 1 - that
   890  7018 a20000             	ldx #0
   891  701b 206371             	jsr pk_fv
   892  701e 20f770             	jsr pk_aret
   893  7021 a20500             	ldx #FP_SUB-FP_INIT
   894  7024 206071             	jsr pk_fx
   895  7027 a21300             	ldx #FP_CLASS-FP_INIT
   896  702a 206071             	jsr pk_fx
   897  702d e220               	+A8
   898  702f afbffc1b           	lda FPCOND
   899  7033 c220               	+A16
   900  7035 290200             	and #2
   901  7038 d047               	bne @none			; negative: the ellipse doesn't reach this far
   902  703a a92100             	lda #X+1			; sqrt * the other half: how far either side
   903  703d a21200             	ldx #FP_FUNC-FP_INIT
   904  7040 206371             	jsr pk_fv
   905  7043 a5308520a5328522   	+MOV32 a4,a0
   906  704b 202471             	jsr bf_arg
   907  704e a20200             	ldx #FP_MUL-FP_INIT
   908  7051 206071             	jsr pk_fx
   909  7054 20ec70             	jsr pk_stet
   910  7057 a20500             	ldx #FP_SUB-FP_INIT		; other middle - that
   911  705a 209570             	jsr pk_end
   912  705d a5048508a506850a   	+MOV32 d1,d2
   913  7065 a20400             	ldx #FP_ADD-FP_INIT		; other middle + that
   914  7068 209570             	jsr pk_end
   915  706b a5048510a5068512   	+MOV32 d1,d4
   916  7073 68852c68852e       	+POP32 a3
   917  7079 64006402           	+CLR32 d0
   918  707d a90000             	lda #0
   919  7080 60                 	rts
   920                          @none:
   921  7081 68852c68852e       	+POP32 a3
   922  7087 a9ffff8500a9ffff...	+LDI32 -1,d0
   923  7091 a9ffff             	lda #$ffff
   924  7094 60                 	rts
   925                          
   926                          ; (bf_span) FACC = the other middle (pushed by bf_span) op D_ET (X = op) -> D1
   927                          pk_end:
   928  7095 da                 	phx
   929  7096 a305               	lda 5,s
   930  7098 8520               	sta a0
   931  709a a307               	lda 7,s
   932  709c 8522               	sta a0+2
   933  709e a9e0fc852ca91b00...	+LDI32 FPACC,a3
   934  70a8 204e73             	jsr fcopy
   935  70ab 20f770             	jsr pk_aret
   936  70ae fa                 	plx
   937  70af 206071             	jsr pk_fx
   938                          	; fall into bf_int
   939                          
   940                          ; FACC rounded -> D1, clamped to -1..32767 (off the screen either way)
   941                          bf_int:
   942  70b2 a92700             	lda #X+7
   943  70b5 a21200             	ldx #FP_FUNC-FP_INIT
   944  70b8 206371             	jsr pk_fv
   945  70bb a21400             	ldx #FP_ISAVEC-FP_INIT
   946  70be 206071             	jsr pk_fx
   947  70c1 20e773             	jsr rdfpint
   948  70c4 a502               	lda d0+2
   949  70c6 300e               	bmi @neg
   950  70c8 0500               	ora d0
   951  70ca 0506               	ora d1+2
   952  70cc d013               	bne @big
   953  70ce a504               	lda d1
   954  70d0 c90080             	cmp #32768
   955  70d3 b00c               	bcs @big
   956  70d5 60                 	rts
   957                          @neg:
   958  70d6 a9ffff8504a9ffff...	+LDI32 -1,d1
   959  70e0 60                 	rts
   960                          @big:
   961  70e1 a9ff7f8504a90000...	+LDI32 32767,d1
   962  70eb 60                 	rts
   963                          
   964                          ; D_ET(A6) = FACC; FARG = D_ET(A6)
   965                          pk_stet:
   966  70ec a9c407             	lda #D_ET
   967  70ef a22c00             	ldx #a3
   968  70f2 203867             	jsr pk_lea
   969  70f5 8045               	bra bf_st
   970                          pk_aret:
   971  70f7 a9c407             	lda #D_ET
   972  70fa a22000             	ldx #a0
   973  70fd 203867             	jsr pk_lea
   974  7100 8022               	bra bf_arg
   975                          
   976                          ; A = the sign of D1 as a word ($0000 or $ffff)
   977                          pk_sgn:
   978  7102 a90000             	lda #0
   979  7105 a606               	ldx d1+2
   980  7107 1001               	bpl @r
   981  7109 3a                 	dec
   982                          @r:
   983  710a 60                 	rts
   984                          
   985                          ; D1 (32 bits, signed) -> FACC / FARG (D0 = its sign; keeps D1)
   986                          bf_ldi:
   987  710b a92000             	lda #X
   988  710e 8003               	bra pk_ild
   989                          bf_argi:
   990  7110 a96000             	lda #XA
   991                          pk_ild:
   992  7113 48                 	pha
   993  7114 200271             	jsr pk_sgn
   994  7117 8500               	sta d0
   995  7119 8502               	sta d0+2
   996  711b 20ce73             	jsr wrfpint
   997  711e 68                 	pla
   998  711f a20700             	ldx #FP_ILOAD-FP_INIT
   999  7122 803f               	bra pk_fv
  1000                          ; FARG = the float at A0
  1001                          bf_arg:
  1002  7124 d42ed42c           	+PUSH32 a3
  1003  7128 a9f0fc852ca91b00...	+LDI32 FPARG,a3
  1004  7132 204e73             	jsr fcopy
  1005  7135 68852c68852e       	+POP32 a3
  1006  713b 60                 	rts
  1007                          ; the float at A3 = FACC
  1008                          bf_st:
  1009  713c d422d420           	+PUSH32 a0
  1010  7140 a9e0fc8520a91b00...	+LDI32 FPACC,a0
  1011  714a 204e73             	jsr fcopy
  1012  714d 688520688522       	+POP32 a0
  1013  7153 60                 	rts
  1014                          ; FACC = FACC / 2
  1015                          bf_half:
  1016  7154 a96200             	lda #XA+2
  1017  7157 a20000             	ldx #0
  1018  715a 206371             	jsr pk_fv
  1019  715d a20300             	ldx #FP_DIV-FP_INIT
  1020                          	; fall into pk_fx
  1021                          
  1022                          ; an FP command: A (8 bits) to FP_INIT+X; pk_fx sends X (FACC, 80 bit)
  1023                          pk_fx:
  1024  7160 a92000             	lda #X
  1025                          pk_fv:
  1026  7163 e220               	+A8
  1027  7165 9f40fc1b           	sta FP_INIT,x
  1028  7169 c220               	+A16
  1029  716b 60                 	rts
  1030                          
  1031                          
  1032                          ; ---------------------------------------------------------------- DRAWTEXT, TEXTWIDTH
  1033                          
  1034                          ; A1 = the glyph in "font" of character A (not in the font: the box)
  1035                          pk_glyph:
  1036  716c 38                 	sec
  1037  716d e92000             	sbc #32
  1038  7170 9005               	bcc @box
  1039  7172 c95f00             	cmp #95
  1040  7175 9003               	bcc @g
  1041                          @box:
  1042  7177 a95f00             	lda #95
  1043                          @g:
  1044  717a 8524               	sta a1				; * 10
  1045  717c 0a                 	asl
  1046  717d 0a                 	asl
  1047  717e 6524               	adc a1
  1048  7180 0a                 	asl
  1049  7181 18                 	clc
  1050  7182 6900e6             	adc #font & $ffff
  1051  7185 8524               	sta a1
  1052  7187 a91c00             	lda #(font >> 16) & $ffff
  1053  718a 690000             	adc #0
  1054  718d 8526               	sta a1+2
  1055  718f 60                 	rts
  1056                          
  1057                          ; a whole number (32 bits) to the long at D_xxx(A6), A = xxx
  1058                          pk_crd:
  1059  7190 48                 	pha
  1060  7191 20547f             	jsr evalint
  1061  7194 200271             	jsr pk_sgn
  1062  7197 c500               	cmp d0
  1063  7199 d010               	bne @fc
  1064  719b c502               	cmp d0+2
  1065  719d d00c               	bne @fc
  1066  719f 7a                 	ply
  1067  71a0 a504               	lda d1
  1068  71a2 9738               	sta [a6],y
  1069  71a4 c8                 	iny
  1070  71a5 c8                 	iny
  1071  71a6 a506               	lda d1+2
  1072  71a8 9738               	sta [a6],y
  1073  71aa 60                 	rts
  1074                          @fc:
  1075  71ab 4c6e80             	jmp fcerr
  1076                          
  1077                          ; D0 = the next character (peek): A = it, 8 bits
  1078                          pk_peek:
  1079  71ae 20740f             	jsr peek
  1080  71b1 a500               	lda d0
  1081  71b3 29ff00             	and #$00ff
  1082  71b6 60                 	rts
  1083                          
  1084                          ; DRAWTEXT(x, y, text$ [, color]): text in BASIC's font (see "font" at the end), the top
  1085                          ; left corner of the first letter at (x, y), in GRCOLOR or the color given. Only the
  1086                          ; letters' pixels are drawn; anything off the screen is left out
  1087                          st_drawtext:
  1088  71b7 f40000             	pea 0				; parentheses?
  1089  71ba 20ae71             	jsr pk_peek
  1090  71bd c92800             	cmp #'('
  1091  71c0 d00b               	bne @a
  1092  71c2 e634d002e636       	+INC32 a5
  1093  71c8 a90100             	lda #1
  1094  71cb 8301               	sta 1,s
  1095                          @a:
  1096  71cd a9c001             	lda #D_GARG
  1097  71d0 209071             	jsr pk_crd
  1098  71d3 a92c00850020850f   	+EXPECT ','
  1099  71db a9c401             	lda #D_GARG+4
  1100  71de 209071             	jsr pk_crd
  1101  71e1 a92c00850020850f   	+EXPECT ','
  1102  71e9 20437f             	jsr evalstr
  1103  71ec a08600             	ldy #D_VA+6			; the text: pointer, then length (on top)
  1104  71ef b738               	lda [a6],y
  1105  71f1 48                 	pha
  1106  71f2 a08400             	ldy #D_VA+4
  1107  71f5 b738               	lda [a6],y
  1108  71f7 48                 	pha
  1109  71f8 a08a00             	ldy #D_VA+10
  1110  71fb b738               	lda [a6],y
  1111  71fd 48                 	pha
  1112  71fe a08800             	ldy #D_VA+8
  1113  7201 b738               	lda [a6],y
  1114  7203 48                 	pha
  1115  7204 a90200             	lda #2
  1116  7207 a0e0019738         	+STD D_GCNT
  1117  720c 20ae71             	jsr pk_peek
  1118  720f c92c00             	cmp #','
  1119  7212 d014               	bne @nc
  1120  7214 e634d002e636       	+INC32 a5
  1121  721a a9c801             	lda #D_GARG+8
  1122  721d 209071             	jsr pk_crd
  1123  7220 a90300             	lda #3
  1124  7223 a0e0019738         	+STD D_GCNT
  1125                          @nc:
  1126  7228 a309               	lda 9,s
  1127  722a f008               	beq @np
  1128  722c a92900850020850f   	+EXPECT ')'
  1129                          @np:
  1130  7234 204142             	jsr gsetup			; (not a graphics mode: Illegal function call)
  1131  7237 a90200             	lda #2
  1132  723a 8500               	sta d0
  1133  723c 6402               	stz d0+2
  1134  723e 200443             	jsr gcolor			; -> D7
  1135  7241 688510688512       	+POP32 d4			; characters
  1136  7247 68852868852a       	+POP32 a2
  1137  724d 68                 	pla
  1138  724e a0c001b7388514c8...	+LDD32 D_GARG,d5		; x
  1139  725b a0c401b7388518c8...	+LDD32 D_GARG+4,d6		; y
  1140                          @ch:
  1141  7268 a5100512           	+TST32 d4
  1142  726c f07f               	beq @r
  1143  726e a510d002c612c610   	+DEC32 d4
  1144  7276 a728               	lda [a2]
  1145  7278 29ff00             	and #$00ff
  1146  727b e628d002e62a       	+INC32 a2
  1147  7281 206c71             	jsr pk_glyph
  1148  7284 a724               	lda [a1]			; its width
  1149  7286 29ff00             	and #$00ff
  1150  7289 48                 	pha
  1151  728a e624d002e626       	+INC32 a1
  1152  7290 a518850ca51a850e   	+MOV32 d6,d3			; row by row
  1153  7298 a90800             	lda #8
  1154  729b 8530               	sta a4
  1155                          @row:
  1156  729d a724               	lda [a1]
  1157  729f 29ff00             	and #$00ff
  1158  72a2 852c               	sta a3
  1159  72a4 e624d002e626       	+INC32 a1
  1160  72aa a52c               	lda a3
  1161  72ac f025               	beq @rn				; nothing on this row
  1162  72ae a5148508a516850a   	+MOV32 d5,d2
  1163                          @col:
  1164  72b6 a508               	lda d2
  1165  72b8 38                 	sec
  1166  72b9 e514               	sbc d5
  1167  72bb c301               	cmp 1,s
  1168  72bd b014               	bcs @rn
  1169  72bf 062c               	asl a3				; bit 7 is the left pixel
  1170  72c1 a52c               	lda a3
  1171  72c3 890001             	bit #$0100
  1172  72c6 f003               	beq @cn
  1173  72c8 207943             	jsr pset
  1174                          @cn:
  1175  72cb e608d002e60a       	+INC32 d2
  1176  72d1 80e3               	bra @col
  1177                          @rn:
  1178  72d3 e60cd002e60e       	+INC32 d3
  1179  72d9 c630               	dec a4
  1180  72db 10c0               	bpl @row
  1181  72dd 68                 	pla
  1182  72de 38                 	sec				; on to the next letter, a pixel further
  1183  72df 6514               	adc d5
  1184  72e1 8514               	sta d5
  1185  72e3 a516               	lda d5+2
  1186  72e5 690000             	adc #0
  1187  72e8 8516               	sta d5+2
  1188  72ea 4c6872             	jmp @ch
  1189                          @r:
  1190  72ed 60                 	rts
  1191                          
  1192                          ; TEXTWIDTH(text$): how many pixels wide DRAWTEXT draws it (the letters and the 1 pixel
  1193                          ; gaps between them; 0 for "")
  1194                          fn_textwidth:
  1195  72ee 20d77f             	jsr pstrarg
  1196  72f1 a08400b7388528c8...	+LDD32 D_VA+4,a2
  1197  72fe a08800b7388510c8...	+LDD32 D_VA+8,d4
  1198  730b 64046406           	+CLR32 d1			; the width
  1199  730f a5100512           	+TST32 d4
  1200  7313 f032               	beq @r
  1201                          @l:
  1202  7315 a728               	lda [a2]
  1203  7317 29ff00             	and #$00ff
  1204  731a e628d002e62a       	+INC32 a2
  1205  7320 206c71             	jsr pk_glyph
  1206  7323 a724               	lda [a1]
  1207  7325 29ff00             	and #$00ff
  1208  7328 38                 	sec				; and the gap after it
  1209  7329 6504               	adc d1
  1210  732b 8504               	sta d1
  1211  732d 9002               	bcc @n
  1212  732f e606               	inc d1+2
  1213                          @n:
  1214  7331 a510d002c612c610   	+DEC32 d4
  1215  7339 a5100512           	+TST32 d4
  1216  733d d0d6               	bne @l
  1217  733f a504d002c606c604   	+DEC32 d1			; (no gap after the last one)
  1218                          @r:
  1219  7347 64006402           	+CLR32 d0
  1220  734b 4ceb7f             	jmp setint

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
    29  734e a00800             	ldy #8
    30  7351 b720               -	lda [a0],y
    31  7353 972c               	sta [a3],y
    32  7355 88                 	dey
    33  7356 88                 	dey
    34  7357 10f8               	bpl -
    35  7359 60                 	rts
    36                          
    37                          ; FPACC = the 10 bytes at D_VA+4 / at A0+4; and back. They keep the pseudo registers
    38                          nm_vain:
    39  735a 208e73             	jsr nm_pva
    40                          nm_fin:
    41  735d a00000             	ldy #0
    42  7360 bb                 -	tyx
    43  7361 b780               	lda [nm_p],y
    44  7363 9fe0fc1b           	sta FPACC,x
    45  7367 c8                 	iny
    46  7368 c8                 	iny
    47  7369 c00a00             	cpy #10
    48  736c d0f2               	bne -
    49  736e 60                 	rts
    50                          nm_a0in:
    51  736f 209e73             	jsr nm_pa0
    52  7372 80e9               	bra nm_fin
    53                          nm_vaout:
    54  7374 208e73             	jsr nm_pva
    55  7377 8003               	bra nm_fout
    56                          nm_a0out:
    57  7379 209e73             	jsr nm_pa0
    58                          nm_fout:
    59  737c a00000             	ldy #0
    60  737f bb                 -	tyx
    61  7380 bfe0fc1b           	lda FPACC,x
    62  7384 9780               	sta [nm_p],y
    63  7386 c8                 	iny
    64  7387 c8                 	iny
    65  7388 c00a00             	cpy #10
    66  738b d0f2               	bne -
    67  738d 60                 	rts
    68                          nm_pva:
    69  738e 18a5386984008580...	+LEAD D_VA+4,nm_p
    70  739d 60                 	rts
    71                          nm_pa0:
    72  739e 18                 	clc
    73  739f a520               	lda a0
    74  73a1 690400             	adc #4
    75  73a4 8580               	sta nm_p
    76  73a6 a522               	lda a0+2
    77  73a8 690000             	adc #0
    78  73ab 8582               	sta nm_p+2
    79  73ad 60                 	rts
    80                          
    81                          ; FP_CLASS on FACC -> A = FPCOND
    82                          nm_class:
    83  73ae e220               	+A8
    84  73b0 a920               	lda #X
    85  73b2 8f53fc1b           	sta FP_CLASS
    86  73b6 afbffc1b           	lda FPCOND
    87  73ba c220               	+A16
    88  73bc 29ff00             	and #$00ff
    89  73bf 60                 	rts
    90                          
    91                          ; FACC after an operation: infinite -> Overflow, not a number -> Illegal function call
    92                          fcheck:
    93  73c0 20ae73             	jsr nm_class
    94  73c3 892000             	bit #$20
    95  73c6 d038               	bne nm_ov
    96  73c8 891000             	bit #$10
    97  73cb d039               	bne nm_fc
    98  73cd 60                 	rts
    99                          
   100                          ; D0:D1 to FPINT (little endian). keeps all registers
   101                          wrfpint:
   102  73ce a504               	lda d1
   103  73d0 8fd8fc1b           	sta FPINT
   104  73d4 a506               	lda d1+2
   105  73d6 8fdafc1b           	sta FPINT+2
   106  73da a500               	lda d0
   107  73dc 8fdcfc1b           	sta FPINT+4
   108  73e0 a502               	lda d0+2
   109  73e2 8fdefc1b           	sta FPINT+6
   110  73e6 60                 	rts
   111                          
   112                          ; FPINT -> D0:D1
   113                          rdfpint:
   114  73e7 afd8fc1b           	lda FPINT
   115  73eb 8504               	sta d1
   116  73ed afdafc1b           	lda FPINT+2
   117  73f1 8506               	sta d1+2
   118  73f3 afdcfc1b           	lda FPINT+4
   119  73f7 8500               	sta d0
   120  73f9 afdefc1b           	lda FPINT+6
   121  73fd 8502               	sta d0+2
   122  73ff 60                 	rts
   123                          
   124                          nm_ov:
   125  7400 a904004c4f1c       	+ERROR E_OV
   126                          nm_fc:
   127  7406 a906004c4f1c       	+ERROR E_FC
   128                          nm_tm:
   129  740c a903004c4f1c       	+ERROR E_TM
   130                          nm_om:
   131  7412 a901004c4f1c       	+ERROR E_OM
   132                          nm_ls:
   133  7418 a90c004c4f1c       	+ERROR E_LS
   134                          
   135                          ; the value at A0 to an integer (floats are rounded), in place -> D0:D1. keeps A0-A2
   136                          toint:
   137  741e a720               	lda [a0]
   138  7420 c90100             	cmp #T_INT
   139  7423 d014               	bne @f
   140  7425 a00400             	ldy #4				; D0:D1 = the 8 bytes at A0+4 (high long first)
   141  7428 a20000             	ldx #0
   142  742b b720               -	lda [a0],y
   143  742d 9500               	sta d0,x
   144  742f c8                 	iny
   145  7430 c8                 	iny
   146  7431 e8                 	inx
   147  7432 e8                 	inx
   148  7433 e00800             	cpx #8
   149  7436 d0f3               	bne -
   150  7438 60                 	rts
   151                          @f:
   152  7439 c90200             	cmp #T_FLT
   153  743c d0ce               	bne nm_tm
   154  743e 206f73             	jsr nm_a0in
   155  7441 e220               	+A8
   156  7443 a927               	lda #X+7			; round
   157  7445 8f52fc1b           	sta FP_FUNC
   158  7449 a920               	lda #X
   159  744b 8f54fc1b           	sta FP_ISAVEC
   160  744f afbffc1b           	lda FPCOND
   161  7453 c220               	+A16
   162  7455 292000             	and #$20
   163  7458 d0a6               	bne nm_ov
   164  745a 20e773             	jsr rdfpint
   165  745d a90100             	lda #T_INT
   166  7460 8720               	sta [a0]
   167  7462 a00400             	ldy #4
   168  7465 a20000             	ldx #0
   169  7468 b500               -	lda d0,x
   170  746a 9720               	sta [a0],y
   171  746c c8                 	iny
   172  746d c8                 	iny
   173  746e e8                 	inx
   174  746f e8                 	inx
   175  7470 e00800             	cpx #8
   176  7473 d0f3               	bne -
   177  7475 60                 	rts
   178                          
   179                          ; the value at A0 to a float, in place. keeps A0-A2 (and all the others)
   180                          toflt:
   181  7476 a720               	lda [a0]
   182  7478 c90200             	cmp #T_FLT
   183  747b f03b               	beq @r
   184  747d c90100             	cmp #T_INT
   185  7480 d08a               	bne nm_tm
   186  7482 a00800             	ldy #8				; FPINT = the low long, then the high long
   187  7485 b720               	lda [a0],y
   188  7487 8fd8fc1b           	sta FPINT
   189  748b a00a00             	ldy #10
   190  748e b720               	lda [a0],y
   191  7490 8fdafc1b           	sta FPINT+2
   192  7494 a00400             	ldy #4
   193  7497 b720               	lda [a0],y
   194  7499 8fdcfc1b           	sta FPINT+4
   195  749d a00600             	ldy #6
   196  74a0 b720               	lda [a0],y
   197  74a2 8fdefc1b           	sta FPINT+6
   198  74a6 e220               	+A8
   199  74a8 a920               	lda #X
   200  74aa 8f47fc1b           	sta FP_ILOAD
   201  74ae c220               	+A16
   202  74b0 a90200             	lda #T_FLT
   203  74b3 8720               	sta [a0]
   204  74b5 207973             	jsr nm_a0out
   205                          @r:
   206  74b8 60                 	rts
   207                          
   208                          ; compare D0:D1 with D2:D3 (signed) -> D4 = 1 equal, 2 less, 4 greater
   209                          cmp64:
   210  74b9 a50a               	lda d2+2
   211  74bb 490080             	eor #$8000
   212  74be 8598               	sta nm_s
   213  74c0 a502               	lda d0+2
   214  74c2 490080             	eor #$8000
   215  74c5 c598               	cmp nm_s
   216  74c7 d012               	bne @ne
   217  74c9 a500               	lda d0
   218  74cb c508               	cmp d2
   219  74cd d00c               	bne @ne
   220  74cf a506               	lda d1+2
   221  74d1 c50e               	cmp d3+2
   222  74d3 d006               	bne @ne
   223  74d5 a504               	lda d1
   224  74d7 c50c               	cmp d3
   225  74d9 f00c               	beq nm_eq
   226                          @ne:
   227  74db 9005               	bcc nm_lt
   228                          nm_gt:
   229  74dd a90400             	lda #4
   230  74e0 8008               	bra nm_d4
   231                          nm_lt:
   232  74e2 a90200             	lda #2
   233  74e5 8003               	bra nm_d4
   234                          nm_eq:
   235  74e7 a90100             	lda #1
   236                          nm_d4:
   237  74ea 8510               	sta d4
   238  74ec 6412               	stz d4+2
   239  74ee 60                 	rts
   240                          
   241                          ; compare the strings VB and VA -> D4 = 1 equal, 2 less, 4 greater
   242                          strcmp:
   243  74ef a09400b7388520c8...	+LDD32 D_VB+4,a0
   244  74fc a09800b7388500c8...	+LDD32 D_VB+8,d0
   245  7509 a08400b7388524c8...	+LDD32 D_VA+4,a1
   246  7516 a08800b7388504c8...	+LDD32 D_VA+8,d1
   247  7523 a502c506d004a500...	+CMP32 d1,d0			; the shorter length (strings are at most 65535 long)
   248  752d a600               	ldx d0
   249  752f 9002               	bcc @m
   250  7531 a604               	ldx d1
   251                          @m:
   252  7533 a00000             	ldy #0
   253  7536 e00000             	cpx #0
   254  7539 f010               	beq @len
   255                          @l:
   256  753b e220               	+A8
   257  753d b720               	lda [a0],y
   258  753f d724               	cmp [a1],y
   259  7541 c220               	+A16
   260  7543 909d               	bcc nm_lt
   261  7545 d096               	bne nm_gt
   262  7547 c8                 	iny
   263  7548 ca                 	dex
   264  7549 d0f0               	bne @l
   265                          @len:
   266  754b a502c506d004a500...	+CMP32 d1,d0
   267  7555 908b               	bcc nm_lt
   268  7557 d084               	bne nm_gt
   269  7559 808c               	bra nm_eq
   270                          
   271                          ; D0 = D0 * D1, the low 32 bits. keeps D1-D7
   272                          mul32lo:
   273  755b 207b75             	jsr nm_mu
   274  755e a5688500a56a8502   	+MOV32 rt_r,d0
   275  7566 60                 	rts
   276                          
   277                          ; D0:D1 = D0 * D1 (unsigned 32 x 32 -> 64). keeps D2-D7
   278                          umul32:
   279  7567 207b75             	jsr nm_mu
   280  756a a5688504a56a8506   	+MOV32 rt_r,d1
   281  7572 a56c8500a56e8502   	+MOV32 rt_r+4,d0
   282  757a 60                 	rts
   283                          
   284                          nm_mu:
   285  757b a5008560a5028562   	+MOV32 d0,rt_x
   286  7583 a5048564a5068566   	+MOV32 d1,rt_y
   287  758b 4cf600             	jmp rt_mulu32
   288                          
   289                          ; D0:D1 = D0:D1 * D2:D3 (the low 64 bits). keeps D2-D7
   290                          mul64:
   291  758e a5048560a5068562   	+MOV32 d1,rt_x			; alo*blo, 64 bits
   292  7596 a50c8564a50e8566   	+MOV32 d3,rt_y
   293  759e 20f600             	jsr rt_mulu32
   294  75a1 a20600             	ldx #6
   295  75a4 b568               -	lda rt_r,x
   296  75a6 9588               	sta nm_w,x
   297  75a8 ca                 	dex
   298  75a9 ca                 	dex
   299  75aa 10f8               	bpl -
   300  75ac a5008560a5028562   	+MOV32 d0,rt_x			; + ahi*blo << 32
   301  75b4 a50c8564a50e8566   	+MOV32 d3,rt_y
   302  75bc 20e375             	jsr nm_mad
   303  75bf a5048560a5068562   	+MOV32 d1,rt_x			; + alo*bhi << 32
   304  75c7 a5088564a50a8566   	+MOV32 d2,rt_y
   305  75cf 20e375             	jsr nm_mad
   306  75d2 a5888504a58a8506   	+MOV32 nm_w,d1
   307  75da a58c8500a58e8502   	+MOV32 nm_w+4,d0
   308  75e2 60                 	rts
   309                          
   310                          nm_mad:
   311  75e3 20f600             	jsr rt_mulu32
   312  75e6 18                 	clc
   313  75e7 a58c               	lda nm_w+4
   314  75e9 6568               	adc rt_r
   315  75eb 858c               	sta nm_w+4
   316  75ed a58e               	lda nm_w+6
   317  75ef 656a               	adc rt_r+2
   318  75f1 858e               	sta nm_w+6
   319  75f3 60                 	rts
   320                          
   321                          ; the 64 bit number at direct page X (high long), X+4 (low long) = -itself
   322                          nm_neg64:
   323  75f4 38                 	sec
   324  75f5 a90000             	lda #0
   325  75f8 f504               	sbc 4,x
   326  75fa 9504               	sta 4,x
   327  75fc a90000             	lda #0
   328  75ff f506               	sbc 6,x
   329  7601 9506               	sta 6,x
   330  7603 a90000             	lda #0
   331  7606 f500               	sbc 0,x
   332  7608 9500               	sta 0,x
   333  760a a90000             	lda #0
   334  760d f502               	sbc 2,x
   335  760f 9502               	sta 2,x
   336  7611 60                 	rts
   337                          
   338                          ; D0:D1 / D2:D3 (signed, rounding toward zero) -> D0:D1 quotient, D2:D3 remainder (with
   339                          ; the sign of the dividend). keeps D4-D7
   340                          divs64:
   341  7612 a508               	lda d2
   342  7614 050a               	ora d2+2
   343  7616 050c               	ora d3
   344  7618 050e               	ora d3+2
   345  761a d006               	bne @go
   346  761c a905004c4f1c       	+ERROR E_DZ
   347                          @go:
   348  7622 6498               	stz nm_s
   349  7624 a502               	lda d0+2
   350  7626 100b               	bpl @p1
   351  7628 a20000             	ldx #d0
   352  762b 20f475             	jsr nm_neg64
   353  762e a90300             	lda #3
   354  7631 8598               	sta nm_s
   355                          @p1:
   356  7633 a50a               	lda d2+2
   357  7635 100d               	bpl @p2
   358  7637 a20800             	ldx #d2
   359  763a 20f475             	jsr nm_neg64
   360  763d a598               	lda nm_s
   361  763f 490100             	eor #1
   362  7642 8598               	sta nm_s
   363                          @p2:
   364  7644 6488               	stz nm_w			; the remainder (little endian)
   365  7646 648a               	stz nm_w+2
   366  7648 648c               	stz nm_w+4
   367  764a 648e               	stz nm_w+6
   368  764c a24000             	ldx #64
   369                          @l:
   370  764f 0604               	asl d1
   371  7651 2606               	rol d1+2
   372  7653 2600               	rol d0
   373  7655 2602               	rol d0+2
   374  7657 2688               	rol nm_w
   375  7659 268a               	rol nm_w+2
   376  765b 268c               	rol nm_w+4
   377  765d 268e               	rol nm_w+6
   378  765f a58e               	lda nm_w+6
   379  7661 c50a               	cmp d2+2
   380  7663 d010               	bne @c
   381  7665 a58c               	lda nm_w+4
   382  7667 c508               	cmp d2
   383  7669 d00a               	bne @c
   384  766b a58a               	lda nm_w+2
   385  766d c50e               	cmp d3+2
   386  766f d004               	bne @c
   387  7671 a588               	lda nm_w
   388  7673 c50c               	cmp d3
   389                          @c:
   390  7675 901b               	bcc @nx
   391  7677 38                 	sec
   392  7678 a588               	lda nm_w
   393  767a e50c               	sbc d3
   394  767c 8588               	sta nm_w
   395  767e a58a               	lda nm_w+2
   396  7680 e50e               	sbc d3+2
   397  7682 858a               	sta nm_w+2
   398  7684 a58c               	lda nm_w+4
   399  7686 e508               	sbc d2
   400  7688 858c               	sta nm_w+4
   401  768a a58e               	lda nm_w+6
   402  768c e50a               	sbc d2+2
   403  768e 858e               	sta nm_w+6
   404  7690 e604               	inc d1				; a quotient bit (bit 0 is clear after the shift)
   405                          @nx:
   406  7692 ca                 	dex
   407  7693 d0ba               	bne @l
   408  7695 a588850ca58a850e   	+MOV32 nm_w,d3
   409  769d a58c8508a58e850a   	+MOV32 nm_w+4,d2
   410  76a5 4698               	lsr nm_s
   411  76a7 9006               	bcc @q
   412  76a9 a20000             	ldx #d0
   413  76ac 20f475             	jsr nm_neg64
   414                          @q:
   415  76af 4698               	lsr nm_s
   416  76b1 9006               	bcc @r
   417  76b3 a20800             	ldx #d2
   418  76b6 20f475             	jsr nm_neg64
   419                          @r:
   420  76b9 60                 	rts
   421                          
   422                          ; D0:D1 as signed decimal text -> A0 (zero terminated, in D_NUMBUF). keeps D0-D7/A1-A6
   423                          itoa:
   424  76ba a5008588a502858a   	+MOV32 d0,nm_w			; nm_w = |D0:D1| (high long first)
   425  76c2 a504858ca506858e   	+MOV32 d1,nm_w+4
   426  76ca 6498               	stz nm_s
   427  76cc a502               	lda d0+2
   428  76ce 1008               	bpl @p
   429  76d0 e698               	inc nm_s
   430  76d2 a28800             	ldx #nm_w
   431  76d5 20f475             	jsr nm_neg64
   432                          @p:
   433  76d8 a02801             	ldy #D_NUMBUF+40
   434  76db a90000             	lda #0
   435                          @l:
   436  76de e220               	+A8
   437  76e0 9738               	sta [a6],y
   438  76e2 c220               	+A16
   439  76e4 a90000             	lda #0				; nm_w = nm_w / 10, A = the remainder
   440  76e7 a24000             	ldx #64
   441                          @d:
   442  76ea 068c               	asl nm_w+4
   443  76ec 268e               	rol nm_w+6
   444  76ee 2688               	rol nm_w
   445  76f0 268a               	rol nm_w+2
   446  76f2 2a                 	rol
   447  76f3 c90a00             	cmp #10
   448  76f6 9005               	bcc @n
   449  76f8 e90a00             	sbc #10
   450  76fb e68c               	inc nm_w+4
   451                          @n:
   452  76fd ca                 	dex
   453  76fe d0ea               	bne @d
   454  7700 093000             	ora #'0'
   455  7703 88                 	dey
   456  7704 a688               	ldx nm_w
   457  7706 d0d6               	bne @l
   458  7708 a68a               	ldx nm_w+2
   459  770a d0d2               	bne @l
   460  770c a68c               	ldx nm_w+4
   461  770e d0ce               	bne @l
   462  7710 a68e               	ldx nm_w+6
   463  7712 d0ca               	bne @l
   464  7714 e220               	+A8
   465  7716 9738               	sta [a6],y
   466  7718 c220               	+A16
   467  771a a598               	lda nm_s
   468  771c f00a               	beq nm_a0y
   469  771e 88                 	dey
   470  771f a92d00             	lda #'-'
   471  7722 e220               	+A8
   472  7724 9738               	sta [a6],y
   473  7726 c220               	+A16
   474                          ; A0 = A6 + Y
   475                          nm_a0y:
   476  7728 98                 	tya
   477  7729 18                 	clc
   478  772a 6538               	adc a6
   479  772c 8520               	sta a0
   480  772e a53a               	lda a6+2
   481  7730 690000             	adc #0
   482  7733 8522               	sta a0+2
   483  7735 60                 	rts
   484                          
   485                          ; VA (a number) as text -> A0 (zero terminated), no spaces added
   486                          numtext:
   487  7736 a08000b738         	+LDD D_VA
   488  773b c90100             	cmp #T_INT
   489  773e d01d               	bne @f
   490  7740 a08400b7388500c8...	+LDD32 D_VA+4,d0
   491  774d a08800b7388504c8...	+LDD32 D_VA+8,d1
   492  775a 4cba76             	jmp itoa
   493                          @f:
   494  775d 205a73             	jsr nm_vain
   495  7760 e220               	+A8
   496  7762 a932               	lda #X+18			; 18 significant digits
   497  7764 8f51fc1b           	sta FP_TOA
   498  7768 a20000             	ldx #0
   499  776b a00001             	ldy #D_NUMBUF
   500  776e bfc0fc1b           -	lda FPASCII,x
   501  7772 9738               	sta [a6],y
   502  7774 f00b               	beq @z
   503  7776 e8                 	inx
   504  7777 c8                 	iny
   505  7778 e02000             	cpx #32
   506  777b d0f1               	bne -
   507  777d a900               	lda #0
   508  777f 9738               	sta [a6],y
   509                          @z:
   510  7781 c220               	+A16
   511  7783 a00001             	ldy #D_NUMBUF
   512  7786 202877             	jsr nm_a0y
   513  7789 a720               	lda [a0]			; -0 is 0
   514  778b c92d30             	cmp #'-'+'0'*256
   515  778e d010               	bne @r
   516  7790 a00200             	ldy #2
   517  7793 b720               	lda [a0],y
   518  7795 29ff00             	and #$00ff
   519  7798 d006               	bne @r
   520  779a e620d002e622       	+INC32 a0
   521                          @r:
   522  77a0 60                 	rts
   523                          
   524                          ; is the character in A (low byte) a hex digit? -> carry clear and A = its value if so
   525                          nm_hexa:
   526  77a1 29ff00             	and #$00ff
   527  77a4 c96100             	cmp #'a'
   528  77a7 9003               	bcc @u
   529  77a9 e92000             	sbc #$20
   530                          @u:
   531  77ac 38                 	sec
   532  77ad e93000             	sbc #'0'
   533  77b0 9014               	bcc @no
   534  77b2 c90a00             	cmp #10
   535  77b5 900d               	bcc @ok
   536  77b7 e90700             	sbc #7
   537  77ba c90a00             	cmp #10
   538  77bd 9007               	bcc @no
   539  77bf c91000             	cmp #16
   540  77c2 b001               	bcs @r
   541                          @ok:
   542  77c4 18                 	clc
   543                          @r:
   544  77c5 60                 	rts
   545                          @no:
   546  77c6 38                 	sec
   547  77c7 60                 	rts
   548                          
   549                          ; is the character in A a digit? carry clear if so. keeps A
   550                          nm_dig:
   551  77c8 c93000             	cmp #'0'
   552  77cb 9004               	bcc @no
   553  77cd c93a00             	cmp #'9'+1
   554  77d0 60                 	rts
   555                          @no:
   556  77d1 38                 	sec
   557  77d2 60                 	rts
   558                          
   559                          ; is D0.B a hex digit? -> D0 = its value, carry clear if so
   560                          hexval:
   561  77d3 a500               	lda d0
   562  77d5 20a177             	jsr nm_hexa
   563  77d8 b002               	bcs @r
   564  77da 8500               	sta d0
   565                          @r:
   566  77dc 60                 	rts
   567                          
   568                          ; D0:D1 = D0:D1 << 1
   569                          nm_x2:
   570  77dd 0604               	asl d1
   571  77df 2606               	rol d1+2
   572  77e1 2600               	rol d0
   573  77e3 2602               	rol d0+2
   574  77e5 60                 	rts
   575                          
   576                          ; hex digits at A0 -> D0:D1, D2 = how many. Overflow if more than 16
   577                          hexnum:
   578  77e6 64006402           	+CLR32 d0
   579  77ea 64046406           	+CLR32 d1
   580  77ee 6408640a           	+CLR32 d2
   581                          @l:
   582  77f2 a720               	lda [a0]
   583  77f4 20a177             	jsr nm_hexa
   584  77f7 b024               	bcs @e
   585  77f9 850c               	sta d3
   586  77fb 640e               	stz d3+2
   587  77fd e620d002e622       	+INC32 a0
   588  7803 e608               	inc d2
   589  7805 a508               	lda d2
   590  7807 c91100             	cmp #17
   591  780a b012               	bcs @ov
   592  780c a20400             	ldx #4
   593  780f 20dd77             -	jsr nm_x2
   594  7812 ca                 	dex
   595  7813 d0fa               	bne -
   596  7815 a504               	lda d1
   597  7817 050c               	ora d3
   598  7819 8504               	sta d1
   599  781b 80d5               	bra @l
   600                          @e:
   601  781d 60                 	rts
   602                          @ov:
   603  781e 4c0074             	jmp nm_ov
   604                          
   605                          ; a number at A0 -> VA, A0 after it. N set (D0 = -1) if there isn't one. Forms: 123 (an
   606                          ; integer), 1.5 or 1E10 (a float), &HFF or 0FFh (hex, 64 bits)
   607                          parsenum:
   608  7821 a720               	lda [a0]
   609  7823 29ff00             	and #$00ff
   610  7826 c92600             	cmp #'&'
   611  7829 d02b               	bne @h
   612  782b a00100             	ldy #1
   613  782e b720               	lda [a0],y
   614  7830 29ff00             	and #$00ff
   615  7833 c94800             	cmp #'H'
   616  7836 f005               	beq @amp
   617  7838 c96800             	cmp #'h'
   618  783b d016               	bne @fl
   619                          @amp:
   620  783d 18a5206902008520...	+ADDI32 2,a0
   621  784c 20e677             	jsr hexnum
   622  784f a508               	lda d2
   623  7851 d02d               	bne @int
   624                          @fl:
   625  7853 828001             	brl @fail
   626                          @h:
   627  7856 a00000             	ldy #0				; hex with an h at the end? (it has to start with a digit)
   628                          @hl:
   629  7859 b720               	lda [a0],y
   630  785b 20a177             	jsr nm_hexa
   631  785e b003               	bcs @he
   632  7860 c8                 	iny
   633  7861 80f6               	bra @hl
   634                          @he:
   635  7863 c00000             	cpy #0
   636  7866 f023               	beq @dec
   637  7868 b720               	lda [a0],y
   638  786a 29ff00             	and #$00ff
   639  786d c94800             	cmp #'H'
   640  7870 f005               	beq @hx
   641  7872 c96800             	cmp #'h'
   642  7875 d014               	bne @dec
   643                          @hx:
   644  7877 20e677             	jsr hexnum
   645  787a e620d002e622       	+INC32 a0			; the h
   646                          @int:
   647  7880 20eb7f             	jsr setint
   648  7883 a90000             	lda #0
   649  7886 8500               	sta d0
   650  7888 8502               	sta d0+2
   651  788a 60                 	rts
   652                          @dec:
   653  788b a00000             	ldy #0				; Y: length so far
   654  788e a20000             	ldx #0				; digits
   655  7891 649a               	stz nm_f			; float?
   656                          @d1:
   657  7893 b720               	lda [a0],y
   658  7895 29ff00             	and #$00ff
   659  7898 20c877             	jsr nm_dig
   660  789b b004               	bcs @pt
   661  789d c8                 	iny
   662  789e e8                 	inx
   663  789f 80f2               	bra @d1
   664                          @pt:
   665  78a1 c92e00             	cmp #'.'
   666  78a4 d011               	bne @ex
   667  78a6 e69a               	inc nm_f
   668  78a8 c8                 	iny
   669                          @d2:
   670  78a9 b720               	lda [a0],y
   671  78ab 29ff00             	and #$00ff
   672  78ae 20c877             	jsr nm_dig
   673  78b1 b004               	bcs @ex
   674  78b3 c8                 	iny
   675  78b4 e8                 	inx
   676  78b5 80f2               	bra @d2
   677                          @ex:
   678  78b7 869c               	stx nm_n
   679  78b9 8a                 	txa
   680  78ba f03b               	beq @chk			; no digits: fails below
   681  78bc b720               	lda [a0],y
   682  78be 29ff00             	and #$00ff
   683  78c1 c94500             	cmp #'E'
   684  78c4 f005               	beq @e1
   685  78c6 c96500             	cmp #'e'
   686  78c9 d02c               	bne @chk
   687                          @e1:
   688  78cb bb                 	tyx				; in case it isn't an exponent
   689  78cc c8                 	iny
   690  78cd b720               	lda [a0],y
   691  78cf 29ff00             	and #$00ff
   692  78d2 c92b00             	cmp #'+'
   693  78d5 f005               	beq @e2
   694  78d7 c92d00             	cmp #'-'
   695  78da d001               	bne @e3
   696                          @e2:
   697  78dc c8                 	iny
   698                          @e3:
   699  78dd b720               	lda [a0],y
   700  78df 29ff00             	and #$00ff
   701  78e2 20c877             	jsr nm_dig
   702  78e5 9003               	bcc @e4
   703  78e7 9b                 	txy				; not an exponent after all
   704  78e8 800d               	bra @chk
   705                          @e4:
   706  78ea e69a               	inc nm_f
   707                          @e5:
   708  78ec c8                 	iny
   709  78ed b720               	lda [a0],y
   710  78ef 29ff00             	and #$00ff
   711  78f2 20c877             	jsr nm_dig
   712  78f5 90f5               	bcc @e5
   713                          @chk:
   714  78f7 849e               	sty nm_len			; nm_st = the start, A0 after the number
   715  78f9 a52085a0a52285a2   	+MOV32 a0,nm_st
   716  7901 98                 	tya
   717  7902 18                 	clc
   718  7903 6520               	adc a0
   719  7905 8520               	sta a0
   720  7907 a522               	lda a0+2
   721  7909 690000             	adc #0
   722  790c 8522               	sta a0+2
   723  790e a59c               	lda nm_n
   724  7910 d003               	bne @nz
   725  7912 4cd679             	jmp @fail
   726                          @nz:
   727  7915 a59a               	lda nm_f
   728  7917 d075               	bne @flt
   729  7919 a59c               	lda nm_n
   730  791b c91400             	cmp #20
   731  791e b06e               	bcs @flt
   732                          	; an integer of up to 19 digits (too big for 64 bits signed: a float)
   733  7920 64006402           	+CLR32 d0
   734  7924 64046406           	+CLR32 d1
   735  7928 a00000             	ldy #0
   736                          @il:
   737  792b c49e               	cpy nm_len
   738  792d f058               	beq @ichk
   739  792f 20dd77             	jsr nm_x2			; *2
   740  7932 a5008590a5028592   	+MOV32 d0,nm_t
   741  793a a5048594a5068596   	+MOV32 d1,nm_t+4
   742  7942 20dd77             	jsr nm_x2			; *8
   743  7945 20dd77             	jsr nm_x2
   744  7948 b7a0               	lda [nm_st],y			; + the digit
   745  794a 29ff00             	and #$00ff
   746  794d 38                 	sec
   747  794e e93000             	sbc #'0'
   748  7951 18                 	clc
   749  7952 6504               	adc d1
   750  7954 8504               	sta d1
   751  7956 a506               	lda d1+2
   752  7958 690000             	adc #0
   753  795b 8506               	sta d1+2
   754  795d a500               	lda d0
   755  795f 690000             	adc #0
   756  7962 8500               	sta d0
   757  7964 a502               	lda d0+2
   758  7966 690000             	adc #0
   759  7969 8502               	sta d0+2
   760  796b 18                 	clc				; + *2
   761  796c a504               	lda d1
   762  796e 6594               	adc nm_t+4
   763  7970 8504               	sta d1
   764  7972 a506               	lda d1+2
   765  7974 6596               	adc nm_t+6
   766  7976 8506               	sta d1+2
   767  7978 a500               	lda d0
   768  797a 6590               	adc nm_t
   769  797c 8500               	sta d0
   770  797e a502               	lda d0+2
   771  7980 6592               	adc nm_t+2
   772  7982 8502               	sta d0+2
   773  7984 c8                 	iny
   774  7985 80a4               	bra @il
   775                          @ichk:
   776  7987 a502               	lda d0+2
   777  7989 3003               	bmi @flt
   778  798b 4c8078             	jmp @int
   779                          @flt:
   780                          	; the driver reads it
   781  798e a59e               	lda nm_len
   782  7990 c92000             	cmp #32
   783  7993 b041               	bcs @fail
   784  7995 a00000             	ldy #0
   785  7998 e220               	+A8
   786  799a c49e               -	cpy nm_len
   787  799c f00a               	beq +
   788  799e b7a0               	lda [nm_st],y
   789  79a0 bb                 	tyx
   790  79a1 9fc0fc1b           	sta FPASCII,x
   791  79a5 c8                 	iny
   792  79a6 80f2               	bra -
   793  79a8 bb                 +	tyx
   794  79a9 a900               	lda #0
   795  79ab 9fc0fc1b           	sta FPASCII,x
   796  79af a920               	lda #X
   797  79b1 8f50fc1b           	sta FP_FROMA
   798  79b5 afbffc1b           	lda FPCOND
   799  79b9 c220               	+A16
   800  79bb 294000             	and #$40
   801  79be d016               	bne @fail
   802  79c0 20c073             	jsr fcheck
   803  79c3 207473             	jsr nm_vaout
   804  79c6 a90200             	lda #T_FLT
   805  79c9 a080009738         	+STD D_VA
   806  79ce a90000             	lda #0
   807  79d1 8500               	sta d0
   808  79d3 8502               	sta d0+2
   809  79d5 60                 	rts
   810                          @fail:
   811  79d6 a9ffff             	lda #$ffff
   812  79d9 8500               	sta d0
   813  79db 8502               	sta d0+2
   814  79dd 60                 	rts
   815                          
   816                          ; text at A0, length D0, to a number in VA. D0 = 0 if it was all a number (spaces around
   817                          ; it are fine), 1 if a number had other text after it, -1 if there was no number (VA = 0)
   818                          strnum:
   819  79de a502               	lda d0+2
   820  79e0 d007               	bne @63
   821  79e2 a500               	lda d0
   822  79e4 c94000             	cmp #64
   823  79e7 9003               	bcc @c
   824                          @63:
   825  79e9 a93f00             	lda #63
   826                          @c:
   827  79ec aa                 	tax
   828  79ed 18a5386940018524...	+LEAD D_SCRATCH,a1
   829  79fc a00000             	ldy #0
   830  79ff e220               	+A8
   831  7a01 e00000             	cpx #0
   832  7a04 f008               	beq @z
   833  7a06 b720               -	lda [a0],y
   834  7a08 9724               	sta [a1],y
   835  7a0a c8                 	iny
   836  7a0b ca                 	dex
   837  7a0c d0f8               	bne -
   838                          @z:
   839  7a0e a900               	lda #0
   840  7a10 9724               	sta [a1],y
   841  7a12 c220               	+A16
   842  7a14 a5248520a5268522   	+MOV32 a1,a0
   843  7a1c 207410             	jsr peeka0
   844  7a1f 641c641e           	+CLR32 d7			; negative
   845  7a23 a500               	lda d0
   846  7a25 29ff00             	and #$00ff
   847  7a28 c92d00             	cmp #'-'
   848  7a2b d004               	bne @pl
   849  7a2d e61c               	inc d7
   850  7a2f 8005               	bra @sg
   851                          @pl:
   852  7a31 c92b00             	cmp #'+'
   853  7a34 d006               	bne @n
   854                          @sg:
   855  7a36 e620d002e622       	+INC32 a0
   856                          @n:
   857  7a3c a720               	lda [a0]
   858  7a3e 29ff00             	and #$00ff
   859  7a41 c92e00             	cmp #'.'
   860  7a44 f00a               	beq @p
   861  7a46 c92600             	cmp #'&'
   862  7a49 f005               	beq @p
   863  7a4b 20c877             	jsr nm_dig
   864  7a4e b02a               	bcs @none
   865                          @p:
   866  7a50 202178             	jsr parsenum			; (keeps D7)
   867  7a53 a502               	lda d0+2
   868  7a55 3023               	bmi @none
   869  7a57 a51c               	lda d7
   870  7a59 f00d               	beq @e
   871  7a5b d422d420           	+PUSH32 a0
   872  7a5f 20f63c             	jsr negva
   873  7a62 688520688522       	+POP32 a0
   874                          @e:
   875  7a68 207410             	jsr peeka0
   876  7a6b a500               	lda d0
   877  7a6d 29ff00             	and #$00ff
   878  7a70 f003               	beq @s
   879  7a72 a90100             	lda #1
   880                          @s:
   881  7a75 6402               	stz d0+2
   882  7a77 8500               	sta d0
   883  7a79 60                 	rts
   884                          @none:
   885  7a7a 64006402           	+CLR32 d0
   886  7a7e 64046406           	+CLR32 d1
   887  7a82 20eb7f             	jsr setint
   888  7a85 a9ffff             	lda #$ffff
   889  7a88 8500               	sta d0
   890  7a8a 8502               	sta d0+2
   891  7a8c 60                 	rts
   892                          
   893                          ; ---------------------------------------------------------------- strings
   894                          
   895                          ; D1 = (D0 + 1) and -2
   896                          nm_even:
   897  7a8d 18                 	clc
   898  7a8e a500               	lda d0
   899  7a90 690100             	adc #1
   900  7a93 29feff             	and #$fffe
   901  7a96 8504               	sta d1
   902  7a98 a502               	lda d0+2
   903  7a9a 690000             	adc #0
   904  7a9d 8506               	sta d1+2
   905  7a9f 60                 	rts
   906                          
   907                          ; room for D0 bytes of temporary string -> A0. keeps D0
   908                          talloc:
   909  7aa0 208d7a             	jsr nm_even
   910  7aa3 a02000b7388520c8...	+LDD32 D_TMPPTR,a0
   911  7ab0 38a520e5048520a5...	+SUB32 d1,a0
   912  7abd a01e00             	ldy #D_STRTOP+2
   913  7ac0 a522               	lda a0+2
   914  7ac2 d738               	cmp [a6],y
   915  7ac4 d007               	bne @c
   916  7ac6 a01c00             	ldy #D_STRTOP
   917  7ac9 a520               	lda a0
   918  7acb d738               	cmp [a6],y
   919                          @c:
   920  7acd b003               	bcs @ok
   921  7acf 4c1274             	jmp nm_om
   922                          @ok:
   923  7ad2 a02000a5209738c8...	+STD32 a0,D_TMPPTR
   924  7adf 60                 	rts
   925                          
   926                          ; copy D0 bytes from A0 to A1 (A0 and A1 end after them, D0 = 0)
   927                          copyb:
   928  7ae0 a500               	lda d0
   929  7ae2 0502               	ora d0+2
   930  7ae4 f03f               	beq @r
   931  7ae6 a00000             	ldy #0
   932  7ae9 a600               	ldx d0				; X: the count mod 65536, D0+2: the 64K rounds left
   933  7aeb d002               	bne @l
   934  7aed c602               	dec d0+2
   935                          @l:
   936  7aef e220               	+A8
   937  7af1 b720               	lda [a0],y
   938  7af3 9724               	sta [a1],y
   939  7af5 c220               	+A16
   940  7af7 c8                 	iny
   941  7af8 d004               	bne @n
   942  7afa e622               	inc a0+2
   943  7afc e626               	inc a1+2
   944                          @n:
   945  7afe ca                 	dex
   946  7aff d0ee               	bne @l
   947  7b01 a502               	lda d0+2
   948  7b03 f004               	beq @d
   949  7b05 c602               	dec d0+2
   950  7b07 80e6               	bra @l
   951                          @d:
   952  7b09 6400               	stz d0
   953  7b0b 98                 	tya
   954  7b0c 18                 	clc
   955  7b0d 6520               	adc a0
   956  7b0f 8520               	sta a0
   957  7b11 a522               	lda a0+2
   958  7b13 690000             	adc #0
   959  7b16 8522               	sta a0+2
   960  7b18 98                 	tya
   961  7b19 18                 	clc
   962  7b1a 6524               	adc a1
   963  7b1c 8524               	sta a1
   964  7b1e a526               	lda a1+2
   965  7b20 690000             	adc #0
   966  7b23 8526               	sta a1+2
   967                          @r:
   968  7b25 60                 	rts
   969                          
   970                          ; VA = a new temporary string of D0 bytes -> A0 = where to put them. keeps D0
   971                          mkstr:
   972  7b26 a502               	lda d0+2
   973  7b28 d026               	bne nm_lsj
   974  7b2a 20a07a             	jsr talloc
   975                          nm_setstr:
   976  7b2d a90300             	lda #T_STR
   977  7b30 a080009738         	+STD D_VA
   978  7b35 a08400a5209738c8...	+STD32 a0,D_VA+4
   979  7b42 a08800a5009738c8...	+STD32 d0,D_VA+8
   980  7b4f 60                 	rts
   981                          nm_lsj:
   982  7b50 4c1874             	jmp nm_ls
   983                          
   984                          ; VA = VB + VA (strings)
   985                          concat:
   986  7b53 a09800b7388500c8...	+LDD32 D_VB+8,d0
   987  7b60 a08800             	ldy #D_VA+8
   988  7b63 18                 	clc
   989  7b64 a500               	lda d0
   990  7b66 7738               	adc [a6],y
   991  7b68 8500               	sta d0
   992  7b6a c8                 	iny
   993  7b6b c8                 	iny
   994  7b6c a502               	lda d0+2
   995  7b6e 7738               	adc [a6],y
   996  7b70 8502               	sta d0+2
   997  7b72 d0dc               	bne nm_lsj
   998  7b74 20a07a             	jsr talloc
   999  7b77 a5208524a5228526   	+MOV32 a0,a1
  1000  7b7f d422d420           	+PUSH32 a0
  1001  7b83 d402d400           	+PUSH32 d0
  1002  7b87 a09400b7388520c8...	+LDD32 D_VB+4,a0
  1003  7b94 a09800b7388500c8...	+LDD32 D_VB+8,d0
  1004  7ba1 20e07a             	jsr copyb
  1005  7ba4 a08400b7388520c8...	+LDD32 D_VA+4,a0
  1006  7bb1 a08800b7388500c8...	+LDD32 D_VA+8,d0
  1007  7bbe 20e07a             	jsr copyb
  1008  7bc1 688500688502       	+POP32 d0
  1009  7bc7 688520688522       	+POP32 a0
  1010  7bcd 825dff             	brl nm_setstr
  1011                          
  1012                          ; nm_sz = the size of a heap block holding as many characters as the long at direct
  1013                          ; page X (BLKSIZE: ((n + 1) and -2) + 8)
  1014                          nm_bsz:
  1015  7bd0 18                 	clc
  1016  7bd1 b500               	lda 0,x
  1017  7bd3 690900             	adc #9
  1018  7bd6 29feff             	and #$fffe
  1019  7bd9 85ac               	sta nm_sz
  1020  7bdb b502               	lda 2,x
  1021  7bdd 690000             	adc #0
  1022  7be0 85ae               	sta nm_sz+2
  1023  7be2 60                 	rts
  1024                          
  1025                          ; D1 = BLKSIZE(D0)
  1026                          nm_blksz:
  1027  7be3 a20000             	ldx #d0
  1028  7be6 20d07b             	jsr nm_bsz
  1029  7be9 a5ac8504a5ae8506   	+MOV32 nm_sz,d1
  1030  7bf1 60                 	rts
  1031                          
  1032                          ; A0 = STRTOP, A2 = A0 + D1: carry set if A2 <= TMPPTR (it fits)
  1033                          nm_fit:
  1034  7bf2 a01c00b7388520c8...	+LDD32 D_STRTOP,a0
  1035  7bff 18                 	clc
  1036  7c00 a520               	lda a0
  1037  7c02 6504               	adc d1
  1038  7c04 8528               	sta a2
  1039  7c06 a522               	lda a0+2
  1040  7c08 6506               	adc d1+2
  1041  7c0a 852a               	sta a2+2
  1042  7c0c a02200             	ldy #D_TMPPTR+2
  1043  7c0f b738               	lda [a6],y
  1044  7c11 c52a               	cmp a2+2
  1045  7c13 d007               	bne @r
  1046  7c15 a02000             	ldy #D_TMPPTR
  1047  7c18 b738               	lda [a6],y
  1048  7c1a c528               	cmp a2
  1049                          @r:
  1050  7c1c 60                 	rts
  1051                          
  1052                          ; store the string VA in the descriptor at A1 (a string variable)
  1053                          strassign:
  1054  7c1d a08800b7388500c8...	+LDD32 D_VA+8,d0
  1055  7c2a a500               	lda d0
  1056  7c2c 0502               	ora d0+2
  1057  7c2e d018               	bne @ne
  1058  7c30 20257d             	jsr freestr			; empty
  1059  7c33 a90000             	lda #0
  1060  7c36 8724               	sta [a1]
  1061  7c38 a00200             	ldy #2
  1062  7c3b 9724               	sta [a1],y
  1063  7c3d a00400             	ldy #4
  1064  7c40 9724               	sta [a1],y
  1065  7c42 a00600             	ldy #6
  1066  7c45 9724               	sta [a1],y
  1067  7c47 60                 	rts
  1068                          @ne:
  1069  7c48 20e37b             	jsr nm_blksz
  1070  7c4b 20f27b             	jsr nm_fit
  1071  7c4e b045               	bcs @ok
  1072  7c50 d402d400           	+PUSH32 d0
  1073  7c54 d406d404           	+PUSH32 d1
  1074  7c58 d426d424           	+PUSH32 a1
  1075  7c5c 18a5386984008540...	+LEAD D_VA+4,t0			; the source can move too
  1076  7c6b a04400a5409738c8...	+STD32 t0,D_GCROOT
  1077  7c78 20bf7d             	jsr gc
  1078  7c7b 688524688526       	+POP32 a1
  1079  7c81 688504688506       	+POP32 d1
  1080  7c87 688500688502       	+POP32 d0
  1081  7c8d 20f27b             	jsr nm_fit
  1082  7c90 b003               	bcs @ok
  1083  7c92 4c1274             	jmp nm_om
  1084                          @ok:
  1085  7c95 a01c00a5289738c8...	+STD32 a2,D_STRTOP
  1086  7ca2 a524               	lda a1				; owner
  1087  7ca4 8720               	sta [a0]
  1088  7ca6 a00200             	ldy #2
  1089  7ca9 a526               	lda a1+2
  1090  7cab 9720               	sta [a0],y
  1091  7cad a00400             	ldy #4				; length
  1092  7cb0 a500               	lda d0
  1093  7cb2 9720               	sta [a0],y
  1094  7cb4 a00600             	ldy #6
  1095  7cb7 a502               	lda d0+2
  1096  7cb9 9720               	sta [a0],y
  1097  7cbb 18a5206908008520...	+ADDI32 8,a0
  1098  7cca a520852ca522852e   	+MOV32 a0,a3			; the characters
  1099  7cd2 d402d400           	+PUSH32 d0
  1100  7cd6 d426d424           	+PUSH32 a1
  1101  7cda d42ed42c           	+PUSH32 a3
  1102  7cde a5208524a5228526   	+MOV32 a0,a1
  1103  7ce6 a08400b7388520c8...	+LDD32 D_VA+4,a0
  1104  7cf3 20e07a             	jsr copyb
  1105  7cf6 68852c68852e       	+POP32 a3
  1106  7cfc 688524688526       	+POP32 a1
  1107  7d02 688500688502       	+POP32 d0
  1108  7d08 20257d             	jsr freestr
  1109  7d0b a52c               	lda a3
  1110  7d0d 8724               	sta [a1]
  1111  7d0f a00200             	ldy #2
  1112  7d12 a52e               	lda a3+2
  1113  7d14 9724               	sta [a1],y
  1114  7d16 a00400             	ldy #4
  1115  7d19 a500               	lda d0
  1116  7d1b 9724               	sta [a1],y
  1117  7d1d a00600             	ldy #6
  1118  7d20 a502               	lda d0+2
  1119  7d22 9724               	sta [a1],y
  1120                          nm_rts:
  1121  7d24 60                 	rts
  1122                          
  1123                          ; the descriptor at A1 lets go of its heap block. keeps D0/A1/A3
  1124                          freestr:
  1125  7d25 a724               	lda [a1]
  1126  7d27 8508               	sta d2
  1127  7d29 a00200             	ldy #2
  1128  7d2c b724               	lda [a1],y
  1129  7d2e 850a               	sta d2+2
  1130  7d30 0508               	ora d2
  1131  7d32 f0f0               	beq nm_rts
  1132  7d34 a508               	lda d2				; only a heap block can be let go of (a parameter can
  1133  7d36 4a                 	lsr				; point at program text or a temporary string)
  1134  7d37 b0eb               	bcs nm_rts
  1135  7d39 a01800b7388540c8...	+LDD32 D_STRBOT,t0
  1136  7d46 a50ac542d004a508...	+CMP32 t0,d2
  1137  7d50 906c               	bcc @r
  1138  7d52 a01c00b7388540c8...	+LDD32 D_STRTOP,t0
  1139  7d5f a50ac542d004a508...	+CMP32 t0,d2
  1140  7d69 b053               	bcs @r
  1141  7d6b 38                 	sec
  1142  7d6c a508               	lda d2
  1143  7d6e e90800             	sbc #8
  1144  7d71 8528               	sta a2
  1145  7d73 a50a               	lda d2+2
  1146  7d75 e90000             	sbc #0
  1147  7d78 852a               	sta a2+2
  1148  7d7a a728               	lda [a2]			; the block's owner must be A1
  1149  7d7c c524               	cmp a1
  1150  7d7e d03e               	bne @r
  1151  7d80 a00200             	ldy #2
  1152  7d83 b728               	lda [a2],y
  1153  7d85 c526               	cmp a1+2
  1154  7d87 d035               	bne @r
  1155  7d89 a90000             	lda #0
  1156  7d8c 8728               	sta [a2]
  1157  7d8e 9728               	sta [a2],y
  1158  7d90 a00400             	ldy #4				; its length
  1159  7d93 b728               	lda [a2],y
  1160  7d95 8540               	sta t0
  1161  7d97 a00600             	ldy #6
  1162  7d9a b728               	lda [a2],y
  1163  7d9c 8542               	sta t0+2
  1164  7d9e a24000             	ldx #t0
  1165  7da1 20d07b             	jsr nm_bsz
  1166  7da4 a5ac8504a5ae8506   	+MOV32 nm_sz,d1
  1167  7dac a02400             	ldy #D_GARBAGE
  1168  7daf 18                 	clc
  1169  7db0 b738               	lda [a6],y
  1170  7db2 6504               	adc d1
  1171  7db4 9738               	sta [a6],y
  1172  7db6 c8                 	iny
  1173  7db7 c8                 	iny
  1174  7db8 b738               	lda [a6],y
  1175  7dba 6506               	adc d1+2
  1176  7dbc 9738               	sta [a6],y
  1177                          @r:
  1178  7dbe 60                 	rts
  1179                          
  1180                          ; garbage collection: slide the live strings in the heap down over the dead ones. A live
  1181                          ; block's owner still points at it. D_GCROOT, if set, is one more string pointer to update.
  1182                          ; keeps all the pseudo registers
  1183                          gc:
  1184  7dbf a05c07b7388580c8...	+LDD32 D_GCFLOOR,nm_p		; in an FN/PROC call: only what the call made
  1185  7dcc a5800582           	+TST32 nm_p
  1186  7dd0 d00d               	bne @fl
  1187  7dd2 a01800b7388580c8...	+LDD32 D_STRBOT,nm_p
  1188                          @fl:
  1189  7ddf a5808584a5828586   	+MOV32 nm_p,nm_q		; nm_p: from, nm_q: to
  1190  7de7 a01c00b73885a4c8...	+LDD32 D_STRTOP,nm_top
  1191  7df4 a04400b73885b4c8...	+LDD32 D_GCROOT,nm_root
  1192                          @l:
  1193  7e01 a582c5a6d004a580...	+CMP32 nm_top,nm_p
  1194  7e0b 9042               	bcc @go
  1195  7e0d a01c00a5849738c8...	+STD32 nm_q,D_STRTOP
  1196  7e1a a02400a900009738...	+CLRD32 D_GARBAGE
  1197  7e26 a04400a900009738...	+CLRD32 D_GCROOT
  1198  7e32 60                 	rts
  1199                          @same:
  1200  7e33 18a58465ac8584a5...	+ADD32 nm_sz,nm_q
  1201                          @dead:
  1202  7e40 18a58065ac8580a5...	+ADD32 nm_sz,nm_p
  1203  7e4d 80b2               	bra @l
  1204                          @go:
  1205  7e4f a00400             	ldy #4				; the length
  1206  7e52 b780               	lda [nm_p],y
  1207  7e54 85a8               	sta nm_bl
  1208  7e56 c8                 	iny
  1209  7e57 c8                 	iny
  1210  7e58 b780               	lda [nm_p],y
  1211  7e5a 85aa               	sta nm_bl+2
  1212  7e5c a2a800             	ldx #nm_bl
  1213  7e5f 20d07b             	jsr nm_bsz
  1214  7e62 a780               	lda [nm_p]			; owner
  1215  7e64 85b0               	sta nm_own
  1216  7e66 a00200             	ldy #2
  1217  7e69 b780               	lda [nm_p],y
  1218  7e6b 85b2               	sta nm_own+2
  1219  7e6d 05b0               	ora nm_own
  1220  7e6f f0cf               	beq @dead
  1221  7e71 18                 	clc				; nm_e = from + 8
  1222  7e72 a580               	lda nm_p
  1223  7e74 690800             	adc #8
  1224  7e77 85bc               	sta nm_e
  1225  7e79 a582               	lda nm_p+2
  1226  7e7b 690000             	adc #0
  1227  7e7e 85be               	sta nm_e+2
  1228  7e80 a7b0               	lda [nm_own]
  1229  7e82 c5bc               	cmp nm_e
  1230  7e84 d0ba               	bne @dead
  1231  7e86 b7b0               	lda [nm_own],y
  1232  7e88 c5be               	cmp nm_e+2
  1233  7e8a d0b4               	bne @dead
  1234  7e8c 18                 	clc				; the owner points at the new place
  1235  7e8d a584               	lda nm_q
  1236  7e8f 690800             	adc #8
  1237  7e92 87b0               	sta [nm_own]
  1238  7e94 a586               	lda nm_q+2
  1239  7e96 690000             	adc #0
  1240  7e99 97b0               	sta [nm_own],y
  1241  7e9b a5b4               	lda nm_root
  1242  7e9d 05b6               	ora nm_root+2
  1243  7e9f f04c               	beq @mv
  1244  7ea1 a7b4               	lda [nm_root]			; root pointer
  1245  7ea3 85b8               	sta nm_r
  1246  7ea5 b7b4               	lda [nm_root],y
  1247  7ea7 85ba               	sta nm_r+2
  1248  7ea9 a5bac5bed004a5b8...	+CMP32 nm_e,nm_r
  1249  7eb3 9038               	bcc @mv
  1250  7eb5 18a5bc65a885bca5...	+ADD32 nm_bl,nm_e
  1251  7ec2 a5bac5bed004a5b8...	+CMP32 nm_e,nm_r
  1252  7ecc f002               	beq @rt
  1253  7ece b01d               	bcs @mv
  1254                          @rt:
  1255  7ed0 18                 	clc
  1256  7ed1 a5b8               	lda nm_r
  1257  7ed3 6584               	adc nm_q
  1258  7ed5 85b8               	sta nm_r
  1259  7ed7 a5ba               	lda nm_r+2
  1260  7ed9 6586               	adc nm_q+2
  1261  7edb 85ba               	sta nm_r+2
  1262  7edd 38                 	sec
  1263  7ede a5b8               	lda nm_r
  1264  7ee0 e580               	sbc nm_p
  1265  7ee2 87b4               	sta [nm_root]
  1266  7ee4 a00200             	ldy #2
  1267  7ee7 a5ba               	lda nm_r+2
  1268  7ee9 e582               	sbc nm_p+2
  1269  7eeb 97b4               	sta [nm_root],y
  1270                          @mv:
  1271  7eed a586c582d004a584...	+CMP32 nm_p,nm_q
  1272  7ef7 d003               	bne @cp
  1273  7ef9 4c337e             	jmp @same
  1274                          @cp:
  1275  7efc a5ae               	lda nm_sz+2			; X = words to move
  1276  7efe 4a                 	lsr
  1277  7eff a5ac               	lda nm_sz
  1278  7f01 6a                 	ror
  1279  7f02 aa                 	tax
  1280  7f03 a00000             	ldy #0
  1281                          @c:
  1282  7f06 b780               	lda [nm_p],y
  1283  7f08 9784               	sta [nm_q],y
  1284  7f0a c8                 	iny
  1285  7f0b c8                 	iny
  1286  7f0c d004               	bne @cn
  1287  7f0e e682               	inc nm_p+2
  1288  7f10 e686               	inc nm_q+2
  1289                          @cn:
  1290  7f12 ca                 	dex
  1291  7f13 d0f1               	bne @c
  1292  7f15 98                 	tya
  1293  7f16 18                 	clc
  1294  7f17 6580               	adc nm_p
  1295  7f19 8580               	sta nm_p
  1296  7f1b a582               	lda nm_p+2
  1297  7f1d 690000             	adc #0
  1298  7f20 8582               	sta nm_p+2
  1299  7f22 98                 	tya
  1300  7f23 18                 	clc
  1301  7f24 6584               	adc nm_q
  1302  7f26 8584               	sta nm_q
  1303  7f28 a586               	lda nm_q+2
  1304  7f2a 690000             	adc #0
  1305  7f2d 8586               	sta nm_q+2
  1306  7f2f 82cffe             	brl @l
  1307                          
  1308                          ; ---------------------------------------------------------------- evaluation helpers
  1309                          
  1310                          evalnum:
  1311  7f32 20343b             	jsr eval
  1312  7f35 a08000b738         	+LDD D_VA
  1313  7f3a c90300             	cmp #T_STR
  1314  7f3d f001               	beq @tm
  1315  7f3f 60                 	rts
  1316                          @tm:
  1317  7f40 4c0c74             	jmp nm_tm
  1318                          
  1319                          evalstr:
  1320  7f43 20343b             	jsr eval
  1321  7f46 a08000b738         	+LDD D_VA
  1322  7f4b c90300             	cmp #T_STR
  1323  7f4e d001               	bne @tm
  1324  7f50 60                 	rts
  1325                          @tm:
  1326  7f51 4c0c74             	jmp nm_tm
  1327                          
  1328                          ; -> D0:D1
  1329                          evalint:
  1330  7f54 20327f             	jsr evalnum
  1331  7f57 18a5386980008520...	+LEAD D_VA,a0
  1332  7f66 4c1e74             	jmp toint
  1333                          
  1334                          ; a 24 bit address -> D1
  1335                          evaladdr:
  1336  7f69 20547f             	jsr evalint
  1337  7f6c a506               	lda d1+2
  1338  7f6e c90001             	cmp #$0100
  1339  7f71 800c               	bra nm_chk
  1340                          
  1341                          ; 0-255 -> D1
  1342                          evalbyte:
  1343  7f73 20547f             	jsr evalint
  1344  7f76 a506               	lda d1+2
  1345  7f78 d00e               	bne nm_fcj
  1346  7f7a a504               	lda d1
  1347  7f7c c90001             	cmp #256
  1348                          nm_chk:					; carry clear and D0 = 0, or Illegal function call
  1349  7f7f b007               	bcs nm_fcj
  1350  7f81 a500               	lda d0
  1351  7f83 0502               	ora d0+2
  1352  7f85 d001               	bne nm_fcj
  1353  7f87 60                 	rts
  1354                          nm_fcj:
  1355  7f88 4c0674             	jmp nm_fc
  1356                          
  1357                          ; a condition -> D0 = 0 if false (Z set if so)
  1358                          evaltruth:
  1359  7f8b 20327f             	jsr evalnum
  1360  7f8e a08000b738         	+LDD D_VA
  1361  7f93 c90100             	cmp #T_INT
  1362  7f96 d021               	bne @f
  1363  7f98 a08400b7388500c8...	+LDD32 D_VA+4,d0
  1364  7fa5 a08800             	ldy #D_VA+8
  1365  7fa8 b738               	lda [a6],y
  1366  7faa 0500               	ora d0
  1367  7fac 8500               	sta d0
  1368  7fae c8                 	iny
  1369  7faf c8                 	iny
  1370  7fb0 b738               	lda [a6],y
  1371  7fb2 0502               	ora d0+2
  1372  7fb4 8502               	sta d0+2
  1373  7fb6 0500               	ora d0
  1374  7fb8 60                 	rts
  1375                          @f:
  1376  7fb9 205a73             	jsr nm_vain
  1377  7fbc 20ae73             	jsr nm_class
  1378  7fbf 290100             	and #1
  1379  7fc2 490100             	eor #1
  1380  7fc5 6402               	stz d0+2
  1381  7fc7 8500               	sta d0
  1382  7fc9 60                 	rts
  1383                          
  1384                          ; ( number ) -> VA
  1385                          pnum:
  1386  7fca a92800850020850f   	+EXPECT '('
  1387  7fd2 20327f             	jsr evalnum
  1388  7fd5 800b               	bra nm_close
  1389                          
  1390                          ; ( string ) -> VA
  1391                          pstrarg:
  1392  7fd7 a92800850020850f   	+EXPECT '('
  1393  7fdf 20437f             	jsr evalstr
  1394                          nm_close:
  1395  7fe2 a92900850020850f   	+EXPECT ')'
  1396  7fea 60                 	rts
  1397                          
  1398                          ; VA = the integer D0:D1
  1399                          setint:
  1400  7feb a90100             	lda #T_INT
  1401  7fee a080009738         	+STD D_VA
  1402  7ff3 a08400             	ldy #D_VA+4
  1403  7ff6 a20000             	ldx #0
  1404  7ff9 b500               -	lda d0,x
  1405  7ffb 9738               	sta [a6],y
  1406  7ffd c8                 	iny
  1407  7ffe c8                 	iny
  1408  7fff e8                 	inx
  1409  8000 e8                 	inx
  1410  8001 e00800             	cpx #8
  1411  8004 d0f3               	bne -
  1412  8006 60                 	rts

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
    16  8007 20ca7f             	jsr pnum
    17  800a 207480             	jsr fu_vaflt
    18  800d a08400             	ldy #D_VA+4
    19                          ; the float at D_Y(A6) -> FACC (fu_yarg: -> FARG). changes A, X, Y, t0
    20                          fu_yacc:
    21  8010 a20000             	ldx #0
    22                          fu_yfp:
    23  8013 a90500             	lda #5
    24  8016 8540               	sta t0
    25  8018 b738               -	lda [a6],y
    26  801a 9fe0fc1b           	sta FPACC,x
    27  801e c8                 	iny
    28  801f c8                 	iny
    29  8020 e8                 	inx
    30  8021 e8                 	inx
    31  8022 c640               	dec t0
    32  8024 d0f2               	bne -
    33  8026 60                 	rts
    34                          fu_yarg:
    35  8027 a21000             	ldx #FPARG-FPACC
    36  802a 80e7               	bra fu_yfp
    37                          
    38                          ; FACC -> the float at D_Y(A6). changes A, X, Y
    39                          fu_accy:
    40  802c a20000             	ldx #0
    41  802f bfe0fc1b           -	lda FPACC,x
    42  8033 9738               	sta [a6],y
    43  8035 c8                 	iny
    44  8036 c8                 	iny
    45  8037 e8                 	inx
    46  8038 e8                 	inx
    47  8039 e00a00             	cpx #10
    48  803c d0f1               	bne -
    49  803e 60                 	rts
    50                          
    51                          ; FP command: write A (8 bits) to the switch at IO+X -> A = FPCOND (16 bits, Z if 0)
    52                          fu_class:
    53  803f a92000             	lda #X
    54  8042 a25300             	ldx #FP_CLASS-IO
    55                          fu_fp:
    56  8045 e220               	+A8
    57  8047 9f00fc1b           	sta IO,x
    58  804b c220               	+A16
    59  804d afbffc1b           	lda FPCOND
    60  8051 29ff00             	and #$00ff
    61  8054 60                 	rts
    62                          
    63                          fu_positive:
    64  8055 203f80             	jsr fu_class
    65  8058 290300             	and #3
    66  805b d011               	bne fcerr
    67  805d 60                 	rts
    68                          
    69                          ; A = the byte limit check: D0:D1 must be 0-255 (fu_u8) or 0-65535 (fu_u16)
    70                          fu_u8:
    71  805e a504               	lda d1
    72  8060 c90001             	cmp #256
    73  8063 b009               	bcs fcerr
    74                          fu_u16:
    75  8065 a500               	lda d0
    76  8067 0502               	ora d0+2
    77  8069 0506               	ora d1+2
    78  806b d001               	bne fcerr
    79  806d 60                 	rts
    80                          
    81                          fcerr:
    82  806e a906004c4f1c       	+ERROR E_FC
    83                          
    84                          ; VA to a float / an integer (-> D0:D1), in place
    85                          fu_vaflt:
    86  8074 18a5386980008520...	+LEAD D_VA,a0
    87  8083 4c7674             	jmp toflt
    88                          fu_vaint:
    89  8086 18a5386980008520...	+LEAD D_VA,a0
    90  8095 4c1e74             	jmp toint
    91                          
    92                          ; VA (a string) -> A0 = its text, D0 = its length
    93                          fu_vastr:
    94  8098 a08400b7388520c8...	+LDD32 D_VA+4,a0
    95  80a5 a08800b7388500c8...	+LDD32 D_VA+8,d0
    96  80b2 60                 	rts
    97                          
    98                          ; Z set if the next character at A5 (after spaces) is A. fu_take also takes it
    99                          fu_isnext:
   100  80b3 48                 	pha
   101  80b4 20740f             	jsr peek
   102  80b7 68                 	pla
   103  80b8 4500               	eor d0
   104  80ba 29ff00             	and #$00ff
   105  80bd 60                 	rts
   106                          fu_take:
   107  80be 20b380             	jsr fu_isnext
   108  80c1 d009               	bne +
   109  80c3 e634d002e636       	+INC32 a5
   110  80c9 a90000             	lda #0
   111  80cc 60                 +	rts
   112                          
   113                          ; VA = an integer: fu_setsx: A (signed 16 bits); fu_set32s: D1 (signed 32 bits);
   114                          ; fu_setb: A.b; fu_setw: A.w; fu_setd1: D1 (unsigned); fu_zero: 0
   115                          fu_setsx:
   116  80cd 8504               	sta d1
   117  80cf 0a                 	asl
   118  80d0 a90000             	lda #0
   119  80d3 9001               	bcc +
   120  80d5 3a                 	dec
   121  80d6 8506               +	sta d1+2
   122  80d8 801a               	bra fu_setd0a
   123                          fu_set32s:
   124  80da a506               	lda d1+2
   125  80dc 0a                 	asl
   126  80dd a90000             	lda #0
   127  80e0 9012               	bcc fu_setd0a
   128  80e2 3a                 	dec
   129  80e3 800f               	bra fu_setd0a
   130                          fu_zero:
   131  80e5 a90000             	lda #0
   132  80e8 8003               	bra fu_setw
   133                          fu_setb:
   134  80ea 29ff00             	and #$00ff
   135                          fu_setw:
   136  80ed 8504               	sta d1
   137  80ef 6406               	stz d1+2
   138                          fu_setd1:
   139  80f1 a90000             	lda #0
   140                          fu_setd0a:
   141  80f4 8500               	sta d0
   142  80f6 8502               	sta d0+2
   143  80f8 4ceb7f             	jmp setint
   144                          
   145                          fn_sgn:
   146  80fb 20ca7f             	jsr pnum
   147  80fe a08000b738         	+LDD D_VA
   148  8103 c90100             	cmp #T_INT
   149  8106 d01a               	bne @f
   150  8108 a08600             	ldy #D_VA+6
   151  810b b738               	lda [a6],y			; the top word
   152  810d 302c               	bmi @neg
   153  810f a08400             	ldy #D_VA+4
   154  8112 1738               	ora [a6],y
   155  8114 a08800             	ldy #D_VA+8
   156  8117 1738               	ora [a6],y
   157  8119 a08a00             	ldy #D_VA+10
   158  811c 1738               	ora [a6],y
   159  811e f0ad               	beq fu_setsx
   160  8120 800f               	bra @one
   161                          @f:
   162  8122 a08400             	ldy #D_VA+4
   163  8125 201080             	jsr fu_yacc
   164  8128 203f80             	jsr fu_class
   165  812b 4a                 	lsr
   166  812c b008               	bcs @zero
   167  812e 4a                 	lsr
   168  812f b00a               	bcs @neg
   169                          @one:
   170  8131 a90100             	lda #1
   171  8134 8097               	bra fu_setsx
   172                          @zero:
   173  8136 a90000             	lda #0
   174  8139 8092               	bra fu_setsx
   175                          @neg:
   176  813b a9ffff             	lda #$ffff
   177  813e 808d               	bra fu_setsx
   178                          
   179                          ; INT(number or string): the largest integer not above it. A string that isn't a number is 0
   180                          ; (fn_round: A = the FP_FUNC command instead of D6)
   181                          fn_int:
   182  8140 a92400             	lda #X+4			; floor
   183                          fn_round:
   184  8143 48                 	pha
   185  8144 203585             	jsr pnum0
   186  8147 a08000b738         	+LDD D_VA
   187  814c c90300             	cmp #T_STR
   188  814f d00f               	bne @n
   189  8151 209880             	jsr fu_vastr
   190  8154 20de79             	jsr strnum
   191  8157 a5000502           	+TST32 d0
   192  815b f003               	beq @n
   193  815d 68                 	pla
   194  815e 8085               	bra fu_zero
   195                          @n:
   196  8160 a08000b738         	+LDD D_VA
   197  8165 c90100             	cmp #T_INT
   198  8168 f021               	beq @r
   199  816a a08400             	ldy #D_VA+4
   200  816d 201080             	jsr fu_yacc
   201  8170 68                 	pla
   202  8171 a25200             	ldx #FP_FUNC-IO
   203  8174 204580             	jsr fu_fp
   204  8177 a92000             	lda #X
   205  817a a25400             	ldx #FP_ISAVEC-IO
   206  817d 204580             	jsr fu_fp
   207  8180 292000             	and #$20
   208  8183 d008               	bne @ov
   209  8185 20e773             	jsr rdfpint
   210  8188 4ceb7f             	jmp setint
   211                          @r:
   212  818b 68                 	pla
   213  818c 60                 	rts
   214                          @ov:
   215  818d a904004c4f1c       	+ERROR E_OV
   216                          
   217                          fn_fix:
   218  8193 a92600             	lda #X+6			; toward zero
   219  8196 80ab               	bra fn_round
   220                          fn_cint:
   221  8198 a92700             	lda #X+7			; nearest
   222  819b 80a6               	bra fn_round
   223                          
   224                          fn_abs:
   225  819d 20ca7f             	jsr pnum
   226  81a0 a08000b738         	+LDD D_VA
   227  81a5 c90100             	cmp #T_INT
   228  81a8 d00a               	bne @f
   229  81aa a08600             	ldy #D_VA+6
   230  81ad b738               	lda [a6],y
   231  81af 100d               	bpl @r
   232  81b1 4cf63c             	jmp negva
   233                          @f:
   234  81b4 a08c00             	ldy #D_VA+12			; the sign and exponent word
   235  81b7 b738               	lda [a6],y
   236  81b9 29ff7f             	and #$7fff
   237  81bc 9738               	sta [a6],y
   238                          @r:
   239  81be 60                 	rts
   240                          
   241                          fn_sqr:
   242  81bf 200780             	jsr pflt
   243  81c2 203f80             	jsr fu_class
   244  81c5 290200             	and #2
   245  81c8 f003               	beq +
   246  81ca 4c6e80             	jmp fcerr
   247  81cd a92100             +	lda #X+1
   248  81d0 805f               	bra fu_fpfunc
   249                          
   250                          fn_log:
   251  81d2 200780             	jsr pflt
   252  81d5 205580             	+POSITIVE
   253  81d8 a92000             	lda #X
   254  81db a24600             	ldx #FP_LN-IO
   255  81de 8054               	bra fu_fpres
   256                          
   257                          fn_log10:
   258  81e0 200780             	jsr pflt
   259  81e3 205580             	+POSITIVE
   260  81e6 a92000             	lda #X+0
   261  81e9 8046               	bra fu_fpfunc
   262                          
   263                          fn_exp:
   264  81eb a92000             	lda #X
   265  81ee a24900             	ldx #FP_EXP-IO
   266  81f1 8035               	bra fu_pfx
   267                          fn_sin:
   268  81f3 a92000             	lda #X
   269  81f6 a24a00             	ldx #FP_SIN-IO
   270  81f9 802d               	bra fu_pfx
   271                          fn_cos:
   272  81fb a92000             	lda #X
   273  81fe a24b00             	ldx #FP_COS-IO
   274  8201 8025               	bra fu_pfx
   275                          fn_tan:
   276  8203 a92000             	lda #X
   277  8206 a24c00             	ldx #FP_TAN-IO
   278  8209 801d               	bra fu_pfx
   279                          fn_atn:
   280  820b a92000             	lda #X
   281  820e a24d00             	ldx #FP_ATN-IO
   282  8211 8015               	bra fu_pfx
   283                          fn_asn:
   284  8213 a92800             	lda #X+8
   285  8216 800d               	bra fu_pffunc
   286                          fn_acs:
   287  8218 a92900             	lda #X+9
   288  821b 8008               	bra fu_pffunc
   289                          
   290                          fn_pi:
   291  821d a93000             	lda #X+16
   292  8220 a24000             	ldx #FP_INIT-IO
   293  8223 800f               	bra fu_fpres
   294                          
   295                          ; ( number ) to FACC, then the FP command A at IO+X, then fresult (fu_pffunc: an FP_FUNC)
   296                          fu_pffunc:
   297  8225 a25200             	ldx #FP_FUNC-IO
   298                          fu_pfx:
   299  8228 48                 	pha
   300  8229 da                 	phx
   301  822a 200780             	jsr pflt
   302  822d fa                 	plx
   303  822e 68                 	pla
   304  822f 8003               	bra fu_fpres
   305                          fu_fpfunc:
   306  8231 a25200             	ldx #FP_FUNC-IO
   307                          fu_fpres:
   308  8234 204580             	jsr fu_fp
   309                          ; FACC -> VA, after checking it
   310                          fresult:
   311  8237 20c073             	jsr fcheck
   312  823a a08400             	ldy #D_VA+4
   313  823d 202c80             	jsr fu_accy
   314  8240 a90200             	lda #T_FLT
   315  8243 a080009738         	+STD D_VA
   316  8248 60                 	rts
   317                          
   318                          ; D0:D1 = 8 random bytes
   319                          fu_rnd8:
   320  8249 a20700             	ldx #7
   321  824c e220               	+A8
   322  824e 8f21fc1b           -	sta IO_RANDBYTE			; makes a new random byte
   323  8252 af21fc1b           	lda IO_RANDBYTE
   324  8256 9500               	sta d0,x
   325  8258 ca                 	dex
   326  8259 10f3               	bpl -
   327  825b c220               	+A16
   328  825d 60                 	rts
   329                          
   330                          ; RND or RND(x): a random number from 0 up to (not including) 1
   331                          fn_rnd:
   332  825e a92800             	lda #'('
   333  8261 20b380             	jsr fu_isnext
   334  8264 d003               	bne @g
   335  8266 20ca7f             	jsr pnum
   336                          @g:
   337  8269 204982             	jsr fu_rnd8
   338  826c a502               	lda d0+2
   339  826e 29ff3f             	and #$3fff			; 62 bits
   340  8271 8502               	sta d0+2
   341  8273 20ce73             	jsr wrfpint
   342  8276 a92000             	lda #X
   343  8279 a24700             	ldx #FP_ILOAD-IO
   344  827c 204580             	jsr fu_fp
   345  827f a900008500a90040...	+LDI32 $40000000,d0		; 2^62
   346  8289 64046406           	+CLR32 d1
   347  828d 20ce73             	jsr wrfpint
   348  8290 a96000             	lda #XA
   349  8293 a24700             	ldx #FP_ILOAD-IO
   350  8296 204580             	jsr fu_fp
   351  8299 a92000             	lda #X
   352  829c a24300             	ldx #FP_DIV-IO
   353  829f 8093               	bra fu_fpres
   354                          
   355                          ; ---------------------------------------------------------------- time
   356                          
   357                          ; TIMEGET: read the clock. TIME$ and the TIME... variables all describe that moment
   358                          st_timeget:
   359  82a1 e220               	+A8
   360  82a3 8fb2fc1b           	sta IO_CLOCK_UPDATE
   361  82a7 c220               	+A16
   362  82a9 60                 	rts
   363                          
   364                          ; a clock byte at A0 -> VA
   365                          tbyte:
   366  82aa a720               	lda [a0]
   367  82ac 4cea80             	jmp fu_setb
   368                          ; a 16 bit little endian clock value at A0 -> D1
   369                          tword:
   370  82af a720               	lda [a0]
   371  82b1 8504               	sta d1
   372  82b3 6406               	stz d1+2
   373  82b5 60                 	rts
   374                          
   375                          fn_tyear:
   376  82b6 afaffc1b           	lda IO_CLOCK_YEAR
   377  82ba 4ced80             	jmp fu_setw
   378                          fn_tms:
   379  82bd afa8fc1b           	lda IO_CLOCK_MS
   380  82c1 4ced80             	jmp fu_setw
   381                          fn_tmonth:
   382  82c4 afadfc1b           	lda IO_CLOCK_MONTH
   383  82c8 4cea80             	jmp fu_setb
   384                          fn_tdom:
   385  82cb afaefc1b           	lda IO_CLOCK_DOM
   386  82cf 4cea80             	jmp fu_setb
   387                          fn_tdow:
   388  82d2 afb1fc1b           	lda IO_CLOCK_DOW
   389  82d6 4cea80             	jmp fu_setb
   390                          fn_thour:
   391  82d9 afaafc1b           	lda IO_CLOCK_HOUR
   392  82dd 4cea80             	jmp fu_setb
   393                          fn_tminute:
   394  82e0 afabfc1b           	lda IO_CLOCK_MINUTE
   395  82e4 4cea80             	jmp fu_setb
   396                          fn_tsecond:
   397  82e7 afacfc1b           	lda IO_CLOCK_SECOND
   398  82eb 4cea80             	jmp fu_setb
   399                          fn_tepoch:
   400  82ee a20200             	ldx #2				; 8 bytes, little endian: low long -> D1, high -> D0
   401  82f1 bfa0fc1b           -	lda IO_CLOCK_EPOCH,x
   402  82f5 9504               	sta d1,x
   403  82f7 bfa4fc1b           	lda IO_CLOCK_EPOCH+4,x
   404  82fb 9500               	sta d0,x
   405  82fd ca                 	dex
   406  82fe ca                 	dex
   407  82ff 10f0               	bpl -
   408  8301 4ceb7f             	jmp setint
   409                          
   410                          ; D1.W as D2.W decimal digits (with leading zeros, more digits if it needs them) at A1
   411                          ; (A1 advances). keeps D0-D3/A0
   412                          tdec:
   413  8304 a504               	lda d1
   414  8306 8560               	sta rt_x
   415  8308 a20000             	ldx #0				; digits (pushed on the stack, last first)
   416                          @l:
   417  830b 6462               	stz rt_x+2
   418  830d a90a00             	lda #10
   419  8310 8564               	sta rt_y
   420  8312 da                 	phx
   421  8313 206300             	jsr rt_divu16
   422  8316 fa                 	plx
   423  8317 a56a               	lda rt_r+2
   424  8319 093000             	ora #'0'
   425  831c 48                 	pha
   426  831d e8                 	inx
   427  831e a568               	lda rt_r
   428  8320 8560               	sta rt_x
   429  8322 d0e7               	bne @l
   430                          @z:
   431  8324 e408               	cpx d2
   432  8326 b007               	bcs @c
   433  8328 a93000             	lda #'0'
   434  832b 48                 	pha
   435  832c e8                 	inx
   436  832d 80f5               	bra @z
   437                          @c:
   438  832f 68                 	pla
   439  8330 203783             	jsr fu_put1
   440  8333 ca                 	dex
   441  8334 d0f9               	bne @c
   442  8336 60                 	rts
   443                          
   444                          ; the byte A at A1, A1 + 1
   445                          fu_put1:
   446  8337 e220               	+A8
   447  8339 8724               	sta [a1]
   448  833b c220               	+A16
   449  833d e624d002e626       	+INC32 a1
   450  8343 60                 	rts
   451                          
   452                          ; TIME$: the time in ISO 8601 form, YYYY-MM-DDTHH:MM:SS.mmm (local time)
   453                          fn_time:
   454  8344 18a5386900018524...	+LEAD D_NUMBUF,a1
   455  8353 a20000             	ldx #0
   456                          @l:
   457  8356 da                 	phx
   458  8357 bdb483             	lda fu_ttab+3,x			; added to it
   459  835a 29ff00             	and #$00ff
   460  835d 8504               	sta d1
   461  835f bdb283             	lda fu_ttab+1,x			; digits
   462  8362 29ff00             	and #$00ff
   463  8365 8508               	sta d2
   464  8367 bdb183             	lda fu_ttab,x			; the clock field
   465  836a 29ff00             	and #$00ff
   466  836d aa                 	tax
   467  836e bf00fc1b           	lda IO,x
   468  8372 a408               	ldy d2
   469  8374 c00200             	cpy #2
   470  8377 d003               	bne @w
   471  8379 29ff00             	and #$00ff			; 2 digits: a byte
   472                          @w:
   473  837c 18                 	clc
   474  837d 6504               	adc d1
   475  837f 8504               	sta d1
   476  8381 200483             	jsr tdec
   477  8384 fa                 	plx
   478  8385 bdb383             	lda fu_ttab+2,x			; what follows it
   479  8388 29ff00             	and #$00ff
   480  838b f009               	beq @e
   481  838d 203783             	jsr fu_put1
   482  8390 e8                 	inx
   483  8391 e8                 	inx
   484  8392 e8                 	inx
   485  8393 e8                 	inx
   486  8394 80c0               	bra @l
   487                          @e:
   488  8396 18a5386900018520...	+LEAD D_NUMBUF,a0
   489  83a5 38                 	sec
   490  83a6 a524               	lda a1
   491  83a8 e520               	sbc a0
   492  83aa 8500               	sta d0
   493  83ac 6402               	stz d0+2
   494  83ae 4c1b88             	jmp copystr
   495                          
   496                          fu_ttab:				; clock field, digits, what follows, added to it
   497  83b1 af042d00           	!byte IO_CLOCK_YEAR-IO, 4, '-', 0
   498  83b5 ad022d01           	!byte IO_CLOCK_MONTH-IO, 2, '-', 1
   499  83b9 ae025400           	!byte IO_CLOCK_DOM-IO, 2, 'T', 0
   500  83bd aa023a00           	!byte IO_CLOCK_HOUR-IO, 2, ':', 0
   501  83c1 ab023a00           	!byte IO_CLOCK_MINUTE-IO, 2, ':', 0
   502  83c5 ac022e00           	!byte IO_CLOCK_SECOND-IO, 2, '.', 0
   503  83c9 a8030000           	!byte IO_CLOCK_MS-IO, 3, 0, 0
   504                          
   505                          ; RNDBYTE or RNDBYTE(): a random byte, 0-255
   506                          fn_rndbyte:
   507  83cd a92800             	lda #'('
   508  83d0 20be80             	jsr fu_take
   509  83d3 d008               	bne @g
   510  83d5 a92900850020850f   	+EXPECT ')'
   511                          @g:
   512  83dd e220               	+A8
   513  83df 8f21fc1b           	sta IO_RANDBYTE
   514  83e3 af21fc1b           	lda IO_RANDBYTE
   515  83e7 c220               	+A16
   516  83e9 4cea80             	jmp fu_setb
   517                          
   518                          ; IRND(limit): a random integer from 0 to limit-1 (limit 1 or more, up to 64 bits)
   519                          fn_irnd:
   520  83ec 20ca7f             	jsr pnum
   521  83ef 208680             	jsr fu_vaint
   522  83f2 a502               	lda d0+2
   523  83f4 3038               	bmi @fc
   524  83f6 0500               	ora d0
   525  83f8 0504               	ora d1
   526  83fa 0506               	ora d1+2
   527  83fc f030               	beq @fc
   528  83fe a5008508a502850a   	+MOV32 d0,d2			; the limit
   529  8406 a504850ca506850e   	+MOV32 d1,d3
   530  840e 204982             	jsr fu_rnd8			; 64 random bits, top bit cleared (so it's positive)
   531  8411 a502               	lda d0+2
   532  8413 29ff7f             	and #$7fff
   533  8416 8502               	sta d0+2
   534  8418 201276             	jsr divs64			; the remainder
   535  841b a5088500a50a8502   	+MOV32 d2,d0
   536  8423 a50c8504a50e8506   	+MOV32 d3,d1
   537  842b 4ceb7f             	jmp setint
   538                          @fc:
   539  842e 4c6e80             	jmp fcerr
   540                          
   541                          ; ROOT(x, n): the nth root of x (an odd root of a negative number is negative)
   542                          fn_root:
   543  8431 a92800850020850f   	+EXPECT '('
   544  8439 20327f             	jsr evalnum
   545  843c 207480             	jsr fu_vaflt
   546  843f a08e00b738488888...	+PUSHVA
   547  844c a92c00850020850f   	+EXPECT ','
   548  8454 20327f             	jsr evalnum
   549  8457 a92900850020850f   	+EXPECT ')'
   550  845f a09000689738c8c8...	+POPVB				; VB = x, VA = n
   551  846c 207480             	jsr fu_vaflt
   552                          	; VC = 1/n
   553  846f a08400             	ldy #D_VA+4
   554  8472 202780             	jsr fu_yarg
   555  8475 a96000             	lda #XA
   556  8478 a25300             	ldx #FP_CLASS-IO
   557  847b 204580             	jsr fu_fp
   558  847e 4a                 	lsr
   559  847f 9003               	bcc +
   560  8481 4c6e80             	jmp fcerr
   561                          +
   562  8484 a92100             	lda #X+1
   563  8487 a24000             	ldx #FP_INIT-IO
   564  848a 204580             	jsr fu_fp
   565  848d a92000             	lda #X
   566  8490 a24300             	ldx #FP_DIV-IO
   567  8493 204580             	jsr fu_fp
   568  8496 a0a400             	ldy #D_VC+4
   569  8499 202c80             	jsr fu_accy
   570  849c 641c               	stz d7				; negate the result?
   571  849e a09400             	ldy #D_VB+4
   572  84a1 201080             	jsr fu_yacc
   573  84a4 203f80             	jsr fu_class
   574  84a7 290200             	and #2
   575  84aa f049               	beq @pos
   576                          	; x < 0: n has to be an odd integer. FACC = n, FARG = n rounded
   577  84ac a08400             	ldy #D_VA+4
   578  84af 201080             	jsr fu_yacc
   579  84b2 a92700             	lda #X+7
   580  84b5 a25200             	ldx #FP_FUNC-IO
   581  84b8 204580             	jsr fu_fp
   582  84bb a20800             	ldx #8
   583  84be bfe0fc1b           -	lda FPACC,x
   584  84c2 9ff0fc1b           	sta FPARG,x
   585  84c6 ca                 	dex
   586  84c7 ca                 	dex
   587  84c8 10f4               	bpl -
   588  84ca a08400             	ldy #D_VA+4
   589  84cd 201080             	jsr fu_yacc
   590  84d0 a92000             	lda #X
   591  84d3 a24f00             	ldx #FP_CMP-IO
   592  84d6 204580             	jsr fu_fp
   593  84d9 4a                 	lsr
   594  84da 9035               	bcc @fc				; not an integer
   595  84dc 208680             	jsr fu_vaint
   596  84df a504               	lda d1
   597  84e1 4a                 	lsr
   598  84e2 902d               	bcc @fc				; even
   599  84e4 a09400             	ldy #D_VB+4
   600  84e7 201080             	jsr fu_yacc
   601  84ea a92200             	lda #X+2			; |x|
   602  84ed a25200             	ldx #FP_FUNC-IO
   603  84f0 204580             	jsr fu_fp
   604  84f3 e61c               	inc d7
   605                          @pos:
   606  84f5 a0a400             	ldy #D_VC+4
   607  84f8 202780             	jsr fu_yarg
   608  84fb a92000             	lda #X
   609  84fe a24e00             	ldx #FP_POW-IO
   610  8501 204580             	jsr fu_fp
   611  8504 a51c               	lda d7
   612  8506 d003               	bne +
   613  8508 4c3782             	jmp fresult
   614  850b a92300             +	lda #X+3			; negate
   615  850e 4c3182             	jmp fu_fpfunc
   616                          @fc:
   617  8511 4c6e80             	jmp fcerr
   618                          
   619                          fn_peek:
   620  8514 a92800850020850f   	+EXPECT '('
   621  851c 20697f             	jsr evaladdr
   622  851f a92900850020850f   	+EXPECT ')'
   623  8527 a704               	lda [d1]
   624  8529 4cea80             	jmp fu_setb
   625                          
   626                          fn_fre:
   627  852c 203585             	jsr pnum0
   628  852f 20e803             	jsr fre
   629  8532 4ceb7f             	jmp setint
   630                          
   631                          ; ( anything ), ignored
   632                          pnum0:
   633  8535 a92800850020850f   	+EXPECT '('
   634  853d 20343b             	jsr eval
   635  8540 a92900850020850f   	+EXPECT ')'
   636  8548 60                 	rts
   637                          
   638                          fn_pos:
   639  8549 203585             	jsr pnum0
   640  854c af14fc1b           	lda IO_CON_CURSORH		; 0 = the first column, like LOCATE
   641  8550 4cea80             	jmp fu_setb
   642                          
   643                          fn_lomem:
   644  8553 a5388504a53a8506   	+MOV32 a6,d1
   645  855b 4cf180             	jmp fu_setd1
   646                          fn_himem:
   647  855e a00800b7388504c8...	+LDD32 D_HIMEM,d1
   648  856b 4cf180             	jmp fu_setd1
   649                          
   650                          ; ---------------------------------------------------------------- CALL
   651                          
   652                          ; CALL address [, A [, X [, Y]]]    (a statement)
   653                          ; CALL(address [, A ...])           (a function: X:A when it returns, X the high word)
   654                          ; JSL to the address in native mode, A/X/Y 16 bits, D = 0, DB = its bank. It returns with RTL
   655                          docall:
   656  856e a90000             	lda #0
   657  8571 800b               	bra callcore
   658                          fn_call:
   659  8573 a92800850020850f   	+EXPECT '('
   660  857b a90100             	lda #1
   661                          callcore:
   662  857e 48                 	pha				; the form
   663  857f 20697f             	jsr evaladdr
   664  8582 d406d404           	+PUSH32 d1			; the address
   665  8586 f40000             	pea 0				; the count (in bytes)
   666  8589 f40000             	pea 0				; Y
   667  858c f40000             	pea 0				; X
   668  858f f40000             	pea 0				; A: the frame is S+1: A, X, Y, count, address, form
   669                          @l:
   670  8592 a92c00             	lda #','
   671  8595 20be80             	jsr fu_take
   672  8598 d020               	bne @e
   673  859a 20547f             	jsr evalint
   674  859d a307               	lda 7,s
   675  859f c90600             	cmp #6
   676  85a2 9003               	bcc +
   677  85a4 4c6e80             	jmp fcerr			; more than three
   678  85a7 3b                 +	tsc
   679  85a8 18                 	clc
   680  85a9 6307               	adc 7,s
   681  85ab aa                 	tax
   682  85ac a504               	lda d1
   683  85ae 9f010000           	sta+3 1,x			; bank 0: the frame
   684  85b2 a307               	lda 7,s
   685  85b4 1a                 	inc
   686  85b5 1a                 	inc
   687  85b6 8307               	sta 7,s
   688  85b8 80d8               	bra @l
   689                          @e:
   690  85ba a30d               	lda 13,s
   691  85bc f008               	beq @go
   692  85be a92900850020850f   	+EXPECT ')'
   693                          @go:
   694  85c6 d436d434           	+PUSH32 a5			; (the frame is now at S+9)
   695  85ca d43ad438           	+PUSH32 a6
   696  85ce 4b                 	phk				; the return address (S+12)
   697  85cf f4f185             	pea @ret-1
   698  85d2 e220               	+A8
   699  85d4 a316               	lda 22,s			; the bank of the routine, for the RTL (S+13)
   700  85d6 48                 	pha
   701  85d7 c220               	+A16
   702  85d9 a315               	lda 21,s			; the address - 1 (S+15)
   703  85db 3a                 	dec
   704  85dc 48                 	pha
   705  85dd e220               	+A8
   706  85df a319               	lda 25,s			; DB = the routine's bank
   707  85e1 48                 	pha
   708  85e2 ab                 	plb
   709  85e3 c220               	+A16
   710  85e5 a90000             	lda #0
   711  85e8 5b                 	tcd
   712  85e9 a313               	lda 19,s			; Y
   713  85eb a8                 	tay
   714  85ec a311               	lda 17,s			; X
   715  85ee aa                 	tax
   716  85ef a30f               	lda 15,s			; A
   717  85f1 6b                 	rtl				; "JSL" to the routine
   718                          @ret:
   719  85f2 c238               	rep #$38			; back: 16 bits, binary
   720  85f4 4b                 	phk
   721  85f5 ab                 	plb
   722  85f6 48                 	pha
   723  85f7 a90002             	lda #BDP
   724  85fa 5b                 	tcd
   725  85fb 68                 	pla
   726  85fc 8504               	sta d1
   727  85fe 8606               	stx d1+2
   728  8600 68853868853a       	+POP32 a6
   729  8606 688534688536       	+POP32 a5
   730  860c 3b                 	tsc
   731  860d 18                 	clc
   732  860e 690e00             	adc #14
   733  8611 1b                 	tcs
   734  8612 4cda80             	jmp fu_set32s
   735                          
   736                          ; ---------------------------------------------------------------- string functions
   737                          
   738                          fn_len:
   739  8615 20d77f             	jsr pstrarg
   740  8618 a08800b7388504c8...	+LDD32 D_VA+8,d1
   741  8625 4cf180             	jmp fu_setd1
   742                          
   743                          fn_asc:
   744  8628 20d77f             	jsr pstrarg
   745  862b a08800b738c8c817...	+TSTD32 D_VA+8
   746  8634 d003               	bne +
   747  8636 4c6e80             	jmp fcerr
   748  8639 209880             +	jsr fu_vastr
   749  863c a720               	lda [a0]
   750  863e 4cea80             	jmp fu_setb
   751                          
   752                          ; VAL(string): the number at the start of it (0 if none)
   753                          fn_val:
   754  8641 20d77f             	jsr pstrarg
   755  8644 209880             	jsr fu_vastr
   756  8647 4cde79             	jmp strnum
   757                          
   758                          fn_chr:
   759  864a 20ca7f             	jsr pnum
   760  864d 208680             	jsr fu_vaint
   761  8650 205e80             	jsr fu_u8
   762  8653 a504               	lda d1
   763  8655 8508               	sta d2
   764  8657 a90100             	lda #1
   765  865a 4c758a             	jmp fu_fill
   766                          
   767                          fn_str:
   768  865d 20ca7f             	jsr pnum
   769  8660 203677             	jsr numtext
   770  8663 6408               	stz d2				; add a space?
   771  8665 a720               	lda [a0]
   772  8667 29ff00             	and #$00ff
   773  866a c92d00             	cmp #'-'
   774  866d f002               	beq +
   775  866f e608               	inc d2
   776  8671 a00000             +	ldy #0
   777  8674 b720               -	lda [a0],y
   778  8676 29ff00             	and #$00ff
   779  8679 f003               	beq +
   780  867b c8                 	iny
   781  867c 80f6               	bra -
   782  867e 98                 +	tya				; (the digits are copied without the 68000's extra zero)
   783  867f 18                 	clc
   784  8680 6508               	adc d2
   785  8682 8500               	sta d0
   786  8684 6402               	stz d0+2
   787  8686 a5208528a522852a   	+MOV32 a0,a2
   788  868e 20267b             	jsr mkstr
   789  8691 a5208524a5228526   	+MOV32 a0,a1
   790  8699 a508               	lda d2
   791  869b f00e               	beq +
   792  869d a92000             	lda #' '
   793  86a0 203783             	jsr fu_put1
   794  86a3 a500d002c602c600   	+DEC32 d0
   795  86ab a5288520a52a8522   +	+MOV32 a2,a0
   796  86b3 4ce07a             	jmp copyb
   797                          
   798                          ; ( string , n ) -> VA = the string, D1 = n (0-65535)
   799                          strn:
   800  86b6 a92800850020850f   	+EXPECT '('
   801  86be 20437f             	jsr evalstr
   802  86c1 a08e00b738488888...	+PUSHVA
   803  86ce a92c00850020850f   	+EXPECT ','
   804  86d6 20547f             	jsr evalint
   805  86d9 206580             	jsr fu_u16
   806  86dc d404               	pei (d1)
   807  86de a92900850020850f   	+EXPECT ')'
   808  86e6 fa                 	plx
   809  86e7 a08000             	ldy #D_VA			; the string back into VA (the 68000 also leaves it in VB)
   810  86ea 68                 -	pla
   811  86eb 9738               	sta [a6],y
   812  86ed c8                 	iny
   813  86ee c8                 	iny
   814  86ef c09000             	cpy #D_VA+16
   815  86f2 d0f6               	bne -
   816  86f4 8604               	stx d1
   817  86f6 6406               	stz d1+2
   818  86f8 60                 	rts
   819                          
   820                          fn_left:
   821  86f9 20b686             	jsr strn
   822  86fc a08800             	ldy #D_VA+8
   823  86ff a504               	lda d1
   824  8701 d738               	cmp [a6],y
   825  8703 b002               	bcs +
   826  8705 9738               	sta [a6],y
   827  8707 60                 +	rts
   828                          
   829                          fn_right:
   830  8708 20b686             	jsr strn
   831  870b a08800             	ldy #D_VA+8
   832  870e a504               	lda d1
   833  8710 d738               	cmp [a6],y
   834  8712 b00d               	bcs +
   835  8714 b738               	lda [a6],y
   836  8716 38                 	sec
   837  8717 e504               	sbc d1
   838  8719 48                 	pha
   839  871a a504               	lda d1
   840  871c 9738               	sta [a6],y
   841  871e 68                 	pla
   842  871f 8001               	bra fu_vaadd
   843  8721 60                 +	rts
   844                          
   845                          ; D_VA+4 (the string pointer) + A
   846                          fu_vaadd:
   847  8722 18                 	clc
   848  8723 a08400             	ldy #D_VA+4
   849  8726 7738               	adc [a6],y
   850  8728 9738               	sta [a6],y
   851  872a c8                 	iny
   852  872b c8                 	iny
   853  872c b738               	lda [a6],y
   854  872e 690000             	adc #0
   855  8731 9738               	sta [a6],y
   856  8733 60                 	rts
   857                          
   858                          ; MID$(string, start [, length])
   859                          fn_mid:
   860  8734 a92800850020850f   	+EXPECT '('
   861  873c 20437f             	jsr evalstr
   862  873f a08e00b738488888...	+PUSHVA
   863  874c a92c00850020850f   	+EXPECT ','
   864  8754 20547f             	jsr evalint
   865  8757 206580             	jsr fu_u16
   866  875a a504               	lda d1
   867  875c d003               	bne +
   868  875e 4c6e80             	jmp fcerr
   869  8761 d404               +	pei (d1)			; start
   870  8763 a9ffff             	lda #65535			; the length if none is given
   871  8766 8504               	sta d1
   872  8768 a92c00             	lda #','
   873  876b 20be80             	jsr fu_take
   874  876e d006               	bne @nl
   875  8770 20547f             	jsr evalint
   876  8773 206580             	jsr fu_u16
   877                          @nl:
   878  8776 d404               	pei (d1)
   879  8778 a92900850020850f   	+EXPECT ')'
   880  8780 68                 	pla
   881  8781 8514               	sta d5				; length
   882  8783 68                 	pla
   883  8784 8518               	sta d6				; start
   884  8786 a08000             	ldy #D_VA
   885  8789 68                 -	pla
   886  878a 9738               	sta [a6],y
   887  878c c8                 	iny
   888  878d c8                 	iny
   889  878e c09000             	cpy #D_VA+16
   890  8791 d0f6               	bne -
   891  8793 a08800             	ldy #D_VA+8
   892  8796 a518               	lda d6
   893  8798 3a                 	dec
   894  8799 d738               	cmp [a6],y
   895  879b 9006               	bcc @in
   896  879d a90000             	lda #0				; past the end
   897  87a0 9738               	sta [a6],y
   898  87a2 60                 	rts
   899                          @in:
   900  87a3 8504               	sta d1
   901  87a5 202287             	jsr fu_vaadd
   902  87a8 a08800             	ldy #D_VA+8
   903  87ab b738               	lda [a6],y
   904  87ad 38                 	sec
   905  87ae e504               	sbc d1				; what's left
   906  87b0 c514               	cmp d5
   907  87b2 9002               	bcc +
   908  87b4 a514               	lda d5
   909  87b6 9738               +	sta [a6],y
   910  87b8 60                 	rts
   911                          
   912                          ; D0:D1 as hex digits (at least D2.W of them) -> A0 text, D0 length
   913                          hextext:
   914  87b9 a02801             	ldy #D_NUMBUF+40
   915  87bc a90000             	lda #0
   916  87bf e220               	+A8
   917  87c1 9738               	sta [a6],y
   918  87c3 c220               	+A16
   919  87c5 640c               	stz d3				; digits
   920                          @l:
   921  87c7 88                 	dey
   922  87c8 a504               	lda d1
   923  87ca 290f00             	and #15
   924  87cd aa                 	tax
   925  87ce bd0b88             	lda fu_hexdig,x
   926  87d1 e220               	+A8
   927  87d3 9738               	sta [a6],y
   928  87d5 c220               	+A16
   929  87d7 e60c               	inc d3
   930  87d9 a20400             	ldx #4
   931  87dc 4602               -	lsr d0+2
   932  87de 6600               	ror d0
   933  87e0 6606               	ror d1+2
   934  87e2 6604               	ror d1
   935  87e4 ca                 	dex
   936  87e5 d0f5               	bne -
   937  87e7 a50c               	lda d3
   938  87e9 c508               	cmp d2
   939  87eb 90da               	bcc @l
   940  87ed a500               	lda d0
   941  87ef 0502               	ora d0+2
   942  87f1 0504               	ora d1
   943  87f3 0506               	ora d1+2
   944  87f5 d0d0               	bne @l
   945  87f7 98                 	tya
   946  87f8 18                 	clc
   947  87f9 6538               	adc a6
   948  87fb 8520               	sta a0
   949  87fd a53a               	lda a6+2
   950  87ff 690000             	adc #0
   951  8802 8522               	sta a0+2
   952  8804 a50c               	lda d3
   953  8806 8500               	sta d0
   954  8808 6402               	stz d0+2
   955  880a 60                 	rts
   956                          fu_hexdig:
   957  880b 3031323334353637...	!tx "0123456789ABCDEF"
   958                          
   959                          ; VA = a temporary copy of D0 bytes at A0
   960                          copystr:
   961  881b a5208528a522852a   	+MOV32 a0,a2
   962  8823 20267b             	jsr mkstr
   963  8826 a5208524a5228526   	+MOV32 a0,a1
   964  882e a5288520a52a8522   	+MOV32 a2,a0
   965  8836 4ce07a             	jmp copyb
   966                          
   967                          ; HEX$(n): hex digits without leading zeros. A negative number is shown as its 64 bit
   968                          ; two's complement (HEX$(-1) = "FFFFFFFFFFFFFFFF")
   969                          fn_hex:
   970  8839 20ca7f             	jsr pnum
   971  883c 208680             	jsr fu_vaint
   972  883f a90100             	lda #1
   973  8842 8508               	sta d2
   974  8844 20b987             	jsr hextext
   975  8847 80d2               	bra copystr
   976                          
   977                          ; DEC(hex string): its value. A $, 0x or &H in front or an h after are allowed. Anything
   978                          ; else that isn't hex gives 0
   979                          fn_dec:
   980  8849 20d77f             	jsr pstrarg
   981  884c 209880             	jsr fu_vastr
   982  884f a500               	lda d0				; (a string is 65535 bytes at most)
   983  8851 c93f00             	cmp #63
   984  8854 9003               	bcc +
   985  8856 a93f00             	lda #63
   986  8859 8540               +	sta t0
   987  885b 18a5386940018524...	+LEAD D_SCRATCH,a1
   988  886a a00000             	ldy #0
   989  886d e220               	+A8
   990  886f c440               -	cpy t0
   991  8871 f007               	beq +
   992  8873 b720               	lda [a0],y
   993  8875 9724               	sta [a1],y
   994  8877 c8                 	iny
   995  8878 80f5               	bra -
   996  887a a900               +	lda #0
   997  887c 9724               	sta [a1],y
   998  887e c220               	+A16
   999  8880 a5248520a5268522   	+MOV32 a1,a0
  1000  8888 207410             	jsr peeka0
  1001  888b a500               	lda d0
  1002  888d 29ff00             	and #$00ff
  1003  8890 c92400             	cmp #'$'
  1004  8893 f02c               	beq @p1
  1005  8895 c92600             	cmp #'&'
  1006  8898 f014               	beq @amp
  1007  889a c93000             	cmp #'0'
  1008  889d d028               	bne @num
  1009  889f 200789             	jsr fu_dec1
  1010  88a2 c97800             	cmp #'x'
  1011  88a5 f014               	beq @p2
  1012  88a7 c95800             	cmp #'X'
  1013  88aa f00f               	beq @p2
  1014  88ac 8019               	bra @num
  1015                          @amp:
  1016  88ae 200789             	jsr fu_dec1
  1017  88b1 c94800             	cmp #'H'
  1018  88b4 f005               	beq @p2
  1019  88b6 c96800             	cmp #'h'
  1020  88b9 d049               	bne @zero
  1021                          @p2:
  1022  88bb e620d002e622       	+INC32 a0
  1023                          @p1:
  1024  88c1 e620d002e622       	+INC32 a0
  1025                          @num:
  1026  88c7 20e677             	jsr hexnum
  1027  88ca a508               	lda d2
  1028  88cc f036               	beq @zero
  1029  88ce a720               	lda [a0]
  1030  88d0 29ff00             	and #$00ff
  1031  88d3 c96800             	cmp #'h'
  1032  88d6 f005               	beq @h
  1033  88d8 c94800             	cmp #'H'
  1034  88db d006               	bne @e
  1035                          @h:
  1036  88dd e620d002e622       	+INC32 a0
  1037                          @e:
  1038  88e3 d402d400           	+PUSH32 d0
  1039  88e7 d406d404           	+PUSH32 d1
  1040  88eb 207410             	jsr peeka0
  1041  88ee 688504688506       	+POP32 d1
  1042  88f4 688500688502       	+POP32 d0
  1043  88fa a720               	lda [a0]
  1044  88fc 29ff00             	and #$00ff
  1045  88ff d003               	bne @zero
  1046  8901 4ceb7f             	jmp setint
  1047                          @zero:
  1048  8904 4ce580             	jmp fu_zero
  1049                          ; A = the byte at 1(A0)
  1050                          fu_dec1:
  1051  8907 a00100             	ldy #1
  1052  890a b720               	lda [a0],y
  1053  890c 29ff00             	and #$00ff
  1054  890f 60                 	rts
  1055                          
  1056                          ; INSTR([start,] string, find): where find is in string (1 = the first character), or 0
  1057                          fn_instr:
  1058  8910 a92800850020850f   	+EXPECT '('
  1059  8918 f40000             	pea 0
  1060  891b f40100             	pea 1				; start
  1061  891e 20343b             	jsr eval
  1062  8921 a08000b738         	+LDD D_VA
  1063  8926 c90300             	cmp #T_STR
  1064  8929 f026               	beq @s
  1065  892b 208680             	jsr fu_vaint
  1066  892e a500               	lda d0
  1067  8930 0502               	ora d0+2
  1068  8932 f003               	beq +
  1069  8934 4c6e80             	jmp fcerr
  1070                          +
  1071  8937 a504               	lda d1
  1072  8939 0506               	ora d1+2
  1073  893b d003               	bne +
  1074  893d 4c6e80             	jmp fcerr
  1075                          +
  1076  8940 68                 	pla
  1077  8941 68                 	pla
  1078  8942 d406d404           	+PUSH32 d1
  1079  8946 a92c00850020850f   	+EXPECT ','
  1080  894e 20437f             	jsr evalstr
  1081                          @s:
  1082  8951 a08e00b738488888...	+PUSHVA
  1083  895e a92c00850020850f   	+EXPECT ','
  1084  8966 20437f             	jsr evalstr
  1085  8969 a92900850020850f   	+EXPECT ')'
  1086  8971 a09000689738c8c8...	+POPVB
  1087  897e 688514688516       	+POP32 d5			; start
  1088  8984 a09400b7388520c8...	+LDD32 D_VB+4,a0		; string
  1089  8991 a09800b7388500c8...	+LDD32 D_VB+8,d0
  1090  899e a08400b7388524c8...	+LDD32 D_VA+4,a1		; find
  1091  89ab a08800b7388504c8...	+LDD32 D_VA+8,d1
  1092  89b8 38                 	sec				; last place it could start (0 based)
  1093  89b9 a500               	lda d0
  1094  89bb e504               	sbc d1
  1095  89bd 8508               	sta d2
  1096  89bf a502               	lda d0+2
  1097  89c1 e506               	sbc d1+2
  1098  89c3 850a               	sta d2+2
  1099  89c5 9056               	bcc @no
  1100  89c7 a514850ca516850e   	+MOV32 d5,d3
  1101  89cf a50cd002c60ec60c   	+DEC32 d3			; place (0 based)
  1102                          @l:
  1103  89d7 a50ac50ed004a508...	+CMP32 d3,d2
  1104  89e1 903a               	bcc @no
  1105  89e3 18                 	clc
  1106  89e4 a520               	lda a0
  1107  89e6 650c               	adc d3
  1108  89e8 8528               	sta a2
  1109  89ea a522               	lda a0+2
  1110  89ec 650e               	adc d3+2
  1111  89ee 852a               	sta a2+2
  1112  89f0 a00000             	ldy #0
  1113                          @c:
  1114  89f3 c404               	cpy d1
  1115  89f5 f00d               	beq @yes
  1116  89f7 e220               	+A8
  1117  89f9 b728               	lda [a2],y
  1118  89fb d724               	cmp [a1],y
  1119  89fd c220               	+A16
  1120  89ff d014               	bne @n
  1121  8a01 c8                 	iny
  1122  8a02 80ef               	bra @c
  1123                          @yes:
  1124  8a04 a50c8504a50e8506   	+MOV32 d3,d1
  1125  8a0c e604d002e606       	+INC32 d1
  1126  8a12 4cf180             	jmp fu_setd1
  1127                          @n:
  1128  8a15 e60cd002e60e       	+INC32 d3
  1129  8a1b 80ba               	bra @l
  1130                          @no:
  1131  8a1d 4ce580             	jmp fu_zero
  1132                          @fc:
  1133  8a20 4c6e80             	jmp fcerr
  1134                          
  1135                          ; STRING$(n, character code or string)
  1136                          fn_string:
  1137  8a23 a92800850020850f   	+EXPECT '('
  1138  8a2b 20547f             	jsr evalint
  1139  8a2e 206580             	jsr fu_u16
  1140  8a31 d404               	pei (d1)
  1141  8a33 a92c00850020850f   	+EXPECT ','
  1142  8a3b 20343b             	jsr eval
  1143  8a3e a92900850020850f   	+EXPECT ')'
  1144  8a46 a08000b738         	+LDD D_VA
  1145  8a4b c90300             	cmp #T_STR
  1146  8a4e d01a               	bne @n
  1147  8a50 a08800b738c8c817...	+TSTD32 D_VA+8
  1148  8a59 d003               	bne +
  1149  8a5b 4c6e80             	jmp fcerr
  1150  8a5e 209880             +	jsr fu_vastr
  1151  8a61 a720               	lda [a0]
  1152  8a63 29ff00             	and #$00ff
  1153  8a66 8508               	sta d2
  1154  8a68 800a               	bra @m
  1155                          @n:
  1156  8a6a 208680             	jsr fu_vaint
  1157  8a6d 205e80             	jsr fu_u8
  1158  8a70 a504               	lda d1
  1159  8a72 8508               	sta d2
  1160                          @m:
  1161  8a74 68                 	pla
  1162                          ; VA = A copies of the byte D2
  1163                          fu_fill:
  1164  8a75 8500               	sta d0
  1165  8a77 6402               	stz d0+2
  1166                          ; VA = D0 copies of the byte D2
  1167                          fillstr:
  1168  8a79 20267b             	jsr mkstr
  1169  8a7c a5000502           	+TST32 d0
  1170  8a80 f010               	beq @r
  1171  8a82 a00000             	ldy #0
  1172  8a85 a508               	lda d2
  1173  8a87 e220               	+A8
  1174  8a89 9720               -	sta [a0],y
  1175  8a8b c8                 	iny
  1176  8a8c c400               	cpy d0
  1177  8a8e d0f9               	bne -
  1178  8a90 c220               	+A16
  1179                          @r:
  1180  8a92 60                 	rts
  1181                          
  1182                          fn_space:
  1183  8a93 20ca7f             	jsr pnum
  1184  8a96 208680             	jsr fu_vaint
  1185  8a99 206580             	jsr fu_u16
  1186  8a9c a92000             	lda #' '
  1187  8a9f 8508               	sta d2
  1188  8aa1 a504               	lda d1
  1189  8aa3 80d0               	bra fu_fill
  1190                          
  1191                          ; (casestr: D5 = 'a' to make capitals, 'A' for small letters)
  1192                          fn_ucase:
  1193  8aa5 a96100             	lda #'a'
  1194  8aa8 8003               	bra casestr
  1195                          fn_lcase:
  1196  8aaa a94100             	lda #'A'
  1197                          casestr:
  1198  8aad 48                 	pha
  1199  8aae 20d77f             	jsr pstrarg
  1200  8ab1 68                 	pla
  1201  8ab2 8514               	sta d5
  1202  8ab4 209880             	jsr fu_vastr
  1203  8ab7 a5208528a522852a   	+MOV32 a0,a2
  1204  8abf 20267b             	jsr mkstr
  1205  8ac2 a5000502           	+TST32 d0
  1206  8ac6 f020               	beq @r
  1207  8ac8 a00000             	ldy #0
  1208                          @l:
  1209  8acb b728               	lda [a2],y
  1210  8acd 29ff00             	and #$00ff
  1211  8ad0 aa                 	tax
  1212  8ad1 38                 	sec
  1213  8ad2 e514               	sbc d5
  1214  8ad4 c91a00             	cmp #26
  1215  8ad7 8a                 	txa
  1216  8ad8 b003               	bcs +
  1217  8ada 492000             	eor #$20
  1218  8add e220               +	+A8
  1219  8adf 9720               	sta [a0],y
  1220  8ae1 c220               	+A16
  1221  8ae3 c8                 	iny
  1222  8ae4 c400               	cpy d0
  1223  8ae6 d0e3               	bne @l
  1224                          @r:
  1225  8ae8 60                 	rts
  1226                          
  1227                          ; INKEY$: the key waiting, or "" if there's none
  1228                          fn_inkey:
  1229  8ae9 64006402           	+CLR32 d0
  1230  8aed e220               	+A8
  1231  8aef af00fc1b           	lda IO_KEYQ_SIZE
  1232  8af3 c220               	+A16
  1233  8af5 29ff00             	and #$00ff
  1234  8af8 d003               	bne +
  1235  8afa 4c267b             	jmp mkstr
  1236  8afd af01fc1b           +	lda IO_KEYQ_WAITING
  1237  8b01 29ff00             	and #$00ff
  1238  8b04 8508               	sta d2
  1239  8b06 e220               	+A8
  1240  8b08 8f02fc1b           	sta IO_KEYQ_DEQUEUE
  1241  8b0c c220               	+A16
  1242  8b0e a90100             	lda #1
  1243  8b11 4c758a             	jmp fu_fill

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
    24  8b14 b190d4911692ae94...	!word st_open,st_close,st_write,st_kill,st_name,st_prefix,st_catalog,st_filer
    25  8b24 60958195           	!word st_mkdir,st_rmdir
    26                          
    27                          ; call the MLI: A = the call number, the table at FT -> D0 = the ProDOS error, Z set if
    28                          ; none (A = it too). Keeps the other pseudo registers
    29                          mli:
    30  8b28 e220               	+A8
    31  8b2a 8ff40f00           	sta+3 FTRAMP+4
    32  8b2e c220               	+A16
    33  8b30 a92210             	lda #$1022			; JSL $001010
    34  8b33 8ff00f00           	sta+3 FTRAMP
    35  8b37 a91000             	lda #(MLI_ENTRY >> 8) & $ffff
    36  8b3a 8ff20f00           	sta+3 FTRAMP+2
    37  8b3e a9000f             	lda #FT & $ffff
    38  8b41 8ff50f00           	sta+3 FTRAMP+5
    39  8b45 a9006b             	lda #$6b00 | (FT >> 16)		; the bank, RTL
    40  8b48 8ff70f00           	sta+3 FTRAMP+7
    41  8b4c 22f00f00           	jsl FTRAMP
    42  8b50 29ff00             	and #$00ff
    43  8b53 8500               	sta d0
    44  8b55 6402               	stz d0+2
    45  8b57 60                 	rts
    46                          
    47                          ; CLOSE with ref_num 0: every file the MLI has open (a cold start: files left open before
    48                          ; a reset). Keeps all but D0
    49                          mliclose0:
    50  8b58 a90100             	lda #1				; +0 1, +1 ref_num 0
    51  8b5b 8f000f00           	sta+3 FT
    52  8b5f a9cc00             	lda #$cc
    53  8b62 80c4               	bra mli
    54                          
    55                          ; store A1 as a 3 byte little endian pointer at FT+X (a parameter table field). Keeps all
    56                          ; but A
    57                          put24:
    58  8b64 a524               	lda a1
    59  8b66 9f000f00           	sta+3 FT,x
    60  8b6a a525               	lda a1+1
    61  8b6c 9f010f00           	sta+3 FT+1,x
    62  8b70 60                 	rts
    63                          
    64                          ; the ProDOS error D0.B as a BASIC error (doesn't return; ON ERROR can trap it)
    65                          ferr:
    66  8b71 a20000             	ldx #0
    67                          @l:
    68  8b74 bd938b             	lda fi_etab,x
    69  8b77 29ff00             	and #$00ff
    70  8b7a f011               	beq @io
    71  8b7c c500               	cmp d0
    72  8b7e f004               	beq @f
    73  8b80 e8                 	inx
    74  8b81 e8                 	inx
    75  8b82 80f0               	bra @l
    76                          @f:
    77  8b84 bd948b             	lda fi_etab+1,x
    78  8b87 29ff00             	and #$00ff
    79  8b8a 4c4f1c             	jmp error
    80                          @io:
    81  8b8d a924004c4f1c       	+ERROR E_IO			; $27, $52 and anything else
    82                          fi_etab:
    83  8b93 4320462150234725...	!byte $43,E_BN,$46,E_FNF,$50,E_AO,$47,E_FE,$48,E_DK,$4c,E_IE,$40,E_NM,$4b,E_NM
    84  8ba3 42294929282a452a...	!byte $42,E_TF,$49,E_TF,$28,E_DU,$45,E_DU,$2b,E_PD,$4e,E_PD,$44,E_PN,$4d,E_FC
    85  8bb3 00                 	!byte 0
    86                          
    87                          ; Y = A + D3 (the file's byte in one of the D_F... arrays), A = that byte (Z set if 0)
    88                          fi_at:
    89  8bb4 18                 	clc
    90  8bb5 650c               	adc d3
    91  8bb7 a8                 	tay
    92  8bb8 b738               	lda [a6],y
    93  8bba 29ff00             	and #$00ff
    94  8bbd 60                 	rts
    95                          
    96                          ; the byte at D_x+D3 (fi_at's Y) = A
    97                          fi_st:
    98  8bbe e220               	+A8
    99  8bc0 9738               	sta [a6],y
   100  8bc2 c220               	+A16
   101  8bc4 60                 	rts
   102                          
   103                          ; A = the ref_num of file index D3 in the high byte, A in the low (+0 pcount, +1 ref_num)
   104                          fi_pref:
   105  8bc5 48                 	pha
   106  8bc6 a9e007             	lda #D_FREF
   107  8bc9 20b48b             	jsr fi_at
   108  8bcc eb                 	xba
   109  8bcd 0301               	ora 1,s
   110  8bcf 7a                 	ply
   111  8bd0 60                 	rts
   112                          
   113                          ; a file number D0:D1 (from evalint) -> D3.L = its index (0-7); Bad file number if it isn't
   114                          ; 1-8. Keeps all but D3
   115                          fnum:
   116  8bd1 a500               	lda d0
   117  8bd3 0502               	ora d0+2
   118  8bd5 0506               	ora d1+2
   119  8bd7 d00d               	bne fi_bn
   120  8bd9 a504               	lda d1
   121  8bdb 3a                 	dec
   122  8bdc c90800             	cmp #8
   123  8bdf b005               	bcs fi_bn
   124  8be1 850c               	sta d3
   125  8be3 640e               	stz d3+2
   126  8be5 60                 	rts
   127                          fi_bn:
   128  8be6 a920004c4f1c       	+ERROR E_BN
   129                          
   130                          ; [#]n at A5 -> D3 = the index of file n (not checked for being open)
   131                          fi_hashn:
   132  8bec 20740f             	jsr peek
   133  8bef c92300             	cmp #'#'
   134  8bf2 d006               	bne @n
   135  8bf4 e634d002e636       	+INC32 a5
   136                          @n:
   137  8bfa 20547f             	jsr evalint
   138  8bfd 80d2               	bra fnum
   139                          
   140                          ; [#]n at A5 -> D3 = the index of file n, which must be open (else Bad file number), and
   141                          ; D2.L = its mode (1 INPUT, 2 OUTPUT)
   142                          fileno:
   143  8bff 20ec8b             	jsr fi_hashn
   144                          	; fall into fmode
   145                          
   146                          ; file index D3 -> D2.L = its mode (1 INPUT, 2 OUTPUT); Bad file number if it isn't open.
   147                          ; Keeps all but D2
   148                          fmode:
   149  8c02 a9e007             	lda #D_FREF
   150  8c05 20b48b             	jsr fi_at
   151  8c08 f0dc               	beq fi_bn
   152  8c0a a9e807             	lda #D_FMODE
   153  8c0d 20b48b             	jsr fi_at
   154  8c10 290300             	and #3
   155  8c13 8508               	sta d2
   156  8c15 640a               	stz d2+2
   157  8c17 60                 	rts
   158                          
   159                          ; the "#n," of PRINT # and WRITE # at A5: D_FOUT = n (a file open for output, else Bad file
   160                          ; number / Bad file mode). No # there: D_FOUT = 0 (the screen)
   161                          pfile:
   162  8c18 a0f807e220a90097...	+CLRDB D_FOUT
   163  8c23 20740f             	jsr peek
   164  8c26 c92300             	cmp #'#'
   165  8c29 d023               	bne @r
   166  8c2b 20ff8b             	jsr fileno
   167  8c2e a508               	lda d2
   168  8c30 c90200             	cmp #2
   169  8c33 d01a               	bne fi_bm
   170  8c35 a50c               	lda d3
   171  8c37 1a                 	inc
   172  8c38 a0f807e2209738c2...	+STDB D_FOUT
   173  8c41 20208d             	jsr stmtend			; a comma, or nothing (PRINT #1: a new line)
   174  8c44 f008               	beq @r
   175  8c46 a92c00850020850f   	+EXPECT ','
   176                          @r:
   177  8c4e 60                 	rts
   178                          fi_bm:
   179  8c4f a922004c4f1c       	+ERROR E_BM
   180                          
   181                          ; the column the output is at (D_FOUT's file, or the screen's cursor) -> D0.L. Keeps the rest
   182                          outcol:
   183  8c55 a0f807b73829ff00   	+LDDB D_FOUT
   184  8c5d f009               	beq @s
   185  8c5f 18                 	clc
   186  8c60 69ef07             	adc #D_FCOL-1
   187  8c63 a8                 	tay
   188  8c64 b738               	lda [a6],y
   189  8c66 8004               	bra @r
   190                          @s:
   191  8c68 af14fc1b           	lda IO_CON_CURSORH
   192                          @r:
   193  8c6c 29ff00             	and #$00ff
   194  8c6f 8500               	sta d0
   195  8c71 6402               	stz d0+2
   196  8c73 60                 	rts
   197                          
   198                          ; is the word at X (code bank, upper case, zero terminated) next at A5 (after spaces), as a
   199                          ; whole word? If so A5 goes past it and Z is set, else Z is clear. For AS, OUTPUT and
   200                          ; APPEND, which aren't keywords. Keeps D1-D7/A0-A4
   201                          isword:
   202  8c74 da                 	phx
   203  8c75 20740f             	jsr peek
   204  8c78 fa                 	plx
   205  8c79 a00000             	ldy #0
   206                          @l:
   207  8c7c bd0000             	lda+2 0,x
   208  8c7f 29ff00             	and #$00ff
   209  8c82 f00f               	beq @e
   210  8c84 8540               	sta t0
   211  8c86 b734               	lda [a5],y
   212  8c88 29ff00             	and #$00ff
   213  8c8b c540               	cmp t0
   214  8c8d d02b               	bne @no
   215  8c8f e8                 	inx
   216  8c90 c8                 	iny
   217  8c91 80e9               	bra @l
   218                          @e:
   219  8c93 b734               	lda [a5],y			; it mustn't go on as a longer name
   220  8c95 29ff00             	and #$00ff
   221  8c98 20d90f             	jsr cr_islab
   222  8c9b 901d               	bcc @no
   223  8c9d c92400             	cmp #'$'
   224  8ca0 f018               	beq @no
   225  8ca2 c92500             	cmp #'%'
   226  8ca5 f013               	beq @no
   227  8ca7 c92600             	cmp #'&'
   228  8caa f00e               	beq @no
   229  8cac 98                 	tya
   230  8cad 18                 	clc
   231  8cae 6534               	adc a5
   232  8cb0 8534               	sta a5
   233  8cb2 9002               	bcc +
   234  8cb4 e636               	inc a5+2
   235  8cb6 a90000             +	lda #0
   236  8cb9 60                 	rts
   237                          @no:
   238  8cba a90100             	lda #1
   239  8cbd 60                 	rts
   240                          
   241                          w_as:
   242  8cbe 415300             	!tx "AS",0
   243                          w_output:
   244  8cc1 4f555450555400     	!tx "OUTPUT",0
   245                          w_append:
   246  8cc8 415050454e4400     	!tx "APPEND",0
   247                          
   248                          ; a string expression at A5 -> a counted path (up to 64 characters, else Bad file name) at
   249                          ; A1 (65 bytes). Keeps A1
   250                          getpath:
   251  8ccf d426d424           	+PUSH32 a1
   252  8cd3 20437f             	jsr evalstr
   253  8cd6 688524688526       	+POP32 a1
   254  8cdc a08800b7388500c8...	+LDD32 D_VA+8, d0
   255  8ce9 a502               	lda d0+2
   256  8ceb d02d               	bne @nm
   257  8ced a500               	lda d0
   258  8cef c94100             	cmp #65
   259  8cf2 b026               	bcs @nm
   260  8cf4 a08400b7388520c8...	+LDD32 D_VA+4, a0
   261  8d01 a600               	ldx d0
   262  8d03 a00000             	ldy #0
   263  8d06 e220               	+A8
   264  8d08 a500               	lda d0
   265  8d0a 8724               	sta [a1]
   266  8d0c 8a                 	txa
   267  8d0d f008               	beq @r
   268                          @l:
   269  8d0f b720               	lda [a0],y
   270  8d11 c8                 	iny
   271  8d12 9724               	sta [a1],y
   272  8d14 ca                 	dex
   273  8d15 d0f8               	bne @l
   274                          @r:
   275  8d17 c220               	+A16
   276  8d19 60                 	rts
   277                          @nm:
   278  8d1a a928004c4f1c       	+ERROR E_NM
   279                          
   280                          ; at the end of a statement (nothing, : or ELSE)? Z set if so. D0 = A = the next character
   281                          stmtend:
   282  8d20 20740f             	jsr peek
   283  8d23 f008               	beq @r
   284  8d25 c93a00             	cmp #':'
   285  8d28 f003               	beq @r
   286  8d2a c9a200             	cmp #TK_ELSE
   287                          @r:
   288  8d2d 60                 	rts
   289                          
   290                          ; MLI call A with a 2 parameter table: +1 the ref_num of file index D3, +2 a 3 byte value
   291                          ; D1 -> D1.L = that value after the call (GET_MARK, SET_MARK, GET_EOF, SET_EOF), D0.B = the
   292                          ; ProDOS error, Z set if none. Keeps all but D0-D1
   293                          fcall2:
   294  8d2e 48                 	pha
   295  8d2f a90200             	lda #2
   296  8d32 20c58b             	jsr fi_pref
   297  8d35 8f000f00           	sta+3 FT
   298  8d39 a504               	lda d1
   299  8d3b 8f020f00           	sta+3 FT+2
   300  8d3f a505               	lda d1+1
   301  8d41 8f030f00           	sta+3 FT+3
   302  8d45 68                 	pla
   303  8d46 20288b             	jsr mli
   304  8d49 af020f00           	lda+3 FT+2
   305  8d4d 8504               	sta d1
   306  8d4f af040f00           	lda+3 FT+4
   307  8d53 29ff00             	and #$00ff
   308  8d56 8506               	sta d1+2
   309  8d58 a500               	lda d0
   310  8d5a 60                 	rts
   311                          
   312                          ; CREATE the path at A1 (counted) with file type D1.B and storage type D2.B ($01 a file, $0D
   313                          ; a directory), access $C3, dated now -> D0.B = the ProDOS error, Z set if none. Keeps all
   314                          ; but D0
   315                          create:
   316  8d5b a90700             	lda #7
   317  8d5e 8f000f00           	sta+3 FT
   318  8d62 a20100             	ldx #1
   319  8d65 20648b             	jsr put24
   320  8d68 a504               	lda d1
   321  8d6a eb                 	xba
   322  8d6b 2900ff             	and #$ff00
   323  8d6e 09c300             	ora #$c3
   324  8d71 8f040f00           	sta+3 FT+4			; +4 access, +5 file_type
   325  8d75 a90000             	lda #0
   326  8d78 8f060f00           	sta+3 FT+6			; aux_type
   327  8d7c 8f0a0f00           	sta+3 FT+10
   328  8d80 8f0b0f00           	sta+3 FT+11			; the dates
   329  8d84 a508               	lda d2
   330  8d86 29ff00             	and #$00ff
   331  8d89 8f080f00           	sta+3 FT+8			; storage_type, +9 0
   332  8d8d a9c000             	lda #$c0
   333  8d90 4c288b             	jmp mli
   334                          
   335                          ; close file index D3 (if it's open) -> D0.B = the ProDOS error, Z set if none. The number
   336                          ; is free afterwards even if the CLOSE failed. Keeps all but D0
   337                          closef:
   338  8d93 6400               	stz d0
   339  8d95 6402               	stz d0+2
   340  8d97 a9e807             	lda #D_FMODE
   341  8d9a 20b48b             	jsr fi_at
   342  8d9d a90000             	lda #0
   343  8da0 20be8b             	jsr fi_st
   344  8da3 a9e007             	lda #D_FREF
   345  8da6 20b48b             	jsr fi_at
   346  8da9 f016               	beq @r
   347  8dab 48                 	pha
   348  8dac a90000             	lda #0
   349  8daf 20be8b             	jsr fi_st
   350  8db2 68                 	pla
   351  8db3 eb                 	xba
   352  8db4 090100             	ora #1
   353  8db7 8f000f00           	sta+3 FT
   354  8dbb a9cc00             	lda #$cc
   355  8dbe 20288b             	jsr mli
   356                          @r:
   357  8dc1 a500               	lda d0
   358  8dc3 60                 	rts
   359                          
   360                          ; close every file (RUN, NEW, CLEAR, END, LOMEM, editing the program); errors are ignored.
   361                          ; Keeps all registers
   362                          closeall:
   363  8dc4 d402d400           	+PUSH32 d0
   364  8dc8 d40ed40c           	+PUSH32 d3
   365  8dcc a0f807e220a90097...	+CLRDB D_FOUT
   366  8dd7 a90700             	lda #7
   367  8dda 850c               	sta d3
   368  8ddc 640e               	stz d3+2
   369                          @l:
   370  8dde 20938d             	jsr closef
   371  8de1 c60c               	dec d3
   372  8de3 10f9               	bpl @l
   373  8de5 68850c68850e       	+POP32 d3
   374  8deb 688500688502       	+POP32 d0
   375  8df1 60                 	rts
   376                          
   377                          ; write D2.L bytes at A0 to file index D3 (open for output), counting its column (a CR
   378                          ; makes it 0; it stops at 255). ProDOS errors are BASIC errors. Keeps all but D0
   379                          fwrite:
   380  8df2 d40ad408           	+PUSH32 d2
   381  8df6 d412d410           	+PUSH32 d4
   382  8dfa d422d420           	+PUSH32 a0
   383                          @l:
   384  8dfe a508               	lda d2
   385  8e00 050a               	ora d2+2
   386  8e02 f07c               	beq @x
   387  8e04 a50a               	lda d2+2			; at most 32K at a time
   388  8e06 d007               	bne @big
   389  8e08 a508               	lda d2
   390  8e0a c90180             	cmp #$8001
   391  8e0d 9003               	bcc @c
   392                          @big:
   393  8e0f a90080             	lda #$8000
   394                          @c:
   395  8e12 8510               	sta d4
   396  8e14 8f050f00           	sta+3 FT+5
   397  8e18 a90400             	lda #4
   398  8e1b 20c58b             	jsr fi_pref
   399  8e1e 8f000f00           	sta+3 FT
   400  8e22 a520               	lda a0
   401  8e24 8f020f00           	sta+3 FT+2
   402  8e28 a521               	lda a0+1
   403  8e2a 8f030f00           	sta+3 FT+3
   404  8e2e a9cb00             	lda #$cb
   405  8e31 20288b             	jsr mli
   406  8e34 f003               	beq @ok
   407  8e36 4c718b             	jmp ferr
   408                          @ok:
   409  8e39 a9f007             	lda #D_FCOL			; the column
   410  8e3c 20b48b             	jsr fi_at
   411  8e3f 5a                 	phy
   412  8e40 8540               	sta t0
   413  8e42 a00000             	ldy #0
   414                          @cl:
   415  8e45 b720               	lda [a0],y
   416  8e47 29ff00             	and #$00ff
   417  8e4a c90d00             	cmp #13
   418  8e4d d004               	bne @cn
   419  8e4f 6440               	stz t0
   420  8e51 8009               	bra @ce
   421                          @cn:
   422  8e53 a540               	lda t0
   423  8e55 c9ff00             	cmp #$ff
   424  8e58 f002               	beq @ce
   425  8e5a e640               	inc t0
   426                          @ce:
   427  8e5c c8                 	iny
   428  8e5d c410               	cpy d4
   429  8e5f d0e4               	bne @cl
   430  8e61 7a                 	ply
   431  8e62 a540               	lda t0
   432  8e64 20be8b             	jsr fi_st
   433  8e67 18                 	clc
   434  8e68 a520               	lda a0
   435  8e6a 6510               	adc d4
   436  8e6c 8520               	sta a0
   437  8e6e 9002               	bcc +
   438  8e70 e622               	inc a0+2
   439  8e72 38                 +	sec
   440  8e73 a508               	lda d2
   441  8e75 e510               	sbc d4
   442  8e77 8508               	sta d2
   443  8e79 b083               	bcs @l
   444  8e7b c60a               	dec d2+2
   445  8e7d 827eff             	brl @l
   446                          @x:
   447  8e80 688520688522       	+POP32 a0
   448  8e86 688510688512       	+POP32 d4
   449  8e8c 68850868850a       	+POP32 d2
   450  8e92 60                 	rts
   451                          
   452                          ; go back D0.L bytes in file index D3 (INPUT # read further than it used), and forget the
   453                          ; CR at the end of the last line (D_FMODE bit 7) -> D0.B = the ProDOS error, Z set if none.
   454                          ; Keeps all but D0-D1
   455                          fback:
   456  8e93 d402d400           	+PUSH32 d0
   457  8e97 a9cf00             	lda #$cf			; GET_MARK
   458  8e9a 202e8d             	jsr fcall2
   459  8e9d d018               	bne @r
   460  8e9f 38                 	sec
   461  8ea0 a504               	lda d1
   462  8ea2 e301               	sbc 1,s
   463  8ea4 8504               	sta d1
   464  8ea6 a506               	lda d1+2
   465  8ea8 e303               	sbc 3,s
   466  8eaa 8506               	sta d1+2
   467  8eac a9ce00             	lda #$ce			; SET_MARK
   468  8eaf 202e8d             	jsr fcall2
   469  8eb2 d003               	bne @r
   470  8eb4 20bc8e             	jsr fi_nocr
   471                          @r:
   472  8eb7 68                 	pla
   473  8eb8 68                 	pla
   474  8eb9 a500               	lda d0
   475  8ebb 60                 	rts
   476                          
   477                          ; clear D_FMODE bit 7 of file index D3
   478                          fi_nocr:
   479  8ebc a9e807             	lda #D_FMODE
   480  8ebf 20b48b             	jsr fi_at
   481  8ec2 297f00             	and #$7f
   482  8ec5 4cbe8b             	jmp fi_st
   483                          
   484                          ; read the next line of file index D3 (open for INPUT: NEWLINE stops a READ at a CR) into a
   485                          ; temporary string -> A0 = the text (a zero after it), D1.L = its length, D2.L = how many
   486                          ; bytes ended it (1: a CR or a LF; 0: the end of the file). Carry set (D1 = 0) if the file
   487                          ; was already at its end. A LF right after a CR is skipped (D_FMODE bit 7 says the last line
   488                          ; ended with a CR); if a READ went past a LF, the mark goes back to just after it. Lines
   489                          ; can be up to 65535 characters (else String too long). Keeps D3-D7/A1-A4
   490                          ;   D4 the bytes in the buffer, D5 its size, D6 the bytes read, D7 the request, A4 the buffer
   491                          frdline:
   492  8ec8 d412d410           	+PUSH32 d4
   493  8ecc d416d414           	+PUSH32 d5
   494  8ed0 d41ad418           	+PUSH32 d6
   495  8ed4 d41ed41c           	+PUSH32 d7
   496  8ed8 d426d424           	+PUSH32 a1
   497  8edc d432d430           	+PUSH32 a4
   498  8ee0 a90001             	lda #256
   499  8ee3 8514               	sta d5
   500  8ee5 6416               	stz d5+2
   501  8ee7 1a                 	inc
   502  8ee8 8500               	sta d0
   503  8eea 6402               	stz d0+2
   504  8eec 20a07a             	jsr talloc
   505  8eef a5208530a5228532   	+MOV32 a0, a4
   506  8ef7 6410               	stz d4
   507  8ef9 6412               	stz d4+2
   508  8efb 641a               	stz d6+2
   509  8efd 641e               	stz d7+2
   510                          @rd:
   511  8eff a90400             	lda #4
   512  8f02 20c58b             	jsr fi_pref
   513  8f05 8f000f00           	sta+3 FT
   514  8f09 18                 	clc
   515  8f0a a530               	lda a4
   516  8f0c 6510               	adc d4
   517  8f0e 8f020f00           	sta+3 FT+2
   518  8f12 a532               	lda a4+2
   519  8f14 690000             	adc #0
   520  8f17 e220               	+A8
   521  8f19 8f040f00           	sta+3 FT+4
   522  8f1d c220               	+A16
   523  8f1f 38                 	sec
   524  8f20 a514               	lda d5
   525  8f22 e510               	sbc d4
   526  8f24 851c               	sta d7				; the request
   527  8f26 8f050f00           	sta+3 FT+5
   528  8f2a a9ca00             	lda #$ca
   529  8f2d 20288b             	jsr mli
   530  8f30 f01c               	beq @got
   531  8f32 c94c00             	cmp #$4c
   532  8f35 f003               	beq @eof
   533  8f37 4c718b             	jmp ferr
   534                          @eof:
   535  8f3a 6408               	stz d2				; the end of the file
   536  8f3c 640a               	stz d2+2
   537  8f3e a510               	lda d4
   538  8f40 f003               	beq +
   539  8f42 820c01             	brl @fin
   540  8f45 6404               +	stz d1				; nothing at all
   541  8f47 6406               	stz d1+2
   542  8f49 207590             	jsr fi_pop
   543  8f4c 38                 	sec
   544  8f4d 60                 	rts
   545                          @got:
   546  8f4e af070f00           	lda+3 FT+7
   547  8f52 8518               	sta d6				; the bytes read
   548  8f54 a9e807             	lda #D_FMODE
   549  8f57 20b48b             	jsr fi_at
   550  8f5a 898000             	bit #$80
   551  8f5d f037               	beq @nsk
   552  8f5f 20bc8e             	jsr fi_nocr
   553  8f62 a730               	lda [a4]
   554  8f64 29ff00             	and #$00ff
   555  8f67 c90a00             	cmp #10				; the LF of a CR LF: drop it
   556  8f6a d02a               	bne @nsk
   557  8f6c c618               	dec d6
   558  8f6e c61c               	dec d7
   559  8f70 a5308524a5328526   	+MOV32 a4, a1
   560  8f78 a5308520a5328522   	+MOV32 a4, a0
   561  8f80 e620d002e622       	+INC32 a0
   562  8f86 a518               	lda d6
   563  8f88 8500               	sta d0
   564  8f8a 6402               	stz d0+2
   565  8f8c 20e07a             	jsr copyb
   566  8f8f a518               	lda d6
   567  8f91 d003               	bne @nsk
   568  8f93 8269ff             	brl @rd
   569                          @nsk:
   570  8f96 18                 	clc				; a LF in what was read?
   571  8f97 a530               	lda a4
   572  8f99 6510               	adc d4
   573  8f9b 8520               	sta a0
   574  8f9d a532               	lda a4+2
   575  8f9f 690000             	adc #0
   576  8fa2 8522               	sta a0+2
   577  8fa4 a00000             	ldy #0
   578                          @lf:
   579  8fa7 c418               	cpy d6
   580  8fa9 b029               	bcs @nolf
   581  8fab b720               	lda [a0],y
   582  8fad 29ff00             	and #$00ff
   583  8fb0 c90a00             	cmp #10
   584  8fb3 f003               	beq @islf
   585  8fb5 c8                 	iny
   586  8fb6 80ef               	bra @lf
   587                          @islf:
   588  8fb8 98                 	tya				; the line ends there
   589  8fb9 18                 	clc
   590  8fba 6510               	adc d4
   591  8fbc 8510               	sta d4
   592  8fbe 8440               	sty t0
   593  8fc0 a518               	lda d6
   594  8fc2 38                 	sec
   595  8fc3 e540               	sbc t0
   596  8fc5 3a                 	dec				; the bytes read after the LF: go back
   597  8fc6 f02f               	beq @one
   598  8fc8 8500               	sta d0
   599  8fca 6402               	stz d0+2
   600  8fcc 20938e             	jsr fback
   601  8fcf f026               	beq @one
   602  8fd1 4c718b             	jmp ferr
   603                          @nolf:
   604  8fd4 a518               	lda d6
   605  8fd6 f075               	beq @short
   606  8fd8 a418               	ldy d6
   607  8fda 88                 	dey
   608  8fdb b720               	lda [a0],y
   609  8fdd 29ff00             	and #$00ff
   610  8fe0 c90d00             	cmp #13
   611  8fe3 d01b               	bne @nocr
   612  8fe5 98                 	tya				; a CR (the NEWLINE stop)
   613  8fe6 18                 	clc
   614  8fe7 6510               	adc d4
   615  8fe9 8510               	sta d4
   616  8feb a9e807             	lda #D_FMODE
   617  8fee 20b48b             	jsr fi_at
   618  8ff1 098000             	ora #$80
   619  8ff4 20be8b             	jsr fi_st
   620                          @one:
   621  8ff7 a90100             	lda #1
   622  8ffa 8508               	sta d2
   623  8ffc 640a               	stz d2+2
   624  8ffe 8051               	bra @fin
   625                          @nocr:
   626  9000 a510               	lda d4
   627  9002 18                 	clc
   628  9003 6518               	adc d6
   629  9005 8510               	sta d4
   630  9007 a518               	lda d6
   631  9009 c51c               	cmp d7
   632  900b 9040               	bcc @short			; less than asked for: the end of the file
   633  900d a514               	lda d5				; the buffer is full: twice the size
   634  900f c9ffff             	cmp #$ffff
   635  9012 b05b               	bcs @ls
   636  9014 0a                 	asl
   637  9015 9003               	bcc +
   638  9017 a9ffff             	lda #$ffff
   639  901a 8514               +	sta d5
   640  901c 8500               	sta d0
   641  901e 6402               	stz d0+2
   642  9020 e600d002e602       	+INC32 d0
   643  9026 20a07a             	jsr talloc
   644  9029 a5208524a5228526   	+MOV32 a0, a1
   645  9031 a5308520a5328522   	+MOV32 a4, a0
   646  9039 a5248530a5268532   	+MOV32 a1, a4
   647  9041 a510               	lda d4
   648  9043 8500               	sta d0
   649  9045 6402               	stz d0+2
   650  9047 20e07a             	jsr copyb
   651  904a 82b2fe             	brl @rd
   652                          @short:
   653  904d 6408               	stz d2
   654  904f 640a               	stz d2+2
   655                          @fin:
   656  9051 a410               	ldy d4
   657  9053 a90000             	lda #0
   658  9056 e220               	+A8
   659  9058 9730               	sta [a4],y
   660  905a c220               	+A16
   661  905c a5308520a5328522   	+MOV32 a4, a0
   662  9064 a510               	lda d4
   663  9066 8504               	sta d1
   664  9068 6406               	stz d1+2
   665  906a 207590             	jsr fi_pop
   666  906d 18                 	clc
   667  906e 60                 	rts
   668                          @ls:
   669  906f a90c004c4f1c       	+ERROR E_LS
   670                          
   671                          ; frdline's end: pull what it kept (the return address is under them)
   672                          fi_pop:
   673  9075 fa                 	plx				; (this routine's return address)
   674  9076 688530688532       	+POP32 a4
   675  907c 688524688526       	+POP32 a1
   676  9082 68851c68851e       	+POP32 d7
   677  9088 68851868851a       	+POP32 d6
   678  908e 688514688516       	+POP32 d5
   679  9094 688510688512       	+POP32 d4
   680  909a da                 	phx
   681  909b 60                 	rts
   682                          
   683                          ; S -> A1 (bank 0): the space a statement just took on the stack (tsc, sbc, tcs)
   684                          fi_sa1:
   685  909c 3b                 	tsc
   686  909d 1a                 	inc
   687  909e 1a                 	inc
   688  909f 1a                 	inc				; (above this call's return address)
   689  90a0 8524               	sta a1
   690  90a2 6426               	stz a1+2
   691  90a4 60                 	rts
   692                          
   693                          fi_sn:
   694  90a5 a900004c4f1c       	+ERROR E_SN
   695                          fi_ao:
   696  90ab a923004c4f1c       	+ERROR E_AO
   697                          
   698                          ; OPEN path$ FOR INPUT|OUTPUT|APPEND AS [#]n
   699                          ;   INPUT: the file must be there. OUTPUT: made if it isn't (TXT), emptied if it is.
   700                          ;   APPEND: made if it isn't, written at its end
   701                          st_open:
   702  90b1 3b                 	tsc				; 66 bytes: the path
   703  90b2 38                 	sec
   704  90b3 e94200             	sbc #66
   705  90b6 1b                 	tcs
   706  90b7 209c90             	jsr fi_sa1
   707  90ba 20cf8c             	jsr getpath
   708  90bd a98100850020850f   	+EXPECT TK_FOR
   709  90c5 a90100             	lda #1				; the mode: 1 INPUT, 2 OUTPUT, 3 APPEND
   710  90c8 8510               	sta d4
   711  90ca 6412               	stz d4+2
   712  90cc 20740f             	jsr peek
   713  90cf c98400             	cmp #TK_INPUT
   714  90d2 d008               	bne @o
   715  90d4 e634d002e636       	+INC32 a5
   716  90da 8014               	bra @as
   717                          @o:
   718  90dc e610               	inc d4
   719  90de a2c18c             	ldx #w_output
   720  90e1 20748c             	jsr isword
   721  90e4 f00a               	beq @as
   722  90e6 e610               	inc d4
   723  90e8 a2c88c             	ldx #w_append
   724  90eb 20748c             	jsr isword
   725  90ee d0b5               	bne fi_sn
   726                          @as:
   727  90f0 a2be8c             	ldx #w_as
   728  90f3 20748c             	jsr isword
   729  90f6 d0ad               	bne fi_sn
   730  90f8 d410               	pei (d4)
   731  90fa 20ec8b             	jsr fi_hashn
   732  90fd 68                 	pla
   733  90fe 8510               	sta d4
   734  9100 a9e007             	lda #D_FREF
   735  9103 20b48b             	jsr fi_at
   736  9106 d0a3               	bne fi_ao
   737  9108 209c90             	jsr fi_sa1
   738  910b a510               	lda d4
   739  910d c90100             	cmp #1
   740  9110 f017               	beq @open
   741  9112 a90400             	lda #$04			; OUTPUT, APPEND: make it if it isn't there (TXT)
   742  9115 8504               	sta d1
   743  9117 a90100             	lda #$01
   744  911a 8508               	sta d2
   745  911c 205b8d             	jsr create
   746  911f f008               	beq @open
   747  9121 c94700             	cmp #$47			; (it's there already)
   748  9124 f003               	beq @open
   749  9126 4c718b             	jmp ferr
   750                          @open:
   751  9129 a90300             	lda #3
   752  912c 8f000f00           	sta+3 FT
   753  9130 a20100             	ldx #1
   754  9133 20648b             	jsr put24			; +1 the path
   755  9136 a90000             	lda #0
   756  9139 8f030f00           	sta+3 FT+3
   757  913d a50c               	lda d3				; +4 the I/O buffer
   758  913f 0a                 	asl
   759  9140 0a                 	asl
   760  9141 698017             	adc #(MLI_FBUFS >> 8) & $ffff
   761  9144 8f050f00           	sta+3 FT+5
   762  9148 a9c800             	lda #$c8
   763  914b 20288b             	jsr mli
   764  914e f003               	beq +
   765  9150 4c718b             	jmp ferr
   766  9153 af070f00           +	lda+3 FT+7			; +7 the ref_num
   767  9157 29ff00             	and #$00ff
   768  915a 8514               	sta d5
   769  915c a9e007             	lda #D_FREF
   770  915f 20b48b             	jsr fi_at
   771  9162 a514               	lda d5
   772  9164 20be8b             	jsr fi_st
   773  9167 a9f007             	lda #D_FCOL
   774  916a 20b48b             	jsr fi_at
   775  916d a90000             	lda #0
   776  9170 20be8b             	jsr fi_st
   777  9173 a9e807             	lda #D_FMODE
   778  9176 20b48b             	jsr fi_at
   779  9179 a510               	lda d4
   780  917b c90100             	cmp #1
   781  917e f026               	beq @in
   782  9180 a90200             	lda #2
   783  9183 20be8b             	jsr fi_st
   784  9186 6404               	stz d1
   785  9188 6406               	stz d1+2
   786  918a a9d000             	lda #$d0			; OUTPUT: SET_EOF 0
   787  918d a610               	ldx d4
   788  918f e00200             	cpx #2
   789  9192 f00b               	beq @set
   790  9194 a9d100             	lda #$d1			; APPEND: GET_EOF, then SET_MARK there
   791  9197 202e8d             	jsr fcall2
   792  919a d02d               	bne @cerr
   793  919c a9ce00             	lda #$ce
   794                          @set:
   795  919f 202e8d             	jsr fcall2
   796  91a2 d025               	bne @cerr
   797  91a4 801c               	bra @done
   798                          @in:
   799  91a6 20be8b             	jsr fi_st			; INPUT: NEWLINE on, at a CR
   800  91a9 a90300             	lda #3
   801  91ac 20c58b             	jsr fi_pref
   802  91af 8f000f00           	sta+3 FT
   803  91b3 a9ff0d             	lda #$0dff
   804  91b6 8f020f00           	sta+3 FT+2
   805  91ba a9c900             	lda #$c9
   806  91bd 20288b             	jsr mli
   807  91c0 d007               	bne @cerr
   808                          @done:
   809  91c2 3b                 	tsc
   810  91c3 18                 	clc
   811  91c4 694200             	adc #66
   812  91c7 1b                 	tcs
   813  91c8 60                 	rts
   814                          @cerr:
   815  91c9 d400               	pei (d0)			; close it again
   816  91cb 20938d             	jsr closef
   817  91ce 68                 	pla
   818  91cf 8500               	sta d0
   819  91d1 4c718b             	jmp ferr
   820                          
   821                          ; CLOSE [[#]n [, [#]n ...]]: no numbers, every file. Closing a number that isn't open is
   822                          ; nothing
   823                          st_close:
   824  91d4 20208d             	jsr stmtend
   825  91d7 f01b               	beq @all
   826                          @l:
   827  91d9 20ec8b             	jsr fi_hashn
   828  91dc 20938d             	jsr closef
   829  91df f003               	beq +
   830  91e1 4c718b             	jmp ferr
   831  91e4 20740f             +	jsr peek
   832  91e7 c92c00             	cmp #','
   833  91ea d029               	bne @r
   834  91ec e634d002e636       	+INC32 a5
   835  91f2 80e5               	bra @l
   836                          @all:
   837  91f4 6410               	stz d4				; the first error
   838  91f6 a90700             	lda #7
   839  91f9 850c               	sta d3
   840  91fb 640e               	stz d3+2
   841                          @a:
   842  91fd 20938d             	jsr closef
   843  9200 f006               	beq @an
   844  9202 a610               	ldx d4
   845  9204 d002               	bne @an
   846  9206 8510               	sta d4
   847                          @an:
   848  9208 c60c               	dec d3
   849  920a 10f1               	bpl @a
   850  920c a510               	lda d4
   851  920e f005               	beq @r
   852  9210 8500               	sta d0
   853  9212 4c718b             	jmp ferr
   854                          @r:
   855  9215 60                 	rts
   856                          
   857                          ; WRITE [#n,] items: strings in quotes, numbers without spaces, commas between them, then
   858                          ; a CR (to file n, or the screen)
   859                          st_write:
   860  9216 20188c             	jsr pfile
   861                          @l:
   862  9219 20208d             	jsr stmtend
   863  921c f059               	beq @end
   864  921e 20de2e             	jsr evalp
   865  9221 a08000b738         	+LDD D_VA
   866  9226 c90300             	cmp #T_STR
   867  9229 d02b               	bne @num
   868  922b a92200             	lda #'"'
   869  922e 20c20d             	jsr cr_putca
   870  9231 a08400b7388520c8...	+LDD32 D_VA+4, a0
   871  923e a08800b7388504c8...	+LDD32 D_VA+8, d1
   872  924b 20510e             	jsr putn
   873  924e a92200             	lda #'"'
   874  9251 20c20d             	jsr cr_putca
   875  9254 8006               	bra @sep
   876                          @num:
   877  9256 203677             	jsr numtext
   878  9259 20060e             	jsr puts
   879                          @sep:
   880  925c 20740f             	jsr peek
   881  925f c92c00             	cmp #','
   882  9262 f005               	beq @c
   883  9264 c93b00             	cmp #';'
   884  9267 d00e               	bne @end
   885                          @c:
   886  9269 e634d002e636       	+INC32 a5
   887  926f a92c00             	lda #','
   888  9272 20c20d             	jsr cr_putca
   889  9275 80a2               	bra @l
   890                          @end:
   891  9277 20ba0d             	jsr crlf
   892  927a a0f807e220a90097...	+CLRDB D_FOUT
   893  9285 60                 	rts
   894                          
   895                          ; [#]n of INPUT #/LINE INPUT # -> D3: a file open for INPUT (else Bad file mode), then the
   896                          ; comma
   897                          fi_infile:
   898  9286 20ff8b             	jsr fileno
   899  9289 a508               	lda d2
   900  928b c90100             	cmp #1
   901  928e f003               	beq +
   902  9290 4c4f8c             	jmp fi_bm
   903  9293 a92c00850020850f   +	+EXPECT ','
   904  929b 60                 	rts
   905                          
   906                          fi_ie:
   907  929c a927004c4f1c       	+ERROR E_IE
   908                          
   909                          ; INPUT #n, var [, var ...]: fields as INPUT reads them (a quoted string, or text up to a
   910                          ; comma), from as many lines as it takes: a field that ends a line without a comma after
   911                          ; it makes the next one start on a new line, and empty lines are skipped there. An empty
   912                          ; field is "" or 0; one that isn't a number for a numeric variable is a Type mismatch.
   913                          ; What's left of the last line is read by the next INPUT # (the file goes back to it)
   914                          ;   on the stack: 1,s where it is in the line (0: no line yet), 5,s the line's end,
   915                          ;   9,s the bytes that ended it, 13,s the index
   916                          st_finput:
   917  92a2 208692             	jsr fi_infile
   918  92a5 d40e               	pei (d3+2)
   919  92a7 d40c               	pei (d3)
   920  92a9 a20600             	ldx #6
   921  92ac f40000             -	pea 0
   922  92af ca                 	dex
   923  92b0 d0fa               	bne -
   924                          @var:
   925  92b2 209c38             	jsr target			; -> A1, D7
   926  92b5 a301               	lda 1,s
   927  92b7 0303               	ora 3,s
   928  92b9 f01d               	beq @rl
   929  92bb 208c93             	jsr fi_posa0
   930  92be 207410             	jsr peeka0
   931  92c1 d04b               	bne @fld
   932  92c3 208c93             	jsr fi_posa0			; the end of the line: after a comma, an empty field
   933  92c6 a520d002c622c620   	+DEC32 a0
   934  92ce a72029ff00         	+GETC a0
   935  92d3 c92c00             	cmp #','
   936  92d6 f036               	beq @fld
   937                          @rl:
   938  92d8 a30d               	lda 13,s
   939  92da 850c               	sta d3
   940  92dc a30f               	lda 15,s
   941  92de 850e               	sta d3+2
   942  92e0 20c88e             	jsr frdline			; (keeps A1, D7)
   943  92e3 b0b7               	bcs fi_ie
   944  92e5 a520               	lda a0
   945  92e7 8301               	sta 1,s
   946  92e9 a522               	lda a0+2
   947  92eb 8303               	sta 3,s
   948  92ed 18a52065048520a5...	+ADD32 d1, a0
   949  92fa a520               	lda a0
   950  92fc 8305               	sta 5,s
   951  92fe a522               	lda a0+2
   952  9300 8307               	sta 7,s
   953  9302 a508               	lda d2
   954  9304 8309               	sta 9,s
   955  9306 208c93             	jsr fi_posa0
   956  9309 207410             	jsr peeka0
   957  930c f0ca               	beq @rl				; an empty line
   958                          @fld:
   959  930e 208c93             	jsr fi_posa0
   960  9311 20b130             	jsr field			; -> A0, D1, A3 after it
   961  9314 a52c               	lda a3
   962  9316 8301               	sta 1,s
   963  9318 a52e               	lda a3+2
   964  931a 8303               	sta 3,s
   965  931c a51c               	lda d7
   966  931e c90400             	cmp #K_STR
   967  9321 f00f               	beq @val
   968  9323 a504               	lda d1
   969  9325 0506               	ora d1+2
   970  9327 d009               	bne @val
   971  9329 6400               	stz d0				; an empty field: 0
   972  932b 6402               	stz d0+2
   973  932d 20eb7f             	jsr setint
   974  9330 8005               	bra @set
   975                          @val:
   976  9332 205c30             	jsr io_val
   977  9335 d04f               	bne @tm
   978                          @set:
   979  9337 20373a             	jsr assign
   980  933a 20740f             	jsr peek
   981  933d c92c00             	cmp #','
   982  9340 d009               	bne @done
   983  9342 e634d002e636       	+INC32 a5
   984  9348 8267ff             	brl @var
   985                          @done:
   986  934b a301               	lda 1,s				; anything left on the line? the file goes back to it
   987  934d 0303               	ora 3,s
   988  934f f02e               	beq @x
   989  9351 208c93             	jsr fi_posa0
   990  9354 207410             	jsr peeka0
   991  9357 f026               	beq @x
   992  9359 38                 	sec
   993  935a a305               	lda 5,s
   994  935c e301               	sbc 1,s
   995  935e 8500               	sta d0
   996  9360 a307               	lda 7,s
   997  9362 e303               	sbc 3,s
   998  9364 8502               	sta d0+2
   999  9366 18                 	clc
  1000  9367 a500               	lda d0
  1001  9369 6309               	adc 9,s
  1002  936b 8500               	sta d0
  1003  936d 9002               	bcc +
  1004  936f e602               	inc d0+2
  1005  9371 a30d               +	lda 13,s
  1006  9373 850c               	sta d3
  1007  9375 640e               	stz d3+2
  1008  9377 20938e             	jsr fback
  1009  937a f003               	beq @x
  1010  937c 4c718b             	jmp ferr
  1011                          @x:
  1012  937f 3b                 	tsc
  1013  9380 18                 	clc
  1014  9381 691000             	adc #16
  1015  9384 1b                 	tcs
  1016  9385 60                 	rts
  1017                          @tm:
  1018  9386 a903004c4f1c       	+ERROR E_TM
  1019                          
  1020                          ; A0 = st_finput's position in the line (3,s after this call's return address)
  1021                          fi_posa0:
  1022  938c a303               	lda 3,s
  1023  938e 8520               	sta a0
  1024  9390 a305               	lda 5,s
  1025  9392 8522               	sta a0+2
  1026  9394 60                 	rts
  1027                          
  1028                          ; LINE INPUT #n, var$: the next line, as it is
  1029                          st_flinput:
  1030  9395 208692             	jsr fi_infile
  1031  9398 d40c               	pei (d3)
  1032  939a 209c38             	jsr target
  1033  939d 68                 	pla
  1034  939e 850c               	sta d3
  1035  93a0 640e               	stz d3+2
  1036  93a2 a51c               	lda d7
  1037  93a4 c90400             	cmp #K_STR
  1038  93a7 d00e               	bne @tm
  1039  93a9 20c88e             	jsr frdline			; (keeps A1, D7)
  1040  93ac 9003               	bcc +
  1041  93ae 4c9c92             	jmp fi_ie
  1042                          +
  1043  93b1 208c30             	jsr io_vstr
  1044  93b4 4c373a             	jmp assign
  1045                          @tm:
  1046  93b7 a903004c4f1c       	+ERROR E_TM
  1047                          
  1048                          ; ( [#]n ) -> D3 = the index of open file n, D2 = its mode
  1049                          fparen:
  1050  93bd a92800850020850f   	+EXPECT '('
  1051  93c5 20ff8b             	jsr fileno
  1052  93c8 a92900850020850f   	+EXPECT ')'
  1053  93d0 60                 	rts
  1054                          
  1055                          fi_ferr:
  1056  93d1 4c718b             	jmp ferr
  1057                          
  1058                          ; EOF(n): -1 if file n is at its end (nothing more to read), else 0
  1059                          fn_eof:
  1060  93d4 20bd93             	jsr fparen
  1061  93d7 a9d100             	lda #$d1			; GET_EOF
  1062  93da 202e8d             	jsr fcall2
  1063  93dd d0f2               	bne fi_ferr
  1064  93df a5048510a5068512   	+MOV32 d1, d4
  1065  93e7 a9cf00             	lda #$cf			; GET_MARK
  1066  93ea 202e8d             	jsr fcall2
  1067  93ed d0e2               	bne fi_ferr
  1068  93ef a506c512d004a504...	+CMP32 d4, d1
  1069  93f9 b075               	bcs @yes
  1070  93fb a9e807             	lda #D_FMODE			; one byte left after a line that ended with a CR: the
  1071  93fe 20b48b             	jsr fi_at			; end, if it's the LF of a CR LF
  1072  9401 298000             	and #$80
  1073  9404 f065               	beq @no
  1074  9406 a5048514a5068516   	+MOV32 d1, d5
  1075  940e e604d002e606       	+INC32 d1
  1076  9414 a506c512d004a504...	+CMP32 d4, d1
  1077  941e d04b               	bne @no
  1078  9420 a90400             	lda #4				; READ it (into FBYTE)
  1079  9423 20c58b             	jsr fi_pref
  1080  9426 8f000f00           	sta+3 FT
  1081  942a a9e00f             	lda #FBYTE & $ffff
  1082  942d 8f020f00           	sta+3 FT+2
  1083  9431 a90000             	lda #FBYTE >> 16
  1084  9434 8f040f00           	sta+3 FT+4
  1085  9438 a90100             	lda #1
  1086  943b 8f050f00           	sta+3 FT+5
  1087  943f a9ca00             	lda #$ca
  1088  9442 20288b             	jsr mli
  1089  9445 d08a               	bne fi_ferr
  1090  9447 afe00f00           	lda+3 FBYTE
  1091  944b 29ff00             	and #$00ff
  1092  944e c90a00             	cmp #10
  1093  9451 d005               	bne @back
  1094  9453 20bc8e             	jsr fi_nocr
  1095  9456 8018               	bra @yes
  1096                          @back:
  1097  9458 a5148504a5168506   	+MOV32 d5, d1			; not a LF: back to it
  1098  9460 a9ce00             	lda #$ce
  1099  9463 202e8d             	jsr fcall2
  1100  9466 f003               	beq +
  1101  9468 4c718b             	jmp ferr
  1102                          +
  1103                          @no:
  1104  946b a90000             	lda #0
  1105  946e 8003               	bra @set
  1106                          @yes:
  1107  9470 a9ffff             	lda #$ffff
  1108                          @set:
  1109  9473 8500               	sta d0
  1110  9475 8502               	sta d0+2
  1111  9477 8504               	sta d1
  1112  9479 8506               	sta d1+2
  1113  947b 4ceb7f             	jmp setint
  1114                          
  1115                          ; LOF(n): the length of file n in bytes
  1116                          fn_lof:
  1117  947e 20bd93             	jsr fparen
  1118  9481 a9d100             	lda #$d1			; GET_EOF
  1119  9484 202e8d             	jsr fcall2
  1120  9487 f003               	beq +
  1121  9489 4c718b             	jmp ferr
  1122  948c 6400               +	stz d0
  1123  948e 6402               	stz d0+2
  1124  9490 4ceb7f             	jmp setint
  1125                          
  1126                          ; MLI call D4 with a path from A5 and a 1 parameter table: +1 the path (KILL, PREFIX)
  1127                          pathop:
  1128  9493 3b                 	tsc				; 66 bytes: the path
  1129  9494 38                 	sec
  1130  9495 e94200             	sbc #66
  1131  9498 1b                 	tcs
  1132  9499 209c90             	jsr fi_sa1
  1133  949c d410               	pei (d4)
  1134  949e 20cf8c             	jsr getpath
  1135  94a1 68                 	pla
  1136  94a2 8510               	sta d4
  1137  94a4 20fb94             	jsr fi_call1x
  1138                          	; fall into fi_drop
  1139                          
  1140                          ; a statement's end: drop the 66 bytes it took on the stack (reached with a branch)
  1141                          fi_drop:
  1142  94a7 3b                 	tsc
  1143  94a8 18                 	clc
  1144  94a9 694200             	adc #66
  1145  94ac 1b                 	tcs
  1146  94ad 60                 	rts
  1147                          
  1148                          ; KILL path$: delete a file (or an empty directory)
  1149                          st_kill:
  1150  94ae a9c100             	lda #$c1			; DESTROY
  1151  94b1 8510               	sta d4
  1152  94b3 80de               	bra pathop
  1153                          
  1154                          ; PREFIX [path$]: set the prefix (a full path, or partial: from the prefix). Alone: print it
  1155                          st_prefix:
  1156  94b5 20208d             	jsr stmtend
  1157  94b8 f007               	beq @show
  1158  94ba a9c600             	lda #$c6			; SET_PREFIX
  1159  94bd 8510               	sta d4
  1160  94bf 80d2               	bra pathop
  1161                          @show:
  1162  94c1 3b                 	tsc				; 66 bytes: the prefix
  1163  94c2 38                 	sec
  1164  94c3 e94200             	sbc #66
  1165  94c6 1b                 	tcs
  1166  94c7 209c90             	jsr fi_sa1
  1167  94ca a90000             	lda #0
  1168  94cd e220               	+A8
  1169  94cf 8724               	sta [a1]
  1170  94d1 c220               	+A16
  1171  94d3 a9c700             	lda #$c7			; GET_PREFIX
  1172  94d6 8510               	sta d4
  1173  94d8 20fb94             	jsr fi_call1x
  1174  94db a724               	lda [a1]
  1175  94dd 29ff00             	and #$00ff
  1176  94e0 8504               	sta d1
  1177  94e2 6406               	stz d1+2
  1178  94e4 a5248520a5268522   	+MOV32 a1, a0
  1179  94ec e620d002e622       	+INC32 a0
  1180  94f2 20510e             	jsr putn
  1181  94f5 20ba0d             	jsr crlf
  1182  94f8 4ca794             	jmp fi_drop
  1183                          
  1184                          ; the 1 parameter table with A1, MLI call D4 (errors: ferr)
  1185                          fi_call1x:
  1186  94fb a90100             	lda #1
  1187  94fe 8f000f00           	sta+3 FT
  1188  9502 a20100             	ldx #1
  1189  9505 20648b             	jsr put24
  1190  9508 a510               	lda d4
  1191  950a 20288b             	jsr mli
  1192  950d f003               	beq +
  1193  950f 4c718b             	jmp ferr
  1194  9512 60                 +	rts
  1195                          
  1196                          ; NAME old$ AS new$: rename a file or directory (in the same directory)
  1197                          st_name:
  1198  9513 3b                 	tsc				; 132 bytes: the old path, the new one (+66)
  1199  9514 38                 	sec
  1200  9515 e98400             	sbc #132
  1201  9518 1b                 	tcs
  1202  9519 209c90             	jsr fi_sa1
  1203  951c 20cf8c             	jsr getpath
  1204  951f a2be8c             	ldx #w_as
  1205  9522 20748c             	jsr isword
  1206  9525 f003               	beq +
  1207  9527 4ca590             	jmp fi_sn
  1208                          +
  1209  952a 209c90             	jsr fi_sa1
  1210  952d a524               	lda a1
  1211  952f 18                 	clc
  1212  9530 694200             	adc #66
  1213  9533 8524               	sta a1
  1214  9535 20cf8c             	jsr getpath
  1215  9538 a90200             	lda #2
  1216  953b 8f000f00           	sta+3 FT
  1217  953f a20400             	ldx #4
  1218  9542 20648b             	jsr put24			; +4 the new path
  1219  9545 209c90             	jsr fi_sa1
  1220  9548 a20100             	ldx #1
  1221  954b 20648b             	jsr put24			; +1 the old one
  1222  954e a9c200             	lda #$c2			; RENAME
  1223  9551 20288b             	jsr mli
  1224  9554 f003               	beq +
  1225  9556 4c718b             	jmp ferr
  1226  9559 3b                 +	tsc
  1227  955a 18                 	clc
  1228  955b 698400             	adc #132
  1229  955e 1b                 	tcs
  1230  955f 60                 	rts
  1231                          
  1232                          ; MKDIR path$: make a directory
  1233                          st_mkdir:
  1234  9560 3b                 	tsc				; 66 bytes: the path
  1235  9561 38                 	sec
  1236  9562 e94200             	sbc #66
  1237  9565 1b                 	tcs
  1238  9566 209c90             	jsr fi_sa1
  1239  9569 20cf8c             	jsr getpath
  1240  956c a90f00             	lda #$0f			; DIR
  1241  956f 8504               	sta d1
  1242  9571 a90d00             	lda #$0d
  1243  9574 8508               	sta d2
  1244  9576 205b8d             	jsr create
  1245  9579 d003               	bne +
  1246  957b 4ca794             	jmp fi_drop
  1247  957e 4c718b             +	jmp ferr
  1248                          
  1249                          ; RMDIR path$: delete an empty directory (Path not found if it isn't a directory)
  1250                          st_rmdir:
  1251  9581 3b                 	tsc				; 66 bytes: the path
  1252  9582 38                 	sec
  1253  9583 e94200             	sbc #66
  1254  9586 1b                 	tcs
  1255  9587 209c90             	jsr fi_sa1
  1256  958a 20cf8c             	jsr getpath
  1257  958d a90a00             	lda #$0a
  1258  9590 8f000f00           	sta+3 FT
  1259  9594 a20100             	ldx #1
  1260  9597 20648b             	jsr put24
  1261  959a a9c400             	lda #$c4			; GET_FILE_INFO
  1262  959d 20288b             	jsr mli
  1263  95a0 f003               	beq +
  1264  95a2 4c718b             	jmp ferr
  1265  95a5 af080f00           +	lda+3 FT+8			; the storage type
  1266  95a9 29ff00             	and #$00ff
  1267  95ac c90d00             	cmp #$0d
  1268  95af d00b               	bne @pn
  1269  95b1 a9c100             	lda #$c1			; DESTROY
  1270  95b4 8510               	sta d4
  1271  95b6 20fb94             	jsr fi_call1x
  1272  95b9 4ca794             	jmp fi_drop
  1273                          @pn:
  1274  95bc a92c004c4f1c       	+ERROR E_PN
  1275                          
  1276                          ; CATALOG [path$]: as the filer's C command (the prefix's directory if no path)
  1277                          st_catalog:
  1278  95c2 3b                 	tsc				; 66 bytes: the path
  1279  95c3 38                 	sec
  1280  95c4 e94200             	sbc #66
  1281  95c7 1b                 	tcs
  1282  95c8 6424               	stz a1
  1283  95ca 6426               	stz a1+2
  1284  95cc 20208d             	jsr stmtend
  1285  95cf f006               	beq @p
  1286  95d1 209c90             	jsr fi_sa1
  1287  95d4 20cf8c             	jsr getpath
  1288                          @p:
  1289  95d7 20cd0d             	jsr col0
  1290  95da a524               	lda a1
  1291  95dc a626               	ldx a1+2
  1292  95de 22201000           	jsl MLI_CATALOG
  1293  95e2 29ff00             	and #$00ff
  1294  95e5 8500               	sta d0
  1295  95e7 6402               	stz d0+2
  1296  95e9 d003               	bne +
  1297  95eb 4ca794             	jmp fi_drop
  1298  95ee 4c718b             +	jmp ferr
  1299                          
  1300                          ; FILER: the ROM filer's command line; back here when it quits
  1301                          st_filer:
  1302  95f1 20cd0d             	jsr col0
  1303  95f4 22181000           	jsl MLI_FILER
  1304  95f8 60                 	rts
  1305                          
  1306                          ; ---------------------------------------------------------------- SAVE, LOAD
  1307                          
  1308                          ; SAVE path$: the program, packed as PACK makes it, as a BAS file ($FC). A file that's
  1309                          ; already there with that name is replaced
  1310                          st_save:
  1311  95f9 3b                 	tsc				; 66 bytes: the path
  1312  95fa 38                 	sec
  1313  95fb e94200             	sbc #66
  1314  95fe 1b                 	tcs
  1315  95ff 209c90             	jsr fi_sa1
  1316  9602 20cf8c             	jsr getpath
  1317  9605 20cf6a             	jsr pklen			; D3 = the lines' length, D4 the pack's
  1318  9608 207497             	jsr lsroom
  1319  960b a01c00b7388524c8...	+LDD32 D_STRTOP,a1		; the pack goes in the free memory
  1320  9618 20106b             	jsr packto
  1321  961b a90100             	lda #1				; DESTROY the old one (not there is fine)
  1322  961e 8f000f00           	sta+3 FT
  1323  9622 209c90             	jsr fi_sa1
  1324  9625 a20100             	ldx #1
  1325  9628 20648b             	jsr put24
  1326  962b a9c100             	lda #$c1
  1327  962e 20288b             	jsr mli
  1328  9631 f008               	beq +
  1329  9633 c94600             	cmp #$46
  1330  9636 f003               	beq +
  1331  9638 4c718b             	jmp ferr
  1332  963b 209c90             +	jsr fi_sa1
  1333  963e a9fc008504a90000...	+LDI32 $fc,d1			; BAS
  1334  9648 a901008508a90000...	+LDI32 1,d2
  1335  9652 205b8d             	jsr create
  1336  9655 f003               	beq +
  1337  9657 4c718b             	jmp ferr
  1338  965a 209c90             +	jsr fi_sa1
  1339  965d 20ae97             	jsr lsopen
  1340  9660 a01c00b7388528c8...	+LDD32 D_STRTOP,a2
  1341  966d a9cb00             	lda #$cb			; WRITE
  1342  9670 20e297             	jsr lsxfer
  1343  9673 f003               	beq +
  1344  9675 4c718b             	jmp ferr
  1345  9678 4ca794             +	jmp fi_drop
  1346                          
  1347                          ; LOAD path$: replace the program with a BAS file SAVE made (as UNPACK: the variables are
  1348                          ; cleared and the files closed; a running program stops). A file of another type is a Bad
  1349                          ; file mode
  1350                          st_load:
  1351  967b 3b                 	tsc				; 66 bytes: the path
  1352  967c 38                 	sec
  1353  967d e94200             	sbc #66
  1354  9680 1b                 	tcs
  1355  9681 209c90             	jsr fi_sa1
  1356  9684 20cf8c             	jsr getpath
  1357  9687 a90a00             	lda #$0a			; GET_FILE_INFO: is it a BAS file?
  1358  968a 8f000f00           	sta+3 FT
  1359  968e a20100             	ldx #1
  1360  9691 20648b             	jsr put24
  1361  9694 a9c400             	lda #$c4
  1362  9697 20288b             	jsr mli
  1363  969a f003               	beq +
  1364  969c 4c718b             	jmp ferr
  1365  969f af050f00           +	lda+3 FT+5
  1366  96a3 29ff00             	and #$00ff
  1367  96a6 c9fc00             	cmp #$fc
  1368  96a9 f006               	beq +
  1369  96ab a922004c4f1c       	+ERROR E_BM
  1370  96b1 209c90             +	jsr fi_sa1
  1371  96b4 20ae97             	jsr lsopen
  1372  96b7 a90200             	lda #2				; GET_EOF: its length -> D4
  1373  96ba 8f000f00           	sta+3 FT
  1374  96be a514               	lda d5
  1375  96c0 e220               	+A8
  1376  96c2 8f010f00           	sta+3 FT+1
  1377  96c6 c220               	+A16
  1378  96c8 a9d100             	lda #$d1
  1379  96cb 20288b             	jsr mli
  1380  96ce f003               	beq +
  1381  96d0 828800             	brl @ce
  1382  96d3 af020f00           +	lda+3 FT+2
  1383  96d7 8510               	sta d4
  1384  96d9 af040f00           	lda+3 FT+4
  1385  96dd 29ff00             	and #$00ff
  1386  96e0 8512               	sta d4+2
  1387  96e2 a02000b7388540c8...	+LDD32 D_TMPPTR,t0		; room for it in the free memory?
  1388  96ef a01c00b7388544c8...	+LDD32 D_STRTOP,t1
  1389  96fc 38a540e5448540a5...	+SUB32 t1,t0
  1390  9709 a542c512d004a540...	+CMP32 d4,t0
  1391  9713 9056               	bcc @om
  1392  9715 a01c00b7388528c8...	+LDD32 D_STRTOP,a2
  1393  9722 a9ca00             	lda #$ca			; READ
  1394  9725 20e297             	jsr lsxfer
  1395  9728 f003               	beq +
  1396  972a 4c718b             	jmp ferr
  1397  972d a01c00b7388528c8...+	+LDD32 D_STRTOP,a2
  1398  973a a528851ca52a851e   	+MOV32 a2,d7
  1399  9742 18a51c6510851ca5...	+ADD32 d4,d7			; (the pack can't go past what was read)
  1400  974f 3b                 	tsc
  1401  9750 18                 	clc
  1402  9751 694200             	adc #66
  1403  9754 1b                 	tcs
  1404  9755 20b76b             	jsr unpackfrom
  1405  9758 4c1e04             	jmp ready
  1406                          @ce:
  1407  975b d402d400           	+PUSH32 d0			; an error with the file open: close it first
  1408  975f 207398             	jsr lsclose
  1409  9762 688500688502       	+POP32 d0
  1410  9768 4c718b             	jmp ferr
  1411                          @om:
  1412  976b 207398             	jsr lsclose
  1413  976e a901004c4f1c       	+ERROR E_OM
  1414                          
  1415                          ; is there room for D4.L bytes in the free memory (from D_STRTOP up to the temporary
  1416                          ; strings)? Out of memory if not
  1417                          lsroom:
  1418  9774 a02000b7388540c8...	+LDD32 D_TMPPTR,t0
  1419  9781 a01c00b7388544c8...	+LDD32 D_STRTOP,t1
  1420  978e 38a540e5448540a5...	+SUB32 t1,t0
  1421  979b a542c512d004a540...	+CMP32 d4,t0
  1422  97a5 b006               	bcs +
  1423  97a7 a901004c4f1c       	+ERROR E_OM
  1424  97ad 60                 +	rts
  1425                          
  1426                          ; OPEN the counted path at A1 with the LOAD/SAVE I/O buffer -> D5 = the ref_num. ProDOS
  1427                          ; errors are BASIC errors
  1428                          lsopen:
  1429  97ae a90300             	lda #3
  1430  97b1 8f000f00           	sta+3 FT
  1431  97b5 a20100             	ldx #1
  1432  97b8 20648b             	jsr put24
  1433  97bb a900a48524a91700...	+LDI32 MLI_LSBUF,a1
  1434  97c5 a20400             	ldx #4
  1435  97c8 20648b             	jsr put24
  1436  97cb a9c800             	lda #$c8
  1437  97ce 20288b             	jsr mli
  1438  97d1 f003               	beq +
  1439  97d3 4c718b             	jmp ferr
  1440  97d6 af070f00           +	lda+3 FT+7
  1441  97da 29ff00             	and #$00ff
  1442  97dd 8514               	sta d5
  1443  97df 6416               	stz d5+2
  1444  97e1 60                 	rts
  1445                          
  1446                          ; READ (A = $CA) or WRITE ($CB) D4.L bytes at A2 with ref_num D5, 32K at a time, then CLOSE
  1447                          ; -> D0 = the CLOSE's error, Z set if none. Another ProDOS error (or a READ that comes up
  1448                          ; short) closes the file and is a BASIC error. Keeps D4/D5/A2
  1449                          lsxfer:
  1450  97e2 8518               	sta d6
  1451  97e4 d412d410           	+PUSH32 d4
  1452  97e8 a528852ca52a852e   	+MOV32 a2,a3
  1453                          @l:
  1454  97f0 a5100512           	+TST32 d4
  1455  97f4 f077               	beq @c
  1456  97f6 a512               	lda d4+2
  1457  97f8 d007               	bne @big
  1458  97fa a510               	lda d4
  1459  97fc c90080             	cmp #$8000
  1460  97ff 9003               	bcc @n
  1461                          @big:
  1462  9801 a90080             	lda #$8000
  1463                          @n:
  1464  9804 8508               	sta d2				; this piece
  1465  9806 a90400             	lda #4
  1466  9809 8f000f00           	sta+3 FT
  1467  980d a514               	lda d5
  1468  980f e220               	+A8
  1469  9811 8f010f00           	sta+3 FT+1
  1470  9815 c220               	+A16
  1471  9817 a52c8524a52e8526   	+MOV32 a3,a1
  1472  981f a20200             	ldx #2
  1473  9822 20648b             	jsr put24
  1474  9825 a508               	lda d2
  1475  9827 8f050f00           	sta+3 FT+5
  1476  982b a518               	lda d6
  1477  982d 20288b             	jsr mli
  1478  9830 d02b               	bne @e
  1479  9832 af070f00           	lda+3 FT+7
  1480  9836 f01e               	beq @eof
  1481  9838 8508               	sta d2
  1482  983a 18                 	clc
  1483  983b 652c               	adc a3
  1484  983d 852c               	sta a3
  1485  983f a52e               	lda a3+2
  1486  9841 690000             	adc #0
  1487  9844 852e               	sta a3+2
  1488  9846 38                 	sec
  1489  9847 a510               	lda d4
  1490  9849 e508               	sbc d2
  1491  984b 8510               	sta d4
  1492  984d a512               	lda d4+2
  1493  984f e90000             	sbc #0
  1494  9852 8512               	sta d4+2
  1495  9854 809a               	bra @l
  1496                          @eof:
  1497  9856 a94c00             	lda #$4c			; (shorter than it said)
  1498  9859 8500               	sta d0
  1499  985b 6402               	stz d0+2
  1500                          @e:
  1501  985d d402d400           	+PUSH32 d0
  1502  9861 207398             	jsr lsclose
  1503  9864 688500688502       	+POP32 d0
  1504  986a 4c718b             	jmp ferr
  1505                          @c:
  1506  986d 688510688512       	+POP32 d4
  1507                          	; fall into lsclose
  1508                          
  1509                          ; CLOSE ref_num D5 -> D0 = the error, Z set if none
  1510                          lsclose:
  1511  9873 a90100             	lda #1
  1512  9876 8f000f00           	sta+3 FT
  1513  987a a514               	lda d5
  1514  987c e220               	+A8
  1515  987e 8f010f00           	sta+3 FT+1
  1516  9882 c220               	+A16
  1517  9884 a9cc00             	lda #$cc
  1518  9887 4c288b             	jmp mli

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
    11  988a 20f341             	jsr textback			; (in a graphics mode the text wouldn't show)
    12  988d 20499b             	jsr pgstart
    13  9890 20740f             	jsr peek
    14  9893 f00f               	beq @manual
    15  9895 a500               	lda d0
    16  9897 29ff00             	and #$00ff
    17  989a c93a00             	cmp #':'
    18  989d f005               	beq @manual
    19  989f c9a200             	cmp #TK_ELSE
    20  98a2 d00d               	bne @topic
    21                          @manual:
    22  98a4 a904548520a91c00...	+LDI32 manual, a0
    23  98ae 4c529b             	jmp pager
    24                          @topic:
    25                          	; the topic: a keyword (a token) or a word
    26  98b1 18a5386980018524...	+LEAD D_WORD, a1
    27  98c0 a500               	lda d0
    28  98c2 29ff00             	and #$00ff
    29  98c5 c98000             	cmp #$80
    30  98c8 9032               	bcc @word
    31  98ca e634d002e636       	+INC32 a5
    32  98d0 c9ff00             	cmp #TK_EXT
    33  98d3 d012               	bne @tk
    34  98d5 a73429ff00         	+GETC a5
    35  98da 8500               	sta d0
    36  98dc e634d002e636       	+INC32 a5
    37  98e2 20299b             	jsr kwname2
    38  98e5 8003               	bra @cp
    39                          @tk:
    40  98e7 201e9b             	jsr kwname
    41                          @cp:
    42  98ea a00000             	ldy #0
    43  98ed e220               	+A8
    44                          @cpl:
    45  98ef b720               	lda [a0],y
    46  98f1 9724               	sta [a1],y
    47  98f3 f003               	beq @cpe
    48  98f5 c8                 	iny
    49  98f6 80f7               	bra @cpl
    50                          @cpe:
    51  98f8 c220               	+A16
    52  98fa 8062               	bra @find
    53                          @word:
    54  98fc a73429ff00         	+GETC a5
    55  9901 8500               	sta d0
    56  9903 c92400             	cmp #'$'
    57  9906 f014               	beq @wc
    58  9908 c92500             	cmp #'%'
    59  990b f00f               	beq @wc
    60  990d c92600             	cmp #'&'
    61  9910 f00a               	beq @wc
    62  9912 20d40f             	jsr islabel
    63  9915 b03f               	bcs @we
    64  9917 a500               	lda d0
    65  9919 29ff00             	and #$00ff
    66                          @wc:
    67  991c c96100             	cmp #'a'
    68  991f 9008               	bcc @wu
    69  9921 c97b00             	cmp #'z'+1
    70  9924 b003               	bcs @wu
    71  9926 e91f00             	sbc #$20-1			; (carry clear)
    72                          @wu:
    73  9929 e220               	+A8
    74  992b 8724               	sta [a1]
    75  992d c220               	+A16
    76  992f e624d002e626       	+INC32 a1
    77  9935 e634d002e636       	+INC32 a5
    78  993b 18a53869a8018520...	+LEAD D_WORD+40, a0
    79  994a a526c522d004a524...	+CMP32 a0, a1
    80  9954 90a6               	bcc @word
    81                          @we:
    82  9956 e220               	+A8
    83  9958 a900               	lda #0
    84  995a 8724               	sta [a1]
    85  995c c220               	+A16
    86                          @find:
    87  995e a5348520a5368522   	+MOV32 a5, a0			; whatever else is on the statement (HELP FNX: FN)
    88  9966 20e50f             	jsr skipstmt
    89  9969 a5208534a5228536   	+MOV32 a0, a5
    90  9971 18a5386980018520...	+LEAD D_WORD, a0
    91  9980 a72029ff00         	+GETC a0
    92  9985 f068               	beq @none
    93  9987 a9e39a8524a91d00...	+LEAC hp_kws, a1
    94  9991 200b9b             	jsr strsame
    95  9994 d003               	bne +
    96  9996 82b300             	brl @list
    97                          +
    98                          	; the help table: names, an empty name, the text
    99  9999 a9161a8528a91c00...	+LDI32 helptab, a2
   100                          @l:
   101  99a3 20ec9a             	jsr hp_a2b
   102  99a6 f047               	beq @none			; the end of the table
   103  99a8 640c               	stz d3				; matched
   104                          @n:
   105  99aa 20ec9a             	jsr hp_a2b
   106  99ad f026               	beq @ne
   107  99af 18a5386980018520...	+LEAD D_WORD, a0
   108  99be a5288524a52a8526   	+MOV32 a2, a1
   109  99c6 200b9b             	jsr strsame
   110  99c9 d005               	bne @ns
   111  99cb a90100             	lda #1
   112  99ce 850c               	sta d3
   113                          @ns:
   114  99d0 20f29a             	jsr hp_skip
   115  99d3 80d5               	bra @n
   116                          @ne:
   117  99d5 e628d002e62a       	+INC32 a2			; the text
   118  99db a50c               	lda d3
   119  99dd d005               	bne @show
   120  99df 20f29a             	jsr hp_skip
   121  99e2 80bf               	bra @l
   122                          @show:
   123  99e4 a5288520a52a8522   	+MOV32 a2, a0
   124  99ec 4c529b             	jmp pager
   125                          @none:
   126  99ef 20d70d             	jsr pstr
   127  99f2 4e6f2068656c7020...	!tx "No help for ",0
   128  99ff 18a5386980018520...	+LEAD D_WORD, a0
   129  9a0e 20060e             	jsr puts
   130  9a11 20d70d             	jsr pstr
   131  9a14 2e2048454c50204b...	!tx ". HELP KEYWORDS lists what there is, HELP the manual.",13,0
   132  9a4b 60                 	rts
   133                          @list:
   134                          	; HELP KEYWORDS: every name in the help table, in columns
   135  9a4c 20d70d             	jsr pstr
   136  9a4f 48454c5020697320...	!tx "HELP is there for these (HELP name):",13,0
   137  9a75 a9161a8528a91c00...	+LDI32 helptab, a2
   138  9a7f 6410               	stz d4				; column
   139  9a81 a24200             	ldx #66				; the last column a name can start in
   140  9a84 20009b             	jsr hp_vm9
   141  9a87 f003               	beq +
   142  9a89 a21a00             	ldx #26
   143  9a8c 861c               +	stx d7
   144                          @ll:
   145  9a8e 20ec9a             	jsr hp_a2b
   146  9a91 f04d               	beq @le
   147                          @ln:
   148  9a93 20ec9a             	jsr hp_a2b
   149  9a96 f03d               	beq @lt
   150  9a98 a5288520a52a8522   	+MOV32 a2, a0
   151  9aa0 a51c               	lda d7				; a new row?
   152  9aa2 c510               	cmp d4
   153  9aa4 b005               	bcs @lp
   154  9aa6 20ba0d             	jsr crlf
   155  9aa9 6410               	stz d4
   156                          @lp:
   157  9aab 20060e             	jsr puts
   158                          @lsk:
   159  9aae e610               	inc d4
   160  9ab0 20ec9a             	jsr hp_a2b
   161  9ab3 08                 	php
   162  9ab4 e628d002e62a       	+INC32 a2
   163  9aba 28                 	plp
   164  9abb d0f1               	bne @lsk
   165                          @lpad:
   166  9abd a510               	lda d4				; to the next 13 column stop
   167                          @lm:
   168  9abf c90d00             	cmp #13
   169  9ac2 9005               	bcc @lr
   170  9ac4 e90d00             	sbc #13
   171  9ac7 80f6               	bra @lm
   172                          @lr:
   173  9ac9 c90000             	cmp #0
   174  9acc f0c5               	beq @ln
   175  9ace 20bf0d             	jsr space
   176  9ad1 e610               	inc d4
   177  9ad3 80e8               	bra @lpad
   178                          @lt:
   179  9ad5 e628d002e62a       	+INC32 a2			; skip the text
   180  9adb 20f29a             	jsr hp_skip
   181  9ade 80ae               	bra @ll
   182                          @le:
   183  9ae0 4cba0d             	jmp crlf
   184                          
   185                          hp_kws:
   186  9ae3 4b4559574f524453...	!tx "KEYWORDS",0
   187                          
   188                          ; A = the byte at A2 (Z set if it's 0)
   189                          hp_a2b:
   190  9aec a728               	lda [a2]
   191  9aee 29ff00             	and #$00ff
   192  9af1 60                 	rts
   193                          
   194                          ; move A2 past the zero that ends the string at A2
   195                          hp_skip:
   196  9af2 a728               	lda [a2]
   197  9af4 e628d002e62a       	+INC32 a2
   198  9afa 29ff00             	and #$00ff
   199  9afd d0f3               	bne hp_skip
   200  9aff 60                 	rts
   201                          
   202                          ; Z set if IO_VIDMODE is 9 (80 columns)
   203                          hp_vm9:
   204  9b00 e220               	+A8
   205  9b02 af20fc1b           	lda IO_VIDMODE
   206  9b06 c909               	cmp #9
   207  9b08 c220               	+A16
   208  9b0a 60                 	rts
   209                          
   210                          ; are the zero terminated strings at A0 and A1 the same? Z set if so. keeps A2
   211                          ; (A0 and A1 are kept too)
   212                          strsame:
   213  9b0b a00000             	ldy #0
   214  9b0e e220               	+A8
   215                          @l:
   216  9b10 b720               	lda [a0],y
   217  9b12 d724               	cmp [a1],y
   218  9b14 d005               	bne @r
   219  9b16 c8                 	iny
   220  9b17 c900               	cmp #0
   221  9b19 d0f5               	bne @l
   222                          @r:
   223  9b1b c220               	+A16
   224  9b1d 60                 	rts
   225                          
   226                          ; the name of token D0 -> A0
   227                          kwname:
   228  9b1e a500               	lda d0
   229  9b20 297f00             	and #$7f
   230  9b23 aa                 	tax
   231  9b24 a05214             	ldy #kwtab
   232  9b27 800a               	bra hp_kwn
   233                          ; the name of two byte token D0 (the TX_ number) -> A0
   234                          kwname2:
   235  9b29 a500               	lda d0
   236  9b2b 291f00             	and #$1f
   237  9b2e 3a                 	dec
   238  9b2f aa                 	tax
   239  9b30 a06313             	ldy #kwtab2
   240                          ; A0 = the address of string X (from 0) of the table at Y (in the code bank)
   241                          hp_kwn:
   242  9b33 ca                 	dex
   243  9b34 300b               	bmi @d
   244                          @s:
   245  9b36 b90000             	lda+2 0,y
   246  9b39 c8                 	iny
   247  9b3a 29ff00             	and #$00ff
   248  9b3d d0f7               	bne @s
   249  9b3f 80f2               	bra hp_kwn
   250                          @d:
   251  9b41 8420               	sty a0
   252  9b43 a91d00             	lda #CB >> 16
   253  9b46 8522               	sta a0+2
   254  9b48 60                 	rts
   255                          
   256                          ; the pager: start counting rows (D_PGROW) for a new piece of text
   257                          pgstart:
   258  9b49 a90000             	lda #0
   259  9b4c a064079738         	+STD D_PGROW
   260  9b51 60                 	rts
   261                          
   262                          ; print the text at A0 (lines end with 10, the text with 0), word wrapped to the screen
   263                          ; width (a long line's next lines keep its indent), stopping every screenful for a key:
   264                          ; space goes on, anything else stops
   265                          pager:
   266  9b52 a5208528a522852a   	+MOV32 a0, a2
   267  9b5a a24f00             	ldx #79				; the width we fill (one less than the screen's)
   268  9b5d 20009b             	jsr hp_vm9
   269  9b60 f003               	beq +
   270  9b62 a22700             	ldx #39
   271  9b65 8614               +	stx d5
   272                          @line:
   273  9b67 20ec9a             	jsr hp_a2b
   274  9b6a d001               	bne +
   275  9b6c 60                 	rts
   276                          +
   277                          	; the indent
   278  9b6d 6410               	stz d4
   279                          @in:
   280  9b6f 20ec9a             	jsr hp_a2b
   281  9b72 c92000             	cmp #' '
   282  9b75 d00a               	bne @ie
   283  9b77 e628d002e62a       	+INC32 a2
   284  9b7d e610               	inc d4
   285  9b7f 80ee               	bra @in
   286                          @ie:
   287  9b81 a514               	lda d5
   288  9b83 4a                 	lsr
   289  9b84 c510               	cmp d4				; at most half the width
   290  9b86 b002               	bcs @is
   291  9b88 8510               	sta d4
   292                          @is:
   293  9b8a a510               	lda d4
   294  9b8c 850c               	sta d3				; column
   295  9b8e 20249c             	jsr @indent
   296                          @w:
   297                          	; spaces before the next word
   298  9b91 6404               	stz d1
   299                          @sp:
   300  9b93 20ec9a             	jsr hp_a2b
   301  9b96 c92000             	cmp #' '
   302  9b99 d00a               	bne @wl
   303  9b9b e628d002e62a       	+INC32 a2
   304  9ba1 e604               	inc d1
   305  9ba3 80ee               	bra @sp
   306                          @wl:
   307                          	; the word's length
   308  9ba5 a00000             	ldy #0
   309                          @wlc:
   310  9ba8 b728               	lda [a2],y
   311  9baa 29ff00             	and #$00ff
   312  9bad f00d               	beq @wle
   313  9baf c90a00             	cmp #10
   314  9bb2 f008               	beq @wle
   315  9bb4 c92000             	cmp #' '
   316  9bb7 f003               	beq @wle
   317  9bb9 c8                 	iny
   318  9bba 80ec               	bra @wlc
   319                          @wle:
   320  9bbc 8408               	sty d2
   321  9bbe 98                 	tya
   322  9bbf f04c               	beq @eol			; the end of the line
   323  9bc1 18                 	clc
   324  9bc2 650c               	adc d3
   325  9bc4 6504               	adc d1
   326  9bc6 c514               	cmp d5
   327  9bc8 f016               	beq @fit
   328  9bca 9014               	bcc @fit
   329  9bcc a50c               	lda d3				; doesn't fit: on the next line (unless it's the first word)
   330  9bce c510               	cmp d4
   331  9bd0 f00e               	beq @fit
   332  9bd2 20349c             	jsr @nl
   333  9bd5 304c               	bmi @stop
   334  9bd7 a510               	lda d4
   335  9bd9 850c               	sta d3
   336  9bdb 20249c             	jsr @indent
   337  9bde 6404               	stz d1
   338                          @fit:
   339  9be0 a50c               	lda d3
   340  9be2 18                 	clc
   341  9be3 6504               	adc d1
   342  9be5 850c               	sta d3
   343                          @fs:
   344  9be7 a504               	lda d1
   345  9be9 f007               	beq @fw
   346  9beb c604               	dec d1
   347  9bed 20bf0d             	jsr space
   348  9bf0 80f5               	bra @fs
   349                          @fw:
   350  9bf2 a50c               	lda d3
   351  9bf4 18                 	clc
   352  9bf5 6508               	adc d2
   353  9bf7 850c               	sta d3
   354                          @fc:
   355  9bf9 20ec9a             	jsr hp_a2b
   356  9bfc 8500               	sta d0
   357  9bfe e628d002e62a       	+INC32 a2
   358  9c04 201d0d             	jsr putc
   359  9c07 c608               	dec d2
   360  9c09 d0ee               	bne @fc
   361  9c0b 8084               	bra @w
   362                          @eol:
   363  9c0d 20ec9a             	jsr hp_a2b
   364  9c10 c90a00             	cmp #10
   365  9c13 d006               	bne @el
   366  9c15 e628d002e62a       	+INC32 a2
   367                          @el:
   368  9c1b 20349c             	jsr @nl
   369  9c1e 3003               	bmi @stop
   370  9c20 8244ff             	brl @line
   371                          @stop:
   372  9c23 60                 	rts
   373                          ; the indent: D4 spaces
   374                          @indent:
   375  9c24 a510               	lda d4
   376  9c26 8500               	sta d0
   377                          @ii:
   378  9c28 a500               	lda d0
   379  9c2a f007               	beq @ir
   380  9c2c c600               	dec d0
   381  9c2e 20bf0d             	jsr space
   382  9c31 80f5               	bra @ii
   383                          @ir:
   384  9c33 60                 	rts
   385                          ; a new line, and a pause when the screen is full. N set if the reader wants to stop
   386                          @nl:
   387  9c34 20ba0d             	jsr crlf
   388  9c37 a90100             	lda #1
   389  9c3a 8500               	sta d0
   390  9c3c 6402               	stz d0+2
   391                          	; (falls into pgrows)
   392                          
   393                          ; D0 more rows have been printed: pause if that fills the screen. N set (D0 = -1) if
   394                          ; the reader wants to stop. keeps D1-D7/A0-A6
   395                          pgrows:
   396  9c3e a06407b738         	+LDD D_PGROW
   397  9c43 18                 	clc
   398  9c44 6500               	adc d0
   399  9c46 9738               	sta [a6],y
   400  9c48 a22100             	ldx #33				; rows before a pause
   401  9c4b 20009b             	jsr hp_vm9
   402  9c4e f003               	beq +
   403  9c50 a21000             	ldx #16
   404  9c53 a06407b738         +	+LDD D_PGROW			; (doesn't change X)
   405  9c58 8600               	stx d0
   406  9c5a c500               	cmp d0
   407  9c5c 9047               	bcc pg_ok
   408  9c5e a90000             	lda #0
   409  9c61 9738               	sta [a6],y
   410                          ; "-- press space for more --": N set (D0 = -1) if a key other than space was pressed
   411                          pgpause:
   412  9c63 d422d420           	+PUSH32 a0
   413  9c67 a9b59c8520a91d00...	+LEAC pg_more, a0
   414  9c71 20060e             	jsr puts
   415  9c74 20b60e             	jsr getkey
   416  9c77 d400               	pei (d0)
   417  9c79 a9b59c8520a91d00...	+LEAC pg_more, a0		; rub the prompt out
   418                          @rub:
   419  9c83 a72029ff00         	+GETC a0
   420  9c88 f00b               	beq @rd
   421  9c8a 20d70d             	jsr pstr
   422  9c8d 08200800           	!tx 8," ",8,0
   423  9c91 e620               	inc a0
   424  9c93 80ee               	bra @rub
   425                          @rd:
   426  9c95 fa                 	plx
   427  9c96 688520688522       	+POP32 a0
   428  9c9c 8a                 	txa
   429  9c9d 29ff00             	and #$00ff
   430  9ca0 c92000             	cmp #' '
   431  9ca3 d008               	bne pg_no
   432                          pg_ok:
   433  9ca5 6400               	stz d0
   434  9ca7 6402               	stz d0+2
   435  9ca9 a90000             	lda #0
   436  9cac 60                 	rts
   437                          pg_no:
   438  9cad a9ffff             	lda #$ffff
   439  9cb0 8500               	sta d0
   440  9cb2 8502               	sta d0+2
   441  9cb4 60                 	rts
   442                          pg_more:
   443  9cb5 2d2d207072657373...	!tx "-- press space for more --",0

; ******** Source: b816.a
    35                          	; HELP
    36                          
    37                          codeend
    38                          !if codeend > $10000 {
    39                          	!error "the code doesn't fit in bank $1D"
    40                          }
