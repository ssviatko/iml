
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
    39                          EDVEC = $1028	; the screen editor (docs/editor.md): JMP abs.l, A6 = its table
    40                          MLI_FBUFS = $178000	; the I/O buffers of files #1-#8, 1024 bytes each
    41                          MLI_LSBUF = $17a400	; the I/O buffer of LOAD and SAVE
    42                          MLI_LTBUF = $17a800	; LOADTEXT: a line of the file (2048 bytes)
    43                          LTMAX = 2047	; (the longest line LOADTEXT takes)
    44                          BASTOP = MLI_FBUFS	; BASIC's memory (blocks, packs, listings) ends here: the
    45                          					; file, filer and LOAD/SAVE buffers are above it
    46                          
    47                          FP_INIT = IO+$40	; FP commands: bit 6 = 0 FACC / 1 FARG, $20 = 80 bit
    48                          FP_MUL = IO+$42
    49                          FP_DIV = IO+$43
    50                          FP_ADD = IO+$44
    51                          FP_SUB = IO+$45
    52                          FP_LN = IO+$46
    53                          FP_ILOAD = IO+$47
    54                          FP_EXP = IO+$49
    55                          FP_SIN = IO+$4a
    56                          FP_COS = IO+$4b
    57                          FP_TAN = IO+$4c
    58                          FP_ATN = IO+$4d
    59                          FP_POW = IO+$4e
    60                          FP_CMP = IO+$4f
    61                          FP_FROMA = IO+$50
    62                          FP_TOA = IO+$51
    63                          FP_FUNC = IO+$52	; low bits: 0 log10 1 sqrt 2 abs 3 neg 4 floor 5 ceil 6 trunc 7 round 8 asin 9 acos
    64                          FP_CLASS = IO+$53	; FPCOND: 1 zero, 2 negative, $10 NaN, $20 infinite
    65                          FP_ISAVEC = IO+$54	; to FPINT, FPCOND $20 if out of range
    66                          FP_TOAF = IO+$55	; fixed point text, low bits = decimals
    67                          FP_TOAE = IO+$56	; exponent text
    68                          FPCOND = $1bfcbf
    69                          FPASCII = $1bfcc0
    70                          FPINT = $1bfcd8
    71                          FPACC = $1bfce0
    72                          FPARG = $1bfcf0
    73                          X = $20	; extended (80 bit) operation on FACC
    74                          XA = $60	; extended operation on FARG
    75                          
    76                          BRKKEY = 26	; Ctrl-Z stops a program (Ctrl-C belongs to tconsole)
    77                          DEF_LOMEM = $10000
    78                          DEF_HIMEM = $16ffff
    79                          RAMTOP = $180000	; video memory starts here
    80                          X1CEND = $200000	; the end of memory (UNPACK can read the ROM too)
    81                          
    82                          ; ---------------------------------------------------------------- internal variables (at LOMEM, A6)
    83                          
    84                          D_MAGIC = 0
    85                          D_LOMEM = 4	; where this block was set up (checked by the warm start)
    86                          D_HIMEM = 8	; HIMEM as given (last usable byte)
    87                          D_MEMTOP = 12	; HIMEM+1, even: the variable table grows down from here
    88                          D_PRGEND = 16	; the zero word that ends the program
    89                          D_VARBOT = 20	; bottom of the variable table
    90                          D_STRBOT = 24	; string heap: start
    91                          D_STRTOP = 28	; string heap: next free byte
    92                          D_TMPPTR = 32	; temporary strings: grow down from VARBOT, reset every statement
    93                          D_GARBAGE = 36	; bytes of dead strings in the heap
    94                          D_CURLIN = 40	; line being run (D_DIRBUF for a direct command)
    95                          D_STMT = 44	; start of the statement being run
    96                          D_CSP = 48	; control stack pointer (grows down)
    97                          D_DATLIN = 52	; READ position: line,
    98                          D_DATPTR = 56	; and text pointer
    99                          D_CONTLIN = 60	; CONT: line,
   100                          D_CONTPTR = 64	; and text pointer (0 = can't continue)
   101                          D_GCROOT = 68	; garbage collection: one more string pointer to update
   102                          D_FORVAR = 72	; FOR: variable address
   103                          D_INSAVE = 76	; INPUT: start of the statement, to redo it
   104                          D_SWDEFP = 80	; SWITCH: DEFAULT text pointer (0 = none),
   105                          D_SWDEFL = 84	; and line
   106                          D_SLIF = 88	; .b running the THEN part of a one line IF
   107                          D_TRACE = 89	; .b TRON
   108                          D_DATIN = 90	; .b READ: 0 = find a DATA statement, 1 = at its first item, 2 = after an item
   109                          D_FORKIND = 92	; .w FOR: variable kind
   110                          D_NAMELEN = 94	; .w name just parsed
   111                          D_NAME = 96	; 32 bytes
   112                          D_VA = 128	; value accumulator (16 bytes)
   113                          D_VB = 144	; left operand
   114                          D_VC = 160	; scratch value
   115                          D_VZERO = 176	; 16 zero bytes: the value of a missing array element
   116                          D_SWVAL = 192	; SWITCH value
   117                          D_FORLIM = 208	; FOR limit
   118                          D_FORSTEP = 224	; FOR step
   119                          D_WORK = 240	; 8 bytes
   120                          D_NUMBUF = 256	; 64 bytes: number to text
   121                          D_SCRATCH = 320	; 64 bytes: text to number
   122                          D_WORD = 384	; 64 bytes: keyword being crunched
   123                          D_GARG = 448	; 8 longs: graphics statement arguments
   124                          D_GCNT = 480	; .w how many
   125                          D_GRCOLOR = 482	; .w GRCOLOR
   126                          D_GW = 484	; .w screen width in pixels
   127                          D_GH = 486	; .w height
   128                          D_GROW = 488	; .w bytes per row
   129                          D_GDEEP = 490	; .b 1 = 4096 colors (2 bytes per pixel)
   130                          D_INBUF = 512	; 256 bytes: input line
   131                          D_ONERR = 1800	; ON ERROR GOTO line
   132                          D_ERRLIN = 1804	; the line (pointer) of the last trapped error
   133                          D_ERRSTMT = 1808	; and its statement
   134                          D_FNFRAME = 1812	; the innermost FN call's parameters (0 = none)
   135                          D_UFMT = 1816	; PRINT USING: the format,
   136                          D_UFLEN = 1820	; its length,
   137                          D_UPOS = 1824	; where we are in it
   138                          D_ERRNUM = 1828	; ERR
   139                          D_ERRLINE = 1832	; ERL
   140                          D_ERRCODE = 1836	; .w the error (our number)
   141                          D_ONERRF = 1838	; .b ON ERROR is set
   142                          D_INERR = 1839	; .b running an error handler
   143                          D_UNL = 1840	; .b PRINT USING: no new line at the end
   144                          D_UTYPE = 1841	; .b field: 1 number, 2 !, 3 \ \, 4 &
   145                          D_UBEF = 1842	; .w positions before the point
   146                          D_UDIG = 1844	; .w # positions before the point
   147                          D_UDEC = 1846	; .w digits after the point
   148                          D_UPT = 1848	; .b there is a point
   149                          D_UCOMMA = 1849	; .b commas
   150                          D_UPLUS = 1850	; .b leading +
   151                          D_UTRAIL = 1851	; .b trailing sign: 1 -, 2 +
   152                          D_USTAR = 1852	; .b ** fill
   153                          D_UDOLLAR = 1853	; .b $
   154                          D_UEXP = 1854	; .b ^^^^
   155                          D_UWID = 1856	; .w \ \ width
   156                          D_RNEW = 1860	; RENUM: new first number,
   157                          D_RFROM = 1864	; from this old line,
   158                          D_RSTEP = 1868	; step
   159                          D_LBLCNT = 1872	; .w labels in the cache
   160                          D_LBLOK = 1874	; .b 0 = no cache, 1 = all labels in it, 2 = too many for it
   161                          D_STMTSP = 1876	; the stack pointer each statement starts with
   162                          D_TMPBASE = 1880	; temporary strings start here (0 = at VARBOT)
   163                          D_GCFLOOR = 1884	; garbage collection leaves the heap below this alone (0 = none)
   164                          D_CALLFR = 1888	; the innermost multi-line FN/PROC call's frame (0 = none)
   165                          D_PGROW = 1892	; .w HELP's pager: rows since the last pause
   166                          D_GRAD = 1894	; .b drawing a gradient: pset works out each pixel's color
   167                          D_GDX = 1896	; gradient: the change along x (fixed point, 4096 = 1)
   168                          D_GDY = 1898	; .w and along y
   169                          D_GMIN = 1924	; the value at the start color (64 bits)
   170                          D_GRANGE = 1932	; from there to the end color (64 bits)
   171                          D_ECX = 1940	; big ellipses: the middle x (a float, 10 bytes),
   172                          D_ECY = 1952	; the middle y,
   173                          D_EA = 1964	; half the width,
   174                          D_EB = 1976	; half the height,
   175                          D_ET = 1988	; and a scratch value
   176                          D_OUTPTR = 2000	; when not 0, putc writes here instead (MLIST)
   177                          D_INGP = 2004	; INGEST: where it is in the text,
   178                          D_INGN = 2008	; lines taken in,
   179                          D_INGL = 2012	; and the text line it's on
   180                          D_FREF = 2016	; 8 bytes: files #1-#8: the ProDOS ref_num (0 = not open)
   181                          D_FMODE = 2024	; 8 bytes: 0 closed, 1 INPUT, 2 OUTPUT or APPEND; bit 7 (INPUT):
   182                          					; the last line ended with a CR (a LF next is skipped)
   183                          D_FCOL = 2032	; 8 bytes: the column PRINT # is at in each file (stops at 255)
   184                          D_FOUT = 2040	; .b putc writes to this file (1-8; PRINT #, WRITE #), 0 = screen
   185                          D_LSREF = 2041	; .b LOADTEXT's file (its ref_num) while it reads it, else 0
   186                          D_EDP = 2042	; EDIT: where it is in the edited text (0 = not taking it in)
   187                          					; (2046-2047 free)
   188                          D_GSHIFT = 1908	; .w shift that brings the range under 65536
   189                          D_GRNG16 = 1910	; .w the range shifted
   190                          D_GC1 = 1912	; 3 bytes: the start color's red, green, blue
   191                          D_GDR = 1916	; .w end - start: red
   192                          D_GDG = 1918	; .w green
   193                          D_GDB = 1920	; .w blue
   194                          D_NODITHER = 1922	; .b DITHER 0 (zero, the start: gradients are dithered)
   195                          D_CRUNCH = 768	; 512 bytes: crunched program line
   196                          D_DIRBUF = 1280	; a direct command as a line: length, $ffff, text, then a zero word
   197                          D_CSTBOT = 2048	; control stack
   198                          D_CSTTOP = 10240
   199                          D_LBLTAB = 10240	; label cache: LBLMAX entries of LB_SIZE
   200                          D_SIZE = 16384	; the program starts here
   201                          
   202                          ; label cache entries (built when a label is first looked up, dropped when the program
   203                          ; or the variables are cleared)
   204                          LB_NAME = 0	; the name, in the program text (after the *)
   205                          LB_LINE = 4	; the line it starts
   206                          LB_HASH = 8	; .w
   207                          LB_LEN = 10	; .w
   208                          LB_SIZE = 12
   209                          LBLMAX = (D_SIZE-D_LBLTAB)/LB_SIZE
   210                          
   211                          MAXLINE = 500	; crunched line length limit
   212                          
   213                          ; an FN call's parameters, on the stack: entries are laid out like variables
   214                          FN_PREV = 0	; the call outside this one
   215                          FN_CNT = 4	; .w parameters
   216                          FN_KIND = 6	; .w the function's kind
   217                          FN_CALLER = 8	; the caller's text pointer
   218                          FN_EXPR = 12	; the definition's expression
   219                          FN_ENT = 16
   220                          FN_ESIZE = 56	; size.l, kind.b, namelen.b, name (32), data (16)
   221                          FN_MAX = 8
   222                          FN_SIZE = FN_ENT+FN_MAX*FN_ESIZE
   223                          
   224                          ; a program line: length.w (whole line, even), number.l, the crunched text, a zero
   225                          LNUM = 2	; offset of the line number
   226                          LH = 6	; offset of the text
   227                          DIRECT = $ffffffff	; the line number of a direct command
   228                          
   229                          ; values: a 16 byte block. +0 type.w, +4 data: int64 (hi.l, lo.l), 80 bit float (Intel
   230                          ; byte order, 10 bytes), or string (pointer.l, length.l)
   231                          T_INT = 1
   232                          T_FLT = 2
   233                          T_STR = 3
   234                          
   235                          ; variable kinds (the suffix): %, &, none, $. Bit 7 set = array
   236                          K_INT = 1	; 32 bit integer (4 bytes)
   237                          K_LONG = 2	; 64 bit integer (8 bytes)
   238                          K_FLT = 3	; 80 bit float (10 bytes)
   239                          K_STR = 4	; string descriptor: pointer.l, length.l (8 bytes)
   240                          
   241                          ; variable table entry: size.l, kind.b, namelen.b, name (padded to even), data
   242                          ; array data: ndims.w, count.l * ndims, elements
   243                          ; string heap block: owner.l (the descriptor), length.l, the characters (padded to even)
   244                          
   245                          ; control stack frames
   246                          FRAME = 52
   247                          F_FOR = 1
   248                          F_GOSUB = 2
   249                          F_WHILE = 3
   250                          F_REPEAT = 4
   251                          F_CALL = 5	; a multi-line FN/PROC is running (RETURN, NEXT, FOR stop here)
   252                          FR_TYPE = 0	; .w
   253                          FR_KIND = 2	; .w FOR: variable kind
   254                          FR_VAR = 4	; FOR: variable address
   255                          FR_LINE = 8
   256                          FR_TEXT = 12
   257                          FR_LIMIT = 16	; FOR: limit value (16)
   258                          FR_STEP = 32	; FOR: step value (16)
   259                          FR_SLIF = 48	; .b
   260                          
   261                          ; operators for binop
   262                          OP_ADD = 1
   263                          OP_SUB = 2
   264                          OP_MUL = 3
   265                          OP_DIV = 4
   266                          OP_IDIV = 5
   267                          OP_MOD = 6
   268                          OP_POW = 7
   269                          OP_AND = 8
   270                          OP_OR = 9
   271                          OP_XOR = 10
   272                          OP_REL = 16	; relational: OP_REL + mask of 1 = equal, 2 = less, 4 = greater
   273                          OP_EQ = OP_REL+1
   274                          OP_LT = OP_REL+2
   275                          OP_LE = OP_REL+3
   276                          OP_GT = OP_REL+4
   277                          OP_GE = OP_REL+5
   278                          OP_NE = OP_REL+6
   279                          
   280                          ; error numbers (index into errmsgs)
   281                          E_SN = 0	; syntax
   282                          E_OM = 1	; out of memory
   283                          E_US = 2	; undefined statement (line)
   284                          E_TM = 3	; type mismatch
   285                          E_OV = 4	; overflow
   286                          E_DZ = 5	; division by zero
   287                          E_FC = 6	; illegal function call
   288                          E_NF = 7	; NEXT without FOR
   289                          E_RG = 8	; RETURN without GOSUB
   290                          E_OD = 9	; out of data
   291                          E_BS = 10	; bad subscript
   292                          E_DD = 11	; redimensioned array
   293                          E_LS = 12	; string too long
   294                          E_CN = 13	; can't continue
   295                          E_ST = 14	; formula too complex
   296                          E_WW = 15	; WEND without WHILE
   297                          E_UR = 16	; UNTIL without REPEAT
   298                          E_WH = 17	; WHILE without WEND
   299                          E_IF = 18	; IF without ENDIF
   300                          E_SW = 19	; SWITCH without ENDSWITCH
   301                          E_LL = 20	; line too long
   302                          E_UF = 21	; undefined function
   303                          E_RW = 22	; RESUME without error
   304                          E_UP = 23	; unprintable error (ERROR n with a number BASIC doesn't use)
   305                          E_ID = 24	; illegal direct
   306                          E_UL = 25	; undefined label
   307                          E_AN = 26	; array not dimensioned
   308                          E_DF = 27	; DEF without END FN/END PROC
   309                          E_EF = 28	; END FN without RETURN
   310                          E_EP = 29	; END PROC without PROC
   311                          E_NP = 30	; not a packed program (or a damaged one)
   312                          E_PV = 31	; packed by a different version of BASIC
   313                          E_BN = 32	; bad file number (not 1-8, or not open)
   314                          E_FNF = 33	; file not found
   315                          E_BM = 34	; bad file mode (INPUT # from an output file, ...)
   316                          E_AO = 35	; file already open
   317                          E_IO = 36	; device I/O error (and any other ProDOS error)
   318                          E_FE = 37	; file already exists
   319                          E_DK = 38	; disk full
   320                          E_IE = 39	; input past end
   321                          E_NM = 40	; bad file name
   322                          E_TF = 41	; too many files
   323                          E_DU = 42	; device unavailable
   324                          E_PD = 43	; permission denied
   325                          E_PN = 44	; path not found
   326                          E_LAST = 44	; the last error number
   327                          
   328                          ; ---------------------------------------------------------------- tokens
   329                          
   330                          TK_END = $80	; statements, in the order of stmttab
   331                          TK_FOR = $81
   332                          TK_NEXT = $82
   333                          TK_DATA = $83
   334                          TK_INPUT = $84
   335                          TK_DIM = $85
   336                          TK_READ = $86
   337                          TK_LET = $87
   338                          TK_GOTO = $88
   339                          TK_RUN = $89
   340                          TK_IF = $8a
   341                          TK_RESTORE = $8b
   342                          TK_GOSUB = $8c
   343                          TK_RETURN = $8d
   344                          TK_REM = $8e
   345                          TK_STOP = $8f
   346                          TK_ON = $90
   347                          TK_POKE = $91
   348                          TK_PRINT = $92
   349                          TK_CONT = $93
   350                          TK_LIST = $94
   351                          TK_CLEAR = $95
   352                          TK_NEW = $96
   353                          TK_CLS = $97
   354                          TK_LOCATE = $98
   355                          TK_COLOR = $99
   356                          TK_WHILE = $9a
   357                          TK_WEND = $9b
   358                          TK_REPEAT = $9c
   359                          TK_UNTIL = $9d
   360                          TK_SWITCH = $9e
   361                          TK_CASE = $9f
   362                          TK_DEFAULT = $a0
   363                          TK_ENDSWITCH = $a1
   364                          TK_ELSE = $a2
   365                          TK_ENDIF = $a3
   366                          TK_CALL = $a4
   367                          TK_MONITOR = $a5
   368                          TK_BYE = $a6
   369                          TK_DELETE = $a7
   370                          TK_RANDOMIZE = $a8
   371                          TK_TRON = $a9
   372                          TK_TROFF = $aa
   373                          TK_LINE = $ab
   374                          TK_APOS = $ac	; ' (a REM)
   375                          TK_LOMEM = $ad
   376                          TK_HIMEM = $ae
   377                          TK_GR = $af
   378                          TK_TEXT = $b0
   379                          TK_GRCLS = $b1
   380                          TK_PLOT = $b2
   381                          TK_GRCOLOR = $b3
   382                          TK_RECTANGLE = $b4
   383                          TK_CIRCLE = $b5
   384                          TK_FILLRECT = $b6
   385                          TK_FILLCIRCLE = $b7
   386                          TK_DEF = $b8
   387                          TK_SWAP = $b9
   388                          TK_RENUM = $ba
   389                          TK_RESUME = $bb
   390                          TK_ERROR = $bc
   391                          TK_ELSEIF = $bd
   392                          TK_LABELS = $be
   393                          TK_ARRAYS = $bf
   394                          TK_PROC = $c0
   395                          TK_LASTST = $c0	; last statement token
   396                          TK_THEN = $c1	; other keywords
   397                          TK_TO = $c2
   398                          TK_STEP = $c3
   399                          TK_AND = $c4
   400                          TK_OR = $c5
   401                          TK_XOR = $c6
   402                          TK_NOT = $c7
   403                          TK_MOD = $c8
   404                          TK_TAB = $c9
   405                          TK_SPC = $ca
   406                          TK_USING = $cb
   407                          TK_FN = $cc
   408                          TK_FIRSTFN = $cd	; functions, in the order of fntab
   409                          TK_EXT = $ff	; a two byte token: $ff, then TX_... (1-31, so it never
   410                          					; looks like another token, a quote, a colon or an end of line)
   411                          TX_TIMEGET = 1	; the statement
   412                          TX_FIRSTFN = 2	; then functions, in the order of fntab2
   413                          TX_LASTFN = 11
   414                          TX_HELP = 12	; a statement
   415                          TX_PACK = 13	; a statement
   416                          TX_UNPACK = 14	; a statement
   417                          TX_GRADRECT = 15	; a statement
   418                          TX_GRADCIRCLE = 16	; a statement
   419                          TX_DITHER = 17	; a statement
   420                          TX_DRAWTEXT = 18	; a statement
   421                          TX_TEXTWIDTH = 19	; a function
   422                          TX_MLIST = 20	; a statement
   423                          TX_INGEST = 21	; a statement
   424                          TX_OPEN = 22	; statements: files (OPEN ... RMDIR, in the order of fsttab)
   425                          TX_CLOSE = 23
   426                          TX_WRITE = 24
   427                          TX_KILL = 25
   428                          TX_NAME = 26
   429                          TX_PREFIX = 27
   430                          TX_CATALOG = 28
   431                          TX_FILER = 29
   432                          TX_MKDIR = 30
   433                          TX_RMDIR = 31
   434                          
   435                          ; PACK/UNPACK: a packed program starts with "IMLBPROG", then this (change it whenever
   436                          ; keywords are renumbered, so a pack from an older BASIC isn't misread), the length of
   437                          ; the lines and their checksum, then the lines as they are stored
   438                          PACKVER = 1
   439                          PK_HDR = 20	; header size
   440                          TK_MID = TK_FIRSTFN+27
   441                          TK_EOF = $f7
   442                          TK_LOF = $f8
   443                          TK_SAVE = $f9	; statements after the functions (newstmt checks for them)
   444                          TK_LOAD = $fa
   445                          TK_SAVETEXT = $fb
   446                          TK_LOADTEXT = $fc
   447                          TK_EDIT = $fd
   448                          TK_LASTFN = $f8
   449                          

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
     1                          manual = $1c0000 + $5730
     2                          font = $1c0000 + $f200
     3                          fontend = $1c0000 + $f5c0
     4                          helptab = $1c0000 + $1b16
     5                          dataend = $1c0000 + $f5c0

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
    34  018f 207a03             	jsr setup
    35  0192 20178c             	jsr mliclose0			; (files left open before a reset)
    36  0195 20bb0c             	jsr do_new
    37  0198 20fb03             	jsr banner
    38  019b 4c6004             	jmp ready
    39                          
    40                          warm:
    41  019e 206901             	jsr cr_enter
    42  01a1 a2ffdf             	ldx #STACKTOP
    43  01a4 9a                 	txs
    44  01a5 af001000           	lda+3 BPTR			; where BASIC was last
    45  01a9 8538               	sta a6
    46  01ab af021000           	lda+3 BPTR+2
    47  01af 853a               	sta a6+2
    48  01b1 207e02             	jsr checkblock
    49  01b4 f00f               	beq @ok
    50  01b6 a900008538a90100...	+LDI32 DEF_LOMEM, a6		; or the default place (an image just loaded with bload)
    51  01c0 207e02             	jsr checkblock
    52  01c3 d0af               	bne cold
    53                          @ok:
    54  01c5 202e02             	jsr cr_setbptr
    55  01c8 a0fa07b738c8c817...	+TSTD32 D_EDP			; stopped while EDIT took its text in: memory as it was
    56  01d1 f012               	beq +
    57  01d3 a0fa07a900009738...	+CLRD32 D_EDP
    58  01df 20ba9c             	jsr edmemtop
    59  01e2 20db0c             	jsr clear_all
    60  01e5 20d902             +	jsr checkprog			; the program could have been changed from outside
    61  01e8 f02a               	beq @same
    62  01ea 20190e             	jsr pstr
    63  01ed 50726f6772616d20...	!tx "Program changed: variables cleared",13,0
    64  0211 20db0c             	jsr clear_all
    65                          @same:
    66  0214 a05207e220a90097...	+CLRDB D_LBLOK
    67  021f a04000             	ldy #D_CONTPTR
    68  0222 206302             	jsr cr_sty0
    69  0225 203b02             	jsr cr_cspinit
    70  0228 20fb03             	jsr banner
    71  022b 4c6004             	jmp ready
    72                          
    73                          ; BPTR = A6
    74                          cr_setbptr:
    75  022e a538               	lda a6
    76  0230 8f001000           	sta+3 BPTR
    77  0234 a53a               	lda a6+2
    78  0236 8f021000           	sta+3 BPTR+2
    79  023a 60                 	rts
    80                          
    81                          ; D_CSP = the top of the control stack
    82                          cr_cspinit:
    83  023b 18a5386900288520...	+LEAD D_CSTTOP, a0
    84  024a a03000             	ldy #D_CSP
    85                          	; fall into cr_puta0
    86                          
    87                          ; the long at [A6],Y = A0
    88                          cr_puta0:
    89  024d a520               	lda a0
    90  024f 9738               	sta [a6],y
    91  0251 c8                 	iny
    92  0252 c8                 	iny
    93  0253 a522               	lda a0+2
    94  0255 9738               	sta [a6],y
    95  0257 60                 	rts
    96                          
    97                          ; A0 = the long at [A6],Y
    98                          cr_geta0:
    99  0258 b738               	lda [a6],y
   100  025a 8520               	sta a0
   101  025c c8                 	iny
   102  025d c8                 	iny
   103  025e b738               	lda [a6],y
   104  0260 8522               	sta a0+2
   105  0262 60                 	rts
   106                          
   107                          ; the long at [A6],Y = 0
   108                          cr_sty0:
   109  0263 a90000             	lda #0
   110  0266 9738               	sta [a6],y
   111  0268 c8                 	iny
   112  0269 c8                 	iny
   113  026a 9738               	sta [a6],y
   114  026c 60                 	rts
   115                          
   116                          ; compare the long at direct page X with D_MEMTOP: carry set if >=
   117                          cr_cmpmt:
   118  026d a00e00             	ldy #D_MEMTOP+2
   119  0270 b502               	lda 2,x
   120  0272 d738               	cmp [a6],y
   121  0274 d007               	bne +
   122  0276 a00c00             	ldy #D_MEMTOP
   123  0279 b500               	lda 0,x
   124  027b d738               	cmp [a6],y
   125  027d 60                 +	rts
   126                          
   127                          ; is there a BASIC block at A6? Z set if so
   128                          checkblock:
   129  027e a538               	lda a6
   130  0280 4a                 	lsr
   131  0281 b052               	bcs @no
   132  0283 a53ac90100d005a5...	+CMPI32 DEF_LOMEM, a6
   133  028f 9044               	bcc @no
   134  0291 a53ac91700d005a5...	+CMPI32 BASTOP-D_SIZE, a6
   135  029d b036               	bcs @no
   136  029f a738               	lda [a6]
   137  02a1 c9494d             	cmp #MAGIC_LO
   138  02a4 d02e               	bne @r
   139  02a6 a00200             	ldy #D_MAGIC+2
   140  02a9 b738               	lda [a6],y
   141  02ab c94c36             	cmp #MAGIC_HI
   142  02ae d024               	bne @r
   143  02b0 a00a00             	ldy #D_HIMEM+2			; (a block must stay below the file buffers)
   144  02b3 b738               	lda [a6],y
   145  02b5 c91700             	cmp #BASTOP >> 16
   146  02b8 900b               	bcc @hok
   147  02ba d019               	bne @no
   148  02bc 88                 	dey
   149  02bd 88                 	dey
   150  02be b738               	lda [a6],y
   151  02c0 c90080             	cmp #BASTOP & $ffff
   152  02c3 b010               	bcs @no
   153                          @hok:
   154  02c5 a00400             	ldy #D_LOMEM
   155  02c8 b738               	lda [a6],y
   156  02ca c538               	cmp a6
   157  02cc d006               	bne @r
   158  02ce c8                 	iny
   159  02cf c8                 	iny
   160  02d0 b738               	lda [a6],y
   161  02d2 c53a               	cmp a6+2
   162                          @r:
   163  02d4 60                 	rts
   164                          @no:
   165  02d5 a90100             	lda #1				; clear Z
   166  02d8 60                 	rts
   167                          
   168                          ; walk the program: Z set if it's intact and ends at D_PRGEND. Otherwise it's cut off at
   169                          ; the first bad line (or emptied), D_PRGEND is updated and Z is clear
   170                          checkprog:
   171  02d9 18a5386900408520...	+LEAD D_SIZE, a0
   172  02e8 640c640e           	+CLR32 d3			; the next line number must be at least this
   173                          @l:
   174  02ec a720               	lda [a0]
   175  02ee f05f               	beq @end
   176  02f0 858e               	sta cr_t
   177  02f2 4a                 	lsr
   178  02f3 b055               	bcs @bad
   179  02f5 a58e               	lda cr_t
   180  02f7 c90700             	cmp #LH+1
   181  02fa 904e               	bcc @bad
   182  02fc a00200             	ldy #LNUM
   183  02ff b720               	lda [a0],y
   184  0301 8504               	sta d1
   185  0303 c8                 	iny
   186  0304 c8                 	iny
   187  0305 b720               	lda [a0],y
   188  0307 8506               	sta d1+2
   189  0309 2504               	and d1
   190  030b c9ffff             	cmp #$ffff			; DIRECT
   191  030e f03a               	beq @bad
   192  0310 a506c50ed004a504...	+CMP32 d3, d1
   193  031a 902e               	bcc @bad
   194  031c a504850ca506850e   	+MOV32 d1, d3
   195  0324 e60cd002e60e       	+INC32 d3
   196  032a 18                 	clc
   197  032b a520               	lda a0
   198  032d 658e               	adc cr_t
   199  032f 8524               	sta a1
   200  0331 a522               	lda a0+2
   201  0333 690000             	adc #0
   202  0336 8526               	sta a1+2
   203  0338 a22400             	ldx #a1
   204  033b 206d02             	jsr cr_cmpmt
   205  033e b00a               	bcs @bad
   206  0340 a5248520a5268522   	+MOV32 a1, a0
   207  0348 80a2               	bra @l
   208                          @bad:
   209  034a a90000             	lda #0
   210  034d 8720               	sta [a0]
   211                          @end:
   212  034f a01000             	ldy #D_PRGEND
   213  0352 b738               	lda [a6],y
   214  0354 c520               	cmp a0
   215  0356 d008               	bne @ch
   216  0358 c8                 	iny
   217  0359 c8                 	iny
   218  035a b738               	lda [a6],y
   219  035c c522               	cmp a0+2
   220  035e f009               	beq @r
   221                          @ch:
   222  0360 a01000             	ldy #D_PRGEND
   223  0363 204d02             	jsr cr_puta0
   224  0366 a90100             	lda #1				; changed: clear Z
   225                          @r:
   226  0369 60                 	rts
   227                          
   228                          ; no files open in the block at A6 (D_FREF ... D_FOUT)
   229                          nofiles:
   230  036a a0e007             	ldy #D_FREF
   231  036d a90000             	lda #0
   232  0370 9738               -	sta [a6],y
   233  0372 c8                 	iny
   234  0373 c8                 	iny
   235  0374 c00008             	cpy #D_FREF+32
   236  0377 d0f7               	bne -
   237  0379 60                 	rts
   238                          
   239                          ; set up an empty block at A6 with HIMEM D0
   240                          setup:
   241  037a 202e02             	jsr cr_setbptr
   242  037d a9494d             	lda #MAGIC_LO
   243  0380 8738               	sta [a6]
   244  0382 a00200             	ldy #D_MAGIC+2
   245  0385 a94c36             	lda #MAGIC_HI
   246  0388 9738               	sta [a6],y
   247  038a a00400             	ldy #D_LOMEM
   248  038d a538               	lda a6
   249  038f 9738               	sta [a6],y
   250  0391 c8                 	iny
   251  0392 c8                 	iny
   252  0393 a53a               	lda a6+2
   253  0395 9738               	sta [a6],y
   254  0397 a00800a5009738c8...	+STD32 d0, D_HIMEM
   255  03a4 e600d002e602       	+INC32 d0
   256  03aa a500               	lda d0
   257  03ac 29feff             	and #$fffe
   258  03af 8500               	sta d0
   259  03b1 a00c00a5009738c8...	+STD32 d0, D_MEMTOP
   260  03be a0fa07a900009738...	+CLRD32 D_EDP
   261  03ca a05900e220a90097...	+CLRDB D_TRACE
   262  03d5 a9ff0f             	lda #$fff			; white in every mode
   263  03d8 a0e2019738         	+STD D_GRCOLOR
   264  03dd a08207e220a90097...	+CLRDB D_NODITHER		; gradients dithered
   265  03e8 206a03             	jsr nofiles
   266  03eb a0b000             	ldy #D_VZERO
   267  03ee a90000             	lda #0
   268  03f1 9738               -	sta [a6],y
   269  03f3 c8                 	iny
   270  03f4 c8                 	iny
   271  03f5 c0c000             	cpy #D_VZERO+16
   272  03f8 d0f7               	bne -
   273  03fa 60                 	rts
   274                          
   275                          banner:
   276  03fb 20190e             	jsr pstr
   277  03fe 494d4c2042415349...	!tx "IML BASIC 65816 1.0",13,0
   278  0413 202a04             	jsr fre
   279  0416 20f20e             	jsr pint
   280  0419 20190e             	jsr pstr
   281  041c 2062797465732066...	!tx " bytes free",13,0
   282  0429 60                 	rts
   283                          
   284                          ; free bytes in D0:D1 (as an int64)
   285                          fre:
   286  042a a02000             	ldy #D_TMPPTR
   287  042d b738               	lda [a6],y
   288  042f 8504               	sta d1
   289  0431 c8                 	iny
   290  0432 c8                 	iny
   291  0433 b738               	lda [a6],y
   292  0435 8506               	sta d1+2
   293  0437 a01c00             	ldy #D_STRTOP
   294  043a 38                 	sec
   295  043b a504               	lda d1
   296  043d f738               	sbc [a6],y
   297  043f 8504               	sta d1
   298  0441 c8                 	iny
   299  0442 c8                 	iny
   300  0443 a506               	lda d1+2
   301  0445 f738               	sbc [a6],y
   302  0447 8506               	sta d1+2
   303  0449 a02400             	ldy #D_GARBAGE
   304  044c 18                 	clc
   305  044d a504               	lda d1
   306  044f 7738               	adc [a6],y
   307  0451 8504               	sta d1
   308  0453 c8                 	iny
   309  0454 c8                 	iny
   310  0455 a506               	lda d1+2
   311  0457 7738               	adc [a6],y
   312  0459 8506               	sta d1+2
   313  045b 64006402           	+CLR32 d0
   314  045f 60                 	rts
   315                          
   316                          ; ---------------------------------------------------------------- command loop
   317                          
   318                          ready:
   319  0460 a2ffdf             	ldx #STACKTOP
   320  0463 9a                 	txs
   321  0464 204c05             	jsr toplevel
   322  0467 200f0e             	jsr col0
   323  046a 20190e             	jsr pstr
   324  046d 52656164790d00     	!tx "Ready",13,0
   325                          main:
   326  0474 a2ffdf             	ldx #STACKTOP
   327  0477 9a                 	txs
   328  0478 204c05             	jsr toplevel
   329  047b a01400             	ldy #D_VARBOT
   330  047e 205802             	jsr cr_geta0
   331  0481 a02000             	ldy #D_TMPPTR
   332  0484 204d02             	jsr cr_puta0
   333  0487 20150f             	jsr inputline
   334  048a 30e8               	bmi main			; Ctrl-Z
   335  048c a5208534a5228536   	+MOV32 a0, a5
   336  0494 20b60f             	jsr peek
   337  0497 f0db               	beq main
   338  0499 c93000             	cmp #'0'
   339  049c 9005               	bcc @direct
   340  049e c93a00             	cmp #'9'+1
   341  04a1 9065               	bcc @number
   342                          @direct:
   343  04a3 18a5386906058524...	+LEAD D_DIRBUF+LH, a1
   344  04b2 201d11             	jsr crunch
   345  04b5 18a5386900058520...	+LEAD D_DIRBUF, a0
   346  04c4 a524               	lda a1
   347  04c6 38                 	sec
   348  04c7 e520               	sbc a0
   349  04c9 1a                 	inc
   350  04ca 29feff             	and #$fffe
   351  04cd 8500               	sta d0
   352  04cf 6402               	stz d0+2
   353  04d1 8720               	sta [a0]
   354  04d3 a8                 	tay
   355  04d4 a90000             	lda #0
   356  04d7 9720               	sta [a0],y			; no line after it
   357  04d9 a00200             	ldy #LNUM
   358  04dc a9ffff             	lda #$ffff			; DIRECT
   359  04df 9720               	sta [a0],y
   360  04e1 c8                 	iny
   361  04e2 c8                 	iny
   362  04e3 9720               	sta [a0],y
   363  04e5 a02800             	ldy #D_CURLIN
   364  04e8 204d02             	jsr cr_puta0
   365  04eb 18                 	clc
   366  04ec a520               	lda a0
   367  04ee 690600             	adc #LH
   368  04f1 8534               	sta a5
   369  04f3 a522               	lda a0+2
   370  04f5 690000             	adc #0
   371  04f8 8536               	sta a5+2
   372  04fa a05800e220a90097...	+CLRDB D_SLIF
   373  0505 4c141a             	jmp newstmt
   374                          
   375                          @number:
   376  0508 208405             	jsr linenum
   377  050b a500851ca502851e   	+MOV32 d0, d7
   378  0513 20a30f             	jsr skipsp
   379  0516 18a5386900038524...	+LEAD D_CRUNCH, a1
   380  0525 201d11             	jsr crunch
   381  0528 a524               	lda a1				; length with the final zero
   382  052a 38                 	sec
   383  052b e538               	sbc a6
   384  052d 38                 	sec
   385  052e e90003             	sbc #D_CRUNCH
   386  0531 c90100             	cmp #1
   387  0534 d003               	bne +
   388  0536 a90000             	lda #0				; no text: delete the line
   389  0539 8518               +	sta d6
   390  053b 641a               	stz d6+2
   391  053d 20400b             	jsr edit_line
   392  0540 20db0c             	jsr clear_all
   393  0543 a04000             	ldy #D_CONTPTR
   394  0546 206302             	jsr cr_sty0
   395  0549 8228ff             	brl main
   396                          
   397                          ; back at the top level: no FN/PROC is running
   398                          toplevel:
   399  054c a06607e220a90097...	+CLRDB D_GRAD
   400  0557 a0d007             	ldy #D_OUTPTR			; output back on the screen
   401  055a 206302             	jsr cr_sty0
   402  055d a0f807e220a90097...	+CLRDB D_FOUT
   403  0568 a05407             	ldy #D_STMTSP
   404  056b a9ffdf             	lda #STACKTOP
   405  056e 9738               	sta [a6],y
   406  0570 a90000             	lda #0				; and D_TMPBASE, D_GCFLOOR, D_CALLFR = 0
   407  0573 c8                 	iny
   408  0574 c8                 	iny
   409  0575 9738               -	sta [a6],y
   410  0577 c8                 	iny
   411  0578 c8                 	iny
   412  0579 c06407             	cpy #D_CALLFR+4
   413  057c d0f7               	bne -
   414  057e a01407             	ldy #D_FNFRAME
   415  0581 4c6302             	jmp cr_sty0
   416                          
   417                          ; parse a line number at A5 into D0 (0-4294967294). keeps D2-D7
   418                          linenum:
   419  0584 20b60f             	jsr peek
   420  0587 c93000             	cmp #'0'
   421  058a 906a               	bcc @sn
   422  058c c93a00             	cmp #'9'+1
   423  058f b065               	bcs @sn
   424  0591 64006402           	+CLR32 d0
   425                          @l:
   426  0595 a73429ff00         	+GETC a5
   427  059a 38                 	sec
   428  059b e93000             	sbc #'0'
   429  059e 905c               	bcc @e
   430  05a0 c90a00             	cmp #10
   431  05a3 b057               	bcs @e
   432  05a5 8504               	sta d1
   433  05a7 6406               	stz d1+2
   434  05a9 e634d002e636       	+INC32 a5
   435  05af a502c99919d005a5...	+CMPI32 429496729, d0		; *10 would overflow
   436  05bb f002               	beq +
   437  05bd b037               	bcs @sn
   438  05bf a5008590a5028592   +	+MOV32 d0, cr_u
   439  05c7 06002602           	+LSL32 d0
   440  05cb 06002602           	+LSL32 d0
   441  05cf 18a50065908500a5...	+ADD32 cr_u, d0
   442  05dc 06002602           	+LSL32 d0
   443  05e0 18a50065048500a5...	+ADD32 d1, d0
   444  05ed b007               	bcs @sn
   445  05ef 2500               	and d0
   446  05f1 c9ffff             	cmp #$ffff			; DIRECT
   447  05f4 d09f               	bne @l
   448                          @sn:
   449  05f6 a900004cc91c       	+ERROR E_SN
   450                          @e:
   451  05fc 60                 	rts
   452                          
   453                          ; a line number or a *label at A5 -> D0 = the line number. keeps D2-D7 (and A0-A2)
   454                          jumpline:
   455  05fd 20b60f             	jsr peek
   456  0600 c92a00             	cmp #'*'
   457  0603 f003               	beq +
   458  0605 4c8405             	jmp linenum
   459  0608 d40ad408           +	+PUSH32 d2
   460  060c d422d420           	+PUSH32 a0
   461  0610 d42ad428           	+PUSH32 a2
   462  0614 e634d002e636       	+INC32 a5
   463  061a a5348528a536852a   	+MOV32 a5, a2			; the name
   464                          @n:
   465  0622 a73429ff00         	+GETC a5
   466  0627 8500               	sta d0
   467  0629 201b10             	jsr cr_islab
   468  062c b008               	bcs @e
   469  062e e634d002e636       	+INC32 a5
   470  0634 80ec               	bra @n
   471                          @e:
   472  0636 a534               	lda a5
   473  0638 38                 	sec
   474  0639 e528               	sbc a2
   475  063b 8508               	sta d2				; its length
   476  063d 640a               	stz d2+2
   477  063f f02f               	beq @sn
   478  0641 207606             	jsr lblfind
   479  0644 a5200522           	+TST32 a0
   480  0648 f020               	beq @ul
   481  064a a00200             	ldy #LNUM
   482  064d b720               	lda [a0],y
   483  064f 8500               	sta d0
   484  0651 c8                 	iny
   485  0652 c8                 	iny
   486  0653 b720               	lda [a0],y
   487  0655 8502               	sta d0+2
   488  0657 68852868852a       	+POP32 a2
   489  065d 688520688522       	+POP32 a0
   490  0663 68850868850a       	+POP32 d2
   491  0669 60                 	rts
   492                          @ul:
   493  066a a919004cc91c       	+ERROR E_UL
   494                          @sn:
   495  0670 a900004cc91c       	+ERROR E_SN
   496                          
   497                          ; the line that label A2 (D2 characters) starts -> A0, or 0. keeps D2/A2 (and the rest)
   498                          lblfind:
   499  0676 a05207b73829ff00   	+LDDB D_LBLOK
   500  067e d003               	bne +
   501  0680 20bb07             	jsr lblbuild
   502  0683 20dc06             +	jsr cr_hash
   503  0686 20fd06             	jsr cr_lookup
   504  0689 b00e               	bcs @nf
   505  068b a00400             	ldy #LB_LINE
   506  068e b780               	lda [cr_p],y
   507  0690 8520               	sta a0
   508  0692 c8                 	iny
   509  0693 c8                 	iny
   510  0694 b780               	lda [cr_p],y
   511  0696 8522               	sta a0+2
   512  0698 60                 	rts
   513                          @nf:
   514  0699 64206422           	+CLR32 a0
   515  069d a05207b73829ff00   	+LDDB D_LBLOK
   516  06a5 c90200             	cmp #2
   517  06a8 f001               	beq lblscan			; the cache is full: look through the program
   518  06aa 60                 	rts
   519                          
   520                          ; look through the program for label A2 (D2 characters) -> A0 line, or 0. keeps D2/A2
   521                          lblscan:
   522  06ab 18a5386900408520...	+LEAD D_SIZE, a0
   523                          @l:
   524  06ba a720               	lda [a0]
   525  06bc f011               	beq @no
   526  06be 207607             	jsr cr_lblat
   527  06c1 c508               	cmp d2
   528  06c3 d005               	bne @n
   529  06c5 205207             	jsr cr_cmpn
   530  06c8 f009               	beq @r
   531                          @n:
   532  06ca 20af07             	jsr cr_nextline
   533  06cd 80eb               	bra @l
   534                          @no:
   535  06cf 64206422           	+CLR32 a0
   536                          @r:
   537  06d3 60                 	rts
   538                          
   539                          ; hash of the label A2 (D2 characters) -> D3.W. keeps the rest
   540                          lblhash:
   541  06d4 20dc06             	jsr cr_hash
   542  06d7 850c               	sta d3
   543  06d9 640e               	stz d3+2
   544  06db 60                 	rts
   545                          
   546                          ; the hash of label A2 (D2 characters) -> A and cr_h. keeps the pseudo registers
   547                          cr_hash:
   548  06dc 6488               	stz cr_h
   549  06de a00000             	ldy #0
   550  06e1 b728               -	lda [a2],y
   551  06e3 29ff00             	and #$ff
   552  06e6 858e               	sta cr_t
   553  06e8 a588               	lda cr_h
   554  06ea 0a                 	asl
   555  06eb 0a                 	asl
   556  06ec 0a                 	asl
   557  06ed 0a                 	asl
   558  06ee 0a                 	asl
   559  06ef 38                 	sec
   560  06f0 e588               	sbc cr_h			; * 31
   561  06f2 18                 	clc
   562  06f3 658e               	adc cr_t
   563  06f5 8588               	sta cr_h
   564  06f7 c8                 	iny
   565  06f8 c408               	cpy d2
   566  06fa d0e5               	bne -
   567  06fc 60                 	rts
   568                          
   569                          ; look for label A2 (D2 characters, hash cr_h) in the cache: carry clear and cr_p = its
   570                          ; entry if it's there, else carry set and cr_p = the entry after the last one
   571                          cr_lookup:
   572  06fd 18a5386900288580...	+LEAD D_LBLTAB, cr_p
   573  070c a05007b738         	+LDD D_LBLCNT
   574  0711 858a               	sta cr_c
   575                          @l:
   576  0713 a58a               	lda cr_c
   577  0715 f039               	beq @no
   578  0717 c68a               	dec cr_c
   579  0719 a00800             	ldy #LB_HASH
   580  071c b780               	lda [cr_p],y
   581  071e c588               	cmp cr_h
   582  0720 d01d               	bne @n
   583  0722 a00a00             	ldy #LB_LEN
   584  0725 b780               	lda [cr_p],y
   585  0727 c508               	cmp d2
   586  0729 d014               	bne @n
   587  072b a00000             	ldy #LB_NAME
   588  072e b780               	lda [cr_p],y
   589  0730 8584               	sta cr_q
   590  0732 c8                 	iny
   591  0733 c8                 	iny
   592  0734 b780               	lda [cr_p],y
   593  0736 8586               	sta cr_q+2
   594  0738 205207             	jsr cr_cmpn
   595  073b d002               	bne @n
   596  073d 18                 	clc
   597  073e 60                 	rts
   598                          @n:
   599  073f 18a580690c008580...	+ADDI32 LB_SIZE, cr_p
   600  074e 80c3               	bra @l
   601                          @no:
   602  0750 38                 	sec
   603  0751 60                 	rts
   604                          
   605                          ; compare the D2 characters at cr_q and A2: Z set if they're the same
   606                          cr_cmpn:
   607  0752 a00000             	ldy #0
   608  0755 b784               -	lda [cr_q],y
   609  0757 5728               	eor [a2],y
   610  0759 29ff00             	and #$ff
   611  075c d005               	bne +
   612  075e c8                 	iny
   613  075f c408               	cpy d2
   614  0761 d0f2               	bne -
   615  0763 60                 +	rts
   616                          
   617                          ; the label at the start of line A0 -> A1 = its name, D0 = its length (0 if none)
   618                          lblat:
   619  0764 207607             	jsr cr_lblat
   620  0767 8500               	sta d0
   621  0769 6402               	stz d0+2
   622  076b a5848524a5868526   	+MOV32 cr_q, a1
   623  0773 a500               	lda d0
   624  0775 60                 	rts
   625                          
   626                          ; the same -> cr_q = the name, A = its length (Z set if none). keeps the pseudo registers
   627                          cr_lblat:
   628  0776 a00600             	ldy #LH
   629  0779 b720               -	lda [a0],y
   630  077b 29ff00             	and #$ff
   631  077e c8                 	iny
   632  077f c92000             	cmp #' '
   633  0782 f0f5               	beq -
   634  0784 c92a00             	cmp #'*'
   635  0787 d022               	bne @none
   636  0789 848c               	sty cr_s
   637  078b b720               -	lda [a0],y
   638  078d 29ff00             	and #$ff
   639  0790 201b10             	jsr cr_islab
   640  0793 b003               	bcs +
   641  0795 c8                 	iny
   642  0796 80f3               	bra -
   643  0798 18                 +	clc
   644  0799 a520               	lda a0
   645  079b 658c               	adc cr_s
   646  079d 8584               	sta cr_q
   647  079f a522               	lda a0+2
   648  07a1 690000             	adc #0
   649  07a4 8586               	sta cr_q+2
   650  07a6 98                 	tya
   651  07a7 38                 	sec
   652  07a8 e58c               	sbc cr_s
   653  07aa 60                 	rts
   654                          @none:
   655  07ab a90000             	lda #0
   656  07ae 60                 	rts
   657                          
   658                          ; A0 = the next line
   659                          cr_nextline:
   660  07af a720               	lda [a0]
   661  07b1 18                 	clc
   662  07b2 6520               	adc a0
   663  07b4 8520               	sta a0
   664  07b6 9002               	bcc +
   665  07b8 e622               	inc a0+2
   666  07ba 60                 +	rts
   667                          
   668                          ; build the label cache from the program (the first line with a label wins). keeps all
   669                          lblbuild:
   670  07bb d422d420           	+PUSH32 a0
   671  07bf d42ad428           	+PUSH32 a2
   672  07c3 d40ad408           	+PUSH32 d2
   673  07c7 a05007             	ldy #D_LBLCNT
   674  07ca a90000             	lda #0
   675  07cd 9738               	sta [a6],y
   676  07cf a90100             	lda #1
   677  07d2 a05207e2209738c2...	+STDB D_LBLOK
   678  07db 18a5386900408520...	+LEAD D_SIZE, a0
   679                          @l:
   680  07ea a720               	lda [a0]
   681  07ec f066               	beq @done
   682  07ee 207607             	jsr cr_lblat
   683  07f1 f05c               	beq @nx
   684  07f3 8508               	sta d2
   685  07f5 640a               	stz d2+2
   686  07f7 a5848528a586852a   	+MOV32 cr_q, a2
   687  07ff 20dc06             	jsr cr_hash
   688  0802 20fd06             	jsr cr_lookup			; already there?
   689  0805 9048               	bcc @nx				; a duplicate: the first one counts
   690  0807 a05007b738         	+LDD D_LBLCNT
   691  080c c90002             	cmp #LBLMAX
   692  080f 900e               	bcc @add
   693  0811 a90200             	lda #2				; full: the rest are found by looking
   694  0814 a05207e2209738c2...	+STDB D_LBLOK
   695  081d 8030               	bra @nx
   696                          @add:
   697  081f a00000             	ldy #LB_NAME
   698  0822 a528               	lda a2
   699  0824 9780               	sta [cr_p],y
   700  0826 c8                 	iny
   701  0827 c8                 	iny
   702  0828 a52a               	lda a2+2
   703  082a 9780               	sta [cr_p],y
   704  082c a00400             	ldy #LB_LINE
   705  082f a520               	lda a0
   706  0831 9780               	sta [cr_p],y
   707  0833 c8                 	iny
   708  0834 c8                 	iny
   709  0835 a522               	lda a0+2
   710  0837 9780               	sta [cr_p],y
   711  0839 a00800             	ldy #LB_HASH
   712  083c a588               	lda cr_h
   713  083e 9780               	sta [cr_p],y
   714  0840 a00a00             	ldy #LB_LEN
   715  0843 a508               	lda d2
   716  0845 9780               	sta [cr_p],y
   717  0847 a05007b738         	+LDD D_LBLCNT
   718  084c 1a                 	inc
   719  084d 9738               	sta [a6],y
   720                          @nx:
   721  084f 20af07             	jsr cr_nextline
   722  0852 8096               	bra @l
   723                          @done:
   724  0854 68850868850a       	+POP32 d2
   725  085a 68852868852a       	+POP32 a2
   726  0860 688520688522       	+POP32 a0
   727  0866 60                 	rts
   728                          
   729                          ; A0 = the next variable entry
   730                          cr_nextvar:
   731  0867 a00200             	ldy #2
   732  086a b720               	lda [a0],y
   733  086c aa                 	tax
   734  086d a720               	lda [a0]
   735  086f 18                 	clc
   736  0870 6520               	adc a0
   737  0872 8520               	sta a0
   738  0874 8a                 	txa
   739  0875 6522               	adc a0+2
   740  0877 8522               	sta a0+2
   741                          	; fall into cr_isarr
   742                          
   743                          ; Z clear if the variable entry at A0 is an array
   744                          cr_isarr:
   745  0879 a00400             	ldy #4
   746  087c b720               	lda [a0],y
   747  087e 298000             	and #$80
   748  0881 60                 	rts
   749                          
   750                          ; A0 = D_VARBOT
   751                          cr_vbot:
   752  0882 a01400             	ldy #D_VARBOT
   753  0885 4c5802             	jmp cr_geta0
   754                          
   755                          ; ARRAYS: list the arrays (in the order they were made): name(largest indexes),
   756                          ; elements, bytes
   757                          st_arrays:
   758                          	; count them first, then show the oldest (highest in memory) first
   759  0888 64146416           	+CLR32 d5
   760  088c 208208             	jsr cr_vbot
   761                          @c:
   762  088f a22000             	ldx #a0
   763  0892 206d02             	jsr cr_cmpmt
   764  0895 b010               	bcs @show
   765  0897 207908             	jsr cr_isarr
   766  089a f006               	beq @cn
   767  089c e614d002e616       	+INC32 d5
   768                          @cn:
   769  08a2 206708             	jsr cr_nextvar
   770  08a5 80e8               	bra @c
   771                          @show:
   772  08a7 a5140516           	+TST32 d5
   773  08ab d001               	bne +
   774  08ad 60                 	rts
   775  08ae a514d002c616c614   +	+DEC32 d5			; the one to show: number D5 from the bottom
   776  08b6 208208             	jsr cr_vbot
   777  08b9 a5148510a5168512   	+MOV32 d5, d4
   778  08c1 207908             	jsr cr_isarr
   779                          @f:
   780  08c4 f00e               	beq @fn
   781  08c6 a5100512           	+TST32 d4
   782  08ca f00d               	beq @got
   783  08cc a510d002c612c610   	+DEC32 d4
   784                          @fn:
   785  08d4 206708             	jsr cr_nextvar
   786  08d7 80eb               	bra @f
   787                          @got:
   788  08d9 a520851ca522851e   	+MOV32 a0, d7			; the entry (A4 on the 68000)
   789                          	; the name and its suffix
   790  08e1 a00500             	ldy #5
   791  08e4 b720               	lda [a0],y
   792  08e6 29ff00             	and #$ff
   793  08e9 8504               	sta d1
   794  08eb 6406               	stz d1+2
   795  08ed 18a5206906008520...	+ADDI32 6, a0
   796  08fc 20930e             	jsr putn
   797  08ff 20390a             	jsr cr_kind
   798  0902 bd4b0a             	lda cr_sfx,x
   799  0905 29ff00             	and #$ff
   800  0908 f003               	beq +
   801  090a 20040e             	jsr cr_putca
   802  090d a92800             +	lda #'('
   803  0910 20040e             	jsr cr_putca
   804  0913 a51c8520a51e8522   	+MOV32 d7, a0
   805  091b 20e336             	jsr vardata			; A1 = ndims.w, counts
   806  091e a724               	lda [a1]
   807  0920 3a                 	dec
   808  0921 850c               	sta d3
   809  0923 18                 	clc
   810  0924 a524               	lda a1
   811  0926 690200             	adc #2
   812  0929 8508               	sta d2				; D2 = the counts
   813  092b a526               	lda a1+2
   814  092d 690000             	adc #0
   815  0930 850a               	sta d2+2
   816  0932 a901008518a90000...	+LDI32 1, d6			; elements
   817                          @d:
   818  093c a708               	lda [d2]
   819  093e 8504               	sta d1
   820  0940 a00200             	ldy #2
   821  0943 b708               	lda [d2],y
   822  0945 8506               	sta d1+2
   823  0947 18a5086904008508...	+ADDI32 4, d2
   824  0956 d406d404           	+PUSH32 d1
   825  095a a504d002c606c604   	+DEC32 d1			; the largest index
   826  0962 64006402           	+CLR32 d0
   827  0966 20f20e             	jsr pint
   828  0969 688504688506       	+POP32 d1
   829  096f a5188500a51a8502   	+MOV32 d6, d0
   830  0977 201a76             	jsr mul32lo
   831  097a a5008518a502851a   	+MOV32 d0, d6
   832  0982 a50c               	lda d3
   833  0984 f006               	beq +
   834  0986 a92c00             	lda #','
   835  0989 20040e             	jsr cr_putca
   836  098c c60c               +	dec d3
   837  098e 10ac               	bpl @d
   838  0990 a92900             	lda #')'
   839  0993 20040e             	jsr cr_putca
   840  0996 20010e             -	jsr space
   841  0999 af14fc1b           	lda IO_CON_CURSORH
   842  099d 29ff00             	and #$ff
   843  09a0 c91800             	cmp #24
   844  09a3 90f1               	bcc -
   845  09a5 64006402           	+CLR32 d0
   846  09a9 a5188504a51a8506   	+MOV32 d6, d1
   847  09b1 20f20e             	jsr pint
   848  09b4 20190e             	jsr pstr
   849  09b7 20656c656d656e74...	!tx " elements, ",0
   850  09c3 20390a             	jsr cr_kind			; bytes: elements * size + the header
   851  09c6 bd0337             	lda ksize,x
   852  09c9 29ff00             	and #$ff
   853  09cc 8504               	sta d1
   854  09ce 6406               	stz d1+2
   855  09d0 a5188500a51a8502   	+MOV32 d6, d0
   856  09d8 201a76             	jsr mul32lo
   857  09db d402d400           	+PUSH32 d0			; (vardata changes D0)
   858  09df a51c8520a51e8522   	+MOV32 d7, a0
   859  09e7 20e336             	jsr vardata
   860  09ea 688500688502       	+POP32 d0
   861  09f0 a724               	lda [a1]
   862  09f2 0a                 	asl
   863  09f3 0a                 	asl
   864  09f4 18                 	clc
   865  09f5 690200             	adc #2
   866  09f8 18                 	clc
   867  09f9 6500               	adc d0
   868  09fb 8500               	sta d0
   869  09fd a502               	lda d0+2
   870  09ff 690000             	adc #0
   871  0a02 8502               	sta d0+2
   872  0a04 38                 	sec				; D1 = A1 - the entry + D0
   873  0a05 a524               	lda a1
   874  0a07 e51c               	sbc d7
   875  0a09 8504               	sta d1
   876  0a0b a526               	lda a1+2
   877  0a0d e51e               	sbc d7+2
   878  0a0f 8506               	sta d1+2
   879  0a11 18a50465008504a5...	+ADD32 d0, d1
   880  0a1e 64006402           	+CLR32 d0
   881  0a22 20f20e             	jsr pint
   882  0a25 20190e             	jsr pstr
   883  0a28 2062797465730d00   	!tx " bytes",13,0
   884  0a30 208919             	jsr brkkey
   885  0a33 d003               	bne +
   886  0a35 826ffe             	brl @show
   887  0a38 60                 +	rts
   888                          
   889                          ; X = the kind of the variable entry at D7 (without the array bit)
   890                          cr_kind:
   891  0a39 a51c8520a51e8522   	+MOV32 d7, a0
   892  0a41 a00400             	ldy #4
   893  0a44 b720               	lda [a0],y
   894  0a46 297f00             	and #$7f
   895  0a49 aa                 	tax
   896  0a4a 60                 	rts
   897                          
   898                          cr_sfx:
   899  0a4b 0025260024         	!by 0,'%','&',0,'$'
   900                          
   901                          ; LABELS: list the labels and their lines
   902                          st_labels:
   903  0a50 18a5386900408520...	+LEAD D_SIZE, a0
   904                          @l:
   905  0a5f a720               	lda [a0]
   906  0a61 d001               	bne +
   907  0a63 60                 	rts
   908  0a64 207607             +	jsr cr_lblat
   909  0a67 d003               	bne +
   910  0a69 829a00             	brl @nx
   911                          +
   912  0a6c 8508               	sta d2				; D2 = the length, D6 = the name, D7 = the line
   913  0a6e 640a               	stz d2+2
   914  0a70 a520851ca522851e   	+MOV32 a0, d7
   915  0a78 a5848518a586851a   	+MOV32 cr_q, d6
   916  0a80 a92a00             	lda #'*'
   917  0a83 20040e             	jsr cr_putca
   918  0a86 a5188520a51a8522   	+MOV32 d6, a0
   919  0a8e a5088504a50a8506   	+MOV32 d2, d1
   920  0a96 20930e             	jsr putn
   921  0a99 20010e             -	jsr space			; the line number in column 20 (or after a space)
   922  0a9c af14fc1b           	lda IO_CON_CURSORH
   923  0aa0 29ff00             	and #$ff
   924  0aa3 c91400             	cmp #20
   925  0aa6 90f1               	bcc -
   926  0aa8 a51c8520a51e8522   	+MOV32 d7, a0
   927  0ab0 64006402           	+CLR32 d0
   928  0ab4 a00200             	ldy #LNUM
   929  0ab7 b720               	lda [a0],y
   930  0ab9 8504               	sta d1
   931  0abb c8                 	iny
   932  0abc c8                 	iny
   933  0abd b720               	lda [a0],y
   934  0abf 8506               	sta d1+2
   935  0ac1 20f20e             	jsr pint
   936  0ac4 a5188528a51a852a   	+MOV32 d6, a2
   937  0acc 207606             	jsr lblfind			; the one a jump would go to
   938  0acf a522c51ed004a520...	+CMP32 d7, a0
   939  0ad9 f01b               	beq +
   940  0adb 20190e             	jsr pstr
   941  0ade 2020286475706c69...	!tx "  (duplicate: not used)",0
   942  0af6 20fc0d             +	jsr crlf
   943  0af9 208919             	jsr brkkey
   944  0afc d00e               	bne @r
   945  0afe a51c8520a51e8522   	+MOV32 d7, a0
   946                          @nx:
   947  0b06 20af07             	jsr cr_nextline
   948  0b09 8253ff             	brl @l
   949                          @r:
   950  0b0c 60                 	rts
   951                          
   952                          ; ---------------------------------------------------------------- program lines
   953                          
   954                          ; line D0 -> A0 = the first line with that number or above (or the end of the program).
   955                          ; D1 = 1 if it's that line exactly. keeps D0
   956                          findline:
   957  0b0d 18a5386900408520...	+LEAD D_SIZE, a0
   958                          findfrom:
   959  0b1c 64046406           	+CLR32 d1
   960                          @l:
   961  0b20 a720               	lda [a0]
   962  0b22 f01b               	beq @r
   963  0b24 a00400             	ldy #LNUM+2
   964  0b27 b720               	lda [a0],y
   965  0b29 c502               	cmp d0+2
   966  0b2b d007               	bne +
   967  0b2d a00200             	ldy #LNUM
   968  0b30 b720               	lda [a0],y
   969  0b32 c500               	cmp d0
   970  0b34 b005               +	bcs @f				; LNUM >= D0
   971  0b36 20af07             	jsr cr_nextline
   972  0b39 80e5               	bra @l
   973                          @f:
   974  0b3b d002               	bne @r
   975  0b3d e604               	inc d1
   976                          @r:
   977  0b3f 60                 	rts
   978                          
   979                          ; replace, insert or delete line D7 with the D6 bytes at D_CRUNCH (D6 = 0: delete)
   980                          edit_line:
   981  0b40 a51c8500a51e8502   	+MOV32 d7, d0
   982  0b48 200d0b             	jsr findline
   983  0b4b a504               	lda d1
   984  0b4d f049               	beq @ins
   985                          	; delete the old line
   986  0b4f a720               	lda [a0]
   987  0b51 8500               	sta d0
   988  0b53 6402               	stz d0+2
   989  0b55 20460c             	jsr cr_pe2			; A1 = D_PRGEND + 2
   990  0b58 18                 	clc				; cr_u = the end of the line
   991  0b59 a520               	lda a0
   992  0b5b 6500               	adc d0
   993  0b5d 8590               	sta cr_u
   994  0b5f a522               	lda a0+2
   995  0b61 690000             	adc #0
   996  0b64 8592               	sta cr_u+2
   997  0b66 38                 	sec				; bytes to move
   998  0b67 a524               	lda a1
   999  0b69 e590               	sbc cr_u
  1000  0b6b 8504               	sta d1
  1001  0b6d a526               	lda a1+2
  1002  0b6f e592               	sbc cr_u+2
  1003  0b71 8506               	sta d1+2
  1004  0b73 a5908524a5928526   	+MOV32 cr_u, a1			; from
  1005  0b7b a5208528a522852a   	+MOV32 a0, a2
  1006  0b83 205b0c             	jsr movedown
  1007  0b86 a01000             	ldy #D_PRGEND
  1008  0b89 38                 	sec
  1009  0b8a b738               	lda [a6],y
  1010  0b8c e500               	sbc d0
  1011  0b8e 9738               	sta [a6],y
  1012  0b90 c8                 	iny
  1013  0b91 c8                 	iny
  1014  0b92 b738               	lda [a6],y
  1015  0b94 e502               	sbc d0+2
  1016  0b96 9738               	sta [a6],y
  1017                          @ins:
  1018  0b98 a518051a           	+TST32 d6
  1019  0b9c d001               	bne +
  1020  0b9e 60                 	rts
  1021                          +
  1022  0b9f a518               	lda d6
  1023  0ba1 18                 	clc
  1024  0ba2 690700             	adc #LH+1
  1025  0ba5 29feff             	and #$fffe			; new line size
  1026  0ba8 8514               	sta d5
  1027  0baa 6416               	stz d5+2
  1028  0bac 20460c             	jsr cr_pe2
  1029  0baf 18                 	clc
  1030  0bb0 a524               	lda a1
  1031  0bb2 6514               	adc d5
  1032  0bb4 8590               	sta cr_u
  1033  0bb6 a526               	lda a1+2
  1034  0bb8 690000             	adc #0
  1035  0bbb 8592               	sta cr_u+2
  1036  0bbd 18a5906900048590...	+ADDI32 1024, cr_u
  1037  0bcc a29000             	ldx #cr_u
  1038  0bcf 206d02             	jsr cr_cmpmt
  1039  0bd2 b06c               	bcs @om
  1040                          	; open a gap
  1041  0bd4 38                 	sec				; A1 = the end of the block to move
  1042  0bd5 a524               	lda a1
  1043  0bd7 e520               	sbc a0
  1044  0bd9 8504               	sta d1				; bytes
  1045  0bdb a526               	lda a1+2
  1046  0bdd e522               	sbc a0+2
  1047  0bdf 8506               	sta d1+2
  1048  0be1 20830c             	jsr moveup			; moves [A0, A1) up by D5
  1049  0be4 a01000             	ldy #D_PRGEND
  1050  0be7 18                 	clc
  1051  0be8 b738               	lda [a6],y
  1052  0bea 6514               	adc d5
  1053  0bec 9738               	sta [a6],y
  1054  0bee c8                 	iny
  1055  0bef c8                 	iny
  1056  0bf0 b738               	lda [a6],y
  1057  0bf2 690000             	adc #0
  1058  0bf5 9738               	sta [a6],y
  1059  0bf7 a514               	lda d5
  1060  0bf9 8720               	sta [a0]
  1061  0bfb a00200             	ldy #LNUM
  1062  0bfe a51c               	lda d7
  1063  0c00 9720               	sta [a0],y
  1064  0c02 c8                 	iny
  1065  0c03 c8                 	iny
  1066  0c04 a51e               	lda d7+2
  1067  0c06 9720               	sta [a0],y
  1068  0c08 18a5206906008520...	+ADDI32 LH, a0
  1069  0c17 18a5386900038524...	+LEAD D_CRUNCH, a1
  1070  0c26 a00000             	ldy #0
  1071  0c29 e220               	+A8
  1072  0c2b b724               -	lda [a1],y
  1073  0c2d 9720               	sta [a0],y
  1074  0c2f c8                 	iny
  1075  0c30 c418               	cpy d6
  1076  0c32 d0f7               	bne -
  1077  0c34 a518               	lda d6				; LH + an odd length: there's a padding byte
  1078  0c36 4a                 	lsr
  1079  0c37 9004               	bcc +
  1080  0c39 a900               	lda #0
  1081  0c3b 9720               	sta [a0],y
  1082  0c3d c220               +	+A16
  1083                          @r:
  1084  0c3f 60                 	rts
  1085                          @om:
  1086  0c40 a901004cc91c       	+ERROR E_OM
  1087                          
  1088                          ; A1 = D_PRGEND + 2
  1089                          cr_pe2:
  1090  0c46 a01000             	ldy #D_PRGEND
  1091  0c49 18                 	clc
  1092  0c4a b738               	lda [a6],y
  1093  0c4c 690200             	adc #2
  1094  0c4f 8524               	sta a1
  1095  0c51 c8                 	iny
  1096  0c52 c8                 	iny
  1097  0c53 b738               	lda [a6],y
  1098  0c55 690000             	adc #0
  1099  0c58 8526               	sta a1+2
  1100  0c5a 60                 	rts
  1101                          
  1102                          ; copy D1 bytes from A1 down to A2 (A2 < A1), word aligned. keeps D0/D5
  1103                          movedown:
  1104  0c5b 46066604           	+LSR32 d1
  1105  0c5f a5040506           	+TST32 d1
  1106  0c63 f01d               	beq @r
  1107  0c65 a00000             	ldy #0
  1108  0c68 b724               -	lda [a1],y
  1109  0c6a 9728               	sta [a2],y
  1110  0c6c c8                 	iny
  1111  0c6d c8                 	iny
  1112  0c6e d004               	bne +
  1113  0c70 e626               	inc a1+2			; on to the next 64K
  1114  0c72 e62a               	inc a2+2
  1115  0c74 a504d002c606c604   +	+DEC32 d1
  1116  0c7c a5040506           	+TST32 d1
  1117  0c80 d0e6               	bne -
  1118                          @r:
  1119  0c82 60                 	rts
  1120                          
  1121                          ; move the D1 bytes ending at A1 up by D5 bytes (word aligned). keeps A0/D5
  1122                          moveup:
  1123  0c83 18                 	clc
  1124  0c84 a524               	lda a1
  1125  0c86 6514               	adc d5
  1126  0c88 8528               	sta a2
  1127  0c8a a526               	lda a1+2
  1128  0c8c 6516               	adc d5+2
  1129  0c8e 852a               	sta a2+2
  1130  0c90 46066604           	+LSR32 d1
  1131  0c94 a5040506           	+TST32 d1
  1132  0c98 f020               	beq @r
  1133  0c9a a00000             	ldy #0
  1134  0c9d c00000             -	cpy #0
  1135  0ca0 d004               	bne +
  1136  0ca2 c626               	dec a1+2			; Y wraps: down to the 64K below
  1137  0ca4 c62a               	dec a2+2
  1138  0ca6 88                 +	dey
  1139  0ca7 88                 	dey
  1140  0ca8 b724               	lda [a1],y
  1141  0caa 9728               	sta [a2],y
  1142  0cac a504d002c606c604   	+DEC32 d1
  1143  0cb4 a5040506           	+TST32 d1
  1144  0cb8 d0e3               	bne -
  1145                          @r:
  1146  0cba 60                 	rts
  1147                          
  1148                          ; NEW: no program, nothing else either
  1149                          do_new:
  1150  0cbb 18a5386900408520...	+LEAD D_SIZE, a0
  1151  0cca a90000             	lda #0
  1152  0ccd 8720               	sta [a0]
  1153  0ccf a01000             	ldy #D_PRGEND
  1154  0cd2 204d02             	jsr cr_puta0
  1155  0cd5 a04000             	ldy #D_CONTPTR
  1156  0cd8 206302             	jsr cr_sty0
  1157                          	; fall into clear_all
  1158                          
  1159                          ; CLEAR: forget the variables, strings, the control stack and the READ position, and
  1160                          ; close the files
  1161                          clear_all:
  1162  0cdb 20838e             	jsr closeall
  1163  0cde a00c00             	ldy #D_MEMTOP
  1164  0ce1 205802             	jsr cr_geta0
  1165  0ce4 a01400             	ldy #D_VARBOT
  1166  0ce7 204d02             	jsr cr_puta0
  1167  0cea a02000             	ldy #D_TMPPTR
  1168  0ced 204d02             	jsr cr_puta0
  1169  0cf0 20460c             	jsr cr_pe2
  1170  0cf3 a5248520a5268522   	+MOV32 a1, a0
  1171  0cfb a01800             	ldy #D_STRBOT
  1172  0cfe 204d02             	jsr cr_puta0
  1173  0d01 a01c00             	ldy #D_STRTOP
  1174  0d04 204d02             	jsr cr_puta0
  1175  0d07 a02400             	ldy #D_GARBAGE
  1176  0d0a 206302             	jsr cr_sty0
  1177  0d0d a04400             	ldy #D_GCROOT
  1178  0d10 206302             	jsr cr_sty0
  1179  0d13 a02e07             	ldy #D_ONERRF			; and D_INERR
  1180  0d16 a90000             	lda #0
  1181  0d19 9738               	sta [a6],y
  1182  0d1b a05207e220a90097...	+CLRDB D_LBLOK
  1183  0d26 203b02             	jsr cr_cspinit
  1184  0d29 18a5386900408520...	+LEAD D_SIZE, a0
  1185                          	; fall into restore_at
  1186                          
  1187                          ; RESTORE to the line at A0
  1188                          restore_at:
  1189  0d38 a03400             	ldy #D_DATLIN
  1190  0d3b 204d02             	jsr cr_puta0
  1191  0d3e 18a5206906008520...	+ADDI32 LH, a0
  1192  0d4d a03800             	ldy #D_DATPTR
  1193  0d50 204d02             	jsr cr_puta0
  1194  0d53 a05a00e220a90097...	+CLRDB D_DATIN
  1195  0d5e 60                 	rts
  1196                          
  1197                          ; ---------------------------------------------------------------- console
  1198                          
  1199                          ; print D0.B. keeps all registers
  1200                          putc:
  1201  0d5f a0d007             	ldy #D_OUTPTR
  1202  0d62 b738               	lda [a6],y
  1203  0d64 c8                 	iny
  1204  0d65 c8                 	iny
  1205  0d66 1738               	ora [a6],y
  1206  0d68 d067               	bne @mem
  1207  0d6a a0f807b73829ff00   	+LDDB D_FOUT
  1208  0d72 d00f               	bne @file
  1209  0d74 e220               	+A8
  1210  0d76 a500               	lda d0
  1211  0d78 8f12fc1b           	sta IO_CON_CHAROUT
  1212  0d7c 8f13fc1b           	sta IO_CON_REGISTER
  1213  0d80 c220               	+A16
  1214  0d82 60                 	rts
  1215                          @file:
  1216  0d83 da                 	phx
  1217  0d84 d402d400           	+PUSH32 d0
  1218  0d88 d40ad408           	+PUSH32 d2
  1219  0d8c d40ed40c           	+PUSH32 d3
  1220  0d90 d422d420           	+PUSH32 a0
  1221  0d94 3a                 	dec
  1222  0d95 850c               	sta d3
  1223  0d97 640e               	stz d3+2
  1224  0d99 a500               	lda d0
  1225  0d9b e220               	+A8
  1226  0d9d 8fe00f00           	sta+3 FBYTE
  1227  0da1 c220               	+A16
  1228  0da3 a9e00f8520a90000...	+LDI32 FBYTE, a0
  1229  0dad a90100             	lda #1
  1230  0db0 8508               	sta d2
  1231  0db2 640a               	stz d2+2
  1232  0db4 20b18e             	jsr fwrite
  1233  0db7 688520688522       	+POP32 a0
  1234  0dbd 68850c68850e       	+POP32 d3
  1235  0dc3 68850868850a       	+POP32 d2
  1236  0dc9 688500688502       	+POP32 d0
  1237  0dcf fa                 	plx
  1238  0dd0 60                 	rts
  1239                          @mem:
  1240  0dd1 d422d420           	+PUSH32 a0
  1241  0dd5 a0d007             	ldy #D_OUTPTR
  1242  0dd8 205802             	jsr cr_geta0
  1243  0ddb e220               	+A8
  1244  0ddd a500               	lda d0
  1245  0ddf c90d               	cmp #13
  1246  0de1 d002               	bne +
  1247  0de3 a90a               	lda #10				; lines end with a line feed in memory
  1248  0de5 8720               +	sta [a0]
  1249  0de7 c220               	+A16
  1250  0de9 e620d002e622       	+INC32 a0
  1251  0def a0d007             	ldy #D_OUTPTR
  1252  0df2 204d02             	jsr cr_puta0
  1253  0df5 688520688522       	+POP32 a0
  1254  0dfb 60                 	rts
  1255                          
  1256                          crlf:
  1257  0dfc a90d00             	lda #13
  1258  0dff 8003               	bra cr_putca
  1259                          
  1260                          space:
  1261  0e01 a92000             	lda #' '
  1262                          	; fall into cr_putca
  1263                          
  1264                          ; print A.B. keeps all the pseudo registers (and X)
  1265                          cr_putca:
  1266  0e04 d400               	pei (d0)
  1267  0e06 8500               	sta d0
  1268  0e08 205f0d             	jsr putc
  1269  0e0b 68                 	pla
  1270  0e0c 8500               	sta d0
  1271  0e0e 60                 	rts
  1272                          
  1273                          ; start a new line unless the cursor is at the left edge
  1274                          col0:
  1275  0e0f af14fc1b           	lda IO_CON_CURSORH
  1276  0e13 29ff00             	and #$ff
  1277  0e16 d0e4               	bne crlf
  1278  0e18 60                 	rts
  1279                          
  1280                          ; print the zero terminated string after the call. keeps all registers
  1281                          pstr:
  1282  0e19 a301               	lda 1,s				; the JSR's last byte
  1283  0e1b aa                 	tax
  1284  0e1c e8                 -	inx
  1285  0e1d bd0000             	lda+2 0,x			; (DB = the code bank)
  1286  0e20 29ff00             	and #$ff
  1287  0e23 f005               	beq +
  1288  0e25 20040e             	jsr cr_putca
  1289  0e28 80f2               	bra -
  1290  0e2a 8a                 +	txa				; return after the zero
  1291  0e2b 8301               	sta 1,s
  1292  0e2d 60                 	rts
  1293                          
  1294                          ; is putc writing to a file (D_FOUT, and D_OUTPTR is 0)? carry set if so, A = the file
  1295                          ; index
  1296                          cr_tofile:
  1297  0e2e a0d007b738c8c817...	+TSTD32 D_OUTPTR
  1298  0e37 d00d               	bne @no
  1299  0e39 a0f807b73829ff00   	+LDDB D_FOUT
  1300  0e41 f003               	beq @no
  1301  0e43 3a                 	dec
  1302  0e44 38                 	sec
  1303  0e45 60                 	rts
  1304                          @no:
  1305  0e46 18                 	clc
  1306  0e47 60                 	rts
  1307                          
  1308                          ; print the zero terminated string at A0. keeps all registers
  1309                          puts:
  1310  0e48 202e0e             	jsr cr_tofile			; to a file: in one WRITE
  1311  0e4b 9033               	bcc @c
  1312  0e4d d402d400           	+PUSH32 d0
  1313  0e51 d406d404           	+PUSH32 d1
  1314  0e55 d422d420           	+PUSH32 a0
  1315  0e59 a00000             	ldy #0
  1316  0e5c b720               -	lda [a0],y
  1317  0e5e 29ff00             	and #$ff
  1318  0e61 f003               	beq +
  1319  0e63 c8                 	iny
  1320  0e64 80f6               	bra -
  1321  0e66 8404               +	sty d1
  1322  0e68 6406               	stz d1+2
  1323  0e6a 20930e             	jsr putn
  1324  0e6d 688520688522       	+POP32 a0
  1325  0e73 688504688506       	+POP32 d1
  1326  0e79 688500688502       	+POP32 d0
  1327  0e7f 60                 	rts
  1328                          @c:
  1329  0e80 a00000             	ldy #0
  1330  0e83 b720               -	lda [a0],y
  1331  0e85 29ff00             	and #$ff
  1332  0e88 f008               	beq +
  1333  0e8a 5a                 	phy
  1334  0e8b 20040e             	jsr cr_putca
  1335  0e8e 7a                 	ply
  1336  0e8f c8                 	iny
  1337  0e90 80f1               	bra -
  1338  0e92 60                 +	rts
  1339                          
  1340                          ; print D1 bytes at A0 (-> A0 after them, D1 = 0)
  1341                          putn:
  1342  0e93 a5040506           	+TST32 d1
  1343  0e97 f058               	beq @r
  1344  0e99 202e0e             	jsr cr_tofile			; to a file: in one WRITE
  1345  0e9c 9035               	bcc @l
  1346  0e9e d40ad408           	+PUSH32 d2
  1347  0ea2 d40ed40c           	+PUSH32 d3
  1348  0ea6 850c               	sta d3
  1349  0ea8 640e               	stz d3+2
  1350  0eaa a5048508a506850a   	+MOV32 d1, d2
  1351  0eb2 20b18e             	jsr fwrite
  1352  0eb5 18a52065048520a5...	+ADD32 d1, a0
  1353  0ec2 6404               	stz d1
  1354  0ec4 6406               	stz d1+2
  1355  0ec6 68850c68850e       	+POP32 d3
  1356  0ecc 68850868850a       	+POP32 d2
  1357  0ed2 60                 	rts
  1358                          @l:
  1359  0ed3 a72029ff00         -	+GETC a0
  1360  0ed8 8500               	sta d0
  1361  0eda 205f0d             	jsr putc
  1362  0edd e620d002e622       	+INC32 a0
  1363  0ee3 a504d002c606c604   	+DEC32 d1
  1364  0eeb a5040506           	+TST32 d1
  1365  0eef d0e2               	bne -
  1366                          @r:
  1367  0ef1 60                 	rts
  1368                          
  1369                          ; print D0:D1 as a signed decimal number
  1370                          pint:
  1371  0ef2 207977             	jsr itoa
  1372  0ef5 4c480e             	jmp puts
  1373                          
  1374                          ; wait for a key -> D0 (Z set if it's 0)
  1375                          getkey:
  1376  0ef8 af00fc1b           	lda IO_KEYQ_SIZE
  1377  0efc 29ff00             	and #$ff
  1378  0eff f0f7               	beq getkey
  1379  0f01 e220               	+A8
  1380  0f03 af01fc1b           	lda IO_KEYQ_WAITING
  1381  0f07 8f02fc1b           	sta IO_KEYQ_DEQUEUE
  1382  0f0b c220               	+A16
  1383  0f0d 29ff00             	and #$ff
  1384  0f10 8500               	sta d0
  1385  0f12 6402               	stz d0+2
  1386  0f14 60                 	rts
  1387                          
  1388                          ; read a line into D_INBUF -> A0. N set (D0 = -1) if Ctrl-Z was pressed
  1389                          inputline:
  1390  0f15 18a5386900028520...	+LEAD D_INBUF, a0
  1391  0f24 64046406           	+CLR32 d1
  1392                          @l:
  1393  0f28 20f80e             	jsr getkey
  1394  0f2b c90d00             	cmp #13
  1395  0f2e f042               	beq @cr
  1396  0f30 c90800             	cmp #8
  1397  0f33 f026               	beq @bs
  1398  0f35 c91a00             	cmp #BRKKEY
  1399  0f38 f05a               	beq @brk
  1400  0f3a c92000             	cmp #' '
  1401  0f3d 90e9               	bcc @l
  1402  0f3f a504               	lda d1
  1403  0f41 c9fa00             	cmp #250
  1404  0f44 b0e2               	bcs @l
  1405  0f46 e220               	+A8
  1406  0f48 a500               	lda d0
  1407  0f4a 8720               	sta [a0]
  1408  0f4c c220               	+A16
  1409  0f4e e620d002e622       	+INC32 a0
  1410  0f54 e604               	inc d1
  1411  0f56 205f0d             	jsr putc
  1412  0f59 80cd               	bra @l
  1413                          @bs:
  1414  0f5b a504               	lda d1
  1415  0f5d f0c9               	beq @l
  1416  0f5f c604               	dec d1
  1417  0f61 a520d002c622c620   	+DEC32 a0
  1418  0f69 20190e             	jsr pstr
  1419  0f6c 08200800           	!by 8,' ',8,0
  1420  0f70 80b6               	bra @l
  1421                          @cr:
  1422  0f72 e220               	+A8
  1423  0f74 a900               	lda #0
  1424  0f76 8720               	sta [a0]
  1425  0f78 c220               	+A16
  1426  0f7a 20fc0d             	jsr crlf
  1427  0f7d 18a5386900028520...	+LEAD D_INBUF, a0
  1428  0f8c 64006402           	+CLR32 d0
  1429  0f90 a90000             	lda #0				; Z set, N clear
  1430  0f93 60                 	rts
  1431                          @brk:
  1432  0f94 20190e             	jsr pstr
  1433  0f97 5e5a0d00           	!tx "^Z",13,0
  1434  0f9b a9ffff             	lda #$ffff
  1435  0f9e 8500               	sta d0
  1436  0fa0 8502               	sta d0+2			; N set
  1437  0fa2 60                 	rts
  1438                          
  1439                          ; ---------------------------------------------------------------- text scanning
  1440                          
  1441                          ; skip spaces at A5 (A = the next character)
  1442                          skipsp:
  1443  0fa3 a73429ff00         	+GETC a5
  1444  0fa8 c92000             	cmp #' '
  1445  0fab d008               	bne +
  1446  0fad e634d002e636       	+INC32 a5
  1447  0fb3 80ee               	bra skipsp
  1448  0fb5 60                 +	rts
  1449                          
  1450                          ; skip spaces at A5, then D0 = the next character (not taken). Z set at the end of the line
  1451                          peek:
  1452  0fb6 20a30f             	jsr skipsp
  1453  0fb9 c9ac00             	cmp #TK_APOS			; a ' comment counts as the end of the line (D0 = 0),
  1454  0fbc d003               	bne cr_setd0			; so it can follow any statement
  1455  0fbe a90000             	lda #0
  1456                          cr_setd0:
  1457  0fc1 8500               	sta d0
  1458  0fc3 6402               	stz d0+2
  1459  0fc5 aa                 	tax				; Z set if it's 0
  1460  0fc6 60                 	rts
  1461                          
  1462                          ; the next character must be D0, take it
  1463                          expect:
  1464  0fc7 a500               	lda d0
  1465  0fc9 48                 	pha
  1466  0fca 20b60f             	jsr peek
  1467  0fcd 68                 	pla
  1468  0fce 4500               	eor d0
  1469  0fd0 29ff00             	and #$ff
  1470  0fd3 d007               	bne +
  1471  0fd5 e634d002e636       	+INC32 a5
  1472  0fdb 60                 	rts
  1473  0fdc a900004cc91c       +	+ERROR E_SN
  1474                          
  1475                          ; is D0.B a letter? carry clear if so
  1476                          isalpha:
  1477  0fe2 a500               	lda d0
  1478  0fe4 29ff00             	and #$ff
  1479                          ; the same for A (keeps A, X, Y)
  1480                          cr_isal:
  1481  0fe7 c94100             	cmp #'A'
  1482  0fea 900e               	bcc cr_no
  1483  0fec c95b00             	cmp #'Z'+1
  1484  0fef 9008               	bcc +
  1485  0ff1 c96100             	cmp #'a'
  1486  0ff4 9004               	bcc cr_no
  1487  0ff6 c97b00             	cmp #'z'+1			; carry clear if below
  1488  0ff9 60                 +	rts
  1489                          cr_no:
  1490  0ffa 38                 	sec
  1491  0ffb 60                 	rts
  1492                          
  1493                          ; is D0.B a digit? carry clear if so
  1494                          isdigit:
  1495  0ffc a500               	lda d0
  1496  0ffe 29ff00             	and #$ff
  1497                          ; the same for A (keeps A, X, Y)
  1498                          cr_isdg:
  1499  1001 c93000             	cmp #'0'
  1500  1004 90f4               	bcc cr_no
  1501  1006 c93a00             	cmp #'9'+1			; carry clear if below
  1502  1009 60                 	rts
  1503                          
  1504                          ; is D0.B the start of a jump target (a digit or the * of a label)? carry clear if so
  1505                          isjump:
  1506  100a a500               	lda d0
  1507  100c 29ff00             	and #$ff
  1508  100f c92a00             	cmp #'*'
  1509  1012 d0ed               	bne cr_isdg
  1510  1014 18                 	clc
  1511  1015 60                 	rts
  1512                          
  1513                          ; can D0.B be in a label (letters, digits, _)? carry clear if so
  1514                          islabel:
  1515  1016 a500               	lda d0
  1516  1018 29ff00             	and #$ff
  1517                          ; the same for A (keeps A, X, Y)
  1518                          cr_islab:
  1519  101b c95f00             	cmp #'_'
  1520  101e f005               	beq +
  1521  1020 20e70f             	jsr cr_isal
  1522  1023 b0dc               	bcs cr_isdg
  1523  1025 18                 +	clc
  1524  1026 60                 	rts
  1525                          
  1526                          ; A0 at a statement: move it to the ':' or the zero that ends it (keeps D1-D7/A1-A4)
  1527                          skipstmt:
  1528                          @l:
  1529  1027 a72029ff00         	+GETC a0
  1530  102c f036               	beq @e
  1531  102e c93a00             	cmp #':'
  1532  1031 f031               	beq @e
  1533  1033 c92200             	cmp #34
  1534  1036 d01a               	bne @t
  1535  1038 e620d002e622       	+INC32 a0
  1536                          @q:
  1537  103e a72029ff00         	+GETC a0
  1538  1043 f01f               	beq @e
  1539  1045 e620d002e622       	+INC32 a0
  1540  104b c92200             	cmp #34
  1541  104e d0ee               	bne @q
  1542  1050 80d5               	bra @l
  1543                          @t:
  1544  1052 c98e00             	cmp #TK_REM
  1545  1055 f012               	beq skipeol
  1546  1057 c9ac00             	cmp #TK_APOS
  1547  105a f00d               	beq skipeol
  1548  105c e620d002e622       	+INC32 a0
  1549  1062 80c3               	bra @l
  1550                          @e:
  1551  1064 8500               	sta d0
  1552  1066 6402               	stz d0+2
  1553  1068 60                 	rts
  1554                          
  1555                          ; A0 to the zero at the end of the line
  1556                          skipeol:
  1557  1069 a72029ff00         	+GETC a0
  1558  106e f008               	beq +
  1559  1070 e620d002e622       	+INC32 a0
  1560  1076 80f1               	bra skipeol
  1561  1078 60                 +	rts
  1562                          
  1563                          ; A0 at the ':' or zero after a statement in line A1: go to the start of the next statement
  1564                          ; (into the next line if need be). N set (D0 = -1) at the end of the program
  1565                          nextstmt:
  1566  1079 a72029ff00         	+GETC a0
  1567  107e f008               	beq @nl
  1568  1080 e620d002e622       	+INC32 a0
  1569  1086 801e               	bra @ok
  1570                          @nl:
  1571  1088 a724               	lda [a1]
  1572  108a 18                 	clc
  1573  108b 6524               	adc a1
  1574  108d 8524               	sta a1
  1575  108f 9002               	bcc +
  1576  1091 e626               	inc a1+2
  1577  1093 a724               +	lda [a1]
  1578  1095 f017               	beq @end
  1579  1097 18                 	clc
  1580  1098 a524               	lda a1
  1581  109a 690600             	adc #LH
  1582  109d 8520               	sta a0
  1583  109f a526               	lda a1+2
  1584  10a1 690000             	adc #0
  1585  10a4 8522               	sta a0+2
  1586                          @ok:
  1587  10a6 64006402           	+CLR32 d0
  1588  10aa a90000             	lda #0
  1589  10ad 60                 	rts
  1590                          @end:
  1591  10ae a9ffff             	lda #$ffff
  1592  10b1 8500               	sta d0
  1593  10b3 8502               	sta d0+2
  1594  10b5 60                 	rts
  1595                          
  1596                          ; skip spaces at A0, D0 = the next byte (Z set if it's 0)
  1597                          peeka0:
  1598  10b6 a72029ff00         	+GETC a0
  1599  10bb c92000             	cmp #' '
  1600  10be d008               	bne +
  1601  10c0 e620d002e622       	+INC32 a0
  1602  10c6 80ee               	bra peeka0
  1603  10c8 4cc10f             +	jmp cr_setd0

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
     9  10cb a734               	lda [a5]
    10  10cd e634d002e636       	+INC32 a5
    11  10d3 29ff00             	and #$00ff
    12  10d6 8500               	sta d0
    13  10d8 60                 	rts
    14                          tk_peek5:				; A = d0 = the byte at A5 (not taken), Z set if 0
    15  10d9 a734               	lda [a5]
    16  10db 29ff00             	and #$00ff
    17  10de 8500               	sta d0
    18  10e0 60                 	rts
    19                          tk_put:					; the byte at A1 = A, A1 + 1. keeps A
    20  10e1 e220               	+A8
    21  10e3 8724               	sta [a1]
    22  10e5 c220               	+A16
    23  10e7 e624d002e626       	+INC32 a1
    24  10ed 60                 	rts
    25                          tk_g1:					; A = the byte at A1 (taken), Z set if 0
    26  10ee a724               	lda [a1]
    27  10f0 e624d002e626       	+INC32 a1
    28  10f6 29ff00             	and #$00ff
    29  10f9 60                 	rts
    30                          tk_chk:					; Line too long unless A1 - A3 < MAXLINE
    31  10fa a524               	lda a1
    32  10fc 38                 	sec
    33  10fd e52c               	sbc a3
    34  10ff c9f401             	cmp #MAXLINE
    35  1102 b001               	bcs +
    36  1104 60                 	rts
    37  1105 a914004cc91c       +	+ERROR E_LL
    38                          tk_wput:				; D_WORD(A6) + D2 = A (a byte), D2 + 1
    39  110b 48                 	pha
    40  110c a508               	lda d2
    41  110e 18                 	clc
    42  110f 698001             	adc #D_WORD
    43  1112 a8                 	tay
    44  1113 68                 	pla
    45  1114 e220               	+A8
    46  1116 9738               	sta [a6],y
    47  1118 c220               	+A16
    48  111a e608               	inc d2
    49  111c 60                 	rts
    50                          
    51                          ; crunch the text at A5 into tokens at A1. Keywords are whole words, so they have to be
    52                          ; separated from names (FOR I=1 TO 10, not FORI=1TO10). Letters outside strings, REM and
    53                          ; DATA are made upper case. Returns A1 after the final zero
    54                          crunch:
    55  111d a524852ca526852e   	+MOV32 a1,a3			; start, for the length check
    56                          @l:
    57  1125 20fa10             	jsr tk_chk
    58  1128 20cb10             	jsr tk_get5
    59  112b d003               	bne +
    60  112d 82d901             	brl @end
    61  1130 c92200             +	cmp #'"'
    62  1133 f02f               	beq @str
    63  1135 c93f00             	cmp #'?'
    64  1138 f019               	beq @print
    65  113a c92700             	cmp #$27
    66  113d f01c               	beq @apos
    67  113f c92a00             	cmp #'*'
    68  1142 f035               	beq @star
    69  1144 20e20f             	jsr isalpha
    70  1147 b003               	bcs +
    71  1149 829100             	brl @word
    72  114c a500               +	lda d0
    73  114e 20e110             	jsr tk_put
    74  1151 80d2               	bra @l
    75                          @print:
    76  1153 a99200             	lda #TK_PRINT
    77  1156 20e110             	jsr tk_put
    78  1159 80ca               	bra @l
    79                          @apos:
    80  115b a9ac00             	lda #TK_APOS
    81  115e 20e110             	jsr tk_put
    82  1161 826101             	brl @raw
    83                          @str:
    84  1164 20e110             	jsr tk_put
    85                          @sl:
    86  1167 20cb10             	jsr tk_get5
    87  116a d003               	bne +
    88  116c 829a01             	brl @end
    89  116f 20e110             +	jsr tk_put
    90  1172 c92200             	cmp #'"'
    91  1175 d0f0               	bne @sl
    92  1177 80ac               	bra @l
    93                          @star:
    94                          	; *name is a label at the start of a statement or after GOTO, GOSUB, THEN, ELSE,
    95                          	; RESTORE, RUN, RESUME or a comma (ON ... GOTO); anywhere else * multiplies
    96  1179 20e110             	jsr tk_put
    97  117c 20d910             	jsr tk_peek5
    98  117f 20e20f             	jsr isalpha
    99  1182 b0a1               	bcs @l
   100  1184 a524               	lda a1
   101  1186 18                 	clc				; Y = the offset of the * from the start, minus 1
   102  1187 e52c               	sbc a3
   103  1189 a8                 	tay
   104                          @sb:
   105  118a c00000             	cpy #0
   106  118d f020               	beq @lab			; the start of the line
   107  118f 88                 	dey
   108  1190 b72c               	lda [a3],y
   109  1192 29ff00             	and #$00ff
   110  1195 c92000             	cmp #' '
   111  1198 f0f0               	beq @sb
   112  119a 8540               	sta t0
   113  119c a20800             	ldx #@aftere-@after-1
   114  119f bdd411             -	lda @after,x
   115  11a2 29ff00             	and #$00ff
   116  11a5 c540               	cmp t0
   117  11a7 f006               	beq @lab
   118  11a9 ca                 	dex
   119  11aa 10f3               	bpl -
   120  11ac 8276ff             	brl @l
   121                          @lab:
   122  11af 20d910             	jsr tk_peek5
   123  11b2 201610             	jsr islabel
   124  11b5 9003               	bcc +
   125  11b7 826bff             	brl @l
   126  11ba e634d002e636       +	+INC32 a5
   127  11c0 a500               	lda d0
   128  11c2 c96100             	cmp #'a'
   129  11c5 9008               	bcc @lu
   130  11c7 c97b00             	cmp #'z'+1
   131  11ca b003               	bcs @lu
   132  11cc 29df00             	and #$00df
   133                          @lu:
   134  11cf 20e110             	jsr tk_put
   135  11d2 80db               	bra @lab
   136                          @after:
   137  11d4 3a2c888cc1a28b89...	!byte ':',',',TK_GOTO,TK_GOSUB,TK_THEN,TK_ELSE,TK_RESTORE,TK_RUN,TK_RESUME
   138                          @aftere:
   139                          @word:
   140                          	; a name or a keyword: letters and digits, then maybe $ % &
   141  11dd 6408               	stz d2				; length
   142  11df a534d002c636c634   	+DEC32 a5
   143                          @wl:
   144  11e7 20d910             	jsr tk_peek5
   145  11ea 20e20f             	jsr isalpha
   146  11ed 9005               	bcc @wc
   147  11ef 20fc0f             	jsr isdigit
   148  11f2 b01c               	bcs @wsfx
   149                          @wc:
   150  11f4 a500               	lda d0
   151  11f6 c96100             	cmp #'a'
   152  11f9 9003               	bcc @wu
   153  11fb e92000             	sbc #$20
   154                          @wu:
   155  11fe e634d002e636       	+INC32 a5
   156  1204 a608               	ldx d2
   157  1206 e02800             	cpx #40
   158  1209 b0dc               	bcs @wl				; much too long to be anything; the name check catches it
   159  120b 200b11             	jsr tk_wput
   160  120e 80d7               	bra @wl
   161                          @wsfx:
   162  1210 a500               	lda d0
   163  1212 c92400             	cmp #'$'
   164  1215 f01c               	beq @ws
   165  1217 c92500             	cmp #'%'
   166  121a f017               	beq @ws
   167  121c c92600             	cmp #'&'
   168  121f d01d               	bne @we
   169  1221 a00100             	ldy #1
   170  1224 b734               	lda [a5],y
   171  1226 29ff00             	and #$00ff
   172  1229 c94800             	cmp #'H'			; A&H.. would be odd; &H after a name is not a suffix
   173  122c f010               	beq @we
   174  122e c96800             	cmp #'h'
   175  1231 f00b               	beq @we
   176                          @ws:
   177  1233 e634d002e636       	+INC32 a5
   178  1239 a500               	lda d0
   179  123b 200b11             	jsr tk_wput
   180                          @we:
   181  123e a90000             	lda #0
   182  1241 200b11             	jsr tk_wput
   183  1244 201913             	jsr findkw
   184  1247 a500               	lda d0
   185  1249 d03f               	bne @kw
   186                          	; FNname / PROCname: the FN or PROC keyword, then the name
   187  124b a08001             	ldy #D_WORD
   188  124e b738               	lda [a6],y
   189  1250 c9464e             	cmp #'F'+'N'*256
   190  1253 d013               	bne @pr
   191  1255 a08201             	ldy #D_WORD+2
   192  1258 200f13             	jsr tk_isal
   193  125b b050               	bcs @name
   194  125d a9cc00             	lda #TK_FN
   195  1260 20e110             	jsr tk_put
   196  1263 a98201             	lda #D_WORD+2
   197  1266 8048               	bra @nl0
   198                          @pr:
   199  1268 c95052             	cmp #'P'+'R'*256
   200  126b d040               	bne @name
   201  126d a08201             	ldy #D_WORD+2
   202  1270 b738               	lda [a6],y
   203  1272 c94f43             	cmp #'O'+'C'*256
   204  1275 d036               	bne @name
   205  1277 a08401             	ldy #D_WORD+4
   206  127a 200f13             	jsr tk_isal
   207  127d b02e               	bcs @name
   208  127f a9c000             	lda #TK_PROC
   209  1282 20e110             	jsr tk_put
   210  1285 a98401             	lda #D_WORD+4
   211  1288 8026               	bra @nl0
   212                          @kw:
   213  128a c900ff             	cmp #TK_EXT*256
   214  128d 900e               	bcc @k1
   215  128f 48                 	pha
   216  1290 a9ff00             	lda #TK_EXT			; a two byte token
   217  1293 20e110             	jsr tk_put
   218  1296 68                 	pla
   219  1297 20e110             	jsr tk_put
   220  129a 8288fe             	brl @l
   221                          @k1:
   222  129d 20e110             	jsr tk_put
   223  12a0 c98e00             	cmp #TK_REM
   224  12a3 f020               	beq @raw
   225  12a5 c98300             	cmp #TK_DATA
   226  12a8 f028               	beq @data
   227  12aa 8278fe             	brl @l
   228                          @name:
   229  12ad a98001             	lda #D_WORD
   230                          @nl0:
   231  12b0 8508               	sta d2
   232                          @nl:
   233  12b2 a408               	ldy d2
   234  12b4 b738               	lda [a6],y
   235  12b6 29ff00             	and #$00ff
   236  12b9 d003               	bne +
   237  12bb 8267fe             	brl @l
   238  12be 20e110             +	jsr tk_put
   239  12c1 e608               	inc d2
   240  12c3 80ed               	bra @nl
   241                          @raw:
   242                          	; the rest of the line as it is
   243  12c5 20fa10             	jsr tk_chk
   244  12c8 20cb10             	jsr tk_get5
   245  12cb f03c               	beq @end
   246  12cd 20e110             	jsr tk_put
   247  12d0 80f3               	bra @raw
   248                          @data:
   249                          	; as it is, up to a ':' outside quotes
   250  12d2 6404               	stz d1				; in quotes
   251                          @dl:
   252  12d4 20fa10             	jsr tk_chk
   253  12d7 20d910             	jsr tk_peek5
   254  12da f027               	beq @end0
   255  12dc c92200             	cmp #'"'
   256  12df d007               	bne @dq
   257  12e1 a504               	lda d1
   258  12e3 49ff00             	eor #$00ff
   259  12e6 8504               	sta d1
   260                          @dq:
   261  12e8 a504               	lda d1
   262  12ea d00a               	bne @dc
   263  12ec a500               	lda d0
   264  12ee c93a00             	cmp #':'
   265  12f1 d003               	bne @dc
   266  12f3 822ffe             	brl @l
   267                          @dc:
   268  12f6 e634d002e636       	+INC32 a5
   269  12fc a500               	lda d0
   270  12fe 20e110             	jsr tk_put
   271  1301 80d1               	bra @dl
   272                          @end0:
   273  1303 e634d002e636       	+INC32 a5
   274                          @end:
   275  1309 a90000             	lda #0
   276  130c 4ce110             	jmp tk_put
   277                          
   278                          ; is the byte at D_WORD+Y(A6) a letter? carry clear if so (d0 = it)
   279                          tk_isal:
   280  130f b738               	lda [a6],y
   281  1311 29ff00             	and #$00ff
   282  1314 8500               	sta d0
   283  1316 4ce20f             	jmp isalpha
   284                          
   285                          ; look up the word at D_WORD. D0 = its token, or 0. keeps the pseudo registers but d0
   286                          findkw:
   287  1319 a29414             	ldx #kwtab
   288  131c a98000             	lda #$80
   289  131f 202e13             	jsr tk_find
   290  1322 d009               	bne @r
   291  1324 a2a513             	ldx #kwtab2
   292  1327 a901ff             	lda #TK_EXT*256+1		; two byte tokens
   293  132a 202e13             	jsr tk_find
   294                          @r:
   295  132d 60                 	rts
   296                          
   297                          ; look in table X (numbered from A): D0 = the token, Z clear if found
   298                          tk_find:
   299  132e 8540               	sta t0
   300                          @l:
   301  1330 bd0000             	lda+2 0,x
   302  1333 29ff00             	and #$00ff
   303  1336 f02a               	beq @no				; end of the table
   304  1338 a08001             	ldy #D_WORD
   305  133b e220               	+A8
   306                          @c:
   307  133d bd0000             	lda+2 0,x
   308  1340 d738               	cmp [a6],y
   309  1342 d00f               	bne @skip
   310  1344 e8                 	inx
   311  1345 c8                 	iny
   312  1346 c900               	cmp #0
   313  1348 d0f3               	bne @c
   314  134a c220               	+A16
   315  134c a540               	lda t0
   316  134e 8500               	sta d0
   317  1350 6402               	stz d0+2
   318  1352 60                 	rts
   319                          @skip:
   320  1353 c220               	+A16
   321                          @s:
   322  1355 bd0000             	lda+2 0,x
   323  1358 e8                 	inx
   324  1359 29ff00             	and #$00ff
   325  135c d0f7               	bne @s
   326  135e e640               	inc t0
   327  1360 80ce               	bra @l
   328                          @no:
   329  1362 6400               	stz d0
   330  1364 6402               	stz d0+2
   331  1366 a90000             	lda #0
   332  1369 60                 	rts
   333                          
   334                          ; X = the address of string A (0 = the first) of the zero separated table X. uses A, Y
   335                          tk_nth:
   336  136a a8                 	tay
   337  136b f00c               	beq @r
   338                          @s:
   339  136d bd0000             	lda+2 0,x
   340  1370 e8                 	inx
   341  1371 29ff00             	and #$00ff
   342  1374 d0f7               	bne @s
   343  1376 88                 	dey
   344  1377 d0f4               	bne @s
   345                          @r:
   346  1379 60                 	rts
   347                          
   348                          ; print keyword D0 (a token). keeps the pseudo registers
   349                          putkw:
   350  137a a500               	lda d0
   351  137c 297f00             	and #$007f
   352  137f a29414             	ldx #kwtab
   353  1382 8009               	bra tk_putn
   354                          
   355                          ; print two byte keyword D0 (the TX_ number). keeps the pseudo registers
   356                          putkwx:
   357  1384 a500               	lda d0
   358  1386 291f00             	and #$001f
   359  1389 3a                 	dec
   360  138a a2a513             	ldx #kwtab2
   361                          ; print string A of table X (code bank). keeps the pseudo registers
   362                          tk_putn:
   363  138d 206a13             	jsr tk_nth
   364  1390 d422d420           	+PUSH32 a0
   365  1394 8620               	stx a0
   366  1396 a91d00             	lda #CB>>16
   367  1399 8522               	sta a0+2
   368  139b 20480e             	jsr puts
   369  139e 688520688522       	+POP32 a0
   370  13a4 60                 	rts
   371                          
   372                          ; the keywords with two byte tokens ($ff, then 1, 2, ...)
   373                          kwtab2:
   374  13a5 54494d4547455400...	!tx "TIMEGET",0,"TIME$",0,"TIMEYEAR",0,"TIMEMONTH",0,"TIMEDOM",0,"TIMEDOW",0
   375  13d6 54494d45484f5552...	!tx "TIMEHOUR",0,"TIMEMINUTE",0,"TIMESECOND",0,"TIMEMS",0,"TIMEEPOCH",0
   376  1406 48454c5000504143...	!tx "HELP",0,"PACK",0,"UNPACK",0,"GRADRECTANGLE",0,"GRADCIRCLE",0,"DITHER",0,"DRAWTEXT",0,"TEXTWIDTH",0,"MLIST",0,"INGEST",0
   377  1457 4f50454e00434c4f...	!tx "OPEN",0,"CLOSE",0,"WRITE",0,"KILL",0,"NAME",0,"PREFIX",0,"CATALOG",0,"FILER",0
   378  1487 4d4b44495200524d...	!tx "MKDIR",0,"RMDIR",0
   379  1493 00                 	!byte 0
   380                          
   381                          ; the keywords in token order (from $80). A word is a keyword only if it matches exactly
   382                          kwtab:
   383  1494 454e4400464f5200...	!tx "END",0,"FOR",0,"NEXT",0,"DATA",0,"INPUT",0,"DIM",0,"READ",0,"LET",0
   384  14b9 474f544f0052554e...	!tx "GOTO",0,"RUN",0,"IF",0,"RESTORE",0,"GOSUB",0,"RETURN",0,"REM",0,"STOP",0
   385  14e3 4f4e00504f4b4500...	!tx "ON",0,"POKE",0,"PRINT",0,"CONT",0,"LIST",0,"CLEAR",0,"NEW",0,"CLS",0
   386  1509 4c4f434154450043...	!tx "LOCATE",0,"COLOR",0,"WHILE",0,"WEND",0,"REPEAT",0,"UNTIL",0,"SWITCH",0,"CASE",0
   387  153a 44454641554c5400...	!tx "DEFAULT",0,"ENDSWITCH",0,"ELSE",0,"ENDIF",0,"CALL",0,"MONITOR",0,"BYE",0,"DELETE",0
   388  156f 52414e444f4d495a...	!tx "RANDOMIZE",0,"TRON",0,"TROFF",0,"LINE",0,"'",0,"LOMEM",0,"HIMEM",0
   389  1597 4752005445585400...	!tx "GR",0,"TEXT",0,"GRCLS",0,"PLOT",0,"GRCOLOR",0,"RECTANGLE",0,"CIRCLE",0
   390  15c3 46494c4c52454354...	!tx "FILLRECTANGLE",0,"FILLCIRCLE",0
   391  15dc 4445460053574150...	!tx "DEF",0,"SWAP",0,"RENUM",0,"RESUME",0,"ERROR",0,"ELSEIF",0,"LABELS",0,"ARRAYS",0,"PROC",0
   392                          	; $c1
   393  1612 5448454e00544f00...	!tx "THEN",0,"TO",0,"STEP",0,"AND",0,"OR",0,"XOR",0,"NOT",0,"MOD",0,"TAB",0,"SPC",0
   394  163a 5553494e4700464e...	!tx "USING",0,"FN",0
   395                          	; $cd: functions
   396  1643 53474e00494e5400...	!tx "SGN",0,"INT",0,"FIX",0,"ABS",0,"SQR",0,"RND",0,"LOG",0,"LN",0
   397  1662 4c4f473130004558...	!tx "LOG10",0,"EXP",0,"SIN",0,"COS",0,"TAN",0,"ATN",0,"ASN",0,"ACS",0
   398  1684 504900524f4f5400...	!tx "PI",0,"ROOT",0,"PEEK",0,"FRE",0,"LEN",0,"ASC",0,"VAL",0,"CHR$",0
   399  16a6 53545224004c4546...	!tx "STR$",0,"LEFT$",0,"RIGHT$",0,"MID$",0,"HEX$",0,"DEC",0,"INSTR",0
   400  16cc 535452494e472400...	!tx "STRING$",0,"SPACE$",0,"UCASE$",0,"LCASE$",0,"INKEY$",0,"POS",0,"CINT",0
   401  16f9 4552520045524c00...	!tx "ERR",0,"ERL",0,"RNDBYTE",0,"IRND",0,"EOF",0,"LOF",0,"SAVE",0,"LOAD",0,"SAVETEXT",0,"LOADTEXT",0,"EDIT",0
   402  1737 00                 	!byte 0
   403                          
   404                          ; ---------------------------------------------------------------- LIST, DELETE
   405                          
   406                          ; parse a line range at A5: [n][-[m]] -> D6 = from, D7 = to. D5 = 1 if anything was given
   407                          range:
   408  1738 6418641a           	+CLR32 d6
   409  173c a9feff851ca9ffff...	+LDI32 DIRECT-1,d7
   410  1746 64146416           	+CLR32 d5
   411  174a 20b60f             	jsr peek
   412  174d 20fc0f             	jsr isdigit
   413  1750 b01b               	bcs @dash
   414  1752 208405             	jsr linenum
   415  1755 a5008518a502851a   	+MOV32 d0,d6
   416  175d a500851ca502851e   	+MOV32 d0,d7
   417  1765 a90100             	lda #1
   418  1768 8514               	sta d5
   419  176a 20b60f             	jsr peek
   420                          @dash:
   421  176d a500               	lda d0
   422  176f 29ff00             	and #$00ff
   423  1772 c92d00             	cmp #'-'
   424  1775 d028               	bne @r
   425  1777 e634d002e636       	+INC32 a5
   426  177d a90100             	lda #1
   427  1780 8514               	sta d5
   428  1782 a9feff851ca9ffff...	+LDI32 DIRECT-1,d7
   429  178c 20b60f             	jsr peek
   430  178f 20fc0f             	jsr isdigit
   431  1792 b00b               	bcs @r
   432  1794 208405             	jsr linenum
   433  1797 a500851ca502851e   	+MOV32 d0,d7
   434                          @r:
   435  179f 60                 	rts
   436                          
   437                          ; d0:d1 = 0:the number of line A0. Z set if it's DIRECT (a direct command)
   438                          tk_lnum:
   439  17a0 6400               	stz d0
   440  17a2 6402               	stz d0+2
   441  17a4 a00200             	ldy #LNUM
   442  17a7 b720               	lda [a0],y
   443  17a9 8504               	sta d1
   444  17ab c8                 	iny
   445  17ac c8                 	iny
   446  17ad b720               	lda [a0],y
   447  17af 8506               	sta d1+2
   448  17b1 2504               	and d1
   449  17b3 c9ffff             	cmp #$ffff
   450  17b6 60                 	rts
   451                          
   452                          ; A0 = the next line (A0 + its length). A = the next line's length, Z set if it's the end
   453                          tk_nxl:
   454  17b7 18                 	clc
   455  17b8 a720               	lda [a0]
   456  17ba 6520               	adc a0
   457  17bc 8520               	sta a0
   458  17be a522               	lda a0+2
   459  17c0 690000             	adc #0
   460  17c3 8522               	sta a0+2
   461  17c5 a720               	lda [a0]
   462  17c7 60                 	rts
   463                          
   464                          st_list:
   465  17c8 203817             	jsr range
   466  17cb a5188500a51a8502   	+MOV32 d6,d0
   467  17d3 200d0b             	jsr findline
   468  17d6 2092a2             	jsr pgstart
   469                          @l:
   470  17d9 a720               	lda [a0]
   471  17db f054               	beq @done
   472  17dd 20a017             	jsr tk_lnum
   473  17e0 a51ec506d004a51c...	+CMP32 d1,d7			; past the end of the range?
   474  17ea 9045               	bcc @done
   475  17ec 200519             	jsr listline
   476  17ef 203418             	jsr linelen			; the rows it took (a long line wraps)
   477  17f2 a25000             	ldx #80
   478  17f5 af20fc1b           	lda IO_VIDMODE
   479  17f9 29ff00             	and #$00ff
   480  17fc c90900             	cmp #9
   481  17ff f003               	beq +
   482  1801 a22800             	ldx #40
   483  1804 8640               +	stx t0
   484  1806 a20100             	ldx #1
   485  1809 a500               	lda d0
   486  180b c540               -	cmp t0
   487  180d 9005               	bcc +
   488  180f e540               	sbc t0
   489  1811 e8                 	inx
   490  1812 80f7               	bra -
   491  1814 8600               +	stx d0
   492  1816 6402               	stz d0+2
   493  1818 d422d420           	+PUSH32 a0
   494  181c 2087a3             	jsr pgrows			; a full screen: wait for space
   495  181f 688520688522       	+POP32 a0
   496  1825 a500               	lda d0				; (-1: stop)
   497  1827 3008               	bmi @done
   498  1829 20b717             	jsr tk_nxl
   499  182c 208919             	jsr brkkey
   500  182f f0a8               	beq @l
   501                          @done:
   502  1831 4c6004             	jmp ready
   503                          
   504                          ; how many characters LIST prints for line A0 -> D0. keeps everything else
   505                          linelen:
   506  1834 d406d404           	+PUSH32 d1
   507  1838 d40ad408           	+PUSH32 d2
   508  183c d40ed40c           	+PUSH32 d3
   509  1840 d422d420           	+PUSH32 a0
   510  1844 d42ad428           	+PUSH32 a2
   511  1848 a5208528a522852a   	+MOV32 a0,a2
   512  1850 20a017             	jsr tk_lnum
   513  1853 207977             	jsr itoa			; the number
   514  1856 a90100             	lda #1				; and the space after it
   515  1859 850c               	sta d3
   516  185b a00000             	ldy #0
   517                          @n:
   518  185e b720               	lda [a0],y
   519  1860 29ff00             	and #$00ff
   520  1863 f005               	beq @t
   521  1865 e60c               	inc d3
   522  1867 c8                 	iny
   523  1868 80f4               	bra @n
   524                          @t:
   525  186a a90600             	lda #LH
   526  186d 8544               	sta t1
   527  186f 6408               	stz d2				; in quotes
   528  1871 6404               	stz d1				; the last keyword
   529                          @l:
   530  1873 a444               	ldy t1
   531  1875 b728               	lda [a2],y
   532  1877 29ff00             	and #$00ff
   533  187a f064               	beq @e
   534  187c e644               	inc t1
   535  187e c92200             	cmp #'"'
   536  1881 d009               	bne @q
   537  1883 48                 	pha
   538  1884 a508               	lda d2
   539  1886 49ff00             	eor #$00ff
   540  1889 8508               	sta d2
   541  188b 68                 	pla
   542                          @q:
   543  188c a608               	ldx d2
   544  188e d04c               	bne @one
   545  1890 c98000             	cmp #$80
   546  1893 9047               	bcc @one
   547  1895 c9ff00             	cmp #TK_EXT
   548  1898 d00f               	bne @kw
   549  189a a444               	ldy t1
   550  189c b728               	lda [a2],y
   551  189e e644               	inc t1
   552  18a0 291f00             	and #$001f
   553  18a3 3a                 	dec
   554  18a4 a2a513             	ldx #kwtab2
   555  18a7 8008               	bra @kn
   556                          @kw:
   557  18a9 8504               	sta d1
   558  18ab 297f00             	and #$007f
   559  18ae a29414             	ldx #kwtab
   560                          @kn:
   561  18b1 206a13             	jsr tk_nth
   562                          @kl:
   563  18b4 bd0000             	lda+2 0,x
   564  18b7 e8                 	inx
   565  18b8 29ff00             	and #$00ff
   566  18bb f004               	beq @kd
   567  18bd e60c               	inc d3
   568  18bf 80f3               	bra @kl
   569                          @kd:
   570  18c1 a504               	lda d1
   571  18c3 c98e00             	cmp #TK_REM
   572  18c6 f005               	beq @raw
   573  18c8 c9ac00             	cmp #TK_APOS
   574  18cb d0a6               	bne @l
   575                          @raw:
   576  18cd a444               	ldy t1
   577  18cf b728               	lda [a2],y
   578  18d1 29ff00             	and #$00ff
   579  18d4 f00a               	beq @e
   580  18d6 e644               	inc t1
   581  18d8 e60c               	inc d3
   582  18da 80f1               	bra @raw
   583                          @one:
   584  18dc e60c               	inc d3
   585  18de 8093               	bra @l
   586                          @e:
   587  18e0 a50c               	lda d3
   588  18e2 8500               	sta d0
   589  18e4 6402               	stz d0+2
   590  18e6 68852868852a       	+POP32 a2
   591  18ec 688520688522       	+POP32 a0
   592  18f2 68850c68850e       	+POP32 d3
   593  18f8 68850868850a       	+POP32 d2
   594  18fe 688504688506       	+POP32 d1
   595  1904 60                 	rts
   596                          
   597                          ; print line A0 (number, a space, the text). keeps A0
   598                          listline:
   599  1905 d422d420           	+PUSH32 a0
   600  1909 d426d424           	+PUSH32 a1
   601  190d 18                 	clc
   602  190e a520               	lda a0
   603  1910 690600             	adc #LH
   604  1913 8524               	sta a1
   605  1915 a522               	lda a0+2
   606  1917 690000             	adc #0
   607  191a 8526               	sta a1+2
   608  191c 20a017             	jsr tk_lnum
   609  191f 20f20e             	jsr pint
   610  1922 20010e             	jsr space
   611  1925 6404               	stz d1				; in quotes
   612                          @l:
   613  1927 20ee10             	jsr tk_g1
   614  192a f048               	beq @e
   615  192c c92200             	cmp #'"'
   616  192f d009               	bne @t
   617  1931 48                 	pha
   618  1932 a504               	lda d1
   619  1934 49ff00             	eor #$00ff
   620  1937 8504               	sta d1
   621  1939 68                 	pla
   622                          @t:
   623  193a a604               	ldx d1
   624  193c d027               	bne @c
   625  193e c98000             	cmp #$80
   626  1941 9022               	bcc @c
   627  1943 c9ff00             	cmp #TK_EXT
   628  1946 d00a               	bne @k
   629  1948 20ee10             	jsr tk_g1
   630  194b 8500               	sta d0
   631  194d 208413             	jsr putkwx
   632  1950 80d5               	bra @l
   633                          @k:
   634  1952 8500               	sta d0
   635  1954 207a13             	jsr putkw
   636  1957 a500               	lda d0
   637  1959 c98e00             	cmp #TK_REM
   638  195c f00c               	beq @raw
   639  195e c9ac00             	cmp #TK_APOS
   640  1961 f007               	beq @raw
   641  1963 80c2               	bra @l
   642                          @c:
   643  1965 208419             	jsr tk_putc
   644  1968 80bd               	bra @l
   645                          @raw:
   646  196a 20ee10             	jsr tk_g1
   647  196d f005               	beq @e
   648  196f 208419             	jsr tk_putc
   649  1972 80f6               	bra @raw
   650                          @e:
   651  1974 20fc0d             	jsr crlf
   652  1977 688524688526       	+POP32 a1
   653  197d 688520688522       	+POP32 a0
   654  1983 60                 	rts
   655                          
   656                          ; print the byte in A (d0 = it)
   657                          tk_putc:
   658  1984 8500               	sta d0
   659  1986 4c5f0d             	jmp putc
   660                          
   661                          ; Ctrl-Z (the break key) waiting? Z clear (and the key taken) if so
   662                          brkkey:
   663  1989 af00fc1b           	lda IO_KEYQ_SIZE
   664  198d 29ff00             	and #$00ff
   665  1990 f015               	beq @r
   666  1992 e220               	+A8
   667  1994 a91a               	lda #BRKKEY
   668  1996 8f04fc1b           	sta IO_KEYQ_FIND		; anywhere in the queue
   669  199a c220               	+A16
   670  199c 6402               	stz d0+2
   671  199e af05fc1b           	lda IO_KEYQ_FOUND
   672  19a2 29ff00             	and #$00ff
   673  19a5 8500               	sta d0
   674                          @r:
   675  19a7 60                 	rts
   676                          
   677                          st_delete:
   678  19a8 203817             	jsr range
   679  19ab a5140516           	+TST32 d5
   680  19af f05d               	beq @sn
   681                          @l:
   682  19b1 a5188500a51a8502   	+MOV32 d6,d0
   683  19b9 200d0b             	jsr findline
   684  19bc a720               	lda [a0]
   685  19be f03c               	beq @done
   686  19c0 20a017             	jsr tk_lnum
   687  19c3 a51ec506d004a51c...	+CMP32 d1,d7
   688  19cd 902d               	bcc @done
   689  19cf a5048518a506851a   	+MOV32 d1,d6			; delete this one
   690  19d7 d41ad418           	+PUSH32 d6
   691  19db d41ed41c           	+PUSH32 d7
   692  19df a504851ca506851e   	+MOV32 d1,d7
   693  19e7 6418641a           	+CLR32 d6
   694  19eb 20400b             	jsr edit_line
   695  19ee 68851c68851e       	+POP32 d7
   696  19f4 68851868851a       	+POP32 d6
   697  19fa 80b5               	bra @l
   698                          @done:
   699  19fc 20db0c             	jsr clear_all
   700  19ff a04000a900009738...	+CLRD32 D_CONTPTR
   701  1a0b 4c6004             	jmp ready
   702                          @sn:
   703  1a0e a900004cc91c       	+ERROR E_SN
   704                          
   705                          ; ---------------------------------------------------------------- running
   706                          
   707                          ; start the statement at A5 (or the ':' or end of line before it)
   708                          newstmt:
   709  1a14 a05407             	ldy #D_STMTSP			; (STACKTOP, or the base of an FN/PROC call)
   710  1a17 b738               	lda [a6],y
   711  1a19 1b                 	tcs
   712  1a1a 208919             	jsr brkkey			; Ctrl-Z? (even behind keys typed ahead)
   713  1a1d f003               	beq @nb
   714  1a1f 4c7d21             	jmp do_break
   715                          @nb:
   716  1a22 a01400b7388500c8...	+LDD32 D_VARBOT,d0		; temporaries start again (below the caller's, in a call)
   717  1a2f a05807b7388504c8...	+LDD32 D_TMPBASE,d1
   718  1a3c 0504               	ora d1
   719  1a3e f014               	beq @tb
   720  1a40 a506c502d004a504...	+CMP32 d0,d1
   721  1a4a b008               	bcs @tb
   722  1a4c a5048500a5068502   	+MOV32 d1,d0
   723                          @tb:
   724  1a54 a02000a5009738c8...	+STD32 d0,D_TMPPTR
   725                          	; low on space and some of the heap is dead: compact it now, while no temporary
   726                          	; string can be pointing into it
   727  1a61 a02400b738c8c817...	+TSTD32 D_GARBAGE
   728  1a6a f023               	beq @s
   729  1a6c a01c00             	ldy #D_STRTOP
   730  1a6f 38                 	sec
   731  1a70 a500               	lda d0
   732  1a72 f738               	sbc [a6],y
   733  1a74 8500               	sta d0
   734  1a76 c8                 	iny
   735  1a77 c8                 	iny
   736  1a78 a502               	lda d0+2
   737  1a7a f738               	sbc [a6],y
   738  1a7c 8502               	sta d0+2
   739  1a7e a502c90200d005a5...	+CMPI32 $22000,d0
   740  1a8a b003               	bcs @s
   741  1a8c 207e7e             	jsr gc
   742                          @s:
   743  1a8f 20cb10             	jsr tk_get5
   744  1a92 d003               	bne +
   745  1a94 4c2f1c             	jmp nextline
   746  1a97 c92000             +	cmp #' '
   747  1a9a f0f3               	beq @s
   748  1a9c c93a00             	cmp #':'
   749  1a9f f0ee               	beq @s
   750  1aa1 a02c00             	ldy #D_STMT
   751  1aa4 a534               	lda a5
   752  1aa6 38                 	sec
   753  1aa7 e90100             	sbc #1
   754  1aaa 9738               	sta [a6],y
   755  1aac c8                 	iny
   756  1aad c8                 	iny
   757  1aae a536               	lda a5+2
   758  1ab0 e90000             	sbc #0
   759  1ab3 9738               	sta [a6],y
   760  1ab5 a500               	lda d0
   761  1ab7 c98000             	cmp #$80
   762  1aba b003               	bcs +
   763  1abc 4c5a1b             	jmp ns_let
   764  1abf c9e800             +	cmp #TK_MID
   765  1ac2 d005               	bne @nm
   766  1ac4 20c557             	jsr st_midset
   767  1ac7 8074               	bra after_stmt
   768                          @nm:
   769  1ac9 c9f900             	cmp #TK_SAVE
   770  1acc d006               	bne @nl
   771  1ace 20b896             	jsr st_save
   772  1ad1 826900             	brl after_stmt
   773                          @nl:
   774  1ad4 c9fa00             	cmp #TK_LOAD
   775  1ad7 d006               	bne @nt
   776  1ad9 20ac9d             	jsr st_load
   777  1adc 825e00             	brl after_stmt
   778                          @nt:
   779  1adf c9fb00             	cmp #TK_SAVETEXT
   780  1ae2 d006               	bne @nu
   781  1ae4 208998             	jsr st_savetext
   782  1ae7 825300             	brl after_stmt
   783                          @nu:
   784  1aea c9fc00             	cmp #TK_LOADTEXT
   785  1aed d006               	bne @nk
   786  1aef 202499             	jsr st_loadtext
   787  1af2 824800             	brl after_stmt
   788                          @nk:
   789  1af5 c9fd00             	cmp #TK_EDIT
   790  1af8 d003               	bne @ne
   791  1afa 4ca29a             	jmp st_edit			; (it ends at ready)
   792                          @ne:
   793  1afd c9ff00             	cmp #TK_EXT
   794  1b00 d02e               	bne @nx
   795  1b02 20cb10             	jsr tk_get5			; a two byte token: TIMEGET, HELP... are statements
   796  1b05 c91600             	cmp #TX_OPEN			; the file statements: from a table
   797  1b08 900f               	bcc @xs
   798  1b0a c92000             	cmp #TX_RMDIR+1
   799  1b0d b045               	bcs ns_sn
   800  1b0f e91500             	sbc #TX_OPEN-1			; (carry clear)
   801  1b12 0a                 	asl
   802  1b13 aa                 	tax
   803  1b14 fcd38b             	jsr (fsttab,x)
   804  1b17 8024               	bra after_stmt
   805                          @xs:
   806  1b19 a20000             	ldx #0
   807                          @xl:
   808  1b1c bd831b             	lda tk_xst,x
   809  1b1f f033               	beq ns_sn
   810  1b21 c500               	cmp d0
   811  1b23 f006               	beq @xf
   812  1b25 e8                 	inx
   813  1b26 e8                 	inx
   814  1b27 e8                 	inx
   815  1b28 e8                 	inx
   816  1b29 80f1               	bra @xl
   817                          @xf:
   818  1b2b fc851b             	jsr (tk_xst+2,x)
   819  1b2e 800d               	bra after_stmt
   820                          @nx:
   821  1b30 c9c100             	cmp #TK_LASTST+1
   822  1b33 b01f               	bcs ns_sn
   823  1b35 297f00             	and #$007f
   824  1b38 0a                 	asl
   825  1b39 aa                 	tax
   826  1b3a fcad1b             	jsr (stmttab,x)
   827                          after_stmt:
   828  1b3d 20b60f             	jsr peek
   829  1b40 f00f               	beq @ns
   830  1b42 a500               	lda d0
   831  1b44 29ff00             	and #$00ff
   832  1b47 c93a00             	cmp #':'
   833  1b4a f005               	beq @ns
   834  1b4c c9a200             	cmp #TK_ELSE
   835  1b4f d003               	bne ns_sn
   836                          @ns:
   837  1b51 4c141a             	jmp newstmt
   838                          ns_sn:
   839  1b54 a900004cc91c       	+ERROR E_SN
   840                          ns_let:
   841  1b5a a500               	lda d0
   842  1b5c c92a00             	cmp #'*'			; *label: nothing to do
   843  1b5f d010               	bne @nl
   844                          @lb:
   845  1b61 20d910             	jsr tk_peek5
   846  1b64 201610             	jsr islabel
   847  1b67 b0d4               	bcs after_stmt
   848  1b69 e634d002e636       	+INC32 a5
   849  1b6f 80f0               	bra @lb
   850                          @nl:
   851  1b71 a534d002c636c634   	+DEC32 a5
   852  1b79 20e20f             	jsr isalpha
   853  1b7c b0d6               	bcs ns_sn
   854  1b7e 204b2e             	jsr st_let
   855  1b81 80ba               	bra after_stmt
   856                          
   857                          ; the two byte statements: TX_ number, routine
   858                          tk_xst:
   859  1b83 0c00d39f0d005a6b...	!word TX_HELP,st_help,TX_PACK,st_pack,TX_UNPACK,st_unpack
   860  1b8f 0f00b14a1000b74a...	!word TX_GRADRECT,st_gradrect,TX_GRADCIRCLE,st_gradcircle,TX_DITHER,st_dither
   861  1b9b 1200767214001367...	!word TX_DRAWTEXT,st_drawtext,TX_MLIST,st_mlist,TX_INGEST,st_ingest
   862  1ba7 010060830000       	!word TX_TIMEGET,st_timeget,0
   863                          
   864                          stmttab:
   865  1bad a423112b512c6f24...	!word st_end,st_for,st_next,st_data,st_input,st_dim,st_read,st_let
   866  1bbd 1326d92550274733...	!word st_goto,st_run,st_if,st_restore,st_gosub,st_return,st_rem,st_stop
   867  1bcd c026b4256b2e0f24...	!word st_on,st_poke,st_print,st_cont,st_list,st_clear,st_new,st_cls
   868  1bdd ea245c25e4286129...	!word st_locate,st_color,st_while,st_wend,st_repeat,st_until,st_switch,st_case
   869  1bed e92ae328f927e328...	!word st_case,st_endsw,st_else,st_endif,st_call,st_monitor,st_monitor,st_delete
   870  1bfd a02487249424e231...	!word st_randomize,st_tron,st_troff,st_line,st_rem,st_lomem,st_himem
   871  1c0b b242ce425443d646...	!word st_gr,st_text,st_grcls,st_plot,st_grcolor,st_rect,st_circle,st_fillrect,st_fillcircle
   872  1c1d f04f10576160c559...	!word st_def,st_swap,st_renum,st_resume,st_error,st_elseif,st_labels,st_arrays,st_proc
   873                          
   874                          ; the end of a line: go on to the next one
   875                          nextline:
   876  1c2f a02800b7388520c8...	+LDD32 D_CURLIN,a0
   877  1c3c 20a017             	jsr tk_lnum
   878  1c3f f01f               	beq @direct
   879  1c41 20b717             	jsr tk_nxl
   880  1c44 f006               	beq @end
   881  1c46 20631c             	jsr enterline
   882  1c49 4c141a             	jmp newstmt
   883                          @end:
   884  1c4c a06007b738c8c817...	+TSTD32 D_CALLFR		; the end of the program in an FN/PROC body
   885  1c55 f006               	beq @pend
   886  1c57 a91b004cc91c       	+ERROR E_DF
   887                          @pend:
   888  1c5d 20838e             	jsr closeall			; the program ended: as END
   889                          @direct:
   890  1c60 4c6004             	jmp ready
   891                          
   892                          ; make A0 the current line, A5 its start
   893                          enterline:
   894  1c63 a02800a5209738c8...	+STD32 a0,D_CURLIN
   895  1c70 18                 	clc
   896  1c71 a520               	lda a0
   897  1c73 690600             	adc #LH
   898  1c76 8534               	sta a5
   899  1c78 a522               	lda a0+2
   900  1c7a 690000             	adc #0
   901  1c7d 8536               	sta a5+2
   902  1c7f a05800e220a90097...	+CLRDB D_SLIF
   903  1c8a a05900b73829ff00   	+LDDB D_TRACE
   904  1c92 f01f               	beq @r
   905  1c94 a95b00             	lda #'['
   906  1c97 208419             	jsr tk_putc
   907  1c9a 20a017             	jsr tk_lnum
   908  1c9d 20f20e             	jsr pint
   909  1ca0 a95d00             	lda #']'
   910  1ca3 208419             	jsr tk_putc
   911  1ca6 a02800b7388520c8...	+LDD32 D_CURLIN,a0
   912                          @r:
   913  1cb3 60                 	rts
   914                          
   915                          ; go to line D0
   916                          goline:
   917  1cb4 200d0b             	jsr findline
   918  1cb7 a5040506           	+TST32 d1
   919  1cbb f006               	beq @us
   920  1cbd 20631c             	jsr enterline
   921  1cc0 4c141a             	jmp newstmt
   922                          @us:
   923  1cc3 a902004cc91c       	+ERROR E_US
   924                          
   925                          ; ---------------------------------------------------------------- errors and break
   926                          
   927                          ; error A (16 bits)
   928                          error:
   929  1cc9 a2ffdf             	ldx #STACKTOP
   930  1ccc 9a                 	txs
   931  1ccd 48                 	pha
   932  1cce 208e9d             	jsr lsabort			; (LOADTEXT's file, if it was reading one)
   933  1cd1 a0fa07b738c8c817...	+TSTD32 D_EDP
   934  1cda f004               	beq +
   935  1cdc 68                 	pla
   936  1cdd 4c129d             	jmp ederr			; EDIT taking in its text: on to the next line
   937  1ce0 68                 +	pla
   938  1ce1 48                 	pha				; the error
   939  1ce2 a06007b738c8c817...	+TSTD32 D_CALLFR		; inside an FN/PROC body: not trapped
   940  1ceb 48                 	pha
   941  1cec 204c05             	jsr toplevel
   942  1cef 68                 	pla
   943  1cf0 8508               	sta d2
   944  1cf2 68                 	pla
   945  1cf3 8500               	sta d0
   946  1cf5 6402               	stz d0+2
   947  1cf7 c91700             	cmp #E_UP
   948  1cfa f013               	beq @num
   949  1cfc aa                 	tax
   950  1cfd bd5021             	lda gwnum,x
   951  1d00 29ff00             	and #$00ff
   952  1d03 a02407             	ldy #D_ERRNUM
   953  1d06 9738               	sta [a6],y
   954  1d08 c8                 	iny
   955  1d09 c8                 	iny
   956  1d0a a90000             	lda #0
   957  1d0d 9738               	sta [a6],y
   958                          @num:
   959  1d0f a500               	lda d0
   960  1d11 a02c079738         	+STD D_ERRCODE
   961  1d16 a02800b7388520c8...	+LDD32 D_CURLIN,a0
   962  1d23 20a017             	jsr tk_lnum
   963  1d26 08                 	php
   964  1d27 a02807a5049738c8...	+STD32 d1,D_ERRLINE
   965  1d34 28                 	plp
   966  1d35 d00e               	bne @p
   967  1d37 a02807a900009738...	+CLRD32 D_ERRLINE
   968  1d43 806f               	bra @show			; direct commands aren't trapped
   969                          @p:
   970  1d45 a508               	lda d2
   971  1d47 d06b               	bne @show
   972  1d49 a02e07b73829ff00   	+LDDB D_ONERRF
   973  1d51 f061               	beq @show
   974  1d53 a02f07b73829ff00   	+LDDB D_INERR
   975  1d5b d057               	bne @show			; an error in the handler stops the program
   976  1d5d a00c07a5209738c8...	+STD32 a0,D_ERRLIN
   977  1d6a a02c00b7388540c8...	+LDD32 D_STMT,t0
   978  1d77 a01007a5409738c8...	+STD32 t0,D_ERRSTMT
   979  1d84 a500               	lda d0
   980  1d86 851c               	sta d7
   981  1d88 a00807b7388500c8...	+LDD32 D_ONERR,d0
   982  1d95 200d0b             	jsr findline
   983  1d98 a5040506           	+TST32 d1
   984  1d9c f012               	beq @nh
   985  1d9e a9ff00             	lda #$ff
   986  1da1 a02f07e2209738c2...	+STDB D_INERR
   987  1daa 20631c             	jsr enterline
   988  1dad 4c141a             	jmp newstmt
   989                          @nh:
   990  1db0 a51c               	lda d7
   991  1db2 8500               	sta d0
   992                          @show:
   993  1db4 a02f07e220a90097...	+CLRDB D_INERR
   994  1dbf a02c07b738         	+LDD D_ERRCODE			; (d0 was changed by tk_lnum)
   995  1dc4 48                 	pha
   996  1dc5 209c42             	jsr textback
   997  1dc8 200f0e             	jsr col0
   998  1dcb a93f00             	lda #'?'
   999  1dce 208419             	jsr tk_putc
  1000  1dd1 68                 	pla
  1001  1dd2 a2521e             	ldx #errmsgs
  1002  1dd5 208d13             	jsr tk_putn
  1003  1dd8 a02c07b738         	+LDD D_ERRCODE
  1004  1ddd c91700             	cmp #E_UP
  1005  1de0 d017               	bne @e
  1006  1de2 64006402           	+CLR32 d0
  1007  1de6 a02407b7388504c8...	+LDD32 D_ERRNUM,d1
  1008  1df3 20010e             	jsr space
  1009  1df6 20f20e             	jsr pint
  1010                          @e:
  1011  1df9 20190e             	jsr pstr
  1012  1dfc 206572726f7200     	!tx " error",0
  1013                          ; " in <line>", a new line, no CONT, the control stack empty, and back to Ready
  1014                          tk_stop:
  1015  1e03 20341e             	jsr inline
  1016  1e06 20fc0d             	jsr crlf
  1017  1e09 a04000a900009738...	+CLRD32 D_CONTPTR
  1018  1e15 18a5386900288540...	+LEAD D_CSTTOP,t0
  1019  1e24 a03000a5409738c8...	+STD32 t0,D_CSP
  1020  1e31 4c6004             	jmp ready
  1021                          
  1022                          ; print " in <line>" unless it was a direct command
  1023                          inline:
  1024  1e34 a02800b7388520c8...	+LDD32 D_CURLIN,a0
  1025  1e41 20a017             	jsr tk_lnum
  1026  1e44 f00b               	beq @r
  1027  1e46 20190e             	jsr pstr
  1028  1e49 20696e2000         	!tx " in ",0
  1029  1e4e 4cf20e             	jmp pint
  1030                          @r:
  1031  1e51 60                 	rts
  1032                          
  1033                          errmsgs:
  1034  1e52 53796e746178004f...	!tx "Syntax",0,"Out of memory",0,"Undefined line",0,"Type mismatch",0
  1035  1e84 4f766572666c6f77...	!tx "Overflow",0,"Division by zero",0,"Illegal function call",0
  1036  1eb4 4e45585420776974...	!tx "NEXT without FOR",0,"RETURN without GOSUB",0,"Out of DATA",0
  1037  1ee6 4261642073756273...	!tx "Bad subscript",0,"Redimensioned array",0,"String too long",0
  1038  1f18 43616e277420636f...	!tx "Can't continue",0,"Formula too complex",0,"WEND without WHILE",0
  1039  1f4e 554e54494c207769...	!tx "UNTIL without REPEAT",0,"WHILE without WEND",0,"IF without ENDIF",0
  1040  1f87 5357495443482077...	!tx "SWITCH without ENDSWITCH",0,"Line too long",0,"Undefined function",0
  1041  1fc1 524553554d452077...	!tx "RESUME without",0,"Unprintable",0,"Illegal direct",0,"Undefined label",0,"Array not dimensioned",0
  1042  2011 4445462077697468...	!tx "DEF without END",0,"END FN without RETURN",0,"END PROC without PROC",0
  1043  204d 4e6f742061207061...	!tx "Not a packed program",0,"Packed by another BASIC version",0
  1044  2082 4261642066696c65...	!tx "Bad file number",0,"File not found",0,"Bad file mode",0,"File already open",0
  1045  20c1 4465766963652049...	!tx "Device I/O error",0,"File already exists",0,"Disk full",0,"Input past end",0
  1046  20ff 4261642066696c65...	!tx "Bad file name",0,"Too many files",0,"Device unavailable",0,"Permission denied",0
  1047  2141 50617468206e6f74...	!tx "Path not found",0
  1048                          
  1049                          ; the error numbers ERR gives (the GW-BASIC numbers where there is one), by error
  1050                          gwnum:
  1051  2150 0207080d060b0501...	!byte 2,7,8,13,6,11,5,1,3,4,9,10,15,17,16,30,31,29,32,33,23,18,20,0,12,8,35,36,37,38
  1052  216e 2728               	!byte 39,40
  1053  2170 34353637393a3d3e...	!byte 52,53,54,55,57,58,61,62,64,67,68,70,76
  1054                          
  1055                          ; Ctrl-Z: stop, remembering where for CONT
  1056                          do_break:
  1057  217d 209c42             	jsr textback
  1058  2180 200f0e             	jsr col0
  1059  2183 a06007b738c8c817...	+TSTD32 D_CALLFR
  1060  218c f009               	beq @top
  1061  218e 204c05             	jsr toplevel			; stopped inside an FN/PROC: no CONT
  1062  2191 20db21             	jsr tk_break
  1063  2194 4c031e             	jmp tk_stop
  1064                          @top:
  1065  2197 a04000a5349738c8...	+STD32 a5,D_CONTPTR
  1066  21a4 a02800b7388520c8...	+LDD32 D_CURLIN,a0
  1067  21b1 a03c00a5209738c8...	+STD32 a0,D_CONTLIN
  1068  21be 20a017             	jsr tk_lnum
  1069  21c1 d00c               	bne @p
  1070  21c3 a04000a900009738...	+CLRD32 D_CONTPTR		; can't continue a direct command
  1071                          @p:
  1072  21cf 20db21             	jsr tk_break
  1073  21d2 20341e             	jsr inline
  1074  21d5 20fc0d             	jsr crlf
  1075  21d8 4c6004             	jmp ready
  1076                          
  1077                          tk_break:
  1078  21db 20190e             	jsr pstr
  1079  21de 427265616b00       	!tx "Break",0
  1080  21e4 60                 	rts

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
    12  21e5 20b60f             	jsr peek
    13  21e8 a500               	lda d0
    14  21ea 29ff00             	and #$00ff
    15  21ed 60                 	rts
    16                          
    17                          ; A = the byte at A0, A0 + 1, Z set if it's 0
    18                          fl_getb:
    19  21ee a720               	lda [a0]
    20  21f0 e620d002e622       	+INC32 a0
    21  21f6 29ff00             	and #$00ff
    22  21f9 60                 	rts
    23                          
    24                          ; A0 to the next token outside strings: A = it, carry clear. carry set at the end of the
    25                          ; line, or at REM or '
    26                          fl_tok:
    27  21fa 20ee21             	jsr fl_getb
    28  21fd f01d               	beq @no
    29  21ff c92200             	cmp #34
    30  2202 d00c               	bne @t
    31                          @q:
    32  2204 20ee21             	jsr fl_getb
    33  2207 f013               	beq @no
    34  2209 c92200             	cmp #34
    35  220c d0f6               	bne @q
    36  220e 80ea               	bra fl_tok
    37                          @t:
    38  2210 c98e00             	cmp #TK_REM
    39  2213 f007               	beq @no
    40  2215 c9ac00             	cmp #TK_APOS
    41  2218 f002               	beq @no
    42  221a 18                 	clc
    43  221b 60                 	rts
    44                          @no:
    45  221c 38                 	sec
    46  221d 60                 	rts
    47                          
    48                          ; t0 = the long at [A0],Y
    49                          fl_ld0:
    50  221e b720               	lda [a0],y
    51  2220 8540               	sta t0
    52  2222 c8                 	iny
    53  2223 c8                 	iny
    54  2224 b720               	lda [a0],y
    55  2226 8542               	sta t0+2
    56  2228 60                 	rts
    57                          
    58                          ; the long at [A0],Y = t0
    59                          fl_st0:
    60  2229 a540               	lda t0
    61  222b 9720               	sta [a0],y
    62  222d c8                 	iny
    63  222e c8                 	iny
    64  222f a542               	lda t0+2
    65  2231 9720               	sta [a0],y
    66  2233 60                 	rts
    67                          
    68                          ; the long at [A2],Y to the pseudo register at X (a direct page address). Y + 4
    69                          fl_ldl:
    70  2234 b728               	lda [a2],y
    71  2236 9500               	sta 0,x
    72  2238 c8                 	iny
    73  2239 c8                 	iny
    74  223a b728               	lda [a2],y
    75  223c 9502               	sta 2,x
    76  223e c8                 	iny
    77  223f c8                 	iny
    78  2240 60                 	rts
    79                          
    80                          ; copy 16 bytes (fl_cpv) or A words (fl_cpn) in the block: from D_x (X) to D_y (Y)
    81                          fl_cpv:
    82  2241 a90800             	lda #8
    83                          fl_cpn:
    84  2244 8540               	sta t0
    85                          @l:
    86  2246 5a                 	phy
    87  2247 9b                 	txy
    88  2248 b738               	lda [a6],y
    89  224a 7a                 	ply
    90  224b 9738               	sta [a6],y
    91  224d e8                 	inx
    92  224e e8                 	inx
    93  224f c8                 	iny
    94  2250 c8                 	iny
    95  2251 c640               	dec t0
    96  2253 d0f1               	bne @l
    97  2255 60                 	rts
    98                          
    99                          ; A = the type of the innermost multi-line FN/PROC call (FN_TYPE), 0 if none. -> A0 frame
   100                          fl_calltype:
   101  2256 a06007b7388520c8...	+LDD32 D_CALLFR, a0
   102  2263 0520               	ora a0
   103  2265 f005               	beq @r
   104  2267 a0d001             	ldy #FN_TYPE
   105  226a b720               	lda [a0],y
   106                          @r:
   107  226c 60                 	rts
   108                          
   109                          ; A0 = D_CSP, A1 = the top of the control stack
   110                          fl_csp:
   111  226d a03000b7388520c8...	+LDD32 D_CSP, a0
   112  227a 18a5386900288524...	+LEAD D_CSTTOP, a1
   113  2289 60                 	rts
   114                          
   115                          ; A = the type of the frame on top of the control stack (A0), 0 (Z set) if it's empty
   116                          fl_toptype:
   117  228a 206d22             	jsr fl_csp
   118                          ; A = the type of the frame at A0, 0 (Z set) if A0 is at the top (A1)
   119                          fl_type:
   120  228d a522c526d004a520...	+CMP32 a1, a0
   121  2297 b003               	bcs @e
   122  2299 a720               	lda [a0]			; FR_TYPE
   123  229b 60                 	rts
   124                          @e:
   125  229c a90000             	lda #0
   126  229f 60                 	rts
   127                          
   128                          ; A0 to the next frame
   129                          fl_skip:
   130  22a0 18a5206934008520...	+ADDI32 FRAME, a0
   131  22af 60                 	rts
   132                          
   133                          ; drop the frame at A0 and everything above it: D_CSP = A0 + FRAME
   134                          fl_pop:
   135  22b0 20a022             	jsr fl_skip
   136  22b3 a03000a5209738c8...	+STD32 a0, D_CSP
   137  22c0 60                 	rts
   138                          
   139                          ; the frame at A0 -> D_CURLIN, A5, D_SLIF
   140                          fl_resume:
   141  22c1 a00800             	ldy #FR_LINE
   142  22c4 201e22             	jsr fl_ld0
   143  22c7 a02800a5409738c8...	+STD32 t0, D_CURLIN
   144  22d4 a00c00             	ldy #FR_TEXT
   145  22d7 b720               	lda [a0],y
   146  22d9 8534               	sta a5
   147  22db c8                 	iny
   148  22dc c8                 	iny
   149  22dd b720               	lda [a0],y
   150  22df 8536               	sta a5+2
   151  22e1 a03000             	ldy #FR_SLIF
   152  22e4 b720               	lda [a0],y
   153  22e6 a05800e2209738c2...	+STDB D_SLIF
   154  22ef 60                 	rts
   155                          
   156                          ; push a frame of type A that comes back to A5 in this line -> A0
   157                          fl_pushf:
   158  22f0 48                 	pha
   159  22f1 203226             	jsr pushframe
   160  22f4 68                 	pla
   161  22f5 8720               	sta [a0]			; FR_TYPE
   162  22f7 a02800b7388540c8...	+LDD32 D_CURLIN, t0
   163  2304 a00800             	ldy #FR_LINE
   164  2307 202922             	jsr fl_st0
   165  230a a5348540a5368542   	+MOV32 a5, t0
   166  2312 a00c00             	ldy #FR_TEXT
   167  2315 202922             	jsr fl_st0
   168  2318 a05800b73829ff00   	+LDDB D_SLIF
   169  2320 a03000             	ldy #FR_SLIF
   170  2323 e220               	+A8
   171  2325 9720               	sta [a0],y
   172  2327 c220               	+A16
   173  2329 60                 	rts
   174                          
   175                          ; Z set if FR_VAR of the frame at A0 is D7
   176                          fl_isvar:
   177  232a a00400             	ldy #FR_VAR
   178  232d b720               	lda [a0],y
   179  232f c51c               	cmp d7
   180  2331 d006               	bne @r
   181  2333 c8                 	iny
   182  2334 c8                 	iny
   183  2335 b720               	lda [a0],y
   184  2337 c51e               	cmp d7+2
   185                          @r:
   186  2339 60                 	rts
   187                          
   188                          ; start scanning statements: A0 = A5, A1 = D_CURLIN, D5 = 0 (nesting), past this statement
   189                          fl_scan0:
   190  233a a5348520a5368522   	+MOV32 a5, a0
   191  2342 a02800b7388524c8...	+LDD32 D_CURLIN, a1
   192  234f 6414               	stz d5
   193  2351 6416               	stz d5+2
   194  2353 4c2710             	jmp skipstmt
   195                          
   196                          ; the next statement (nextstmt), then its first byte (peeka0): A = it, carry clear.
   197                          ; carry set at the end of the program
   198                          fl_nextpk:
   199  2356 207910             	jsr nextstmt
   200  2359 300a               	bmi @e
   201  235b 20b610             	jsr peeka0
   202  235e a500               	lda d0
   203  2360 29ff00             	and #$00ff
   204  2363 18                 	clc
   205  2364 60                 	rts
   206                          @e:
   207  2365 38                 	sec
   208  2366 60                 	rts
   209                          
   210                          ; carry on at A0 + 1 in line A1 (past the keyword found): after_stmt
   211                          fl_past:
   212  2367 e620d002e622       	+INC32 a0
   213  236d 207323             	jsr fl_go
   214  2370 4c3d1b             	jmp after_stmt
   215                          
   216                          ; A5 = A0, D_CURLIN = A1, not in a one line IF
   217                          fl_go:
   218  2373 a5208534a5228536   	+MOV32 a0, a5
   219  237b a02800a5249738c8...	+STD32 a1, D_CURLIN
   220  2388 a05800e220a90097...	+CLRDB D_SLIF
   221  2393 60                 	rts
   222                          
   223                          ; RUN: clear everything, no CONT
   224                          fl_clr:
   225  2394 20db0c             	jsr clear_all
   226  2397 a04000a900009738...	+CLRD32 D_CONTPTR
   227  23a3 60                 	rts
   228                          
   229                          ; ---------------------------------------------------------------- simple statements
   230                          
   231                          st_end:
   232  23a4 20e521             	jsr fl_peek
   233  23a7 c9c000             	cmp #TK_PROC
   234  23aa f017               	beq @proc
   235  23ac c9cc00             	cmp #TK_FN
   236  23af f026               	beq @fn
   237  23b1 a04000a900009738...	+CLRD32 D_CONTPTR
   238  23bd 20838e             	jsr closeall
   239  23c0 4c6004             	jmp ready
   240                          @proc:
   241  23c3 e634d002e636       	+INC32 a5
   242  23c9 205622             	jsr fl_calltype
   243  23cc c90200             	cmp #2
   244  23cf f00c               	beq endcall
   245  23d1 a91d004cc91c       	+ERROR E_EP
   246                          @fn:
   247  23d7 a91c004cc91c       	+ERROR E_EF			; an FN has to end with RETURN value
   248                          
   249                          ; the end of a multi-line FN/PROC: drop its control stack, back to ucall
   250                          endcall:
   251  23dd 206d22             	jsr fl_csp
   252                          @l:
   253  23e0 208d22             	jsr fl_type
   254  23e3 f017               	beq @r
   255  23e5 c90500             	cmp #F_CALL
   256  23e8 08                 	php
   257  23e9 20a022             	jsr fl_skip
   258  23ec 28                 	plp
   259  23ed d0f1               	bne @l
   260  23ef a03000a5209738c8...	+STD32 a0, D_CSP
   261                          @r:
   262  23fc a05407             	ldy #D_STMTSP
   263  23ff b738               	lda [a6],y
   264  2401 1b                 	tcs
   265  2402 60                 	rts
   266                          
   267                          st_stop:
   268  2403 4c7d21             	jmp do_break
   269                          
   270                          st_new:
   271  2406 20bb0c             	jsr do_new
   272  2409 4c6004             	jmp ready
   273                          
   274                          st_clear:
   275  240c 4cdb0c             	jmp clear_all
   276                          
   277                          st_cont:
   278  240f a04000b7388540c8...	+LDD32 D_CONTPTR, t0
   279  241c 0540               	ora t0
   280  241e f03c               	beq @cn
   281  2420 a5408534a5428536   	+MOV32 t0, a5
   282  2428 a04000a900009738...	+CLRD32 D_CONTPTR
   283  2434 a03c00b7388540c8...	+LDD32 D_CONTLIN, t0
   284  2441 a02800a5409738c8...	+STD32 t0, D_CURLIN
   285  244e a05800e220a90097...	+CLRDB D_SLIF
   286  2459 4c141a             	jmp newstmt
   287                          @cn:
   288  245c a90d004cc91c       	+ERROR E_CN
   289                          
   290                          st_rem:
   291  2462 a5348520a5368522   	+MOV32 a5, a0
   292  246a 206910             	jsr skipeol
   293  246d 800b               	bra fl_seta5
   294                          
   295                          st_data:
   296  246f a5348520a5368522   	+MOV32 a5, a0
   297  2477 202710             	jsr skipstmt
   298                          fl_seta5:
   299  247a a5208534a5228536   	+MOV32 a0, a5
   300  2482 60                 	rts
   301                          
   302                          st_monitor:
   303  2483 5c03001c           	jml $1c0003
   304                          
   305                          st_tron:
   306  2487 a9ff00             	lda #$ff
   307  248a a05900e2209738c2...	+STDB D_TRACE
   308  2493 60                 	rts
   309                          st_troff:
   310  2494 a05900e220a90097...	+CLRDB D_TRACE
   311  249f 60                 	rts
   312                          
   313                          st_randomize:
   314  24a0 20e521             	jsr fl_peek			; the random numbers come from the machine: nothing to seed
   315  24a3 f008               	beq @r
   316  24a5 c93a00             	cmp #':'
   317  24a8 f003               	beq @r
   318  24aa 4cdd3b             	jmp eval
   319                          @r:
   320  24ad 60                 	rts
   321                          
   322                          st_cls:
   323  24ae e220               	+A8
   324  24b0 a920               	lda #' '
   325  24b2 8f12fc1b           	sta IO_CON_CHAROUT
   326  24b6 a500               	lda d0
   327  24b8 8f10fc1b           	sta IO_CON_CLS
   328  24bc a900               	lda #0
   329  24be 8f14fc1b           	sta IO_CON_CURSORH
   330  24c2 8f15fc1b           	sta IO_CON_CURSORV
   331  24c6 c220               	+A16
   332  24c8 60                 	rts
   333                          
   334                          ; D0 = 1, D1 = 2: gargs
   335                          fl_g12:
   336  24c9 a90100             	lda #1
   337  24cc 8500               	sta d0
   338  24ce 6402               	stz d0+2
   339  24d0 1a                 	inc
   340  24d1 8504               	sta d1
   341  24d3 6406               	stz d1+2
   342  24d5 4ce741             	jmp gargs
   343                          
   344                          ; D1 must be below 16
   345                          fl_lt16:
   346  24d8 a506               	lda d1+2
   347  24da d008               	bne fl_fc
   348  24dc a504               	lda d1
   349  24de c91000             	cmp #16
   350  24e1 b001               	bcs fl_fc
   351  24e3 60                 	rts
   352                          
   353                          fl_fc:
   354  24e4 a906004cc91c       	+ERROR E_FC
   355                          
   356                          ; LOCATE(column, row) or LOCATE(row): move the text cursor (0 based)
   357                          st_locate:
   358  24ea 20c924             	jsr fl_g12
   359  24ed a0c001b738850cc8...	+LDD32 D_GARG, d3		; column
   360  24fa a0c401b7388508c8...	+LDD32 D_GARG+4, d2		; row
   361  2507 a0e001b738         	+LDD D_GCNT
   362  250c c90100             	cmp #1
   363  250f d00c               	bne @chk
   364  2511 a50c8508a50e850a   	+MOV32 d3, d2			; just a row: column 0
   365  2519 640c640e           	+CLR32 d3
   366                          @chk:
   367  251d a25000             	ldx #80
   368  2520 a02200             	ldy #34
   369  2523 e220               	+A8
   370  2525 af20fc1b           	lda IO_VIDMODE
   371  2529 c909               	cmp #9
   372  252b c220               	+A16
   373  252d f006               	beq @s
   374  252f a22800             	ldx #40
   375  2532 a01100             	ldy #17
   376                          @s:
   377  2535 8640               	stx t0
   378  2537 8444               	sty t1
   379  2539 a50e               	lda d3+2
   380  253b 050a               	ora d2+2
   381  253d d0a5               	bne fl_fc
   382  253f a50c               	lda d3
   383  2541 c540               	cmp t0
   384  2543 b09f               	bcs fl_fc
   385  2545 a508               	lda d2
   386  2547 c544               	cmp t1
   387  2549 b099               	bcs fl_fc
   388  254b e220               	+A8
   389  254d a50c               	lda d3
   390  254f 8f14fc1b           	sta IO_CON_CURSORH
   391  2553 a508               	lda d2
   392  2555 8f15fc1b           	sta IO_CON_CURSORV
   393  2559 c220               	+A16
   394  255b 60                 	rts
   395                          
   396                          ; COLOR(foreground [, background]): text colors, 0-15
   397                          st_color:
   398  255c 20c924             	jsr fl_g12
   399  255f a0c001b7388504c8...	+LDD32 D_GARG, d1
   400  256c 20d824             	jsr fl_lt16
   401  256f e220               	+A8
   402  2571 af11fc1b           	lda IO_CON_COLOR
   403  2575 c220               	+A16
   404  2577 29f000             	and #$f0
   405  257a 0504               	ora d1
   406  257c 8508               	sta d2
   407  257e a0e001b738         	+LDD D_GCNT
   408  2583 c90200             	cmp #2
   409  2586 d021               	bne @set
   410  2588 a0c401b7388504c8...	+LDD32 D_GARG+4, d1
   411  2595 20d824             	jsr fl_lt16
   412  2598 a504               	lda d1
   413  259a 0a                 	asl
   414  259b 0a                 	asl
   415  259c 0a                 	asl
   416  259d 0a                 	asl
   417  259e 8540               	sta t0
   418  25a0 a508               	lda d2
   419  25a2 290f00             	and #$0f
   420  25a5 0540               	ora t0
   421  25a7 8508               	sta d2
   422                          @set:
   423  25a9 e220               	+A8
   424  25ab a508               	lda d2
   425  25ad 8f11fc1b           	sta IO_CON_COLOR
   426  25b1 c220               	+A16
   427  25b3 60                 	rts
   428                          
   429                          ; POKE address, byte
   430                          st_poke:
   431  25b4 202880             	jsr evaladdr
   432  25b7 d406d404           	+PUSH32 d1
   433  25bb a92c00850020c70f   	+EXPECT ','
   434  25c3 203280             	jsr evalbyte
   435  25c6 688520688522       	+POP32 a0
   436  25cc e220               	+A8
   437  25ce a504               	lda d1
   438  25d0 8720               	sta [a0]
   439  25d2 c220               	+A16
   440  25d4 60                 	rts
   441                          
   442                          ; CALL address [, D0 [, D1 ...]]
   443                          st_call:
   444  25d5 202d86             	jsr docall
   445  25d8 60                 	rts
   446                          
   447                          ; ---------------------------------------------------------------- RUN, GOTO, GOSUB, ON
   448                          
   449                          st_run:
   450  25d9 20e521             	jsr fl_peek
   451  25dc 200a10             	jsr isjump
   452  25df b013               	bcs @top
   453  25e1 20fd05             	jsr jumpline
   454  25e4 d402d400           	+PUSH32 d0
   455  25e8 209423             	jsr fl_clr
   456  25eb 688500688502       	+POP32 d0
   457  25f1 4cb41c             	jmp goline
   458                          @top:
   459  25f4 209423             	jsr fl_clr
   460  25f7 18a5386900408520...	+LEAD D_SIZE, a0
   461  2606 a720               	lda [a0]
   462  2608 f006               	beq @r
   463  260a 20631c             	jsr enterline
   464  260d 4c141a             	jmp newstmt
   465                          @r:
   466  2610 4c6004             	jmp ready
   467                          
   468                          st_goto:
   469  2613 20fd05             	jsr jumpline
   470  2616 4cb41c             	jmp goline
   471                          
   472                          st_gosub:
   473  2619 20fd05             	jsr jumpline
   474  261c d402d400           	+PUSH32 d0
   475  2620 202c26             	jsr gosubframe
   476  2623 688500688502       	+POP32 d0
   477  2629 4cb41c             	jmp goline
   478                          
   479                          ; push a GOSUB frame returning to A5
   480                          gosubframe:
   481  262c a90200             	lda #F_GOSUB
   482  262f 4cf022             	jmp fl_pushf
   483                          
   484                          ; make room for a frame on the control stack -> A0
   485                          pushframe:
   486  2632 a03000b7388520c8...	+LDD32 D_CSP, a0
   487  263f 38a520e934008520...	+SUBI32 FRAME, a0
   488  264e 18a5386900088524...	+LEAD D_CSTBOT, a1
   489  265d a522c526d004a520...	+CMP32 a1, a0
   490  2667 900e               	bcc @om
   491  2669 a03000a5209738c8...	+STD32 a0, D_CSP
   492  2676 60                 	rts
   493                          @om:
   494  2677 a901004cc91c       	+ERROR E_OM
   495                          
   496                          st_return:
   497  267d 20e521             	jsr fl_peek			; RETURN value: the end of an FN
   498  2680 f018               	beq @g
   499  2682 c93a00             	cmp #':'
   500  2685 f013               	beq @g
   501  2687 c9a200             	cmp #TK_ELSE
   502  268a f00e               	beq @g
   503  268c 205622             	jsr fl_calltype
   504  268f c90100             	cmp #1
   505  2692 d026               	bne @rg
   506  2694 20dd3b             	jsr eval
   507  2697 4cdd23             	jmp endcall
   508                          @g:
   509  269a 206d22             	jsr fl_csp
   510                          @l:
   511  269d 208d22             	jsr fl_type
   512  26a0 f018               	beq @rg
   513  26a2 c90200             	cmp #F_GOSUB
   514  26a5 f00a               	beq @f
   515  26a7 c90500             	cmp #F_CALL
   516  26aa f00e               	beq @rg
   517  26ac 20a022             	jsr fl_skip
   518  26af 80ec               	bra @l
   519                          @f:
   520  26b1 20c122             	jsr fl_resume
   521  26b4 20b022             	jsr fl_pop
   522  26b7 4c3d1b             	jmp after_stmt
   523                          @rg:
   524  26ba a908004cc91c       	+ERROR E_RG
   525                          
   526                          ; ON expr GOTO/GOSUB line, line, ...
   527                          st_on:
   528  26c0 20e521             	jsr fl_peek
   529  26c3 c9bc00             	cmp #TK_ERROR
   530  26c6 d003               	bne @ne
   531  26c8 4c4559             	jmp st_onerror
   532                          @ne:
   533  26cb 201380             	jsr evalint
   534  26ce a504851ca506851e   	+MOV32 d1, d7			; the choice (only the low long matters if the high is 0)
   535  26d6 a5000502           	+TST32 d0
   536  26da f004               	beq @k
   537  26dc 641c641e           	+CLR32 d7			; way out of range: nothing chosen
   538                          @k:
   539  26e0 20e521             	jsr fl_peek
   540  26e3 8518               	sta d6
   541  26e5 c98800             	cmp #TK_GOTO
   542  26e8 f00b               	beq @ok
   543  26ea c98c00             	cmp #TK_GOSUB
   544  26ed f006               	beq @ok
   545  26ef a900004cc91c       	+ERROR E_SN
   546                          @ok:
   547  26f5 e634d002e636       	+INC32 a5
   548  26fb 64146416           	+CLR32 d5			; the line chosen, if any
   549  26ff 6410               	stz d4				; found one
   550                          @l:
   551  2701 20fd05             	jsr jumpline
   552  2704 a51cd002c61ec61c   	+DEC32 d7
   553  270c a51c051e           	+TST32 d7
   554  2710 d00a               	bne @n
   555  2712 a5008514a5028516   	+MOV32 d0, d5
   556  271a e610               	inc d4
   557                          @n:
   558  271c 20e521             	jsr fl_peek
   559  271f c92c00             	cmp #','
   560  2722 d008               	bne @e
   561  2724 e634d002e636       	+INC32 a5
   562  272a 80d5               	bra @l
   563                          @e:
   564  272c a510               	lda d4
   565  272e f01f               	beq @r
   566  2730 a518               	lda d6
   567  2732 c98c00             	cmp #TK_GOSUB
   568  2735 d00d               	bne @g
   569  2737 d416d414           	+PUSH32 d5
   570  273b 202c26             	jsr gosubframe
   571  273e 688514688516       	+POP32 d5
   572                          @g:
   573  2744 a5148500a5168502   	+MOV32 d5, d0
   574  274c 4cb41c             	jmp goline
   575                          @r:
   576  274f 60                 	rts
   577                          
   578                          ; ---------------------------------------------------------------- IF, ELSE, ENDIF
   579                          
   580                          ; IF cond THEN stmts [ELSE stmts]      on one line
   581                          ; IF cond THEN line [ELSE line]
   582                          ; IF cond GOTO line [ELSE ...]
   583                          ; IF cond THEN                         with nothing after THEN: a block, up to ENDIF,
   584                          ;   ... [ELSE ...] ENDIF               with an optional ELSE on a line of its own
   585                          st_if:
   586  2750 204a80             	jsr evaltruth
   587  2753 a500               	lda d0
   588  2755 0502               	ora d0+2
   589  2757 851c               	sta d7				; not 0 if true
   590  2759 20e521             	jsr fl_peek
   591  275c c98800             	cmp #TK_GOTO
   592  275f f038               	beq @goto
   593  2761 c9c100             	cmp #TK_THEN
   594  2764 f006               	beq @then
   595  2766 a900004cc91c       	+ERROR E_SN
   596                          @then:
   597  276c e634d002e636       	+INC32 a5
   598  2772 20e521             	jsr fl_peek
   599  2775 f032               	beq @block
   600  2777 c98e00             	cmp #TK_REM
   601  277a f02d               	beq @block
   602  277c c9ac00             	cmp #TK_APOS
   603  277f f028               	beq @block
   604  2781 a51c               	lda d7
   605  2783 f03d               	beq @false
   606  2785 200a10             	jsr isjump
   607  2788 9019               	bcc @jl
   608  278a a9ff00             	lda #$ff			; THEN statements
   609  278d a05800e2209738c2...	+STDB D_SLIF
   610  2796 4c141a             	jmp newstmt
   611                          @goto:
   612  2799 e634d002e636       	+INC32 a5
   613  279f a51c               	lda d7
   614  27a1 f01f               	beq @false
   615                          @jl:
   616  27a3 20fd05             	jsr jumpline
   617  27a6 4cb41c             	jmp goline
   618                          @block:
   619  27a9 a51c               	lda d7
   620  27ab f00e               	beq @bfalse
   621  27ad a5348520a5368522   	+MOV32 a5, a0			; true: on to the next line
   622  27b5 206910             	jsr skipeol
   623  27b8 4c7a24             	jmp fl_seta5
   624                          @bfalse:
   625  27bb 6418               	stz d6				; find ELSE or ENDIF
   626  27bd 641a               	stz d6+2
   627  27bf 4c1828             	jmp skipblock
   628                          @false:
   629                          	; find this IF's ELSE on the same line (IFs nested on the line have their own ELSEs)
   630  27c2 a5348520a5368522   	+MOV32 a5, a0
   631  27ca 6404               	stz d1
   632                          @fl:
   633  27cc 20fa21             	jsr fl_tok
   634  27cf b025               	bcs @none
   635  27d1 c98a00             	cmp #TK_IF
   636  27d4 d004               	bne @fe
   637  27d6 e604               	inc d1
   638  27d8 80f2               	bra @fl
   639                          @fe:
   640  27da c9a200             	cmp #TK_ELSE
   641  27dd d0ed               	bne @fl
   642  27df c604               	dec d1
   643  27e1 10e9               	bpl @fl
   644  27e3 a5208534a5228536   	+MOV32 a0, a5			; after the ELSE
   645  27eb 20e521             	jsr fl_peek
   646  27ee 200a10             	jsr isjump
   647  27f1 90b0               	bcc @jl
   648  27f3 4c141a             	jmp newstmt
   649                          @none:
   650  27f6 4c2f1c             	jmp nextline
   651                          
   652                          ; ELSE reached by running: the end of a THEN part
   653                          st_else:
   654  27f9 a05800b73829ff00   	+LDDB D_SLIF
   655  2801 f00e               	beq @block
   656  2803 a05800e220a90097...	+CLRDB D_SLIF
   657  280e 4c2f1c             	jmp nextline
   658                          @block:
   659  2811 a90100             	lda #1				; find ENDIF
   660  2814 8518               	sta d6
   661  2816 641a               	stz d6+2
   662                          	; fall into skipblock
   663                          
   664                          ; skip the rest of an IF block from A5: D6 = 0 to stop after ELSE or ENDIF, 1 for ENDIF only
   665                          skipblock:
   666  2818 203a23             	jsr fl_scan0
   667                          @l:
   668  281b 205623             	jsr fl_nextpk
   669  281e b078               	bcs @if
   670  2820 c98a00             	cmp #TK_IF
   671  2823 f04d               	beq @nif
   672  2825 c9a300             	cmp #TK_ENDIF
   673  2828 f054               	beq @end
   674  282a c9a200             	cmp #TK_ELSE
   675  282d f05d               	beq @else
   676  282f c9bd00             	cmp #TK_ELSEIF
   677  2832 f005               	beq @elseif
   678                          @sk:
   679  2834 202710             	jsr skipstmt
   680  2837 80e2               	bra @l
   681                          @elseif:
   682  2839 a514               	lda d5
   683  283b 0518               	ora d6
   684  283d d045               	bne @sk1
   685                          	; test it: true runs this part, false keeps looking
   686  283f 209e28             	jsr fl_past1
   687  2842 204a80             	jsr evaltruth
   688  2845 a500               	lda d0
   689  2847 0502               	ora d0+2
   690  2849 851c               	sta d7
   691  284b 20e521             	jsr fl_peek
   692  284e c9c100             	cmp #TK_THEN
   693  2851 d006               	bne @et
   694  2853 e634d002e636       	+INC32 a5
   695                          @et:
   696  2859 a05800e220a90097...	+CLRDB D_SLIF
   697  2864 a51c               	lda d7
   698  2866 f003               	beq @ef
   699  2868 4c141a             	jmp newstmt
   700                          @ef:
   701  286b 6418               	stz d6
   702  286d 203a23             	jsr fl_scan0			; (A0 = A5, A1 = the line, D5 = 0, skipstmt)
   703  2870 80a9               	bra @l
   704                          @nif:
   705  2872 20a728             	jsr isblockif
   706  2875 d002               	bne @nb
   707  2877 e614               	inc d5
   708                          @nb:
   709  2879 206910             	jsr skipeol
   710  287c 809d               	bra @l
   711                          @end:
   712  287e c614               	dec d5
   713  2880 1002               	bpl @sk1
   714  2882 800e               	bra @fd				; found: carry on after ENDIF
   715                          @sk1:
   716  2884 e620d002e622       	+INC32 a0
   717  288a 80a8               	bra @sk
   718                          @else:
   719  288c a514               	lda d5
   720  288e 0518               	ora d6
   721  2890 d0f2               	bne @sk1
   722                          @fd:
   723  2892 209e28             	jsr fl_past1
   724  2895 4c141a             	jmp newstmt
   725                          @if:
   726  2898 a912004cc91c       	+ERROR E_IF
   727                          
   728                          ; A5 = A0 + 1, D_CURLIN = A1, not in a one line IF
   729                          fl_past1:
   730  289e e620d002e622       	+INC32 a0
   731  28a4 4c7323             	jmp fl_go
   732                          
   733                          ; is the IF at A0 the start of a block (nothing after its THEN)? Z set if so. keeps A0
   734                          isblockif:
   735  28a7 a5208528a522852a   	+MOV32 a0, a2
   736                          @l:
   737  28af 20fa21             	jsr fl_tok
   738  28b2 b019               	bcs @no
   739  28b4 c9c100             	cmp #TK_THEN
   740  28b7 d0f6               	bne @l
   741                          @s:
   742  28b9 20ee21             	jsr fl_getb
   743  28bc f014               	beq @yes
   744  28be c92000             	cmp #' '
   745  28c1 f0f6               	beq @s
   746  28c3 c98e00             	cmp #TK_REM
   747  28c6 f00a               	beq @yes
   748  28c8 c9ac00             	cmp #TK_APOS
   749  28cb f005               	beq @yes
   750                          @no:
   751  28cd a20100             	ldx #1
   752  28d0 8003               	bra @r
   753                          @yes:
   754  28d2 a20000             	ldx #0
   755                          @r:
   756  28d5 a5288520a52a8522   	+MOV32 a2, a0
   757  28dd 6402               	stz d0+2
   758  28df 8600               	stx d0
   759  28e1 8a                 	txa
   760  28e2 60                 	rts
   761                          
   762                          st_endif:
   763                          st_endsw:
   764  28e3 60                 	rts
   765                          
   766                          ; ---------------------------------------------------------------- WHILE, REPEAT
   767                          
   768                          st_while:
   769  28e4 204a80             	jsr evaltruth
   770  28e7 a500               	lda d0
   771  28e9 0502               	ora d0+2
   772  28eb f01f               	beq @skip
   773                          	; true: push a frame that comes back to this WHILE, unless it's already there
   774  28ed 203c29             	jsr fl_topwh
   775  28f0 f019               	beq @r
   776  28f2 a90300             	lda #F_WHILE
   777  28f5 20f022             	jsr fl_pushf
   778  28f8 a02c00b7388540c8...	+LDD32 D_STMT, t0
   779  2905 a00c00             	ldy #FR_TEXT
   780  2908 4c2922             	jmp fl_st0
   781                          @r:
   782  290b 60                 	rts
   783                          @skip:
   784                          	; false: drop this WHILE's frame if it's on top, then go past the matching WEND
   785  290c 203c29             	jsr fl_topwh
   786  290f d003               	bne @s
   787  2911 20b022             	jsr fl_pop
   788                          @s:
   789  2914 203a23             	jsr fl_scan0
   790                          @l:
   791  2917 205623             	jsr fl_nextpk
   792  291a b01a               	bcs @wh
   793  291c c99a00             	cmp #TK_WHILE
   794  291f d004               	bne @w
   795  2921 e614               	inc d5
   796  2923 800c               	bra @n
   797                          @w:
   798  2925 c99b00             	cmp #TK_WEND
   799  2928 d007               	bne @n
   800  292a c614               	dec d5
   801  292c 1003               	bpl @n
   802  292e 4c6723             	jmp fl_past
   803                          @n:
   804  2931 202710             	jsr skipstmt
   805  2934 80e1               	bra @l
   806                          @wh:
   807  2936 a911004cc91c       	+ERROR E_WH
   808                          
   809                          ; Z set if the frame on top of the control stack (A0) is this WHILE's (FR_TEXT = D_STMT)
   810                          fl_topwh:
   811  293c 208a22             	jsr fl_toptype
   812  293f c90300             	cmp #F_WHILE
   813  2942 d01c               	bne @r
   814  2944 a02c00b7388540c8...	+LDD32 D_STMT, t0
   815  2951 a00c00             	ldy #FR_TEXT
   816  2954 b720               	lda [a0],y
   817  2956 c540               	cmp t0
   818  2958 d006               	bne @r
   819  295a c8                 	iny
   820  295b c8                 	iny
   821  295c b720               	lda [a0],y
   822  295e c542               	cmp t0+2
   823                          @r:
   824  2960 60                 	rts
   825                          
   826                          ; WEND: back to the WHILE, which tests again
   827                          st_wend:
   828  2961 208a22             	jsr fl_toptype
   829  2964 c90300             	cmp #F_WHILE
   830  2967 d006               	bne @ww
   831  2969 20c122             	jsr fl_resume
   832  296c 4c141a             	jmp newstmt
   833                          @ww:
   834  296f a90f004cc91c       	+ERROR E_WW
   835                          
   836                          st_repeat:
   837  2975 a90400             	lda #F_REPEAT
   838  2978 4cf022             	jmp fl_pushf
   839                          
   840                          st_until:
   841  297b 208a22             	jsr fl_toptype
   842  297e c90400             	cmp #F_REPEAT
   843  2981 d01f               	bne @ur
   844  2983 204a80             	jsr evaltruth
   845  2986 a03000b7388520c8...	+LDD32 D_CSP, a0
   846  2993 a500               	lda d0
   847  2995 0502               	ora d0+2
   848  2997 f003               	beq @again
   849  2999 4cb022             	jmp fl_pop
   850                          @again:
   851  299c 20c122             	jsr fl_resume
   852  299f 4c141a             	jmp newstmt
   853                          @ur:
   854  29a2 a910004cc91c       	+ERROR E_UR
   855                          
   856                          ; ---------------------------------------------------------------- SWITCH
   857                          
   858                          ; SWITCH expr
   859                          ; CASE value [, value ...]     (statements for the case; the next CASE/DEFAULT ends them)
   860                          ; DEFAULT                      (statements when no CASE matches)
   861                          ; ENDSWITCH
   862                          st_switch:
   863  29a8 20dd3b             	jsr eval
   864  29ab a28000             	ldx #D_VA
   865  29ae a0c000             	ldy #D_SWVAL
   866  29b1 204122             	jsr fl_cpv
   867  29b4 a05000a900009738...	+CLRD32 D_SWDEFP
   868  29c0 203a23             	jsr fl_scan0
   869                          @l:
   870  29c3 205623             	jsr fl_nextpk
   871  29c6 9006               	bcc @c
   872  29c8 a913004cc91c       	+ERROR E_SW
   873                          @c:
   874  29ce c99e00             	cmp #TK_SWITCH
   875  29d1 f018               	beq @nest
   876  29d3 c9a100             	cmp #TK_ENDSWITCH
   877  29d6 f017               	beq @endsw
   878  29d8 a614               	ldx d5
   879  29da d00a               	bne @n
   880  29dc c9a000             	cmp #TK_DEFAULT
   881  29df f04c               	beq @def
   882  29e1 c99f00             	cmp #TK_CASE
   883  29e4 f07c               	beq @case
   884                          @n:
   885  29e6 202710             	jsr skipstmt
   886  29e9 80d8               	bra @l
   887                          @nest:
   888  29eb e614               	inc d5
   889  29ed 80f7               	bra @n
   890                          @endsw:
   891  29ef c614               	dec d5
   892  29f1 1032               	bpl @n1
   893                          	; no CASE matched
   894  29f3 a05000b7388540c8...	+LDD32 D_SWDEFP, t0
   895  2a00 0540               	ora t0
   896  2a02 f01b               	beq @past
   897  2a04 a5408520a5428522   	+MOV32 t0, a0
   898  2a0c a05400b7388524c8...	+LDD32 D_SWDEFL, a1
   899  2a19 207323             	jsr fl_go
   900  2a1c 4c141a             	jmp newstmt
   901                          @past:
   902  2a1f 209e28             	jsr fl_past1
   903  2a22 4c141a             	jmp newstmt
   904                          @n1:
   905  2a25 e620d002e622       	+INC32 a0
   906  2a2b 80b9               	bra @n
   907                          @def:
   908  2a2d a05000b738c8c817...	+TSTD32 D_SWDEFP
   909  2a36 d0ed               	bne @n1
   910  2a38 a5208540a5228542   	+MOV32 a0, t0
   911  2a40 e640d002e642       	+INC32 t0
   912  2a46 a05000a5409738c8...	+STD32 t0, D_SWDEFP
   913  2a53 a05400a5249738c8...	+STD32 a1, D_SWDEFL
   914  2a60 80c3               	bra @n1
   915                          @case:
   916  2a62 a5208534a5228536   	+MOV32 a0, a5
   917  2a6a e634d002e636       	+INC32 a5
   918  2a70 a02800a5249738c8...	+STD32 a1, D_CURLIN		; for errors in the values
   919                          @cl:
   920  2a7d 20dd3b             	jsr eval
   921  2a80 a2c000             	ldx #D_SWVAL
   922  2a83 a09000             	ldy #D_VB
   923  2a86 204122             	jsr fl_cpv
   924  2a89 a91100             	lda #OP_EQ
   925  2a8c 8500               	sta d0
   926  2a8e 6402               	stz d0+2
   927  2a90 20c03f             	jsr binop
   928  2a93 a08800b738c8c817...	+TSTD32 D_VA+8
   929  2a9c d02a               	bne @match
   930  2a9e 20e521             	jsr fl_peek
   931  2aa1 c92c00             	cmp #','
   932  2aa4 d008               	bne @cn
   933  2aa6 e634d002e636       	+INC32 a5
   934  2aac 80cf               	bra @cl
   935                          @cn:
   936  2aae a5348520a5368522   	+MOV32 a5, a0
   937  2ab6 a02800b7388524c8...	+LDD32 D_CURLIN, a1
   938  2ac3 6414               	stz d5
   939  2ac5 821eff             	brl @n
   940                          @match:
   941  2ac8 a5348520a5368522   	+MOV32 a5, a0
   942  2ad0 202710             	jsr skipstmt			; past the rest of the values
   943  2ad3 a5208534a5228536   	+MOV32 a0, a5
   944  2adb a05800e220a90097...	+CLRDB D_SLIF
   945  2ae6 4c141a             	jmp newstmt
   946                          
   947                          ; CASE or DEFAULT reached by running: the end of a case. Go past ENDSWITCH
   948                          st_case:
   949  2ae9 203a23             	jsr fl_scan0
   950                          @l:
   951  2aec 205623             	jsr fl_nextpk
   952  2aef b01a               	bcs @sw
   953  2af1 c99e00             	cmp #TK_SWITCH
   954  2af4 d004               	bne @e
   955  2af6 e614               	inc d5
   956  2af8 800c               	bra @n
   957                          @e:
   958  2afa c9a100             	cmp #TK_ENDSWITCH
   959  2afd d007               	bne @n
   960  2aff c614               	dec d5
   961  2b01 1003               	bpl @n
   962  2b03 4c6723             	jmp fl_past
   963                          @n:
   964  2b06 202710             	jsr skipstmt
   965  2b09 80e1               	bra @l
   966                          @sw:
   967  2b0b a913004cc91c       	+ERROR E_SW
   968                          
   969                          ; ---------------------------------------------------------------- FOR, NEXT
   970                          
   971                          st_for:
   972  2b11 205835             	jsr getname
   973  2b14 a73429ff00         	+GETC a5
   974  2b19 c92800             	cmp #'('
   975  2b1c f04e               	beq @sn
   976  2b1e a51c               	lda d7
   977  2b20 c90400             	cmp #K_STR
   978  2b23 d006               	bne @nt
   979  2b25 a903004cc91c       	+ERROR E_TM
   980                          @nt:
   981  2b2b 200837             	jsr scalar			; -> A1
   982  2b2e a04800a5249738c8...	+STD32 a1, D_FORVAR
   983  2b3b a51c               	lda d7
   984  2b3d a05c009738         	+STD D_FORKIND
   985  2b42 a93d00850020c70f   	+EXPECT '='
   986  2b4a 20f17f             	jsr evalnum
   987  2b4d a04800b7388524c8...	+LDD32 D_FORVAR, a1
   988  2b5a a05c00b738         	+LDD D_FORKIND
   989  2b5f 851c               	sta d7
   990  2b61 20e03a             	jsr assign
   991  2b64 20e521             	jsr fl_peek
   992  2b67 c9c200             	cmp #TK_TO
   993  2b6a f006               	beq @to
   994                          @sn:
   995  2b6c a900004cc91c       	+ERROR E_SN
   996                          @to:
   997  2b72 e634d002e636       	+INC32 a5
   998  2b78 20f17f             	jsr evalnum
   999  2b7b 20322c             	jsr forconv
  1000  2b7e a28000             	ldx #D_VA
  1001  2b81 a0d000             	ldy #D_FORLIM
  1002  2b84 204122             	jsr fl_cpv
  1003  2b87 20e521             	jsr fl_peek
  1004  2b8a c9c300             	cmp #TK_STEP
  1005  2b8d d00b               	bne @one
  1006  2b8f e634d002e636       	+INC32 a5
  1007  2b95 20f17f             	jsr evalnum
  1008  2b98 8028               	bra @st
  1009                          @one:
  1010  2b9a a90100             	lda #T_INT
  1011  2b9d a080009738         	+STD D_VA
  1012  2ba2 a08400a900009738...	+CLRD32 D_VA+4
  1013  2bae a08800a900009738...	+CLRD32 D_VA+8
  1014  2bba a90100             	lda #1
  1015  2bbd a088009738         	+STD D_VA+8
  1016                          @st:
  1017  2bc2 20322c             	jsr forconv
  1018  2bc5 a28000             	ldx #D_VA
  1019  2bc8 a0e000             	ldy #D_FORSTEP
  1020  2bcb 204122             	jsr fl_cpv
  1021                          	; a FOR for the same variable that's still on the stack goes, with everything above it
  1022  2bce 206d22             	jsr fl_csp
  1023  2bd1 a04800b738851cc8...	+LDD32 D_FORVAR, d7
  1024                          @fl:
  1025  2bde 208d22             	jsr fl_type
  1026  2be1 f019               	beq @push
  1027  2be3 c90500             	cmp #F_CALL
  1028  2be6 f014               	beq @push
  1029  2be8 c90100             	cmp #F_FOR
  1030  2beb d00a               	bne @fn
  1031  2bed 202a23             	jsr fl_isvar
  1032  2bf0 d005               	bne @fn
  1033  2bf2 20b022             	jsr fl_pop
  1034  2bf5 8005               	bra @push
  1035                          @fn:
  1036  2bf7 20a022             	jsr fl_skip
  1037  2bfa 80e2               	bra @fl
  1038                          @push:
  1039  2bfc a90100             	lda #F_FOR
  1040  2bff 20f022             	jsr fl_pushf
  1041  2c02 a05c00b738         	+LDD D_FORKIND
  1042  2c07 a00200             	ldy #FR_KIND
  1043  2c0a 9720               	sta [a0],y
  1044  2c0c a04800b7388540c8...	+LDD32 D_FORVAR, t0
  1045  2c19 a00400             	ldy #FR_VAR
  1046  2c1c 202922             	jsr fl_st0
  1047  2c1f 38                 	sec				; limit and step (they're next to each other)
  1048  2c20 a520               	lda a0
  1049  2c22 e538               	sbc a6
  1050  2c24 18                 	clc
  1051  2c25 691000             	adc #FR_LIMIT
  1052  2c28 a8                 	tay
  1053  2c29 a2d000             	ldx #D_FORLIM
  1054  2c2c a91000             	lda #16
  1055  2c2f 4c4422             	jmp fl_cpn
  1056                          
  1057                          ; the FOR limit or step in VA to the type of the loop variable
  1058                          forconv:
  1059  2c32 18a5386980008520...	+LEAD D_VA, a0
  1060  2c41 a05c00b738         	+LDD D_FORKIND
  1061  2c46 c90300             	cmp #K_FLT
  1062  2c49 d003               	bne @i
  1063  2c4b 4c3575             	jmp toflt
  1064                          @i:
  1065  2c4e 4cdd74             	jmp toint
  1066                          
  1067                          st_next:
  1068  2c51 641c641e           	+CLR32 d7			; variable address, 0 = any
  1069  2c55 20e521             	jsr fl_peek
  1070  2c58 20e20f             	jsr isalpha
  1071  2c5b b017               	bcs @find
  1072  2c5d 205835             	jsr getname
  1073  2c60 203536             	jsr findvar
  1074  2c63 a5200522           	+TST32 a0
  1075  2c67 f034               	beq @nf
  1076  2c69 20e336             	jsr vardata
  1077  2c6c a524851ca526851e   	+MOV32 a1, d7
  1078                          @find:
  1079  2c74 206d22             	jsr fl_csp
  1080                          @l:
  1081  2c77 208d22             	jsr fl_type
  1082  2c7a f021               	beq @nf
  1083  2c7c c90100             	cmp #F_FOR
  1084  2c7f d00b               	bne @skip
  1085  2c81 a51c051e           	+TST32 d7
  1086  2c85 f01c               	beq @found
  1087  2c87 202a23             	jsr fl_isvar
  1088  2c8a f017               	beq @found
  1089                          @skip:
  1090  2c8c a720               	lda [a0]
  1091  2c8e c90200             	cmp #F_GOSUB
  1092  2c91 f00a               	beq @nf
  1093  2c93 c90500             	cmp #F_CALL
  1094  2c96 f005               	beq @nf
  1095  2c98 20a022             	jsr fl_skip
  1096  2c9b 80da               	bra @l
  1097                          @nf:
  1098  2c9d a907004cc91c       	+ERROR E_NF
  1099                          @found:
  1100  2ca3 a03000a5209738c8...	+STD32 a0, D_CSP
  1101  2cb0 a5208528a522852a   	+MOV32 a0, a2			; the frame
  1102  2cb8 a00400             	ldy #FR_VAR
  1103  2cbb a22400             	ldx #a1
  1104  2cbe 203422             	jsr fl_ldl
  1105  2cc1 a00200             	ldy #FR_KIND
  1106  2cc4 b728               	lda [a2],y
  1107  2cc6 c90300             	cmp #K_FLT
  1108  2cc9 d003               	bne @int
  1109  2ccb 4c562d             	jmp @flt
  1110                          @int:
  1111                          	; integer: var += step, compare with the limit
  1112  2cce c90100             	cmp #K_INT
  1113  2cd1 d010               	bne @long
  1114  2cd3 a724               	lda [a1]
  1115  2cd5 8504               	sta d1
  1116  2cd7 a00200             	ldy #2
  1117  2cda b724               	lda [a1],y
  1118  2cdc 8506               	sta d1+2
  1119  2cde 20242e             	jsr fl_sx
  1120  2ce1 800f               	bra @ia
  1121                          @long:
  1122  2ce3 a00000             	ldy #0
  1123  2ce6 a20000             	ldx #d0
  1124  2ce9 20312e             	jsr fl_lda1
  1125  2cec a20400             	ldx #d1
  1126  2cef 20312e             	jsr fl_lda1
  1127                          @ia:
  1128  2cf2 18                 	clc
  1129  2cf3 a02800             	ldy #FR_STEP+8
  1130  2cf6 a504               	lda d1
  1131  2cf8 7728               	adc [a2],y
  1132  2cfa 8504               	sta d1
  1133  2cfc c8                 	iny
  1134  2cfd c8                 	iny
  1135  2cfe a506               	lda d1+2
  1136  2d00 7728               	adc [a2],y
  1137  2d02 8506               	sta d1+2
  1138  2d04 a02400             	ldy #FR_STEP+4
  1139  2d07 a500               	lda d0
  1140  2d09 7728               	adc [a2],y
  1141  2d0b 8500               	sta d0
  1142  2d0d c8                 	iny
  1143  2d0e c8                 	iny
  1144  2d0f a502               	lda d0+2
  1145  2d11 7728               	adc [a2],y
  1146  2d13 8502               	sta d0+2
  1147  2d15 a00200             	ldy #FR_KIND
  1148  2d18 b728               	lda [a2],y
  1149  2d1a c90100             	cmp #K_INT
  1150  2d1d d010               	bne @sl
  1151  2d1f a504               	lda d1
  1152  2d21 8724               	sta [a1]
  1153  2d23 a00200             	ldy #2
  1154  2d26 a506               	lda d1+2
  1155  2d28 9724               	sta [a1],y
  1156  2d2a 20242e             	jsr fl_sx			; compare the 32 bit value, sign extended
  1157  2d2d 800f               	bra @ic
  1158                          @sl:
  1159  2d2f a00000             	ldy #0
  1160  2d32 a20000             	ldx #d0
  1161  2d35 203e2e             	jsr fl_sta1
  1162  2d38 a20400             	ldx #d1
  1163  2d3b 203e2e             	jsr fl_sta1
  1164                          @ic:
  1165  2d3e a01400             	ldy #FR_LIMIT+4
  1166  2d41 a20800             	ldx #d2
  1167  2d44 203422             	jsr fl_ldl
  1168  2d47 a20c00             	ldx #d3
  1169  2d4a 203422             	jsr fl_ldl
  1170  2d4d 207875             	jsr cmp64			; D4 = 1 equal, 2 less, 4 greater (var vs limit)
  1171  2d50 a02600             	ldy #FR_STEP+6			; the sign of the step
  1172  2d53 829700             	brl @test
  1173                          @flt:
  1174  2d56 a5248520a5268522   	+MOV32 a1, a0
  1175  2d5e a9e0fc852ca91b00...	+LDI32 FPACC, a3
  1176  2d68 200d74             	jsr fcopy
  1177  2d6b a5288520a52a8522   	+MOV32 a2, a0
  1178  2d73 18a5206924008520...	+ADDI32 FR_STEP+4, a0
  1179  2d82 a9f0fc852ca91b00...	+LDI32 FPARG, a3
  1180  2d8c 200d74             	jsr fcopy
  1181  2d8f e220               	+A8
  1182  2d91 a920               	lda #X
  1183  2d93 8f44fc1b           	sta FP_ADD
  1184  2d97 c220               	+A16
  1185  2d99 207f74             	jsr fcheck
  1186  2d9c a9e0fc8520a91b00...	+LDI32 FPACC, a0
  1187  2da6 a524852ca526852e   	+MOV32 a1, a3
  1188  2dae 200d74             	jsr fcopy
  1189  2db1 a5288520a52a8522   	+MOV32 a2, a0
  1190  2db9 18a5206914008520...	+ADDI32 FR_LIMIT+4, a0
  1191  2dc8 a9f0fc852ca91b00...	+LDI32 FPARG, a3
  1192  2dd2 200d74             	jsr fcopy
  1193  2dd5 e220               	+A8
  1194  2dd7 a920               	lda #X
  1195  2dd9 8f4ffc1b           	sta FP_CMP
  1196  2ddd afbffc1b           	lda FPCOND
  1197  2de1 c220               	+A16
  1198  2de3 29ff00             	and #$00ff
  1199  2de6 8510               	sta d4
  1200  2de8 6412               	stz d4+2
  1201  2dea a02c00             	ldy #FR_STEP+12			; the sign of the step (the byte at +13)
  1202                          @test:
  1203  2ded b728               	lda [a2],y
  1204  2def 3007               	bmi @neg
  1205  2df1 a510               	lda d4
  1206  2df3 290300             	and #3				; step >= 0: go on while var <= limit
  1207  2df6 8005               	bra @t
  1208                          @neg:
  1209  2df8 a510               	lda d4
  1210  2dfa 290500             	and #5				; step < 0: go on while var >= limit
  1211                          @t:
  1212  2dfd aa                 	tax
  1213  2dfe a5288520a52a8522   	+MOV32 a2, a0
  1214  2e06 8a                 	txa
  1215  2e07 f006               	beq @done
  1216  2e09 20c122             	jsr fl_resume
  1217  2e0c 4c141a             	jmp newstmt
  1218                          @done:
  1219  2e0f 20b022             	jsr fl_pop
  1220  2e12 20e521             	jsr fl_peek
  1221  2e15 c92c00             	cmp #','
  1222  2e18 d009               	bne @r
  1223  2e1a e634d002e636       	+INC32 a5
  1224  2e20 4c512c             	jmp st_next
  1225                          @r:
  1226  2e23 60                 	rts
  1227                          
  1228                          ; D0 = the sign of D1, extended
  1229                          fl_sx:
  1230  2e24 a20000             	ldx #0
  1231  2e27 a506               	lda d1+2
  1232  2e29 1001               	bpl @p
  1233  2e2b ca                 	dex
  1234                          @p:
  1235  2e2c 8600               	stx d0
  1236  2e2e 8602               	stx d0+2
  1237  2e30 60                 	rts
  1238                          
  1239                          ; the long at [A1],Y to the pseudo register at X (fl_lda1), or back (fl_sta1). Y + 4
  1240                          fl_lda1:
  1241  2e31 b724               	lda [a1],y
  1242  2e33 9500               	sta 0,x
  1243  2e35 c8                 	iny
  1244  2e36 c8                 	iny
  1245  2e37 b724               	lda [a1],y
  1246  2e39 9502               	sta 2,x
  1247  2e3b c8                 	iny
  1248  2e3c c8                 	iny
  1249  2e3d 60                 	rts
  1250                          fl_sta1:
  1251  2e3e b500               	lda 0,x
  1252  2e40 9724               	sta [a1],y
  1253  2e42 c8                 	iny
  1254  2e43 c8                 	iny
  1255  2e44 b502               	lda 2,x
  1256  2e46 9724               	sta [a1],y
  1257  2e48 c8                 	iny
  1258  2e49 c8                 	iny
  1259  2e4a 60                 	rts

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
    11  2e4b 204539             	jsr target			; -> A1, D7
    12  2e4e d426d424           	+PUSH32 a1
    13  2e52 d41c               	pei (d7)
    14  2e54 a93d00850020c70f   	+EXPECT '='
    15  2e5c 20dd3b             	jsr eval
    16  2e5f 68                 	pla
    17  2e60 851c               	sta d7
    18  2e62 688524688526       	+POP32 a1
    19  2e68 4ce03a             	jmp assign
    20                          
    21                          ; PRINT [#n,] items: to file n if there's a #n (D_FOUT, for putc), else to the screen
    22                          st_print:
    23  2e6b 20d78c             	jsr pfile
    24  2e6e 20d22f             	jsr io_peek
    25  2e71 c9cb00             	cmp #TK_USING
    26  2e74 d005               	bne @p
    27  2e76 20745a             	jsr st_using
    28  2e79 800f               	bra @r
    29                          @p:
    30  2e7b 641c               	stz d7				; 1: the last item was ; or , (no new line)
    31  2e7d 641e               	stz d7+2
    32  2e7f 8015               	bra @l
    33                          @end:
    34  2e81 a51c051e           	+TST32 d7
    35  2e85 d003               	bne @r
    36  2e87 20fc0d             	jsr crlf
    37                          @r:
    38  2e8a a0f807e220a90097...	+CLRDB D_FOUT			; output back on the screen
    39  2e95 60                 	rts
    40                          @l:
    41  2e96 20d22f             	jsr io_peek
    42  2e99 f0e6               	beq @end
    43  2e9b c93a00             	cmp #':'
    44  2e9e f0e1               	beq @end
    45  2ea0 c9a200             	cmp #TK_ELSE
    46  2ea3 f0dc               	beq @end
    47  2ea5 a20100             	ldx #1
    48  2ea8 861c               	stx d7
    49  2eaa 641e               	stz d7+2
    50  2eac c93b00             	cmp #';'
    51  2eaf d008               	bne @c
    52  2eb1 e634d002e636       	+INC32 a5
    53  2eb7 80dd               	bra @l
    54                          @c:
    55  2eb9 c92c00             	cmp #','
    56  2ebc d04a               	bne @t
    57  2ebe e634d002e636       	+INC32 a5
    58  2ec4 a0f807b73829ff00   	+LDDB D_FOUT
    59  2ecc d019               	bne @fz
    60                          @z:
    61  2ece 20010e             	jsr space			; to the next 14 column zone
    62  2ed1 af14fc1b           	lda IO_CON_CURSORH
    63  2ed5 29ff00             	and #$00ff
    64                          @m:
    65  2ed8 c90e00             	cmp #14
    66  2edb 9005               	bcc @mz
    67  2edd e90e00             	sbc #14
    68  2ee0 80f6               	bra @m
    69                          @mz:
    70  2ee2 aa                 	tax
    71  2ee3 d0e9               	bne @z
    72  2ee5 80af               	bra @l
    73                          @fz:
    74  2ee7 20148d             	jsr outcol			; a file: 14 - column MOD 14 spaces
    75  2eea a500               	lda d0
    76                          @fm:
    77  2eec c90e00             	cmp #14
    78  2eef 9005               	bcc @fmz
    79  2ef1 e90e00             	sbc #14
    80  2ef4 80f6               	bra @fm
    81                          @fmz:
    82  2ef6 49ffff             	eor #$ffff
    83  2ef9 38                 	sec
    84  2efa 690e00             	adc #14
    85  2efd 8504               	sta d1
    86                          @fzl:
    87  2eff 20010e             	jsr space
    88  2f02 c604               	dec d1
    89  2f04 d0f9               	bne @fzl
    90  2f06 808e               	bra @l
    91                          @t:
    92  2f08 c9c900             	cmp #TK_TAB
    93  2f0b d017               	bne @s
    94  2f0d e634d002e636       	+INC32 a5
    95  2f13 20642f             	jsr parenbytep			; TAB(0) is the first column
    96                          @tl:
    97  2f16 20148d             	jsr outcol
    98  2f19 a500               	lda d0
    99  2f1b c504               	cmp d1
   100  2f1d b021               	bcs @gl
   101  2f1f 20010e             	jsr space
   102  2f22 80f2               	bra @tl
   103                          @s:
   104  2f24 c9ca00             	cmp #TK_SPC
   105  2f27 d01a               	bne @e
   106  2f29 e634d002e636       	+INC32 a5
   107  2f2f 20642f             	jsr parenbytep
   108                          @sl:
   109  2f32 a504               	lda d1
   110  2f34 29ff00             	and #$00ff
   111  2f37 f007               	beq @gl
   112  2f39 20010e             	jsr space
   113  2f3c c604               	dec d1
   114  2f3e 80f2               	bra @sl
   115                          @gl:
   116  2f40 8253ff             	brl @l
   117                          @e:
   118  2f43 206c2f             	jsr evalp
   119  2f46 20952f             	jsr printva
   120  2f49 641c               	stz d7
   121  2f4b 641e               	stz d7+2
   122  2f4d 8246ff             	brl @l
   123                          
   124                          ; ( byte expression ) -> D1
   125                          parenbyte:
   126  2f50 a92800850020c70f   	+EXPECT '('
   127  2f58 203280             	jsr evalbyte
   128  2f5b a92900850020c70f   	+EXPECT ')'
   129  2f63 60                 	rts
   130                          
   131                          ; parenbyte while printing to a file: as evalp
   132                          parenbytep:
   133  2f64 207d2f             	jsr io_fsave
   134  2f67 20502f             	jsr parenbyte
   135  2f6a 8006               	bra io_frest
   136                          
   137                          ; eval while printing (PRINT, WRITE): the expression could call a function that prints
   138                          ; (to the screen or another file), so D_FOUT is 0 while it runs and put back after it
   139                          evalp:
   140  2f6c 207d2f             	jsr io_fsave
   141  2f6f 20dd3b             	jsr eval
   142                          	; fall into io_frest
   143                          
   144                          ; (branch here) D_FOUT = what io_fsave kept on the stack, then return
   145                          io_frest:
   146  2f72 68                 	pla
   147  2f73 a0f807e2209738c2...	+STDB D_FOUT
   148  2f7c 60                 	rts
   149                          
   150                          ; D_FOUT on the stack (under the return address: the caller pulls it with io_frest), then 0
   151                          io_fsave:
   152  2f7d a0f807b73829ff00   	+LDDB D_FOUT
   153  2f85 aa                 	tax
   154  2f86 68                 	pla
   155  2f87 da                 	phx
   156  2f88 48                 	pha
   157  2f89 a0f807e220a90097...	+CLRDB D_FOUT
   158  2f94 60                 	rts
   159                          
   160                          ; print VA: strings as they are, numbers with a space (or -) in front and a space after
   161                          printva:
   162  2f95 a08000b738         	+LDD D_VA
   163  2f9a c90300             	cmp #T_STR
   164  2f9d d01d               	bne @n
   165  2f9f a08400b7388520c8...	+LDD32 D_VA+4, a0
   166  2fac a08800b7388504c8...	+LDD32 D_VA+8, d1
   167  2fb9 4c930e             	jmp putn
   168                          @n:
   169  2fbc 20f577             	jsr numtext			; -> A0
   170  2fbf a720               	lda [a0]
   171  2fc1 29ff00             	and #$00ff
   172  2fc4 c92d00             	cmp #'-'
   173  2fc7 f003               	beq @p
   174  2fc9 20010e             	jsr space
   175                          @p:
   176  2fcc 20480e             	jsr puts
   177  2fcf 4c010e             	jmp space
   178                          
   179                          ; peek, -> A = the character (high byte 0), Z set at the end of the line
   180                          io_peek:
   181  2fd2 20b60f             	jsr peek
   182  2fd5 a500               	lda d0
   183  2fd7 29ff00             	and #$00ff
   184  2fda 60                 	rts
   185                          
   186                          ; peeka0 (skip spaces at A0) for the text at A3: A0 = A3 first
   187                          io_pka3:
   188  2fdb a52c8520a52e8522   	+MOV32 a3, a0
   189                          ; skip spaces at A0 -> A = the next byte (high byte 0), Z set if it's 0. keeps all but A0
   190                          io_pka0:
   191  2fe3 a720               	lda [a0]
   192  2fe5 29ff00             	and #$00ff
   193  2fe8 c92000             	cmp #' '
   194  2feb d008               	bne @r
   195  2fed e620d002e622       	+INC32 a0
   196  2ff3 80ee               	bra io_pka0
   197                          @r:
   198  2ff5 29ff00             	and #$00ff			; Z
   199  2ff8 60                 	rts
   200                          
   201                          ; ---------------------------------------------------------------- INPUT, LINE INPUT
   202                          
   203                          ; an optional "prompt" followed by ; or , : print it. carry set if it ended with a comma
   204                          io_prompt:
   205  2ff9 20d22f             	jsr io_peek
   206  2ffc c92200             	cmp #'"'
   207  2fff d01e               	bne @n
   208  3001 20dd3b             	jsr eval			; the prompt
   209  3004 20952f             	jsr printva
   210  3007 20d22f             	jsr io_peek
   211  300a c92c00             	cmp #','
   212  300d d008               	bne @s
   213  300f e634d002e636       	+INC32 a5
   214  3015 38                 	sec
   215  3016 60                 	rts
   216                          @s:
   217  3017 a93b00850020c70f   	+EXPECT ';'
   218                          @n:
   219  301f 18                 	clc
   220  3020 60                 	rts
   221                          
   222                          ; Ctrl-Z in INPUT / LINE INPUT
   223                          io_brk:
   224  3021 a02c00b7388534c8...	+LDD32 D_STMT, a5
   225  302e 4c7d21             	jmp do_break
   226                          
   227                          st_input:
   228  3031 20d22f             	jsr io_peek
   229  3034 c92300             	cmp #'#'
   230  3037 d003               	bne @nf
   231  3039 4c6193             	jmp st_finput
   232                          @nf:
   233  303c a04c00a5349738c8...	+STD32 a5, D_INSAVE
   234                          @again:
   235  3049 20f92f             	jsr io_prompt
   236  304c b006               	bcs @read
   237  304e 20190e             	jsr pstr
   238  3051 3f2000             	!tx "? ",0
   239                          @read:
   240  3054 d436d434           	+PUSH32 a5
   241  3058 20150f             	jsr inputline
   242  305b a500               	lda d0
   243  305d 30c2               	bmi io_brk
   244  305f 688534688536       	+POP32 a5
   245  3065 a520852ca522852e   	+MOV32 a0, a3			; the typed line
   246                          @var:
   247  306d d42ed42c           	+PUSH32 a3
   248  3071 204539             	jsr target			; -> A1, D7
   249  3074 68852c68852e       	+POP32 a3
   250  307a a52c8520a52e8522   	+MOV32 a3, a0
   251  3082 203f31             	jsr field			; -> A0 = text, D1 = length, A3 after the field (keeps A1, D7)
   252  3085 20ea30             	jsr io_val
   253  3088 d03b               	bne @redo
   254  308a d42ed42c           	+PUSH32 a3
   255  308e 20e03a             	jsr assign
   256  3091 68852c68852e       	+POP32 a3
   257  3097 20d22f             	jsr io_peek
   258  309a c92c00             	cmp #','
   259  309d d00d               	bne @done
   260  309f e634d002e636       	+INC32 a5
   261  30a5 20db2f             	jsr io_pka3
   262  30a8 f01b               	beq @redo			; not enough typed
   263  30aa 80c1               	bra @var
   264                          @done:
   265  30ac 20db2f             	jsr io_pka3
   266  30af f013               	beq @r
   267  30b1 20190e             	jsr pstr
   268  30b4 3f45787472612069...	!tx "?Extra ignored",13,0
   269                          @r:
   270  30c4 60                 	rts
   271                          @redo:
   272  30c5 20190e             	jsr pstr
   273  30c8 3f5265646f206672...	!tx "?Redo from start",13,0
   274  30da a04c00b7388534c8...	+LDD32 D_INSAVE, a5
   275  30e7 825fff             	brl @again
   276                          
   277                          ; the text at A0 (length D1) into VA for a variable of kind D7: a string as it is, or a
   278                          ; number (strnum). Z set if fine, clear if the text isn't a number. keeps A1, A3, D7
   279                          io_val:
   280  30ea a51c               	lda d7
   281  30ec c90400             	cmp #K_STR
   282  30ef f029               	beq io_vstr
   283  30f1 a5048500a5068502   	+MOV32 d1, d0
   284  30f9 d426d424           	+PUSH32 a1
   285  30fd d42ed42c           	+PUSH32 a3
   286  3101 d41c               	pei (d7)
   287  3103 209d7a             	jsr strnum
   288  3106 68                 	pla
   289  3107 851c               	sta d7
   290  3109 68852c68852e       	+POP32 a3
   291  310f 688524688526       	+POP32 a1
   292  3115 a5000502           	+TST32 d0
   293  3119 60                 	rts
   294                          ; VA = the string at A0, length D1. Z set
   295                          io_vstr:
   296  311a a08400             	ldy #D_VA+4
   297  311d a520               	lda a0
   298  311f 9738               	sta [a6],y
   299  3121 c8                 	iny
   300  3122 c8                 	iny
   301  3123 a522               	lda a0+2
   302  3125 9738               	sta [a6],y
   303  3127 c8                 	iny
   304  3128 c8                 	iny
   305  3129 a504               	lda d1
   306  312b 9738               	sta [a6],y
   307  312d c8                 	iny
   308  312e c8                 	iny
   309  312f a506               	lda d1+2
   310  3131 9738               	sta [a6],y
   311  3133 a90300             	lda #T_STR
   312  3136 a080009738         	+STD D_VA
   313  313b a90000             	lda #0
   314  313e 60                 	rts
   315                          
   316                          ; the next field of an INPUT line at A0: a quoted string, or text up to a comma (spaces
   317                          ; around it removed). -> A0 = start, D1 = length, A3 = after it (and after its comma)
   318                          field:
   319  313f 20e32f             	jsr io_pka0
   320  3142 c92200             	cmp #'"'
   321  3145 d00e               	bne @u
   322  3147 e620d002e622       	+INC32 a0
   323  314d 207c31             	jsr io_scanq
   324  3150 20e32f             	jsr io_pka0
   325  3153 8006               	bra @comma
   326                          @u:
   327  3155 a92c00             	lda #','
   328  3158 20ab31             	jsr io_scanu
   329                          @comma:
   330  315b a720               	lda [a0]
   331  315d 29ff00             	and #$00ff
   332  3160 c92c00             	cmp #','
   333  3163 d006               	bne @r
   334  3165 e620d002e622       	+INC32 a0
   335                          @r:
   336  316b a520852ca522852e   	+MOV32 a0, a3
   337  3173 a5288520a52a8522   	+MOV32 a2, a0
   338  317b 60                 	rts
   339                          
   340                          ; A0 just after an opening quote: A2 = A0, D1 = the length up to the closing quote (or the
   341                          ; end of the line), A0 after the closing quote (or at the zero)
   342                          io_scanq:
   343  317c a5208528a522852a   	+MOV32 a0, a2
   344  3184 a00000             	ldy #0
   345                          @l:
   346  3187 b728               	lda [a2],y
   347  3189 29ff00             	and #$00ff
   348  318c f00a               	beq @e
   349  318e c8                 	iny
   350  318f c92200             	cmp #'"'
   351  3192 d0f3               	bne @l
   352  3194 98                 	tya
   353  3195 3a                 	dec
   354  3196 8001               	bra @s
   355                          @e:
   356  3198 98                 	tya
   357                          @s:
   358  3199 8504               	sta d1
   359  319b 6406               	stz d1+2
   360                          ; A0 = A2 + Y
   361                          io_a0y:
   362  319d 98                 	tya
   363  319e 18                 	clc
   364  319f 6528               	adc a2
   365  31a1 8520               	sta a0
   366  31a3 a52a               	lda a2+2
   367  31a5 690000             	adc #0
   368  31a8 8522               	sta a0+2
   369  31aa 60                 	rts
   370                          
   371                          ; text at A0 up to a zero, a comma or the character A: A2 = A0, A0 at the end, D1 = the
   372                          ; length without the spaces at the end
   373                          io_scanu:
   374  31ab 8580               	sta io_stop
   375  31ad a5208528a522852a   	+MOV32 a0, a2
   376  31b5 a00000             	ldy #0
   377                          @l:
   378  31b8 b728               	lda [a2],y
   379  31ba 29ff00             	and #$00ff
   380  31bd f00c               	beq @e
   381  31bf c92c00             	cmp #','
   382  31c2 f007               	beq @e
   383  31c4 c580               	cmp io_stop
   384  31c6 f003               	beq @e
   385  31c8 c8                 	iny
   386  31c9 80ed               	bra @l
   387                          @e:
   388  31cb 209d31             	jsr io_a0y
   389                          @t:
   390  31ce 98                 	tya				; trim spaces off the end
   391  31cf f00c               	beq @z
   392  31d1 88                 	dey
   393  31d2 b728               	lda [a2],y
   394  31d4 29ff00             	and #$00ff
   395  31d7 c92000             	cmp #' '
   396  31da f0f2               	beq @t
   397  31dc c8                 	iny
   398                          @z:
   399  31dd 8404               	sty d1
   400  31df 6406               	stz d1+2
   401  31e1 60                 	rts
   402                          
   403                          ; LINE INPUT ["prompt";] string variable: the whole line
   404                          st_line:
   405  31e2 20d22f             	jsr io_peek
   406  31e5 c98400             	cmp #TK_INPUT
   407  31e8 f003               	beq @i
   408  31ea 4ce246             	jmp st_gline
   409                          @i:
   410  31ed e634d002e636       	+INC32 a5
   411  31f3 20d22f             	jsr io_peek
   412  31f6 c92300             	cmp #'#'
   413  31f9 d003               	bne @nf
   414  31fb 4c5494             	jmp st_flinput
   415                          @nf:
   416  31fe 20f92f             	jsr io_prompt
   417  3201 204539             	jsr target
   418  3204 a51c               	lda d7
   419  3206 c90400             	cmp #K_STR
   420  3209 d03c               	bne @tm
   421  320b d426d424           	+PUSH32 a1
   422  320f d436d434           	+PUSH32 a5
   423  3213 20150f             	jsr inputline
   424  3216 a500               	lda d0
   425  3218 1003               	bpl @ok
   426  321a 4c2130             	jmp io_brk
   427                          @ok:
   428  321d 688534688536       	+POP32 a5
   429  3223 688524688526       	+POP32 a1
   430  3229 a00000             	ldy #0
   431                          @len:
   432  322c b720               	lda [a0],y
   433  322e 29ff00             	and #$00ff
   434  3231 f003               	beq @le
   435  3233 c8                 	iny
   436  3234 80f6               	bra @len
   437                          @le:
   438  3236 8404               	sty d1
   439  3238 6406               	stz d1+2
   440  323a 201a31             	jsr io_vstr
   441  323d a90400             	lda #K_STR
   442  3240 851c               	sta d7
   443  3242 641e               	stz d7+2
   444  3244 4ce03a             	jmp assign
   445                          @tm:
   446  3247 a903004cc91c       	+ERROR E_TM
   447                          
   448                          ; ---------------------------------------------------------------- READ, DATA, RESTORE
   449                          
   450                          st_read:
   451                          @l:
   452  324d 204539             	jsr target			; -> A1, D7
   453  3250 d426d424           	+PUSH32 a1
   454  3254 d41c               	pei (d7)
   455  3256 209b32             	jsr dataitem			; -> A0, D1
   456  3259 68                 	pla
   457  325a 851c               	sta d7
   458  325c 688524688526       	+POP32 a1
   459  3262 20ea30             	jsr io_val
   460  3265 d014               	bne @sn
   461  3267 20e03a             	jsr assign
   462  326a 20d22f             	jsr io_peek
   463  326d c92c00             	cmp #','
   464  3270 d008               	bne @r
   465  3272 e634d002e636       	+INC32 a5
   466  3278 80d3               	bra @l
   467                          @r:
   468  327a 60                 	rts
   469                          @sn:
   470  327b a03400b7388540c8...	+LDD32 D_DATLIN, t0		; the error is in the DATA line
   471  3288 a02800a5409738c8...	+STD32 t0, D_CURLIN
   472  3295 a900004cc91c       	+ERROR E_SN
   473                          
   474                          ; the next DATA item -> A0 = text, D1 = length
   475                          dataitem:
   476  329b a03800b7388520c8...	+LDD32 D_DATPTR, a0
   477  32a8 a03400b7388524c8...	+LDD32 D_DATLIN, a1
   478  32b5 a05a00b73829ff00   	+LDDB D_DATIN
   479  32bd f015               	beq @search
   480  32bf c90100             	cmp #1
   481  32c2 f035               	beq @item
   482  32c4 20e32f             	jsr io_pka0			; after an item: a comma, or the end of the statement
   483  32c7 c92c00             	cmp #','
   484  32ca d008               	bne @search
   485  32cc e620d002e622       	+INC32 a0
   486  32d2 8025               	bra @item
   487                          @search:
   488  32d4 a724               	lda [a1]			; no program at all
   489  32d6 f069               	beq @od
   490                          @sl:
   491  32d8 20e32f             	jsr io_pka0
   492  32db f00d               	beq @next
   493  32dd c93a00             	cmp #':'
   494  32e0 f008               	beq @next
   495  32e2 c98300             	cmp #TK_DATA
   496  32e5 f00c               	beq @found
   497  32e7 202710             	jsr skipstmt
   498                          @next:
   499  32ea 207910             	jsr nextstmt
   500  32ed a500               	lda d0
   501  32ef 3050               	bmi @od
   502  32f1 80e5               	bra @sl
   503                          @found:
   504  32f3 e620d002e622       	+INC32 a0
   505                          @item:
   506  32f9 20e32f             	jsr io_pka0
   507  32fc c92200             	cmp #'"'
   508  32ff d00b               	bne @u
   509  3301 e620d002e622       	+INC32 a0
   510  3307 207c31             	jsr io_scanq
   511  330a 8006               	bra @save
   512                          @u:
   513  330c a93a00             	lda #':'
   514  330f 20ab31             	jsr io_scanu
   515                          @save:
   516  3312 a03800a5209738c8...	+STD32 a0, D_DATPTR
   517  331f a03400a5249738c8...	+STD32 a1, D_DATLIN
   518  332c a90200             	lda #2
   519  332f a05a00e2209738c2...	+STDB D_DATIN
   520  3338 a5288520a52a8522   	+MOV32 a2, a0
   521  3340 60                 	rts
   522                          @od:
   523  3341 a909004cc91c       	+ERROR E_OD
   524                          
   525                          ; RESTORE [line]
   526                          st_restore:
   527  3347 20b60f             	jsr peek
   528  334a 200a10             	jsr isjump
   529  334d b00f               	bcs @top
   530  334f 20fd05             	jsr jumpline
   531  3352 200d0b             	jsr findline
   532  3355 a5040506           	+TST32 d1
   533  3359 f015               	beq @us
   534  335b 4c380d             	jmp restore_at
   535                          @top:
   536  335e 18a5386900408520...	+LEAD D_SIZE, a0
   537  336d 4c380d             	jmp restore_at
   538                          @us:
   539  3370 a902004cc91c       	+ERROR E_US
   540                          
   541                          ; ---------------------------------------------------------------- DIM
   542                          
   543                          ; the SUBBLK bytes on the stack (as the caller sees them at S+1) are at A2 (bank 0)
   544                          st_dim:
   545  3376 205835             	jsr getname
   546  3379 a734               	lda [a5]
   547  337b 29ff00             	and #$00ff
   548  337e c92800             	cmp #'('
   549  3381 d054               	bne @sn
   550  3383 3b                 	tsc
   551  3384 38                 	sec
   552  3385 e94800             	sbc #SUBBLK
   553  3388 1b                 	tcs
   554  3389 206238             	jsr subscripts			; -> D6 = number of dimensions, the largest indexes at S+1
   555  338c 20e333             	jsr io_sub
   556  338f a618               	ldx d6
   557  3391 a00000             	ldy #0
   558                          @c:
   559  3394 18                 	clc				; counts are one more than the largest index
   560  3395 b728               	lda [a2],y
   561  3397 690100             	adc #1
   562  339a 9728               	sta [a2],y
   563  339c c8                 	iny
   564  339d c8                 	iny
   565  339e b728               	lda [a2],y
   566  33a0 690000             	adc #0
   567  33a3 9728               	sta [a2],y
   568  33a5 c8                 	iny
   569  33a6 c8                 	iny
   570  33a7 ca                 	dex
   571  33a8 d0ea               	bne @c
   572  33aa a51c               	lda d7
   573  33ac 098000             	ora #$80
   574  33af 851c               	sta d7
   575  33b1 203536             	jsr findvar
   576  33b4 a5200522           	+TST32 a0
   577  33b8 d023               	bne @dd
   578  33ba 20e333             	jsr io_sub
   579  33bd 20213a             	jsr makearray
   580  33c0 3b                 	tsc
   581  33c1 18                 	clc
   582  33c2 694800             	adc #SUBBLK
   583  33c5 1b                 	tcs
   584  33c6 20d22f             	jsr io_peek
   585  33c9 c92c00             	cmp #','
   586  33cc d008               	bne @r
   587  33ce e634d002e636       	+INC32 a5
   588  33d4 80a0               	bra st_dim
   589                          @r:
   590  33d6 60                 	rts
   591                          @sn:
   592  33d7 a900004cc91c       	+ERROR E_SN
   593                          @dd:
   594  33dd a90b004cc91c       	+ERROR E_DD
   595                          
   596                          ; A2 = the caller's S+1 (S+3 here)
   597                          io_sub:
   598  33e3 3b                 	tsc
   599  33e4 1a                 	inc
   600  33e5 1a                 	inc
   601  33e6 1a                 	inc
   602  33e7 8528               	sta a2
   603  33e9 642a               	stz a2+2
   604  33eb 60                 	rts
   605                          
   606                          ; ---------------------------------------------------------------- LOMEM, HIMEM
   607                          
   608                          ; HIMEM address: the last byte the variables can use. Clears the variables
   609                          st_himem:
   610  33ec 202880             	jsr evaladdr
   611  33ef a5048500a5068502   	+MOV32 d1, d0
   612  33f7 a502c91700d005a5...	+CMPI32 BASTOP, d0		; (below the file buffers)
   613  3403 b052               	bcs io_fc
   614  3405 a01000b7388508c8...	+LDD32 D_PRGEND, d2
   615  3412 18a5086900048508...	+ADDI32 1024, d2
   616  3421 a502c50ad004a500...	+CMP32 d2, d0
   617  342b 902a               	bcc io_fc
   618  342d a00800a5009738c8...	+STD32 d0, D_HIMEM
   619  343a e600d002e602       	+INC32 d0
   620  3440 a500               	lda d0
   621  3442 29feff             	and #$fffe
   622  3445 8500               	sta d0
   623  3447 a00c00a5009738c8...	+STD32 d0, D_MEMTOP
   624  3454 4cdb0c             	jmp clear_all
   625                          io_fc:
   626  3457 a906004cc91c       	+ERROR E_FC
   627                          
   628                          ; LOMEM address: use the BASIC buffer there, or start a new empty one there
   629                          st_lomem:
   630  345d 202880             	jsr evaladdr
   631  3460 a5048500a5068502   	+MOV32 d1, d0
   632  3468 a500               	lda d0
   633  346a 4a                 	lsr
   634  346b b0ea               	bcs io_fc
   635  346d a502c90100d005a5...	+CMPI32 DEF_LOMEM, d0
   636  3479 90dc               	bcc io_fc
   637  347b 20838e             	jsr closeall			; (the files belong to this block)
   638  347e d43ad438           	+PUSH32 a6
   639  3482 a5008538a502853a   	+MOV32 d0, a6
   640  348a 207e02             	jsr checkblock
   641  348d f07a               	beq @use
   642                          	; nothing there: a new buffer, up to the same HIMEM (or the default HIMEM if the
   643                          	; current one is below the new buffer)
   644  348f a301               	lda 1,s
   645  3491 8520               	sta a0
   646  3493 a303               	lda 3,s
   647  3495 8522               	sta a0+2
   648  3497 a00800             	ldy #D_HIMEM
   649  349a b720               	lda [a0],y
   650  349c 8500               	sta d0
   651  349e c8                 	iny
   652  349f c8                 	iny
   653  34a0 b720               	lda [a0],y
   654  34a2 8502               	sta d0+2
   655  34a4 a502c91700d005a5...	+CMPI32 BASTOP, d0
   656  34b0 900a               	bcc @hb
   657  34b2 a9ffff8500a91600...	+LDI32 DEF_HIMEM, d0
   658                          @hb:
   659  34bc a5388504a53a8506   	+MOV32 a6, d1
   660  34c4 18a5046900448504...	+ADDI32 D_SIZE+1024, d1
   661  34d3 a502c506d004a500...	+CMP32 d1, d0
   662  34dd b01f               	bcs @hm
   663  34df a9ffff8500a91600...	+LDI32 DEF_HIMEM, d0
   664  34e9 a502c506d004a500...	+CMP32 d1, d0
   665  34f3 b009               	bcs @hm
   666  34f5 68853868853a       	+POP32 a6
   667  34fb 8259ff             	brl io_fc
   668                          @hm:
   669  34fe 207a03             	jsr setup
   670  3501 20bb0c             	jsr do_new
   671  3504 68                 	pla
   672  3505 68                 	pla
   673  3506 4c6004             	jmp ready
   674                          @use:
   675  3509 68                 	pla
   676  350a 68                 	pla
   677  350b a538               	lda a6
   678  350d 8f001000           	sta+3 BPTR
   679  3511 a53a               	lda a6+2
   680  3513 8f021000           	sta+3 BPTR+2
   681  3517 206a03             	jsr nofiles			; (closed with the old block: none of its files are open)
   682  351a a05207e220a90097...	+CLRDB D_LBLOK
   683  3525 20d902             	jsr checkprog
   684  3528 f003               	beq @ok
   685  352a 20db0c             	jsr clear_all
   686                          @ok:
   687  352d a04000a900009738...	+CLRD32 D_CONTPTR
   688  3539 18a5386900288520...	+LEAD D_CSTTOP, a0
   689  3548 a03000a5209738c8...	+STD32 a0, D_CSP
   690  3555 4c6004             	jmp ready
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
    13  3558 20b60f             	jsr peek
    14  355b a500               	lda d0
    15  355d 29ff00             	and #$00ff
    16  3560 20dc35             	jsr xp_alpha
    17  3563 b071               	bcs @sn
    18  3565 a06000             	ldy #D_NAME
    19                          @l:
    20  3568 a734               	lda [a5]
    21  356a 29ff00             	and #$00ff
    22  356d 20dc35             	jsr xp_alpha
    23  3570 9005               	bcc @c
    24  3572 20e935             	jsr xp_digit
    25  3575 b01c               	bcs @sfx
    26                          @c:
    27  3577 c96100             	cmp #'a'			; (crunch made it upper case already, apart from DATA/INPUT text)
    28  357a 9003               	bcc @u
    29  357c e92000             	sbc #$20
    30                          @u:
    31  357f e634d002e636       	+INC32 a5
    32  3585 c08000             	cpy #D_NAME+32
    33  3588 b04c               	bcs @sn
    34  358a e220               	+A8
    35  358c 9738               	sta [a6],y
    36  358e c220               	+A16
    37  3590 c8                 	iny
    38  3591 80d5               	bra @l
    39                          @sfx:
    40  3593 aa                 	tax				; the character after the name
    41  3594 98                 	tya
    42  3595 38                 	sec
    43  3596 e96000             	sbc #D_NAME
    44  3599 a05e009738         	+STD D_NAMELEN
    45  359e 8a                 	txa
    46  359f a20300             	ldx #K_FLT
    47  35a2 c92400             	cmp #'$'
    48  35a5 d005               	bne @i
    49  35a7 a20400             	ldx #K_STR
    50  35aa 801f               	bra @t
    51                          @i:
    52  35ac c92500             	cmp #'%'
    53  35af d005               	bne @lg
    54  35b1 a20100             	ldx #K_INT
    55  35b4 8015               	bra @t
    56                          @lg:
    57  35b6 c92600             	cmp #'&'
    58  35b9 d016               	bne @r
    59  35bb a00100             	ldy #1
    60  35be b734               	lda [a5],y
    61  35c0 29ff00             	and #$00ff
    62  35c3 c94800             	cmp #'H'			; &H after a name starts a number, not a suffix
    63  35c6 f009               	beq @r
    64  35c8 a20200             	ldx #K_LONG
    65                          @t:
    66  35cb e634d002e636       	+INC32 a5
    67                          @r:
    68  35d1 861c               	stx d7
    69  35d3 641e               	stz d7+2
    70  35d5 60                 	rts
    71                          @sn:
    72  35d6 a900004cc91c       	+ERROR E_SN
    73                          
    74                          ; A = a character (high byte 0): carry clear if it's a letter. keeps A, X and Y
    75                          xp_alpha:
    76  35dc 48                 	pha
    77  35dd 29dfff             	and #$ffdf
    78  35e0 38                 	sec
    79  35e1 e94100             	sbc #'A'
    80  35e4 c91a00             	cmp #26
    81  35e7 68                 	pla
    82  35e8 60                 	rts
    83                          
    84                          ; A = a character (high byte 0): carry clear if it's a digit. keeps A, X and Y
    85                          xp_digit:
    86  35e9 48                 	pha
    87  35ea 38                 	sec
    88  35eb e93000             	sbc #'0'
    89  35ee c90a00             	cmp #10
    90  35f1 68                 	pla
    91  35f2 60                 	rts
    92                          
    93                          ; xp_key = D7.b | D_NAMELEN.b << 8, t0 = A6+D_NAME-6 (so [t0],y lines up with [entry],y)
    94                          ; -> X = the name length
    95                          xp_mkkey:
    96  35f3 a05e00b738         	+LDD D_NAMELEN
    97  35f8 aa                 	tax
    98  35f9 eb                 	xba
    99  35fa 8580               	sta xp_key
   100  35fc a51c               	lda d7
   101  35fe 29ff00             	and #$00ff
   102  3601 0580               	ora xp_key
   103  3603 8580               	sta xp_key
   104  3605 18a538695a008540...	+LEAD D_NAME-6, t0
   105  3614 60                 	rts
   106                          
   107                          ; the entry at A0: Z set if it's D7/D_NAME (xp_mkkey made the key)
   108                          xp_match:
   109  3615 a00400             	ldy #4
   110  3618 b720               	lda [a0],y
   111  361a c580               	cmp xp_key
   112  361c d016               	bne @r
   113  361e eb                 	xba
   114  361f 29ff00             	and #$00ff
   115  3622 aa                 	tax
   116  3623 a00600             	ldy #6
   117  3626 e220               	+A8
   118                          @c:
   119  3628 b720               	lda [a0],y
   120  362a d740               	cmp [t0],y
   121  362c d004               	bne @x
   122  362e c8                 	iny
   123  362f ca                 	dex
   124  3630 d0f6               	bne @c
   125                          @x:
   126  3632 c220               	+A16
   127                          @r:
   128  3634 60                 	rts
   129                          
   130                          ; find the variable D_NAME of kind D7 (bit 7 = array) -> A0 entry, or 0 (Z set if 0).
   131                          ; keeps D7
   132                          findvar:
   133  3635 20f335             	jsr xp_mkkey
   134  3638 a01407b738c8c817...	+TSTD32 D_FNFRAME
   135  3641 f059               	beq @vars
   136  3643 a51c               	lda d7
   137  3645 29ff00             	and #$00ff
   138  3648 c94000             	cmp #$40
   139  364b b04f               	bcs @vars
   140  364d a01407b7388528c8...	+LDD32 D_FNFRAME, a2
   141                          @fr:
   142  365a a00400             	ldy #FN_CNT
   143  365d b728               	lda [a2],y
   144  365f 8582               	sta xp_cnt
   145  3661 18                 	clc
   146  3662 a528               	lda a2
   147  3664 691000             	adc #FN_ENT
   148  3667 8520               	sta a0
   149  3669 a52a               	lda a2+2
   150  366b 690000             	adc #0
   151  366e 8522               	sta a0+2
   152                          @fl:
   153  3670 a582               	lda xp_cnt
   154  3672 f018               	beq @fn
   155  3674 c682               	dec xp_cnt
   156  3676 201536             	jsr xp_match
   157  3679 f063               	beq @ok				; a parameter: A0 is laid out like a variable
   158  367b 18a5206938008520...	+ADDI32 FN_ESIZE, a0
   159  368a 80e4               	bra @fl
   160                          @fn:
   161  368c a00200             	ldy #FN_PREV+2			; the next call out
   162  368f b728               	lda [a2],y
   163  3691 aa                 	tax
   164  3692 a728               	lda [a2]
   165  3694 8528               	sta a2
   166  3696 862a               	stx a2+2
   167  3698 052a               	ora a2+2
   168  369a d0be               	bne @fr
   169                          @vars:
   170  369c a01400b7388520c8...	+LDD32 D_VARBOT, a0
   171  36a9 a00c00b7388528c8...	+LDD32 D_MEMTOP, a2
   172                          @l:
   173  36b6 a522c52ad004a520...	+CMP32 a2, a0
   174  36c0 b018               	bcs @nf
   175  36c2 201536             	jsr xp_match
   176  36c5 f017               	beq @ok
   177  36c7 18                 	clc
   178  36c8 a520               	lda a0
   179  36ca 6720               	adc [a0]
   180  36cc aa                 	tax
   181  36cd a00200             	ldy #2
   182  36d0 a522               	lda a0+2
   183  36d2 7720               	adc [a0],y
   184  36d4 8522               	sta a0+2
   185  36d6 8620               	stx a0
   186  36d8 80dc               	bra @l
   187                          @nf:
   188  36da 64206422           	+CLR32 a0
   189                          @ok:
   190  36de a5200522           	+TST32 a0
   191  36e2 60                 	rts
   192                          
   193                          ; A0 = a variable entry -> A1 = its data (D0 = the name length rounded up to even)
   194                          vardata:
   195  36e3 a00500             	ldy #5
   196  36e6 b720               	lda [a0],y
   197  36e8 29ff00             	and #$00ff
   198  36eb 1a                 	inc
   199  36ec 29feff             	and #$fffe
   200  36ef 8500               	sta d0
   201  36f1 6402               	stz d0+2
   202  36f3 18                 	clc
   203  36f4 690600             	adc #6
   204  36f7 6520               	adc a0				; (no carry out of the add above)
   205  36f9 8524               	sta a1
   206  36fb a522               	lda a0+2
   207  36fd 690000             	adc #0
   208  3700 8526               	sta a1+2
   209  3702 60                 	rts
   210                          
   211                          ; sizes of the kinds
   212                          ksize:
   213  3703 0004080a08         	!byte 0,4,8,10,8
   214                          
   215                          ; the scalar D_NAME of kind D7: find it or make it -> A1 data. keeps D7
   216                          scalar:
   217  3708 203536             	jsr findvar
   218  370b f003               	beq @new
   219  370d 4ce336             	jmp vardata
   220                          @new:
   221  3710 a51c               	lda d7
   222  3712 29ff00             	and #$00ff
   223  3715 aa                 	tax
   224  3716 bd0337             	lda ksize,x
   225  3719 29ff00             	and #$00ff
   226  371c 8518               	sta d6
   227  371e 641a               	stz d6+2
   228                          	; fall into newvar
   229                          
   230                          ; make a variable D_NAME of kind D7 with D6 bytes of data (even) -> A0 entry, A1 data
   231                          ; (zeroed). Only done when no temporary strings are in use. keeps D7
   232                          newvar:
   233  3720 a05e00b738         	+LDD D_NAMELEN
   234  3725 1a                 	inc
   235  3726 29feff             	and #$fffe
   236  3729 18                 	clc
   237  372a 690600             	adc #6
   238  372d 8500               	sta d0
   239  372f 6402               	stz d0+2
   240  3731 18a50065188500a5...	+ADD32 d6, d0			; entry size
   241  373e 202238             	jsr @room
   242  3741 9037               	bcc @ok
   243  3743 a02400b738c8c817...	+TSTD32 D_GARBAGE
   244  374c f026               	beq @om
   245  374e d402d400           	+PUSH32 d0
   246  3752 d41ad418           	+PUSH32 d6
   247  3756 d41ed41c           	+PUSH32 d7
   248  375a 207e7e             	jsr gc
   249  375d 68851c68851e       	+POP32 d7
   250  3763 68851868851a       	+POP32 d6
   251  3769 688500688502       	+POP32 d0
   252  376f 202238             	jsr @room
   253  3772 9006               	bcc @ok
   254                          @om:
   255  3774 a901004cc91c       	+ERROR E_OM
   256                          @ok:
   257                          	; the new entry goes below any temporary strings still in use (an FN body making a
   258                          	; variable while the caller is half way through an expression); its size then covers
   259                          	; them too, so the table can still be walked
   260  377a a02000b7388520c8...	+LDD32 D_TMPPTR, a0
   261  3787 38a520e5008520a5...	+SUB32 d0, a0
   262  3794 a01400b7388504c8...	+LDD32 D_VARBOT, d1
   263  37a1 38a504e5208504a5...	+SUB32 a0, d1
   264  37ae a01400a5209738c8...	+STD32 a0, D_VARBOT
   265  37bb a02000a5209738c8...	+STD32 a0, D_TMPPTR
   266  37c8 a504               	lda d1
   267  37ca 8720               	sta [a0]
   268  37cc a00200             	ldy #2
   269  37cf a506               	lda d1+2
   270  37d1 9720               	sta [a0],y
   271  37d3 20f335             	jsr xp_mkkey			; -> X = the name length
   272  37d6 a00400             	ldy #4
   273  37d9 a580               	lda xp_key
   274  37db 9720               	sta [a0],y			; kind, name length
   275  37dd a00600             	ldy #6
   276  37e0 e220               	+A8
   277                          @n:
   278  37e2 b740               	lda [t0],y
   279  37e4 9720               	sta [a0],y
   280  37e6 c8                 	iny
   281  37e7 ca                 	dex
   282  37e8 d0f8               	bne @n
   283  37ea c220               	+A16
   284  37ec 20e336             	jsr vardata
   285  37ef a5248540a5268542   	+MOV32 a1, t0
   286  37f7 a5188544a51a8546   	+MOV32 d6, t1			; bytes to clear
   287  37ff a00000             	ldy #0
   288                          @z:
   289  3802 a90000             	lda #0
   290  3805 a646               	ldx t1+2
   291  3807 f00c               	beq @lo
   292                          @zk:					; 64K at a time
   293  3809 9740               	sta [t0],y
   294  380b c8                 	iny
   295  380c c8                 	iny
   296  380d d0fa               	bne @zk
   297  380f e642               	inc t0+2
   298  3811 c646               	dec t1+2
   299  3813 80ed               	bra @z
   300                          @lo:
   301  3815 a644               	ldx t1
   302  3817 f008               	beq @r
   303                          @zl:
   304  3819 9740               	sta [t0],y
   305  381b c8                 	iny
   306  381c c8                 	iny
   307  381d ca                 	dex
   308  381e ca                 	dex
   309  381f d0f8               	bne @zl
   310                          @r:
   311  3821 60                 	rts
   312                          @room:					; carry set if D0 bytes don't fit below the variables
   313  3822 a02000b7388504c8...	+LDD32 D_TMPPTR, d1
   314  382f a01c00             	ldy #D_STRTOP
   315  3832 38                 	sec
   316  3833 a504               	lda d1
   317  3835 f738               	sbc [a6],y
   318  3837 8504               	sta d1
   319  3839 c8                 	iny
   320  383a c8                 	iny
   321  383b a506               	lda d1+2
   322  383d f738               	sbc [a6],y
   323  383f 8506               	sta d1+2
   324  3841 38a504e900018504...	+SUBI32 256, d1
   325  3850 900e               	bcc @no
   326  3852 a506c502d004a504...	+CMP32 d0, d1
   327  385c 9002               	bcc @no
   328  385e 18                 	clc
   329  385f 60                 	rts
   330                          @no:
   331  3860 38                 	sec
   332  3861 60                 	rts
   333                          
   334                          ; subscripts in parentheses at A5, for the array D_NAME of kind D7. The caller makes
   335                          ; SUBBLK bytes on the stack: the values go there (up to 8, longs, at S+1 for the caller).
   336                          ; D6 = how many. Keeps the name and D7 (expressions in the subscripts can use other
   337                          ; variables). Block: +0 the values, +32 name length, +34 kind, +36 name, +68 count
   338                          SUBBLK		= 72
   339                          subscripts:
   340  3862 a05e00b738         	+LDD D_NAMELEN
   341  3867 8323               	sta 3+32,s
   342  3869 a51c               	lda d7
   343  386b 8325               	sta 3+34,s
   344  386d 201039             	jsr xp_blk
   345  3870 a02400             	ldy #36
   346                          @sv:
   347  3873 b744               	lda [t1],y
   348  3875 9740               	sta [t0],y
   349  3877 c8                 	iny
   350  3878 c8                 	iny
   351  3879 c04400             	cpy #68
   352  387c d0f5               	bne @sv
   353  387e a90000             	lda #0
   354  3881 8347               	sta 3+68,s
   355  3883 e634d002e636       	+INC32 a5			; the (
   356                          @l:
   357  3889 20dd3b             	jsr eval
   358  388c 18a5386980008520...	+LEAD D_VA, a0
   359  389b 20dd74             	jsr toint
   360  389e a5000502           	+TST32 d0
   361  38a2 d00e               	bne @bs
   362  38a4 a506               	lda d1+2
   363  38a6 c90001             	cmp #$0100
   364  38a9 b007               	bcs @bs
   365  38ab a347               	lda 3+68,s
   366  38ad c90800             	cmp #8
   367  38b0 9006               	bcc @k
   368                          @bs:
   369  38b2 a90a004cc91c       	+ERROR E_BS
   370                          @k:
   371  38b8 201039             	jsr xp_blk
   372  38bb a347               	lda 3+68,s
   373  38bd 0a                 	asl
   374  38be 0a                 	asl
   375  38bf a8                 	tay
   376  38c0 a504               	lda d1
   377  38c2 9740               	sta [t0],y
   378  38c4 c8                 	iny
   379  38c5 c8                 	iny
   380  38c6 a506               	lda d1+2
   381  38c8 9740               	sta [t0],y
   382  38ca a347               	lda 3+68,s
   383  38cc 1a                 	inc
   384  38cd 8347               	sta 3+68,s
   385  38cf 20b60f             	jsr peek
   386  38d2 e634d002e636       	+INC32 a5
   387  38d8 a500               	lda d0
   388  38da 29ff00             	and #$00ff
   389  38dd c92c00             	cmp #','
   390  38e0 f0a7               	beq @l
   391  38e2 c92900             	cmp #')'
   392  38e5 d023               	bne @sn
   393  38e7 a323               	lda 3+32,s
   394  38e9 a05e009738         	+STD D_NAMELEN
   395  38ee a325               	lda 3+34,s
   396  38f0 851c               	sta d7
   397  38f2 201039             	jsr xp_blk
   398  38f5 a02400             	ldy #36
   399                          @rs:
   400  38f8 b740               	lda [t0],y
   401  38fa 9744               	sta [t1],y
   402  38fc c8                 	iny
   403  38fd c8                 	iny
   404  38fe c04400             	cpy #68
   405  3901 d0f5               	bne @rs
   406  3903 a347               	lda 3+68,s
   407  3905 8518               	sta d6
   408  3907 641a               	stz d6+2
   409  3909 60                 	rts
   410                          @sn:
   411  390a a900004cc91c       	+ERROR E_SN
   412                          
   413                          ; (called by subscripts only) t0 = subscripts' block on the stack, t1 = A6+D_NAME-36
   414                          xp_blk:
   415  3910 3b                 	tsc
   416  3911 18                 	clc
   417  3912 690500             	adc #5
   418  3915 8540               	sta t0
   419  3917 6442               	stz t0+2
   420  3919 18a538693c008544...	+LEAD D_NAME-36, t1
   421  3928 60                 	rts
   422                          
   423                          ; D0 = D0 * D1 (the low 32 bits). keeps the other registers
   424                          xp_mullo:
   425  3929 a5008560a5028562   	+MOV32 d0, rt_x
   426  3931 a5048564a5068566   	+MOV32 d1, rt_y
   427  3939 20f600             	jsr rt_mulu32
   428  393c a5688500a56a8502   	+MOV32 rt_r, d0
   429  3944 60                 	rts
   430                          
   431                          ; an assignment target at A5 (variable or array element) -> A1 data, D7 kind
   432                          target:
   433  3945 205835             	jsr getname
   434  3948 a734               	lda [a5]
   435  394a 29ff00             	and #$00ff
   436  394d c92800             	cmp #'('
   437  3950 f003               	beq @a
   438  3952 4c0837             	jmp scalar
   439                          @a:
   440  3955 a90100             	lda #1				; make the array if it isn't there
   441  3958 8514               	sta d5
   442  395a 6416               	stz d5+2
   443                          	; fall into arrayref
   444                          
   445                          ; an array element: D_NAME, kind D7, A5 at the (. The array has to have been made with
   446                          ; DIM (D5 isn't used any more)
   447                          ; -> A1 element, D7 kind
   448                          arrayref:
   449  395c a514               	lda d5
   450  395e 48                 	pha
   451  395f 3b                 	tsc
   452  3960 38                 	sec
   453  3961 e94800             	sbc #SUBBLK
   454  3964 1b                 	tcs
   455  3965 206238             	jsr subscripts
   456  3968 a349               	lda SUBBLK+1,s
   457  396a 8514               	sta d5
   458  396c a51c               	lda d7
   459  396e 098000             	ora #$80
   460  3971 851c               	sta d7
   461  3973 203536             	jsr findvar
   462  3976 d006               	bne @have
   463  3978 a91a004cc91c       	+ERROR E_AN			; no DIM for it
   464                          @have:
   465  397e 20e336             	jsr vardata			; A1 = ndims.w, counts
   466  3981 a724               	lda [a1]
   467  3983 c518               	cmp d6
   468  3985 f006               	beq @nd
   469                          @bs:
   470  3987 a90a004cc91c       	+ERROR E_BS
   471                          @nd:
   472  398d 18a5246902008524...	+ADDI32 2, a1
   473                          	; offset = ((i0 * c1 + i1) * c2 + i2) ...
   474  399c 64006402           	+CLR32 d0
   475  39a0 3b                 	tsc
   476  39a1 1a                 	inc
   477  39a2 8548               	sta t2				; the indexes
   478  39a4 644a               	stz t2+2
   479  39a6 644c               	stz t3
   480                          @o:
   481  39a8 a724               	lda [a1]			; count
   482  39aa 8504               	sta d1
   483  39ac a00200             	ldy #2
   484  39af b724               	lda [a1],y
   485  39b1 8506               	sta d1+2
   486  39b3 18a5246904008524...	+ADDI32 4, a1
   487  39c2 a44c               	ldy t3				; index
   488  39c4 b748               	lda [t2],y
   489  39c6 8508               	sta d2
   490  39c8 c8                 	iny
   491  39c9 c8                 	iny
   492  39ca b748               	lda [t2],y
   493  39cc 850a               	sta d2+2
   494  39ce a50ac506d004a508...	+CMP32 d1, d2
   495  39d8 b0ad               	bcs @bs
   496  39da 202939             	jsr xp_mullo
   497  39dd 18a50065088500a5...	+ADD32 d2, d0
   498  39ea a54c               	lda t3
   499  39ec 18                 	clc
   500  39ed 690400             	adc #4
   501  39f0 854c               	sta t3
   502  39f2 4a                 	lsr
   503  39f3 4a                 	lsr
   504  39f4 c518               	cmp d6
   505  39f6 d0b0               	bne @o
   506  39f8 a51c               	lda d7
   507  39fa 297f00             	and #$007f
   508  39fd 851c               	sta d7
   509  39ff aa                 	tax
   510  3a00 bd0337             	lda ksize,x
   511  3a03 29ff00             	and #$00ff
   512  3a06 8504               	sta d1
   513  3a08 6406               	stz d1+2
   514  3a0a 202939             	jsr xp_mullo
   515  3a0d 18a52465008524a5...	+ADD32 d0, a1
   516  3a1a 3b                 	tsc
   517  3a1b 18                 	clc
   518  3a1c 694a00             	adc #SUBBLK+2
   519  3a1f 1b                 	tcs
   520  3a20 60                 	rts
   521                          
   522                          ; make array D_NAME of kind D7 (bit 7 set or not) with D6 dimensions, counts at A2
   523                          makearray:
   524  3a21 a51c               	lda d7
   525  3a23 098000             	ora #$80
   526  3a26 851c               	sta d7
   527  3a28 a90100             	lda #1				; elements
   528  3a2b 8510               	sta d4
   529  3a2d 6412               	stz d4+2
   530  3a2f 644c               	stz t3
   531                          @t:
   532  3a31 a44c               	ldy t3
   533  3a33 b728               	lda [a2],y
   534  3a35 8564               	sta rt_y
   535  3a37 c8                 	iny
   536  3a38 c8                 	iny
   537  3a39 b728               	lda [a2],y
   538  3a3b 8566               	sta rt_y+2
   539  3a3d 0564               	ora rt_y
   540  3a3f f018               	beq @fc
   541  3a41 a5108560a5128562   	+MOV32 d4, rt_x
   542  3a49 20f600             	jsr rt_mulu32
   543  3a4c a56c               	lda rt_r+4
   544  3a4e 056e               	ora rt_r+6
   545  3a50 d007               	bne @fc
   546  3a52 a56a               	lda rt_r+2
   547  3a54 c90001             	cmp #$0100
   548  3a57 9006               	bcc @k
   549                          @fc:
   550  3a59 a906004cc91c       	+ERROR E_FC
   551                          @k:
   552  3a5f a5688510a56a8512   	+MOV32 rt_r, d4
   553  3a67 a54c               	lda t3
   554  3a69 18                 	clc
   555  3a6a 690400             	adc #4
   556  3a6d 854c               	sta t3
   557  3a6f 4a                 	lsr
   558  3a70 4a                 	lsr
   559  3a71 c518               	cmp d6
   560  3a73 d0bc               	bne @t
   561  3a75 a51c               	lda d7
   562  3a77 297f00             	and #$007f
   563  3a7a aa                 	tax
   564  3a7b bd0337             	lda ksize,x
   565  3a7e 29ff00             	and #$00ff
   566  3a81 8504               	sta d1
   567  3a83 6406               	stz d1+2
   568  3a85 a5108500a5128502   	+MOV32 d4, d0
   569  3a8d 202939             	jsr xp_mullo			; bytes of elements
   570  3a90 d41ad418           	+PUSH32 d6
   571  3a94 d42ad428           	+PUSH32 a2
   572  3a98 a518               	lda d6
   573  3a9a 0a                 	asl
   574  3a9b 0a                 	asl
   575  3a9c 1a                 	inc
   576  3a9d 1a                 	inc
   577  3a9e 18                 	clc
   578  3a9f 6500               	adc d0
   579  3aa1 8518               	sta d6				; data size
   580  3aa3 a502               	lda d0+2
   581  3aa5 690000             	adc #0
   582  3aa8 851a               	sta d6+2
   583  3aaa 202037             	jsr newvar
   584  3aad 68852868852a       	+POP32 a2
   585  3ab3 68851868851a       	+POP32 d6
   586  3ab9 a518               	lda d6
   587  3abb 8724               	sta [a1]
   588  3abd 18a5246902008524...	+ADDI32 2, a1
   589  3acc a518               	lda d6
   590  3ace 0a                 	asl
   591  3acf 0a                 	asl
   592  3ad0 854c               	sta t3
   593  3ad2 a00000             	ldy #0
   594                          @c:
   595  3ad5 b728               	lda [a2],y
   596  3ad7 9724               	sta [a1],y
   597  3ad9 c8                 	iny
   598  3ada c8                 	iny
   599  3adb c44c               	cpy t3
   600  3add d0f6               	bne @c
   601  3adf 60                 	rts
   602                          
   603                          ; store VA in the variable at A1 of kind D7
   604                          assign:
   605  3ae0 a51c               	lda d7
   606  3ae2 c90400             	cmp #K_STR
   607  3ae5 f079               	beq @str
   608  3ae7 a08000b738         	+LDD D_VA
   609  3aec c90300             	cmp #T_STR
   610  3aef f07c               	beq @tm
   611  3af1 18a5386980008520...	+LEAD D_VA, a0
   612  3b00 a51c               	lda d7
   613  3b02 c90300             	cmp #K_FLT
   614  3b05 f03a               	beq @flt
   615  3b07 d426d424           	+PUSH32 a1
   616  3b0b d41ed41c           	+PUSH32 d7
   617  3b0f 20dd74             	jsr toint
   618  3b12 68851c68851e       	+POP32 d7
   619  3b18 688524688526       	+POP32 a1
   620  3b1e a00000             	ldy #0
   621  3b21 a51c               	lda d7
   622  3b23 c90100             	cmp #K_INT
   623  3b26 f00e               	beq @i32
   624  3b28 a500               	lda d0
   625  3b2a 8724               	sta [a1]
   626  3b2c a00200             	ldy #2
   627  3b2f a502               	lda d0+2
   628  3b31 9724               	sta [a1],y
   629  3b33 a00400             	ldy #4
   630                          @i32:
   631  3b36 a504               	lda d1
   632  3b38 9724               	sta [a1],y
   633  3b3a c8                 	iny
   634  3b3b c8                 	iny
   635  3b3c a506               	lda d1+2
   636  3b3e 9724               	sta [a1],y
   637  3b40 60                 	rts
   638                          @flt:
   639  3b41 d426d424           	+PUSH32 a1
   640  3b45 203575             	jsr toflt
   641  3b48 68852c68852e       	+POP32 a3
   642  3b4e 18a5386984008520...	+LEAD D_VA+4, a0
   643  3b5d 4c0d74             	jmp fcopy
   644                          @str:
   645  3b60 a08000b738         	+LDD D_VA
   646  3b65 c90300             	cmp #T_STR
   647  3b68 d003               	bne @tm
   648  3b6a 4cdc7c             	jmp strassign
   649                          @tm:
   650  3b6d a903004cc91c       	+ERROR E_TM
   651                          
   652                          ; load the variable at A1 of kind D7 into VA
   653                          loadvar:
   654  3b73 18a5386980008520...	+LEAD D_VA, a0
   655  3b82 a51c               	lda d7
   656  3b84 c90100             	cmp #K_INT
   657  3b87 f039               	beq @i32
   658  3b89 a20800             	ldx #8
   659  3b8c a00100             	ldy #T_INT
   660  3b8f c90400             	cmp #K_STR
   661  3b92 d003               	bne @nf
   662  3b94 a00300             	ldy #T_STR
   663                          @nf:
   664  3b97 c90300             	cmp #K_FLT
   665  3b9a d006               	bne @cp
   666  3b9c a00200             	ldy #T_FLT
   667  3b9f a20a00             	ldx #10
   668                          @cp:
   669  3ba2 98                 	tya
   670  3ba3 8720               	sta [a0]			; the type
   671  3ba5 18a5386984008540...	+LEAD D_VA+4, t0
   672  3bb4 a00000             	ldy #0
   673                          @l:
   674  3bb7 b724               	lda [a1],y
   675  3bb9 9740               	sta [t0],y
   676  3bbb c8                 	iny
   677  3bbc c8                 	iny
   678  3bbd ca                 	dex
   679  3bbe ca                 	dex
   680  3bbf d0f6               	bne @l
   681  3bc1 60                 	rts
   682                          @i32:
   683  3bc2 a724               	lda [a1]
   684  3bc4 8504               	sta d1
   685  3bc6 a00200             	ldy #2
   686  3bc9 b724               	lda [a1],y
   687  3bcb 8506               	sta d1+2
   688  3bcd a20000             	ldx #0
   689  3bd0 c90080             	cmp #$8000
   690  3bd3 9001               	bcc @p
   691  3bd5 ca                 	dex
   692                          @p:
   693  3bd6 8600               	stx d0
   694  3bd8 8602               	stx d0+2
   695  3bda 4caa80             	jmp setint
   696                          
   697                          ; ---------------------------------------------------------------- expressions
   698                          
   699                          ; evaluate the expression at A5 into VA
   700                          eval:
   701  3bdd 3b                 	tsc
   702  3bde c90020             	cmp #STKLIMIT
   703  3be1 b006               	bcs ex_xor
   704  3be3 a90e004cc91c       	+ERROR E_ST
   705                          
   706                          ex_xor:
   707  3be9 a20000             	ldx #xp_dxor-xp_d
   708  3bec 8021               	bra xp_level
   709                          ex_or:
   710  3bee a20800             	ldx #xp_dor-xp_d
   711  3bf1 801c               	bra xp_level
   712                          ex_and:
   713  3bf3 a21000             	ldx #xp_dand-xp_d
   714  3bf6 8017               	bra xp_level
   715                          ex_add:
   716  3bf8 a21800             	ldx #xp_dadd-xp_d
   717  3bfb 8012               	bra xp_level
   718                          ex_mod:
   719  3bfd a22000             	ldx #xp_dmod-xp_d
   720  3c00 800d               	bra xp_level
   721                          ex_idiv:
   722  3c02 a22800             	ldx #xp_didiv-xp_d
   723  3c05 8008               	bra xp_level
   724                          ex_mul:
   725  3c07 a23000             	ldx #xp_dmul-xp_d
   726  3c0a 8003               	bra xp_level
   727                          ex_pow:
   728  3c0c a23800             	ldx #xp_dpow-xp_d
   729                          	; fall into xp_level
   730                          
   731                          ; a level of binary operators: X = its descriptor in xp_d. left operand, then while one of
   732                          ; the level's operators follows: push VA, the right operand, VA = VB op VA
   733                          xp_level:
   734  3c0f da                 	phx
   735  3c10 fc723c             	jsr (xp_d,x)
   736                          @l:
   737  3c13 20b60f             	jsr peek
   738  3c16 a301               	lda 1,s
   739  3c18 aa                 	tax
   740  3c19 a500               	lda d0
   741  3c1b 29ff00             	and #$00ff
   742  3c1e 8540               	sta t0
   743  3c20 bd763c             	lda xp_d+4,x
   744  3c23 29ff00             	and #$00ff
   745  3c26 c540               	cmp t0
   746  3c28 f00f               	beq @o1
   747  3c2a bd783c             	lda xp_d+6,x
   748  3c2d 29ff00             	and #$00ff
   749  3c30 c540               	cmp t0
   750  3c32 d03c               	bne @r
   751  3c34 bd793c             	lda xp_d+7,x
   752  3c37 8003               	bra @o
   753                          @o1:
   754  3c39 bd773c             	lda xp_d+5,x
   755                          @o:
   756  3c3c 29ff00             	and #$00ff
   757  3c3f 48                 	pha				; the operator
   758  3c40 e634d002e636       	+INC32 a5
   759  3c46 a08e00b738488888...	+PUSHVA
   760  3c53 a313               	lda 16+2+1,s			; the level (under VA and the operator)
   761  3c55 aa                 	tax
   762  3c56 fc743c             	jsr (xp_d+2,x)
   763  3c59 a09000689738c8c8...	+POPVB
   764  3c66 68                 	pla
   765  3c67 8500               	sta d0
   766  3c69 6402               	stz d0+2
   767  3c6b 20c03f             	jsr binop
   768  3c6e 80a3               	bra @l
   769                          @r:
   770  3c70 fa                 	plx
   771  3c71 60                 	rts
   772                          
   773                          ; the levels: left operand, right operand, then two operator characters with their
   774                          ; OP_ codes (the same one twice when the level has one operator)
   775                          xp_d:
   776                          xp_dxor:
   777  3c72 ee3bee3b           	!word ex_or, ex_or
   778  3c76 c60ac60a           	!byte TK_XOR, OP_XOR, TK_XOR, OP_XOR
   779                          xp_dor:
   780  3c7a f33bf33b           	!word ex_and, ex_and
   781  3c7e c509c509           	!byte TK_OR, OP_OR, TK_OR, OP_OR
   782                          xp_dand:
   783  3c82 b23cb23c           	!word ex_not, ex_not
   784  3c86 c408c408           	!byte TK_AND, OP_AND, TK_AND, OP_AND
   785                          xp_dadd:
   786  3c8a fd3bfd3b           	!word ex_mod, ex_mod
   787  3c8e 2b012d02           	!byte '+', OP_ADD, '-', OP_SUB
   788                          xp_dmod:
   789  3c92 023c023c           	!word ex_idiv, ex_idiv
   790  3c96 c806c806           	!byte TK_MOD, OP_MOD, TK_MOD, OP_MOD
   791                          xp_didiv:
   792  3c9a 073c073c           	!word ex_mul, ex_mul
   793  3c9e 5c055c05           	!byte 92, OP_IDIV, 92, OP_IDIV	; backslash
   794                          xp_dmul:
   795  3ca2 6c3d6c3d           	!word ex_neg, ex_neg
   796  3ca6 2a032f04           	!byte '*', OP_MUL, '/', OP_DIV
   797                          xp_dpow:
   798  3caa f43d713d           	!word primary, powarg		; the right side of ^ can have a sign (2^-1)
   799  3cae 5e075e07           	!byte '^', OP_POW, '^', OP_POW
   800                          
   801                          ex_not:
   802  3cb2 20b60f             	jsr peek
   803  3cb5 a500               	lda d0
   804  3cb7 29ff00             	and #$00ff
   805  3cba c9c700             	cmp #TK_NOT
   806  3cbd d03a               	bne ex_rel
   807  3cbf e634d002e636       	+INC32 a5
   808  3cc5 20b23c             	jsr ex_not
   809  3cc8 18a5386980008520...	+LEAD D_VA, a0
   810  3cd7 20dd74             	jsr toint
   811  3cda a50049ffff8500a5...	+NOT32 d0
   812  3ce8 a50449ffff8504a5...	+NOT32 d1
   813  3cf6 4caa80             	jmp setint
   814                          
   815                          ex_rel:
   816  3cf9 20f83b             	jsr ex_add
   817                          @l:
   818  3cfc 20b60f             	jsr peek
   819  3cff a20000             	ldx #0				; mask
   820  3d02 a500               	lda d0
   821                          @o:
   822  3d04 29ff00             	and #$00ff
   823  3d07 c93d00             	cmp #'='
   824  3d0a d006               	bne @lt
   825  3d0c 8a                 	txa
   826  3d0d 090100             	ora #1
   827  3d10 8014               	bra @n
   828                          @lt:
   829  3d12 c93c00             	cmp #'<'
   830  3d15 d006               	bne @gt
   831  3d17 8a                 	txa
   832  3d18 090200             	ora #2
   833  3d1b 8009               	bra @n
   834                          @gt:
   835  3d1d c93e00             	cmp #'>'
   836  3d20 d00f               	bne @e
   837  3d22 8a                 	txa
   838  3d23 090400             	ora #4
   839                          @n:
   840  3d26 aa                 	tax
   841  3d27 e634d002e636       	+INC32 a5
   842  3d2d a734               	lda [a5]
   843  3d2f 80d3               	bra @o
   844                          @e:
   845  3d31 8a                 	txa
   846  3d32 f031               	beq @r
   847  3d34 c90700             	cmp #7				; <=> isn't an operator
   848  3d37 f02d               	beq @sn
   849  3d39 48                 	pha
   850  3d3a a08e00b738488888...	+PUSHVA
   851  3d47 20f83b             	jsr ex_add
   852  3d4a a09000689738c8c8...	+POPVB
   853  3d57 68                 	pla
   854  3d58 18                 	clc
   855  3d59 691000             	adc #OP_REL
   856  3d5c 8500               	sta d0
   857  3d5e 6402               	stz d0+2
   858  3d60 20c03f             	jsr binop
   859  3d63 8097               	bra @l
   860                          @r:
   861  3d65 60                 	rts
   862                          @sn:
   863  3d66 a900004cc91c       	+ERROR E_SN
   864                          
   865                          ; unary minus binds less tightly than ^ (-2^2 is -4)
   866                          ex_neg:
   867  3d6c a20c3c             	ldx #ex_pow
   868  3d6f 8003               	bra xp_sign
   869                          powarg:					; the right side of ^ can have a sign (2^-1)
   870  3d71 a2f43d             	ldx #primary
   871                          	; fall into xp_sign
   872                          
   873                          ; signs, then the operand: X = the routine for the operand without a sign
   874                          xp_sign:
   875  3d74 ca                 	dex
   876  3d75 da                 	phx				; rts goes to it
   877                          @l:
   878  3d76 20b60f             	jsr peek
   879  3d79 a500               	lda d0
   880  3d7b 29ff00             	and #$00ff
   881  3d7e c92b00             	cmp #'+'
   882  3d81 d008               	bne @m
   883  3d83 e634d002e636       	+INC32 a5
   884  3d89 80eb               	bra @l
   885                          @m:
   886  3d8b c92d00             	cmp #'-'
   887  3d8e f001               	beq @n
   888  3d90 60                 	rts				; to the routine
   889                          @n:
   890  3d91 e634d002e636       	+INC32 a5
   891  3d97 a301               	lda 1,s
   892  3d99 aa                 	tax
   893  3d9a e8                 	inx
   894  3d9b 20743d             	jsr xp_sign
   895  3d9e 68                 	pla
   896                          	; fall into negva
   897                          
   898                          ; VA = -VA
   899                          negva:
   900  3d9f a08000b738         	+LDD D_VA
   901  3da4 c90100             	cmp #T_INT
   902  3da7 d032               	bne @f
   903  3da9 18a5386980008520...	+LEAD D_VA, a0
   904  3db8 20dd74             	jsr toint
   905  3dbb 38                 	sec
   906  3dbc a90000             	lda #0
   907  3dbf e504               	sbc d1
   908  3dc1 8504               	sta d1
   909  3dc3 a90000             	lda #0
   910  3dc6 e506               	sbc d1+2
   911  3dc8 8506               	sta d1+2
   912  3dca a90000             	lda #0
   913  3dcd e500               	sbc d0
   914  3dcf 8500               	sta d0
   915  3dd1 a90000             	lda #0
   916  3dd4 e502               	sbc d0+2
   917  3dd6 8502               	sta d0+2
   918  3dd8 4caa80             	jmp setint
   919                          @f:
   920  3ddb c90200             	cmp #T_FLT
   921  3dde d00e               	bne @tm
   922  3de0 a08d00             	ldy #D_VA+13			; the sign is the top bit of the last byte
   923  3de3 e220               	+A8
   924  3de5 b738               	lda [a6],y
   925  3de7 4980               	eor #$80
   926  3de9 9738               	sta [a6],y
   927  3deb c220               	+A16
   928  3ded 60                 	rts
   929                          @tm:
   930  3dee a903004cc91c       	+ERROR E_TM
   931                          
   932                          primary:
   933  3df4 3b                 	tsc
   934  3df5 c90020             	cmp #STKLIMIT
   935  3df8 9029               	bcc @st
   936  3dfa 20b60f             	jsr peek
   937  3dfd a500               	lda d0
   938  3dff 29ff00             	and #$00ff
   939  3e02 20e935             	jsr xp_digit
   940  3e05 9028               	bcc @num
   941  3e07 c92e00             	cmp #'.'
   942  3e0a f023               	beq @num
   943  3e0c c92600             	cmp #'&'
   944  3e0f f01e               	beq @num
   945  3e11 c92200             	cmp #34
   946  3e14 f031               	beq @str
   947  3e16 c92800             	cmp #'('
   948  3e19 f067               	beq @par
   949  3e1b 20dc35             	jsr xp_alpha
   950  3e1e 9073               	bcc @var
   951  3e20 4cc73e             	jmp xp_ptok
   952                          @st:
   953  3e23 a90e004cc91c       	+ERROR E_ST
   954                          @sn:
   955  3e29 a900004cc91c       	+ERROR E_SN
   956                          @num:
   957  3e2f a5348520a5368522   	+MOV32 a5, a0
   958  3e37 20e078             	jsr parsenum
   959  3e3a a500               	lda d0
   960  3e3c 30eb               	bmi @sn				; D0 = -1: not a number
   961  3e3e a5208534a5228536   	+MOV32 a0, a5
   962  3e46 60                 	rts
   963                          @str:
   964  3e47 e634d002e636       	+INC32 a5
   965  3e4d a5348500a5368502   	+MOV32 a5, d0			; the pointer
   966  3e55 a00000             	ldy #0
   967                          @sl:
   968  3e58 b734               	lda [a5],y
   969  3e5a 29ff00             	and #$00ff
   970  3e5d f00c               	beq @se
   971  3e5f c8                 	iny
   972  3e60 c92200             	cmp #34
   973  3e63 d0f3               	bne @sl
   974  3e65 88                 	dey				; the closing quote isn't part of it
   975  3e66 8404               	sty d1
   976  3e68 c8                 	iny
   977  3e69 8002               	bra @sz
   978                          @se:
   979  3e6b 8404               	sty d1
   980                          @sz:
   981  3e6d 6406               	stz d1+2
   982  3e6f 98                 	tya
   983  3e70 18                 	clc
   984  3e71 6534               	adc a5
   985  3e73 8534               	sta a5
   986  3e75 a536               	lda a5+2
   987  3e77 690000             	adc #0
   988  3e7a 8536               	sta a5+2
   989  3e7c a90300             	lda #T_STR
   990  3e7f 4c3b3f             	jmp xp_setv
   991                          @par:
   992  3e82 e634d002e636       	+INC32 a5
   993  3e88 20dd3b             	jsr eval
   994  3e8b a92900             	lda #')'
   995  3e8e 8500               	sta d0
   996  3e90 4cc70f             	jmp expect
   997                          @var:
   998  3e93 205835             	jsr getname
   999  3e96 a734               	lda [a5]
  1000  3e98 29ff00             	and #$00ff
  1001  3e9b c92800             	cmp #'('
  1002  3e9e d00a               	bne @scalar
  1003  3ea0 6414               	stz d5
  1004  3ea2 6416               	stz d5+2
  1005  3ea4 205c39             	jsr arrayref
  1006  3ea7 4c733b             	jmp loadvar
  1007                          @scalar:
  1008  3eaa 203536             	jsr findvar
  1009  3ead f006               	beq @zero
  1010  3eaf 20e336             	jsr vardata
  1011  3eb2 4c733b             	jmp loadvar
  1012                          @zero:
  1013  3eb5 18a53869b0008524...	+LEAD D_VZERO, a1		; a variable that doesn't exist yet reads as 0 or ""
  1014  3ec4 4c733b             	jmp loadvar
  1015                          
  1016                          ; primary: a token (a function, CALL, LOMEM, HIMEM, FN, a two byte token)
  1017                          xp_ptok:
  1018  3ec7 c9cd00             	cmp #TK_FIRSTFN
  1019  3eca 9013               	bcc @kw
  1020  3ecc c9f900             	cmp #TK_LASTFN+1
  1021  3ecf b03a               	bcs @ext
  1022  3ed1 e634d002e636       	+INC32 a5
  1023  3ed7 e9cc00             	sbc #TK_FIRSTFN-1		; carry is clear
  1024  3eda 0a                 	asl
  1025  3edb aa                 	tax
  1026  3edc 7c683f             	jmp (fntab,x)
  1027                          @kw:
  1028  3edf e634d002e636       	+INC32 a5
  1029  3ee5 c9a400             	cmp #TK_CALL
  1030  3ee8 d003               	bne @k1
  1031  3eea 4c3286             	jmp fn_call
  1032                          @k1:
  1033  3eed c9ad00             	cmp #TK_LOMEM
  1034  3ef0 d003               	bne @k2
  1035  3ef2 4c1286             	jmp fn_lomem
  1036                          @k2:
  1037  3ef5 c9ae00             	cmp #TK_HIMEM
  1038  3ef8 d003               	bne @k3
  1039  3efa 4c1d86             	jmp fn_himem
  1040                          @k3:
  1041  3efd c9cc00             	cmp #TK_FN
  1042  3f00 d003               	bne @sn
  1043  3f02 4cd352             	jmp fn_user
  1044                          @sn:
  1045  3f05 a900004cc91c       	+ERROR E_SN
  1046                          ; a two byte token in an expression
  1047                          @ext:
  1048  3f0b c9ff00             	cmp #TK_EXT
  1049  3f0e d0f5               	bne @sn
  1050  3f10 e634d002e636       	+INC32 a5
  1051  3f16 a734               	lda [a5]
  1052  3f18 29ff00             	and #$00ff
  1053  3f1b e634d002e636       	+INC32 a5
  1054  3f21 c91300             	cmp #TX_TEXTWIDTH
  1055  3f24 d003               	bne @x1
  1056  3f26 4cad73             	jmp fn_textwidth
  1057                          @x1:
  1058  3f29 c90200             	cmp #TX_FIRSTFN
  1059  3f2c 90d7               	bcc @sn
  1060  3f2e c90c00             	cmp #TX_LASTFN+1
  1061  3f31 b0d2               	bcs @sn
  1062  3f33 e90100             	sbc #TX_FIRSTFN-1		; carry is clear
  1063  3f36 0a                 	asl
  1064  3f37 aa                 	tax
  1065  3f38 7c543f             	jmp (fntab2,x)
  1066                          
  1067                          
  1068                          ; VA = type A, data D0:D1 (8 bytes)
  1069                          xp_setv:
  1070  3f3b a08000             	ldy #D_VA
  1071  3f3e 9738               	sta [a6],y
  1072  3f40 a20000             	ldx #0
  1073  3f43 a08400             	ldy #D_VA+4
  1074                          @l:
  1075  3f46 b500               	lda d0,x
  1076  3f48 9738               	sta [a6],y
  1077  3f4a c8                 	iny
  1078  3f4b c8                 	iny
  1079  3f4c e8                 	inx
  1080  3f4d e8                 	inx
  1081  3f4e e00800             	cpx #8
  1082  3f51 d0f3               	bne @l
  1083  3f53 60                 	rts
  1084                          
  1085                          fntab2:
  1086  3f54 0384758383838a83...	!word fn_time,fn_tyear,fn_tmonth,fn_tdom,fn_tdow,fn_thour,fn_tminute,fn_tsecond
  1087  3f64 7c83ad83           	!word fn_tms,fn_tepoch
  1088                          
  1089                          fntab:
  1090  3f68 ba81ff8152825c82...	!word fn_sgn,fn_int,fn_fix,fn_abs,fn_sqr,fn_rnd,fn_log,fn_log
  1091  3f78 9f82aa82b282ba82...	!word fn_log10,fn_exp,fn_sin,fn_cos,fn_tan,fn_atn,fn_asn,fn_acs
  1092  3f88 dc82f084d385eb85...	!word fn_pi,fn_root,fn_peek,fn_fre,fn_len,fn_asc,fn_val,fn_chr
  1093  3f98 1c87b887c787f387...	!word fn_str,fn_left,fn_right,fn_mid,fn_hex,fn_dec,fn_instr
  1094  3fa6 e28a528b648b698b...	!word fn_string,fn_space,fn_ucase,fn_lcase,fn_inkey,fn_pos,fn_cint,fn_err,fn_erl,fn_rndbyte,fn_irnd
  1095  3fbc 93943d95           	!word fn_eof,fn_lof
  1096                          
  1097                          ; ---------------------------------------------------------------- operators
  1098                          
  1099                          ; VA = VB op VA, D0 = the operator (D7 = it too, as on the 68000). The operator stays on
  1100                          ; the stack (3,s in xp_bop) so no callee has to keep D7
  1101                          binop:
  1102  3fc0 a500               	lda d0
  1103  3fc2 851c               	sta d7
  1104  3fc4 641e               	stz d7+2
  1105  3fc6 48                 	pha
  1106  3fc7 20cc3f             	jsr xp_bop
  1107  3fca 68                 	pla
  1108  3fcb 60                 	rts
  1109                          
  1110                          xp_bop:
  1111  3fcc a08000b738         	+LDD D_VA
  1112  3fd1 aa                 	tax
  1113  3fd2 a09000b738         	+LDD D_VB
  1114  3fd7 c90300             	cmp #T_STR
  1115  3fda d003               	bne @ns
  1116  3fdc 4c1641             	jmp @str
  1117                          @ns:
  1118  3fdf e00300             	cpx #T_STR
  1119  3fe2 d003               	bne @nt
  1120  3fe4 4c3641             	jmp @tm
  1121                          @nt:
  1122  3fe7 8544               	sta t1				; VB's type
  1123  3fe9 8640               	stx t0				; VA's
  1124  3feb a303               	lda 3,s
  1125  3fed c91000             	cmp #OP_REL
  1126  3ff0 b00e               	bcs @mixed
  1127  3ff2 aa                 	tax
  1128  3ff3 bd4f41             	lda xp_cls-1,x
  1129  3ff6 29ff00             	and #$00ff
  1130  3ff9 f005               	beq @mixed
  1131  3ffb 4a                 	lsr
  1132  3ffc b06d               	bcs @float
  1133  3ffe 800e               	bra @int
  1134                          @mixed:
  1135  4000 a540               	lda t0				; + - * and comparisons: integers if both are
  1136  4002 c90100             	cmp #T_INT
  1137  4005 d064               	bne @float
  1138  4007 a544               	lda t1
  1139  4009 c90100             	cmp #T_INT
  1140  400c d05d               	bne @float
  1141                          @int:
  1142  400e 18a5386990008520...	+LEAD D_VB, a0
  1143  401d 20dd74             	jsr toint
  1144  4020 d402d400           	+PUSH32 d0
  1145  4024 d406d404           	+PUSH32 d1
  1146  4028 18a5386980008520...	+LEAD D_VA, a0
  1147  4037 20dd74             	jsr toint
  1148  403a a5008508a502850a   	+MOV32 d0, d2
  1149  4042 a504850ca506850e   	+MOV32 d1, d3
  1150  404a 688504688506       	+POP32 d1
  1151  4050 688500688502       	+POP32 d0
  1152                          	; D0:D1 = left, D2:D3 = right
  1153  4056 a303               	lda 3,s
  1154  4058 c91000             	cmp #OP_REL
  1155  405b b008               	bcs @icmp
  1156  405d 0a                 	asl
  1157  405e aa                 	tax
  1158  405f fc5f41             	jsr (xp_it-2,x)
  1159  4062 4caa80             	jmp setint
  1160                          @icmp:
  1161  4065 207875             	jsr cmp64
  1162  4068 829300             	brl @relres
  1163                          @float:
  1164  406b 18a5386990008520...	+LEAD D_VB, a0
  1165  407a 203575             	jsr toflt
  1166  407d 18a5386980008520...	+LEAD D_VA, a0
  1167  408c 203575             	jsr toflt
  1168  408f a09400             	ldy #D_VB+4
  1169  4092 a20000             	ldx #0
  1170  4095 203c41             	jsr xp_tofp
  1171  4098 a08400             	ldy #D_VA+4
  1172  409b a21000             	ldx #FPARG-FPACC
  1173  409e 203c41             	jsr xp_tofp
  1174  40a1 a303               	lda 3,s
  1175  40a3 c91000             	cmp #OP_REL
  1176  40a6 b043               	bcs @fcmp
  1177  40a8 aa                 	tax
  1178  40a9 bd5941             	lda xp_ft-1,x
  1179  40ac 29ff00             	and #$00ff
  1180  40af aa                 	tax
  1181  40b0 e220               	+A8
  1182  40b2 a920               	lda #X
  1183  40b4 9f00fc1b           	sta IO,x
  1184  40b8 c220               	+A16
  1185  40ba a303               	lda 3,s
  1186  40bc c90400             	cmp #OP_DIV
  1187  40bf d009               	bne @fk
  1188  40c1 afbffc1b           	lda FPCOND
  1189  40c5 298000             	and #$0080
  1190  40c8 d066               	bne @dz
  1191                          @fk:
  1192  40ca 207f74             	jsr fcheck
  1193  40cd a20000             	ldx #0
  1194  40d0 a08400             	ldy #D_VA+4
  1195                          @fc:
  1196  40d3 bfe0fc1b           	lda FPACC,x
  1197  40d7 9738               	sta [a6],y
  1198  40d9 c8                 	iny
  1199  40da c8                 	iny
  1200  40db e8                 	inx
  1201  40dc e8                 	inx
  1202  40dd e00a00             	cpx #10
  1203  40e0 d0f1               	bne @fc
  1204  40e2 a90200             	lda #T_FLT
  1205  40e5 a080009738         	+STD D_VA
  1206  40ea 60                 	rts
  1207                          @fcmp:
  1208  40eb e220               	+A8
  1209  40ed a920               	lda #X
  1210  40ef 8f4ffc1b           	sta FP_CMP
  1211  40f3 c220               	+A16
  1212  40f5 afbffc1b           	lda FPCOND
  1213  40f9 29ff00             	and #$00ff
  1214  40fc 8510               	sta d4
  1215                          @relres:
  1216                          	; D4 = what was found (1 equal, 2 less, 4 greater); the operator wants op-OP_REL
  1217  40fe a303               	lda 3,s
  1218  4100 38                 	sec
  1219  4101 e91000             	sbc #OP_REL
  1220  4104 2510               	and d4
  1221  4106 f003               	beq @z
  1222  4108 a9ffff             	lda #$ffff
  1223                          @z:
  1224  410b 8500               	sta d0
  1225  410d 8502               	sta d0+2
  1226  410f 8504               	sta d1
  1227  4111 8506               	sta d1+2
  1228  4113 4caa80             	jmp setint
  1229                          @str:
  1230  4116 e00300             	cpx #T_STR
  1231  4119 d01b               	bne @tm
  1232  411b a303               	lda 3,s
  1233  411d c90100             	cmp #OP_ADD
  1234  4120 d003               	bne @s1
  1235  4122 4c127c             	jmp concat
  1236                          @s1:
  1237  4125 c91000             	cmp #OP_REL
  1238  4128 900c               	bcc @tm
  1239  412a 20ae75             	jsr strcmp
  1240  412d 82ceff             	brl @relres
  1241                          @dz:
  1242  4130 a905004cc91c       	+ERROR E_DZ
  1243                          @tm:
  1244  4136 a903004cc91c       	+ERROR E_TM
  1245                          
  1246                          ; 10 bytes from D_xx(A6) (Y) to FPACC+X (X = 0 or 16 for FPARG)
  1247                          xp_tofp:
  1248  413c b738               	lda [a6],y
  1249  413e 9fe0fc1b           	sta FPACC,x
  1250  4142 c8                 	iny
  1251  4143 c8                 	iny
  1252  4144 e8                 	inx
  1253  4145 e8                 	inx
  1254  4146 8a                 	txa
  1255  4147 290f00             	and #$000f
  1256  414a c90a00             	cmp #10
  1257  414d d0ed               	bne xp_tofp
  1258  414f 60                 	rts
  1259                          
  1260                          ; how each operator 1-10 is done: 0 integers if both are, 1 float, 2 integers
  1261                          xp_cls:
  1262  4150 0000000102020102...	!byte 0,0,0,1,2,2,1,2,2,2
  1263                          
  1264                          ; the FP command for + - * / and ^ (the low byte of its address)
  1265                          xp_ft:
  1266  415a 4445424300004e     	!byte <FP_ADD,<FP_SUB,<FP_MUL,<FP_DIV,0,0,<FP_POW
  1267                          
  1268                          ; integer operations: D0:D1 = D0:D1 op D2:D3
  1269                          xp_it:
  1270  4161 75418f414d760000...	!word xp_iadd,xp_isub,mul64,0,divs64,xp_imod,0,xp_iand,xp_ior,xp_ixor
  1271                          
  1272                          xp_iadd:
  1273  4175 18                 	clc
  1274  4176 a504               	lda d1
  1275  4178 650c               	adc d3
  1276  417a 8504               	sta d1
  1277  417c a506               	lda d1+2
  1278  417e 650e               	adc d3+2
  1279  4180 8506               	sta d1+2
  1280  4182 a500               	lda d0
  1281  4184 6508               	adc d2
  1282  4186 8500               	sta d0
  1283  4188 a502               	lda d0+2
  1284  418a 650a               	adc d2+2
  1285  418c 8502               	sta d0+2
  1286  418e 60                 	rts
  1287                          xp_isub:
  1288  418f 38                 	sec
  1289  4190 a504               	lda d1
  1290  4192 e50c               	sbc d3
  1291  4194 8504               	sta d1
  1292  4196 a506               	lda d1+2
  1293  4198 e50e               	sbc d3+2
  1294  419a 8506               	sta d1+2
  1295  419c a500               	lda d0
  1296  419e e508               	sbc d2
  1297  41a0 8500               	sta d0
  1298  41a2 a502               	lda d0+2
  1299  41a4 e50a               	sbc d2+2
  1300  41a6 8502               	sta d0+2
  1301  41a8 60                 	rts
  1302                          xp_imod:
  1303  41a9 20d176             	jsr divs64
  1304  41ac a5088500a50a8502   	+MOV32 d2, d0
  1305  41b4 a50c8504a50e8506   	+MOV32 d3, d1
  1306  41bc 60                 	rts
  1307                          xp_iand:
  1308  41bd a20600             	ldx #6
  1309                          @l:
  1310  41c0 b500               	lda d0,x
  1311  41c2 3508               	and d2,x
  1312  41c4 9500               	sta d0,x
  1313  41c6 ca                 	dex
  1314  41c7 ca                 	dex
  1315  41c8 10f6               	bpl @l
  1316  41ca 60                 	rts
  1317                          xp_ior:
  1318  41cb a20600             	ldx #6
  1319                          @l:
  1320  41ce b500               	lda d0,x
  1321  41d0 1508               	ora d2,x
  1322  41d2 9500               	sta d0,x
  1323  41d4 ca                 	dex
  1324  41d5 ca                 	dex
  1325  41d6 10f6               	bpl @l
  1326  41d8 60                 	rts
  1327                          xp_ixor:
  1328  41d9 a20600             	ldx #6
  1329                          @l:
  1330  41dc b500               	lda d0,x
  1331  41de 5508               	eor d2,x
  1332  41e0 9500               	sta d0,x
  1333  41e2 ca                 	dex
  1334  41e3 ca                 	dex
  1335  41e4 10f6               	bpl @l
  1336  41e6 60                 	rts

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
    65  41e7 a504               	lda d1
    66  41e9 48                 	pha
    67  41ea a500               	lda d0
    68  41ec 48                 	pha
    69  41ed a90000             	lda #0
    70  41f0 a0e001             	ldy #D_GCNT
    71  41f3 9738               	sta [a6],y
    72  41f5 a92800             	lda #'('
    73  41f8 203a42             	jsr gf_skip
    74  41fb 48                 	pha				; S+1 parentheses?, S+3 fewest, S+5 most
    75                          @l:
    76  41fc 205442             	jsr gf_int32
    77  41ff a0e001             	ldy #D_GCNT
    78  4202 b738               	lda [a6],y
    79  4204 c305               	cmp 5,s
    80  4206 b02c               	bcs @sn				; too many
    81  4208 1a                 	inc
    82  4209 9738               	sta [a6],y
    83  420b 3a                 	dec
    84  420c 0a                 	asl
    85  420d 0a                 	asl
    86  420e 69c001             	adc #D_GARG
    87  4211 a8                 	tay
    88  4212 206c42             	jsr gf_std1
    89  4215 a92c00             	lda #','
    90  4218 203a42             	jsr gf_skip
    91  421b d0df               	bne @l
    92  421d 68                 	pla
    93  421e f008               	beq @c
    94  4220 a92900850020c70f   	+EXPECT ')'
    95                          @c:
    96  4228 a0e001             	ldy #D_GCNT
    97  422b b738               	lda [a6],y
    98  422d c301               	cmp 1,s
    99  422f fa                 	plx
   100  4230 fa                 	plx
   101  4231 9001               	bcc @sn
   102  4233 60                 	rts
   103                          @sn:
   104  4234 a900004cc91c       	+ERROR E_SN
   105                          
   106                          ; A = a character: if it's next (after spaces), take it and return A = 1 (Z clear),
   107                          ; otherwise A = 0 (Z set)
   108                          gf_skip:
   109  423a 48                 	pha
   110  423b 20b60f             	jsr peek
   111  423e 68                 	pla
   112  423f 4500               	eor d0
   113  4241 29ff00             	and #$00ff
   114  4244 d00a               	bne @n
   115  4246 e634d002e636       	+INC32 a5
   116  424c a90100             	lda #1
   117  424f 60                 	rts
   118                          @n:
   119  4250 a90000             	lda #0
   120  4253 60                 	rts
   121                          
   122                          ; a whole number that fits in 32 bits (signed) -> D1
   123                          gf_int32:
   124  4254 201380             	jsr evalint
   125  4257 a506               	lda d1+2
   126  4259 0a                 	asl
   127  425a a90000             	lda #0
   128  425d 9001               	bcc @p
   129  425f 3a                 	dec
   130                          @p:
   131  4260 c500               	cmp d0
   132  4262 d005               	bne @fc
   133  4264 c502               	cmp d0+2
   134  4266 d001               	bne @fc
   135  4268 60                 	rts
   136                          @fc:
   137  4269 4c2d81             	jmp fcerr
   138                          
   139                          ; the long at D_xx(A6) (Y = xx) = D1
   140                          gf_std1:
   141  426c a504               	lda d1
   142  426e 9738               	sta [a6],y
   143  4270 c8                 	iny
   144  4271 c8                 	iny
   145  4272 a506               	lda d1+2
   146  4274 9738               	sta [a6],y
   147  4276 60                 	rts
   148                          
   149                          ; gargs with D0 = A, D1 = X
   150                          gf_ga:
   151  4277 8500               	sta d0
   152  4279 8604               	stx d1
   153  427b 4ce741             	jmp gargs
   154                          
   155                          ; one argument -> D0
   156                          gf_arg1:
   157  427e a90100             	lda #1
   158  4281 aa                 	tax
   159  4282 207742             	jsr gf_ga
   160  4285 a0c001b7388500c8...	+LDD32 D_GARG,d0
   161  4292 60                 	rts
   162                          
   163                          ; the video mode = A
   164                          gf_setmode:
   165  4293 e220               	+A8
   166  4295 8f20fc1b           	sta IO_VIDMODE
   167  4299 c220               	+A16
   168  429b 60                 	rts
   169                          
   170                          ; after an error or Ctrl-Z in a graphics mode, go back to text so the message shows
   171                          textback:
   172  429c af20fc1b           	lda IO_VIDMODE
   173  42a0 29ff00             	and #$00ff
   174  42a3 c90800             	cmp #8
   175  42a6 b009               	bcs @r
   176  42a8 a90900             	lda #9
   177  42ab 209342             	jsr gf_setmode
   178  42ae 4cae24             	jmp st_cls
   179                          @r:
   180  42b1 60                 	rts
   181                          
   182                          ; GR(mode): 0, 1, 2 (16 colors) or 4, 5, 6 (4096 colors). Clears the screen
   183                          st_gr:
   184  42b2 207e42             	jsr gf_arg1
   185  42b5 a502               	lda d0+2
   186  42b7 d012               	bne @fc
   187  42b9 a500               	lda d0
   188  42bb c90700             	cmp #7
   189  42be b00b               	bcs @fc
   190  42c0 c90300             	cmp #3
   191  42c3 f006               	beq @fc
   192  42c5 209342             	jsr gf_setmode
   193  42c8 4c5443             	jmp st_grcls
   194                          @fc:
   195  42cb 4c2d81             	jmp fcerr
   196                          
   197                          ; TEXT(mode): 8 (40 columns) or 9 (80 columns). Clears the screen
   198                          st_text:
   199  42ce 207e42             	jsr gf_arg1
   200  42d1 a502               	lda d0+2
   201  42d3 d012               	bne @fc
   202  42d5 a500               	lda d0
   203  42d7 c90800             	cmp #8
   204  42da f005               	beq @ok
   205  42dc c90900             	cmp #9
   206  42df d006               	bne @fc
   207                          @ok:
   208  42e1 209342             	jsr gf_setmode
   209  42e4 4cae24             	jmp st_cls
   210                          @fc:
   211  42e7 4c2d81             	jmp fcerr
   212                          
   213                          ; the size of the graphics mode now in use -> D_GW, D_GH, D_GROW, D_GDEEP. Not a
   214                          ; graphics mode: Illegal function call
   215                          gsetup:
   216  42ea af20fc1b           	lda IO_VIDMODE
   217  42ee 29ff00             	and #$00ff
   218  42f1 c90700             	cmp #7
   219  42f4 b023               	bcs @fc
   220  42f6 c90300             	cmp #3
   221  42f9 f01e               	beq @fc
   222  42fb 0a                 	asl
   223  42fc 0a                 	asl
   224  42fd 0a                 	asl
   225  42fe aa                 	tax
   226  42ff a0e401             	ldy #D_GW
   227                          @l:
   228  4302 bd1c43             	lda gf_modes,x
   229  4305 c0ea01             	cpy #D_GDEEP
   230  4308 f008               	beq @b
   231  430a 9738               	sta [a6],y
   232  430c e8                 	inx
   233  430d e8                 	inx
   234  430e c8                 	iny
   235  430f c8                 	iny
   236  4310 80f0               	bra @l
   237                          @b:
   238  4312 e220               	+A8
   239  4314 9738               	sta [a6],y
   240  4316 c220               	+A16
   241  4318 60                 	rts
   242                          @fc:
   243  4319 4c2d81             	jmp fcerr
   244                          gf_modes:
   245  431c 780044003c000000...	!word 120,68,60,0, 240,136,120,0, 480,272,240,0, 0,0,0,0
   246  433c 78004400f0000100...	!word 120,68,240,1, 240,136,480,1, 480,272,960,1
   247                          
   248                          ; GRCLS: clear the graphics screen to black
   249                          st_grcls:
   250  4354 20ea42             	jsr gsetup
   251  4357 a0e601             	ldy #D_GH
   252  435a b738               	lda [a6],y
   253  435c 8560               	sta rt_x
   254  435e a0e801             	ldy #D_GROW
   255  4361 b738               	lda [a6],y
   256  4363 8564               	sta rt_y
   257  4365 200800             	jsr rt_mulu16
   258  4368 a5688540a56a8542   	+MOV32 rt_r,t0
   259  4370 46426640           	+LSR32 t0			; words
   260  4374 a900008520a91800...	+LDI32 VIDSTART,a0
   261  437e a00000             	ldy #0
   262                          @c:
   263  4381 a90000             	lda #0
   264  4384 9720               	sta [a0],y
   265  4386 c8                 	iny
   266  4387 c8                 	iny
   267  4388 d002               	bne @n
   268  438a e622               	inc a0+2
   269                          @n:
   270  438c a540d002c642c640   	+DEC32 t0
   271  4394 a5400542           	+TST32 t0
   272  4398 d0e7               	bne @c
   273  439a 60                 	rts
   274                          
   275                          ; GRCOLOR(color): the color for drawing when none is given
   276                          st_grcolor:
   277  439b 207e42             	jsr gf_arg1
   278  439e a502               	lda d0+2
   279  43a0 d008               	bne @fc
   280  43a2 a500               	lda d0
   281  43a4 a0e201             	ldy #D_GRCOLOR
   282  43a7 9738               	sta [a6],y
   283  43a9 60                 	rts
   284                          @fc:
   285  43aa 4c2d81             	jmp fcerr
   286                          
   287                          ; D7 = the color to draw with: argument D0 if there are more than D0 arguments, otherwise
   288                          ; GRCOLOR. 16 color modes: 0-15 (GRCOLOR uses its low 4 bits), put in both nibbles.
   289                          ; 4096 color modes: 16 bits (not swapped here: see the top)
   290                          gcolor:
   291  43ad a500               	lda d0
   292  43af a0e001             	ldy #D_GCNT
   293  43b2 d738               	cmp [a6],y
   294  43b4 b025               	bcs @def
   295  43b6 0a                 	asl
   296  43b7 0a                 	asl
   297  43b8 69c001             	adc #D_GARG
   298  43bb a8                 	tay
   299  43bc b738               	lda [a6],y
   300  43be 851c               	sta d7
   301  43c0 c8                 	iny
   302  43c1 c8                 	iny
   303  43c2 b738               	lda [a6],y
   304  43c4 851e               	sta d7+2
   305  43c6 d036               	bne @fc
   306  43c8 a0ea01b73829ff00   	+LDDB D_GDEEP
   307  43d0 d02b               	bne @r
   308  43d2 a51c               	lda d7
   309  43d4 c91000             	cmp #16
   310  43d7 b025               	bcs @fc
   311  43d9 801a               	bra @nib
   312                          @def:
   313  43db 641e               	stz d7+2
   314  43dd a0e201             	ldy #D_GRCOLOR
   315  43e0 b738               	lda [a6],y
   316  43e2 851c               	sta d7
   317  43e4 a0ea01b73829ff00   	+LDDB D_GDEEP
   318  43ec d00f               	bne @r
   319  43ee a51c               	lda d7
   320  43f0 290f00             	and #15
   321  43f3 851c               	sta d7
   322                          @nib:
   323  43f5 0a                 	asl
   324  43f6 0a                 	asl
   325  43f7 0a                 	asl
   326  43f8 0a                 	asl
   327  43f9 051c               	ora d7
   328  43fb 851c               	sta d7
   329                          @r:
   330  43fd 60                 	rts
   331                          @fc:
   332  43fe 4c2d81             	jmp fcerr
   333                          
   334                          ; coordinates in D_GARG must be within -32768..32767
   335                          gcoords:
   336  4401 a0e001             	ldy #D_GCNT
   337  4404 b738               	lda [a6],y
   338  4406 aa                 	tax
   339  4407 a0c001             	ldy #D_GARG
   340                          @l:
   341  440a b738               	lda [a6],y
   342  440c 0a                 	asl
   343  440d a90000             	lda #0
   344  4410 9001               	bcc @p
   345  4412 3a                 	dec
   346                          @p:
   347  4413 c8                 	iny
   348  4414 c8                 	iny
   349  4415 d738               	cmp [a6],y
   350  4417 d006               	bne @fc
   351  4419 c8                 	iny
   352  441a c8                 	iny
   353  441b ca                 	dex
   354  441c d0ec               	bne @l
   355  441e 60                 	rts
   356                          @fc:
   357  441f 4c2d81             	jmp fcerr
   358                          
   359                          ; plot (D2, D3) in color D7 (off the screen: nothing). keeps everything but D0/D1/A0
   360                          pset:
   361  4422 a50a               	lda d2+2			; whole coordinates: anything off the screen (however
   362  4424 d053               	bne @r				; far) is left out, never wrapped around onto it
   363  4426 a50e               	lda d3+2
   364  4428 d04f               	bne @r
   365  442a a0e401             	ldy #D_GW
   366  442d a508               	lda d2
   367  442f d738               	cmp [a6],y
   368  4431 b046               	bcs @r
   369  4433 a0e601             	ldy #D_GH
   370  4436 a50c               	lda d3
   371  4438 d738               	cmp [a6],y
   372  443a b03d               	bcs @r
   373  443c 8560               	sta rt_x
   374  443e a0e801             	ldy #D_GROW
   375  4441 b738               	lda [a6],y
   376  4443 8564               	sta rt_y
   377  4445 200800             	jsr rt_mulu16
   378  4448 a568               	lda rt_r
   379  444a 8520               	sta a0
   380  444c a56a               	lda rt_r+2
   381  444e 18                 	clc
   382  444f 691800             	adc #VIDSTART >> 16
   383  4452 8522               	sta a0+2
   384  4454 a0ea01b73829ff00   	+LDDB D_GDEEP
   385  445c f01c               	beq @n
   386  445e a06607b73829ff00   	+LDDB D_GRAD
   387  4466 f007               	beq @p
   388  4468 20aa4e             	jsr gradpix			; -> D0, the pixel
   389  446b a500               	lda d0
   390  446d 8002               	bra @s
   391                          @p:
   392  446f a51c               	lda d7
   393                          @s:
   394  4471 48                 	pha
   395  4472 a508               	lda d2
   396  4474 0a                 	asl
   397  4475 a8                 	tay
   398  4476 68                 	pla
   399  4477 9720               	sta [a0],y
   400                          @r:
   401  4479 60                 	rts
   402                          @n:
   403  447a a508               	lda d2
   404  447c 4a                 	lsr
   405  447d a8                 	tay				; carry: the odd pixel
   406  447e e220               	+A8
   407  4480 a9f0               	lda #$f0			; the even pixel is the high nibble
   408  4482 9002               	bcc @e
   409  4484 a90f               	lda #$0f
   410                          @e:
   411  4486 8582               	sta gf_m
   412  4488 b720               	lda [a0],y
   413  448a 451c               	eor d7
   414  448c 2582               	and gf_m
   415  448e 5720               	eor [a0],y
   416  4490 9720               	sta [a0],y
   417  4492 c220               	+A16
   418  4494 60                 	rts
   419                          
   420                          ; the long at X (d2 or d3) at least 0 and the one at X+8 (d4 or d5) at most the word at
   421                          ; D_xx(A6) - 1 (Y = xx: D_GW or D_GH)
   422                          gf_clip:
   423  4495 b502               	lda 2,x
   424  4497 1004               	bpl @a
   425  4499 7400               	stz 0,x
   426  449b 7402               	stz 2,x
   427                          @a:
   428  449d b738               	lda [a6],y
   429  449f 3a                 	dec
   430  44a0 8540               	sta t0
   431  44a2 d508               	cmp 8,x
   432  44a4 a90000             	lda #0
   433  44a7 f50a               	sbc 10,x
   434  44a9 5003               	bvc @v
   435  44ab 490080             	eor #$8000
   436                          @v:
   437  44ae 1006               	bpl @r
   438  44b0 a540               	lda t0
   439  44b2 9508               	sta 8,x
   440  44b4 740a               	stz 10,x
   441                          @r:
   442  44b6 60                 	rts
   443                          
   444                          ; a horizontal line from D2 to D4 on row D3 (D2 <= D4). keeps D2-D7
   445                          hline:
   446  44b7 a50e               	lda d3+2			; (unsigned: a row above the screen is huge)
   447  44b9 d040               	bne @r
   448  44bb a0e601             	ldy #D_GH
   449  44be a50c               	lda d3
   450  44c0 d738               	cmp [a6],y
   451  44c2 b037               	bcs @r
   452  44c4 d40ad408           	+PUSH32 d2
   453  44c8 d412d410           	+PUSH32 d4
   454  44cc a20800             	ldx #d2
   455  44cf a0e401             	ldy #D_GW
   456  44d2 209544             	jsr gf_clip
   457                          @b:
   458  44d5 a510c508a512e50a...	+gf_slt d4,d2
   459  44e2 300b               	bmi @e
   460  44e4 202244             	jsr pset
   461  44e7 e608d002e60a       	+INC32 d2
   462  44ed 80e6               	bra @b
   463                          @e:
   464  44ef 688510688512       	+POP32 d4
   465  44f5 68850868850a       	+POP32 d2
   466                          @r:
   467  44fb 60                 	rts
   468                          
   469                          ; carry set if the longs at X and X+8 are both negative, or both at least the word at
   470                          ; D_xx(A6) (Y = xx)
   471                          gf_off:
   472  44fc b738               	lda [a6],y
   473  44fe 8580               	sta gf_k
   474  4500 b502               	lda 2,x
   475  4502 350a               	and 10,x
   476  4504 3016               	bmi @y
   477  4506 201145             	jsr @ge
   478  4509 9014               	bcc @r
   479  450b 8a                 	txa
   480  450c 18                 	clc
   481  450d 690800             	adc #8
   482  4510 aa                 	tax
   483                          @ge:
   484  4511 b502               	lda 2,x
   485  4513 3009               	bmi @n
   486  4515 d005               	bne @y
   487  4517 b500               	lda 0,x
   488  4519 c580               	cmp gf_k
   489  451b 60                 	rts
   490                          @y:
   491  451c 38                 	sec
   492  451d 60                 	rts
   493                          @n:
   494  451e 18                 	clc
   495                          @r:
   496  451f 60                 	rts
   497                          
   498                          ; D0 = the middle of the longs at X and X+8, worked out without overflowing
   499                          gf_mid:
   500  4520 b502               	lda 2,x
   501  4522 c90080             	cmp #$8000
   502  4525 6a                 	ror
   503  4526 8502               	sta d0+2
   504  4528 b500               	lda 0,x
   505  452a 6a                 	ror
   506  452b 8500               	sta d0
   507  452d b50a               	lda 10,x
   508  452f c90080             	cmp #$8000
   509  4532 6a                 	ror
   510  4533 8542               	sta t0+2
   511  4535 b508               	lda 8,x
   512  4537 6a                 	ror
   513  4538 8540               	sta t0
   514  453a b500               	lda 0,x
   515  453c 3508               	and 8,x
   516  453e 290100             	and #1
   517  4541 18                 	clc
   518  4542 6540               	adc t0
   519  4544 8540               	sta t0
   520  4546 9002               	bcc @n
   521  4548 e642               	inc t0+2
   522                          @n:
   523  454a 18a50065408500a5...	+ADD32 t0,d0
   524  4557 60                 	rts
   525                          
   526                          ; Z set if the longs at X and X+8 are equal
   527                          gf_eq:
   528  4558 b500               	lda 0,x
   529  455a d508               	cmp 8,x
   530  455c d004               	bne @r
   531  455e b502               	lda 2,x
   532  4560 d50a               	cmp 10,x
   533                          @r:
   534  4562 60                 	rts
   535                          
   536                          ; a line from (D2, D3) to (D4, D5) in color D7 (Bresenham)
   537                          dline:
   538                          	; wholly to one side of the screen: nothing to draw
   539  4563 a20800             	ldx #d2
   540  4566 a0e401             	ldy #D_GW
   541  4569 20fc44             	jsr gf_off
   542  456c b075               	bcs @r
   543  456e a20c00             	ldx #d3
   544  4571 a0e601             	ldy #D_GH
   545  4574 20fc44             	jsr gf_off
   546  4577 b06a               	bcs @r
   547                          	; short enough to step along (every end within +-16384)?
   548  4579 a20800             	ldx #d2
   549                          @k:
   550  457c b500               	lda 0,x
   551  457e 18                 	clc
   552  457f 690040             	adc #16384
   553  4582 a8                 	tay
   554  4583 b502               	lda 2,x
   555  4585 690000             	adc #0
   556  4588 d00f               	bne @split
   557  458a 98                 	tya
   558  458b 300c               	bmi @split
   559  458d e8                 	inx
   560  458e e8                 	inx
   561  458f e8                 	inx
   562  4590 e8                 	inx
   563  4591 e01800             	cpx #d5+4
   564  4594 d0e6               	bne @k
   565  4596 4c0646             	jmp dline_raw
   566                          @split:
   567                          	; in two at the middle (worked out without overflowing)
   568  4599 d416d414           	+PUSH32 d5
   569  459d d412d410           	+PUSH32 d4
   570  45a1 a20c00             	ldx #d3
   571  45a4 202045             	jsr gf_mid
   572  45a7 a5008514a5028516   	+MOV32 d0,d5			; the middle y
   573  45af d402d400           	+PUSH32 d0
   574  45b3 a20800             	ldx #d2
   575  45b6 202045             	jsr gf_mid
   576  45b9 a5008510a5028512   	+MOV32 d0,d4			; the middle x
   577  45c1 d402d400           	+PUSH32 d0
   578  45c5 206345             	jsr dline			; (x0, y0) to the middle
   579  45c8 68850868850a       	+POP32 d2
   580  45ce 68850c68850e       	+POP32 d3
   581  45d4 688510688512       	+POP32 d4
   582  45da 688514688516       	+POP32 d5
   583  45e0 4c6345             	jmp dline			; the middle to (x1, y1)
   584                          @r:
   585  45e3 60                 	rts
   586                          
   587                          ; the long at X = its absolute value, the long at X+8 = 1 or -1 (its sign)
   588                          gf_abss:
   589  45e4 a90100             	lda #1
   590  45e7 9508               	sta 8,x
   591  45e9 740a               	stz 10,x
   592  45eb b502               	lda 2,x
   593  45ed 1016               	bpl @r
   594  45ef a9ffff             	lda #$ffff
   595  45f2 9508               	sta 8,x
   596  45f4 950a               	sta 10,x
   597  45f6 38                 	sec
   598  45f7 a90000             	lda #0
   599  45fa f500               	sbc 0,x
   600  45fc 9500               	sta 0,x
   601  45fe a90000             	lda #0
   602  4601 f502               	sbc 2,x
   603  4603 9502               	sta 2,x
   604                          @r:
   605  4605 60                 	rts
   606                          
   607                          ; a line from (D2, D3) to (D4, D5), every end within +-16384 (Bresenham)
   608                          dline_raw:
   609  4606 38                 	sec
   610  4607 a510               	lda d4
   611  4609 e508               	sbc d2
   612  460b 8524               	sta a1
   613  460d a512               	lda d4+2
   614  460f e50a               	sbc d2+2
   615  4611 8526               	sta a1+2
   616  4613 a22400             	ldx #a1
   617  4616 20e445             	jsr gf_abss			; a1 = dx, a3 = sx
   618  4619 38                 	sec
   619  461a a514               	lda d5
   620  461c e50c               	sbc d3
   621  461e 8528               	sta a2
   622  4620 a516               	lda d5+2
   623  4622 e50e               	sbc d3+2
   624  4624 852a               	sta a2+2
   625  4626 a22800             	ldx #a2
   626  4629 20e445             	jsr gf_abss			; a4 = sy
   627  462c 38a90000e5288528...	+NEG32 a2			; -dy
   628  463b a5248518a526851a   	+MOV32 a1,d6
   629  4643 18a51865288518a5...	+ADD32 a2,d6			; err
   630                          @l:
   631  4650 202244             	jsr pset
   632  4653 a20800             	ldx #d2
   633  4656 205845             	jsr gf_eq
   634  4659 d008               	bne @s
   635  465b a20c00             	ldx #d3
   636  465e 205845             	jsr gf_eq
   637  4661 f05e               	beq @r
   638                          @s:
   639  4663 a518               	lda d6
   640  4665 0a                 	asl
   641  4666 8500               	sta d0
   642  4668 a51a               	lda d6+2
   643  466a 2a                 	rol
   644  466b 8502               	sta d0+2			; e2
   645  466d a500c528a502e52a...	+gf_slt d0,a2
   646  467a 301a               	bmi @n1
   647  467c 18a51865288518a5...	+ADD32 a2,d6
   648  4689 18a508652c8508a5...	+ADD32 a3,d2
   649                          @n1:
   650  4696 a524c500a526e502...	+gf_slt a1,d0
   651  46a3 30ab               	bmi @l
   652  46a5 18a51865248518a5...	+ADD32 a1,d6
   653  46b2 18a50c6530850ca5...	+ADD32 a4,d3
   654  46bf 808f               	bra @l
   655                          @r:
   656  46c1 60                 	rts
   657                          
   658                          ; d2-d5 = the first four arguments
   659                          gf_ldargs:
   660  46c2 a20000             	ldx #0
   661  46c5 a0c001             	ldy #D_GARG
   662                          @l:
   663  46c8 b738               	lda [a6],y
   664  46ca 9508               	sta d2,x
   665  46cc c8                 	iny
   666  46cd c8                 	iny
   667  46ce e8                 	inx
   668  46cf e8                 	inx
   669  46d0 e01000             	cpx #16
   670  46d3 d0f3               	bne @l
   671  46d5 60                 	rts
   672                          
   673                          ; PLOT(x, y [, color])
   674                          st_plot:
   675  46d6 a90200             	lda #2
   676  46d9 a20300             	ldx #3
   677  46dc 20ee46             	jsr gf_gac
   678  46df 4c2244             	jmp pset
   679                          
   680                          ; LINE(x1, y1, x2, y2 [, color])
   681                          st_gline:
   682  46e2 20e846             	jsr gfour
   683  46e5 4c6345             	jmp dline
   684                          
   685                          ; the four corners and the color of LINE, RECTANGLE and CIRCLE -> D2-D5, D7
   686                          gfour:
   687  46e8 a90400             	lda #4
   688  46eb a20500             	ldx #5
   689                          ; A to X arguments, the last one the color: gsetup, D7 = the color, D2-D5 = the arguments
   690                          gf_gac:
   691  46ee 48                 	pha
   692  46ef 207742             	jsr gf_ga
   693  46f2 20ea42             	jsr gsetup
   694  46f5 68                 	pla
   695  46f6 8500               	sta d0
   696  46f8 20ad43             	jsr gcolor
   697  46fb 4cc246             	jmp gf_ldargs
   698                          
   699                          ; put the corners in order: D2 <= D4, D3 <= D5
   700                          gorder:
   701  46fe a20800             	ldx #d2
   702  4701 200747             	jsr gf_ord
   703  4704 a20c00             	ldx #d3
   704                          ; swap the longs at X and X+8 if the one at X+8 is less (signed)
   705                          gf_ord:
   706  4707 b508               	lda 8,x
   707  4709 d500               	cmp 0,x
   708  470b b50a               	lda 10,x
   709  470d f502               	sbc 2,x
   710  470f 5003               	bvc @v
   711  4711 490080             	eor #$8000
   712                          @v:
   713  4714 3001               	bmi gf_swap
   714  4716 60                 	rts
   715                          ; swap the longs at X and X+8
   716                          gf_swap:
   717  4717 b500               	lda 0,x
   718  4719 b408               	ldy 8,x
   719  471b 9508               	sta 8,x
   720  471d 9400               	sty 0,x
   721  471f b502               	lda 2,x
   722  4721 b40a               	ldy 10,x
   723  4723 950a               	sta 10,x
   724  4725 9402               	sty 2,x
   725  4727 60                 	rts
   726                          
   727                          ; RECTANGLE(x1, y1, x2, y2 [, color])
   728                          st_rect:
   729  4728 20e846             	jsr gfour
   730  472b 20fe46             	jsr gorder
   731  472e 20b744             	jsr hline			; top
   732  4731 a20c00             	ldx #d3
   733  4734 201747             	jsr gf_swap
   734  4737 20b744             	jsr hline			; bottom
   735  473a a20c00             	ldx #d3
   736  473d 201747             	jsr gf_swap
   737  4740 d416d414           	+PUSH32 d5
   738  4744 d412d410           	+PUSH32 d4
   739  4748 d40ed40c           	+PUSH32 d3
   740  474c d40ad408           	+PUSH32 d2
   741  4750 a5088510a50a8512   	+MOV32 d2,d4
   742  4758 206345             	jsr dline			; left
   743  475b 68850868850a       	+POP32 d2
   744  4761 68850c68850e       	+POP32 d3
   745  4767 688510688512       	+POP32 d4
   746  476d 688514688516       	+POP32 d5
   747  4773 a5108508a512850a   	+MOV32 d4,d2
   748  477b 4c6345             	jmp dline			; right
   749                          
   750                          ; FILLRECTANGLE(x1, y1, x2, y2 [, color])
   751                          st_fillrect:
   752  477e 20e846             	jsr gfour
   753                          fillrect_core:
   754  4781 20fe46             	jsr gorder
   755  4784 a20c00             	ldx #d3				; only the rows on the screen
   756  4787 a0e601             	ldy #D_GH
   757  478a 209544             	jsr gf_clip
   758                          @l:
   759  478d a514c50ca516e50e...	+gf_slt d5,d3
   760  479a 300b               	bmi @r
   761  479c 20b744             	jsr hline
   762  479f e60cd002e60e       	+INC32 d3
   763  47a5 80e6               	bra @l
   764                          @r:
   765  47a7 60                 	rts
   766                          
   767                          ; CIRCLE(x1, y1, x2, y2 [, color]): the circle (or ellipse) that fits in the rectangle
   768                          st_circle:
   769  47a8 6418               	stz d6
   770  47aa 641a               	stz d6+2
   771  47ac 8007               	bra ellipse
   772                          ; FILLCIRCLE(x1, y1, x2, y2 [, color])
   773                          st_fillcircle:
   774  47ae a90100             	lda #1
   775  47b1 8518               	sta d6
   776  47b3 641a               	stz d6+2
   777                          
   778                          ; Alois Zingl's ellipse in a rectangle. D6 = 1 to fill. The rectangle can be at most 512
   779                          ; pixels wide and high (to keep the arithmetic in 32 bits)
   780                          ellipse:
   781  47b5 d41ad418           	+PUSH32 d6
   782  47b9 20e846             	jsr gfour
   783  47bc 68851868851a       	+POP32 d6
   784                          ellipse_core:
   785  47c2 20fe46             	jsr gorder
   786  47c5 a518               	lda d6
   787  47c7 85d8               	sta gf_efill
   788  47c9 38                 	sec
   789  47ca a510               	lda d4
   790  47cc e508               	sbc d2
   791  47ce 85c0               	sta gf_ea			; a
   792  47d0 a512               	lda d4+2
   793  47d2 e50a               	sbc d2+2
   794  47d4 d01f               	bne @big
   795  47d6 a5c0               	lda gf_ea
   796  47d8 c90102             	cmp #513
   797  47db b018               	bcs @big
   798  47dd 38                 	sec
   799  47de a514               	lda d5
   800  47e0 e50c               	sbc d3
   801  47e2 85c4               	sta gf_eb			; b
   802  47e4 a516               	lda d5+2
   803  47e6 e50e               	sbc d3+2
   804  47e8 d00b               	bne @big
   805  47ea 64c2               	stz gf_ea+2
   806  47ec 64c6               	stz gf_eb+2
   807  47ee a5c4               	lda gf_eb
   808  47f0 c90102             	cmp #513
   809  47f3 9003               	bcc @ok
   810                          @big:
   811  47f5 4c2b6f             	jmp bigellipse			; more than 512 across: row by row instead
   812                          @ok:
   813  47f8 290100             	and #1
   814  47fb 8518               	sta d6				; b1 = b & 1
   815  47fd 641a               	stz d6+2
   816                          	; dx = 4*(1-a)*b*b
   817  47ff a5c4               	lda gf_eb
   818  4801 8560               	sta rt_x
   819  4803 8564               	sta rt_y
   820  4805 200800             	jsr rt_mulu16			; b*b
   821  4808 a56885c8a56a85ca   	+MOV32 rt_r,gf_eb1
   822  4810 a5688560a56a8562   	+MOV32 rt_r,rt_x
   823  4818 a5c0               	lda gf_ea
   824  481a 38                 	sec
   825  481b e90100             	sbc #1
   826  481e 8564               	sta rt_y
   827  4820 a90000             	lda #0
   828  4823 e90000             	sbc #0
   829  4826 8566               	sta rt_y+2			; a-1
   830  4828 20f600             	jsr rt_mulu32			; (the low 32 bits)
   831  482b a56885cca56a85ce   	+MOV32 rt_r,gf_edx
   832  4833 06cc26ce           	+LSL32 gf_edx
   833  4837 06cc26ce           	+LSL32 gf_edx
   834  483b 38a90000e5cc85cc...	+NEG32 gf_edx
   835                          	; dy = 4*(b1+1)*a*a
   836  484a a5c0               	lda gf_ea
   837  484c 8560               	sta rt_x
   838  484e 8564               	sta rt_y
   839  4850 200800             	jsr rt_mulu16			; a*a
   840  4853 a56885dca56a85de   	+MOV32 rt_r,gf_eaa
   841  485b a56885d0a56a85d2   	+MOV32 rt_r,gf_edy
   842  4863 06d026d2           	+LSL32 gf_edy
   843  4867 06d026d2           	+LSL32 gf_edy
   844  486b a518               	lda d6
   845  486d f004               	beq @d1
   846  486f 06d026d2           	+LSL32 gf_edy
   847                          @d1:
   848                          	; err = dx + dy + b1*a*a
   849  4873 a5cc85d4a5ce85d6   	+MOV32 gf_edx,gf_eerr
   850  487b 18a5d465d085d4a5...	+ADD32 gf_edy,gf_eerr
   851  4888 a518               	lda d6
   852  488a f00d               	beq @e1
   853  488c 18a5d465dc85d4a5...	+ADD32 gf_eaa,gf_eerr
   854                          @e1:
   855                          	; y0 += (b+1)/2, y1 = y0 - b1
   856  4899 a5c4               	lda gf_eb
   857  489b 1a                 	inc
   858  489c 4a                 	lsr
   859  489d 18                 	clc
   860  489e 650c               	adc d3
   861  48a0 850c               	sta d3
   862  48a2 a50e               	lda d3+2
   863  48a4 690000             	adc #0
   864  48a7 850e               	sta d3+2
   865  48a9 38                 	sec
   866  48aa a50c               	lda d3
   867  48ac e518               	sbc d6
   868  48ae 8514               	sta d5
   869  48b0 a50e               	lda d3+2
   870  48b2 e90000             	sbc #0
   871  48b5 8516               	sta d5+2
   872                          	; a = 8*a*a, b1 = 8*b*b
   873  48b7 a5dc85c0a5de85c2   	+MOV32 gf_eaa,gf_ea
   874  48bf a20300             	ldx #3
   875                          @sh:
   876  48c2 06c026c2           	+LSL32 gf_ea
   877  48c6 06c826ca           	+LSL32 gf_eb1
   878  48ca ca                 	dex
   879  48cb d0f5               	bne @sh
   880  48cd a20e00             	ldx #14
   881                          @c:
   882  48d0 b508               	lda d2,x
   883  48d2 95b0               	sta gf_ex0,x
   884  48d4 ca                 	dex
   885  48d5 ca                 	dex
   886  48d6 10f8               	bpl @c
   887                          @loop:
   888  48d8 20d849             	jsr gf_eld			; d2 = x0, d3 = y0, d4 = x1
   889  48db 20e449             	jsr gf_row
   890  48de a5bc850ca5be850e   	+MOV32 gf_ey1,d3
   891  48e6 20e449             	jsr gf_row
   892  48e9 a5d4               	lda gf_eerr
   893  48eb 0a                 	asl
   894  48ec 8500               	sta d0
   895  48ee a5d6               	lda gf_eerr+2
   896  48f0 2a                 	rol
   897  48f1 8502               	sta d0+2			; e2
   898  48f3 a5d0c500a5d2e502...	+gf_slt gf_edy,d0
   899  4900 3028               	bmi @nx
   900  4902 e6b4d002e6b6       	+INC32 gf_ey0			; y step
   901  4908 a5bcd002c6bec6bc   	+DEC32 gf_ey1
   902  4910 18a5d065c085d0a5...	+ADD32 gf_ea,gf_edy
   903  491d 18a5d465d085d4a5...	+ADD32 gf_edy,gf_eerr
   904                          @nx:
   905  492a a500c5cca502e5ce...	+gf_slt d0,gf_edx
   906  4937 1019               	bpl @xs
   907  4939 a5d4               	lda gf_eerr
   908  493b 0a                 	asl
   909  493c 8504               	sta d1
   910  493e a5d6               	lda gf_eerr+2
   911  4940 2a                 	rol
   912  4941 8506               	sta d1+2
   913  4943 a5d0c504a5d2e506...	+gf_slt gf_edy,d1
   914  4950 1028               	bpl @ny
   915                          @xs:
   916  4952 e6b0d002e6b2       	+INC32 gf_ex0			; x step
   917  4958 a5b8d002c6bac6b8   	+DEC32 gf_ex1
   918  4960 18a5cc65c885cca5...	+ADD32 gf_eb1,gf_edx
   919  496d 18a5d465cc85d4a5...	+ADD32 gf_edx,gf_eerr
   920                          @ny:
   921  497a a5b8c5b0a5bae5b2...	+gf_slt gf_ex1,gf_ex0
   922  4987 3003               	bmi @tip
   923  4989 4cd848             	jmp @loop
   924                          	; flat ellipses: finish the tips
   925                          @tip:
   926  498c 38                 	sec
   927  498d a5b4               	lda gf_ey0
   928  498f e5bc               	sbc gf_ey1
   929  4991 8500               	sta d0
   930  4993 a5b6               	lda gf_ey0+2
   931  4995 e5be               	sbc gf_ey1+2
   932  4997 8502               	sta d0+2
   933  4999 a500c5c4a502e5c6...	+gf_slt d0,gf_eb
   934  49a6 102f               	bpl @done
   935  49a8 20d849             	jsr gf_eld
   936  49ab a508d002c60ac608   	+DEC32 d2
   937  49b3 e610d002e612       	+INC32 d4
   938  49b9 20e449             	jsr gf_row
   939  49bc e6b4d002e6b6       	+INC32 gf_ey0
   940  49c2 a5bc850ca5be850e   	+MOV32 gf_ey1,d3
   941  49ca 20e449             	jsr gf_row
   942  49cd a5bcd002c6bec6bc   	+DEC32 gf_ey1
   943  49d5 80b5               	bra @tip
   944                          @done:
   945  49d7 60                 	rts
   946                          
   947                          ; d2-d5 = the ellipse's x0, y0, x1, y1
   948                          gf_eld:
   949  49d8 a20e00             	ldx #14
   950                          @l:
   951  49db b5b0               	lda gf_ex0,x
   952  49dd 9508               	sta d2,x
   953  49df ca                 	dex
   954  49e0 ca                 	dex
   955  49e1 10f8               	bpl @l
   956  49e3 60                 	rts
   957                          
   958                          ; row D3: the points D2 and D4, or everything between them
   959                          gf_row:
   960  49e4 a5d8               	lda gf_efill
   961  49e6 f003               	beq @p
   962  49e8 4cb744             	jmp hline
   963                          @p:
   964  49eb 202244             	jsr pset
   965  49ee a20800             	ldx #d2
   966  49f1 201747             	jsr gf_swap
   967  49f4 202244             	jsr pset
   968  49f7 a20800             	ldx #d2
   969  49fa 4c1747             	jmp gf_swap
   970                          
   971                          ; ---------------------------------------------------------------- FP unit helpers
   972                          
   973                          ; FARG = A (a positive integer)
   974                          gf_argn:
   975  49fd 8504               	sta d1
   976  49ff 6406               	stz d1+2
   977  4a01 200c4a             	jsr gf_wri
   978  4a04 a96000             	lda #XA
   979  4a07 a24700             	ldx #FP_ILOAD-IO
   980  4a0a 8021               	bra gf_fa
   981                          ; FPINT = D1, sign extended
   982                          gf_wri:
   983  4a0c a504               	lda d1
   984  4a0e 8fd8fc1b           	sta FPINT
   985  4a12 a506               	lda d1+2
   986  4a14 8fdafc1b           	sta FPINT+2
   987  4a18 c90080             	cmp #$8000
   988  4a1b a90000             	lda #0
   989  4a1e 9001               	bcc @p
   990  4a20 3a                 	dec
   991                          @p:
   992  4a21 8fdcfc1b           	sta FPINT+4
   993  4a25 8fdefc1b           	sta FPINT+6
   994  4a29 60                 	rts
   995                          
   996                          ; FP command: X = the soft switch (FP_xxx - IO), the command X (gf_fx) or A (gf_fa)
   997                          gf_fx:
   998  4a2a a92000             	lda #X
   999                          gf_fa:
  1000  4a2d e220               	+A8
  1001  4a2f 9f00fc1b           	sta IO,x
  1002  4a33 c220               	+A16
  1003  4a35 60                 	rts
  1004                          
  1005                          ; FARG (A = xx) = the float at D_xx(A6)
  1006                          gf_argD:
  1007  4a36 206a4a             	jsr gf_ptr
  1008  4a39 a91000             	lda #FPARG-FPACC
  1009  4a3c 8006               	bra gf_get
  1010                          ; FACC = the float at D_xx(A6) (A = xx)
  1011                          gf_accD:
  1012  4a3e 206a4a             	jsr gf_ptr
  1013  4a41 a90000             	lda #0
  1014                          ; FACC (A = 0) or FARG (A = 16) = the float at (gf_p)
  1015                          gf_get:
  1016  4a44 8580               	sta gf_k
  1017  4a46 a00800             	ldy #8
  1018                          @l:
  1019  4a49 98                 	tya
  1020  4a4a 0580               	ora gf_k
  1021  4a4c aa                 	tax
  1022  4a4d b798               	lda [gf_p],y
  1023  4a4f 9fe0fc1b           	sta FPACC,x
  1024  4a53 88                 	dey
  1025  4a54 88                 	dey
  1026  4a55 10f2               	bpl @l
  1027  4a57 60                 	rts
  1028                          
  1029                          ; the float at D_xx(A6) (A = xx) = FACC
  1030                          gf_stD:
  1031  4a58 206a4a             	jsr gf_ptr
  1032  4a5b a00800             	ldy #8
  1033                          @l:
  1034  4a5e bb                 	tyx
  1035  4a5f bfe0fc1b           	lda FPACC,x
  1036  4a63 9798               	sta [gf_p],y
  1037  4a65 88                 	dey
  1038  4a66 88                 	dey
  1039  4a67 10f5               	bpl @l
  1040  4a69 60                 	rts
  1041                          
  1042                          ; gf_p = the address of D_xx(A6) (A = xx)
  1043                          gf_ptr:
  1044  4a6a 18                 	clc
  1045  4a6b 6538               	adc a6
  1046  4a6d 8598               	sta gf_p
  1047  4a6f a53a               	lda a6+2
  1048  4a71 690000             	adc #0
  1049  4a74 859a               	sta gf_p+2
  1050  4a76 60                 	rts
  1051                          
  1052                          ; FARG = FACC
  1053                          gf_a2r:
  1054  4a77 a20800             	ldx #8
  1055                          @l:
  1056  4a7a bfe0fc1b           	lda FPACC,x
  1057  4a7e 9ff0fc1b           	sta FPARG,x
  1058  4a82 ca                 	dex
  1059  4a83 ca                 	dex
  1060  4a84 10f4               	bpl @l
  1061  4a86 60                 	rts
  1062                          
  1063                          ; Z clear if FACC is negative
  1064                          gf_neg:
  1065  4a87 a25300             	ldx #FP_CLASS-IO
  1066  4a8a 202a4a             	jsr gf_fx
  1067  4a8d afbffc1b           	lda FPCOND
  1068  4a91 290200             	and #2
  1069  4a94 60                 	rts
  1070                          
  1071                          ; ---------------------------------------------------------------- gradients
  1072                          
  1073                          ; DITHER(0 or 1): gradients dithered (1, the start) or in plain bands (0)
  1074                          st_dither:
  1075  4a95 207e42             	jsr gf_arg1
  1076  4a98 a502               	lda d0+2
  1077  4a9a d012               	bne @fc
  1078  4a9c a500               	lda d0
  1079  4a9e c90200             	cmp #2
  1080  4aa1 b00b               	bcs @fc
  1081  4aa3 3a                 	dec				; 0: $ff, no dither
  1082  4aa4 a08207e2209738c2...	+STDB D_NODITHER
  1083  4aad 60                 	rts
  1084                          @fc:
  1085  4aae 4c2d81             	jmp fcerr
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
  1096  4ab1 6418               	stz d6
  1097  4ab3 641a               	stz d6+2
  1098  4ab5 8007               	bra grad
  1099                          st_gradcircle:
  1100  4ab7 a90100             	lda #1
  1101  4aba 8518               	sta d6
  1102  4abc 641a               	stz d6+2
  1103                          grad:
  1104  4abe a518               	lda d6
  1105  4ac0 48                 	pha
  1106  4ac1 a92800             	lda #'('
  1107  4ac4 203a42             	jsr gf_skip
  1108  4ac7 48                 	pha				; parentheses?
  1109  4ac8 a90000             	lda #0
  1110  4acb 48                 	pha				; the argument
  1111                          @al:
  1112  4acc 205442             	jsr gf_int32
  1113  4acf a301               	lda 1,s
  1114  4ad1 c90400             	cmp #4
  1115  4ad4 900d               	bcc @st				; a coordinate
  1116  4ad6 a506               	lda d1+2			; a color: 12 bits, $RGB
  1117  4ad8 d076               	bne @fc
  1118  4ada a504               	lda d1
  1119  4adc c90010             	cmp #$1000
  1120  4adf b06f               	bcs @fc
  1121  4ae1 a301               	lda 1,s
  1122                          @st:
  1123  4ae3 0a                 	asl
  1124  4ae4 0a                 	asl
  1125  4ae5 69c001             	adc #D_GARG
  1126  4ae8 a8                 	tay
  1127  4ae9 206c42             	jsr gf_std1
  1128  4aec a92c00850020c70f   	+EXPECT ','
  1129  4af4 68                 	pla
  1130  4af5 1a                 	inc
  1131  4af6 48                 	pha
  1132  4af7 c90600             	cmp #6
  1133  4afa 90d0               	bcc @al
  1134  4afc 68                 	pla
  1135                          	; the angle: 0-360
  1136  4afd 20f17f             	jsr evalnum
  1137  4b00 18a5386980008520...	+LEAD D_VA,a0
  1138  4b0f 203575             	jsr toflt
  1139  4b12 a98400             	lda #D_VA+4
  1140  4b15 203e4a             	jsr gf_accD
  1141  4b18 20874a             	jsr gf_neg
  1142  4b1b d033               	bne @fc				; negative
  1143  4b1d a96801             	lda #360
  1144  4b20 20fd49             	jsr gf_argn
  1145  4b23 a24f00             	ldx #FP_CMP-IO
  1146  4b26 202a4a             	jsr gf_fx
  1147  4b29 afbffc1b           	lda FPCOND
  1148  4b2d 290400             	and #4
  1149  4b30 d01e               	bne @fc				; over 360
  1150  4b32 68                 	pla
  1151  4b33 f008               	beq @np
  1152  4b35 a92900850020c70f   	+EXPECT ')'
  1153                          @np:
  1154  4b3d 20ea42             	jsr gsetup			; (not a graphics mode: Illegal function call)
  1155  4b40 68                 	pla
  1156  4b41 8518               	sta d6
  1157  4b43 641a               	stz d6+2
  1158  4b45 a0ea01b73829ff00   	+LDDB D_GDEEP
  1159  4b4d d004               	bne @go
  1160  4b4f 60                 	rts				; modes 0-2: nothing to do
  1161                          @fc:
  1162  4b50 4c2d81             	jmp fcerr
  1163                          @go:
  1164                          	; the direction: the start color at bearing a (0 = up, clockwise) means values grow
  1165                          	; toward the opposite side, along (-sin a, cos a) on the screen (y goes down). In
  1166                          	; fixed point, 4096 = 1
  1167  4b53 a98400             	lda #D_VA+4
  1168  4b56 203e4a             	jsr gf_accD
  1169  4b59 a97000             	lda #XA+16			; FARG = pi
  1170  4b5c a24000             	ldx #FP_INIT-IO
  1171  4b5f 202d4a             	jsr gf_fa
  1172  4b62 a24200             	ldx #FP_MUL-IO
  1173  4b65 202a4a             	jsr gf_fx
  1174  4b68 a9b400             	lda #180
  1175  4b6b 20fd49             	jsr gf_argn
  1176  4b6e a24300             	ldx #FP_DIV-IO
  1177  4b71 202a4a             	jsr gf_fx			; radians
  1178  4b74 a9a400             	lda #D_VC+4
  1179  4b77 20584a             	jsr gf_stD
  1180  4b7a a24a00             	ldx #FP_SIN-IO
  1181  4b7d 202a4a             	jsr gf_fx
  1182  4b80 203c4d             	jsr @fix
  1183  4b83 a90000             	lda #0
  1184  4b86 38                 	sec
  1185  4b87 e504               	sbc d1
  1186  4b89 a06807             	ldy #D_GDX
  1187  4b8c 9738               	sta [a6],y
  1188  4b8e a9a400             	lda #D_VC+4
  1189  4b91 203e4a             	jsr gf_accD
  1190  4b94 a24b00             	ldx #FP_COS-IO
  1191  4b97 202a4a             	jsr gf_fx
  1192  4b9a 203c4d             	jsr @fix
  1193  4b9d a504               	lda d1
  1194  4b9f a06a07             	ldy #D_GDY
  1195  4ba2 9738               	sta [a6],y
  1196                          	; the colors: $RGB, each channel 0-15 made 0-255 (so the blend can be dithered)
  1197  4ba4 a0d001             	ldy #D_GARG+16
  1198  4ba7 b738               	lda [a6],y
  1199  4ba9 8592               	sta gf_c0			; start
  1200  4bab a0d401             	ldy #D_GARG+20
  1201  4bae b738               	lda [a6],y
  1202  4bb0 8594               	sta gf_c1			; end
  1203  4bb2 a20000             	ldx #0				; red, then green, then blue
  1204                          @cl:
  1205  4bb5 a592               	lda gf_c0
  1206  4bb7 20644d             	jsr @n17
  1207  4bba 8580               	sta gf_k
  1208  4bbc 8a                 	txa
  1209  4bbd 18                 	clc
  1210  4bbe 697807             	adc #D_GC1
  1211  4bc1 a8                 	tay
  1212  4bc2 a580               	lda gf_k
  1213  4bc4 e220               	+A8
  1214  4bc6 9738               	sta [a6],y
  1215  4bc8 c220               	+A16
  1216  4bca a594               	lda gf_c1
  1217  4bcc 20644d             	jsr @n17
  1218  4bcf 38                 	sec
  1219  4bd0 e580               	sbc gf_k
  1220  4bd2 48                 	pha
  1221  4bd3 8a                 	txa
  1222  4bd4 0a                 	asl
  1223  4bd5 697c07             	adc #D_GDR
  1224  4bd8 a8                 	tay
  1225  4bd9 68                 	pla
  1226  4bda 9738               	sta [a6],y
  1227  4bdc a00400             	ldy #4
  1228                          @c4:
  1229  4bdf 0692               	asl gf_c0
  1230  4be1 0694               	asl gf_c1
  1231  4be3 88                 	dey
  1232  4be4 d0f9               	bne @c4
  1233  4be6 e8                 	inx
  1234  4be7 e00300             	cpx #3
  1235  4bea d0c9               	bne @cl
  1236                          	; the corners, in order
  1237  4bec 20c246             	jsr gf_ldargs
  1238  4bef 20fe46             	jsr gorder
  1239                          	; x and y parts of the value at the corners, 64 bits each: x0*dx x1*dx y0*dy y1*dy
  1240  4bf2 a20800             	ldx #d2
  1241  4bf5 a06807             	ldy #D_GDX
  1242  4bf8 20b14d             	jsr gf_m64
  1243  4bfb a2b000             	ldx #gf_p0
  1244  4bfe 201c4e             	jsr gf_stq
  1245  4c01 a21000             	ldx #d4
  1246  4c04 a06807             	ldy #D_GDX
  1247  4c07 20b14d             	jsr gf_m64
  1248  4c0a a2b800             	ldx #gf_p1
  1249  4c0d 201c4e             	jsr gf_stq
  1250  4c10 a20c00             	ldx #d3
  1251  4c13 a06a07             	ldy #D_GDY
  1252  4c16 20b14d             	jsr gf_m64
  1253  4c19 a2c000             	ldx #gf_p2
  1254  4c1c 201c4e             	jsr gf_stq
  1255  4c1f a21400             	ldx #d5
  1256  4c22 a06a07             	ldy #D_GDY
  1257  4c25 20b14d             	jsr gf_m64
  1258  4c28 a2c800             	ldx #gf_p3
  1259  4c2b 201c4e             	jsr gf_stq
  1260  4c2e a518               	lda d6
  1261  4c30 d016               	bne @ell
  1262                          	; a rectangle: the smallest and largest of the corners' sums
  1263  4c32 6496               	stz gf_mf
  1264  4c34 20714d             	jsr @mm
  1265  4c37 a2d000             	ldx #gf_mn
  1266  4c3a 201c4e             	jsr gf_stq			; the min
  1267  4c3d a90080             	lda #$8000
  1268  4c40 8596               	sta gf_mf
  1269  4c42 20714d             	jsr @mm				; the max
  1270  4c45 829400             	brl @range
  1271                          @ell:
  1272                          	; an ellipse: the middle +- sqrt(A^2 + B^2), A and B half the x and y spans
  1273  4c48 a2b800             	ldx #gf_p1
  1274  4c4b 200b4e             	jsr gf_ldq
  1275  4c4e a2b000             	ldx #gf_p0
  1276  4c51 20474e             	jsr gf_subq
  1277  4c54 20784e             	jsr gf_asrq			; A
  1278  4c57 20954d             	jsr @sq
  1279  4c5a a9a400             	lda #D_VC+4
  1280  4c5d 20584a             	jsr gf_stD
  1281  4c60 a2c800             	ldx #gf_p3
  1282  4c63 200b4e             	jsr gf_ldq
  1283  4c66 a2c000             	ldx #gf_p2
  1284  4c69 20474e             	jsr gf_subq
  1285  4c6c 20784e             	jsr gf_asrq			; B
  1286  4c6f 20954d             	jsr @sq
  1287  4c72 a9a400             	lda #D_VC+4
  1288  4c75 20364a             	jsr gf_argD
  1289  4c78 a24400             	ldx #FP_ADD-IO
  1290  4c7b 202a4a             	jsr gf_fx
  1291  4c7e a92100             	lda #X+1			; sqrt
  1292  4c81 a25200             	ldx #FP_FUNC-IO
  1293  4c84 202d4a             	jsr gf_fa
  1294  4c87 a92700             	lda #X+7			; rounded
  1295  4c8a a25200             	ldx #FP_FUNC-IO
  1296  4c8d 202d4a             	jsr gf_fa
  1297  4c90 a25400             	ldx #FP_ISAVEC-IO
  1298  4c93 202a4a             	jsr gf_fx
  1299  4c96 a20600             	ldx #6
  1300                          @fq:
  1301  4c99 bfd8fc1b           	lda FPINT,x
  1302  4c9d 95a8               	sta gf_t,x			; e
  1303  4c9f ca                 	dex
  1304  4ca0 ca                 	dex
  1305  4ca1 10f6               	bpl @fq
  1306  4ca3 a2b000             	ldx #gf_p0			; the middle: the sum of all four, halved
  1307  4ca6 200b4e             	jsr gf_ldq
  1308  4ca9 a2b800             	ldx #gf_p1
  1309  4cac 202d4e             	jsr gf_addq
  1310  4caf a2c000             	ldx #gf_p2
  1311  4cb2 202d4e             	jsr gf_addq
  1312  4cb5 a2c800             	ldx #gf_p3
  1313  4cb8 202d4e             	jsr gf_addq
  1314  4cbb 20784e             	jsr gf_asrq
  1315  4cbe a2d800             	ldx #gf_mx
  1316  4cc1 201c4e             	jsr gf_stq
  1317  4cc4 a2a800             	ldx #gf_t
  1318  4cc7 20474e             	jsr gf_subq			; middle - e
  1319  4cca a2d000             	ldx #gf_mn
  1320  4ccd 201c4e             	jsr gf_stq
  1321  4cd0 a2d800             	ldx #gf_mx
  1322  4cd3 200b4e             	jsr gf_ldq
  1323  4cd6 a2a800             	ldx #gf_t
  1324  4cd9 202d4e             	jsr gf_addq			; middle + e
  1325                          @range:
  1326                          	; Q = the max: the range is max - min
  1327  4cdc a2d000             	ldx #gf_mn
  1328  4cdf 20474e             	jsr gf_subq
  1329  4ce2 a08c07             	ldy #D_GRANGE
  1330  4ce5 a2a000             	ldx #gf_q
  1331  4ce8 20864e             	jsr gf_xput
  1332  4ceb a08407             	ldy #D_GMIN
  1333  4cee a2d000             	ldx #gf_mn
  1334  4cf1 20864e             	jsr gf_xput
  1335  4cf4 6480               	stz gf_k			; the shift that brings it under 65536
  1336                          @sh:
  1337  4cf6 a5a2               	lda gf_q+2
  1338  4cf8 05a4               	ora gf_q+4
  1339  4cfa 05a6               	ora gf_q+6
  1340  4cfc f00c               	beq @sd
  1341  4cfe 46a6               	lsr gf_q+6
  1342  4d00 66a4               	ror gf_q+4
  1343  4d02 66a2               	ror gf_q+2
  1344  4d04 66a0               	ror gf_q
  1345  4d06 e680               	inc gf_k
  1346  4d08 80ec               	bra @sh
  1347                          @sd:
  1348  4d0a a580               	lda gf_k
  1349  4d0c a07407             	ldy #D_GSHIFT
  1350  4d0f 9738               	sta [a6],y
  1351  4d11 a5a0               	lda gf_q
  1352  4d13 a07607             	ldy #D_GRNG16
  1353  4d16 9738               	sta [a6],y
  1354  4d18 a9ff00             	lda #$ff
  1355  4d1b a06607e2209738c2...	+STDB D_GRAD
  1356  4d24 a518               	lda d6
  1357  4d26 d005               	bne @c
  1358  4d28 208147             	jsr fillrect_core
  1359  4d2b 8003               	bra @done
  1360                          @c:
  1361  4d2d 20c247             	jsr ellipse_core		; (D6 = 1: filled)
  1362                          @done:
  1363  4d30 a06607e220a90097...	+CLRDB D_GRAD
  1364  4d3b 60                 	rts
  1365                          ; FACC * 4096, rounded -> D1
  1366                          @fix:
  1367  4d3c a90010             	lda #4096
  1368  4d3f 20fd49             	jsr gf_argn
  1369  4d42 a24200             	ldx #FP_MUL-IO
  1370  4d45 202a4a             	jsr gf_fx
  1371  4d48 a92700             	lda #X+7
  1372  4d4b a25200             	ldx #FP_FUNC-IO
  1373  4d4e 202d4a             	jsr gf_fa
  1374  4d51 a25400             	ldx #FP_ISAVEC-IO
  1375  4d54 202a4a             	jsr gf_fx
  1376  4d57 afd8fc1b           	lda FPINT
  1377  4d5b 8504               	sta d1
  1378  4d5d afdafc1b           	lda FPINT+2
  1379  4d61 8506               	sta d1+2
  1380  4d63 60                 	rts
  1381                          ; the channel in bits 8-11 of A, 0-15, made 0-255
  1382                          @n17:
  1383  4d64 eb                 	xba
  1384  4d65 290f00             	and #15
  1385  4d68 8584               	sta gf_sg
  1386  4d6a 0a                 	asl
  1387  4d6b 0a                 	asl
  1388  4d6c 0a                 	asl
  1389  4d6d 0a                 	asl
  1390  4d6e 0584               	ora gf_sg
  1391  4d70 60                 	rts
  1392                          ; Q = the min (gf_mf = 0) or max ($8000) of x0*dx and x1*dx, plus that of y0*dy and y1*dy
  1393                          @mm:
  1394  4d71 a2b000             	ldx #gf_p0
  1395  4d74 200b4e             	jsr gf_ldq
  1396  4d77 a2b800             	ldx #gf_p1
  1397  4d7a 20034e             	jsr gf_mmq
  1398  4d7d a2a800             	ldx #gf_t
  1399  4d80 201c4e             	jsr gf_stq
  1400  4d83 a2c000             	ldx #gf_p2
  1401  4d86 200b4e             	jsr gf_ldq
  1402  4d89 a2c800             	ldx #gf_p3
  1403  4d8c 20034e             	jsr gf_mmq
  1404  4d8f a2a800             	ldx #gf_t
  1405  4d92 4c2d4e             	jmp gf_addq
  1406                          ; Q (a 64 bit integer) squared, as a float in FACC
  1407                          @sq:
  1408  4d95 a20600             	ldx #6
  1409                          @sl:
  1410  4d98 b5a0               	lda gf_q,x
  1411  4d9a 9fd8fc1b           	sta FPINT,x
  1412  4d9e ca                 	dex
  1413  4d9f ca                 	dex
  1414  4da0 10f6               	bpl @sl
  1415  4da2 a24700             	ldx #FP_ILOAD-IO
  1416  4da5 202a4a             	jsr gf_fx
  1417  4da8 20774a             	jsr gf_a2r
  1418  4dab a24200             	ldx #FP_MUL-IO
  1419  4dae 4c2a4a             	jmp gf_fx
  1420                          
  1421                          ; Q (gf_q, 64 bits) = the long at X (32 bits, signed) * the word at D_yy(A6) (Y = yy,
  1422                          ; signed)
  1423                          gf_m64:
  1424  4db1 6484               	stz gf_sg
  1425  4db3 b500               	lda 0,x
  1426  4db5 8560               	sta rt_x
  1427  4db7 b502               	lda 2,x
  1428  4db9 8562               	sta rt_x+2
  1429  4dbb 1011               	bpl @a
  1430  4dbd 38a90000e5608560...	+NEG32 rt_x
  1431  4dcc e684               	inc gf_sg
  1432                          @a:
  1433  4dce 6466               	stz rt_y+2
  1434  4dd0 b738               	lda [a6],y
  1435  4dd2 1006               	bpl @b
  1436  4dd4 49ffff             	eor #$ffff
  1437  4dd7 1a                 	inc
  1438  4dd8 e684               	inc gf_sg
  1439                          @b:
  1440  4dda 8564               	sta rt_y
  1441  4ddc 20f600             	jsr rt_mulu32
  1442  4ddf a20600             	ldx #6
  1443                          @c:
  1444  4de2 b568               	lda rt_r,x
  1445  4de4 95a0               	sta gf_q,x
  1446  4de6 ca                 	dex
  1447  4de7 ca                 	dex
  1448  4de8 10f8               	bpl @c
  1449  4dea a584               	lda gf_sg
  1450  4dec 4a                 	lsr
  1451  4ded 9013               	bcc @r
  1452  4def a20000             	ldx #0				; Q = -Q
  1453  4df2 38                 	sec
  1454                          @n:
  1455  4df3 a90000             	lda #0
  1456  4df6 f5a0               	sbc gf_q,x
  1457  4df8 95a0               	sta gf_q,x
  1458  4dfa e8                 	inx
  1459  4dfb e8                 	inx
  1460  4dfc 8a                 	txa
  1461  4dfd 290800             	and #8
  1462  4e00 f0f1               	beq @n
  1463                          @r:
  1464  4e02 60                 	rts
  1465                          
  1466                          ; Q = the smaller (gf_mf = 0) or the larger (gf_mf = $8000) of Q and the 64 bits at X
  1467                          ; (signed)
  1468                          gf_mmq:
  1469  4e03 20614e             	jsr gf_cmpq
  1470  4e06 4596               	eor gf_mf
  1471  4e08 1001               	bpl gf_ldq
  1472  4e0a 60                 	rts
  1473                          ; Q = the 64 bits at X (direct page)
  1474                          gf_ldq:
  1475  4e0b b500               	lda 0,x
  1476  4e0d 85a0               	sta gf_q
  1477  4e0f b502               	lda 2,x
  1478  4e11 85a2               	sta gf_q+2
  1479  4e13 b504               	lda 4,x
  1480  4e15 85a4               	sta gf_q+4
  1481  4e17 b506               	lda 6,x
  1482  4e19 85a6               	sta gf_q+6
  1483  4e1b 60                 	rts
  1484                          ; the 64 bits at X = Q
  1485                          gf_stq:
  1486  4e1c a5a0               	lda gf_q
  1487  4e1e 9500               	sta 0,x
  1488  4e20 a5a2               	lda gf_q+2
  1489  4e22 9502               	sta 2,x
  1490  4e24 a5a4               	lda gf_q+4
  1491  4e26 9504               	sta 4,x
  1492  4e28 a5a6               	lda gf_q+6
  1493  4e2a 9506               	sta 6,x
  1494  4e2c 60                 	rts
  1495                          ; Q = Q + the 64 bits at X
  1496                          gf_addq:
  1497  4e2d 18                 	clc
  1498  4e2e a5a0               	lda gf_q
  1499  4e30 7500               	adc 0,x
  1500  4e32 85a0               	sta gf_q
  1501  4e34 a5a2               	lda gf_q+2
  1502  4e36 7502               	adc 2,x
  1503  4e38 85a2               	sta gf_q+2
  1504  4e3a a5a4               	lda gf_q+4
  1505  4e3c 7504               	adc 4,x
  1506  4e3e 85a4               	sta gf_q+4
  1507  4e40 a5a6               	lda gf_q+6
  1508  4e42 7506               	adc 6,x
  1509  4e44 85a6               	sta gf_q+6
  1510  4e46 60                 	rts
  1511                          ; Q = Q - the 64 bits at X
  1512                          gf_subq:
  1513  4e47 38                 	sec
  1514  4e48 a5a0               	lda gf_q
  1515  4e4a f500               	sbc 0,x
  1516  4e4c 85a0               	sta gf_q
  1517  4e4e a5a2               	lda gf_q+2
  1518  4e50 f502               	sbc 2,x
  1519  4e52 85a2               	sta gf_q+2
  1520  4e54 a5a4               	lda gf_q+4
  1521  4e56 f504               	sbc 4,x
  1522  4e58 85a4               	sta gf_q+4
  1523  4e5a a5a6               	lda gf_q+6
  1524  4e5c f506               	sbc 6,x
  1525  4e5e 85a6               	sta gf_q+6
  1526  4e60 60                 	rts
  1527                          ; N set (and bit 15 of A) if Q < the 64 bits at X (signed)
  1528                          gf_cmpq:
  1529  4e61 38                 	sec
  1530  4e62 a5a0               	lda gf_q
  1531  4e64 f500               	sbc 0,x
  1532  4e66 a5a2               	lda gf_q+2
  1533  4e68 f502               	sbc 2,x
  1534  4e6a a5a4               	lda gf_q+4
  1535  4e6c f504               	sbc 4,x
  1536  4e6e a5a6               	lda gf_q+6
  1537  4e70 f506               	sbc 6,x
  1538  4e72 5003               	bvc @v
  1539  4e74 490080             	eor #$8000
  1540                          @v:
  1541  4e77 60                 	rts
  1542                          ; Q = Q / 2 (signed)
  1543                          gf_asrq:
  1544  4e78 a5a6               	lda gf_q+6
  1545  4e7a c90080             	cmp #$8000
  1546  4e7d 66a6               	ror gf_q+6
  1547  4e7f 66a4               	ror gf_q+4
  1548  4e81 66a2               	ror gf_q+2
  1549  4e83 66a0               	ror gf_q
  1550  4e85 60                 	rts
  1551                          ; the 64 bits at D_yy(A6) (Y = yy) = the 64 bits at X (direct page)
  1552                          gf_xput:
  1553  4e86 a90400             	lda #4
  1554  4e89 8584               	sta gf_sg
  1555                          @l:
  1556  4e8b b500               	lda 0,x
  1557  4e8d 9738               	sta [a6],y
  1558  4e8f e8                 	inx
  1559  4e90 e8                 	inx
  1560  4e91 c8                 	iny
  1561  4e92 c8                 	iny
  1562  4e93 c684               	dec gf_sg
  1563  4e95 d0f4               	bne @l
  1564  4e97 60                 	rts
  1565                          ; the 64 bits at X (direct page) = the 64 bits at D_yy(A6) (Y = yy)
  1566                          gf_xget:
  1567  4e98 a90400             	lda #4
  1568  4e9b 8584               	sta gf_sg
  1569                          @l:
  1570  4e9d b738               	lda [a6],y
  1571  4e9f 9500               	sta 0,x
  1572  4ea1 e8                 	inx
  1573  4ea2 e8                 	inx
  1574  4ea3 c8                 	iny
  1575  4ea4 c8                 	iny
  1576  4ea5 c684               	dec gf_sg
  1577  4ea7 d0f4               	bne @l
  1578  4ea9 60                 	rts
  1579                          
  1580                          ; the gradient's color at (D2, D3) -> D0 (a 4096 color pixel, not swapped: see the top).
  1581                          ; keeps everything else
  1582                          gradpix:
  1583  4eaa a508               	lda d2
  1584  4eac 8560               	sta rt_x
  1585  4eae a06807             	ldy #D_GDX
  1586  4eb1 b738               	lda [a6],y
  1587  4eb3 8564               	sta rt_y
  1588  4eb5 203100             	jsr rt_muls16
  1589  4eb8 a56885a0a56a85a2   	+MOV32 rt_r,gf_q
  1590  4ec0 a50c               	lda d3
  1591  4ec2 8560               	sta rt_x
  1592  4ec4 a06a07             	ldy #D_GDY
  1593  4ec7 b738               	lda [a6],y
  1594  4ec9 8564               	sta rt_y
  1595  4ecb 203100             	jsr rt_muls16
  1596  4ece 18a5a0656885a0a5...	+ADD32 rt_r,gf_q		; the value here (64 bits)
  1597  4edb a5a2               	lda gf_q+2
  1598  4edd c90080             	cmp #$8000
  1599  4ee0 a90000             	lda #0
  1600  4ee3 9001               	bcc @x
  1601  4ee5 3a                 	dec
  1602                          @x:
  1603  4ee6 85a4               	sta gf_q+4
  1604  4ee8 85a6               	sta gf_q+6
  1605  4eea a20000             	ldx #0				; how far along from the start
  1606  4eed a08407             	ldy #D_GMIN
  1607  4ef0 38                 	sec
  1608                          @s:
  1609  4ef1 b5a0               	lda gf_q,x
  1610  4ef3 f738               	sbc [a6],y
  1611  4ef5 95a0               	sta gf_q,x
  1612  4ef7 c8                 	iny
  1613  4ef8 c8                 	iny
  1614  4ef9 e8                 	inx
  1615  4efa e8                 	inx
  1616  4efb 8a                 	txa
  1617  4efc 290800             	and #8
  1618  4eff f0f0               	beq @s
  1619  4f01 a5a6               	lda gf_q+6
  1620  4f03 1008               	bpl @p
  1621  4f05 64a0               	stz gf_q
  1622  4f07 64a2               	stz gf_q+2
  1623  4f09 64a4               	stz gf_q+4
  1624  4f0b 64a6               	stz gf_q+6
  1625                          @p:
  1626  4f0d a20000             	ldx #0				; no further than the end
  1627  4f10 a08c07             	ldy #D_GRANGE
  1628  4f13 38                 	sec
  1629                          @c:
  1630  4f14 b738               	lda [a6],y
  1631  4f16 f5a0               	sbc gf_q,x
  1632  4f18 c8                 	iny
  1633  4f19 c8                 	iny
  1634  4f1a e8                 	inx
  1635  4f1b e8                 	inx
  1636  4f1c 8a                 	txa
  1637  4f1d 290800             	and #8
  1638  4f20 f0f2               	beq @c
  1639  4f22 b009               	bcs @q
  1640  4f24 a08c07             	ldy #D_GRANGE
  1641  4f27 a2a000             	ldx #gf_q
  1642  4f2a 20984e             	jsr gf_xget
  1643                          @q:
  1644  4f2d 6486               	stz gf_f			; the fraction, 0-256
  1645  4f2f a07607             	ldy #D_GRNG16
  1646  4f32 b738               	lda [a6],y
  1647  4f34 f033               	beq @f
  1648  4f36 8564               	sta rt_y
  1649  4f38 a07407             	ldy #D_GSHIFT			; shift right: then it's under 65536
  1650  4f3b b738               	lda [a6],y
  1651  4f3d aa                 	tax
  1652                          @sl:
  1653  4f3e ca                 	dex
  1654  4f3f 300a               	bmi @sd
  1655  4f41 46a6               	lsr gf_q+6
  1656  4f43 66a4               	ror gf_q+4
  1657  4f45 66a2               	ror gf_q+2
  1658  4f47 66a0               	ror gf_q
  1659  4f49 80f3               	bra @sl
  1660                          @sd:
  1661  4f4b a5a0               	lda gf_q			; (that, 16 bits) << 8 / the range
  1662  4f4d eb                 	xba
  1663  4f4e aa                 	tax
  1664  4f4f 2900ff             	and #$ff00
  1665  4f52 8560               	sta rt_x
  1666  4f54 8a                 	txa
  1667  4f55 29ff00             	and #$00ff
  1668  4f58 8562               	sta rt_x+2
  1669  4f5a 206300             	jsr rt_divu16
  1670  4f5d a568               	lda rt_r
  1671  4f5f c90101             	cmp #257
  1672  4f62 9003               	bcc @fs
  1673  4f64 a90001             	lda #256
  1674                          @fs:
  1675  4f67 8586               	sta gf_f
  1676                          @f:
  1677                          	; the dither for this pixel
  1678  4f69 a50c               	lda d3
  1679  4f6b 290300             	and #3
  1680  4f6e 0a                 	asl
  1681  4f6f 0a                 	asl
  1682  4f70 8580               	sta gf_k
  1683  4f72 a508               	lda d2
  1684  4f74 290300             	and #3
  1685  4f77 0580               	ora gf_k
  1686  4f79 aa                 	tax
  1687  4f7a a90800             	lda #8				; no dither: round to the nearest level
  1688  4f7d 8588               	sta gf_dt
  1689  4f7f a08207b73829ff00   	+LDDB D_NODITHER
  1690  4f87 d008               	bne @nd
  1691  4f89 bde04f             	lda gf_bayer,x
  1692  4f8c 29ff00             	and #$00ff
  1693  4f8f 8588               	sta gf_dt
  1694                          @nd:
  1695                          	; each channel: start + (end - start) * f / 256, then 8 bits -> 4
  1696  4f91 6400               	stz d0				; the pixel
  1697  4f93 6402               	stz d0+2
  1698  4f95 a20000             	ldx #0
  1699                          @ch:
  1700  4f98 da                 	phx
  1701  4f99 8a                 	txa
  1702  4f9a 0a                 	asl
  1703  4f9b 697c07             	adc #D_GDR
  1704  4f9e a8                 	tay
  1705  4f9f b738               	lda [a6],y
  1706  4fa1 8560               	sta rt_x
  1707  4fa3 a586               	lda gf_f
  1708  4fa5 8564               	sta rt_y
  1709  4fa7 203100             	jsr rt_muls16
  1710  4faa a569               	lda rt_r+1			; (asr 8, the low word)
  1711  4fac 8580               	sta gf_k
  1712  4fae a301               	lda 1,s
  1713  4fb0 18                 	clc
  1714  4fb1 697807             	adc #D_GC1
  1715  4fb4 a8                 	tay
  1716  4fb5 b738               	lda [a6],y
  1717  4fb7 29ff00             	and #$00ff
  1718  4fba 18                 	clc
  1719  4fbb 6580               	adc gf_k
  1720  4fbd 18                 	clc
  1721  4fbe 6588               	adc gf_dt			; dither
  1722  4fc0 4a                 	lsr
  1723  4fc1 4a                 	lsr
  1724  4fc2 4a                 	lsr
  1725  4fc3 4a                 	lsr
  1726  4fc4 c91000             	cmp #16
  1727  4fc7 9003               	bcc @cc
  1728  4fc9 a90f00             	lda #15
  1729                          @cc:
  1730  4fcc 8580               	sta gf_k
  1731  4fce a500               	lda d0
  1732  4fd0 0a                 	asl
  1733  4fd1 0a                 	asl
  1734  4fd2 0a                 	asl
  1735  4fd3 0a                 	asl
  1736  4fd4 0580               	ora gf_k
  1737  4fd6 8500               	sta d0
  1738  4fd8 fa                 	plx
  1739  4fd9 e8                 	inx
  1740  4fda e00300             	cpx #3
  1741  4fdd d0b9               	bne @ch
  1742  4fdf 60                 	rts
  1743                          gf_bayer:
  1744  4fe0 0008020a0c040e06...	!byte 0,8,2,10, 12,4,14,6, 3,11,1,9, 15,7,13,5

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
    37  4ff0 a02800b7388520c8...	+LDD32 D_CURLIN,a0
    38  4ffd a00200             	ldy #LNUM
    39  5000 b720               	lda [a0],y
    40  5002 c8                 	iny
    41  5003 c8                 	iny
    42  5004 3720               	and [a0],y
    43  5006 1a                 	inc				; DIRECT ($ffffffff)?
    44  5007 d006               	bne +
    45  5009 a918004cc91c       	+ERROR E_ID
    46  500f 20fe56             +	jsr df_peek
    47  5012 a2cc00             	ldx #TK_FN
    48  5015 c9cc00             	cmp #TK_FN
    49  5018 f00e               	beq @ok
    50  501a a2c000             	ldx #TK_PROC
    51  501d c9c000             	cmp #TK_PROC
    52  5020 f006               	beq @ok
    53                          @sn:
    54  5022 a900004cc91c       	+ERROR E_SN
    55                          @ok:
    56  5028 8618               	stx d6
    57  502a 641a               	stz d6+2
    58  502c e634d002e636       	+INC32 a5
    59  5032 d418               	pei (d6)
    60  5034 205835             	jsr getname
    61  5037 68                 	pla
    62  5038 8518               	sta d6
    63  503a 641a               	stz d6+2
    64  503c c9c000             	cmp #TK_PROC
    65  503f d007               	bne @k
    66  5041 a90500             	lda #K_PROC
    67  5044 851c               	sta d7
    68  5046 641e               	stz d7+2
    69                          @k:
    70  5048 a51c               	lda d7
    71  504a 094000             	ora #$40
    72  504d 851c               	sta d7
    73  504f d418               	pei (d6)
    74  5051 203536             	jsr findvar
    75  5054 a5200522           	+TST32 a0
    76  5058 f005               	beq @new
    77  505a 20e336             	jsr vardata
    78  505d 800d               	bra @set
    79                          @new:
    80  505f a908008518a90000...	+LDI32 8,d6
    81  5069 202037             	jsr newvar
    82                          @set:
    83  506c 68                 	pla
    84  506d 8518               	sta d6
    85  506f 641a               	stz d6+2
    86  5071 a534               	lda a5				; the parameters, then = expression or the body
    87  5073 8724               	sta [a1]
    88  5075 a00200             	ldy #2
    89  5078 a536               	lda a5+2
    90  507a 9724               	sta [a1],y
    91  507c a02800             	ldy #D_CURLIN
    92  507f b738               	lda [a6],y
    93  5081 aa                 	tax
    94  5082 c8                 	iny
    95  5083 c8                 	iny
    96  5084 b738               	lda [a6],y
    97  5086 a00600             	ldy #6
    98  5089 9724               	sta [a1],y
    99  508b 88                 	dey
   100  508c 88                 	dey
   101  508d 8a                 	txa
   102  508e 9724               	sta [a1],y
   103                          	; past the parameters
   104  5090 20fe56             	jsr df_peek
   105  5093 c92800             	cmp #'('
   106  5096 d014               	bne @np
   107                          @pp:
   108  5098 a73429ff00         	+GETC a5
   109  509d aa                 	tax
   110  509e e634d002e636       	+INC32 a5
   111  50a4 8a                 	txa
   112  50a5 f028               	beq @sn1
   113  50a7 c92900             	cmp #')'
   114  50aa d0ec               	bne @pp
   115                          @np:
   116  50ac 20fe56             	jsr df_peek
   117  50af c93d00             	cmp #'='
   118  50b2 d021               	bne @multi
   119  50b4 a518               	lda d6
   120  50b6 c9c000             	cmp #TK_PROC
   121  50b9 f014               	beq @sn1
   122  50bb a5348520a5368522   	+MOV32 a5,a0			; one line: nothing to run here
   123  50c3 202710             	jsr skipstmt
   124  50c6 a5208534a5228536   	+MOV32 a0,a5
   125  50ce 60                 	rts
   126                          @sn1:
   127  50cf a900004cc91c       	+ERROR E_SN
   128                          @multi:
   129                          	; running into a multi-line definition: go past its END FN / END PROC
   130  50d5 a5348520a5368522   	+MOV32 a5,a0
   131  50dd a02800b7388524c8...	+LDD32 D_CURLIN,a1
   132  50ea 64146416           	+CLR32 d5			; block IF depth
   133  50ee 202710             	jsr skipstmt
   134                          @l:
   135  50f1 207910             	jsr nextstmt
   136  50f4 a500               	lda d0
   137  50f6 3077               	bmi @df
   138  50f8 200757             	jsr df_pk0
   139  50fb c98a00             	cmp #TK_IF
   140  50fe f04a               	beq @if
   141  5100 c9a300             	cmp #TK_ENDIF
   142  5103 f057               	beq @endif
   143  5105 c98000             	cmp #TK_END
   144  5108 d060               	bne @n
   145  510a a5140516           	+TST32 d5
   146  510e d05a               	bne @n
   147  5110 a00100             	ldy #1
   148                          @e:
   149  5113 b720               	lda [a0],y
   150  5115 29ff00             	and #$00ff
   151  5118 c8                 	iny
   152  5119 c92000             	cmp #' '
   153  511c f0f5               	beq @e
   154  511e c518               	cmp d6
   155  5120 d048               	bne @n
   156  5122 98                 	tya				; found: carry on after it
   157  5123 18                 	clc
   158  5124 6520               	adc a0
   159  5126 8534               	sta a5
   160  5128 a522               	lda a0+2
   161  512a 690000             	adc #0
   162  512d 8536               	sta a5+2
   163  512f a02800a5249738c8...	+STD32 a1,D_CURLIN
   164  513c a05800e220a90097...	+CLRDB D_SLIF
   165  5147 4c3d1b             	jmp after_stmt
   166                          @if:
   167  514a 20a728             	jsr isblockif
   168  514d a500               	lda d0
   169  514f d006               	bne @ie
   170  5151 e614d002e616       	+INC32 d5
   171                          @ie:
   172  5157 206910             	jsr skipeol
   173  515a 8095               	bra @l
   174                          @endif:
   175  515c a5140516           	+TST32 d5
   176  5160 f008               	beq @n
   177  5162 a514d002c616c614   	+DEC32 d5
   178                          @n:
   179  516a 202710             	jsr skipstmt
   180  516d 8082               	bra @l
   181                          @df:
   182  516f a91b004cc91c       	+ERROR E_DF
   183                          
   184                          ; the definition of FN/PROC D_NAME of kind D7 ($40 set) -> A1 = its data (pointer to the
   185                          ; parameters, line). If it hasn't been DEFined yet, it's looked for in the program
   186                          udef:
   187  5175 203536             	jsr findvar
   188  5178 a5200522           	+TST32 a0
   189  517c f003               	beq +
   190  517e 4ce336             	jmp vardata
   191  5181 d41ad418           +	+PUSH32 d6
   192  5185 d41ed41c           	+PUSH32 d7
   193  5189 a9cc00             	lda #TK_FN
   194  518c a61c               	ldx d7
   195  518e e04500             	cpx #$40+K_PROC
   196  5191 d003               	bne +
   197  5193 a9c000             	lda #TK_PROC
   198  5196 8518               +	sta d6
   199  5198 641a               	stz d6+2
   200  519a 18a5386900408524...	+LEAD D_SIZE,a1
   201                          @l:
   202  51a9 a724               	lda [a1]
   203  51ab d012               	bne +
   204  51ad 68851c68851e       	+POP32 d7
   205  51b3 68851868851a       	+POP32 d6
   206  51b9 a915004cc91c       	+ERROR E_UF
   207  51bf 18                 +	clc
   208  51c0 a524               	lda a1
   209  51c2 690600             	adc #LH
   210  51c5 8520               	sta a0
   211  51c7 a526               	lda a1+2
   212  51c9 690000             	adc #0
   213  51cc 8522               	sta a0+2
   214  51ce 200757             	jsr df_pk0
   215  51d1 c9b800             	cmp #TK_DEF
   216  51d4 d018               	bne @nx
   217  51d6 e620d002e622       	+INC32 a0
   218  51dc 200757             	jsr df_pk0
   219  51df c518               	cmp d6
   220  51e1 d00b               	bne @nx
   221  51e3 e620d002e622       	+INC32 a0
   222  51e9 200757             	jsr df_pk0
   223  51ec 800e               	bra @nm
   224                          @nx:
   225  51ee a724               	lda [a1]
   226  51f0 18                 	clc
   227  51f1 6524               	adc a1
   228  51f3 8524               	sta a1
   229  51f5 9002               	bcc +
   230  51f7 e626               	inc a1+2
   231  51f9 4ca951             +	jmp @l
   232                          @nm:
   233                          	; the same name? (a3 = a0 - D_NAME, so [a3],y and [a6],y go side by side)
   234  51fc 38                 	sec
   235  51fd a520               	lda a0
   236  51ff e96000             	sbc #D_NAME
   237  5202 852c               	sta a3
   238  5204 a522               	lda a0+2
   239  5206 e90000             	sbc #0
   240  5209 852e               	sta a3+2
   241  520b a05e00b738         	+LDD D_NAMELEN
   242  5210 18                 	clc
   243  5211 696000             	adc #D_NAME
   244  5214 858e               	sta df_t
   245  5216 a06000             	ldy #D_NAME
   246                          @c:
   247  5219 b72c               	lda [a3],y
   248  521b 5738               	eor [a6],y
   249  521d 29ff00             	and #$00ff
   250  5220 d0cc               	bne @nx
   251  5222 c8                 	iny
   252  5223 c48e               	cpy df_t
   253  5225 d0f2               	bne @c
   254  5227 98                 	tya
   255  5228 18                 	clc
   256  5229 652c               	adc a3
   257  522b 8520               	sta a0
   258  522d a52e               	lda a3+2
   259  522f 690000             	adc #0
   260  5232 8522               	sta a0+2
   261  5234 a72029ff00         	+GETC a0			; the name has to end here
   262  5239 8500               	sta d0
   263  523b 20e20f             	jsr isalpha
   264  523e 90ae               	bcc @nx
   265  5240 a72029ff00         	+GETC a0
   266  5245 8500               	sta d0
   267  5247 20fc0f             	jsr isdigit
   268  524a 90a2               	bcc @nx
   269                          	; and have the same type
   270  524c a72029ff00         	+GETC a0
   271  5251 a20400             	ldx #K_STR
   272  5254 c92400             	cmp #'$'
   273  5257 f015               	beq @s3
   274  5259 a20100             	ldx #K_INT
   275  525c c92500             	cmp #'%'
   276  525f f00d               	beq @s3
   277  5261 a20200             	ldx #K_LONG
   278  5264 c92600             	cmp #'&'
   279  5267 f005               	beq @s3
   280  5269 a20300             	ldx #K_FLT
   281  526c 8006               	bra @s4
   282                          @s3:
   283  526e e620d002e622       	+INC32 a0			; past the suffix
   284                          @s4:
   285  5274 a518               	lda d6
   286  5276 c9c000             	cmp #TK_PROC
   287  5279 d008               	bne @s5
   288  527b e00300             	cpx #K_FLT			; a PROC name has no suffix
   289  527e d00b               	bne @nx2
   290  5280 a20500             	ldx #K_PROC
   291                          @s5:
   292  5283 8a                 	txa
   293  5284 094000             	ora #$40
   294  5287 c51c               	cmp d7
   295  5289 f003               	beq +
   296                          @nx2:
   297  528b 4cee51             	jmp @nx
   298                          +	; found: remember it
   299  528e d422d420           	+PUSH32 a0
   300  5292 d426d424           	+PUSH32 a1
   301  5296 a908008518a90000...	+LDI32 8,d6
   302  52a0 202037             	jsr newvar
   303  52a3 68852868852a       	+POP32 a2
   304  52a9 688520688522       	+POP32 a0
   305  52af a520               	lda a0
   306  52b1 8724               	sta [a1]
   307  52b3 a00200             	ldy #2
   308  52b6 a522               	lda a0+2
   309  52b8 9724               	sta [a1],y
   310  52ba c8                 	iny
   311  52bb c8                 	iny
   312  52bc a528               	lda a2
   313  52be 9724               	sta [a1],y
   314  52c0 c8                 	iny
   315  52c1 c8                 	iny
   316  52c2 a52a               	lda a2+2
   317  52c4 9724               	sta [a1],y
   318  52c6 68851c68851e       	+POP32 d7
   319  52cc 68851868851a       	+POP32 d6
   320  52d2 60                 	rts
   321                          
   322                          ; FNname[(arg, ...)]: a user function
   323                          fn_user:
   324  52d3 205835             	jsr getname
   325  52d6 a51c               	lda d7
   326  52d8 094000             	ora #$40
   327  52db 851c               	sta d7
   328  52dd a90100             	lda #1
   329  52e0 801a               	bra df_uc
   330                          
   331                          ; PROCname[(arg, ...)]: run a procedure
   332                          st_proc:
   333  52e2 205835             	jsr getname
   334  52e5 a51c               	lda d7
   335  52e7 c90300             	cmp #K_FLT			; no suffix
   336  52ea f006               	beq +
   337  52ec a900004cc91c       	+ERROR E_SN
   338  52f2 a94500             +	lda #$40+K_PROC
   339  52f5 851c               	sta d7
   340  52f7 641e               	stz d7+2
   341  52f9 a90200             	lda #2
   342                          df_uc:
   343  52fc 8514               	sta d5
   344  52fe 6416               	stz d5+2
   345                          	; fall into ucall
   346                          
   347                          ; call FN/PROC D_NAME (kind D7, $40 set; D5 = 1 FN, 2 PROC), A5 at its arguments
   348                          ucall:
   349  5300 d414               	pei (d5)
   350  5302 207551             	jsr udef			; -> A1
   351  5305 68                 	pla
   352  5306 8514               	sta d5
   353  5308 3b                 	tsc				; the frame
   354  5309 38                 	sec
   355  530a e98802             	sbc #FN_XSIZE
   356  530d 1b                 	tcs
   357  530e 203556             	jsr df_setfp
   358  5311 a0d001             	ldy #FN_TYPE
   359  5314 a514               	lda d5
   360  5316 9780               	sta [df_fp],y
   361  5318 a00400             	ldy #FN_CNT
   362  531b a90000             	lda #0
   363  531e 9780               	sta [df_fp],y
   364  5320 a51c               	lda d7
   365  5322 293f00             	and #$3f
   366  5325 a00600             	ldy #FN_KIND
   367  5328 9780               	sta [df_fp],y
   368  532a a23400             	ldx #a5
   369  532d a00800             	ldy #FN_CALLER
   370  5330 205f56             	jsr df_putl
   371  5333 a00400             	ldy #4
   372  5336 b724               	lda [a1],y
   373  5338 8540               	sta t0
   374  533a c8                 	iny
   375  533b c8                 	iny
   376  533c b724               	lda [a1],y
   377  533e 8542               	sta t0+2
   378  5340 a24000             	ldx #t0
   379  5343 a0d401             	ldy #FN_LINE
   380  5346 205f56             	jsr df_putl
   381  5349 a724               	lda [a1]			; the definition
   382  534b 8534               	sta a5
   383  534d a00200             	ldy #2
   384  5350 b724               	lda [a1],y
   385  5352 8536               	sta a5+2
   386                          	; the parameter names
   387  5354 20fe56             	jsr df_peek
   388  5357 c92800             	cmp #'('
   389  535a d064               	bne @np
   390  535c e634d002e636       	+INC32 a5
   391                          @pl:
   392  5362 204356             	jsr df_cnt
   393  5365 c90800             	cmp #FN_MAX
   394  5368 b078               	bcs @sn
   395  536a 205835             	jsr getname
   396  536d 203556             	jsr df_setfp
   397  5370 204356             	jsr df_cnt
   398  5373 204956             	jsr df_ent			; A0 = the entry
   399  5376 a05e00b738         	+LDD D_NAMELEN
   400  537b eb                 	xba				; kind.b, namelen.b
   401  537c 051c               	ora d7
   402  537e a00400             	ldy #4
   403  5381 9720               	sta [a0],y
   404  5383 a05e00b738         	+LDD D_NAMELEN			; the name (padded to even: the pad is before the data)
   405  5388 18                 	clc
   406  5389 696000             	adc #D_NAME
   407  538c 858e               	sta df_t
   408  538e 18                 	clc
   409  538f a520               	lda a0
   410  5391 69a6ff             	adc #6-D_NAME
   411  5394 852c               	sta a3
   412  5396 642e               	stz a3+2
   413  5398 a06000             	ldy #D_NAME
   414  539b b738               -	lda [a6],y
   415  539d 972c               	sta [a3],y
   416  539f c8                 	iny
   417  53a0 c8                 	iny
   418  53a1 c48e               	cpy df_t
   419  53a3 90f6               	bcc -
   420  53a5 204356             	jsr df_cnt
   421  53a8 1a                 	inc
   422  53a9 9780               	sta [df_fp],y
   423  53ab 20fe56             	jsr df_peek
   424  53ae aa                 	tax
   425  53af e634d002e636       	+INC32 a5
   426  53b5 8a                 	txa
   427  53b6 c92c00             	cmp #','
   428  53b9 f0a7               	beq @pl
   429  53bb c92900             	cmp #')'
   430  53be d022               	bne @sn
   431                          @np:
   432  53c0 a0d201             	ldy #FN_MULTI
   433  53c3 a90000             	lda #0
   434  53c6 9780               	sta [df_fp],y
   435  53c8 20fe56             	jsr df_peek
   436  53cb c93d00             	cmp #'='
   437  53ce d01e               	bne @mul
   438  53d0 a0d001             	ldy #FN_TYPE
   439  53d3 b780               	lda [df_fp],y
   440  53d5 c90200             	cmp #2
   441  53d8 f008               	beq @sn
   442  53da e634d002e636       	+INC32 a5
   443  53e0 8014               	bra @ex
   444                          @sn:
   445  53e2 a900004cc91c       	+ERROR E_SN
   446                          @tm:
   447  53e8 a903004cc91c       	+ERROR E_TM
   448                          @mul:
   449  53ee a90100             	lda #1				; the body starts after the DEF statement
   450  53f1 a0d201             	ldy #FN_MULTI
   451  53f4 9780               	sta [df_fp],y
   452                          @ex:
   453  53f6 a23400             	ldx #a5
   454  53f9 a00c00             	ldy #FN_EXPR
   455  53fc 205f56             	jsr df_putl
   456                          	; the arguments, worked out where the function is used
   457  53ff a23400             	ldx #a5
   458  5402 a00800             	ldy #FN_CALLER
   459  5405 206a56             	jsr df_getl
   460  5408 204356             	jsr df_cnt
   461  540b d003               	bne +
   462  540d 4c9554             	jmp @go
   463  5410 a92800850020c70f   +	+EXPECT '('
   464  5418 a90000             	lda #0
   465                          @al:
   466  541b 48                 	pha				; the argument's number
   467  541c 20dd3b             	jsr eval
   468  541f 203056             	jsr df_setfp2
   469  5422 a301               	lda 1,s
   470  5424 204956             	jsr df_ent			; A0 = the parameter
   471  5427 a00400             	ldy #4
   472  542a b720               	lda [a0],y
   473  542c 29ff00             	and #$00ff
   474  542f 851c               	sta d7
   475  5431 641e               	stz d7+2
   476  5433 20e336             	jsr vardata			; A1 = the parameter's data
   477  5436 a90000             	lda #0				; (a fresh parameter: nothing to free)
   478  5439 a00600             	ldy #6
   479  543c 9724               -	sta [a1],y
   480  543e 88                 	dey
   481  543f 88                 	dey
   482  5440 10fa               	bpl -
   483  5442 a51c               	lda d7
   484  5444 c90400             	cmp #K_STR
   485  5447 d029               	bne @an
   486  5449 a08000b738         	+LDD D_VA
   487  544e c90300             	cmp #T_STR
   488  5451 d095               	bne @tm
   489  5453 38                 	sec				; strings are passed as they are
   490  5454 a524               	lda a1
   491  5456 e98400             	sbc #D_VA+4
   492  5459 852c               	sta a3
   493  545b a526               	lda a1+2
   494  545d e90000             	sbc #0
   495  5460 852e               	sta a3+2
   496  5462 a08400             	ldy #D_VA+4
   497  5465 b738               -	lda [a6],y
   498  5467 972c               	sta [a3],y
   499  5469 c8                 	iny
   500  546a c8                 	iny
   501  546b c08c00             	cpy #D_VA+12
   502  546e d0f5               	bne -
   503  5470 8003               	bra @ad
   504                          @an:
   505  5472 20e03a             	jsr assign
   506                          @ad:
   507  5475 203056             	jsr df_setfp2
   508  5478 68                 	pla
   509  5479 1a                 	inc
   510  547a a00400             	ldy #FN_CNT
   511  547d d780               	cmp [df_fp],y
   512  547f f00c               	beq @ae
   513  5481 48                 	pha
   514  5482 a92c00850020c70f   	+EXPECT ','
   515  548a 68                 	pla
   516  548b 808e               	bra @al
   517                          @ae:
   518  548d a92900850020c70f   	+EXPECT ')'
   519                          @go:
   520  5495 203556             	jsr df_setfp
   521  5498 a01407b7388540c8...	+LDD32 D_FNFRAME,t0
   522  54a5 a24000             	ldx #t0
   523  54a8 a00000             	ldy #FN_PREV
   524  54ab 205f56             	jsr df_putl
   525  54ae a01407a5809738c8...	+STD32 df_fp,D_FNFRAME
   526  54bb a23400             	ldx #a5
   527  54be a00800             	ldy #FN_CALLER
   528  54c1 205f56             	jsr df_putl
   529  54c4 a0d201             	ldy #FN_MULTI
   530  54c7 b780               	lda [df_fp],y
   531  54c9 d01c               	bne @body
   532                          	; one line: the expression
   533  54cb a23400             	ldx #a5
   534  54ce a00c00             	ldy #FN_EXPR
   535  54d1 206a56             	jsr df_getl
   536  54d4 20dd3b             	jsr eval
   537  54d7 20fe56             	jsr df_peek			; the definition has to end there
   538  54da f008               	beq +
   539  54dc c93a00             	cmp #':'
   540  54df f003               	beq +
   541  54e1 82fefe             	brl @sn
   542  54e4 82a700             +	brl @end
   543                          @body:
   544                          	; run the body like a program, until RETURN value or END PROC
   545  54e7 a90000             	lda #0
   546  54ea 20af56             	jsr df_xfer			; save the caller's state
   547  54ed 203226             	jsr pushframe
   548  54f0 a90500             	lda #F_CALL
   549  54f3 a00000             	ldy #FR_TYPE
   550  54f6 9720               	sta [a0],y
   551  54f8 203556             	jsr df_setfp
   552  54fb a06007a5809738c8...	+STD32 df_fp,D_CALLFR
   553  5508 a22000             	ldx #D_TMPPTR			; the caller's temporaries stay put
   554  550b a05807             	ldy #D_TMPBASE
   555  550e 207556             	jsr df_dd
   556  5511 a21c00             	ldx #D_STRTOP			; and so do the strings it can see
   557  5514 a05c07             	ldy #D_GCFLOOR
   558  5517 207556             	jsr df_dd
   559  551a a24000             	ldx #t0
   560  551d a0d401             	ldy #FN_LINE
   561  5520 206a56             	jsr df_getl
   562  5523 a02800a5409738c8...	+STD32 t0,D_CURLIN
   563  5530 a23400             	ldx #a5
   564  5533 a00c00             	ldy #FN_EXPR
   565  5536 206a56             	jsr df_getl
   566  5539 a05800e220a90097...	+CLRDB D_SLIF
   567  5544 202056             	jsr @run			; comes back at RETURN value / END PROC
   568  5547 203556             	jsr df_setfp
   569  554a a90100             	lda #1
   570  554d 20af56             	jsr df_xfer			; and put it back
   571                          	; string parameters given new values in the body own heap blocks: let them go
   572  5550 a00400             	ldy #FN_CNT
   573  5553 b780               	lda [df_fp],y
   574  5555 850c               	sta d3
   575  5557 18                 	clc
   576  5558 a580               	lda df_fp
   577  555a 691000             	adc #FN_ENT
   578  555d 8520               	sta a0
   579  555f 6422               	stz a0+2
   580                          @fp:
   581  5561 c60c               	dec d3
   582  5563 3029               	bmi @end
   583  5565 a00400             	ldy #4
   584  5568 b720               	lda [a0],y
   585  556a 29ff00             	and #$00ff
   586  556d c90400             	cmp #K_STR
   587  5570 d012               	bne @fx
   588  5572 d40c               	pei (d3)
   589  5574 d420               	pei (a0)
   590  5576 20e336             	jsr vardata
   591  5579 20e47d             	jsr freestr
   592  557c 68                 	pla
   593  557d 8520               	sta a0
   594  557f 6422               	stz a0+2
   595  5581 68                 	pla
   596  5582 850c               	sta d3
   597                          @fx:
   598  5584 18                 	clc
   599  5585 a520               	lda a0
   600  5587 693800             	adc #FN_ESIZE
   601  558a 8520               	sta a0
   602  558c 80d3               	bra @fp
   603                          @end:
   604  558e 203556             	jsr df_setfp
   605  5591 a24000             	ldx #t0
   606  5594 a00000             	ldy #FN_PREV
   607  5597 206a56             	jsr df_getl
   608  559a a01407a5409738c8...	+STD32 t0,D_FNFRAME
   609  55a7 a23400             	ldx #a5
   610  55aa a00800             	ldy #FN_CALLER
   611  55ad 206a56             	jsr df_getl
   612  55b0 a00600             	ldy #FN_KIND
   613  55b3 b780               	lda [df_fp],y
   614  55b5 851c               	sta d7
   615  55b7 641e               	stz d7+2
   616  55b9 a0d001             	ldy #FN_TYPE
   617  55bc b780               	lda [df_fp],y
   618  55be 8514               	sta d5
   619  55c0 6416               	stz d5+2
   620  55c2 3b                 	tsc				; drop the frame
   621  55c3 18                 	clc
   622  55c4 698802             	adc #FN_XSIZE
   623  55c7 1b                 	tcs
   624  55c8 a514               	lda d5
   625  55ca c90200             	cmp #2
   626  55cd f04a               	beq @rts			; a PROC gives nothing back
   627                          	; the result as the function's type
   628  55cf a08000b738         	+LDD D_VA
   629  55d4 a61c               	ldx d7
   630  55d6 e00400             	cpx #K_STR
   631  55d9 d006               	bne @rn
   632  55db c90300             	cmp #T_STR
   633  55de d03a               	bne @tm2
   634  55e0 60                 	rts
   635                          @rn:
   636  55e1 c90300             	cmp #T_STR
   637  55e4 f034               	beq @tm2
   638  55e6 18a5386980008520...	+LEAD D_VA,a0
   639  55f5 a51c               	lda d7
   640  55f7 c90300             	cmp #K_FLT
   641  55fa d003               	bne +
   642  55fc 4c3575             	jmp toflt
   643  55ff d41c               +	pei (d7)
   644  5601 20dd74             	jsr toint
   645  5604 68                 	pla
   646  5605 c90100             	cmp #K_INT
   647  5608 d00f               	bne @rts
   648  560a a90000             	lda #0				; 32 bits
   649  560d a606               	ldx d1+2
   650  560f 1001               	bpl +
   651  5611 3a                 	dec
   652  5612 8500               +	sta d0
   653  5614 8502               	sta d0+2
   654  5616 4caa80             	jmp setint
   655                          @rts:
   656  5619 60                 	rts
   657                          @tm2:
   658  561a a903004cc91c       	+ERROR E_TM
   659                          @run:
   660  5620 3b                 	tsc				; each statement in the body starts from here
   661  5621 a05407             	ldy #D_STMTSP
   662  5624 9738               	sta [a6],y
   663  5626 c8                 	iny
   664  5627 c8                 	iny
   665  5628 a90000             	lda #0
   666  562b 9738               	sta [a6],y
   667  562d 4c141a             	jmp newstmt
   668                          
   669                          ; df_fp = the frame of the call being set up: called from ucall with nothing else on the
   670                          ; stack (df_setfp), or with one word on it (df_setfp2)
   671                          df_setfp2:
   672  5630 a90500             	lda #5
   673  5633 8003               	bra +
   674                          df_setfp:
   675  5635 a90300             	lda #3
   676  5638 8580               +	sta df_fp
   677  563a 3b                 	tsc
   678  563b 18                 	clc
   679  563c 6580               	adc df_fp
   680  563e 8580               	sta df_fp
   681  5640 6482               	stz df_fp+2
   682  5642 60                 	rts
   683                          
   684                          ; A = FN_CNT of the frame at df_fp (Z set if 0; Y = FN_CNT)
   685                          df_cnt:
   686  5643 a00400             	ldy #FN_CNT
   687  5646 b780               	lda [df_fp],y
   688  5648 60                 	rts
   689                          
   690                          ; A = a parameter's number -> A0 = its entry in the frame at df_fp
   691                          df_ent:
   692  5649 0a                 	asl
   693  564a 0a                 	asl
   694  564b 0a                 	asl
   695  564c 858e               	sta df_t			; * 8
   696  564e 0a                 	asl
   697  564f 0a                 	asl
   698  5650 0a                 	asl				; * 64
   699  5651 38                 	sec
   700  5652 e58e               	sbc df_t			; * 56
   701  5654 18                 	clc
   702  5655 691000             	adc #FN_ENT
   703  5658 6580               	adc df_fp
   704  565a 8520               	sta a0
   705  565c 6422               	stz a0+2
   706  565e 60                 	rts
   707                          
   708                          ; the long at frame offset Y = the direct page long at X / the other way round
   709                          df_putl:
   710  565f b500               	lda 0,x
   711  5661 9780               	sta [df_fp],y
   712  5663 c8                 	iny
   713  5664 c8                 	iny
   714  5665 b502               	lda 2,x
   715  5667 9780               	sta [df_fp],y
   716  5669 60                 	rts
   717                          df_getl:
   718  566a b780               	lda [df_fp],y
   719  566c 9500               	sta 0,x
   720  566e c8                 	iny
   721  566f c8                 	iny
   722  5670 b780               	lda [df_fp],y
   723  5672 9502               	sta 2,x
   724  5674 60                 	rts
   725                          
   726                          ; the long at D_x(A6) (X = x) to D_y(A6) (Y = y)
   727                          df_dd:
   728  5675 848e               	sty df_t
   729  5677 9b                 	txy
   730  5678 b738               	lda [a6],y
   731  567a aa                 	tax
   732  567b c8                 	iny
   733  567c c8                 	iny
   734  567d b738               	lda [a6],y
   735  567f a48e               	ldy df_t
   736  5681 c8                 	iny
   737  5682 c8                 	iny
   738  5683 9738               	sta [a6],y
   739  5685 88                 	dey
   740  5686 88                 	dey
   741  5687 8a                 	txa
   742  5688 9738               	sta [a6],y
   743  568a 60                 	rts
   744                          
   745                          ; what a multi-line call saves: D_xxx offset, frame offset, bytes
   746                          df_xtab:
   747  568b 2800d8010800       	!word D_CURLIN, FN_SCURL, 8	; D_CURLIN, D_STMT
   748  5691 5407e0011000       	!word D_STMTSP, FN_SSP, 16	; D_STMTSP, D_TMPBASE, D_GCFLOOR, D_CALLFR
   749  5697 5800f0010100       	!word D_SLIF, FN_SSLIF, 1
   750  569d 4800f4013800       	!word 72, FN_SAVE1, 56
   751  56a3 c0002c023000       	!word D_SWVAL, FN_SAVE2, 48
   752  56a9 18075c022c00       	!word D_UFMT, FN_SAVE3, 44
   753                          df_xend:
   754                          
   755                          ; A = 0: copy the caller's state (df_xtab) into the frame at df_fp; A <> 0: put it back
   756                          df_xfer:
   757  56af 858c               	sta df_dir
   758  56b1 a20000             	ldx #0
   759                          @e:
   760  56b4 18                 	clc
   761  56b5 a538               	lda a6
   762  56b7 7d8b56             	adc df_xtab,x
   763  56ba 8584               	sta df_src
   764  56bc a53a               	lda a6+2
   765  56be 690000             	adc #0
   766  56c1 8586               	sta df_src+2
   767  56c3 18                 	clc
   768  56c4 a580               	lda df_fp
   769  56c6 7d8d56             	adc df_xtab+2,x
   770  56c9 8588               	sta df_dst
   771  56cb 648a               	stz df_dst+2
   772  56cd a58c               	lda df_dir
   773  56cf f010               	beq @c
   774  56d1 a584               	lda df_src			; the other way round
   775  56d3 a488               	ldy df_dst
   776  56d5 8588               	sta df_dst
   777  56d7 8484               	sty df_src
   778  56d9 a586               	lda df_src+2
   779  56db a48a               	ldy df_dst+2
   780  56dd 858a               	sta df_dst+2
   781  56df 8486               	sty df_src+2
   782                          @c:
   783  56e1 bc8f56             	ldy df_xtab+4,x
   784  56e4 e220               	+A8
   785  56e6 88                 -	dey
   786  56e7 b784               	lda [df_src],y
   787  56e9 9788               	sta [df_dst],y
   788  56eb c00000             	cpy #0
   789  56ee d0f6               	bne -
   790  56f0 c220               	+A16
   791  56f2 8a                 	txa
   792  56f3 18                 	clc
   793  56f4 690600             	adc #6
   794  56f7 aa                 	tax
   795  56f8 e02400             	cpx #df_xend-df_xtab
   796  56fb d0b7               	bne @e
   797  56fd 60                 	rts
   798                          
   799                          ; peek, with A = the character (high byte 0, Z set if it's 0)
   800                          df_peek:
   801  56fe 20b60f             	jsr peek
   802  5701 a500               	lda d0
   803  5703 29ff00             	and #$00ff
   804  5706 60                 	rts
   805                          
   806                          ; peeka0, the same way
   807                          df_pk0:
   808  5707 20b610             	jsr peeka0
   809  570a a500               	lda d0
   810  570c 29ff00             	and #$00ff
   811  570f 60                 	rts
   812                          
   813                          ; ---------------------------------------------------------------- SWAP, MID$ =
   814                          
   815                          ; SWAP var, var (the same type)
   816                          st_swap:
   817  5710 204539             	jsr target
   818  5713 d426d424           	+PUSH32 a1
   819  5717 d41c               	pei (d7)
   820  5719 a92c00850020c70f   	+EXPECT ','
   821  5721 204539             	jsr target
   822  5724 68                 	pla
   823  5725 8518               	sta d6
   824  5727 68852868852a       	+POP32 a2
   825  572d a518               	lda d6
   826  572f c51c               	cmp d7
   827  5731 d07c               	bne @tm
   828  5733 a61c               	ldx d7
   829  5735 bd0337             	lda ksize,x
   830  5738 29ff00             	and #$00ff
   831  573b aa                 	tax
   832  573c a00000             	ldy #0
   833                          @s:
   834  573f b724               	lda [a1],y
   835  5741 48                 	pha
   836  5742 b728               	lda [a2],y
   837  5744 9724               	sta [a1],y
   838  5746 68                 	pla
   839  5747 9728               	sta [a2],y
   840  5749 c8                 	iny
   841  574a c8                 	iny
   842  574b ca                 	dex
   843  574c ca                 	dex
   844  574d d0f0               	bne @s
   845  574f a51c               	lda d7
   846  5751 c90400             	cmp #K_STR
   847  5754 d058               	bne @r
   848                          	; the heap blocks know who owns them
   849  5756 a5248520a5268522   	+MOV32 a1,a0
   850  575e a528852ca52a852e   	+MOV32 a2,a3
   851  5766 207957             	jsr @own
   852  5769 a5288520a52a8522   	+MOV32 a2,a0
   853  5771 a524852ca526852e   	+MOV32 a1,a3
   854                          @own:					; A0 now holds what A3 had
   855  5779 a720               	lda [a0]
   856  577b 8530               	sta a4
   857  577d a00200             	ldy #2
   858  5780 b720               	lda [a0],y
   859  5782 8532               	sta a4+2
   860  5784 0530               	ora a4
   861  5786 f026               	beq @r
   862  5788 38a530e908008530...	+SUBI32 8,a4
   863  5797 a730               	lda [a4]
   864  5799 c52c               	cmp a3
   865  579b d011               	bne @r
   866  579d a00200             	ldy #2
   867  57a0 b730               	lda [a4],y
   868  57a2 c52e               	cmp a3+2
   869  57a4 d008               	bne @r
   870  57a6 a520               	lda a0
   871  57a8 8730               	sta [a4]
   872  57aa a522               	lda a0+2
   873  57ac 9730               	sta [a4],y
   874                          @r:
   875  57ae 60                 	rts
   876                          @tm:
   877  57af a903004cc91c       	+ERROR E_TM
   878                          
   879                          ; evalint, which has to fit in 32 bits (D0 = 0) -> D1
   880                          df_eint:
   881  57b5 201380             	jsr evalint
   882  57b8 a5000502           	+TST32 d0
   883  57bc d001               	bne df_fc
   884  57be 60                 	rts
   885                          df_fc:
   886  57bf a906004cc91c       	+ERROR E_FC
   887                          
   888                          ; MID$(var$, start [, n]) = string: replace characters (the length doesn't change)
   889                          st_midset:
   890  57c5 a92800850020c70f   	+EXPECT '('
   891  57cd 204539             	jsr target
   892  57d0 a51c               	lda d7
   893  57d2 c90400             	cmp #K_STR
   894  57d5 f006               	beq +
   895  57d7 a903004cc91c       	+ERROR E_TM
   896  57dd d426d424           +	+PUSH32 a1
   897  57e1 a92c00850020c70f   	+EXPECT ','
   898  57e9 20b557             	jsr df_eint
   899  57ec a5040506           	+TST32 d1
   900  57f0 f0cd               	beq df_fc
   901  57f2 d406d404           	+PUSH32 d1
   902  57f6 a9ffff8504a90000...	+LDI32 65535,d1
   903  5800 20fe56             	jsr df_peek
   904  5803 c92c00             	cmp #','
   905  5806 d009               	bne @nn
   906  5808 e634d002e636       	+INC32 a5
   907  580e 20b557             	jsr df_eint
   908                          @nn:
   909  5811 d406d404           	+PUSH32 d1
   910  5815 a92900850020c70f   	+EXPECT ')'
   911  581d a93d00850020c70f   	+EXPECT '='
   912  5825 200280             	jsr evalstr
   913  5828 68850868850a       	+POP32 d2			; n
   914  582e 688504688506       	+POP32 d1			; start
   915  5834 688524688526       	+POP32 a1			; the variable
   916  583a a00400             	ldy #4				; its length
   917  583d b724               	lda [a1],y
   918  583f 850c               	sta d3
   919  5841 c8                 	iny
   920  5842 c8                 	iny
   921  5843 b724               	lda [a1],y
   922  5845 850e               	sta d3+2
   923  5847 a50ec506d004a50c...	+CMP32 d1,d3
   924  5851 b003               	bcs +
   925  5853 4cbf57             	jmp df_fc
   926  5856 38a50ce504850ca5...+	+SUB32 d1,d3
   927  5863 e60cd002e60e       	+INC32 d3			; room from start to the end
   928  5869 a08800b7388500c8...	+LDD32 D_VA+8,d0
   929  5876 a502c50ad004a500...	+CMP32 d2,d0
   930  5880 9008               	bcc +
   931  5882 a5088500a50a8502   	+MOV32 d2,d0
   932  588a a502c50ed004a500...+	+CMP32 d3,d0
   933  5894 9008               	bcc +
   934  5896 a50c8500a50e8502   	+MOV32 d3,d0
   935  589e a724               +	lda [a1]
   936  58a0 18                 	clc
   937  58a1 6504               	adc d1
   938  58a3 aa                 	tax
   939  58a4 a00200             	ldy #2
   940  58a7 b724               	lda [a1],y
   941  58a9 6506               	adc d1+2
   942  58ab 8526               	sta a1+2
   943  58ad 8624               	stx a1
   944  58af a524d002c626c624   	+DEC32 a1
   945  58b7 a08400b7388520c8...	+LDD32 D_VA+4,a0
   946  58c4 4cc758             	jmp movebytes
   947                          
   948                          ; copy D0 bytes from A0 to A1, the right way round if they overlap
   949                          movebytes:
   950  58c7 a5000502           	+TST32 d0
   951  58cb f06d               	beq @r
   952  58cd a526c522d004a524...	+CMP32 a0,a1
   953  58d7 b003               	bcs +
   954  58d9 4c9f7b             	jmp copyb
   955  58dc f05c               +	beq @r
   956  58de 18a52065008520a5...	+ADD32 d0,a0
   957  58eb 18a52465008524a5...	+ADD32 d0,a1
   958                          @c:					; backwards, up to 32K at a time
   959  58f8 a500               	lda d0
   960  58fa a602               	ldx d0+2
   961  58fc f003               	beq +
   962  58fe a90080             	lda #$8000
   963  5901 8590               +	sta df_n
   964  5903 38                 	sec
   965  5904 a520               	lda a0
   966  5906 e590               	sbc df_n
   967  5908 8520               	sta a0
   968  590a b002               	bcs +
   969  590c c622               	dec a0+2
   970  590e 38                 +	sec
   971  590f a524               	lda a1
   972  5911 e590               	sbc df_n
   973  5913 8524               	sta a1
   974  5915 b002               	bcs +
   975  5917 c626               	dec a1+2
   976  5919 38                 +	sec
   977  591a a500               	lda d0
   978  591c e590               	sbc df_n
   979  591e 8500               	sta d0
   980  5920 b002               	bcs +
   981  5922 c602               	dec d0+2
   982  5924 a490               +	ldy df_n
   983  5926 e220               	+A8
   984  5928 88                 -	dey
   985  5929 b720               	lda [a0],y
   986  592b 9724               	sta [a1],y
   987  592d c00000             	cpy #0
   988  5930 d0f6               	bne -
   989  5932 c220               	+A16
   990  5934 a5000502           	+TST32 d0
   991  5938 d0be               	bne @c
   992                          @r:
   993  593a 60                 	rts
   994                          
   995                          ; ELSEIF reached by running: the end of a THEN part, go past ENDIF
   996                          st_elseif:
   997  593b a90100             	lda #1
   998  593e 8518               	sta d6
   999  5940 641a               	stz d6+2
  1000  5942 4c1828             	jmp skipblock
  1001                          
  1002                          ; ---------------------------------------------------------------- ON ERROR, RESUME, ERROR
  1003                          
  1004                          ; ON ERROR GOTO line (0 = off)
  1005                          st_onerror:
  1006  5945 e634d002e636       	+INC32 a5
  1007  594b 20fe56             	jsr df_peek
  1008  594e c98800             	cmp #TK_GOTO
  1009  5951 d04a               	bne @sn
  1010  5953 e634d002e636       	+INC32 a5
  1011  5959 20fd05             	jsr jumpline
  1012  595c a5000502           	+TST32 d0
  1013  5960 f01a               	beq @off
  1014  5962 a00807a5009738c8...	+STD32 d0,D_ONERR
  1015  596f a9ff00             	lda #$ff
  1016  5972 a02e07e2209738c2...	+STDB D_ONERRF
  1017  597b 60                 	rts
  1018                          @off:
  1019  597c a02e07e220a90097...	+CLRDB D_ONERRF
  1020  5987 a02f07b73829ff00   	+LDDB D_INERR
  1021  598f f00b               	beq @r
  1022                          	; inside the handler: stop with the error after all
  1023  5991 20a359             	jsr df_rsm
  1024  5994 a02c07b738         	+LDD D_ERRCODE
  1025  5999 4cc91c             	jmp error
  1026                          @r:
  1027  599c 60                 	rts
  1028                          @sn:
  1029  599d a900004cc91c       	+ERROR E_SN
  1030                          
  1031                          ; leave the handler: back in the line of the error -> A0 = its statement
  1032                          df_rsm:
  1033  59a3 a02f07e220a90097...	+CLRDB D_INERR
  1034  59ae a20c07             	ldx #D_ERRLIN
  1035  59b1 a02800             	ldy #D_CURLIN
  1036  59b4 207556             	jsr df_dd
  1037  59b7 a01007b7388520c8...	+LDD32 D_ERRSTMT,a0
  1038  59c4 60                 	rts
  1039                          
  1040                          ; RESUME [0 | NEXT | line]
  1041                          st_resume:
  1042  59c5 a02f07b73829ff00   	+LDDB D_INERR
  1043  59cd f04c               	beq @rw
  1044  59cf 20fe56             	jsr df_peek
  1045  59d2 f026               	beq @same
  1046  59d4 c93a00             	cmp #':'
  1047  59d7 f021               	beq @same
  1048  59d9 c9a200             	cmp #TK_ELSE
  1049  59dc f01c               	beq @same
  1050  59de c98200             	cmp #TK_NEXT
  1051  59e1 f01c               	beq @next
  1052  59e3 20fd05             	jsr jumpline
  1053  59e6 a5000502           	+TST32 d0
  1054  59ea f00e               	beq @same
  1055  59ec a02f07e220a90097...	+CLRDB D_INERR
  1056  59f7 4cb41c             	jmp goline
  1057                          @same:
  1058  59fa 20a359             	jsr df_rsm
  1059  59fd 8006               	bra @go
  1060                          @next:
  1061  59ff 20a359             	jsr df_rsm
  1062  5a02 202710             	jsr skipstmt
  1063                          @go:
  1064  5a05 a5208534a5228536   	+MOV32 a0,a5
  1065  5a0d a05800e220a90097...	+CLRDB D_SLIF
  1066  5a18 4c141a             	jmp newstmt
  1067                          @rw:
  1068  5a1b a916004cc91c       	+ERROR E_RW
  1069                          
  1070                          ; ERROR n: cause error n (1-255)
  1071                          st_error:
  1072  5a21 20b557             	jsr df_eint
  1073  5a24 a506               	lda d1+2
  1074  5a26 d030               	bne @fc
  1075  5a28 a504               	lda d1
  1076  5a2a f02c               	beq @fc
  1077  5a2c c90001             	cmp #256
  1078  5a2f b027               	bcs @fc
  1079  5a31 a20000             	ldx #0
  1080                          @l:
  1081  5a34 bd5021             	lda gwnum,x
  1082  5a37 29ff00             	and #$00ff
  1083  5a3a c504               	cmp d1
  1084  5a3c f016               	beq @e
  1085  5a3e e8                 	inx
  1086  5a3f e02d00             	cpx #E_LAST+1
  1087  5a42 90f0               	bcc @l
  1088  5a44 a02407a5049738c8...	+STD32 d1,D_ERRNUM
  1089  5a51 a21700             	ldx #E_UP
  1090                          @e:
  1091  5a54 8a                 	txa
  1092  5a55 4cc91c             	jmp error
  1093                          @fc:
  1094  5a58 4cbf57             	jmp df_fc
  1095                          
  1096                          fn_err:
  1097  5a5b a02407             	ldy #D_ERRNUM
  1098  5a5e 8003               	bra +
  1099                          fn_erl:
  1100  5a60 a02807             	ldy #D_ERRLINE
  1101  5a63 b738               +	lda [a6],y
  1102  5a65 8504               	sta d1
  1103  5a67 c8                 	iny
  1104  5a68 c8                 	iny
  1105  5a69 b738               	lda [a6],y
  1106  5a6b 8506               	sta d1+2
  1107  5a6d 64006402           	+CLR32 d0
  1108  5a71 4caa80             	jmp setint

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
    24  5a74 e634d002e636       	+INC32 a5
    25  5a7a a0f807b73829ff00   	+LDDB D_FOUT			; (as evalp)
    26  5a82 48                 	pha
    27  5a83 a0f807e220a90097...	+CLRDB D_FOUT
    28  5a8e 200280             	jsr evalstr
    29  5a91 68                 	pla
    30  5a92 a0f807e2209738c2...	+STDB D_FOUT
    31  5a9b a08400b7388540c8...	+LDD32 D_VA+4, t0
    32  5aa8 a01807a5409738c8...	+STD32 t0, D_UFMT
    33  5ab5 a08800b7388540c8...	+LDD32 D_VA+8, t0
    34  5ac2 a01c07a5409738c8...	+STD32 t0, D_UFLEN
    35  5acf a5400542           	+TST32 t0
    36  5ad3 d006               	bne +
    37  5ad5 a906004cc91c       	+ERROR E_FC
    38  5adb a02007a900009738...+	+CLRD32 D_UPOS
    39  5ae7 a03007e220a90097...	+CLRDB D_UNL
    40  5af2 20935b             	jsr us_peek
    41  5af5 c93b00             	cmp #';'
    42  5af8 f00b               	beq @s
    43  5afa c92c00             	cmp #','
    44  5afd f006               	beq @s
    45  5aff a900004cc91c       	+ERROR E_SN
    46                          @s:
    47  5b05 e634d002e636       	+INC32 a5
    48                          @item:
    49  5b0b 20935b             	jsr us_peek
    50  5b0e f06a               	beq @fin
    51  5b10 c93a00             	cmp #':'
    52  5b13 f065               	beq @fin
    53  5b15 c9a200             	cmp #TK_ELSE
    54  5b18 f060               	beq @fin
    55  5b1a a90100             	lda #1				; print up to the next field, going round if need be
    56  5b1d 8500               	sta d0
    57  5b1f 20a55b             	jsr ufield
    58  5b22 206c2f             	jsr evalp
    59  5b25 a03107b73829ff00   	+LDDB D_UTYPE
    60  5b2d c90100             	cmp #1
    61  5b30 f00f               	beq @num
    62  5b32 a08000b738         	+LDD D_VA
    63  5b37 c90300             	cmp #T_STR
    64  5b3a d051               	bne @tm
    65  5b3c 20085e             	jsr ustr
    66  5b3f 800d               	bra @sep
    67                          @num:
    68  5b41 a08000b738         	+LDD D_VA
    69  5b46 c90300             	cmp #T_STR
    70  5b49 f042               	beq @tm
    71  5b4b 20865e             	jsr unum
    72                          @sep:
    73  5b4e a03007e220a90097...	+CLRDB D_UNL
    74  5b59 20935b             	jsr us_peek
    75  5b5c c93b00             	cmp #';'
    76  5b5f f005               	beq @more
    77  5b61 c92c00             	cmp #','
    78  5b64 d014               	bne @fin
    79                          @more:
    80  5b66 e634d002e636       	+INC32 a5
    81  5b6c a9ff00             	lda #$ff
    82  5b6f a03007e2209738c2...	+STDB D_UNL
    83  5b78 8091               	bra @item
    84                          @fin:
    85  5b7a 6400               	stz d0				; the text after the last field
    86  5b7c 20a55b             	jsr ufield
    87  5b7f a03007b73829ff00   	+LDDB D_UNL
    88  5b87 d003               	bne @r
    89  5b89 20fc0d             	jsr crlf
    90                          @r:
    91  5b8c 60                 	rts
    92                          @tm:
    93  5b8d a903004cc91c       	+ERROR E_TM
    94                          
    95                          ; peek, then A = the character (high byte 0), Z set at the end of the line
    96                          us_peek:
    97  5b93 20b60f             	jsr peek
    98  5b96 a500               	lda d0
    99  5b98 29ff00             	and #$00ff
   100  5b9b 60                 	rts
   101                          
   102                          ; D_UPOS = D_UPOS + 1 -> A (the format is at most 65535 bytes: the high word stays 0)
   103                          us_incpos:
   104  5b9c a02007             	ldy #D_UPOS
   105  5b9f b738               	lda [a6],y
   106  5ba1 1a                 	inc
   107  5ba2 9738               	sta [a6],y
   108  5ba4 60                 	rts
   109                          
   110                          ; print the format's text from D_UPOS up to the next field and read that field into D_U...
   111                          ; D0 = 1: go round to the start at the end (there must be a field somewhere); 0: stop at
   112                          ; the end
   113                          ufield:
   114  5ba5 a500               	lda d0
   115  5ba7 8510               	sta d4
   116  5ba9 6414               	stz d5				; went round already
   117  5bab a01807b7388528c8...	+LDD32 D_UFMT, a2
   118                          @l:
   119  5bb8 a02007b738         	+LDD D_UPOS
   120  5bbd 850c               	sta d3
   121  5bbf a01c07             	ldy #D_UFLEN
   122  5bc2 d738               	cmp [a6],y
   123  5bc4 9018               	bcc @c
   124  5bc6 a510               	lda d4
   125  5bc8 f052               	beq @none
   126  5bca a514               	lda d5
   127  5bcc d05a               	bne @fc
   128  5bce e614               	inc d5
   129  5bd0 a02007a900009738...	+CLRD32 D_UPOS
   130  5bdc 80da               	bra @l
   131                          @c:
   132  5bde 18                 	clc				; A0 = the format + D_UPOS
   133  5bdf a528               	lda a2
   134  5be1 650c               	adc d3
   135  5be3 8520               	sta a0
   136  5be5 a52a               	lda a2+2
   137  5be7 690000             	adc #0
   138  5bea 8522               	sta a0+2
   139  5bec 20445c             	jsr ustart			; a field here?
   140  5bef a03107b73829ff00   	+LDDB D_UTYPE
   141  5bf7 d02e               	bne @r
   142  5bf9 a72029ff00         	+GETC a0
   143  5bfe c95f00             	cmp #'_'			; _ prints the next character as it is
   144  5c01 d00f               	bne @p
   145  5c03 209c5b             	jsr us_incpos
   146  5c06 a01c07             	ldy #D_UFLEN
   147  5c09 d738               	cmp [a6],y
   148  5c0b b0ab               	bcs @l
   149  5c0d a00100             	ldy #1
   150  5c10 b720               	lda [a0],y
   151                          @p:
   152  5c12 8500               	sta d0
   153  5c14 205f0d             	jsr putc
   154  5c17 209c5b             	jsr us_incpos
   155  5c1a 809c               	bra @l
   156                          @none:
   157  5c1c a03107e220a90097...	+CLRDB D_UTYPE
   158                          @r:
   159  5c27 60                 	rts
   160                          @fc:
   161  5c28 a906004cc91c       	+ERROR E_FC
   162                          
   163                          ; D_UTYPE = A, D_UPOS = D_UPOS + Y
   164                          us_settype:
   165  5c2e 8482               	sty us_tmp
   166  5c30 a03107e2209738c2...	+STDB D_UTYPE
   167  5c39 a02007             	ldy #D_UPOS
   168  5c3c b738               	lda [a6],y
   169  5c3e 18                 	clc
   170  5c3f 6582               	adc us_tmp
   171  5c41 9738               	sta [a6],y
   172  5c43 60                 	rts
   173                          
   174                          ; is there a field at A0 (position D_UPOS)? sets D_UTYPE (0 = no) and moves D_UPOS past it
   175                          ; (Y below is the 68000's A3 - A0, us_rem is A1 - A0)
   176                          ustart:
   177  5c44 a03107e220a90097...	+CLRDB D_UTYPE
   178  5c4f a01c07             	ldy #D_UFLEN
   179  5c52 b738               	lda [a6],y
   180  5c54 a02007             	ldy #D_UPOS
   181  5c57 38                 	sec
   182  5c58 f738               	sbc [a6],y
   183  5c5a 8580               	sta us_rem
   184  5c5c a72029ff00         	+GETC a0
   185  5c61 c92100             	cmp #'!'
   186  5c64 d005               	bne @bs
   187  5c66 a90200             	lda #2
   188  5c69 8008               	bra @one
   189                          @bs:
   190  5c6b c92600             	cmp #'&'
   191  5c6e d008               	bne @bk
   192  5c70 a90400             	lda #4
   193                          @one:
   194  5c73 a00100             	ldy #1
   195  5c76 80b6               	bra us_settype
   196                          @bk:
   197  5c78 c95c00             	cmp #92				; backslash
   198  5c7b d023               	bne @n
   199  5c7d a00100             	ldy #1
   200                          @bl:
   201  5c80 20ab5d             	jsr us_chr
   202  5c83 b01a               	bcs @no				; no closing \: just text
   203  5c85 c92000             	cmp #' '
   204  5c88 d003               	bne @be
   205  5c8a c8                 	iny
   206  5c8b 80f3               	bra @bl
   207                          @be:
   208  5c8d c95c00             	cmp #92
   209  5c90 d00d               	bne @no
   210  5c92 c8                 	iny
   211  5c93 98                 	tya
   212  5c94 a040079738         	+STD D_UWID
   213  5c99 a8                 	tay
   214  5c9a a90300             	lda #3
   215  5c9d 808f               	bra us_settype
   216                          @no:
   217  5c9f 60                 	rts
   218                          @n:
   219                          	; a number field? + # . $$ ** **$
   220  5ca0 a20c00             	ldx #12
   221  5ca3 7484               -	stz us_f,x			; UBEF UDIG UDEC UPT UCOMMA UPLUS UTRAIL USTAR UDOLLAR UEXP
   222  5ca5 ca                 	dex
   223  5ca6 ca                 	dex
   224  5ca7 10fa               	bpl -
   225  5ca9 a00000             	ldy #0
   226  5cac c92b00             	cmp #'+'
   227  5caf d00e               	bne @st
   228                          	; + only starts a field if # or . (then #) or $$ or ** follows
   229  5cb1 c8                 	iny
   230  5cb2 20bf5d             	jsr us_numahead
   231  5cb5 b0e8               	bcs @no
   232  5cb7 a28c00             	ldx #us_plus
   233  5cba 20b55d             	jsr us_setff
   234  5cbd e684               	inc us_bef
   235                          @st:
   236  5cbf 20f85d             	jsr us_is2star
   237  5cc2 d018               	bne @dl
   238  5cc4 a28e00             	ldx #us_star
   239  5cc7 20b55d             	jsr us_setff
   240  5cca e684               	inc us_bef
   241  5ccc e684               	inc us_bef
   242  5cce c8                 	iny
   243  5ccf c8                 	iny
   244  5cd0 20ab5d             	jsr us_chr
   245  5cd3 b02c               	bcs @digs
   246  5cd5 c92400             	cmp #'$'
   247  5cd8 d027               	bne @digs
   248  5cda 8015               	bra @dol1
   249                          @dl:
   250  5cdc 20ab5d             	jsr us_chr
   251  5cdf c92400             	cmp #'$'
   252  5ce2 d018               	bne @digs0
   253  5ce4 c8                 	iny
   254  5ce5 20ab5d             	jsr us_chr
   255  5ce8 b0b5               	bcs @no
   256  5cea c92400             	cmp #'$'
   257  5ced d0b0               	bne @no
   258  5cef e684               	inc us_bef
   259                          @dol1:
   260  5cf1 a28f00             	ldx #us_dollar
   261  5cf4 20b55d             	jsr us_setff
   262  5cf7 e684               	inc us_bef
   263  5cf9 c8                 	iny
   264  5cfa 8005               	bra @digs
   265                          @digs0:
   266                          	; it has to start with # or .#
   267  5cfc 20bf5d             	jsr us_numahead
   268  5cff b09e               	bcs @no
   269                          @digs:
   270  5d01 20ab5d             	jsr us_chr
   271  5d04 9003               	bcc +
   272  5d06 828700             	brl @end
   273  5d09 c92300             +	cmp #'#'
   274  5d0c d007               	bne @cm
   275  5d0e e684               	inc us_bef
   276  5d10 e686               	inc us_dig
   277  5d12 c8                 	iny
   278  5d13 80ec               	bra @digs
   279                          @cm:
   280  5d15 c92c00             	cmp #','
   281  5d18 d00f               	bne @pt
   282  5d1a a584               	lda us_bef			; a comma only counts inside the digits
   283  5d1c f072               	beq @end
   284  5d1e a28b00             	ldx #us_comma
   285  5d21 20b55d             	jsr us_setff
   286  5d24 e684               	inc us_bef
   287  5d26 c8                 	iny
   288  5d27 80d8               	bra @digs
   289                          @pt:
   290  5d29 c92e00             	cmp #'.'
   291  5d2c d016               	bne @ex
   292  5d2e a28a00             	ldx #us_pt
   293  5d31 20b55d             	jsr us_setff
   294  5d34 c8                 	iny
   295                          @dd:
   296  5d35 20ab5d             	jsr us_chr
   297  5d38 b056               	bcs @end
   298  5d3a c92300             	cmp #'#'
   299  5d3d d005               	bne @ex
   300  5d3f e688               	inc us_dec
   301  5d41 c8                 	iny
   302  5d42 80f1               	bra @dd
   303                          @ex:
   304                          	; ^^^^
   305  5d44 98                 	tya
   306  5d45 18                 	clc
   307  5d46 690400             	adc #4
   308  5d49 c580               	cmp us_rem
   309  5d4b f002               	beq +
   310  5d4d b01c               	bcs @tr
   311  5d4f bb                 +	tyx
   312  5d50 b720               	lda [a0],y
   313  5d52 c95e5e             	cmp #'^'+'^'*256
   314  5d55 d013               	bne @tr0
   315  5d57 c8                 	iny
   316  5d58 c8                 	iny
   317  5d59 b720               	lda [a0],y
   318  5d5b c95e5e             	cmp #'^'+'^'*256
   319  5d5e d00a               	bne @tr0
   320  5d60 a29000             	ldx #us_exp
   321  5d63 20b55d             	jsr us_setff
   322  5d66 c8                 	iny
   323  5d67 c8                 	iny
   324  5d68 8001               	bra @tr
   325                          @tr0:
   326  5d6a 9b                 	txy
   327                          @tr:
   328  5d6b 20ab5d             	jsr us_chr
   329  5d6e b020               	bcs @end
   330  5d70 c92d00             	cmp #'-'
   331  5d73 d005               	bne @tp
   332  5d75 a90100             	lda #1
   333  5d78 800f               	bra @tset
   334                          @tp:
   335  5d7a c92b00             	cmp #'+'
   336  5d7d d011               	bne @end
   337  5d7f a58c               	lda us_plus
   338  5d81 29ff00             	and #$00ff
   339  5d84 d00a               	bne @end
   340  5d86 a90200             	lda #2
   341                          @tset:
   342  5d89 a28d00             	ldx #us_trail
   343  5d8c 20b85d             	jsr us_setb
   344  5d8f c8                 	iny
   345                          @end:
   346  5d90 a20000             	ldx #0				; the field's description to D_UBEF..D_UEXP
   347  5d93 5a                 	phy
   348  5d94 a03207             	ldy #D_UBEF
   349  5d97 b584               -	lda us_f,x
   350  5d99 9738               	sta [a6],y
   351  5d9b e8                 	inx
   352  5d9c e8                 	inx
   353  5d9d c8                 	iny
   354  5d9e c8                 	iny
   355  5d9f e00e00             	cpx #14
   356  5da2 d0f3               	bne -
   357  5da4 7a                 	ply
   358  5da5 a90100             	lda #1
   359  5da8 4c2e5c             	jmp us_settype
   360                          
   361                          ; the format byte at A0+Y -> A (carry clear), or carry set at the end of the format
   362                          us_chr:
   363  5dab c480               	cpy us_rem
   364  5dad b005               	bcs +
   365  5daf b720               	lda [a0],y
   366  5db1 29ff00             	and #$00ff
   367  5db4 60                 +	rts
   368                          
   369                          ; the byte at direct page X = $ff (us_setff) or A (us_setb)
   370                          us_setff:
   371  5db5 a9ff00             	lda #$ff
   372                          us_setb:
   373  5db8 e220               	+A8
   374  5dba 9500               	sta 0,x
   375  5dbc c220               	+A16
   376  5dbe 60                 	rts
   377                          
   378                          ; does a number field start at A0+Y? (# or .# or $$ or **) carry clear if so. keeps Y
   379                          us_numahead:
   380  5dbf 5a                 	phy
   381  5dc0 20ab5d             	jsr us_chr
   382  5dc3 b02d               	bcs @nah
   383  5dc5 c92300             	cmp #'#'
   384  5dc8 f02b               	beq @yes
   385  5dca c92e00             	cmp #'.'
   386  5dcd d00d               	bne @na2
   387  5dcf c8                 	iny
   388  5dd0 20ab5d             	jsr us_chr
   389  5dd3 b01d               	bcs @nah
   390  5dd5 c92300             	cmp #'#'
   391  5dd8 f01b               	beq @yes
   392  5dda 8016               	bra @nah
   393                          @na2:
   394  5ddc c92400             	cmp #'$'
   395  5ddf f005               	beq @na3
   396  5de1 c92a00             	cmp #'*'
   397  5de4 d00c               	bne @nah
   398                          @na3:
   399  5de6 8582               	sta us_tmp
   400  5de8 c8                 	iny
   401  5de9 20ab5d             	jsr us_chr
   402  5dec b004               	bcs @nah
   403  5dee c582               	cmp us_tmp
   404  5df0 f003               	beq @yes
   405                          @nah:
   406  5df2 7a                 	ply
   407  5df3 38                 	sec
   408  5df4 60                 	rts
   409                          @yes:
   410  5df5 7a                 	ply
   411  5df6 18                 	clc
   412  5df7 60                 	rts
   413                          
   414                          ; ** at A0+Y? Z set if so. keeps Y
   415                          us_is2star:
   416  5df8 98                 	tya
   417  5df9 1a                 	inc
   418  5dfa c580               	cmp us_rem
   419  5dfc b006               	bcs +
   420  5dfe b720               	lda [a0],y
   421  5e00 c92a2a             	cmp #'*'+'*'*256
   422  5e03 60                 	rts
   423  5e04 a90100             +	lda #1
   424  5e07 60                 	rts
   425                          
   426                          ; print the string VA in the field just read
   427                          ustr:
   428  5e08 a08400b7388520c8...	+LDD32 D_VA+4, a0
   429  5e15 a08800b7388504c8...	+LDD32 D_VA+8, d1
   430  5e22 a03107b73829ff00   	+LDDB D_UTYPE
   431  5e2a c90400             	cmp #4
   432  5e2d d003               	bne +
   433  5e2f 4c930e             	jmp putn			; & all of it
   434  5e32 a20100             +	ldx #1				; ! one character
   435  5e35 c90200             	cmp #2
   436  5e38 f006               	beq @w
   437  5e3a a04007b738         	+LDD D_UWID
   438  5e3f aa                 	tax
   439                          @w:
   440  5e40 8608               	stx d2
   441  5e42 640a               	stz d2+2
   442  5e44 a50ac506d004a508...	+CMP32 d1, d2			; D1 <= D2: all of it
   443  5e4e b008               	bcs @p
   444  5e50 a5088504a50a8506   	+MOV32 d2, d1
   445                          @p:
   446  5e58 38a508e5048508a5...	+SUB32 d1, d2			; padding
   447  5e65 d408               	pei (d2)
   448  5e67 20930e             	jsr putn
   449  5e6a 68                 	pla
   450  5e6b 8508               	sta d2
   451                          @sp:
   452  5e6d a508               	lda d2
   453  5e6f f007               	beq @r
   454  5e71 20010e             	jsr space
   455  5e74 c608               	dec d2
   456  5e76 80f5               	bra @sp
   457                          @r:
   458  5e78 60                 	rts
   459                          
   460                          ; A (low byte) to (A1)+, for unum. keeps X and Y
   461                          us_out:
   462  5e79 e220               	+A8
   463  5e7b 8724               	sta [a1]
   464  5e7d c220               	+A16
   465  5e7f e624d002e626       	+INC32 a1
   466  5e85 60                 	rts
   467                          
   468                          ; print the number VA in the field just read
   469                          unum:
   470  5e86 18a5386980008520...	+LEAD D_VA, a0
   471  5e95 203575             	jsr toflt
   472  5e98 a20000             	ldx #0				; the float to FPACC (both little endian)
   473  5e9b a08400             	ldy #D_VA+4
   474  5e9e b738               -	lda [a6],y
   475  5ea0 9fe0fc1b           	sta FPACC,x
   476  5ea4 c8                 	iny
   477  5ea5 c8                 	iny
   478  5ea6 e8                 	inx
   479  5ea7 e8                 	inx
   480  5ea8 e00a00             	cpx #10
   481  5eab d0f1               	bne -
   482  5ead e220               	+A8
   483  5eaf a920               	lda #X
   484  5eb1 8f53fc1b           	sta FP_CLASS
   485  5eb5 c220               	+A16
   486  5eb7 afbffc1b           	lda FPCOND
   487  5ebb 290200             	and #2
   488  5ebe 851c               	sta d7				; D7 = negative
   489  5ec0 641e               	stz d7+2
   490  5ec2 e220               	+A8
   491  5ec4 a922               	lda #X+2			; |x|
   492  5ec6 8f52fc1b           	sta FP_FUNC
   493  5eca c220               	+A16
   494  5ecc a03e07b73829ff00   	+LDDB D_UEXP
   495  5ed4 aa                 	tax
   496  5ed5 a03607b738         	+LDD D_UDEC
   497  5eda c91400             	cmp #20
   498  5edd 9003               	bcc +
   499  5edf a91300             	lda #19
   500  5ee2 092000             +	ora #X
   501  5ee5 e220               	+A8
   502  5ee7 e00000             	cpx #0
   503  5eea d006               	bne @e
   504  5eec 8f55fc1b           	sta FP_TOAF
   505  5ef0 8004               	bra @t
   506                          @e:
   507  5ef2 8f56fc1b           	sta FP_TOAE
   508                          @t:
   509  5ef6 afbffc1b           	lda FPCOND
   510  5efa c220               	+A16
   511  5efc 292000             	and #$20
   512  5eff f003               	beq +
   513  5f01 824f01             	brl @over
   514                          +	; the digits before the point (or the mantissa's one digit), then the rest
   515  5f04 a20000             	ldx #0				; integer digits
   516  5f07 a04001             	ldy #D_SCRATCH
   517  5f0a e220               	+A8
   518                          @i:
   519  5f0c bfc0fc1b           	lda FPASCII,x
   520  5f10 f00e               	beq @ie
   521  5f12 c92e               	cmp #'.'
   522  5f14 f00a               	beq @ie
   523  5f16 c945               	cmp #'E'
   524  5f18 f006               	beq @ie
   525  5f1a 9738               	sta [a6],y
   526  5f1c e8                 	inx
   527  5f1d c8                 	iny
   528  5f1e 80ec               	bra @i
   529                          @ie:
   530  5f20 c220               	+A16
   531  5f22 860c               	stx d3
   532  5f24 8a                 	txa				; A4 = the rest: .digits and/or E+nn
   533  5f25 18                 	clc
   534  5f26 69c0fc             	adc #FPASCII & $ffff
   535  5f29 8530               	sta a4
   536  5f2b a91b00             	lda #FPASCII >> 16
   537  5f2e 8532               	sta a4+2
   538                          	; "0" with no # before the point prints nothing there
   539  5f30 e00100             	cpx #1
   540  5f33 d016               	bne @bl
   541  5f35 a04001b73829ff00   	+LDDB D_SCRATCH
   542  5f3d c93000             	cmp #'0'
   543  5f40 d009               	bne @bl
   544  5f42 a03407b738         	+LDD D_UDIG
   545  5f47 d002               	bne @bl
   546  5f49 640c               	stz d3
   547                          @bl:
   548                          	; build the left part at D_NUMBUF: sign, $, digits with commas
   549  5f4b 18a5386900018524...	+LEAD D_NUMBUF, a1
   550  5f5a a03a07b73829ff00   	+LDDB D_UPLUS
   551  5f62 f00f               	beq @ns
   552  5f64 a92b00             	lda #'+'
   553  5f67 a61c               	ldx d7
   554  5f69 f003               	beq @ps
   555  5f6b a92d00             	lda #'-'
   556                          @ps:
   557  5f6e 20795e             	jsr us_out
   558  5f71 8014               	bra @dol
   559                          @ns:
   560  5f73 a03b07b73829ff00   	+LDDB D_UTRAIL
   561  5f7b d00a               	bne @dol
   562  5f7d a51c               	lda d7
   563  5f7f f006               	beq @dol
   564  5f81 a92d00             	lda #'-'
   565  5f84 20795e             	jsr us_out
   566                          @dol:
   567  5f87 a03d07b73829ff00   	+LDDB D_UDOLLAR
   568  5f8f f006               	beq @dg
   569  5f91 a92400             	lda #'$'
   570  5f94 20795e             	jsr us_out
   571                          @dg:
   572  5f97 a03907b73829ff00   	+LDDB D_UCOMMA
   573  5f9f 8544               	sta t1
   574  5fa1 a50c               	lda d3
   575  5fa3 8510               	sta d4				; digits left
   576  5fa5 a04001             	ldy #D_SCRATCH
   577  5fa8 8020               	bra @de
   578                          @dl:
   579  5faa b738               	lda [a6],y
   580  5fac c8                 	iny
   581  5fad 20795e             	jsr us_out
   582  5fb0 c610               	dec d4
   583  5fb2 f016               	beq @de
   584  5fb4 a544               	lda t1
   585  5fb6 f012               	beq @de
   586  5fb8 a510               	lda d4				; a comma when the digits left are a multiple of 3
   587  5fba 38                 	sec
   588  5fbb e90300             -	sbc #3
   589  5fbe f004               	beq +
   590  5fc0 b0f9               	bcs -
   591  5fc2 8006               	bra @de
   592  5fc4 a92c00             +	lda #','
   593  5fc7 20795e             	jsr us_out
   594                          @de:
   595  5fca a510               	lda d4
   596  5fcc d0dc               	bne @dl
   597                          	; pad to the width
   598  5fce a524               	lda a1
   599  5fd0 38                 	sec
   600  5fd1 e538               	sbc a6
   601  5fd3 38                 	sec
   602  5fd4 e90001             	sbc #D_NUMBUF
   603  5fd7 8540               	sta t0				; length
   604  5fd9 a90000             	lda #0
   605  5fdc 20795e             	jsr us_out
   606  5fdf a03207b738         	+LDD D_UBEF
   607  5fe4 38                 	sec
   608  5fe5 e540               	sbc t0
   609  5fe7 b00b               	bcs @pad
   610  5fe9 a92500             	lda #'%'			; too wide: % and all of it
   611  5fec 8500               	sta d0
   612  5fee 205f0d             	jsr putc
   613  5ff1 a90000             	lda #0
   614                          @pad:
   615  5ff4 8508               	sta d2
   616  5ff6 a22000             	ldx #' '
   617  5ff9 a03c07b73829ff00   	+LDDB D_USTAR
   618  6001 f003               	beq +
   619  6003 a22a00             	ldx #'*'
   620  6006 8600               +	stx d0
   621                          @pl:
   622  6008 a508               	lda d2
   623  600a f007               	beq @pp
   624  600c 205f0d             	jsr putc
   625  600f c608               	dec d2
   626  6011 80f5               	bra @pl
   627                          @pp:
   628  6013 18a5386900018520...	+LEAD D_NUMBUF, a0
   629  6022 20480e             	jsr puts
   630                          	; the point, the decimals and the exponent
   631  6025 a5308520a5328522   	+MOV32 a4, a0
   632  602d 20480e             	jsr puts
   633                          	; a trailing sign
   634  6030 a03b07b73829ff00   	+LDDB D_UTRAIL
   635  6038 f018               	beq @r
   636  603a aa                 	tax
   637  603b a92d00             	lda #'-'
   638  603e a41c               	ldy d7
   639  6040 d00b               	bne @tc
   640  6042 a92000             	lda #' '
   641  6045 e00200             	cpx #2
   642  6048 d003               	bne @tc
   643  604a a92b00             	lda #'+'
   644                          @tc:
   645  604d 8500               	sta d0
   646  604f 4c5f0d             	jmp putc
   647                          @r:
   648  6052 60                 	rts
   649                          @over:
   650  6053 a92500             	lda #'%'			; doesn't fit at all
   651  6056 8500               	sta d0
   652  6058 205f0d             	jsr putc
   653  605b 20f577             	jsr numtext
   654  605e 4c480e             	jmp puts
   655                          
   656                          ; ---------------------------------------------------------------- RENUM
   657                          
   658                          ; RENUM [new [, from [, step]]]: renumber the lines from line "from" on (default: all),
   659                          ; starting at new (default 10), step apart (default 10), and change the line numbers in
   660                          ; GOTO, GOSUB, THEN, ELSE, ON ... GOTO/GOSUB, RESTORE, RUN and RESUME to match
   661                          st_renum:
   662  6061 a90000             	lda #0				; D_RNEW, D_RFROM, D_RSTEP
   663  6064 a04407             	ldy #D_RNEW
   664  6067 9738               -	sta [a6],y
   665  6069 c8                 	iny
   666  606a c8                 	iny
   667  606b c05007             	cpy #D_RNEW+12
   668  606e d0f7               	bne -
   669  6070 a90a00             	lda #10
   670  6073 a04407             	ldy #D_RNEW
   671  6076 9738               	sta [a6],y
   672  6078 a04c07             	ldy #D_RSTEP
   673  607b 9738               	sta [a6],y
   674  607d a94407             	lda #D_RNEW
   675  6080 8508               	sta d2
   676  6082 20cc61             	jsr us_optnum
   677  6085 d02d               	bne @go
   678  6087 e634d002e636       	+INC32 a5
   679  608d a94807             	lda #D_RFROM
   680  6090 8508               	sta d2
   681  6092 20cc61             	jsr us_optnum
   682  6095 d01d               	bne @go
   683  6097 e634d002e636       	+INC32 a5
   684  609d 208405             	jsr linenum
   685  60a0 a5000502           	+TST32 d0
   686  60a4 d006               	bne +
   687  60a6 a906004cc91c       	+ERROR E_FC
   688  60ac a94c07             +	lda #D_RSTEP
   689  60af 8508               	sta d2
   690  60b1 20e661             	jsr us_stnum
   691                          @go:
   692                          	; the line before "from" has to stay below the new numbers, and the last new number
   693                          	; has to fit
   694  60b4 64106412           	+CLR32 d4			; lines being renumbered
   695  60b8 a9ffff             	lda #$ffff			; the line before "from" (none)
   696  60bb 8514               	sta d5
   697  60bd 8516               	sta d5+2
   698  60bf 20f361             	jsr us_first
   699                          @c:
   700  60c2 f020               	beq @ce
   701  60c4 201262             	jsr us_cmpfrom
   702  60c7 b010               	bcs @in
   703  60c9 a00200             	ldy #LNUM
   704  60cc b720               	lda [a0],y
   705  60ce 8514               	sta d5
   706  60d0 a00400             	ldy #LNUM+2
   707  60d3 b720               	lda [a0],y
   708  60d5 8516               	sta d5+2
   709  60d7 8006               	bra @cn
   710                          @in:
   711  60d9 e610d002e612       	+INC32 d4
   712                          @cn:
   713  60df 200462             	jsr us_next
   714  60e2 80de               	bra @c
   715                          @ce:
   716  60e4 a5100512           	+TST32 d4
   717  60e8 d003               	bne +
   718  60ea 82cd00             	brl @done
   719  60ed a514               +	lda d5
   720  60ef 2516               	and d5+2
   721  60f1 c9ffff             	cmp #$ffff
   722  60f4 f019               	beq @lo
   723  60f6 a04407b7388540c8...	+LDD32 D_RNEW, t0
   724  6103 a516c542d004a514...	+CMP32 t0, d5
   725  610d b062               	bcs @fc
   726                          @lo:
   727  610f a5108500a5128502   	+MOV32 d4, d0
   728  6117 a500d002c602c600   	+DEC32 d0
   729  611f a04c07b7388504c8...	+LDD32 D_RSTEP, d1
   730  612c 202676             	jsr umul32
   731  612f a5000502           	+TST32 d0
   732  6133 d03c               	bne @fc
   733  6135 a04407b7388540c8...	+LDD32 D_RNEW, t0
   734  6142 18a50465408504a5...	+ADD32 t0, d1
   735  614f b020               	bcs @fc
   736  6151 a504               	lda d1
   737  6153 2506               	and d1+2
   738  6155 c9ffff             	cmp #$ffff			; DIRECT
   739  6158 f017               	beq @fc
   740                          	; pass 1: the references (the line numbers aren't changed yet)
   741  615a 20f361             	jsr us_first
   742                          @p1:
   743  615d f018               	beq @p2
   744  615f d422d420           	+PUSH32 a0
   745  6163 20c662             	jsr rnline
   746  6166 688520688522       	+POP32 a0
   747  616c 200462             	jsr us_next
   748  616f 80ec               	bra @p1
   749                          @fc:
   750  6171 a906004cc91c       	+ERROR E_FC
   751                          @p2:
   752                          	; pass 2: the line numbers
   753  6177 a04407b7388504c8...	+LDD32 D_RNEW, d1
   754  6184 20f361             	jsr us_first
   755                          @q:
   756  6187 f031               	beq @done
   757  6189 201262             	jsr us_cmpfrom
   758  618c 9027               	bcc @qn
   759  618e a00200             	ldy #LNUM
   760  6191 a504               	lda d1
   761  6193 9720               	sta [a0],y
   762  6195 c8                 	iny
   763  6196 c8                 	iny
   764  6197 a506               	lda d1+2
   765  6199 9720               	sta [a0],y
   766  619b a04c07b7388540c8...	+LDD32 D_RSTEP, t0
   767  61a8 18a50465408504a5...	+ADD32 t0, d1
   768                          @qn:
   769  61b5 200462             	jsr us_next
   770  61b8 80cd               	bra @q
   771                          @done:
   772  61ba 20db0c             	jsr clear_all
   773  61bd a04000a900009738...	+CLRD32 D_CONTPTR
   774  61c9 4c6004             	jmp ready
   775                          
   776                          ; an optional line number at A5 to the long at D2(A6), then Z set if a comma follows
   777                          us_optnum:
   778  61cc 20935b             	jsr us_peek
   779  61cf 20fc0f             	jsr isdigit
   780  61d2 b009               	bcs +
   781  61d4 208405             	jsr linenum
   782  61d7 20e661             	jsr us_stnum
   783  61da 20b60f             	jsr peek
   784  61dd a500               +	lda d0
   785  61df 29ff00             	and #$00ff
   786  61e2 c92c00             	cmp #','
   787  61e5 60                 	rts
   788                          
   789                          ; the long at D2(A6) = D0
   790                          us_stnum:
   791  61e6 a408               	ldy d2
   792  61e8 a500               	lda d0
   793  61ea 9738               	sta [a6],y
   794  61ec c8                 	iny
   795  61ed c8                 	iny
   796  61ee a502               	lda d0+2
   797  61f0 9738               	sta [a6],y
   798  61f2 60                 	rts
   799                          
   800                          ; A0 = the first program line, then as us_next
   801                          us_first:
   802  61f3 18a5386900408520...	+LEAD D_SIZE, a0
   803  6202 800b               	bra +
   804                          ; A0 = the next line; A = its length word, Z set at the end of the program
   805                          us_next:
   806  6204 18                 	clc
   807  6205 a720               	lda [a0]
   808  6207 6520               	adc a0
   809  6209 8520               	sta a0
   810  620b 9002               	bcc +
   811  620d e622               	inc a0+2
   812  620f a720               +	lda [a0]
   813  6211 60                 	rts
   814                          
   815                          ; compare line A0's number with D_RFROM: carry set if LNUM(A0) >= D_RFROM. keeps X
   816                          us_cmpfrom:
   817  6212 a00400             	ldy #LNUM+2
   818  6215 b720               	lda [a0],y
   819  6217 a04a07             	ldy #D_RFROM+2
   820  621a d738               	cmp [a6],y
   821  621c d00a               	bne +
   822  621e a00200             	ldy #LNUM
   823  6221 b720               	lda [a0],y
   824  6223 a04807             	ldy #D_RFROM
   825  6226 d738               	cmp [a6],y
   826  6228 60                 +	rts
   827                          
   828                          ; the new number for old line D0 -> D1, carry set if there's no such line
   829                          rnmap:
   830  6229 d40ad408           	+PUSH32 d2
   831  622d d422d420           	+PUSH32 a0
   832  6231 6408640a           	+CLR32 d2			; index among the renumbered lines
   833  6235 20f361             	jsr us_first
   834                          @l:
   835  6238 f064               	beq @no
   836  623a a00200             	ldy #LNUM
   837  623d b720               	lda [a0],y
   838  623f c500               	cmp d0
   839  6241 d04b               	bne @n
   840  6243 a00400             	ldy #LNUM+2
   841  6246 b720               	lda [a0],y
   842  6248 c502               	cmp d0+2
   843  624a d042               	bne @n
   844  624c a5008504a5028506   	+MOV32 d0, d1			; found; it keeps its number if it's before "from"
   845  6254 201262             	jsr us_cmpfrom
   846  6257 9032               	bcc @yes
   847  6259 a5088500a50a8502   	+MOV32 d2, d0
   848  6261 a04c07b7388504c8...	+LDD32 D_RSTEP, d1
   849  626e 201a76             	jsr mul32lo
   850  6271 a04407b7388504c8...	+LDD32 D_RNEW, d1
   851  627e 18a50465008504a5...	+ADD32 d0, d1
   852                          @yes:
   853  628b 18                 	clc
   854  628c 8011               	bra +
   855                          @n:
   856  628e 201262             	jsr us_cmpfrom
   857  6291 9006               	bcc @nx
   858  6293 e608d002e60a       	+INC32 d2
   859                          @nx:
   860  6299 200462             	jsr us_next
   861  629c 809a               	bra @l
   862                          @no:
   863  629e 38                 	sec
   864  629f 688520688522       +	+POP32 a0			; (POP32 keeps the carry)
   865  62a5 68850868850a       	+POP32 d2
   866  62ab 60                 	rts
   867                          
   868                          ; (A2)+ -> (A3)+ and A, Z set if it's 0
   869                          us_mv:
   870  62ac a728               	lda [a2]
   871  62ae 29ff00             	and #$00ff
   872  62b1 e628d002e62a       	+INC32 a2
   873                          ; A (low byte) -> (A3)+. keeps A and gives Z for it
   874                          us_st3:
   875  62b7 aa                 	tax
   876  62b8 e220               	+A8
   877  62ba 872c               	sta [a3]
   878  62bc c220               	+A16
   879  62be e62cd002e62e       	+INC32 a3
   880  62c4 8a                 	txa
   881  62c5 60                 	rts
   882                          
   883                          ; rewrite the references in line A0 (into D_CRUNCH, then back into the line)
   884                          rnline:
   885  62c6 a5208530a5228532   	+MOV32 a0, a4			; the line
   886  62ce 18                 	clc				; from
   887  62cf a520               	lda a0
   888  62d1 690600             	adc #LH
   889  62d4 8528               	sta a2
   890  62d6 a522               	lda a0+2
   891  62d8 690000             	adc #0
   892  62db 852a               	sta a2+2
   893  62dd 18a538690003852c...	+LEAD D_CRUNCH, a3		; to
   894                          @l:
   895  62ec 20ac62             	jsr us_mv
   896  62ef d003               	bne +
   897  62f1 82f701             	brl @end
   898  62f4 c92200             +	cmp #34
   899  62f7 f05a               	beq @str
   900  62f9 c98e00             	cmp #TK_REM
   901  62fc f064               	beq @raw
   902  62fe c9ac00             	cmp #TK_APOS
   903  6301 f05f               	beq @raw
   904  6303 c98300             	cmp #TK_DATA
   905  6306 f065               	beq @data
   906  6308 c98800             	cmp #TK_GOTO
   907  630b f023               	beq @list
   908  630d c98c00             	cmp #TK_GOSUB
   909  6310 f01e               	beq @list
   910  6312 c9c100             	cmp #TK_THEN
   911  6315 f014               	beq @one
   912  6317 c9a200             	cmp #TK_ELSE
   913  631a f00f               	beq @one
   914  631c c98b00             	cmp #TK_RESTORE
   915  631f f00a               	beq @one
   916  6321 c98900             	cmp #TK_RUN
   917  6324 f005               	beq @one
   918  6326 c9bb00             	cmp #TK_RESUME
   919  6329 d0c1               	bne @l
   920                          @one:
   921  632b 209263             	jsr @num
   922  632e 80bc               	bra @l
   923                          @list:
   924  6330 209263             	jsr @num
   925  6333 b0b7               	bcs @l
   926                          @ll:
   927  6335 a728               	lda [a2]			; , another number (ON ... GOTO)
   928  6337 29ff00             	and #$00ff
   929  633a c92000             	cmp #' '
   930  633d d005               	bne @lc
   931  633f 20ac62             	jsr us_mv
   932  6342 80f1               	bra @ll
   933                          @lc:
   934  6344 c92c00             	cmp #','
   935  6347 d0a3               	bne @l
   936  6349 20ac62             	jsr us_mv
   937  634c 209263             	jsr @num
   938  634f 90e4               	bcc @ll
   939  6351 8099               	bra @l
   940                          @str:
   941  6353 20ac62             	jsr us_mv
   942  6356 d003               	bne +
   943  6358 829001             	brl @end
   944  635b c92200             +	cmp #34
   945  635e d0f3               	bne @str
   946  6360 808a               	bra @l
   947                          @raw:
   948  6362 20ac62             	jsr us_mv
   949  6365 d0fb               	bne @raw
   950  6367 828101             	brl @end
   951                          @tol:
   952  636a 827fff             	brl @l
   953                          @data:
   954  636d 6404               	stz d1
   955                          @dl:
   956  636f a728               	lda [a2]
   957  6371 29ff00             	and #$00ff
   958  6374 f0f4               	beq @tol
   959  6376 c92200             	cmp #34
   960  6379 d009               	bne @dq
   961  637b aa                 	tax
   962  637c a504               	lda d1
   963  637e 490100             	eor #1
   964  6381 8504               	sta d1
   965  6383 8a                 	txa
   966                          @dq:
   967  6384 a604               	ldx d1
   968  6386 d005               	bne @dc
   969  6388 c93a00             	cmp #':'
   970  638b f0dd               	beq @tol
   971                          @dc:
   972  638d 20ac62             	jsr us_mv
   973  6390 80dd               	bra @dl
   974                          ; spaces, then a line number to change. carry set if there was no number
   975                          @num:
   976  6392 a728               	lda [a2]
   977  6394 29ff00             	and #$00ff
   978  6397 c92000             	cmp #' '
   979  639a d005               	bne @nd
   980  639c 20ac62             	jsr us_mv
   981  639f 80f1               	bra @num
   982                          @nd:
   983  63a1 8500               	sta d0
   984  63a3 20fc0f             	jsr isdigit
   985  63a6 9001               	bcc +
   986  63a8 60                 	rts				; carry set: no number
   987                          +	; read it (an overflowing number is left alone)
   988  63a9 a5288524a52a8526   	+MOV32 a2, a1
   989  63b1 64006402           	+CLR32 d0
   990                          @nr:
   991  63b5 a728               	lda [a2]
   992  63b7 29ff00             	and #$00ff
   993  63ba 38                 	sec
   994  63bb e93000             	sbc #'0'
   995  63be 9055               	bcc @ne
   996  63c0 c90a00             	cmp #10
   997  63c3 b050               	bcs @ne
   998  63c5 8504               	sta d1
   999  63c7 e628d002e62a       	+INC32 a2
  1000  63cd a502c99919d005a5...	+CMPI32 429496730, d0
  1001  63d9 b031               	bcs @nbig
  1002  63db a5008540a5028542   	+MOV32 d0, t0			; D0 = D0 * 10 + the digit
  1003  63e3 06002602           	+LSL32 d0
  1004  63e7 06002602           	+LSL32 d0
  1005  63eb 18a50065408500a5...	+ADD32 t0, d0
  1006  63f8 06002602           	+LSL32 d0
  1007  63fc 18                 	clc
  1008  63fd a500               	lda d0
  1009  63ff 6504               	adc d1
  1010  6401 8500               	sta d0
  1011  6403 a502               	lda d0+2
  1012  6405 690000             	adc #0
  1013  6408 8502               	sta d0+2
  1014  640a 90a9               	bcc @nr
  1015                          @nbig:
  1016  640c a9ffff             	lda #$ffff
  1017  640f 8500               	sta d0
  1018  6411 8502               	sta d0+2
  1019  6413 80a0               	bra @nr
  1020                          @ne:
  1021  6415 a5008514a5028516   	+MOV32 d0, d5
  1022  641d 202962             	jsr rnmap
  1023  6420 b039               	bcs @nf
  1024                          	; write the new number
  1025  6422 64006402           	+CLR32 d0
  1026  6426 d42ad428           	+PUSH32 a2
  1027  642a d42ed42c           	+PUSH32 a3
  1028  642e d432d430           	+PUSH32 a4
  1029  6432 207977             	jsr itoa
  1030  6435 688530688532       	+POP32 a4
  1031  643b 68852c68852e       	+POP32 a3
  1032  6441 68852868852a       	+POP32 a2
  1033                          @nw:
  1034  6447 a72029ff00         	+GETC a0
  1035  644c f00b               	beq @nok
  1036  644e 20b762             	jsr us_st3
  1037  6451 e620d002e622       	+INC32 a0
  1038  6457 80ee               	bra @nw
  1039                          @nok:
  1040  6459 18                 	clc
  1041  645a 60                 	rts
  1042                          @nf:
  1043                          	; no such line: leave it, and say so
  1044  645b d426d424           	+PUSH32 a1
  1045  645f d42ad428           	+PUSH32 a2
  1046  6463 d42ed42c           	+PUSH32 a3
  1047  6467 d432d430           	+PUSH32 a4
  1048  646b 20190e             	jsr pstr
  1049  646e 556e646566696e65...	!tx "Undefined line ",0
  1050  647e 64006402           	+CLR32 d0
  1051  6482 a5148504a5168506   	+MOV32 d5, d1
  1052  648a 20f20e             	jsr pint
  1053  648d 20190e             	jsr pstr
  1054  6490 20696e2000         	!tx " in ",0
  1055  6495 a301               	lda 1,s				; A4 again (pint can change it)
  1056  6497 8530               	sta a4
  1057  6499 a303               	lda 3,s
  1058  649b 8532               	sta a4+2
  1059  649d 64006402           	+CLR32 d0
  1060  64a1 a00200             	ldy #LNUM
  1061  64a4 b730               	lda [a4],y
  1062  64a6 8504               	sta d1
  1063  64a8 a00400             	ldy #LNUM+2
  1064  64ab b730               	lda [a4],y
  1065  64ad 8506               	sta d1+2
  1066  64af 20f20e             	jsr pint
  1067  64b2 20fc0d             	jsr crlf
  1068  64b5 688530688532       	+POP32 a4
  1069  64bb 68852c68852e       	+POP32 a3
  1070  64c1 68852868852a       	+POP32 a2
  1071  64c7 688524688526       	+POP32 a1
  1072                          @nc:
  1073  64cd a526c52ad004a524...	+CMP32 a2, a1
  1074  64d7 b010               	bcs @nok2
  1075  64d9 a72429ff00         	+GETC a1
  1076  64de 20b762             	jsr us_st3
  1077  64e1 e624d002e626       	+INC32 a1
  1078  64e7 80e4               	bra @nc
  1079                          @nok2:
  1080  64e9 18                 	clc
  1081  64ea 60                 	rts
  1082                          @end:
  1083                          	; put it back in the line, which may be longer or shorter now
  1084  64eb a52c               	lda a3
  1085  64ed 38                 	sec
  1086  64ee e538               	sbc a6
  1087  64f0 38                 	sec
  1088  64f1 e90003             	sbc #D_CRUNCH
  1089  64f4 8518               	sta d6				; the text with its zero
  1090  64f6 641a               	stz d6+2
  1091  64f8 c9f501             	cmp #MAXLINE+1
  1092  64fb 9006               	bcc +
  1093  64fd a914004cc91c       	+ERROR E_LL
  1094  6503 18                 +	clc
  1095  6504 690700             	adc #LH+1
  1096  6507 29feff             	and #$fffe
  1097  650a 8514               	sta d5				; the new size
  1098  650c 6416               	stz d5+2
  1099  650e a730               	lda [a4]
  1100  6510 8510               	sta d4				; the old size
  1101  6512 6412               	stz d4+2
  1102  6514 a514               	lda d5
  1103  6516 38                 	sec
  1104  6517 e510               	sbc d4
  1105  6519 8504               	sta d1				; how much longer
  1106  651b a90000             	lda #0
  1107  651e e90000             	sbc #0
  1108  6521 8506               	sta d1+2
  1109  6523 a504               	lda d1
  1110  6525 d003               	bne +
  1111  6527 824701             	brl @copy
  1112  652a d406d404           +	+PUSH32 d1
  1113  652e d416d414           	+PUSH32 d5
  1114  6532 d41ad418           	+PUSH32 d6
  1115  6536 d432d430           	+PUSH32 a4
  1116  653a a506               	lda d1+2
  1117  653c 1003               	bpl +
  1118  653e 829b00             	brl @shrink
  1119  6541 a01000b7388524c8...+	+LDD32 D_PRGEND, a1
  1120  654e 18a52465048524a5...	+ADD32 d1, a1
  1121  655b 18a5246902048524...	+ADDI32 2+1024, a1
  1122  656a a00c00b7388540c8...	+LDD32 D_MEMTOP, t0
  1123  6577 a526c542d004a524...	+CMP32 t0, a1
  1124  6581 9006               	bcc +
  1125  6583 a901004cc91c       	+ERROR E_OM
  1126  6589 a5308520a5328522   +	+MOV32 a4, a0			; the rest of the program moves up
  1127  6591 18a52065108520a5...	+ADD32 d4, a0
  1128  659e a01000b7388524c8...	+LDD32 D_PRGEND, a1
  1129  65ab 18a5246902008524...	+ADDI32 2, a1
  1130  65ba a5048514a5068516   	+MOV32 d1, d5
  1131  65c2 a5248504a5268506   	+MOV32 a1, d1
  1132  65ca 38a504e5208504a5...	+SUB32 a0, d1
  1133  65d7 20830c             	jsr moveup
  1134  65da 8056               	bra @moved
  1135                          @shrink:
  1136  65dc a5308524a5328526   	+MOV32 a4, a1			; the rest of the program moves down
  1137  65e4 18a52465108524a5...	+ADD32 d4, a1
  1138  65f1 a5308528a532852a   	+MOV32 a4, a2
  1139  65f9 18a52865148528a5...	+ADD32 d5, a2
  1140  6606 a01000b7388504c8...	+LDD32 D_PRGEND, d1
  1141  6613 18a5046902008504...	+ADDI32 2, d1
  1142  6622 38a504e5248504a5...	+SUB32 a1, d1
  1143  662f 205b0c             	jsr movedown
  1144                          @moved:
  1145  6632 688530688532       	+POP32 a4
  1146  6638 68851868851a       	+POP32 d6
  1147  663e 688514688516       	+POP32 d5
  1148  6644 688504688506       	+POP32 d1
  1149  664a a01000b7388540c8...	+LDD32 D_PRGEND, t0
  1150  6657 18a54065048540a5...	+ADD32 d1, t0
  1151  6664 a01000a5409738c8...	+STD32 t0, D_PRGEND
  1152                          @copy:
  1153  6671 a514               	lda d5
  1154  6673 8730               	sta [a4]
  1155  6675 18a53869fa028540...	+LEAD D_CRUNCH-LH, t0		; D_CRUNCH to LH(A4), D6 bytes
  1156  6684 a518               	lda d6
  1157  6686 18                 	clc
  1158  6687 690600             	adc #LH
  1159  668a 8544               	sta t1
  1160  668c a00600             	ldy #LH
  1161  668f e220               	+A8
  1162  6691 b740               -	lda [t0],y
  1163  6693 9730               	sta [a4],y
  1164  6695 c8                 	iny
  1165  6696 c444               	cpy t1
  1166  6698 d0f7               	bne -
  1167  669a a518               	lda d6				; LH + an odd length: there's a padding byte
  1168  669c 4a                 	lsr
  1169  669d 9004               	bcc +
  1170  669f a900               	lda #0
  1171  66a1 9730               	sta [a4],y
  1172  66a3 c220               +	+A16
  1173  66a5 60                 	rts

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
    12  66a6 20b866             	jsr pk_inblk
    13  66a9 a542c91700d005a5...	+CMPI32 BASTOP+1,t0		; ends above BASTOP (the file buffers)?
    14  66b5 b04a               	bcs pk_fc
    15  66b7 60                 	rts
    16                          
    17                          ; [A1, A1+D4) at or above DEF_LOMEM and not in the block (else Illegal function call).
    18                          ; t0 = A1+D4 afterwards. keeps everything else
    19                          pk_inblk:
    20  66b8 a526c90100d005a5...	+CMPI32 DEF_LOMEM,a1
    21  66c4 903b               	bcc pk_fc
    22  66c6 18                 	clc
    23  66c7 a524               	lda a1
    24  66c9 6510               	adc d4
    25  66cb 8540               	sta t0
    26  66cd a526               	lda a1+2
    27  66cf 6512               	adc d4+2
    28  66d1 8542               	sta t0+2
    29  66d3 a00800b7388544c8...	+LDD32 D_HIMEM,t1
    30  66e0 e644d002e646       	+INC32 t1			; the block is [LOMEM, HIMEM+1)
    31  66e6 a526c546d004a524...	+CMP32 t1,a1
    32  66f0 b00e               	bcs @ok				; starts above it
    33  66f2 a542c53ad004a540...	+CMP32 a6,t0
    34  66fc f002               	beq @ok
    35  66fe b001               	bcs pk_fc			; ends inside or above its start
    36                          @ok:
    37  6700 60                 	rts
    38                          pk_fc:
    39  6701 a906004cc91c       	+ERROR E_FC
    40                          
    41                          ; A0 = A0 + the word at (A0): the next line
    42                          pk_nxt:
    43  6707 a720               	lda [a0]
    44  6709 18                 	clc
    45  670a 6520               	adc a0
    46  670c 8520               	sta a0
    47  670e 9002               	bcc @r
    48  6710 e622               	inc a0+2
    49                          @r:
    50  6712 60                 	rts
    51                          
    52                          ; MLIST address: the program listing (as LIST shows it, each line ending with a line
    53                          ; feed) at address, then a zero byte. Says how long that is, the zero included
    54                          st_mlist:
    55  6713 202880             	jsr evaladdr
    56  6716 a5048524a5068526   	+MOV32 d1,a1
    57  671e 204967             	jsr mltlen
    58  6721 20a666             	jsr memrange
    59  6724 d412d410           	+PUSH32 d4
    60  6728 d426d424           	+PUSH32 a1
    61  672c 206d67             	jsr mlistto
    62  672f 20190e             	jsr pstr
    63  6732 4c69737465642000   	!tx "Listed ",0
    64  673a 688514688516       	+POP32 d5
    65  6740 688510688512       	+POP32 d4
    66  6746 4cb567             	jmp pk_tail
    67                          
    68                          ; the length of the program's listing as MLIST makes it (every line with its line feed,
    69                          ; then a zero) -> D4. Keeps A1
    70                          mltlen:
    71  6749 a90100             	lda #1
    72  674c 8510               	sta d4
    73  674e 6412               	stz d4+2
    74  6750 20f067             	jsr pk_first
    75                          @n:
    76  6753 a720               	lda [a0]
    77  6755 f015               	beq @ne
    78  6757 203418             	jsr linelen
    79  675a 38                 	sec				; + 1
    80  675b a510               	lda d4
    81  675d 6500               	adc d0
    82  675f 8510               	sta d4
    83  6761 a512               	lda d4+2
    84  6763 6502               	adc d0+2
    85  6765 8512               	sta d4+2
    86  6767 200767             	jsr pk_nxt
    87  676a 80e7               	bra @n
    88                          @ne:
    89  676c 60                 	rts
    90                          
    91                          ; list the program at A1, as LIST shows it, each line ending with a line feed, then a
    92                          ; zero (the room was checked: mltlen). Keeps D4
    93                          mlistto:
    94  676d d412d410           	+PUSH32 d4
    95  6771 a0d007a5249738c8...	+STD32 a1,D_OUTPTR		; putc writes there now
    96  677e 20f067             	jsr pk_first
    97                          @l:
    98  6781 a720               	lda [a0]
    99  6783 f008               	beq @e
   100  6785 200519             	jsr listline
   101  6788 200767             	jsr pk_nxt
   102  678b 80f4               	bra @l
   103                          @e:
   104  678d a0d007b7388520c8...	+LDD32 D_OUTPTR,a0
   105  679a e220               	+A8
   106  679c a900               	lda #0
   107  679e 8720               	sta [a0]
   108  67a0 c220               	+A16
   109  67a2 a0d007a900009738...	+CLRD32 D_OUTPTR		; back on the screen
   110  67ae 688510688512       	+POP32 d4
   111  67b4 60                 	rts
   112                          
   113                          ; print D4 as pdechex does, then " bytes at $" and D5 in 6 hex digits, a new line
   114                          pk_tail:
   115  67b5 d416d414           	+PUSH32 d5
   116  67b9 a5108504a5128506   	+MOV32 d4,d1
   117  67c1 20f06a             	jsr pdechex
   118  67c4 20190e             	jsr pstr
   119  67c7 2062797465732061...	!tx " bytes at $",0
   120  67d3 688504688506       	+POP32 d1
   121  67d9 a90600             	lda #6
   122  67dc 20e267             	jsr pk_hex
   123  67df 4cfc0d             	jmp crlf
   124                          
   125                          ; print D1 in hex, at least A digits
   126                          pk_hex:
   127  67e2 8508               	sta d2
   128  67e4 640a               	stz d2+2
   129  67e6 64006402           	+CLR32 d0
   130  67ea 207888             	jsr hextext
   131  67ed 4c480e             	jmp puts
   132                          
   133                          ; A0 = the first line (D_SIZE(A6))
   134                          pk_first:
   135  67f0 a90040             	lda #D_SIZE
   136  67f3 a22000             	ldx #a0
   137                          	; fall into pk_lea
   138                          
   139                          ; the pseudo register at X = A6 + A
   140                          pk_lea:
   141  67f6 18                 	clc
   142  67f7 6538               	adc a6
   143  67f9 9500               	sta 0,x
   144  67fb a53a               	lda a6+2
   145  67fd 690000             	adc #0
   146  6800 9502               	sta 2,x
   147  6802 60                 	rts
   148                          
   149                          ; INGEST address: the text at address, up to a zero byte, is merged into the program a
   150                          ; line at a time, as if it had been typed: a numbered line goes in (replacing one with
   151                          ; that number), a number on its own deletes that line. Blank lines are skipped; lines
   152                          ; end with a line feed, a carriage return, or both. The variables are cleared afterwards
   153                          st_ingest:
   154  6803 202880             	jsr evaladdr
   155  6806 a5048528a506852a   	+MOV32 d1,a2
   156  680e a5048520a5068522   	+MOV32 d1,a0			; find the end
   157                          @z:
   158  6816 a522c92000d005a5...	+CMPI32 X1CEND,a0
   159  6822 9003               	bcc @z1
   160  6824 4c0167             	jmp pk_fc			; no zero before the end of memory
   161                          @z1:
   162  6827 a720               	lda [a0]
   163  6829 e620d002e622       	+INC32 a0
   164  682f 29ff00             	and #$00ff
   165  6832 d0e2               	bne @z
   166  6834 a5208510a5228512   	+MOV32 a0,d4
   167  683c 38a510e5288510a5...	+SUB32 a2,d4			; its length (with the zero)
   168  6849 a5288524a52a8526   	+MOV32 a2,a1
   169  6851 20b866             	jsr pk_inblk			; it mustn't be where the program goes (or in low memory)
   170  6854 a0d407a5289738c8...	+STD32 a2,D_INGP
   171  6861 a0d807a900009738...	+CLRD32 D_INGN
   172  686d a0dc07a900009738...	+CLRD32 D_INGL
   173                          @line:
   174  6879 a0dc07             	ldy #D_INGL
   175  687c 20576a             	jsr pk_incd
   176  687f a0d407b7388528c8...	+LDD32 D_INGP,a2
   177  688c 20e168             	jsr ingline			; -> A2 at the line's end
   178                          @eol:
   179  688f a728               	lda [a2]			; past the line end: CR, LF or CR LF
   180  6891 29ff00             	and #$00ff
   181  6894 f02b               	beq @done
   182  6896 e628d002e62a       	+INC32 a2
   183  689c c90d00             	cmp #13
   184  689f d010               	bne @nx
   185  68a1 a728               	lda [a2]
   186  68a3 29ff00             	and #$00ff
   187  68a6 c90a00             	cmp #10
   188  68a9 d006               	bne @nx
   189  68ab e628d002e62a       	+INC32 a2
   190                          @nx:
   191  68b1 a0d407a5289738c8...	+STD32 a2,D_INGP
   192  68be 4c7968             	jmp @line
   193                          @done:
   194  68c1 20666a             	jsr pk_clr
   195  68c4 20190e             	jsr pstr
   196  68c7 496e676573746564...	!tx "Ingested ",0
   197  68d1 a0d807b7388504c8...	+LDD32 D_INGN,d1
   198  68de 4c766a             	jmp pk_lines
   199                          
   200                          ; one line of text at A2 (ending with a zero, a CR or a LF) into the program, as if it
   201                          ; had been typed: a numbered line goes in (replacing one with that number), a number on
   202                          ; its own deletes that line, a blank line is skipped (INGEST, LOADTEXT). -> A2 at the
   203                          ; line's end. The variables are cleared (clear_all). A line without a number: a message
   204                          ; ("Line D_INGL of the text ...") and Syntax error; one too long: Line too long. Changes
   205                          ; A5 and every pseudo register but A6
   206                          ingline:
   207                          @sp:
   208  68e1 a728               	lda [a2]			; leading spaces and tabs
   209  68e3 29ff00             	and #$00ff
   210  68e6 c92000             	cmp #' '
   211  68e9 f005               	beq @sk
   212  68eb c90900             	cmp #9
   213  68ee d008               	bne @se
   214                          @sk:
   215  68f0 e628d002e62a       	+INC32 a2
   216  68f6 80e9               	bra @sp
   217                          @se:
   218  68f8 c90000             	cmp #0
   219  68fb d001               	bne @s1
   220  68fd 60                 	rts
   221                          @s1:
   222  68fe c90d00             	cmp #13
   223  6901 f005               	beq @e1				; a blank line
   224  6903 c90a00             	cmp #10
   225  6906 d001               	bne @s2
   226                          @e1:
   227  6908 60                 	rts
   228                          @s2:
   229                          	; the line, up to its end, into a temporary copy (tabs made spaces)
   230  6909 a00000             	ldy #0
   231                          @ll:
   232  690c b728               	lda [a2],y
   233  690e 29ff00             	and #$00ff
   234  6911 f013               	beq @le
   235  6913 c90d00             	cmp #13
   236  6916 f00e               	beq @le
   237  6918 c90a00             	cmp #10
   238  691b f009               	beq @le
   239  691d c8                 	iny
   240  691e d0ec               	bne @ll				; (65536 or more: too long)
   241                          @ls:
   242  6920 a914004cc91c       	+ERROR E_LL
   243                          @le:
   244  6926 c0ffff             	cpy #$ffff
   245  6929 f0f5               	beq @ls				; (with the zero, more than 65535)
   246  692b 840c               	sty d3
   247  692d 640e               	stz d3+2
   248  692f c8                 	iny
   249  6930 8400               	sty d0
   250  6932 6402               	stz d0+2
   251  6934 d42ad428           	+PUSH32 a2
   252  6938 d40ed40c           	+PUSH32 d3
   253  693c 205f7b             	jsr talloc			; -> A0
   254  693f 68850c68850e       	+POP32 d3
   255  6945 68852868852a       	+POP32 a2
   256  694b a5208534a5228536   	+MOV32 a0,a5
   257  6953 a00000             	ldy #0
   258  6956 e220               	+A8
   259                          @cl:
   260  6958 c40c               	cpy d3
   261  695a f00d               	beq @ce
   262  695c b728               	lda [a2],y
   263  695e c909               	cmp #9
   264  6960 d002               	bne @cs
   265  6962 a920               	lda #' '
   266                          @cs:
   267  6964 9720               	sta [a0],y
   268  6966 c8                 	iny
   269  6967 80ef               	bra @cl
   270                          @ce:
   271  6969 a900               	lda #0
   272  696b 9720               	sta [a0],y
   273  696d c220               	+A16
   274  696f 18a528650c8528a5...	+ADD32 d3,a2
   275  697c a0d407a5289738c8...	+STD32 a2,D_INGP		; (at the end of this line)
   276  6989 a73429ff00         	+GETC a5
   277  698e 8500               	sta d0
   278  6990 6402               	stz d0+2
   279  6992 20fc0f             	jsr isdigit
   280  6995 9003               	bcc @dg
   281  6997 4cfe69             	jmp @nonum
   282                          @dg:
   283                          	; the same as a line typed in
   284  699a 208405             	jsr linenum
   285  699d a500851ca502851e   	+MOV32 d0,d7
   286  69a5 20a30f             	jsr skipsp
   287  69a8 a90003             	lda #D_CRUNCH
   288  69ab a22400             	ldx #a1
   289  69ae 20f667             	jsr pk_lea
   290  69b1 201d11             	jsr crunch
   291  69b4 a5248518a526851a   	+MOV32 a1,d6
   292  69bc a90003             	lda #D_CRUNCH
   293  69bf a22000             	ldx #a0
   294  69c2 20f667             	jsr pk_lea
   295  69c5 38a518e5208518a5...	+SUB32 a0,d6
   296  69d2 a51ac90000d005a5...	+CMPI32 1,d6
   297  69de d004               	bne @ins
   298  69e0 6418641a           	+CLR32 d6			; just a number: delete that line
   299                          @ins:
   300  69e4 20400b             	jsr edit_line
   301  69e7 20db0c             	jsr clear_all
   302  69ea a0d807             	ldy #D_INGN
   303  69ed 20576a             	jsr pk_incd
   304  69f0 a0d407b7388528c8...	+LDD32 D_INGP,a2
   305  69fd 60                 	rts
   306                          @nonum:
   307  69fe 20666a             	jsr pk_clr
   308  6a01 20190e             	jsr pstr
   309  6a04 4c696e652000       	!tx "Line ",0
   310  6a0a 64006402           	+CLR32 d0
   311  6a0e a0dc07b7388504c8...	+LDD32 D_INGL,d1
   312  6a1b 20f20e             	jsr pint
   313  6a1e 20190e             	jsr pstr
   314  6a21 206f662074686520...	!tx " of the text has no line number: ",0
   315  6a43 a5348520a5368522   	+MOV32 a5,a0
   316  6a4b 20480e             	jsr puts
   317  6a4e 20fc0d             	jsr crlf
   318  6a51 a900004cc91c       	+ERROR E_SN
   319                          
   320                          ; the long at D_x(A6) (Y = x) plus one
   321                          pk_incd:
   322  6a57 b738               	lda [a6],y
   323  6a59 1a                 	inc
   324  6a5a 9738               	sta [a6],y
   325  6a5c d007               	bne @r
   326  6a5e c8                 	iny
   327  6a5f c8                 	iny
   328  6a60 b738               	lda [a6],y
   329  6a62 1a                 	inc
   330  6a63 9738               	sta [a6],y
   331                          @r:
   332  6a65 60                 	rts
   333                          
   334                          ; the program has changed: clear the variables, can't CONTinue
   335                          pk_clr:
   336  6a66 20db0c             	jsr clear_all
   337  6a69 a04000a900009738...	+CLRD32 D_CONTPTR
   338  6a75 60                 	rts
   339                          
   340                          ; print D1 (unsigned), then " lines", a new line, and back to Ready
   341                          pk_lines:
   342  6a76 64006402           	+CLR32 d0
   343  6a7a 20f20e             	jsr pint
   344  6a7d 20190e             	jsr pstr
   345  6a80 206c696e65730d00   	!tx " lines",13,0
   346  6a88 4c6004             	jmp ready			; (the program has changed: anything running stops)
   347                          
   348                          ; ---------------------------------------------------------------- PACK, UNPACK
   349                          
   350                          ; a big endian long at A0 (any address) -> D0, A0 after it
   351                          getlong:
   352  6a8b a00200             	ldy #2
   353  6a8e b720               	lda [a0],y
   354  6a90 eb                 	xba
   355  6a91 8500               	sta d0
   356  6a93 a720               	lda [a0]
   357  6a95 eb                 	xba
   358  6a96 8502               	sta d0+2
   359  6a98 18a5206904008520...	+ADDI32 4,a0
   360  6aa7 60                 	rts
   361                          ; D0 as a big endian long at A1 (any address), A1 after it. keeps D0
   362                          putlong:
   363  6aa8 a502               	lda d0+2
   364  6aaa eb                 	xba
   365  6aab 8724               	sta [a1]
   366  6aad a00200             	ldy #2
   367  6ab0 a500               	lda d0
   368  6ab2 eb                 	xba
   369  6ab3 9724               	sta [a1],y
   370  6ab5 18a5246904008524...	+ADDI32 4,a1
   371  6ac4 60                 	rts
   372                          
   373                          ; the sum of D1 bytes at A0 -> D0 (a byte sum: the same whichever way round the words
   374                          ; and longs are). changes A0, D1
   375                          cksum:
   376  6ac5 64006402           	+CLR32 d0
   377  6ac9 a00000             	ldy #0
   378                          @l:
   379  6acc a5040506           	+TST32 d1
   380  6ad0 f01d               	beq @r
   381  6ad2 b720               	lda [a0],y
   382  6ad4 29ff00             	and #$00ff
   383  6ad7 18                 	clc
   384  6ad8 6500               	adc d0
   385  6ada 8500               	sta d0
   386  6adc 9002               	bcc @n
   387  6ade e602               	inc d0+2
   388                          @n:
   389  6ae0 c8                 	iny
   390  6ae1 d002               	bne @d
   391  6ae3 e622               	inc a0+2			; on to the next 64K
   392                          @d:
   393  6ae5 a504d002c606c604   	+DEC32 d1
   394  6aed 80dd               	bra @l
   395                          @r:
   396  6aef 60                 	rts
   397                          
   398                          ; print D1 as decimal, then " ($hex)"
   399                          pdechex:
   400  6af0 d406d404           	+PUSH32 d1
   401  6af4 64006402           	+CLR32 d0
   402  6af8 20f20e             	jsr pint
   403  6afb 20190e             	jsr pstr
   404  6afe 20282400           	!tx " ($",0
   405  6b02 688504688506       	+POP32 d1
   406  6b08 a90100             	lda #1
   407  6b0b 20e267             	jsr pk_hex
   408  6b0e a92900             	lda #')'
   409  6b11 8500               	sta d0
   410  6b13 4c5f0d             	jmp putc
   411                          
   412                          ; one line header from A0 to A1 with its words and long the other way round (A0 = A1
   413                          ; is fine): little endian <-> big endian. -> X = the length word as it was at A0, A =
   414                          ; that word swapped
   415                          pk_swl:
   416  6b16 a00400             	ldy #4
   417  6b19 b720               	lda [a0],y
   418  6b1b eb                 	xba
   419  6b1c 48                 	pha
   420  6b1d a00200             	ldy #2
   421  6b20 b720               	lda [a0],y
   422  6b22 eb                 	xba
   423  6b23 a00400             	ldy #4
   424  6b26 9724               	sta [a1],y			; (the high and low words change places too)
   425  6b28 68                 	pla
   426  6b29 a00200             	ldy #2
   427  6b2c 9724               	sta [a1],y
   428  6b2e a720               	lda [a0]
   429  6b30 aa                 	tax
   430  6b31 eb                 	xba
   431  6b32 8724               	sta [a1]
   432  6b34 60                 	rts
   433                          
   434                          ; the line headers from A0 to A1 (the text is already there), up to the zero word.
   435                          ; Carry set: A0 is little endian (PACK); clear: A0 is big endian (UNPACK). A0 ends at
   436                          ; the zero word
   437                          pk_conv:
   438  6b35 08                 	php
   439                          @l:
   440  6b36 a720               	lda [a0]
   441  6b38 f01e               	beq @d
   442  6b3a 20166b             	jsr pk_swl
   443  6b3d 28                 	plp
   444  6b3e 08                 	php
   445  6b3f 9001               	bcc @a
   446  6b41 8a                 	txa
   447                          @a:
   448  6b42 48                 	pha
   449  6b43 18                 	clc
   450  6b44 6520               	adc a0
   451  6b46 8520               	sta a0
   452  6b48 9002               	bcc @b
   453  6b4a e622               	inc a0+2
   454                          @b:
   455  6b4c 68                 	pla
   456  6b4d 18                 	clc
   457  6b4e 6524               	adc a1
   458  6b50 8524               	sta a1
   459  6b52 90e2               	bcc @l
   460  6b54 e626               	inc a1+2
   461  6b56 80de               	bra @l
   462                          @d:
   463  6b58 28                 	plp
   464  6b59 60                 	rts
   465                          
   466                          ; PACK address: the program, packed (see PACKVER) at address
   467                          st_pack:
   468  6b5a 202880             	jsr evaladdr
   469  6b5d a5048524a5068526   	+MOV32 d1,a1			; where
   470  6b65 208e6b             	jsr pklen
   471                          	; it has to be in RAM, not in the stack's low memory, not in BASIC's own block
   472  6b68 20a666             	jsr memrange
   473  6b6b d426d424           	+PUSH32 a1
   474  6b6f 20cf6b             	jsr packto
   475  6b72 688514688516       	+POP32 d5
   476  6b78 20190e             	jsr pstr
   477  6b7b 5061636b65642000   	!tx "Packed ",0
   478  6b83 4cb567             	jmp pk_tail
   479                          pk_sig:
   480  6b86 494d4c4250524f47   	!tx "IMLBPROG"
   481                          
   482                          ; D3.L = the program's lines' length (with the zero word), D4.L = the length of a pack of
   483                          ; them. Keeps the rest
   484                          pklen:
   485  6b8e a01000b738850cc8...	+LDD32 D_PRGEND,d3
   486  6b9b 18a50c6902c0850c...	+ADDI32 2-D_SIZE,d3
   487  6baa 38a50ce538850ca5...	+SUB32 a6,d3
   488  6bb7 a50c8510a50e8512   	+MOV32 d3,d4
   489  6bbf 18a5106914008510...	+ADDI32 PK_HDR,d4
   490  6bce 60                 	rts
   491                          
   492                          ; pack the program (D3 from pklen) at A1: the header, then the lines, their headers big
   493                          ; endian as the 68000 has them. Keeps D3-D7/A2-A6
   494                          packto:
   495  6bcf d426d424           	+PUSH32 a1
   496  6bd3 a00600             	ldy #6
   497                          @s:
   498  6bd6 b9866b             	lda pk_sig,y
   499  6bd9 9724               	sta [a1],y
   500  6bdb 88                 	dey
   501  6bdc 88                 	dey
   502  6bdd 10f7               	bpl @s
   503  6bdf 18a5246908008524...	+ADDI32 8,a1
   504  6bee a901008500a90000...	+LDI32 PACKVER,d0
   505  6bf8 20a86a             	jsr putlong
   506  6bfb a50c8500a50e8502   	+MOV32 d3,d0
   507  6c03 20a86a             	jsr putlong
   508  6c06 20f067             	jsr pk_first
   509  6c09 a50c8504a50e8506   	+MOV32 d3,d1
   510  6c11 20c56a             	jsr cksum
   511  6c14 20a86a             	jsr putlong
   512  6c17 20f067             	jsr pk_first			; the lines
   513  6c1a a50c8500a50e8502   	+MOV32 d3,d0
   514  6c22 209f7b             	jsr copyb
   515                          	; their headers big endian, as the 68000 has them
   516  6c25 a301               	lda 1,s
   517  6c27 8524               	sta a1
   518  6c29 a303               	lda 3,s
   519  6c2b 8526               	sta a1+2
   520  6c2d 18a5246914008524...	+ADDI32 PK_HDR,a1
   521  6c3c 20f067             	jsr pk_first
   522  6c3f 38                 	sec
   523  6c40 20356b             	jsr pk_conv
   524  6c43 68                 	pla
   525  6c44 68                 	pla
   526  6c45 60                 	rts
   527                          
   528                          ; UNPACK address: replace the program with the one packed at address (the variables
   529                          ; are cleared). Everything is checked before the program is touched
   530                          st_unpack:
   531  6c46 202880             	jsr evaladdr
   532  6c49 a5048528a506852a   	+MOV32 d1,a2			; the pack
   533  6c51 a90000851ca92000...	+LDI32 X1CEND,d7		; (it can be anywhere in memory)
   534  6c5b 20766c             	jsr unpackfrom
   535  6c5e 20190e             	jsr pstr
   536  6c61 556e7061636b6564...	!tx "Unpacked ",0
   537  6c6b a5148504a5168506   	+MOV32 d5,d1
   538  6c73 4c766a             	jmp pk_lines
   539                          
   540                          ; replace the program with the pack at A2, which can't go past D7 (the variables are
   541                          ; cleared, the files closed) -> D5.L = the lines. Everything is checked before the program
   542                          ; is touched: Not a packed program, Packed by another BASIC version, Out of memory
   543                          unpackfrom:
   544  6c76 a5288500a52a8502   	+MOV32 a2,d0
   545  6c7e 18a5006914008500...	+ADDI32 PK_HDR,d0
   546  6c8d a502c51ed004a500...	+CMP32 d7,d0
   547  6c97 f002               	beq +
   548  6c99 b03c               	bcs @np
   549                          +
   550  6c9b a00600             	ldy #6
   551                          @s:
   552  6c9e b728               	lda [a2],y
   553  6ca0 d9866b             	cmp pk_sig,y
   554  6ca3 d032               	bne @np
   555  6ca5 88                 	dey
   556  6ca6 88                 	dey
   557  6ca7 10f5               	bpl @s
   558  6ca9 a5288520a52a8522   	+MOV32 a2,a0
   559  6cb1 18a5206908008520...	+ADDI32 8,a0
   560  6cc0 208b6a             	jsr getlong
   561  6cc3 a502c90000d005a5...	+CMPI32 PACKVER,d0
   562  6ccf f012               	beq @v
   563  6cd1 a91f004cc91c       	+ERROR E_PV
   564                          @np:
   565  6cd7 a91e004cc91c       	+ERROR E_NP
   566                          @om:
   567  6cdd a901004cc91c       	+ERROR E_OM
   568                          @v:
   569  6ce3 208b6a             	jsr getlong
   570  6ce6 a500850ca502850e   	+MOV32 d0,d3			; the lines' length
   571  6cee 208b6a             	jsr getlong
   572  6cf1 a5008510a5028512   	+MOV32 d0,d4			; their checksum
   573                          	; a sensible length that fits (with room to spare) in this block
   574  6cf9 a50ec90000d005a5...	+CMPI32 2,d3			; (2: an empty program, just the zero word)
   575  6d05 90d0               	bcc @np
   576  6d07 a50c               	lda d3
   577  6d09 4a                 	lsr
   578  6d0a b0cb               	bcs @np
   579  6d0c a5288500a52a8502   	+MOV32 a2,d0
   580  6d14 18a5006914008500...	+ADDI32 PK_HDR,d0
   581  6d23 18a500650c8500a5...	+ADD32 d3,d0
   582  6d30 a502c51ed004a500...	+CMP32 d7,d0
   583  6d3a f002               	beq +
   584  6d3c b099               	bcs @np
   585                          +
   586  6d3e a90044             	lda #D_SIZE+1024
   587  6d41 a22000             	ldx #a0
   588  6d44 20f667             	jsr pk_lea
   589  6d47 18a520650c8520a5...	+ADD32 d3,a0
   590  6d54 a00c00b7388540c8...	+LDD32 D_MEMTOP,t0
   591  6d61 a522c542d004a520...	+CMP32 t0,a0
   592  6d6b 9003               	bcc @o1
   593  6d6d 4cdd6c             	jmp @om
   594                          @o1:
   595  6d70 20a06e             	jsr pk_pkl			; A0 = the pack's lines
   596  6d73 a50c8504a50e8506   	+MOV32 d3,d1
   597  6d7b 20c56a             	jsr cksum
   598  6d7e a502c512d004a500...	+CMP32 d4,d0
   599  6d88 f003               	beq @c1
   600  6d8a 4cd76c             	jmp @np
   601                          @c1:
   602                          	; the lines: each one's length is even and big enough, the numbers go up, the
   603                          	; text ends with a zero, and the zero word comes right at the end
   604  6d8d 20a06e             	jsr pk_pkl			; this line
   605  6d90 a520852ca522852e   	+MOV32 a0,a3
   606  6d98 18a52c650c852ca5...	+ADD32 d3,a3
   607  6da5 38a52ce90200852c...	+SUBI32 2,a3			; where the zero word has to be
   608  6db4 64146416           	+CLR32 d5			; lines
   609  6db8 6418641a           	+CLR32 d6			; the next number has to be at least this
   610                          @ln:
   611  6dbc a720               	lda [a0]			; the length (big endian)
   612  6dbe eb                 	xba
   613  6dbf 8500               	sta d0
   614  6dc1 6402               	stz d0+2
   615  6dc3 a500               	lda d0				; (xba sets Z from 8 bits only)
   616  6dc5 d003               	bne @nz
   617  6dc7 4c536e             	jmp @end
   618                          @nz:
   619  6dca 4a                 	lsr
   620  6dcb b072               	bcs @np2
   621  6dcd a500               	lda d0
   622  6dcf c90700             	cmp #LH+1
   623  6dd2 906b               	bcc @np2
   624  6dd4 a5208524a5228526   	+MOV32 a0,a1
   625  6ddc 18a52465008524a5...	+ADD32 d0,a1			; the next line
   626  6de9 a526c52ed004a524...	+CMP32 a3,a1
   627  6df3 f002               	beq @in
   628  6df5 b048               	bcs @np2
   629                          @in:
   630  6df7 a00200             	ldy #2				; the number (big endian)
   631  6dfa b720               	lda [a0],y
   632  6dfc eb                 	xba
   633  6dfd 8506               	sta d1+2
   634  6dff a00400             	ldy #4
   635  6e02 b720               	lda [a0],y
   636  6e04 eb                 	xba
   637  6e05 8504               	sta d1
   638  6e07 a506c9ffffd005a5...	+CMPI32 DIRECT,d1
   639  6e13 b02a               	bcs @np2
   640  6e15 a506c51ad004a504...	+CMP32 d6,d1
   641  6e1f 901e               	bcc @np2
   642  6e21 a5048518a506851a   	+MOV32 d1,d6
   643  6e29 e618d002e61a       	+INC32 d6
   644  6e2f a400               	ldy d0				; the text's zero (or the padding after it)
   645  6e31 88                 	dey
   646  6e32 88                 	dey
   647  6e33 b720               	lda [a0],y
   648  6e35 8900ff             	bit #$ff00
   649  6e38 f008               	beq @zok
   650  6e3a 89ff00             	bit #$00ff
   651  6e3d f003               	beq @zok
   652                          @np2:
   653  6e3f 4cd76c             	jmp @np
   654                          @zok:
   655  6e42 e614d002e616       	+INC32 d5
   656  6e48 a5248520a5268522   	+MOV32 a1,a0
   657  6e50 4cbc6d             	jmp @ln
   658                          @end:
   659  6e53 a522c52ed004a520...	+CMP32 a3,a0
   660  6e5d d0e0               	bne @np2
   661                          	; all good: in it goes
   662  6e5f d416d414           	+PUSH32 d5
   663  6e63 20a06e             	jsr pk_pkl
   664  6e66 a90040             	lda #D_SIZE
   665  6e69 a22400             	ldx #a1
   666  6e6c 20f667             	jsr pk_lea
   667  6e6f a50c8500a50e8502   	+MOV32 d3,d0
   668  6e77 20c758             	jsr movebytes
   669  6e7a 20f067             	jsr pk_first			; the headers little endian
   670  6e7d a5208524a5228526   	+MOV32 a0,a1
   671  6e85 18                 	clc
   672  6e86 20356b             	jsr pk_conv
   673  6e89 a01000a5209738c8...	+STD32 a0,D_PRGEND		; (the zero word)
   674  6e96 20666a             	jsr pk_clr
   675  6e99 688514688516       	+POP32 d5
   676  6e9f 60                 	rts
   677                          
   678                          ; A0 = the pack's lines (A2 + PK_HDR)
   679                          pk_pkl:
   680  6ea0 a5288520a52a8522   	+MOV32 a2,a0
   681  6ea8 18a5206914008520...	+ADDI32 PK_HDR,a0
   682  6eb7 60                 	rts
   683                          
   684                          ; ---------------------------------------------------------------- big ellipses
   685                          
   686                          ; FACC (or FARG) = ((the long at X) op (the long at Y)) / 2, op: carry clear +, set -;
   687                          ; then stored at D_xxx(A6), A = xxx
   688                          pk_eh:
   689  6eb8 48                 	pha
   690  6eb9 08                 	php
   691  6eba 5a                 	phy
   692  6ebb 20df6e             	jsr pk_ldx
   693  6ebe 20ca71             	jsr bf_ldi
   694  6ec1 fa                 	plx
   695  6ec2 20df6e             	jsr pk_ldx
   696  6ec5 20cf71             	jsr bf_argi
   697  6ec8 a20400             	ldx #FP_ADD-FP_INIT
   698  6ecb 28                 	plp
   699  6ecc 9001               	bcc @a
   700  6ece e8                 	inx				; FP_SUB
   701                          @a:
   702  6ecf 201f72             	jsr pk_fx
   703  6ed2 201372             	jsr bf_half
   704  6ed5 68                 	pla
   705  6ed6 a22c00             	ldx #a3
   706  6ed9 20f667             	jsr pk_lea
   707  6edc 4cfb71             	jmp bf_st
   708                          
   709                          ; D1 = the pseudo register at X
   710                          pk_ldx:
   711  6edf b500               	lda 0,x
   712  6ee1 8504               	sta d1
   713  6ee3 b502               	lda 2,x
   714  6ee5 8506               	sta d1+2
   715  6ee7 60                 	rts
   716                          
   717                          ; A1-A4 = the four D_E.. addresses from pk_etab+Y (Y = 0 rows, 8 columns)
   718                          pk_ld4:
   719  6ee8 a22400             	ldx #a1
   720                          @l:
   721  6eeb b9fd6e             	lda pk_etab,y
   722  6eee 20f667             	jsr pk_lea
   723  6ef1 c8                 	iny
   724  6ef2 c8                 	iny
   725  6ef3 e8                 	inx
   726  6ef4 e8                 	inx
   727  6ef5 e8                 	inx
   728  6ef6 e8                 	inx
   729  6ef7 e03400             	cpx #a1+16
   730  6efa d0ef               	bne @l
   731  6efc 60                 	rts
   732                          pk_etab:
   733  6efd a007b8079407ac07   	!word D_ECY, D_EB, D_ECX, D_EA	; rows
   734  6f05 9407ac07a007b807   	!word D_ECX, D_EA, D_ECY, D_EB	; columns
   735                          
   736                          ; is the loop over: the pseudo register at X (not negative) >= A (the screen size), or
   737                          ; greater than D0 (signed)? carry set if so
   738                          pk_lim:
   739  6f0d 8540               	sta t0
   740  6f0f b502               	lda 2,x
   741  6f11 d016               	bne @y
   742  6f13 b500               	lda 0,x
   743  6f15 c540               	cmp t0
   744  6f17 b010               	bcs @y
   745  6f19 38                 	sec
   746  6f1a a500               	lda d0
   747  6f1c f500               	sbc 0,x
   748  6f1e a502               	lda d0+2
   749  6f20 f502               	sbc 2,x
   750  6f22 5003               	bvc @v
   751  6f24 490080             	eor #$8000
   752                          @v:
   753  6f27 0a                 	asl				; carry = the sign of D0 - it
   754  6f28 60                 	rts
   755                          @y:
   756  6f29 38                 	sec
   757  6f2a 60                 	rts
   758                          
   759                          ; an ellipse in the rectangle D2-D5 (in order) more than 512 pixels across: worked out a
   760                          ; row (and, for the outline, a column) at a time on the screen, with floats. D6 = fill
   761                          ; (stack, after the pushes: D2 at 1,s, D3 5, D4 9, D5 13, D6 17, D7 21)
   762                          bigellipse:
   763  6f2b a50ac512d004a508...	+CMP32 d4,d2
   764  6f35 d003               	bne @w
   765  6f37 4c6345             	jmp dline			; no width: a line (D4 = D2 already)
   766                          @w:
   767  6f3a a50ec516d004a50c...	+CMP32 d5,d3
   768  6f44 d003               	bne @h
   769  6f46 4cb744             	jmp hline			; no height
   770                          @h:
   771  6f49 d41ed41c           	+PUSH32 d7
   772  6f4d d41ad418           	+PUSH32 d6
   773  6f51 d416d414           	+PUSH32 d5
   774  6f55 d412d410           	+PUSH32 d4
   775  6f59 d40ed40c           	+PUSH32 d3
   776  6f5d d40ad408           	+PUSH32 d2
   777                          	; the middle and the half sizes
   778  6f61 a20800             	ldx #d2
   779  6f64 a01000             	ldy #d4
   780  6f67 a99407             	lda #D_ECX
   781  6f6a 18                 	clc
   782  6f6b 20b86e             	jsr pk_eh
   783  6f6e a21000             	ldx #d4
   784  6f71 a00800             	ldy #d2
   785  6f74 a9ac07             	lda #D_EA
   786  6f77 38                 	sec
   787  6f78 20b86e             	jsr pk_eh
   788  6f7b a20c00             	ldx #d3
   789  6f7e a01400             	ldy #d5
   790  6f81 a9a007             	lda #D_ECY
   791  6f84 18                 	clc
   792  6f85 20b86e             	jsr pk_eh
   793  6f88 a21400             	ldx #d5
   794  6f8b a00c00             	ldy #d3
   795  6f8e a9b807             	lda #D_EB
   796  6f91 38                 	sec
   797  6f92 20b86e             	jsr pk_eh
   798                          	; the rows on the screen: x = middle +- a * sqrt(1 - ((y - middle) / b)^2)
   799  6f95 a305               	lda 5,s
   800  6f97 850c               	sta d3
   801  6f99 a307               	lda 7,s
   802  6f9b 850e               	sta d3+2
   803  6f9d 1004               	bpl @rl
   804  6f9f 640c640e           	+CLR32 d3
   805                          @rl:
   806  6fa3 a30d               	lda 13,s
   807  6fa5 8500               	sta d0
   808  6fa7 a30f               	lda 15,s
   809  6fa9 8502               	sta d0+2
   810  6fab a0e601b738         	+LDD D_GH
   811  6fb0 a20c00             	ldx #d3
   812  6fb3 200d6f             	jsr pk_lim
   813  6fb6 b044               	bcs @rd
   814  6fb8 a50c8504a50e8506   	+MOV32 d3,d1
   815  6fc0 a00000             	ldy #0
   816  6fc3 20e86e             	jsr pk_ld4
   817  6fc6 209570             	jsr bf_span			; -> D2, D4 (or N set: no span)
   818  6fc9 3029               	bmi @rn
   819  6fcb a315               	lda 21,s			; the color
   820  6fcd 851c               	sta d7
   821  6fcf a317               	lda 23,s
   822  6fd1 851e               	sta d7+2
   823  6fd3 a311               	lda 17,s			; fill?
   824  6fd5 0313               	ora 19,s
   825  6fd7 d018               	bne @rf
   826  6fd9 202244             	jsr pset
   827  6fdc a508               	lda d2				; exg d2,d4
   828  6fde a610               	ldx d4
   829  6fe0 8510               	sta d4
   830  6fe2 8608               	stx d2
   831  6fe4 a50a               	lda d2+2
   832  6fe6 a612               	ldx d4+2
   833  6fe8 8512               	sta d4+2
   834  6fea 860a               	stx d2+2
   835  6fec 202244             	jsr pset
   836  6fef 8003               	bra @rn
   837                          @rf:
   838  6ff1 20b744             	jsr hline
   839                          @rn:
   840  6ff4 e60cd002e60e       	+INC32 d3
   841  6ffa 80a7               	bra @rl
   842                          @rd:
   843  6ffc a311               	lda 17,s
   844  6ffe 0313               	ora 19,s
   845  7000 d06e               	bne @done
   846                          	; the outline needs the columns too (where it's steep, rows leave gaps)
   847  7002 a301               	lda 1,s
   848  7004 8508               	sta d2
   849  7006 a303               	lda 3,s
   850  7008 850a               	sta d2+2
   851  700a 1004               	bpl @cl
   852  700c 6408640a           	+CLR32 d2
   853                          @cl:
   854  7010 a309               	lda 9,s
   855  7012 8500               	sta d0
   856  7014 a30b               	lda 11,s
   857  7016 8502               	sta d0+2
   858  7018 a0e401b738         	+LDD D_GW
   859  701d a20800             	ldx #d2
   860  7020 200d6f             	jsr pk_lim
   861  7023 b04b               	bcs @done
   862  7025 a5088504a50a8506   	+MOV32 d2,d1
   863  702d d40ad408           	+PUSH32 d2
   864  7031 a00800             	ldy #8
   865  7034 20e86e             	jsr pk_ld4
   866  7037 209570             	jsr bf_span			; -> D2, D4: the top and bottom
   867  703a 3026               	bmi @cn
   868  703c a508850ca50a850e   	+MOV32 d2,d3
   869  7044 a301               	lda 1,s
   870  7046 8508               	sta d2
   871  7048 a303               	lda 3,s
   872  704a 850a               	sta d2+2
   873  704c a319               	lda 25,s
   874  704e 851c               	sta d7
   875  7050 a31b               	lda 27,s
   876  7052 851e               	sta d7+2
   877  7054 202244             	jsr pset
   878  7057 a510850ca512850e   	+MOV32 d4,d3
   879  705f 202244             	jsr pset
   880                          @cn:
   881  7062 68850868850a       	+POP32 d2
   882  7068 e608d002e60a       	+INC32 d2
   883  706e 80a0               	bra @cl
   884                          @done:
   885  7070 68850868850a       	+POP32 d2
   886  7076 68850c68850e       	+POP32 d3
   887  707c 688510688512       	+POP32 d4
   888  7082 688514688516       	+POP32 d5
   889  7088 68851868851a       	+POP32 d6
   890  708e 68851c68851e       	+POP32 d7
   891  7094 60                 	rts
   892                          
   893                          ; for row (or column) D1 of an ellipse with middle (A1) and half size (A2) that way,
   894                          ; and middle (A3) and half size (A4) the other way: the two ends of the span across it
   895                          ; -> D2, D4 (clamped to -1..32767). N set (D0 = -1) if it doesn't reach that row. keeps
   896                          ; D3, D5-D7, A1-A4
   897                          bf_span:
   898  7095 d42ed42c           	+PUSH32 a3			; the other middle
   899  7099 20ca71             	jsr bf_ldi			; ((D1 - middle) / half) ^ 2
   900  709c a5248520a5268522   	+MOV32 a1,a0
   901  70a4 20e371             	jsr bf_arg
   902  70a7 a20500             	ldx #FP_SUB-FP_INIT
   903  70aa 201f72             	jsr pk_fx
   904  70ad a5288520a52a8522   	+MOV32 a2,a0
   905  70b5 20e371             	jsr bf_arg
   906  70b8 a20300             	ldx #FP_DIV-FP_INIT
   907  70bb 201f72             	jsr pk_fx
   908  70be a9e0fc8520a91b00...	+LDI32 FPACC,a0
   909  70c8 20e371             	jsr bf_arg
   910  70cb a20200             	ldx #FP_MUL-FP_INIT
   911  70ce 201f72             	jsr pk_fx
   912  70d1 20ab71             	jsr pk_stet
   913  70d4 a92100             	lda #X+1			; 1 - that
   914  70d7 a20000             	ldx #0
   915  70da 202272             	jsr pk_fv
   916  70dd 20b671             	jsr pk_aret
   917  70e0 a20500             	ldx #FP_SUB-FP_INIT
   918  70e3 201f72             	jsr pk_fx
   919  70e6 a21300             	ldx #FP_CLASS-FP_INIT
   920  70e9 201f72             	jsr pk_fx
   921  70ec e220               	+A8
   922  70ee afbffc1b           	lda FPCOND
   923  70f2 c220               	+A16
   924  70f4 290200             	and #2
   925  70f7 d047               	bne @none			; negative: the ellipse doesn't reach this far
   926  70f9 a92100             	lda #X+1			; sqrt * the other half: how far either side
   927  70fc a21200             	ldx #FP_FUNC-FP_INIT
   928  70ff 202272             	jsr pk_fv
   929  7102 a5308520a5328522   	+MOV32 a4,a0
   930  710a 20e371             	jsr bf_arg
   931  710d a20200             	ldx #FP_MUL-FP_INIT
   932  7110 201f72             	jsr pk_fx
   933  7113 20ab71             	jsr pk_stet
   934  7116 a20500             	ldx #FP_SUB-FP_INIT		; other middle - that
   935  7119 205471             	jsr pk_end
   936  711c a5048508a506850a   	+MOV32 d1,d2
   937  7124 a20400             	ldx #FP_ADD-FP_INIT		; other middle + that
   938  7127 205471             	jsr pk_end
   939  712a a5048510a5068512   	+MOV32 d1,d4
   940  7132 68852c68852e       	+POP32 a3
   941  7138 64006402           	+CLR32 d0
   942  713c a90000             	lda #0
   943  713f 60                 	rts
   944                          @none:
   945  7140 68852c68852e       	+POP32 a3
   946  7146 a9ffff8500a9ffff...	+LDI32 -1,d0
   947  7150 a9ffff             	lda #$ffff
   948  7153 60                 	rts
   949                          
   950                          ; (bf_span) FACC = the other middle (pushed by bf_span) op D_ET (X = op) -> D1
   951                          pk_end:
   952  7154 da                 	phx
   953  7155 a305               	lda 5,s
   954  7157 8520               	sta a0
   955  7159 a307               	lda 7,s
   956  715b 8522               	sta a0+2
   957  715d a9e0fc852ca91b00...	+LDI32 FPACC,a3
   958  7167 200d74             	jsr fcopy
   959  716a 20b671             	jsr pk_aret
   960  716d fa                 	plx
   961  716e 201f72             	jsr pk_fx
   962                          	; fall into bf_int
   963                          
   964                          ; FACC rounded -> D1, clamped to -1..32767 (off the screen either way)
   965                          bf_int:
   966  7171 a92700             	lda #X+7
   967  7174 a21200             	ldx #FP_FUNC-FP_INIT
   968  7177 202272             	jsr pk_fv
   969  717a a21400             	ldx #FP_ISAVEC-FP_INIT
   970  717d 201f72             	jsr pk_fx
   971  7180 20a674             	jsr rdfpint
   972  7183 a502               	lda d0+2
   973  7185 300e               	bmi @neg
   974  7187 0500               	ora d0
   975  7189 0506               	ora d1+2
   976  718b d013               	bne @big
   977  718d a504               	lda d1
   978  718f c90080             	cmp #32768
   979  7192 b00c               	bcs @big
   980  7194 60                 	rts
   981                          @neg:
   982  7195 a9ffff8504a9ffff...	+LDI32 -1,d1
   983  719f 60                 	rts
   984                          @big:
   985  71a0 a9ff7f8504a90000...	+LDI32 32767,d1
   986  71aa 60                 	rts
   987                          
   988                          ; D_ET(A6) = FACC; FARG = D_ET(A6)
   989                          pk_stet:
   990  71ab a9c407             	lda #D_ET
   991  71ae a22c00             	ldx #a3
   992  71b1 20f667             	jsr pk_lea
   993  71b4 8045               	bra bf_st
   994                          pk_aret:
   995  71b6 a9c407             	lda #D_ET
   996  71b9 a22000             	ldx #a0
   997  71bc 20f667             	jsr pk_lea
   998  71bf 8022               	bra bf_arg
   999                          
  1000                          ; A = the sign of D1 as a word ($0000 or $ffff)
  1001                          pk_sgn:
  1002  71c1 a90000             	lda #0
  1003  71c4 a606               	ldx d1+2
  1004  71c6 1001               	bpl @r
  1005  71c8 3a                 	dec
  1006                          @r:
  1007  71c9 60                 	rts
  1008                          
  1009                          ; D1 (32 bits, signed) -> FACC / FARG (D0 = its sign; keeps D1)
  1010                          bf_ldi:
  1011  71ca a92000             	lda #X
  1012  71cd 8003               	bra pk_ild
  1013                          bf_argi:
  1014  71cf a96000             	lda #XA
  1015                          pk_ild:
  1016  71d2 48                 	pha
  1017  71d3 20c171             	jsr pk_sgn
  1018  71d6 8500               	sta d0
  1019  71d8 8502               	sta d0+2
  1020  71da 208d74             	jsr wrfpint
  1021  71dd 68                 	pla
  1022  71de a20700             	ldx #FP_ILOAD-FP_INIT
  1023  71e1 803f               	bra pk_fv
  1024                          ; FARG = the float at A0
  1025                          bf_arg:
  1026  71e3 d42ed42c           	+PUSH32 a3
  1027  71e7 a9f0fc852ca91b00...	+LDI32 FPARG,a3
  1028  71f1 200d74             	jsr fcopy
  1029  71f4 68852c68852e       	+POP32 a3
  1030  71fa 60                 	rts
  1031                          ; the float at A3 = FACC
  1032                          bf_st:
  1033  71fb d422d420           	+PUSH32 a0
  1034  71ff a9e0fc8520a91b00...	+LDI32 FPACC,a0
  1035  7209 200d74             	jsr fcopy
  1036  720c 688520688522       	+POP32 a0
  1037  7212 60                 	rts
  1038                          ; FACC = FACC / 2
  1039                          bf_half:
  1040  7213 a96200             	lda #XA+2
  1041  7216 a20000             	ldx #0
  1042  7219 202272             	jsr pk_fv
  1043  721c a20300             	ldx #FP_DIV-FP_INIT
  1044                          	; fall into pk_fx
  1045                          
  1046                          ; an FP command: A (8 bits) to FP_INIT+X; pk_fx sends X (FACC, 80 bit)
  1047                          pk_fx:
  1048  721f a92000             	lda #X
  1049                          pk_fv:
  1050  7222 e220               	+A8
  1051  7224 9f40fc1b           	sta FP_INIT,x
  1052  7228 c220               	+A16
  1053  722a 60                 	rts
  1054                          
  1055                          
  1056                          ; ---------------------------------------------------------------- DRAWTEXT, TEXTWIDTH
  1057                          
  1058                          ; A1 = the glyph in "font" of character A (not in the font: the box)
  1059                          pk_glyph:
  1060  722b 38                 	sec
  1061  722c e92000             	sbc #32
  1062  722f 9005               	bcc @box
  1063  7231 c95f00             	cmp #95
  1064  7234 9003               	bcc @g
  1065                          @box:
  1066  7236 a95f00             	lda #95
  1067                          @g:
  1068  7239 8524               	sta a1				; * 10
  1069  723b 0a                 	asl
  1070  723c 0a                 	asl
  1071  723d 6524               	adc a1
  1072  723f 0a                 	asl
  1073  7240 18                 	clc
  1074  7241 6900f2             	adc #font & $ffff
  1075  7244 8524               	sta a1
  1076  7246 a91c00             	lda #(font >> 16) & $ffff
  1077  7249 690000             	adc #0
  1078  724c 8526               	sta a1+2
  1079  724e 60                 	rts
  1080                          
  1081                          ; a whole number (32 bits) to the long at D_xxx(A6), A = xxx
  1082                          pk_crd:
  1083  724f 48                 	pha
  1084  7250 201380             	jsr evalint
  1085  7253 20c171             	jsr pk_sgn
  1086  7256 c500               	cmp d0
  1087  7258 d010               	bne @fc
  1088  725a c502               	cmp d0+2
  1089  725c d00c               	bne @fc
  1090  725e 7a                 	ply
  1091  725f a504               	lda d1
  1092  7261 9738               	sta [a6],y
  1093  7263 c8                 	iny
  1094  7264 c8                 	iny
  1095  7265 a506               	lda d1+2
  1096  7267 9738               	sta [a6],y
  1097  7269 60                 	rts
  1098                          @fc:
  1099  726a 4c2d81             	jmp fcerr
  1100                          
  1101                          ; D0 = the next character (peek): A = it, 8 bits
  1102                          pk_peek:
  1103  726d 20b60f             	jsr peek
  1104  7270 a500               	lda d0
  1105  7272 29ff00             	and #$00ff
  1106  7275 60                 	rts
  1107                          
  1108                          ; DRAWTEXT(x, y, text$ [, color]): text in BASIC's font (see "font" at the end), the top
  1109                          ; left corner of the first letter at (x, y), in GRCOLOR or the color given. Only the
  1110                          ; letters' pixels are drawn; anything off the screen is left out
  1111                          st_drawtext:
  1112  7276 f40000             	pea 0				; parentheses?
  1113  7279 206d72             	jsr pk_peek
  1114  727c c92800             	cmp #'('
  1115  727f d00b               	bne @a
  1116  7281 e634d002e636       	+INC32 a5
  1117  7287 a90100             	lda #1
  1118  728a 8301               	sta 1,s
  1119                          @a:
  1120  728c a9c001             	lda #D_GARG
  1121  728f 204f72             	jsr pk_crd
  1122  7292 a92c00850020c70f   	+EXPECT ','
  1123  729a a9c401             	lda #D_GARG+4
  1124  729d 204f72             	jsr pk_crd
  1125  72a0 a92c00850020c70f   	+EXPECT ','
  1126  72a8 200280             	jsr evalstr
  1127  72ab a08600             	ldy #D_VA+6			; the text: pointer, then length (on top)
  1128  72ae b738               	lda [a6],y
  1129  72b0 48                 	pha
  1130  72b1 a08400             	ldy #D_VA+4
  1131  72b4 b738               	lda [a6],y
  1132  72b6 48                 	pha
  1133  72b7 a08a00             	ldy #D_VA+10
  1134  72ba b738               	lda [a6],y
  1135  72bc 48                 	pha
  1136  72bd a08800             	ldy #D_VA+8
  1137  72c0 b738               	lda [a6],y
  1138  72c2 48                 	pha
  1139  72c3 a90200             	lda #2
  1140  72c6 a0e0019738         	+STD D_GCNT
  1141  72cb 206d72             	jsr pk_peek
  1142  72ce c92c00             	cmp #','
  1143  72d1 d014               	bne @nc
  1144  72d3 e634d002e636       	+INC32 a5
  1145  72d9 a9c801             	lda #D_GARG+8
  1146  72dc 204f72             	jsr pk_crd
  1147  72df a90300             	lda #3
  1148  72e2 a0e0019738         	+STD D_GCNT
  1149                          @nc:
  1150  72e7 a309               	lda 9,s
  1151  72e9 f008               	beq @np
  1152  72eb a92900850020c70f   	+EXPECT ')'
  1153                          @np:
  1154  72f3 20ea42             	jsr gsetup			; (not a graphics mode: Illegal function call)
  1155  72f6 a90200             	lda #2
  1156  72f9 8500               	sta d0
  1157  72fb 6402               	stz d0+2
  1158  72fd 20ad43             	jsr gcolor			; -> D7
  1159  7300 688510688512       	+POP32 d4			; characters
  1160  7306 68852868852a       	+POP32 a2
  1161  730c 68                 	pla
  1162  730d a0c001b7388514c8...	+LDD32 D_GARG,d5		; x
  1163  731a a0c401b7388518c8...	+LDD32 D_GARG+4,d6		; y
  1164                          @ch:
  1165  7327 a5100512           	+TST32 d4
  1166  732b f07f               	beq @r
  1167  732d a510d002c612c610   	+DEC32 d4
  1168  7335 a728               	lda [a2]
  1169  7337 29ff00             	and #$00ff
  1170  733a e628d002e62a       	+INC32 a2
  1171  7340 202b72             	jsr pk_glyph
  1172  7343 a724               	lda [a1]			; its width
  1173  7345 29ff00             	and #$00ff
  1174  7348 48                 	pha
  1175  7349 e624d002e626       	+INC32 a1
  1176  734f a518850ca51a850e   	+MOV32 d6,d3			; row by row
  1177  7357 a90800             	lda #8
  1178  735a 8530               	sta a4
  1179                          @row:
  1180  735c a724               	lda [a1]
  1181  735e 29ff00             	and #$00ff
  1182  7361 852c               	sta a3
  1183  7363 e624d002e626       	+INC32 a1
  1184  7369 a52c               	lda a3
  1185  736b f025               	beq @rn				; nothing on this row
  1186  736d a5148508a516850a   	+MOV32 d5,d2
  1187                          @col:
  1188  7375 a508               	lda d2
  1189  7377 38                 	sec
  1190  7378 e514               	sbc d5
  1191  737a c301               	cmp 1,s
  1192  737c b014               	bcs @rn
  1193  737e 062c               	asl a3				; bit 7 is the left pixel
  1194  7380 a52c               	lda a3
  1195  7382 890001             	bit #$0100
  1196  7385 f003               	beq @cn
  1197  7387 202244             	jsr pset
  1198                          @cn:
  1199  738a e608d002e60a       	+INC32 d2
  1200  7390 80e3               	bra @col
  1201                          @rn:
  1202  7392 e60cd002e60e       	+INC32 d3
  1203  7398 c630               	dec a4
  1204  739a 10c0               	bpl @row
  1205  739c 68                 	pla
  1206  739d 38                 	sec				; on to the next letter, a pixel further
  1207  739e 6514               	adc d5
  1208  73a0 8514               	sta d5
  1209  73a2 a516               	lda d5+2
  1210  73a4 690000             	adc #0
  1211  73a7 8516               	sta d5+2
  1212  73a9 4c2773             	jmp @ch
  1213                          @r:
  1214  73ac 60                 	rts
  1215                          
  1216                          ; TEXTWIDTH(text$): how many pixels wide DRAWTEXT draws it (the letters and the 1 pixel
  1217                          ; gaps between them; 0 for "")
  1218                          fn_textwidth:
  1219  73ad 209680             	jsr pstrarg
  1220  73b0 a08400b7388528c8...	+LDD32 D_VA+4,a2
  1221  73bd a08800b7388510c8...	+LDD32 D_VA+8,d4
  1222  73ca 64046406           	+CLR32 d1			; the width
  1223  73ce a5100512           	+TST32 d4
  1224  73d2 f032               	beq @r
  1225                          @l:
  1226  73d4 a728               	lda [a2]
  1227  73d6 29ff00             	and #$00ff
  1228  73d9 e628d002e62a       	+INC32 a2
  1229  73df 202b72             	jsr pk_glyph
  1230  73e2 a724               	lda [a1]
  1231  73e4 29ff00             	and #$00ff
  1232  73e7 38                 	sec				; and the gap after it
  1233  73e8 6504               	adc d1
  1234  73ea 8504               	sta d1
  1235  73ec 9002               	bcc @n
  1236  73ee e606               	inc d1+2
  1237                          @n:
  1238  73f0 a510d002c612c610   	+DEC32 d4
  1239  73f8 a5100512           	+TST32 d4
  1240  73fc d0d6               	bne @l
  1241  73fe a504d002c606c604   	+DEC32 d1			; (no gap after the last one)
  1242                          @r:
  1243  7406 64006402           	+CLR32 d0
  1244  740a 4caa80             	jmp setint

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
    29  740d a00800             	ldy #8
    30  7410 b720               -	lda [a0],y
    31  7412 972c               	sta [a3],y
    32  7414 88                 	dey
    33  7415 88                 	dey
    34  7416 10f8               	bpl -
    35  7418 60                 	rts
    36                          
    37                          ; FPACC = the 10 bytes at D_VA+4 / at A0+4; and back. They keep the pseudo registers
    38                          nm_vain:
    39  7419 204d74             	jsr nm_pva
    40                          nm_fin:
    41  741c a00000             	ldy #0
    42  741f bb                 -	tyx
    43  7420 b780               	lda [nm_p],y
    44  7422 9fe0fc1b           	sta FPACC,x
    45  7426 c8                 	iny
    46  7427 c8                 	iny
    47  7428 c00a00             	cpy #10
    48  742b d0f2               	bne -
    49  742d 60                 	rts
    50                          nm_a0in:
    51  742e 205d74             	jsr nm_pa0
    52  7431 80e9               	bra nm_fin
    53                          nm_vaout:
    54  7433 204d74             	jsr nm_pva
    55  7436 8003               	bra nm_fout
    56                          nm_a0out:
    57  7438 205d74             	jsr nm_pa0
    58                          nm_fout:
    59  743b a00000             	ldy #0
    60  743e bb                 -	tyx
    61  743f bfe0fc1b           	lda FPACC,x
    62  7443 9780               	sta [nm_p],y
    63  7445 c8                 	iny
    64  7446 c8                 	iny
    65  7447 c00a00             	cpy #10
    66  744a d0f2               	bne -
    67  744c 60                 	rts
    68                          nm_pva:
    69  744d 18a5386984008580...	+LEAD D_VA+4,nm_p
    70  745c 60                 	rts
    71                          nm_pa0:
    72  745d 18                 	clc
    73  745e a520               	lda a0
    74  7460 690400             	adc #4
    75  7463 8580               	sta nm_p
    76  7465 a522               	lda a0+2
    77  7467 690000             	adc #0
    78  746a 8582               	sta nm_p+2
    79  746c 60                 	rts
    80                          
    81                          ; FP_CLASS on FACC -> A = FPCOND
    82                          nm_class:
    83  746d e220               	+A8
    84  746f a920               	lda #X
    85  7471 8f53fc1b           	sta FP_CLASS
    86  7475 afbffc1b           	lda FPCOND
    87  7479 c220               	+A16
    88  747b 29ff00             	and #$00ff
    89  747e 60                 	rts
    90                          
    91                          ; FACC after an operation: infinite -> Overflow, not a number -> Illegal function call
    92                          fcheck:
    93  747f 206d74             	jsr nm_class
    94  7482 892000             	bit #$20
    95  7485 d038               	bne nm_ov
    96  7487 891000             	bit #$10
    97  748a d039               	bne nm_fc
    98  748c 60                 	rts
    99                          
   100                          ; D0:D1 to FPINT (little endian). keeps all registers
   101                          wrfpint:
   102  748d a504               	lda d1
   103  748f 8fd8fc1b           	sta FPINT
   104  7493 a506               	lda d1+2
   105  7495 8fdafc1b           	sta FPINT+2
   106  7499 a500               	lda d0
   107  749b 8fdcfc1b           	sta FPINT+4
   108  749f a502               	lda d0+2
   109  74a1 8fdefc1b           	sta FPINT+6
   110  74a5 60                 	rts
   111                          
   112                          ; FPINT -> D0:D1
   113                          rdfpint:
   114  74a6 afd8fc1b           	lda FPINT
   115  74aa 8504               	sta d1
   116  74ac afdafc1b           	lda FPINT+2
   117  74b0 8506               	sta d1+2
   118  74b2 afdcfc1b           	lda FPINT+4
   119  74b6 8500               	sta d0
   120  74b8 afdefc1b           	lda FPINT+6
   121  74bc 8502               	sta d0+2
   122  74be 60                 	rts
   123                          
   124                          nm_ov:
   125  74bf a904004cc91c       	+ERROR E_OV
   126                          nm_fc:
   127  74c5 a906004cc91c       	+ERROR E_FC
   128                          nm_tm:
   129  74cb a903004cc91c       	+ERROR E_TM
   130                          nm_om:
   131  74d1 a901004cc91c       	+ERROR E_OM
   132                          nm_ls:
   133  74d7 a90c004cc91c       	+ERROR E_LS
   134                          
   135                          ; the value at A0 to an integer (floats are rounded), in place -> D0:D1. keeps A0-A2
   136                          toint:
   137  74dd a720               	lda [a0]
   138  74df c90100             	cmp #T_INT
   139  74e2 d014               	bne @f
   140  74e4 a00400             	ldy #4				; D0:D1 = the 8 bytes at A0+4 (high long first)
   141  74e7 a20000             	ldx #0
   142  74ea b720               -	lda [a0],y
   143  74ec 9500               	sta d0,x
   144  74ee c8                 	iny
   145  74ef c8                 	iny
   146  74f0 e8                 	inx
   147  74f1 e8                 	inx
   148  74f2 e00800             	cpx #8
   149  74f5 d0f3               	bne -
   150  74f7 60                 	rts
   151                          @f:
   152  74f8 c90200             	cmp #T_FLT
   153  74fb d0ce               	bne nm_tm
   154  74fd 202e74             	jsr nm_a0in
   155  7500 e220               	+A8
   156  7502 a927               	lda #X+7			; round
   157  7504 8f52fc1b           	sta FP_FUNC
   158  7508 a920               	lda #X
   159  750a 8f54fc1b           	sta FP_ISAVEC
   160  750e afbffc1b           	lda FPCOND
   161  7512 c220               	+A16
   162  7514 292000             	and #$20
   163  7517 d0a6               	bne nm_ov
   164  7519 20a674             	jsr rdfpint
   165  751c a90100             	lda #T_INT
   166  751f 8720               	sta [a0]
   167  7521 a00400             	ldy #4
   168  7524 a20000             	ldx #0
   169  7527 b500               -	lda d0,x
   170  7529 9720               	sta [a0],y
   171  752b c8                 	iny
   172  752c c8                 	iny
   173  752d e8                 	inx
   174  752e e8                 	inx
   175  752f e00800             	cpx #8
   176  7532 d0f3               	bne -
   177  7534 60                 	rts
   178                          
   179                          ; the value at A0 to a float, in place. keeps A0-A2 (and all the others)
   180                          toflt:
   181  7535 a720               	lda [a0]
   182  7537 c90200             	cmp #T_FLT
   183  753a f03b               	beq @r
   184  753c c90100             	cmp #T_INT
   185  753f d08a               	bne nm_tm
   186  7541 a00800             	ldy #8				; FPINT = the low long, then the high long
   187  7544 b720               	lda [a0],y
   188  7546 8fd8fc1b           	sta FPINT
   189  754a a00a00             	ldy #10
   190  754d b720               	lda [a0],y
   191  754f 8fdafc1b           	sta FPINT+2
   192  7553 a00400             	ldy #4
   193  7556 b720               	lda [a0],y
   194  7558 8fdcfc1b           	sta FPINT+4
   195  755c a00600             	ldy #6
   196  755f b720               	lda [a0],y
   197  7561 8fdefc1b           	sta FPINT+6
   198  7565 e220               	+A8
   199  7567 a920               	lda #X
   200  7569 8f47fc1b           	sta FP_ILOAD
   201  756d c220               	+A16
   202  756f a90200             	lda #T_FLT
   203  7572 8720               	sta [a0]
   204  7574 203874             	jsr nm_a0out
   205                          @r:
   206  7577 60                 	rts
   207                          
   208                          ; compare D0:D1 with D2:D3 (signed) -> D4 = 1 equal, 2 less, 4 greater
   209                          cmp64:
   210  7578 a50a               	lda d2+2
   211  757a 490080             	eor #$8000
   212  757d 8598               	sta nm_s
   213  757f a502               	lda d0+2
   214  7581 490080             	eor #$8000
   215  7584 c598               	cmp nm_s
   216  7586 d012               	bne @ne
   217  7588 a500               	lda d0
   218  758a c508               	cmp d2
   219  758c d00c               	bne @ne
   220  758e a506               	lda d1+2
   221  7590 c50e               	cmp d3+2
   222  7592 d006               	bne @ne
   223  7594 a504               	lda d1
   224  7596 c50c               	cmp d3
   225  7598 f00c               	beq nm_eq
   226                          @ne:
   227  759a 9005               	bcc nm_lt
   228                          nm_gt:
   229  759c a90400             	lda #4
   230  759f 8008               	bra nm_d4
   231                          nm_lt:
   232  75a1 a90200             	lda #2
   233  75a4 8003               	bra nm_d4
   234                          nm_eq:
   235  75a6 a90100             	lda #1
   236                          nm_d4:
   237  75a9 8510               	sta d4
   238  75ab 6412               	stz d4+2
   239  75ad 60                 	rts
   240                          
   241                          ; compare the strings VB and VA -> D4 = 1 equal, 2 less, 4 greater
   242                          strcmp:
   243  75ae a09400b7388520c8...	+LDD32 D_VB+4,a0
   244  75bb a09800b7388500c8...	+LDD32 D_VB+8,d0
   245  75c8 a08400b7388524c8...	+LDD32 D_VA+4,a1
   246  75d5 a08800b7388504c8...	+LDD32 D_VA+8,d1
   247  75e2 a502c506d004a500...	+CMP32 d1,d0			; the shorter length (strings are at most 65535 long)
   248  75ec a600               	ldx d0
   249  75ee 9002               	bcc @m
   250  75f0 a604               	ldx d1
   251                          @m:
   252  75f2 a00000             	ldy #0
   253  75f5 e00000             	cpx #0
   254  75f8 f010               	beq @len
   255                          @l:
   256  75fa e220               	+A8
   257  75fc b720               	lda [a0],y
   258  75fe d724               	cmp [a1],y
   259  7600 c220               	+A16
   260  7602 909d               	bcc nm_lt
   261  7604 d096               	bne nm_gt
   262  7606 c8                 	iny
   263  7607 ca                 	dex
   264  7608 d0f0               	bne @l
   265                          @len:
   266  760a a502c506d004a500...	+CMP32 d1,d0
   267  7614 908b               	bcc nm_lt
   268  7616 d084               	bne nm_gt
   269  7618 808c               	bra nm_eq
   270                          
   271                          ; D0 = D0 * D1, the low 32 bits. keeps D1-D7
   272                          mul32lo:
   273  761a 203a76             	jsr nm_mu
   274  761d a5688500a56a8502   	+MOV32 rt_r,d0
   275  7625 60                 	rts
   276                          
   277                          ; D0:D1 = D0 * D1 (unsigned 32 x 32 -> 64). keeps D2-D7
   278                          umul32:
   279  7626 203a76             	jsr nm_mu
   280  7629 a5688504a56a8506   	+MOV32 rt_r,d1
   281  7631 a56c8500a56e8502   	+MOV32 rt_r+4,d0
   282  7639 60                 	rts
   283                          
   284                          nm_mu:
   285  763a a5008560a5028562   	+MOV32 d0,rt_x
   286  7642 a5048564a5068566   	+MOV32 d1,rt_y
   287  764a 4cf600             	jmp rt_mulu32
   288                          
   289                          ; D0:D1 = D0:D1 * D2:D3 (the low 64 bits). keeps D2-D7
   290                          mul64:
   291  764d a5048560a5068562   	+MOV32 d1,rt_x			; alo*blo, 64 bits
   292  7655 a50c8564a50e8566   	+MOV32 d3,rt_y
   293  765d 20f600             	jsr rt_mulu32
   294  7660 a20600             	ldx #6
   295  7663 b568               -	lda rt_r,x
   296  7665 9588               	sta nm_w,x
   297  7667 ca                 	dex
   298  7668 ca                 	dex
   299  7669 10f8               	bpl -
   300  766b a5008560a5028562   	+MOV32 d0,rt_x			; + ahi*blo << 32
   301  7673 a50c8564a50e8566   	+MOV32 d3,rt_y
   302  767b 20a276             	jsr nm_mad
   303  767e a5048560a5068562   	+MOV32 d1,rt_x			; + alo*bhi << 32
   304  7686 a5088564a50a8566   	+MOV32 d2,rt_y
   305  768e 20a276             	jsr nm_mad
   306  7691 a5888504a58a8506   	+MOV32 nm_w,d1
   307  7699 a58c8500a58e8502   	+MOV32 nm_w+4,d0
   308  76a1 60                 	rts
   309                          
   310                          nm_mad:
   311  76a2 20f600             	jsr rt_mulu32
   312  76a5 18                 	clc
   313  76a6 a58c               	lda nm_w+4
   314  76a8 6568               	adc rt_r
   315  76aa 858c               	sta nm_w+4
   316  76ac a58e               	lda nm_w+6
   317  76ae 656a               	adc rt_r+2
   318  76b0 858e               	sta nm_w+6
   319  76b2 60                 	rts
   320                          
   321                          ; the 64 bit number at direct page X (high long), X+4 (low long) = -itself
   322                          nm_neg64:
   323  76b3 38                 	sec
   324  76b4 a90000             	lda #0
   325  76b7 f504               	sbc 4,x
   326  76b9 9504               	sta 4,x
   327  76bb a90000             	lda #0
   328  76be f506               	sbc 6,x
   329  76c0 9506               	sta 6,x
   330  76c2 a90000             	lda #0
   331  76c5 f500               	sbc 0,x
   332  76c7 9500               	sta 0,x
   333  76c9 a90000             	lda #0
   334  76cc f502               	sbc 2,x
   335  76ce 9502               	sta 2,x
   336  76d0 60                 	rts
   337                          
   338                          ; D0:D1 / D2:D3 (signed, rounding toward zero) -> D0:D1 quotient, D2:D3 remainder (with
   339                          ; the sign of the dividend). keeps D4-D7
   340                          divs64:
   341  76d1 a508               	lda d2
   342  76d3 050a               	ora d2+2
   343  76d5 050c               	ora d3
   344  76d7 050e               	ora d3+2
   345  76d9 d006               	bne @go
   346  76db a905004cc91c       	+ERROR E_DZ
   347                          @go:
   348  76e1 6498               	stz nm_s
   349  76e3 a502               	lda d0+2
   350  76e5 100b               	bpl @p1
   351  76e7 a20000             	ldx #d0
   352  76ea 20b376             	jsr nm_neg64
   353  76ed a90300             	lda #3
   354  76f0 8598               	sta nm_s
   355                          @p1:
   356  76f2 a50a               	lda d2+2
   357  76f4 100d               	bpl @p2
   358  76f6 a20800             	ldx #d2
   359  76f9 20b376             	jsr nm_neg64
   360  76fc a598               	lda nm_s
   361  76fe 490100             	eor #1
   362  7701 8598               	sta nm_s
   363                          @p2:
   364  7703 6488               	stz nm_w			; the remainder (little endian)
   365  7705 648a               	stz nm_w+2
   366  7707 648c               	stz nm_w+4
   367  7709 648e               	stz nm_w+6
   368  770b a24000             	ldx #64
   369                          @l:
   370  770e 0604               	asl d1
   371  7710 2606               	rol d1+2
   372  7712 2600               	rol d0
   373  7714 2602               	rol d0+2
   374  7716 2688               	rol nm_w
   375  7718 268a               	rol nm_w+2
   376  771a 268c               	rol nm_w+4
   377  771c 268e               	rol nm_w+6
   378  771e a58e               	lda nm_w+6
   379  7720 c50a               	cmp d2+2
   380  7722 d010               	bne @c
   381  7724 a58c               	lda nm_w+4
   382  7726 c508               	cmp d2
   383  7728 d00a               	bne @c
   384  772a a58a               	lda nm_w+2
   385  772c c50e               	cmp d3+2
   386  772e d004               	bne @c
   387  7730 a588               	lda nm_w
   388  7732 c50c               	cmp d3
   389                          @c:
   390  7734 901b               	bcc @nx
   391  7736 38                 	sec
   392  7737 a588               	lda nm_w
   393  7739 e50c               	sbc d3
   394  773b 8588               	sta nm_w
   395  773d a58a               	lda nm_w+2
   396  773f e50e               	sbc d3+2
   397  7741 858a               	sta nm_w+2
   398  7743 a58c               	lda nm_w+4
   399  7745 e508               	sbc d2
   400  7747 858c               	sta nm_w+4
   401  7749 a58e               	lda nm_w+6
   402  774b e50a               	sbc d2+2
   403  774d 858e               	sta nm_w+6
   404  774f e604               	inc d1				; a quotient bit (bit 0 is clear after the shift)
   405                          @nx:
   406  7751 ca                 	dex
   407  7752 d0ba               	bne @l
   408  7754 a588850ca58a850e   	+MOV32 nm_w,d3
   409  775c a58c8508a58e850a   	+MOV32 nm_w+4,d2
   410  7764 4698               	lsr nm_s
   411  7766 9006               	bcc @q
   412  7768 a20000             	ldx #d0
   413  776b 20b376             	jsr nm_neg64
   414                          @q:
   415  776e 4698               	lsr nm_s
   416  7770 9006               	bcc @r
   417  7772 a20800             	ldx #d2
   418  7775 20b376             	jsr nm_neg64
   419                          @r:
   420  7778 60                 	rts
   421                          
   422                          ; D0:D1 as signed decimal text -> A0 (zero terminated, in D_NUMBUF). keeps D0-D7/A1-A6
   423                          itoa:
   424  7779 a5008588a502858a   	+MOV32 d0,nm_w			; nm_w = |D0:D1| (high long first)
   425  7781 a504858ca506858e   	+MOV32 d1,nm_w+4
   426  7789 6498               	stz nm_s
   427  778b a502               	lda d0+2
   428  778d 1008               	bpl @p
   429  778f e698               	inc nm_s
   430  7791 a28800             	ldx #nm_w
   431  7794 20b376             	jsr nm_neg64
   432                          @p:
   433  7797 a02801             	ldy #D_NUMBUF+40
   434  779a a90000             	lda #0
   435                          @l:
   436  779d e220               	+A8
   437  779f 9738               	sta [a6],y
   438  77a1 c220               	+A16
   439  77a3 a90000             	lda #0				; nm_w = nm_w / 10, A = the remainder
   440  77a6 a24000             	ldx #64
   441                          @d:
   442  77a9 068c               	asl nm_w+4
   443  77ab 268e               	rol nm_w+6
   444  77ad 2688               	rol nm_w
   445  77af 268a               	rol nm_w+2
   446  77b1 2a                 	rol
   447  77b2 c90a00             	cmp #10
   448  77b5 9005               	bcc @n
   449  77b7 e90a00             	sbc #10
   450  77ba e68c               	inc nm_w+4
   451                          @n:
   452  77bc ca                 	dex
   453  77bd d0ea               	bne @d
   454  77bf 093000             	ora #'0'
   455  77c2 88                 	dey
   456  77c3 a688               	ldx nm_w
   457  77c5 d0d6               	bne @l
   458  77c7 a68a               	ldx nm_w+2
   459  77c9 d0d2               	bne @l
   460  77cb a68c               	ldx nm_w+4
   461  77cd d0ce               	bne @l
   462  77cf a68e               	ldx nm_w+6
   463  77d1 d0ca               	bne @l
   464  77d3 e220               	+A8
   465  77d5 9738               	sta [a6],y
   466  77d7 c220               	+A16
   467  77d9 a598               	lda nm_s
   468  77db f00a               	beq nm_a0y
   469  77dd 88                 	dey
   470  77de a92d00             	lda #'-'
   471  77e1 e220               	+A8
   472  77e3 9738               	sta [a6],y
   473  77e5 c220               	+A16
   474                          ; A0 = A6 + Y
   475                          nm_a0y:
   476  77e7 98                 	tya
   477  77e8 18                 	clc
   478  77e9 6538               	adc a6
   479  77eb 8520               	sta a0
   480  77ed a53a               	lda a6+2
   481  77ef 690000             	adc #0
   482  77f2 8522               	sta a0+2
   483  77f4 60                 	rts
   484                          
   485                          ; VA (a number) as text -> A0 (zero terminated), no spaces added
   486                          numtext:
   487  77f5 a08000b738         	+LDD D_VA
   488  77fa c90100             	cmp #T_INT
   489  77fd d01d               	bne @f
   490  77ff a08400b7388500c8...	+LDD32 D_VA+4,d0
   491  780c a08800b7388504c8...	+LDD32 D_VA+8,d1
   492  7819 4c7977             	jmp itoa
   493                          @f:
   494  781c 201974             	jsr nm_vain
   495  781f e220               	+A8
   496  7821 a932               	lda #X+18			; 18 significant digits
   497  7823 8f51fc1b           	sta FP_TOA
   498  7827 a20000             	ldx #0
   499  782a a00001             	ldy #D_NUMBUF
   500  782d bfc0fc1b           -	lda FPASCII,x
   501  7831 9738               	sta [a6],y
   502  7833 f00b               	beq @z
   503  7835 e8                 	inx
   504  7836 c8                 	iny
   505  7837 e02000             	cpx #32
   506  783a d0f1               	bne -
   507  783c a900               	lda #0
   508  783e 9738               	sta [a6],y
   509                          @z:
   510  7840 c220               	+A16
   511  7842 a00001             	ldy #D_NUMBUF
   512  7845 20e777             	jsr nm_a0y
   513  7848 a720               	lda [a0]			; -0 is 0
   514  784a c92d30             	cmp #'-'+'0'*256
   515  784d d010               	bne @r
   516  784f a00200             	ldy #2
   517  7852 b720               	lda [a0],y
   518  7854 29ff00             	and #$00ff
   519  7857 d006               	bne @r
   520  7859 e620d002e622       	+INC32 a0
   521                          @r:
   522  785f 60                 	rts
   523                          
   524                          ; is the character in A (low byte) a hex digit? -> carry clear and A = its value if so
   525                          nm_hexa:
   526  7860 29ff00             	and #$00ff
   527  7863 c96100             	cmp #'a'
   528  7866 9003               	bcc @u
   529  7868 e92000             	sbc #$20
   530                          @u:
   531  786b 38                 	sec
   532  786c e93000             	sbc #'0'
   533  786f 9014               	bcc @no
   534  7871 c90a00             	cmp #10
   535  7874 900d               	bcc @ok
   536  7876 e90700             	sbc #7
   537  7879 c90a00             	cmp #10
   538  787c 9007               	bcc @no
   539  787e c91000             	cmp #16
   540  7881 b001               	bcs @r
   541                          @ok:
   542  7883 18                 	clc
   543                          @r:
   544  7884 60                 	rts
   545                          @no:
   546  7885 38                 	sec
   547  7886 60                 	rts
   548                          
   549                          ; is the character in A a digit? carry clear if so. keeps A
   550                          nm_dig:
   551  7887 c93000             	cmp #'0'
   552  788a 9004               	bcc @no
   553  788c c93a00             	cmp #'9'+1
   554  788f 60                 	rts
   555                          @no:
   556  7890 38                 	sec
   557  7891 60                 	rts
   558                          
   559                          ; is D0.B a hex digit? -> D0 = its value, carry clear if so
   560                          hexval:
   561  7892 a500               	lda d0
   562  7894 206078             	jsr nm_hexa
   563  7897 b002               	bcs @r
   564  7899 8500               	sta d0
   565                          @r:
   566  789b 60                 	rts
   567                          
   568                          ; D0:D1 = D0:D1 << 1
   569                          nm_x2:
   570  789c 0604               	asl d1
   571  789e 2606               	rol d1+2
   572  78a0 2600               	rol d0
   573  78a2 2602               	rol d0+2
   574  78a4 60                 	rts
   575                          
   576                          ; hex digits at A0 -> D0:D1, D2 = how many. Overflow if more than 16
   577                          hexnum:
   578  78a5 64006402           	+CLR32 d0
   579  78a9 64046406           	+CLR32 d1
   580  78ad 6408640a           	+CLR32 d2
   581                          @l:
   582  78b1 a720               	lda [a0]
   583  78b3 206078             	jsr nm_hexa
   584  78b6 b024               	bcs @e
   585  78b8 850c               	sta d3
   586  78ba 640e               	stz d3+2
   587  78bc e620d002e622       	+INC32 a0
   588  78c2 e608               	inc d2
   589  78c4 a508               	lda d2
   590  78c6 c91100             	cmp #17
   591  78c9 b012               	bcs @ov
   592  78cb a20400             	ldx #4
   593  78ce 209c78             -	jsr nm_x2
   594  78d1 ca                 	dex
   595  78d2 d0fa               	bne -
   596  78d4 a504               	lda d1
   597  78d6 050c               	ora d3
   598  78d8 8504               	sta d1
   599  78da 80d5               	bra @l
   600                          @e:
   601  78dc 60                 	rts
   602                          @ov:
   603  78dd 4cbf74             	jmp nm_ov
   604                          
   605                          ; a number at A0 -> VA, A0 after it. N set (D0 = -1) if there isn't one. Forms: 123 (an
   606                          ; integer), 1.5 or 1E10 (a float), &HFF or 0FFh (hex, 64 bits)
   607                          parsenum:
   608  78e0 a720               	lda [a0]
   609  78e2 29ff00             	and #$00ff
   610  78e5 c92600             	cmp #'&'
   611  78e8 d02b               	bne @h
   612  78ea a00100             	ldy #1
   613  78ed b720               	lda [a0],y
   614  78ef 29ff00             	and #$00ff
   615  78f2 c94800             	cmp #'H'
   616  78f5 f005               	beq @amp
   617  78f7 c96800             	cmp #'h'
   618  78fa d016               	bne @fl
   619                          @amp:
   620  78fc 18a5206902008520...	+ADDI32 2,a0
   621  790b 20a578             	jsr hexnum
   622  790e a508               	lda d2
   623  7910 d02d               	bne @int
   624                          @fl:
   625  7912 828001             	brl @fail
   626                          @h:
   627  7915 a00000             	ldy #0				; hex with an h at the end? (it has to start with a digit)
   628                          @hl:
   629  7918 b720               	lda [a0],y
   630  791a 206078             	jsr nm_hexa
   631  791d b003               	bcs @he
   632  791f c8                 	iny
   633  7920 80f6               	bra @hl
   634                          @he:
   635  7922 c00000             	cpy #0
   636  7925 f023               	beq @dec
   637  7927 b720               	lda [a0],y
   638  7929 29ff00             	and #$00ff
   639  792c c94800             	cmp #'H'
   640  792f f005               	beq @hx
   641  7931 c96800             	cmp #'h'
   642  7934 d014               	bne @dec
   643                          @hx:
   644  7936 20a578             	jsr hexnum
   645  7939 e620d002e622       	+INC32 a0			; the h
   646                          @int:
   647  793f 20aa80             	jsr setint
   648  7942 a90000             	lda #0
   649  7945 8500               	sta d0
   650  7947 8502               	sta d0+2
   651  7949 60                 	rts
   652                          @dec:
   653  794a a00000             	ldy #0				; Y: length so far
   654  794d a20000             	ldx #0				; digits
   655  7950 649a               	stz nm_f			; float?
   656                          @d1:
   657  7952 b720               	lda [a0],y
   658  7954 29ff00             	and #$00ff
   659  7957 208778             	jsr nm_dig
   660  795a b004               	bcs @pt
   661  795c c8                 	iny
   662  795d e8                 	inx
   663  795e 80f2               	bra @d1
   664                          @pt:
   665  7960 c92e00             	cmp #'.'
   666  7963 d011               	bne @ex
   667  7965 e69a               	inc nm_f
   668  7967 c8                 	iny
   669                          @d2:
   670  7968 b720               	lda [a0],y
   671  796a 29ff00             	and #$00ff
   672  796d 208778             	jsr nm_dig
   673  7970 b004               	bcs @ex
   674  7972 c8                 	iny
   675  7973 e8                 	inx
   676  7974 80f2               	bra @d2
   677                          @ex:
   678  7976 869c               	stx nm_n
   679  7978 8a                 	txa
   680  7979 f03b               	beq @chk			; no digits: fails below
   681  797b b720               	lda [a0],y
   682  797d 29ff00             	and #$00ff
   683  7980 c94500             	cmp #'E'
   684  7983 f005               	beq @e1
   685  7985 c96500             	cmp #'e'
   686  7988 d02c               	bne @chk
   687                          @e1:
   688  798a bb                 	tyx				; in case it isn't an exponent
   689  798b c8                 	iny
   690  798c b720               	lda [a0],y
   691  798e 29ff00             	and #$00ff
   692  7991 c92b00             	cmp #'+'
   693  7994 f005               	beq @e2
   694  7996 c92d00             	cmp #'-'
   695  7999 d001               	bne @e3
   696                          @e2:
   697  799b c8                 	iny
   698                          @e3:
   699  799c b720               	lda [a0],y
   700  799e 29ff00             	and #$00ff
   701  79a1 208778             	jsr nm_dig
   702  79a4 9003               	bcc @e4
   703  79a6 9b                 	txy				; not an exponent after all
   704  79a7 800d               	bra @chk
   705                          @e4:
   706  79a9 e69a               	inc nm_f
   707                          @e5:
   708  79ab c8                 	iny
   709  79ac b720               	lda [a0],y
   710  79ae 29ff00             	and #$00ff
   711  79b1 208778             	jsr nm_dig
   712  79b4 90f5               	bcc @e5
   713                          @chk:
   714  79b6 849e               	sty nm_len			; nm_st = the start, A0 after the number
   715  79b8 a52085a0a52285a2   	+MOV32 a0,nm_st
   716  79c0 98                 	tya
   717  79c1 18                 	clc
   718  79c2 6520               	adc a0
   719  79c4 8520               	sta a0
   720  79c6 a522               	lda a0+2
   721  79c8 690000             	adc #0
   722  79cb 8522               	sta a0+2
   723  79cd a59c               	lda nm_n
   724  79cf d003               	bne @nz
   725  79d1 4c957a             	jmp @fail
   726                          @nz:
   727  79d4 a59a               	lda nm_f
   728  79d6 d075               	bne @flt
   729  79d8 a59c               	lda nm_n
   730  79da c91400             	cmp #20
   731  79dd b06e               	bcs @flt
   732                          	; an integer of up to 19 digits (too big for 64 bits signed: a float)
   733  79df 64006402           	+CLR32 d0
   734  79e3 64046406           	+CLR32 d1
   735  79e7 a00000             	ldy #0
   736                          @il:
   737  79ea c49e               	cpy nm_len
   738  79ec f058               	beq @ichk
   739  79ee 209c78             	jsr nm_x2			; *2
   740  79f1 a5008590a5028592   	+MOV32 d0,nm_t
   741  79f9 a5048594a5068596   	+MOV32 d1,nm_t+4
   742  7a01 209c78             	jsr nm_x2			; *8
   743  7a04 209c78             	jsr nm_x2
   744  7a07 b7a0               	lda [nm_st],y			; + the digit
   745  7a09 29ff00             	and #$00ff
   746  7a0c 38                 	sec
   747  7a0d e93000             	sbc #'0'
   748  7a10 18                 	clc
   749  7a11 6504               	adc d1
   750  7a13 8504               	sta d1
   751  7a15 a506               	lda d1+2
   752  7a17 690000             	adc #0
   753  7a1a 8506               	sta d1+2
   754  7a1c a500               	lda d0
   755  7a1e 690000             	adc #0
   756  7a21 8500               	sta d0
   757  7a23 a502               	lda d0+2
   758  7a25 690000             	adc #0
   759  7a28 8502               	sta d0+2
   760  7a2a 18                 	clc				; + *2
   761  7a2b a504               	lda d1
   762  7a2d 6594               	adc nm_t+4
   763  7a2f 8504               	sta d1
   764  7a31 a506               	lda d1+2
   765  7a33 6596               	adc nm_t+6
   766  7a35 8506               	sta d1+2
   767  7a37 a500               	lda d0
   768  7a39 6590               	adc nm_t
   769  7a3b 8500               	sta d0
   770  7a3d a502               	lda d0+2
   771  7a3f 6592               	adc nm_t+2
   772  7a41 8502               	sta d0+2
   773  7a43 c8                 	iny
   774  7a44 80a4               	bra @il
   775                          @ichk:
   776  7a46 a502               	lda d0+2
   777  7a48 3003               	bmi @flt
   778  7a4a 4c3f79             	jmp @int
   779                          @flt:
   780                          	; the driver reads it
   781  7a4d a59e               	lda nm_len
   782  7a4f c92000             	cmp #32
   783  7a52 b041               	bcs @fail
   784  7a54 a00000             	ldy #0
   785  7a57 e220               	+A8
   786  7a59 c49e               -	cpy nm_len
   787  7a5b f00a               	beq +
   788  7a5d b7a0               	lda [nm_st],y
   789  7a5f bb                 	tyx
   790  7a60 9fc0fc1b           	sta FPASCII,x
   791  7a64 c8                 	iny
   792  7a65 80f2               	bra -
   793  7a67 bb                 +	tyx
   794  7a68 a900               	lda #0
   795  7a6a 9fc0fc1b           	sta FPASCII,x
   796  7a6e a920               	lda #X
   797  7a70 8f50fc1b           	sta FP_FROMA
   798  7a74 afbffc1b           	lda FPCOND
   799  7a78 c220               	+A16
   800  7a7a 294000             	and #$40
   801  7a7d d016               	bne @fail
   802  7a7f 207f74             	jsr fcheck
   803  7a82 203374             	jsr nm_vaout
   804  7a85 a90200             	lda #T_FLT
   805  7a88 a080009738         	+STD D_VA
   806  7a8d a90000             	lda #0
   807  7a90 8500               	sta d0
   808  7a92 8502               	sta d0+2
   809  7a94 60                 	rts
   810                          @fail:
   811  7a95 a9ffff             	lda #$ffff
   812  7a98 8500               	sta d0
   813  7a9a 8502               	sta d0+2
   814  7a9c 60                 	rts
   815                          
   816                          ; text at A0, length D0, to a number in VA. D0 = 0 if it was all a number (spaces around
   817                          ; it are fine), 1 if a number had other text after it, -1 if there was no number (VA = 0)
   818                          strnum:
   819  7a9d a502               	lda d0+2
   820  7a9f d007               	bne @63
   821  7aa1 a500               	lda d0
   822  7aa3 c94000             	cmp #64
   823  7aa6 9003               	bcc @c
   824                          @63:
   825  7aa8 a93f00             	lda #63
   826                          @c:
   827  7aab aa                 	tax
   828  7aac 18a5386940018524...	+LEAD D_SCRATCH,a1
   829  7abb a00000             	ldy #0
   830  7abe e220               	+A8
   831  7ac0 e00000             	cpx #0
   832  7ac3 f008               	beq @z
   833  7ac5 b720               -	lda [a0],y
   834  7ac7 9724               	sta [a1],y
   835  7ac9 c8                 	iny
   836  7aca ca                 	dex
   837  7acb d0f8               	bne -
   838                          @z:
   839  7acd a900               	lda #0
   840  7acf 9724               	sta [a1],y
   841  7ad1 c220               	+A16
   842  7ad3 a5248520a5268522   	+MOV32 a1,a0
   843  7adb 20b610             	jsr peeka0
   844  7ade 641c641e           	+CLR32 d7			; negative
   845  7ae2 a500               	lda d0
   846  7ae4 29ff00             	and #$00ff
   847  7ae7 c92d00             	cmp #'-'
   848  7aea d004               	bne @pl
   849  7aec e61c               	inc d7
   850  7aee 8005               	bra @sg
   851                          @pl:
   852  7af0 c92b00             	cmp #'+'
   853  7af3 d006               	bne @n
   854                          @sg:
   855  7af5 e620d002e622       	+INC32 a0
   856                          @n:
   857  7afb a720               	lda [a0]
   858  7afd 29ff00             	and #$00ff
   859  7b00 c92e00             	cmp #'.'
   860  7b03 f00a               	beq @p
   861  7b05 c92600             	cmp #'&'
   862  7b08 f005               	beq @p
   863  7b0a 208778             	jsr nm_dig
   864  7b0d b02a               	bcs @none
   865                          @p:
   866  7b0f 20e078             	jsr parsenum			; (keeps D7)
   867  7b12 a502               	lda d0+2
   868  7b14 3023               	bmi @none
   869  7b16 a51c               	lda d7
   870  7b18 f00d               	beq @e
   871  7b1a d422d420           	+PUSH32 a0
   872  7b1e 209f3d             	jsr negva
   873  7b21 688520688522       	+POP32 a0
   874                          @e:
   875  7b27 20b610             	jsr peeka0
   876  7b2a a500               	lda d0
   877  7b2c 29ff00             	and #$00ff
   878  7b2f f003               	beq @s
   879  7b31 a90100             	lda #1
   880                          @s:
   881  7b34 6402               	stz d0+2
   882  7b36 8500               	sta d0
   883  7b38 60                 	rts
   884                          @none:
   885  7b39 64006402           	+CLR32 d0
   886  7b3d 64046406           	+CLR32 d1
   887  7b41 20aa80             	jsr setint
   888  7b44 a9ffff             	lda #$ffff
   889  7b47 8500               	sta d0
   890  7b49 8502               	sta d0+2
   891  7b4b 60                 	rts
   892                          
   893                          ; ---------------------------------------------------------------- strings
   894                          
   895                          ; D1 = (D0 + 1) and -2
   896                          nm_even:
   897  7b4c 18                 	clc
   898  7b4d a500               	lda d0
   899  7b4f 690100             	adc #1
   900  7b52 29feff             	and #$fffe
   901  7b55 8504               	sta d1
   902  7b57 a502               	lda d0+2
   903  7b59 690000             	adc #0
   904  7b5c 8506               	sta d1+2
   905  7b5e 60                 	rts
   906                          
   907                          ; room for D0 bytes of temporary string -> A0. keeps D0
   908                          talloc:
   909  7b5f 204c7b             	jsr nm_even
   910  7b62 a02000b7388520c8...	+LDD32 D_TMPPTR,a0
   911  7b6f 38a520e5048520a5...	+SUB32 d1,a0
   912  7b7c a01e00             	ldy #D_STRTOP+2
   913  7b7f a522               	lda a0+2
   914  7b81 d738               	cmp [a6],y
   915  7b83 d007               	bne @c
   916  7b85 a01c00             	ldy #D_STRTOP
   917  7b88 a520               	lda a0
   918  7b8a d738               	cmp [a6],y
   919                          @c:
   920  7b8c b003               	bcs @ok
   921  7b8e 4cd174             	jmp nm_om
   922                          @ok:
   923  7b91 a02000a5209738c8...	+STD32 a0,D_TMPPTR
   924  7b9e 60                 	rts
   925                          
   926                          ; copy D0 bytes from A0 to A1 (A0 and A1 end after them, D0 = 0)
   927                          copyb:
   928  7b9f a500               	lda d0
   929  7ba1 0502               	ora d0+2
   930  7ba3 f03f               	beq @r
   931  7ba5 a00000             	ldy #0
   932  7ba8 a600               	ldx d0				; X: the count mod 65536, D0+2: the 64K rounds left
   933  7baa d002               	bne @l
   934  7bac c602               	dec d0+2
   935                          @l:
   936  7bae e220               	+A8
   937  7bb0 b720               	lda [a0],y
   938  7bb2 9724               	sta [a1],y
   939  7bb4 c220               	+A16
   940  7bb6 c8                 	iny
   941  7bb7 d004               	bne @n
   942  7bb9 e622               	inc a0+2
   943  7bbb e626               	inc a1+2
   944                          @n:
   945  7bbd ca                 	dex
   946  7bbe d0ee               	bne @l
   947  7bc0 a502               	lda d0+2
   948  7bc2 f004               	beq @d
   949  7bc4 c602               	dec d0+2
   950  7bc6 80e6               	bra @l
   951                          @d:
   952  7bc8 6400               	stz d0
   953  7bca 98                 	tya
   954  7bcb 18                 	clc
   955  7bcc 6520               	adc a0
   956  7bce 8520               	sta a0
   957  7bd0 a522               	lda a0+2
   958  7bd2 690000             	adc #0
   959  7bd5 8522               	sta a0+2
   960  7bd7 98                 	tya
   961  7bd8 18                 	clc
   962  7bd9 6524               	adc a1
   963  7bdb 8524               	sta a1
   964  7bdd a526               	lda a1+2
   965  7bdf 690000             	adc #0
   966  7be2 8526               	sta a1+2
   967                          @r:
   968  7be4 60                 	rts
   969                          
   970                          ; VA = a new temporary string of D0 bytes -> A0 = where to put them. keeps D0
   971                          mkstr:
   972  7be5 a502               	lda d0+2
   973  7be7 d026               	bne nm_lsj
   974  7be9 205f7b             	jsr talloc
   975                          nm_setstr:
   976  7bec a90300             	lda #T_STR
   977  7bef a080009738         	+STD D_VA
   978  7bf4 a08400a5209738c8...	+STD32 a0,D_VA+4
   979  7c01 a08800a5009738c8...	+STD32 d0,D_VA+8
   980  7c0e 60                 	rts
   981                          nm_lsj:
   982  7c0f 4cd774             	jmp nm_ls
   983                          
   984                          ; VA = VB + VA (strings)
   985                          concat:
   986  7c12 a09800b7388500c8...	+LDD32 D_VB+8,d0
   987  7c1f a08800             	ldy #D_VA+8
   988  7c22 18                 	clc
   989  7c23 a500               	lda d0
   990  7c25 7738               	adc [a6],y
   991  7c27 8500               	sta d0
   992  7c29 c8                 	iny
   993  7c2a c8                 	iny
   994  7c2b a502               	lda d0+2
   995  7c2d 7738               	adc [a6],y
   996  7c2f 8502               	sta d0+2
   997  7c31 d0dc               	bne nm_lsj
   998  7c33 205f7b             	jsr talloc
   999  7c36 a5208524a5228526   	+MOV32 a0,a1
  1000  7c3e d422d420           	+PUSH32 a0
  1001  7c42 d402d400           	+PUSH32 d0
  1002  7c46 a09400b7388520c8...	+LDD32 D_VB+4,a0
  1003  7c53 a09800b7388500c8...	+LDD32 D_VB+8,d0
  1004  7c60 209f7b             	jsr copyb
  1005  7c63 a08400b7388520c8...	+LDD32 D_VA+4,a0
  1006  7c70 a08800b7388500c8...	+LDD32 D_VA+8,d0
  1007  7c7d 209f7b             	jsr copyb
  1008  7c80 688500688502       	+POP32 d0
  1009  7c86 688520688522       	+POP32 a0
  1010  7c8c 825dff             	brl nm_setstr
  1011                          
  1012                          ; nm_sz = the size of a heap block holding as many characters as the long at direct
  1013                          ; page X (BLKSIZE: ((n + 1) and -2) + 8)
  1014                          nm_bsz:
  1015  7c8f 18                 	clc
  1016  7c90 b500               	lda 0,x
  1017  7c92 690900             	adc #9
  1018  7c95 29feff             	and #$fffe
  1019  7c98 85ac               	sta nm_sz
  1020  7c9a b502               	lda 2,x
  1021  7c9c 690000             	adc #0
  1022  7c9f 85ae               	sta nm_sz+2
  1023  7ca1 60                 	rts
  1024                          
  1025                          ; D1 = BLKSIZE(D0)
  1026                          nm_blksz:
  1027  7ca2 a20000             	ldx #d0
  1028  7ca5 208f7c             	jsr nm_bsz
  1029  7ca8 a5ac8504a5ae8506   	+MOV32 nm_sz,d1
  1030  7cb0 60                 	rts
  1031                          
  1032                          ; A0 = STRTOP, A2 = A0 + D1: carry set if A2 <= TMPPTR (it fits)
  1033                          nm_fit:
  1034  7cb1 a01c00b7388520c8...	+LDD32 D_STRTOP,a0
  1035  7cbe 18                 	clc
  1036  7cbf a520               	lda a0
  1037  7cc1 6504               	adc d1
  1038  7cc3 8528               	sta a2
  1039  7cc5 a522               	lda a0+2
  1040  7cc7 6506               	adc d1+2
  1041  7cc9 852a               	sta a2+2
  1042  7ccb a02200             	ldy #D_TMPPTR+2
  1043  7cce b738               	lda [a6],y
  1044  7cd0 c52a               	cmp a2+2
  1045  7cd2 d007               	bne @r
  1046  7cd4 a02000             	ldy #D_TMPPTR
  1047  7cd7 b738               	lda [a6],y
  1048  7cd9 c528               	cmp a2
  1049                          @r:
  1050  7cdb 60                 	rts
  1051                          
  1052                          ; store the string VA in the descriptor at A1 (a string variable)
  1053                          strassign:
  1054  7cdc a08800b7388500c8...	+LDD32 D_VA+8,d0
  1055  7ce9 a500               	lda d0
  1056  7ceb 0502               	ora d0+2
  1057  7ced d018               	bne @ne
  1058  7cef 20e47d             	jsr freestr			; empty
  1059  7cf2 a90000             	lda #0
  1060  7cf5 8724               	sta [a1]
  1061  7cf7 a00200             	ldy #2
  1062  7cfa 9724               	sta [a1],y
  1063  7cfc a00400             	ldy #4
  1064  7cff 9724               	sta [a1],y
  1065  7d01 a00600             	ldy #6
  1066  7d04 9724               	sta [a1],y
  1067  7d06 60                 	rts
  1068                          @ne:
  1069  7d07 20a27c             	jsr nm_blksz
  1070  7d0a 20b17c             	jsr nm_fit
  1071  7d0d b045               	bcs @ok
  1072  7d0f d402d400           	+PUSH32 d0
  1073  7d13 d406d404           	+PUSH32 d1
  1074  7d17 d426d424           	+PUSH32 a1
  1075  7d1b 18a5386984008540...	+LEAD D_VA+4,t0			; the source can move too
  1076  7d2a a04400a5409738c8...	+STD32 t0,D_GCROOT
  1077  7d37 207e7e             	jsr gc
  1078  7d3a 688524688526       	+POP32 a1
  1079  7d40 688504688506       	+POP32 d1
  1080  7d46 688500688502       	+POP32 d0
  1081  7d4c 20b17c             	jsr nm_fit
  1082  7d4f b003               	bcs @ok
  1083  7d51 4cd174             	jmp nm_om
  1084                          @ok:
  1085  7d54 a01c00a5289738c8...	+STD32 a2,D_STRTOP
  1086  7d61 a524               	lda a1				; owner
  1087  7d63 8720               	sta [a0]
  1088  7d65 a00200             	ldy #2
  1089  7d68 a526               	lda a1+2
  1090  7d6a 9720               	sta [a0],y
  1091  7d6c a00400             	ldy #4				; length
  1092  7d6f a500               	lda d0
  1093  7d71 9720               	sta [a0],y
  1094  7d73 a00600             	ldy #6
  1095  7d76 a502               	lda d0+2
  1096  7d78 9720               	sta [a0],y
  1097  7d7a 18a5206908008520...	+ADDI32 8,a0
  1098  7d89 a520852ca522852e   	+MOV32 a0,a3			; the characters
  1099  7d91 d402d400           	+PUSH32 d0
  1100  7d95 d426d424           	+PUSH32 a1
  1101  7d99 d42ed42c           	+PUSH32 a3
  1102  7d9d a5208524a5228526   	+MOV32 a0,a1
  1103  7da5 a08400b7388520c8...	+LDD32 D_VA+4,a0
  1104  7db2 209f7b             	jsr copyb
  1105  7db5 68852c68852e       	+POP32 a3
  1106  7dbb 688524688526       	+POP32 a1
  1107  7dc1 688500688502       	+POP32 d0
  1108  7dc7 20e47d             	jsr freestr
  1109  7dca a52c               	lda a3
  1110  7dcc 8724               	sta [a1]
  1111  7dce a00200             	ldy #2
  1112  7dd1 a52e               	lda a3+2
  1113  7dd3 9724               	sta [a1],y
  1114  7dd5 a00400             	ldy #4
  1115  7dd8 a500               	lda d0
  1116  7dda 9724               	sta [a1],y
  1117  7ddc a00600             	ldy #6
  1118  7ddf a502               	lda d0+2
  1119  7de1 9724               	sta [a1],y
  1120                          nm_rts:
  1121  7de3 60                 	rts
  1122                          
  1123                          ; the descriptor at A1 lets go of its heap block. keeps D0/A1/A3
  1124                          freestr:
  1125  7de4 a724               	lda [a1]
  1126  7de6 8508               	sta d2
  1127  7de8 a00200             	ldy #2
  1128  7deb b724               	lda [a1],y
  1129  7ded 850a               	sta d2+2
  1130  7def 0508               	ora d2
  1131  7df1 f0f0               	beq nm_rts
  1132  7df3 a508               	lda d2				; only a heap block can be let go of (a parameter can
  1133  7df5 4a                 	lsr				; point at program text or a temporary string)
  1134  7df6 b0eb               	bcs nm_rts
  1135  7df8 a01800b7388540c8...	+LDD32 D_STRBOT,t0
  1136  7e05 a50ac542d004a508...	+CMP32 t0,d2
  1137  7e0f 906c               	bcc @r
  1138  7e11 a01c00b7388540c8...	+LDD32 D_STRTOP,t0
  1139  7e1e a50ac542d004a508...	+CMP32 t0,d2
  1140  7e28 b053               	bcs @r
  1141  7e2a 38                 	sec
  1142  7e2b a508               	lda d2
  1143  7e2d e90800             	sbc #8
  1144  7e30 8528               	sta a2
  1145  7e32 a50a               	lda d2+2
  1146  7e34 e90000             	sbc #0
  1147  7e37 852a               	sta a2+2
  1148  7e39 a728               	lda [a2]			; the block's owner must be A1
  1149  7e3b c524               	cmp a1
  1150  7e3d d03e               	bne @r
  1151  7e3f a00200             	ldy #2
  1152  7e42 b728               	lda [a2],y
  1153  7e44 c526               	cmp a1+2
  1154  7e46 d035               	bne @r
  1155  7e48 a90000             	lda #0
  1156  7e4b 8728               	sta [a2]
  1157  7e4d 9728               	sta [a2],y
  1158  7e4f a00400             	ldy #4				; its length
  1159  7e52 b728               	lda [a2],y
  1160  7e54 8540               	sta t0
  1161  7e56 a00600             	ldy #6
  1162  7e59 b728               	lda [a2],y
  1163  7e5b 8542               	sta t0+2
  1164  7e5d a24000             	ldx #t0
  1165  7e60 208f7c             	jsr nm_bsz
  1166  7e63 a5ac8504a5ae8506   	+MOV32 nm_sz,d1
  1167  7e6b a02400             	ldy #D_GARBAGE
  1168  7e6e 18                 	clc
  1169  7e6f b738               	lda [a6],y
  1170  7e71 6504               	adc d1
  1171  7e73 9738               	sta [a6],y
  1172  7e75 c8                 	iny
  1173  7e76 c8                 	iny
  1174  7e77 b738               	lda [a6],y
  1175  7e79 6506               	adc d1+2
  1176  7e7b 9738               	sta [a6],y
  1177                          @r:
  1178  7e7d 60                 	rts
  1179                          
  1180                          ; garbage collection: slide the live strings in the heap down over the dead ones. A live
  1181                          ; block's owner still points at it. D_GCROOT, if set, is one more string pointer to update.
  1182                          ; keeps all the pseudo registers
  1183                          gc:
  1184  7e7e a05c07b7388580c8...	+LDD32 D_GCFLOOR,nm_p		; in an FN/PROC call: only what the call made
  1185  7e8b a5800582           	+TST32 nm_p
  1186  7e8f d00d               	bne @fl
  1187  7e91 a01800b7388580c8...	+LDD32 D_STRBOT,nm_p
  1188                          @fl:
  1189  7e9e a5808584a5828586   	+MOV32 nm_p,nm_q		; nm_p: from, nm_q: to
  1190  7ea6 a01c00b73885a4c8...	+LDD32 D_STRTOP,nm_top
  1191  7eb3 a04400b73885b4c8...	+LDD32 D_GCROOT,nm_root
  1192                          @l:
  1193  7ec0 a582c5a6d004a580...	+CMP32 nm_top,nm_p
  1194  7eca 9042               	bcc @go
  1195  7ecc a01c00a5849738c8...	+STD32 nm_q,D_STRTOP
  1196  7ed9 a02400a900009738...	+CLRD32 D_GARBAGE
  1197  7ee5 a04400a900009738...	+CLRD32 D_GCROOT
  1198  7ef1 60                 	rts
  1199                          @same:
  1200  7ef2 18a58465ac8584a5...	+ADD32 nm_sz,nm_q
  1201                          @dead:
  1202  7eff 18a58065ac8580a5...	+ADD32 nm_sz,nm_p
  1203  7f0c 80b2               	bra @l
  1204                          @go:
  1205  7f0e a00400             	ldy #4				; the length
  1206  7f11 b780               	lda [nm_p],y
  1207  7f13 85a8               	sta nm_bl
  1208  7f15 c8                 	iny
  1209  7f16 c8                 	iny
  1210  7f17 b780               	lda [nm_p],y
  1211  7f19 85aa               	sta nm_bl+2
  1212  7f1b a2a800             	ldx #nm_bl
  1213  7f1e 208f7c             	jsr nm_bsz
  1214  7f21 a780               	lda [nm_p]			; owner
  1215  7f23 85b0               	sta nm_own
  1216  7f25 a00200             	ldy #2
  1217  7f28 b780               	lda [nm_p],y
  1218  7f2a 85b2               	sta nm_own+2
  1219  7f2c 05b0               	ora nm_own
  1220  7f2e f0cf               	beq @dead
  1221  7f30 18                 	clc				; nm_e = from + 8
  1222  7f31 a580               	lda nm_p
  1223  7f33 690800             	adc #8
  1224  7f36 85bc               	sta nm_e
  1225  7f38 a582               	lda nm_p+2
  1226  7f3a 690000             	adc #0
  1227  7f3d 85be               	sta nm_e+2
  1228  7f3f a7b0               	lda [nm_own]
  1229  7f41 c5bc               	cmp nm_e
  1230  7f43 d0ba               	bne @dead
  1231  7f45 b7b0               	lda [nm_own],y
  1232  7f47 c5be               	cmp nm_e+2
  1233  7f49 d0b4               	bne @dead
  1234  7f4b 18                 	clc				; the owner points at the new place
  1235  7f4c a584               	lda nm_q
  1236  7f4e 690800             	adc #8
  1237  7f51 87b0               	sta [nm_own]
  1238  7f53 a586               	lda nm_q+2
  1239  7f55 690000             	adc #0
  1240  7f58 97b0               	sta [nm_own],y
  1241  7f5a a5b4               	lda nm_root
  1242  7f5c 05b6               	ora nm_root+2
  1243  7f5e f04c               	beq @mv
  1244  7f60 a7b4               	lda [nm_root]			; root pointer
  1245  7f62 85b8               	sta nm_r
  1246  7f64 b7b4               	lda [nm_root],y
  1247  7f66 85ba               	sta nm_r+2
  1248  7f68 a5bac5bed004a5b8...	+CMP32 nm_e,nm_r
  1249  7f72 9038               	bcc @mv
  1250  7f74 18a5bc65a885bca5...	+ADD32 nm_bl,nm_e
  1251  7f81 a5bac5bed004a5b8...	+CMP32 nm_e,nm_r
  1252  7f8b f002               	beq @rt
  1253  7f8d b01d               	bcs @mv
  1254                          @rt:
  1255  7f8f 18                 	clc
  1256  7f90 a5b8               	lda nm_r
  1257  7f92 6584               	adc nm_q
  1258  7f94 85b8               	sta nm_r
  1259  7f96 a5ba               	lda nm_r+2
  1260  7f98 6586               	adc nm_q+2
  1261  7f9a 85ba               	sta nm_r+2
  1262  7f9c 38                 	sec
  1263  7f9d a5b8               	lda nm_r
  1264  7f9f e580               	sbc nm_p
  1265  7fa1 87b4               	sta [nm_root]
  1266  7fa3 a00200             	ldy #2
  1267  7fa6 a5ba               	lda nm_r+2
  1268  7fa8 e582               	sbc nm_p+2
  1269  7faa 97b4               	sta [nm_root],y
  1270                          @mv:
  1271  7fac a586c582d004a584...	+CMP32 nm_p,nm_q
  1272  7fb6 d003               	bne @cp
  1273  7fb8 4cf27e             	jmp @same
  1274                          @cp:
  1275  7fbb a5ae               	lda nm_sz+2			; X = words to move
  1276  7fbd 4a                 	lsr
  1277  7fbe a5ac               	lda nm_sz
  1278  7fc0 6a                 	ror
  1279  7fc1 aa                 	tax
  1280  7fc2 a00000             	ldy #0
  1281                          @c:
  1282  7fc5 b780               	lda [nm_p],y
  1283  7fc7 9784               	sta [nm_q],y
  1284  7fc9 c8                 	iny
  1285  7fca c8                 	iny
  1286  7fcb d004               	bne @cn
  1287  7fcd e682               	inc nm_p+2
  1288  7fcf e686               	inc nm_q+2
  1289                          @cn:
  1290  7fd1 ca                 	dex
  1291  7fd2 d0f1               	bne @c
  1292  7fd4 98                 	tya
  1293  7fd5 18                 	clc
  1294  7fd6 6580               	adc nm_p
  1295  7fd8 8580               	sta nm_p
  1296  7fda a582               	lda nm_p+2
  1297  7fdc 690000             	adc #0
  1298  7fdf 8582               	sta nm_p+2
  1299  7fe1 98                 	tya
  1300  7fe2 18                 	clc
  1301  7fe3 6584               	adc nm_q
  1302  7fe5 8584               	sta nm_q
  1303  7fe7 a586               	lda nm_q+2
  1304  7fe9 690000             	adc #0
  1305  7fec 8586               	sta nm_q+2
  1306  7fee 82cffe             	brl @l
  1307                          
  1308                          ; ---------------------------------------------------------------- evaluation helpers
  1309                          
  1310                          evalnum:
  1311  7ff1 20dd3b             	jsr eval
  1312  7ff4 a08000b738         	+LDD D_VA
  1313  7ff9 c90300             	cmp #T_STR
  1314  7ffc f001               	beq @tm
  1315  7ffe 60                 	rts
  1316                          @tm:
  1317  7fff 4ccb74             	jmp nm_tm
  1318                          
  1319                          evalstr:
  1320  8002 20dd3b             	jsr eval
  1321  8005 a08000b738         	+LDD D_VA
  1322  800a c90300             	cmp #T_STR
  1323  800d d001               	bne @tm
  1324  800f 60                 	rts
  1325                          @tm:
  1326  8010 4ccb74             	jmp nm_tm
  1327                          
  1328                          ; -> D0:D1
  1329                          evalint:
  1330  8013 20f17f             	jsr evalnum
  1331  8016 18a5386980008520...	+LEAD D_VA,a0
  1332  8025 4cdd74             	jmp toint
  1333                          
  1334                          ; a 24 bit address -> D1
  1335                          evaladdr:
  1336  8028 201380             	jsr evalint
  1337  802b a506               	lda d1+2
  1338  802d c90001             	cmp #$0100
  1339  8030 800c               	bra nm_chk
  1340                          
  1341                          ; 0-255 -> D1
  1342                          evalbyte:
  1343  8032 201380             	jsr evalint
  1344  8035 a506               	lda d1+2
  1345  8037 d00e               	bne nm_fcj
  1346  8039 a504               	lda d1
  1347  803b c90001             	cmp #256
  1348                          nm_chk:					; carry clear and D0 = 0, or Illegal function call
  1349  803e b007               	bcs nm_fcj
  1350  8040 a500               	lda d0
  1351  8042 0502               	ora d0+2
  1352  8044 d001               	bne nm_fcj
  1353  8046 60                 	rts
  1354                          nm_fcj:
  1355  8047 4cc574             	jmp nm_fc
  1356                          
  1357                          ; a condition -> D0 = 0 if false (Z set if so)
  1358                          evaltruth:
  1359  804a 20f17f             	jsr evalnum
  1360  804d a08000b738         	+LDD D_VA
  1361  8052 c90100             	cmp #T_INT
  1362  8055 d021               	bne @f
  1363  8057 a08400b7388500c8...	+LDD32 D_VA+4,d0
  1364  8064 a08800             	ldy #D_VA+8
  1365  8067 b738               	lda [a6],y
  1366  8069 0500               	ora d0
  1367  806b 8500               	sta d0
  1368  806d c8                 	iny
  1369  806e c8                 	iny
  1370  806f b738               	lda [a6],y
  1371  8071 0502               	ora d0+2
  1372  8073 8502               	sta d0+2
  1373  8075 0500               	ora d0
  1374  8077 60                 	rts
  1375                          @f:
  1376  8078 201974             	jsr nm_vain
  1377  807b 206d74             	jsr nm_class
  1378  807e 290100             	and #1
  1379  8081 490100             	eor #1
  1380  8084 6402               	stz d0+2
  1381  8086 8500               	sta d0
  1382  8088 60                 	rts
  1383                          
  1384                          ; ( number ) -> VA
  1385                          pnum:
  1386  8089 a92800850020c70f   	+EXPECT '('
  1387  8091 20f17f             	jsr evalnum
  1388  8094 800b               	bra nm_close
  1389                          
  1390                          ; ( string ) -> VA
  1391                          pstrarg:
  1392  8096 a92800850020c70f   	+EXPECT '('
  1393  809e 200280             	jsr evalstr
  1394                          nm_close:
  1395  80a1 a92900850020c70f   	+EXPECT ')'
  1396  80a9 60                 	rts
  1397                          
  1398                          ; VA = the integer D0:D1
  1399                          setint:
  1400  80aa a90100             	lda #T_INT
  1401  80ad a080009738         	+STD D_VA
  1402  80b2 a08400             	ldy #D_VA+4
  1403  80b5 a20000             	ldx #0
  1404  80b8 b500               -	lda d0,x
  1405  80ba 9738               	sta [a6],y
  1406  80bc c8                 	iny
  1407  80bd c8                 	iny
  1408  80be e8                 	inx
  1409  80bf e8                 	inx
  1410  80c0 e00800             	cpx #8
  1411  80c3 d0f3               	bne -
  1412  80c5 60                 	rts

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
    16  80c6 208980             	jsr pnum
    17  80c9 203381             	jsr fu_vaflt
    18  80cc a08400             	ldy #D_VA+4
    19                          ; the float at D_Y(A6) -> FACC (fu_yarg: -> FARG). changes A, X, Y, t0
    20                          fu_yacc:
    21  80cf a20000             	ldx #0
    22                          fu_yfp:
    23  80d2 a90500             	lda #5
    24  80d5 8540               	sta t0
    25  80d7 b738               -	lda [a6],y
    26  80d9 9fe0fc1b           	sta FPACC,x
    27  80dd c8                 	iny
    28  80de c8                 	iny
    29  80df e8                 	inx
    30  80e0 e8                 	inx
    31  80e1 c640               	dec t0
    32  80e3 d0f2               	bne -
    33  80e5 60                 	rts
    34                          fu_yarg:
    35  80e6 a21000             	ldx #FPARG-FPACC
    36  80e9 80e7               	bra fu_yfp
    37                          
    38                          ; FACC -> the float at D_Y(A6). changes A, X, Y
    39                          fu_accy:
    40  80eb a20000             	ldx #0
    41  80ee bfe0fc1b           -	lda FPACC,x
    42  80f2 9738               	sta [a6],y
    43  80f4 c8                 	iny
    44  80f5 c8                 	iny
    45  80f6 e8                 	inx
    46  80f7 e8                 	inx
    47  80f8 e00a00             	cpx #10
    48  80fb d0f1               	bne -
    49  80fd 60                 	rts
    50                          
    51                          ; FP command: write A (8 bits) to the switch at IO+X -> A = FPCOND (16 bits, Z if 0)
    52                          fu_class:
    53  80fe a92000             	lda #X
    54  8101 a25300             	ldx #FP_CLASS-IO
    55                          fu_fp:
    56  8104 e220               	+A8
    57  8106 9f00fc1b           	sta IO,x
    58  810a c220               	+A16
    59  810c afbffc1b           	lda FPCOND
    60  8110 29ff00             	and #$00ff
    61  8113 60                 	rts
    62                          
    63                          fu_positive:
    64  8114 20fe80             	jsr fu_class
    65  8117 290300             	and #3
    66  811a d011               	bne fcerr
    67  811c 60                 	rts
    68                          
    69                          ; A = the byte limit check: D0:D1 must be 0-255 (fu_u8) or 0-65535 (fu_u16)
    70                          fu_u8:
    71  811d a504               	lda d1
    72  811f c90001             	cmp #256
    73  8122 b009               	bcs fcerr
    74                          fu_u16:
    75  8124 a500               	lda d0
    76  8126 0502               	ora d0+2
    77  8128 0506               	ora d1+2
    78  812a d001               	bne fcerr
    79  812c 60                 	rts
    80                          
    81                          fcerr:
    82  812d a906004cc91c       	+ERROR E_FC
    83                          
    84                          ; VA to a float / an integer (-> D0:D1), in place
    85                          fu_vaflt:
    86  8133 18a5386980008520...	+LEAD D_VA,a0
    87  8142 4c3575             	jmp toflt
    88                          fu_vaint:
    89  8145 18a5386980008520...	+LEAD D_VA,a0
    90  8154 4cdd74             	jmp toint
    91                          
    92                          ; VA (a string) -> A0 = its text, D0 = its length
    93                          fu_vastr:
    94  8157 a08400b7388520c8...	+LDD32 D_VA+4,a0
    95  8164 a08800b7388500c8...	+LDD32 D_VA+8,d0
    96  8171 60                 	rts
    97                          
    98                          ; Z set if the next character at A5 (after spaces) is A. fu_take also takes it
    99                          fu_isnext:
   100  8172 48                 	pha
   101  8173 20b60f             	jsr peek
   102  8176 68                 	pla
   103  8177 4500               	eor d0
   104  8179 29ff00             	and #$00ff
   105  817c 60                 	rts
   106                          fu_take:
   107  817d 207281             	jsr fu_isnext
   108  8180 d009               	bne +
   109  8182 e634d002e636       	+INC32 a5
   110  8188 a90000             	lda #0
   111  818b 60                 +	rts
   112                          
   113                          ; VA = an integer: fu_setsx: A (signed 16 bits); fu_set32s: D1 (signed 32 bits);
   114                          ; fu_setb: A.b; fu_setw: A.w; fu_setd1: D1 (unsigned); fu_zero: 0
   115                          fu_setsx:
   116  818c 8504               	sta d1
   117  818e 0a                 	asl
   118  818f a90000             	lda #0
   119  8192 9001               	bcc +
   120  8194 3a                 	dec
   121  8195 8506               +	sta d1+2
   122  8197 801a               	bra fu_setd0a
   123                          fu_set32s:
   124  8199 a506               	lda d1+2
   125  819b 0a                 	asl
   126  819c a90000             	lda #0
   127  819f 9012               	bcc fu_setd0a
   128  81a1 3a                 	dec
   129  81a2 800f               	bra fu_setd0a
   130                          fu_zero:
   131  81a4 a90000             	lda #0
   132  81a7 8003               	bra fu_setw
   133                          fu_setb:
   134  81a9 29ff00             	and #$00ff
   135                          fu_setw:
   136  81ac 8504               	sta d1
   137  81ae 6406               	stz d1+2
   138                          fu_setd1:
   139  81b0 a90000             	lda #0
   140                          fu_setd0a:
   141  81b3 8500               	sta d0
   142  81b5 8502               	sta d0+2
   143  81b7 4caa80             	jmp setint
   144                          
   145                          fn_sgn:
   146  81ba 208980             	jsr pnum
   147  81bd a08000b738         	+LDD D_VA
   148  81c2 c90100             	cmp #T_INT
   149  81c5 d01a               	bne @f
   150  81c7 a08600             	ldy #D_VA+6
   151  81ca b738               	lda [a6],y			; the top word
   152  81cc 302c               	bmi @neg
   153  81ce a08400             	ldy #D_VA+4
   154  81d1 1738               	ora [a6],y
   155  81d3 a08800             	ldy #D_VA+8
   156  81d6 1738               	ora [a6],y
   157  81d8 a08a00             	ldy #D_VA+10
   158  81db 1738               	ora [a6],y
   159  81dd f0ad               	beq fu_setsx
   160  81df 800f               	bra @one
   161                          @f:
   162  81e1 a08400             	ldy #D_VA+4
   163  81e4 20cf80             	jsr fu_yacc
   164  81e7 20fe80             	jsr fu_class
   165  81ea 4a                 	lsr
   166  81eb b008               	bcs @zero
   167  81ed 4a                 	lsr
   168  81ee b00a               	bcs @neg
   169                          @one:
   170  81f0 a90100             	lda #1
   171  81f3 8097               	bra fu_setsx
   172                          @zero:
   173  81f5 a90000             	lda #0
   174  81f8 8092               	bra fu_setsx
   175                          @neg:
   176  81fa a9ffff             	lda #$ffff
   177  81fd 808d               	bra fu_setsx
   178                          
   179                          ; INT(number or string): the largest integer not above it. A string that isn't a number is 0
   180                          ; (fn_round: A = the FP_FUNC command instead of D6)
   181                          fn_int:
   182  81ff a92400             	lda #X+4			; floor
   183                          fn_round:
   184  8202 48                 	pha
   185  8203 20f485             	jsr pnum0
   186  8206 a08000b738         	+LDD D_VA
   187  820b c90300             	cmp #T_STR
   188  820e d00f               	bne @n
   189  8210 205781             	jsr fu_vastr
   190  8213 209d7a             	jsr strnum
   191  8216 a5000502           	+TST32 d0
   192  821a f003               	beq @n
   193  821c 68                 	pla
   194  821d 8085               	bra fu_zero
   195                          @n:
   196  821f a08000b738         	+LDD D_VA
   197  8224 c90100             	cmp #T_INT
   198  8227 f021               	beq @r
   199  8229 a08400             	ldy #D_VA+4
   200  822c 20cf80             	jsr fu_yacc
   201  822f 68                 	pla
   202  8230 a25200             	ldx #FP_FUNC-IO
   203  8233 200481             	jsr fu_fp
   204  8236 a92000             	lda #X
   205  8239 a25400             	ldx #FP_ISAVEC-IO
   206  823c 200481             	jsr fu_fp
   207  823f 292000             	and #$20
   208  8242 d008               	bne @ov
   209  8244 20a674             	jsr rdfpint
   210  8247 4caa80             	jmp setint
   211                          @r:
   212  824a 68                 	pla
   213  824b 60                 	rts
   214                          @ov:
   215  824c a904004cc91c       	+ERROR E_OV
   216                          
   217                          fn_fix:
   218  8252 a92600             	lda #X+6			; toward zero
   219  8255 80ab               	bra fn_round
   220                          fn_cint:
   221  8257 a92700             	lda #X+7			; nearest
   222  825a 80a6               	bra fn_round
   223                          
   224                          fn_abs:
   225  825c 208980             	jsr pnum
   226  825f a08000b738         	+LDD D_VA
   227  8264 c90100             	cmp #T_INT
   228  8267 d00a               	bne @f
   229  8269 a08600             	ldy #D_VA+6
   230  826c b738               	lda [a6],y
   231  826e 100d               	bpl @r
   232  8270 4c9f3d             	jmp negva
   233                          @f:
   234  8273 a08c00             	ldy #D_VA+12			; the sign and exponent word
   235  8276 b738               	lda [a6],y
   236  8278 29ff7f             	and #$7fff
   237  827b 9738               	sta [a6],y
   238                          @r:
   239  827d 60                 	rts
   240                          
   241                          fn_sqr:
   242  827e 20c680             	jsr pflt
   243  8281 20fe80             	jsr fu_class
   244  8284 290200             	and #2
   245  8287 f003               	beq +
   246  8289 4c2d81             	jmp fcerr
   247  828c a92100             +	lda #X+1
   248  828f 805f               	bra fu_fpfunc
   249                          
   250                          fn_log:
   251  8291 20c680             	jsr pflt
   252  8294 201481             	+POSITIVE
   253  8297 a92000             	lda #X
   254  829a a24600             	ldx #FP_LN-IO
   255  829d 8054               	bra fu_fpres
   256                          
   257                          fn_log10:
   258  829f 20c680             	jsr pflt
   259  82a2 201481             	+POSITIVE
   260  82a5 a92000             	lda #X+0
   261  82a8 8046               	bra fu_fpfunc
   262                          
   263                          fn_exp:
   264  82aa a92000             	lda #X
   265  82ad a24900             	ldx #FP_EXP-IO
   266  82b0 8035               	bra fu_pfx
   267                          fn_sin:
   268  82b2 a92000             	lda #X
   269  82b5 a24a00             	ldx #FP_SIN-IO
   270  82b8 802d               	bra fu_pfx
   271                          fn_cos:
   272  82ba a92000             	lda #X
   273  82bd a24b00             	ldx #FP_COS-IO
   274  82c0 8025               	bra fu_pfx
   275                          fn_tan:
   276  82c2 a92000             	lda #X
   277  82c5 a24c00             	ldx #FP_TAN-IO
   278  82c8 801d               	bra fu_pfx
   279                          fn_atn:
   280  82ca a92000             	lda #X
   281  82cd a24d00             	ldx #FP_ATN-IO
   282  82d0 8015               	bra fu_pfx
   283                          fn_asn:
   284  82d2 a92800             	lda #X+8
   285  82d5 800d               	bra fu_pffunc
   286                          fn_acs:
   287  82d7 a92900             	lda #X+9
   288  82da 8008               	bra fu_pffunc
   289                          
   290                          fn_pi:
   291  82dc a93000             	lda #X+16
   292  82df a24000             	ldx #FP_INIT-IO
   293  82e2 800f               	bra fu_fpres
   294                          
   295                          ; ( number ) to FACC, then the FP command A at IO+X, then fresult (fu_pffunc: an FP_FUNC)
   296                          fu_pffunc:
   297  82e4 a25200             	ldx #FP_FUNC-IO
   298                          fu_pfx:
   299  82e7 48                 	pha
   300  82e8 da                 	phx
   301  82e9 20c680             	jsr pflt
   302  82ec fa                 	plx
   303  82ed 68                 	pla
   304  82ee 8003               	bra fu_fpres
   305                          fu_fpfunc:
   306  82f0 a25200             	ldx #FP_FUNC-IO
   307                          fu_fpres:
   308  82f3 200481             	jsr fu_fp
   309                          ; FACC -> VA, after checking it
   310                          fresult:
   311  82f6 207f74             	jsr fcheck
   312  82f9 a08400             	ldy #D_VA+4
   313  82fc 20eb80             	jsr fu_accy
   314  82ff a90200             	lda #T_FLT
   315  8302 a080009738         	+STD D_VA
   316  8307 60                 	rts
   317                          
   318                          ; D0:D1 = 8 random bytes
   319                          fu_rnd8:
   320  8308 a20700             	ldx #7
   321  830b e220               	+A8
   322  830d 8f21fc1b           -	sta IO_RANDBYTE			; makes a new random byte
   323  8311 af21fc1b           	lda IO_RANDBYTE
   324  8315 9500               	sta d0,x
   325  8317 ca                 	dex
   326  8318 10f3               	bpl -
   327  831a c220               	+A16
   328  831c 60                 	rts
   329                          
   330                          ; RND or RND(x): a random number from 0 up to (not including) 1
   331                          fn_rnd:
   332  831d a92800             	lda #'('
   333  8320 207281             	jsr fu_isnext
   334  8323 d003               	bne @g
   335  8325 208980             	jsr pnum
   336                          @g:
   337  8328 200883             	jsr fu_rnd8
   338  832b a502               	lda d0+2
   339  832d 29ff3f             	and #$3fff			; 62 bits
   340  8330 8502               	sta d0+2
   341  8332 208d74             	jsr wrfpint
   342  8335 a92000             	lda #X
   343  8338 a24700             	ldx #FP_ILOAD-IO
   344  833b 200481             	jsr fu_fp
   345  833e a900008500a90040...	+LDI32 $40000000,d0		; 2^62
   346  8348 64046406           	+CLR32 d1
   347  834c 208d74             	jsr wrfpint
   348  834f a96000             	lda #XA
   349  8352 a24700             	ldx #FP_ILOAD-IO
   350  8355 200481             	jsr fu_fp
   351  8358 a92000             	lda #X
   352  835b a24300             	ldx #FP_DIV-IO
   353  835e 8093               	bra fu_fpres
   354                          
   355                          ; ---------------------------------------------------------------- time
   356                          
   357                          ; TIMEGET: read the clock. TIME$ and the TIME... variables all describe that moment
   358                          st_timeget:
   359  8360 e220               	+A8
   360  8362 8fb2fc1b           	sta IO_CLOCK_UPDATE
   361  8366 c220               	+A16
   362  8368 60                 	rts
   363                          
   364                          ; a clock byte at A0 -> VA
   365                          tbyte:
   366  8369 a720               	lda [a0]
   367  836b 4ca981             	jmp fu_setb
   368                          ; a 16 bit little endian clock value at A0 -> D1
   369                          tword:
   370  836e a720               	lda [a0]
   371  8370 8504               	sta d1
   372  8372 6406               	stz d1+2
   373  8374 60                 	rts
   374                          
   375                          fn_tyear:
   376  8375 afaffc1b           	lda IO_CLOCK_YEAR
   377  8379 4cac81             	jmp fu_setw
   378                          fn_tms:
   379  837c afa8fc1b           	lda IO_CLOCK_MS
   380  8380 4cac81             	jmp fu_setw
   381                          fn_tmonth:
   382  8383 afadfc1b           	lda IO_CLOCK_MONTH
   383  8387 4ca981             	jmp fu_setb
   384                          fn_tdom:
   385  838a afaefc1b           	lda IO_CLOCK_DOM
   386  838e 4ca981             	jmp fu_setb
   387                          fn_tdow:
   388  8391 afb1fc1b           	lda IO_CLOCK_DOW
   389  8395 4ca981             	jmp fu_setb
   390                          fn_thour:
   391  8398 afaafc1b           	lda IO_CLOCK_HOUR
   392  839c 4ca981             	jmp fu_setb
   393                          fn_tminute:
   394  839f afabfc1b           	lda IO_CLOCK_MINUTE
   395  83a3 4ca981             	jmp fu_setb
   396                          fn_tsecond:
   397  83a6 afacfc1b           	lda IO_CLOCK_SECOND
   398  83aa 4ca981             	jmp fu_setb
   399                          fn_tepoch:
   400  83ad a20200             	ldx #2				; 8 bytes, little endian: low long -> D1, high -> D0
   401  83b0 bfa0fc1b           -	lda IO_CLOCK_EPOCH,x
   402  83b4 9504               	sta d1,x
   403  83b6 bfa4fc1b           	lda IO_CLOCK_EPOCH+4,x
   404  83ba 9500               	sta d0,x
   405  83bc ca                 	dex
   406  83bd ca                 	dex
   407  83be 10f0               	bpl -
   408  83c0 4caa80             	jmp setint
   409                          
   410                          ; D1.W as D2.W decimal digits (with leading zeros, more digits if it needs them) at A1
   411                          ; (A1 advances). keeps D0-D3/A0
   412                          tdec:
   413  83c3 a504               	lda d1
   414  83c5 8560               	sta rt_x
   415  83c7 a20000             	ldx #0				; digits (pushed on the stack, last first)
   416                          @l:
   417  83ca 6462               	stz rt_x+2
   418  83cc a90a00             	lda #10
   419  83cf 8564               	sta rt_y
   420  83d1 da                 	phx
   421  83d2 206300             	jsr rt_divu16
   422  83d5 fa                 	plx
   423  83d6 a56a               	lda rt_r+2
   424  83d8 093000             	ora #'0'
   425  83db 48                 	pha
   426  83dc e8                 	inx
   427  83dd a568               	lda rt_r
   428  83df 8560               	sta rt_x
   429  83e1 d0e7               	bne @l
   430                          @z:
   431  83e3 e408               	cpx d2
   432  83e5 b007               	bcs @c
   433  83e7 a93000             	lda #'0'
   434  83ea 48                 	pha
   435  83eb e8                 	inx
   436  83ec 80f5               	bra @z
   437                          @c:
   438  83ee 68                 	pla
   439  83ef 20f683             	jsr fu_put1
   440  83f2 ca                 	dex
   441  83f3 d0f9               	bne @c
   442  83f5 60                 	rts
   443                          
   444                          ; the byte A at A1, A1 + 1
   445                          fu_put1:
   446  83f6 e220               	+A8
   447  83f8 8724               	sta [a1]
   448  83fa c220               	+A16
   449  83fc e624d002e626       	+INC32 a1
   450  8402 60                 	rts
   451                          
   452                          ; TIME$: the time in ISO 8601 form, YYYY-MM-DDTHH:MM:SS.mmm (local time)
   453                          fn_time:
   454  8403 18a5386900018524...	+LEAD D_NUMBUF,a1
   455  8412 a20000             	ldx #0
   456                          @l:
   457  8415 da                 	phx
   458  8416 bd7384             	lda fu_ttab+3,x			; added to it
   459  8419 29ff00             	and #$00ff
   460  841c 8504               	sta d1
   461  841e bd7184             	lda fu_ttab+1,x			; digits
   462  8421 29ff00             	and #$00ff
   463  8424 8508               	sta d2
   464  8426 bd7084             	lda fu_ttab,x			; the clock field
   465  8429 29ff00             	and #$00ff
   466  842c aa                 	tax
   467  842d bf00fc1b           	lda IO,x
   468  8431 a408               	ldy d2
   469  8433 c00200             	cpy #2
   470  8436 d003               	bne @w
   471  8438 29ff00             	and #$00ff			; 2 digits: a byte
   472                          @w:
   473  843b 18                 	clc
   474  843c 6504               	adc d1
   475  843e 8504               	sta d1
   476  8440 20c383             	jsr tdec
   477  8443 fa                 	plx
   478  8444 bd7284             	lda fu_ttab+2,x			; what follows it
   479  8447 29ff00             	and #$00ff
   480  844a f009               	beq @e
   481  844c 20f683             	jsr fu_put1
   482  844f e8                 	inx
   483  8450 e8                 	inx
   484  8451 e8                 	inx
   485  8452 e8                 	inx
   486  8453 80c0               	bra @l
   487                          @e:
   488  8455 18a5386900018520...	+LEAD D_NUMBUF,a0
   489  8464 38                 	sec
   490  8465 a524               	lda a1
   491  8467 e520               	sbc a0
   492  8469 8500               	sta d0
   493  846b 6402               	stz d0+2
   494  846d 4cda88             	jmp copystr
   495                          
   496                          fu_ttab:				; clock field, digits, what follows, added to it
   497  8470 af042d00           	!byte IO_CLOCK_YEAR-IO, 4, '-', 0
   498  8474 ad022d01           	!byte IO_CLOCK_MONTH-IO, 2, '-', 1
   499  8478 ae025400           	!byte IO_CLOCK_DOM-IO, 2, 'T', 0
   500  847c aa023a00           	!byte IO_CLOCK_HOUR-IO, 2, ':', 0
   501  8480 ab023a00           	!byte IO_CLOCK_MINUTE-IO, 2, ':', 0
   502  8484 ac022e00           	!byte IO_CLOCK_SECOND-IO, 2, '.', 0
   503  8488 a8030000           	!byte IO_CLOCK_MS-IO, 3, 0, 0
   504                          
   505                          ; RNDBYTE or RNDBYTE(): a random byte, 0-255
   506                          fn_rndbyte:
   507  848c a92800             	lda #'('
   508  848f 207d81             	jsr fu_take
   509  8492 d008               	bne @g
   510  8494 a92900850020c70f   	+EXPECT ')'
   511                          @g:
   512  849c e220               	+A8
   513  849e 8f21fc1b           	sta IO_RANDBYTE
   514  84a2 af21fc1b           	lda IO_RANDBYTE
   515  84a6 c220               	+A16
   516  84a8 4ca981             	jmp fu_setb
   517                          
   518                          ; IRND(limit): a random integer from 0 to limit-1 (limit 1 or more, up to 64 bits)
   519                          fn_irnd:
   520  84ab 208980             	jsr pnum
   521  84ae 204581             	jsr fu_vaint
   522  84b1 a502               	lda d0+2
   523  84b3 3038               	bmi @fc
   524  84b5 0500               	ora d0
   525  84b7 0504               	ora d1
   526  84b9 0506               	ora d1+2
   527  84bb f030               	beq @fc
   528  84bd a5008508a502850a   	+MOV32 d0,d2			; the limit
   529  84c5 a504850ca506850e   	+MOV32 d1,d3
   530  84cd 200883             	jsr fu_rnd8			; 64 random bits, top bit cleared (so it's positive)
   531  84d0 a502               	lda d0+2
   532  84d2 29ff7f             	and #$7fff
   533  84d5 8502               	sta d0+2
   534  84d7 20d176             	jsr divs64			; the remainder
   535  84da a5088500a50a8502   	+MOV32 d2,d0
   536  84e2 a50c8504a50e8506   	+MOV32 d3,d1
   537  84ea 4caa80             	jmp setint
   538                          @fc:
   539  84ed 4c2d81             	jmp fcerr
   540                          
   541                          ; ROOT(x, n): the nth root of x (an odd root of a negative number is negative)
   542                          fn_root:
   543  84f0 a92800850020c70f   	+EXPECT '('
   544  84f8 20f17f             	jsr evalnum
   545  84fb 203381             	jsr fu_vaflt
   546  84fe a08e00b738488888...	+PUSHVA
   547  850b a92c00850020c70f   	+EXPECT ','
   548  8513 20f17f             	jsr evalnum
   549  8516 a92900850020c70f   	+EXPECT ')'
   550  851e a09000689738c8c8...	+POPVB				; VB = x, VA = n
   551  852b 203381             	jsr fu_vaflt
   552                          	; VC = 1/n
   553  852e a08400             	ldy #D_VA+4
   554  8531 20e680             	jsr fu_yarg
   555  8534 a96000             	lda #XA
   556  8537 a25300             	ldx #FP_CLASS-IO
   557  853a 200481             	jsr fu_fp
   558  853d 4a                 	lsr
   559  853e 9003               	bcc +
   560  8540 4c2d81             	jmp fcerr
   561                          +
   562  8543 a92100             	lda #X+1
   563  8546 a24000             	ldx #FP_INIT-IO
   564  8549 200481             	jsr fu_fp
   565  854c a92000             	lda #X
   566  854f a24300             	ldx #FP_DIV-IO
   567  8552 200481             	jsr fu_fp
   568  8555 a0a400             	ldy #D_VC+4
   569  8558 20eb80             	jsr fu_accy
   570  855b 641c               	stz d7				; negate the result?
   571  855d a09400             	ldy #D_VB+4
   572  8560 20cf80             	jsr fu_yacc
   573  8563 20fe80             	jsr fu_class
   574  8566 290200             	and #2
   575  8569 f049               	beq @pos
   576                          	; x < 0: n has to be an odd integer. FACC = n, FARG = n rounded
   577  856b a08400             	ldy #D_VA+4
   578  856e 20cf80             	jsr fu_yacc
   579  8571 a92700             	lda #X+7
   580  8574 a25200             	ldx #FP_FUNC-IO
   581  8577 200481             	jsr fu_fp
   582  857a a20800             	ldx #8
   583  857d bfe0fc1b           -	lda FPACC,x
   584  8581 9ff0fc1b           	sta FPARG,x
   585  8585 ca                 	dex
   586  8586 ca                 	dex
   587  8587 10f4               	bpl -
   588  8589 a08400             	ldy #D_VA+4
   589  858c 20cf80             	jsr fu_yacc
   590  858f a92000             	lda #X
   591  8592 a24f00             	ldx #FP_CMP-IO
   592  8595 200481             	jsr fu_fp
   593  8598 4a                 	lsr
   594  8599 9035               	bcc @fc				; not an integer
   595  859b 204581             	jsr fu_vaint
   596  859e a504               	lda d1
   597  85a0 4a                 	lsr
   598  85a1 902d               	bcc @fc				; even
   599  85a3 a09400             	ldy #D_VB+4
   600  85a6 20cf80             	jsr fu_yacc
   601  85a9 a92200             	lda #X+2			; |x|
   602  85ac a25200             	ldx #FP_FUNC-IO
   603  85af 200481             	jsr fu_fp
   604  85b2 e61c               	inc d7
   605                          @pos:
   606  85b4 a0a400             	ldy #D_VC+4
   607  85b7 20e680             	jsr fu_yarg
   608  85ba a92000             	lda #X
   609  85bd a24e00             	ldx #FP_POW-IO
   610  85c0 200481             	jsr fu_fp
   611  85c3 a51c               	lda d7
   612  85c5 d003               	bne +
   613  85c7 4cf682             	jmp fresult
   614  85ca a92300             +	lda #X+3			; negate
   615  85cd 4cf082             	jmp fu_fpfunc
   616                          @fc:
   617  85d0 4c2d81             	jmp fcerr
   618                          
   619                          fn_peek:
   620  85d3 a92800850020c70f   	+EXPECT '('
   621  85db 202880             	jsr evaladdr
   622  85de a92900850020c70f   	+EXPECT ')'
   623  85e6 a704               	lda [d1]
   624  85e8 4ca981             	jmp fu_setb
   625                          
   626                          fn_fre:
   627  85eb 20f485             	jsr pnum0
   628  85ee 202a04             	jsr fre
   629  85f1 4caa80             	jmp setint
   630                          
   631                          ; ( anything ), ignored
   632                          pnum0:
   633  85f4 a92800850020c70f   	+EXPECT '('
   634  85fc 20dd3b             	jsr eval
   635  85ff a92900850020c70f   	+EXPECT ')'
   636  8607 60                 	rts
   637                          
   638                          fn_pos:
   639  8608 20f485             	jsr pnum0
   640  860b af14fc1b           	lda IO_CON_CURSORH		; 0 = the first column, like LOCATE
   641  860f 4ca981             	jmp fu_setb
   642                          
   643                          fn_lomem:
   644  8612 a5388504a53a8506   	+MOV32 a6,d1
   645  861a 4cb081             	jmp fu_setd1
   646                          fn_himem:
   647  861d a00800b7388504c8...	+LDD32 D_HIMEM,d1
   648  862a 4cb081             	jmp fu_setd1
   649                          
   650                          ; ---------------------------------------------------------------- CALL
   651                          
   652                          ; CALL address [, A [, X [, Y]]]    (a statement)
   653                          ; CALL(address [, A ...])           (a function: X:A when it returns, X the high word)
   654                          ; JSL to the address in native mode, A/X/Y 16 bits, D = 0, DB = its bank. It returns with RTL
   655                          docall:
   656  862d a90000             	lda #0
   657  8630 800b               	bra callcore
   658                          fn_call:
   659  8632 a92800850020c70f   	+EXPECT '('
   660  863a a90100             	lda #1
   661                          callcore:
   662  863d 48                 	pha				; the form
   663  863e 202880             	jsr evaladdr
   664  8641 d406d404           	+PUSH32 d1			; the address
   665  8645 f40000             	pea 0				; the count (in bytes)
   666  8648 f40000             	pea 0				; Y
   667  864b f40000             	pea 0				; X
   668  864e f40000             	pea 0				; A: the frame is S+1: A, X, Y, count, address, form
   669                          @l:
   670  8651 a92c00             	lda #','
   671  8654 207d81             	jsr fu_take
   672  8657 d020               	bne @e
   673  8659 201380             	jsr evalint
   674  865c a307               	lda 7,s
   675  865e c90600             	cmp #6
   676  8661 9003               	bcc +
   677  8663 4c2d81             	jmp fcerr			; more than three
   678  8666 3b                 +	tsc
   679  8667 18                 	clc
   680  8668 6307               	adc 7,s
   681  866a aa                 	tax
   682  866b a504               	lda d1
   683  866d 9f010000           	sta+3 1,x			; bank 0: the frame
   684  8671 a307               	lda 7,s
   685  8673 1a                 	inc
   686  8674 1a                 	inc
   687  8675 8307               	sta 7,s
   688  8677 80d8               	bra @l
   689                          @e:
   690  8679 a30d               	lda 13,s
   691  867b f008               	beq @go
   692  867d a92900850020c70f   	+EXPECT ')'
   693                          @go:
   694  8685 d436d434           	+PUSH32 a5			; (the frame is now at S+9)
   695  8689 d43ad438           	+PUSH32 a6
   696  868d 4b                 	phk				; the return address (S+12)
   697  868e f4b086             	pea @ret-1
   698  8691 e220               	+A8
   699  8693 a316               	lda 22,s			; the bank of the routine, for the RTL (S+13)
   700  8695 48                 	pha
   701  8696 c220               	+A16
   702  8698 a315               	lda 21,s			; the address - 1 (S+15)
   703  869a 3a                 	dec
   704  869b 48                 	pha
   705  869c e220               	+A8
   706  869e a319               	lda 25,s			; DB = the routine's bank
   707  86a0 48                 	pha
   708  86a1 ab                 	plb
   709  86a2 c220               	+A16
   710  86a4 a90000             	lda #0
   711  86a7 5b                 	tcd
   712  86a8 a313               	lda 19,s			; Y
   713  86aa a8                 	tay
   714  86ab a311               	lda 17,s			; X
   715  86ad aa                 	tax
   716  86ae a30f               	lda 15,s			; A
   717  86b0 6b                 	rtl				; "JSL" to the routine
   718                          @ret:
   719  86b1 c238               	rep #$38			; back: 16 bits, binary
   720  86b3 4b                 	phk
   721  86b4 ab                 	plb
   722  86b5 48                 	pha
   723  86b6 a90002             	lda #BDP
   724  86b9 5b                 	tcd
   725  86ba 68                 	pla
   726  86bb 8504               	sta d1
   727  86bd 8606               	stx d1+2
   728  86bf 68853868853a       	+POP32 a6
   729  86c5 688534688536       	+POP32 a5
   730  86cb 3b                 	tsc
   731  86cc 18                 	clc
   732  86cd 690e00             	adc #14
   733  86d0 1b                 	tcs
   734  86d1 4c9981             	jmp fu_set32s
   735                          
   736                          ; ---------------------------------------------------------------- string functions
   737                          
   738                          fn_len:
   739  86d4 209680             	jsr pstrarg
   740  86d7 a08800b7388504c8...	+LDD32 D_VA+8,d1
   741  86e4 4cb081             	jmp fu_setd1
   742                          
   743                          fn_asc:
   744  86e7 209680             	jsr pstrarg
   745  86ea a08800b738c8c817...	+TSTD32 D_VA+8
   746  86f3 d003               	bne +
   747  86f5 4c2d81             	jmp fcerr
   748  86f8 205781             +	jsr fu_vastr
   749  86fb a720               	lda [a0]
   750  86fd 4ca981             	jmp fu_setb
   751                          
   752                          ; VAL(string): the number at the start of it (0 if none)
   753                          fn_val:
   754  8700 209680             	jsr pstrarg
   755  8703 205781             	jsr fu_vastr
   756  8706 4c9d7a             	jmp strnum
   757                          
   758                          fn_chr:
   759  8709 208980             	jsr pnum
   760  870c 204581             	jsr fu_vaint
   761  870f 201d81             	jsr fu_u8
   762  8712 a504               	lda d1
   763  8714 8508               	sta d2
   764  8716 a90100             	lda #1
   765  8719 4c348b             	jmp fu_fill
   766                          
   767                          fn_str:
   768  871c 208980             	jsr pnum
   769  871f 20f577             	jsr numtext
   770  8722 6408               	stz d2				; add a space?
   771  8724 a720               	lda [a0]
   772  8726 29ff00             	and #$00ff
   773  8729 c92d00             	cmp #'-'
   774  872c f002               	beq +
   775  872e e608               	inc d2
   776  8730 a00000             +	ldy #0
   777  8733 b720               -	lda [a0],y
   778  8735 29ff00             	and #$00ff
   779  8738 f003               	beq +
   780  873a c8                 	iny
   781  873b 80f6               	bra -
   782  873d 98                 +	tya				; (the digits are copied without the 68000's extra zero)
   783  873e 18                 	clc
   784  873f 6508               	adc d2
   785  8741 8500               	sta d0
   786  8743 6402               	stz d0+2
   787  8745 a5208528a522852a   	+MOV32 a0,a2
   788  874d 20e57b             	jsr mkstr
   789  8750 a5208524a5228526   	+MOV32 a0,a1
   790  8758 a508               	lda d2
   791  875a f00e               	beq +
   792  875c a92000             	lda #' '
   793  875f 20f683             	jsr fu_put1
   794  8762 a500d002c602c600   	+DEC32 d0
   795  876a a5288520a52a8522   +	+MOV32 a2,a0
   796  8772 4c9f7b             	jmp copyb
   797                          
   798                          ; ( string , n ) -> VA = the string, D1 = n (0-65535)
   799                          strn:
   800  8775 a92800850020c70f   	+EXPECT '('
   801  877d 200280             	jsr evalstr
   802  8780 a08e00b738488888...	+PUSHVA
   803  878d a92c00850020c70f   	+EXPECT ','
   804  8795 201380             	jsr evalint
   805  8798 202481             	jsr fu_u16
   806  879b d404               	pei (d1)
   807  879d a92900850020c70f   	+EXPECT ')'
   808  87a5 fa                 	plx
   809  87a6 a08000             	ldy #D_VA			; the string back into VA (the 68000 also leaves it in VB)
   810  87a9 68                 -	pla
   811  87aa 9738               	sta [a6],y
   812  87ac c8                 	iny
   813  87ad c8                 	iny
   814  87ae c09000             	cpy #D_VA+16
   815  87b1 d0f6               	bne -
   816  87b3 8604               	stx d1
   817  87b5 6406               	stz d1+2
   818  87b7 60                 	rts
   819                          
   820                          fn_left:
   821  87b8 207587             	jsr strn
   822  87bb a08800             	ldy #D_VA+8
   823  87be a504               	lda d1
   824  87c0 d738               	cmp [a6],y
   825  87c2 b002               	bcs +
   826  87c4 9738               	sta [a6],y
   827  87c6 60                 +	rts
   828                          
   829                          fn_right:
   830  87c7 207587             	jsr strn
   831  87ca a08800             	ldy #D_VA+8
   832  87cd a504               	lda d1
   833  87cf d738               	cmp [a6],y
   834  87d1 b00d               	bcs +
   835  87d3 b738               	lda [a6],y
   836  87d5 38                 	sec
   837  87d6 e504               	sbc d1
   838  87d8 48                 	pha
   839  87d9 a504               	lda d1
   840  87db 9738               	sta [a6],y
   841  87dd 68                 	pla
   842  87de 8001               	bra fu_vaadd
   843  87e0 60                 +	rts
   844                          
   845                          ; D_VA+4 (the string pointer) + A
   846                          fu_vaadd:
   847  87e1 18                 	clc
   848  87e2 a08400             	ldy #D_VA+4
   849  87e5 7738               	adc [a6],y
   850  87e7 9738               	sta [a6],y
   851  87e9 c8                 	iny
   852  87ea c8                 	iny
   853  87eb b738               	lda [a6],y
   854  87ed 690000             	adc #0
   855  87f0 9738               	sta [a6],y
   856  87f2 60                 	rts
   857                          
   858                          ; MID$(string, start [, length])
   859                          fn_mid:
   860  87f3 a92800850020c70f   	+EXPECT '('
   861  87fb 200280             	jsr evalstr
   862  87fe a08e00b738488888...	+PUSHVA
   863  880b a92c00850020c70f   	+EXPECT ','
   864  8813 201380             	jsr evalint
   865  8816 202481             	jsr fu_u16
   866  8819 a504               	lda d1
   867  881b d003               	bne +
   868  881d 4c2d81             	jmp fcerr
   869  8820 d404               +	pei (d1)			; start
   870  8822 a9ffff             	lda #65535			; the length if none is given
   871  8825 8504               	sta d1
   872  8827 a92c00             	lda #','
   873  882a 207d81             	jsr fu_take
   874  882d d006               	bne @nl
   875  882f 201380             	jsr evalint
   876  8832 202481             	jsr fu_u16
   877                          @nl:
   878  8835 d404               	pei (d1)
   879  8837 a92900850020c70f   	+EXPECT ')'
   880  883f 68                 	pla
   881  8840 8514               	sta d5				; length
   882  8842 68                 	pla
   883  8843 8518               	sta d6				; start
   884  8845 a08000             	ldy #D_VA
   885  8848 68                 -	pla
   886  8849 9738               	sta [a6],y
   887  884b c8                 	iny
   888  884c c8                 	iny
   889  884d c09000             	cpy #D_VA+16
   890  8850 d0f6               	bne -
   891  8852 a08800             	ldy #D_VA+8
   892  8855 a518               	lda d6
   893  8857 3a                 	dec
   894  8858 d738               	cmp [a6],y
   895  885a 9006               	bcc @in
   896  885c a90000             	lda #0				; past the end
   897  885f 9738               	sta [a6],y
   898  8861 60                 	rts
   899                          @in:
   900  8862 8504               	sta d1
   901  8864 20e187             	jsr fu_vaadd
   902  8867 a08800             	ldy #D_VA+8
   903  886a b738               	lda [a6],y
   904  886c 38                 	sec
   905  886d e504               	sbc d1				; what's left
   906  886f c514               	cmp d5
   907  8871 9002               	bcc +
   908  8873 a514               	lda d5
   909  8875 9738               +	sta [a6],y
   910  8877 60                 	rts
   911                          
   912                          ; D0:D1 as hex digits (at least D2.W of them) -> A0 text, D0 length
   913                          hextext:
   914  8878 a02801             	ldy #D_NUMBUF+40
   915  887b a90000             	lda #0
   916  887e e220               	+A8
   917  8880 9738               	sta [a6],y
   918  8882 c220               	+A16
   919  8884 640c               	stz d3				; digits
   920                          @l:
   921  8886 88                 	dey
   922  8887 a504               	lda d1
   923  8889 290f00             	and #15
   924  888c aa                 	tax
   925  888d bdca88             	lda fu_hexdig,x
   926  8890 e220               	+A8
   927  8892 9738               	sta [a6],y
   928  8894 c220               	+A16
   929  8896 e60c               	inc d3
   930  8898 a20400             	ldx #4
   931  889b 4602               -	lsr d0+2
   932  889d 6600               	ror d0
   933  889f 6606               	ror d1+2
   934  88a1 6604               	ror d1
   935  88a3 ca                 	dex
   936  88a4 d0f5               	bne -
   937  88a6 a50c               	lda d3
   938  88a8 c508               	cmp d2
   939  88aa 90da               	bcc @l
   940  88ac a500               	lda d0
   941  88ae 0502               	ora d0+2
   942  88b0 0504               	ora d1
   943  88b2 0506               	ora d1+2
   944  88b4 d0d0               	bne @l
   945  88b6 98                 	tya
   946  88b7 18                 	clc
   947  88b8 6538               	adc a6
   948  88ba 8520               	sta a0
   949  88bc a53a               	lda a6+2
   950  88be 690000             	adc #0
   951  88c1 8522               	sta a0+2
   952  88c3 a50c               	lda d3
   953  88c5 8500               	sta d0
   954  88c7 6402               	stz d0+2
   955  88c9 60                 	rts
   956                          fu_hexdig:
   957  88ca 3031323334353637...	!tx "0123456789ABCDEF"
   958                          
   959                          ; VA = a temporary copy of D0 bytes at A0
   960                          copystr:
   961  88da a5208528a522852a   	+MOV32 a0,a2
   962  88e2 20e57b             	jsr mkstr
   963  88e5 a5208524a5228526   	+MOV32 a0,a1
   964  88ed a5288520a52a8522   	+MOV32 a2,a0
   965  88f5 4c9f7b             	jmp copyb
   966                          
   967                          ; HEX$(n): hex digits without leading zeros. A negative number is shown as its 64 bit
   968                          ; two's complement (HEX$(-1) = "FFFFFFFFFFFFFFFF")
   969                          fn_hex:
   970  88f8 208980             	jsr pnum
   971  88fb 204581             	jsr fu_vaint
   972  88fe a90100             	lda #1
   973  8901 8508               	sta d2
   974  8903 207888             	jsr hextext
   975  8906 80d2               	bra copystr
   976                          
   977                          ; DEC(hex string): its value. A $, 0x or &H in front or an h after are allowed. Anything
   978                          ; else that isn't hex gives 0
   979                          fn_dec:
   980  8908 209680             	jsr pstrarg
   981  890b 205781             	jsr fu_vastr
   982  890e a500               	lda d0				; (a string is 65535 bytes at most)
   983  8910 c93f00             	cmp #63
   984  8913 9003               	bcc +
   985  8915 a93f00             	lda #63
   986  8918 8540               +	sta t0
   987  891a 18a5386940018524...	+LEAD D_SCRATCH,a1
   988  8929 a00000             	ldy #0
   989  892c e220               	+A8
   990  892e c440               -	cpy t0
   991  8930 f007               	beq +
   992  8932 b720               	lda [a0],y
   993  8934 9724               	sta [a1],y
   994  8936 c8                 	iny
   995  8937 80f5               	bra -
   996  8939 a900               +	lda #0
   997  893b 9724               	sta [a1],y
   998  893d c220               	+A16
   999  893f a5248520a5268522   	+MOV32 a1,a0
  1000  8947 20b610             	jsr peeka0
  1001  894a a500               	lda d0
  1002  894c 29ff00             	and #$00ff
  1003  894f c92400             	cmp #'$'
  1004  8952 f02c               	beq @p1
  1005  8954 c92600             	cmp #'&'
  1006  8957 f014               	beq @amp
  1007  8959 c93000             	cmp #'0'
  1008  895c d028               	bne @num
  1009  895e 20c689             	jsr fu_dec1
  1010  8961 c97800             	cmp #'x'
  1011  8964 f014               	beq @p2
  1012  8966 c95800             	cmp #'X'
  1013  8969 f00f               	beq @p2
  1014  896b 8019               	bra @num
  1015                          @amp:
  1016  896d 20c689             	jsr fu_dec1
  1017  8970 c94800             	cmp #'H'
  1018  8973 f005               	beq @p2
  1019  8975 c96800             	cmp #'h'
  1020  8978 d049               	bne @zero
  1021                          @p2:
  1022  897a e620d002e622       	+INC32 a0
  1023                          @p1:
  1024  8980 e620d002e622       	+INC32 a0
  1025                          @num:
  1026  8986 20a578             	jsr hexnum
  1027  8989 a508               	lda d2
  1028  898b f036               	beq @zero
  1029  898d a720               	lda [a0]
  1030  898f 29ff00             	and #$00ff
  1031  8992 c96800             	cmp #'h'
  1032  8995 f005               	beq @h
  1033  8997 c94800             	cmp #'H'
  1034  899a d006               	bne @e
  1035                          @h:
  1036  899c e620d002e622       	+INC32 a0
  1037                          @e:
  1038  89a2 d402d400           	+PUSH32 d0
  1039  89a6 d406d404           	+PUSH32 d1
  1040  89aa 20b610             	jsr peeka0
  1041  89ad 688504688506       	+POP32 d1
  1042  89b3 688500688502       	+POP32 d0
  1043  89b9 a720               	lda [a0]
  1044  89bb 29ff00             	and #$00ff
  1045  89be d003               	bne @zero
  1046  89c0 4caa80             	jmp setint
  1047                          @zero:
  1048  89c3 4ca481             	jmp fu_zero
  1049                          ; A = the byte at 1(A0)
  1050                          fu_dec1:
  1051  89c6 a00100             	ldy #1
  1052  89c9 b720               	lda [a0],y
  1053  89cb 29ff00             	and #$00ff
  1054  89ce 60                 	rts
  1055                          
  1056                          ; INSTR([start,] string, find): where find is in string (1 = the first character), or 0
  1057                          fn_instr:
  1058  89cf a92800850020c70f   	+EXPECT '('
  1059  89d7 f40000             	pea 0
  1060  89da f40100             	pea 1				; start
  1061  89dd 20dd3b             	jsr eval
  1062  89e0 a08000b738         	+LDD D_VA
  1063  89e5 c90300             	cmp #T_STR
  1064  89e8 f026               	beq @s
  1065  89ea 204581             	jsr fu_vaint
  1066  89ed a500               	lda d0
  1067  89ef 0502               	ora d0+2
  1068  89f1 f003               	beq +
  1069  89f3 4c2d81             	jmp fcerr
  1070                          +
  1071  89f6 a504               	lda d1
  1072  89f8 0506               	ora d1+2
  1073  89fa d003               	bne +
  1074  89fc 4c2d81             	jmp fcerr
  1075                          +
  1076  89ff 68                 	pla
  1077  8a00 68                 	pla
  1078  8a01 d406d404           	+PUSH32 d1
  1079  8a05 a92c00850020c70f   	+EXPECT ','
  1080  8a0d 200280             	jsr evalstr
  1081                          @s:
  1082  8a10 a08e00b738488888...	+PUSHVA
  1083  8a1d a92c00850020c70f   	+EXPECT ','
  1084  8a25 200280             	jsr evalstr
  1085  8a28 a92900850020c70f   	+EXPECT ')'
  1086  8a30 a09000689738c8c8...	+POPVB
  1087  8a3d 688514688516       	+POP32 d5			; start
  1088  8a43 a09400b7388520c8...	+LDD32 D_VB+4,a0		; string
  1089  8a50 a09800b7388500c8...	+LDD32 D_VB+8,d0
  1090  8a5d a08400b7388524c8...	+LDD32 D_VA+4,a1		; find
  1091  8a6a a08800b7388504c8...	+LDD32 D_VA+8,d1
  1092  8a77 38                 	sec				; last place it could start (0 based)
  1093  8a78 a500               	lda d0
  1094  8a7a e504               	sbc d1
  1095  8a7c 8508               	sta d2
  1096  8a7e a502               	lda d0+2
  1097  8a80 e506               	sbc d1+2
  1098  8a82 850a               	sta d2+2
  1099  8a84 9056               	bcc @no
  1100  8a86 a514850ca516850e   	+MOV32 d5,d3
  1101  8a8e a50cd002c60ec60c   	+DEC32 d3			; place (0 based)
  1102                          @l:
  1103  8a96 a50ac50ed004a508...	+CMP32 d3,d2
  1104  8aa0 903a               	bcc @no
  1105  8aa2 18                 	clc
  1106  8aa3 a520               	lda a0
  1107  8aa5 650c               	adc d3
  1108  8aa7 8528               	sta a2
  1109  8aa9 a522               	lda a0+2
  1110  8aab 650e               	adc d3+2
  1111  8aad 852a               	sta a2+2
  1112  8aaf a00000             	ldy #0
  1113                          @c:
  1114  8ab2 c404               	cpy d1
  1115  8ab4 f00d               	beq @yes
  1116  8ab6 e220               	+A8
  1117  8ab8 b728               	lda [a2],y
  1118  8aba d724               	cmp [a1],y
  1119  8abc c220               	+A16
  1120  8abe d014               	bne @n
  1121  8ac0 c8                 	iny
  1122  8ac1 80ef               	bra @c
  1123                          @yes:
  1124  8ac3 a50c8504a50e8506   	+MOV32 d3,d1
  1125  8acb e604d002e606       	+INC32 d1
  1126  8ad1 4cb081             	jmp fu_setd1
  1127                          @n:
  1128  8ad4 e60cd002e60e       	+INC32 d3
  1129  8ada 80ba               	bra @l
  1130                          @no:
  1131  8adc 4ca481             	jmp fu_zero
  1132                          @fc:
  1133  8adf 4c2d81             	jmp fcerr
  1134                          
  1135                          ; STRING$(n, character code or string)
  1136                          fn_string:
  1137  8ae2 a92800850020c70f   	+EXPECT '('
  1138  8aea 201380             	jsr evalint
  1139  8aed 202481             	jsr fu_u16
  1140  8af0 d404               	pei (d1)
  1141  8af2 a92c00850020c70f   	+EXPECT ','
  1142  8afa 20dd3b             	jsr eval
  1143  8afd a92900850020c70f   	+EXPECT ')'
  1144  8b05 a08000b738         	+LDD D_VA
  1145  8b0a c90300             	cmp #T_STR
  1146  8b0d d01a               	bne @n
  1147  8b0f a08800b738c8c817...	+TSTD32 D_VA+8
  1148  8b18 d003               	bne +
  1149  8b1a 4c2d81             	jmp fcerr
  1150  8b1d 205781             +	jsr fu_vastr
  1151  8b20 a720               	lda [a0]
  1152  8b22 29ff00             	and #$00ff
  1153  8b25 8508               	sta d2
  1154  8b27 800a               	bra @m
  1155                          @n:
  1156  8b29 204581             	jsr fu_vaint
  1157  8b2c 201d81             	jsr fu_u8
  1158  8b2f a504               	lda d1
  1159  8b31 8508               	sta d2
  1160                          @m:
  1161  8b33 68                 	pla
  1162                          ; VA = A copies of the byte D2
  1163                          fu_fill:
  1164  8b34 8500               	sta d0
  1165  8b36 6402               	stz d0+2
  1166                          ; VA = D0 copies of the byte D2
  1167                          fillstr:
  1168  8b38 20e57b             	jsr mkstr
  1169  8b3b a5000502           	+TST32 d0
  1170  8b3f f010               	beq @r
  1171  8b41 a00000             	ldy #0
  1172  8b44 a508               	lda d2
  1173  8b46 e220               	+A8
  1174  8b48 9720               -	sta [a0],y
  1175  8b4a c8                 	iny
  1176  8b4b c400               	cpy d0
  1177  8b4d d0f9               	bne -
  1178  8b4f c220               	+A16
  1179                          @r:
  1180  8b51 60                 	rts
  1181                          
  1182                          fn_space:
  1183  8b52 208980             	jsr pnum
  1184  8b55 204581             	jsr fu_vaint
  1185  8b58 202481             	jsr fu_u16
  1186  8b5b a92000             	lda #' '
  1187  8b5e 8508               	sta d2
  1188  8b60 a504               	lda d1
  1189  8b62 80d0               	bra fu_fill
  1190                          
  1191                          ; (casestr: D5 = 'a' to make capitals, 'A' for small letters)
  1192                          fn_ucase:
  1193  8b64 a96100             	lda #'a'
  1194  8b67 8003               	bra casestr
  1195                          fn_lcase:
  1196  8b69 a94100             	lda #'A'
  1197                          casestr:
  1198  8b6c 48                 	pha
  1199  8b6d 209680             	jsr pstrarg
  1200  8b70 68                 	pla
  1201  8b71 8514               	sta d5
  1202  8b73 205781             	jsr fu_vastr
  1203  8b76 a5208528a522852a   	+MOV32 a0,a2
  1204  8b7e 20e57b             	jsr mkstr
  1205  8b81 a5000502           	+TST32 d0
  1206  8b85 f020               	beq @r
  1207  8b87 a00000             	ldy #0
  1208                          @l:
  1209  8b8a b728               	lda [a2],y
  1210  8b8c 29ff00             	and #$00ff
  1211  8b8f aa                 	tax
  1212  8b90 38                 	sec
  1213  8b91 e514               	sbc d5
  1214  8b93 c91a00             	cmp #26
  1215  8b96 8a                 	txa
  1216  8b97 b003               	bcs +
  1217  8b99 492000             	eor #$20
  1218  8b9c e220               +	+A8
  1219  8b9e 9720               	sta [a0],y
  1220  8ba0 c220               	+A16
  1221  8ba2 c8                 	iny
  1222  8ba3 c400               	cpy d0
  1223  8ba5 d0e3               	bne @l
  1224                          @r:
  1225  8ba7 60                 	rts
  1226                          
  1227                          ; INKEY$: the key waiting, or "" if there's none
  1228                          fn_inkey:
  1229  8ba8 64006402           	+CLR32 d0
  1230  8bac e220               	+A8
  1231  8bae af00fc1b           	lda IO_KEYQ_SIZE
  1232  8bb2 c220               	+A16
  1233  8bb4 29ff00             	and #$00ff
  1234  8bb7 d003               	bne +
  1235  8bb9 4ce57b             	jmp mkstr
  1236  8bbc af01fc1b           +	lda IO_KEYQ_WAITING
  1237  8bc0 29ff00             	and #$00ff
  1238  8bc3 8508               	sta d2
  1239  8bc5 e220               	+A8
  1240  8bc7 8f02fc1b           	sta IO_KEYQ_DEQUEUE
  1241  8bcb c220               	+A16
  1242  8bcd a90100             	lda #1
  1243  8bd0 4c348b             	jmp fu_fill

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
    24  8bd3 70919392d5926d95...	!word st_open,st_close,st_write,st_kill,st_name,st_prefix,st_catalog,st_filer
    25  8be3 1f964096           	!word st_mkdir,st_rmdir
    26                          
    27                          ; call the MLI: A = the call number, the table at FT -> D0 = the ProDOS error, Z set if
    28                          ; none (A = it too). Keeps the other pseudo registers
    29                          mli:
    30  8be7 e220               	+A8
    31  8be9 8ff40f00           	sta+3 FTRAMP+4
    32  8bed c220               	+A16
    33  8bef a92210             	lda #$1022			; JSL $001010
    34  8bf2 8ff00f00           	sta+3 FTRAMP
    35  8bf6 a91000             	lda #(MLI_ENTRY >> 8) & $ffff
    36  8bf9 8ff20f00           	sta+3 FTRAMP+2
    37  8bfd a9000f             	lda #FT & $ffff
    38  8c00 8ff50f00           	sta+3 FTRAMP+5
    39  8c04 a9006b             	lda #$6b00 | (FT >> 16)		; the bank, RTL
    40  8c07 8ff70f00           	sta+3 FTRAMP+7
    41  8c0b 22f00f00           	jsl FTRAMP
    42  8c0f 29ff00             	and #$00ff
    43  8c12 8500               	sta d0
    44  8c14 6402               	stz d0+2
    45  8c16 60                 	rts
    46                          
    47                          ; CLOSE with ref_num 0: every file the MLI has open (a cold start: files left open before
    48                          ; a reset). Keeps all but D0
    49                          mliclose0:
    50  8c17 a90100             	lda #1				; +0 1, +1 ref_num 0
    51  8c1a 8f000f00           	sta+3 FT
    52  8c1e a9cc00             	lda #$cc
    53  8c21 80c4               	bra mli
    54                          
    55                          ; store A1 as a 3 byte little endian pointer at FT+X (a parameter table field). Keeps all
    56                          ; but A
    57                          put24:
    58  8c23 a524               	lda a1
    59  8c25 9f000f00           	sta+3 FT,x
    60  8c29 a525               	lda a1+1
    61  8c2b 9f010f00           	sta+3 FT+1,x
    62  8c2f 60                 	rts
    63                          
    64                          ; the ProDOS error D0.B as a BASIC error (doesn't return; ON ERROR can trap it)
    65                          ferr:
    66  8c30 a20000             	ldx #0
    67                          @l:
    68  8c33 bd528c             	lda fi_etab,x
    69  8c36 29ff00             	and #$00ff
    70  8c39 f011               	beq @io
    71  8c3b c500               	cmp d0
    72  8c3d f004               	beq @f
    73  8c3f e8                 	inx
    74  8c40 e8                 	inx
    75  8c41 80f0               	bra @l
    76                          @f:
    77  8c43 bd538c             	lda fi_etab+1,x
    78  8c46 29ff00             	and #$00ff
    79  8c49 4cc91c             	jmp error
    80                          @io:
    81  8c4c a924004cc91c       	+ERROR E_IO			; $27, $52 and anything else
    82                          fi_etab:
    83  8c52 4320462150234725...	!byte $43,E_BN,$46,E_FNF,$50,E_AO,$47,E_FE,$48,E_DK,$4c,E_IE,$40,E_NM,$4b,E_NM
    84  8c62 42294929282a452a...	!byte $42,E_TF,$49,E_TF,$28,E_DU,$45,E_DU,$2b,E_PD,$4e,E_PD,$44,E_PN,$4d,E_FC
    85  8c72 00                 	!byte 0
    86                          
    87                          ; Y = A + D3 (the file's byte in one of the D_F... arrays), A = that byte (Z set if 0)
    88                          fi_at:
    89  8c73 18                 	clc
    90  8c74 650c               	adc d3
    91  8c76 a8                 	tay
    92  8c77 b738               	lda [a6],y
    93  8c79 29ff00             	and #$00ff
    94  8c7c 60                 	rts
    95                          
    96                          ; the byte at D_x+D3 (fi_at's Y) = A
    97                          fi_st:
    98  8c7d e220               	+A8
    99  8c7f 9738               	sta [a6],y
   100  8c81 c220               	+A16
   101  8c83 60                 	rts
   102                          
   103                          ; A = the ref_num of file index D3 in the high byte, A in the low (+0 pcount, +1 ref_num)
   104                          fi_pref:
   105  8c84 48                 	pha
   106  8c85 a9e007             	lda #D_FREF
   107  8c88 20738c             	jsr fi_at
   108  8c8b eb                 	xba
   109  8c8c 0301               	ora 1,s
   110  8c8e 7a                 	ply
   111  8c8f 60                 	rts
   112                          
   113                          ; a file number D0:D1 (from evalint) -> D3.L = its index (0-7); Bad file number if it isn't
   114                          ; 1-8. Keeps all but D3
   115                          fnum:
   116  8c90 a500               	lda d0
   117  8c92 0502               	ora d0+2
   118  8c94 0506               	ora d1+2
   119  8c96 d00d               	bne fi_bn
   120  8c98 a504               	lda d1
   121  8c9a 3a                 	dec
   122  8c9b c90800             	cmp #8
   123  8c9e b005               	bcs fi_bn
   124  8ca0 850c               	sta d3
   125  8ca2 640e               	stz d3+2
   126  8ca4 60                 	rts
   127                          fi_bn:
   128  8ca5 a920004cc91c       	+ERROR E_BN
   129                          
   130                          ; [#]n at A5 -> D3 = the index of file n (not checked for being open)
   131                          fi_hashn:
   132  8cab 20b60f             	jsr peek
   133  8cae c92300             	cmp #'#'
   134  8cb1 d006               	bne @n
   135  8cb3 e634d002e636       	+INC32 a5
   136                          @n:
   137  8cb9 201380             	jsr evalint
   138  8cbc 80d2               	bra fnum
   139                          
   140                          ; [#]n at A5 -> D3 = the index of file n, which must be open (else Bad file number), and
   141                          ; D2.L = its mode (1 INPUT, 2 OUTPUT)
   142                          fileno:
   143  8cbe 20ab8c             	jsr fi_hashn
   144                          	; fall into fmode
   145                          
   146                          ; file index D3 -> D2.L = its mode (1 INPUT, 2 OUTPUT); Bad file number if it isn't open.
   147                          ; Keeps all but D2
   148                          fmode:
   149  8cc1 a9e007             	lda #D_FREF
   150  8cc4 20738c             	jsr fi_at
   151  8cc7 f0dc               	beq fi_bn
   152  8cc9 a9e807             	lda #D_FMODE
   153  8ccc 20738c             	jsr fi_at
   154  8ccf 290300             	and #3
   155  8cd2 8508               	sta d2
   156  8cd4 640a               	stz d2+2
   157  8cd6 60                 	rts
   158                          
   159                          ; the "#n," of PRINT # and WRITE # at A5: D_FOUT = n (a file open for output, else Bad file
   160                          ; number / Bad file mode). No # there: D_FOUT = 0 (the screen)
   161                          pfile:
   162  8cd7 a0f807e220a90097...	+CLRDB D_FOUT
   163  8ce2 20b60f             	jsr peek
   164  8ce5 c92300             	cmp #'#'
   165  8ce8 d023               	bne @r
   166  8cea 20be8c             	jsr fileno
   167  8ced a508               	lda d2
   168  8cef c90200             	cmp #2
   169  8cf2 d01a               	bne fi_bm
   170  8cf4 a50c               	lda d3
   171  8cf6 1a                 	inc
   172  8cf7 a0f807e2209738c2...	+STDB D_FOUT
   173  8d00 20df8d             	jsr stmtend			; a comma, or nothing (PRINT #1: a new line)
   174  8d03 f008               	beq @r
   175  8d05 a92c00850020c70f   	+EXPECT ','
   176                          @r:
   177  8d0d 60                 	rts
   178                          fi_bm:
   179  8d0e a922004cc91c       	+ERROR E_BM
   180                          
   181                          ; the column the output is at (D_FOUT's file, or the screen's cursor) -> D0.L. Keeps the rest
   182                          outcol:
   183  8d14 a0f807b73829ff00   	+LDDB D_FOUT
   184  8d1c f009               	beq @s
   185  8d1e 18                 	clc
   186  8d1f 69ef07             	adc #D_FCOL-1
   187  8d22 a8                 	tay
   188  8d23 b738               	lda [a6],y
   189  8d25 8004               	bra @r
   190                          @s:
   191  8d27 af14fc1b           	lda IO_CON_CURSORH
   192                          @r:
   193  8d2b 29ff00             	and #$00ff
   194  8d2e 8500               	sta d0
   195  8d30 6402               	stz d0+2
   196  8d32 60                 	rts
   197                          
   198                          ; is the word at X (code bank, upper case, zero terminated) next at A5 (after spaces), as a
   199                          ; whole word? If so A5 goes past it and Z is set, else Z is clear. For AS, OUTPUT and
   200                          ; APPEND, which aren't keywords. Keeps D1-D7/A0-A4
   201                          isword:
   202  8d33 da                 	phx
   203  8d34 20b60f             	jsr peek
   204  8d37 fa                 	plx
   205  8d38 a00000             	ldy #0
   206                          @l:
   207  8d3b bd0000             	lda+2 0,x
   208  8d3e 29ff00             	and #$00ff
   209  8d41 f00f               	beq @e
   210  8d43 8540               	sta t0
   211  8d45 b734               	lda [a5],y
   212  8d47 29ff00             	and #$00ff
   213  8d4a c540               	cmp t0
   214  8d4c d02b               	bne @no
   215  8d4e e8                 	inx
   216  8d4f c8                 	iny
   217  8d50 80e9               	bra @l
   218                          @e:
   219  8d52 b734               	lda [a5],y			; it mustn't go on as a longer name
   220  8d54 29ff00             	and #$00ff
   221  8d57 201b10             	jsr cr_islab
   222  8d5a 901d               	bcc @no
   223  8d5c c92400             	cmp #'$'
   224  8d5f f018               	beq @no
   225  8d61 c92500             	cmp #'%'
   226  8d64 f013               	beq @no
   227  8d66 c92600             	cmp #'&'
   228  8d69 f00e               	beq @no
   229  8d6b 98                 	tya
   230  8d6c 18                 	clc
   231  8d6d 6534               	adc a5
   232  8d6f 8534               	sta a5
   233  8d71 9002               	bcc +
   234  8d73 e636               	inc a5+2
   235  8d75 a90000             +	lda #0
   236  8d78 60                 	rts
   237                          @no:
   238  8d79 a90100             	lda #1
   239  8d7c 60                 	rts
   240                          
   241                          w_as:
   242  8d7d 415300             	!tx "AS",0
   243                          w_output:
   244  8d80 4f555450555400     	!tx "OUTPUT",0
   245                          w_append:
   246  8d87 415050454e4400     	!tx "APPEND",0
   247                          
   248                          ; a string expression at A5 -> a counted path (up to 64 characters, else Bad file name) at
   249                          ; A1 (65 bytes). Keeps A1
   250                          getpath:
   251  8d8e d426d424           	+PUSH32 a1
   252  8d92 200280             	jsr evalstr
   253  8d95 688524688526       	+POP32 a1
   254  8d9b a08800b7388500c8...	+LDD32 D_VA+8, d0
   255  8da8 a502               	lda d0+2
   256  8daa d02d               	bne @nm
   257  8dac a500               	lda d0
   258  8dae c94100             	cmp #65
   259  8db1 b026               	bcs @nm
   260  8db3 a08400b7388520c8...	+LDD32 D_VA+4, a0
   261  8dc0 a600               	ldx d0
   262  8dc2 a00000             	ldy #0
   263  8dc5 e220               	+A8
   264  8dc7 a500               	lda d0
   265  8dc9 8724               	sta [a1]
   266  8dcb 8a                 	txa
   267  8dcc f008               	beq @r
   268                          @l:
   269  8dce b720               	lda [a0],y
   270  8dd0 c8                 	iny
   271  8dd1 9724               	sta [a1],y
   272  8dd3 ca                 	dex
   273  8dd4 d0f8               	bne @l
   274                          @r:
   275  8dd6 c220               	+A16
   276  8dd8 60                 	rts
   277                          @nm:
   278  8dd9 a928004cc91c       	+ERROR E_NM
   279                          
   280                          ; at the end of a statement (nothing, : or ELSE)? Z set if so. D0 = A = the next character
   281                          stmtend:
   282  8ddf 20b60f             	jsr peek
   283  8de2 f008               	beq @r
   284  8de4 c93a00             	cmp #':'
   285  8de7 f003               	beq @r
   286  8de9 c9a200             	cmp #TK_ELSE
   287                          @r:
   288  8dec 60                 	rts
   289                          
   290                          ; MLI call A with a 2 parameter table: +1 the ref_num of file index D3, +2 a 3 byte value
   291                          ; D1 -> D1.L = that value after the call (GET_MARK, SET_MARK, GET_EOF, SET_EOF), D0.B = the
   292                          ; ProDOS error, Z set if none. Keeps all but D0-D1
   293                          fcall2:
   294  8ded 48                 	pha
   295  8dee a90200             	lda #2
   296  8df1 20848c             	jsr fi_pref
   297  8df4 8f000f00           	sta+3 FT
   298  8df8 a504               	lda d1
   299  8dfa 8f020f00           	sta+3 FT+2
   300  8dfe a505               	lda d1+1
   301  8e00 8f030f00           	sta+3 FT+3
   302  8e04 68                 	pla
   303  8e05 20e78b             	jsr mli
   304  8e08 af020f00           	lda+3 FT+2
   305  8e0c 8504               	sta d1
   306  8e0e af040f00           	lda+3 FT+4
   307  8e12 29ff00             	and #$00ff
   308  8e15 8506               	sta d1+2
   309  8e17 a500               	lda d0
   310  8e19 60                 	rts
   311                          
   312                          ; CREATE the path at A1 (counted) with file type D1.B and storage type D2.B ($01 a file, $0D
   313                          ; a directory), access $C3, dated now -> D0.B = the ProDOS error, Z set if none. Keeps all
   314                          ; but D0
   315                          create:
   316  8e1a a90700             	lda #7
   317  8e1d 8f000f00           	sta+3 FT
   318  8e21 a20100             	ldx #1
   319  8e24 20238c             	jsr put24
   320  8e27 a504               	lda d1
   321  8e29 eb                 	xba
   322  8e2a 2900ff             	and #$ff00
   323  8e2d 09c300             	ora #$c3
   324  8e30 8f040f00           	sta+3 FT+4			; +4 access, +5 file_type
   325  8e34 a90000             	lda #0
   326  8e37 8f060f00           	sta+3 FT+6			; aux_type
   327  8e3b 8f0a0f00           	sta+3 FT+10
   328  8e3f 8f0b0f00           	sta+3 FT+11			; the dates
   329  8e43 a508               	lda d2
   330  8e45 29ff00             	and #$00ff
   331  8e48 8f080f00           	sta+3 FT+8			; storage_type, +9 0
   332  8e4c a9c000             	lda #$c0
   333  8e4f 4ce78b             	jmp mli
   334                          
   335                          ; close file index D3 (if it's open) -> D0.B = the ProDOS error, Z set if none. The number
   336                          ; is free afterwards even if the CLOSE failed. Keeps all but D0
   337                          closef:
   338  8e52 6400               	stz d0
   339  8e54 6402               	stz d0+2
   340  8e56 a9e807             	lda #D_FMODE
   341  8e59 20738c             	jsr fi_at
   342  8e5c a90000             	lda #0
   343  8e5f 207d8c             	jsr fi_st
   344  8e62 a9e007             	lda #D_FREF
   345  8e65 20738c             	jsr fi_at
   346  8e68 f016               	beq @r
   347  8e6a 48                 	pha
   348  8e6b a90000             	lda #0
   349  8e6e 207d8c             	jsr fi_st
   350  8e71 68                 	pla
   351  8e72 eb                 	xba
   352  8e73 090100             	ora #1
   353  8e76 8f000f00           	sta+3 FT
   354  8e7a a9cc00             	lda #$cc
   355  8e7d 20e78b             	jsr mli
   356                          @r:
   357  8e80 a500               	lda d0
   358  8e82 60                 	rts
   359                          
   360                          ; close every file (RUN, NEW, CLEAR, END, LOMEM, editing the program); errors are ignored.
   361                          ; Keeps all registers
   362                          closeall:
   363  8e83 d402d400           	+PUSH32 d0
   364  8e87 d40ed40c           	+PUSH32 d3
   365  8e8b a0f807e220a90097...	+CLRDB D_FOUT
   366  8e96 a90700             	lda #7
   367  8e99 850c               	sta d3
   368  8e9b 640e               	stz d3+2
   369                          @l:
   370  8e9d 20528e             	jsr closef
   371  8ea0 c60c               	dec d3
   372  8ea2 10f9               	bpl @l
   373  8ea4 68850c68850e       	+POP32 d3
   374  8eaa 688500688502       	+POP32 d0
   375  8eb0 60                 	rts
   376                          
   377                          ; write D2.L bytes at A0 to file index D3 (open for output), counting its column (a CR
   378                          ; makes it 0; it stops at 255). ProDOS errors are BASIC errors. Keeps all but D0
   379                          fwrite:
   380  8eb1 d40ad408           	+PUSH32 d2
   381  8eb5 d412d410           	+PUSH32 d4
   382  8eb9 d422d420           	+PUSH32 a0
   383                          @l:
   384  8ebd a508               	lda d2
   385  8ebf 050a               	ora d2+2
   386  8ec1 f07c               	beq @x
   387  8ec3 a50a               	lda d2+2			; at most 32K at a time
   388  8ec5 d007               	bne @big
   389  8ec7 a508               	lda d2
   390  8ec9 c90180             	cmp #$8001
   391  8ecc 9003               	bcc @c
   392                          @big:
   393  8ece a90080             	lda #$8000
   394                          @c:
   395  8ed1 8510               	sta d4
   396  8ed3 8f050f00           	sta+3 FT+5
   397  8ed7 a90400             	lda #4
   398  8eda 20848c             	jsr fi_pref
   399  8edd 8f000f00           	sta+3 FT
   400  8ee1 a520               	lda a0
   401  8ee3 8f020f00           	sta+3 FT+2
   402  8ee7 a521               	lda a0+1
   403  8ee9 8f030f00           	sta+3 FT+3
   404  8eed a9cb00             	lda #$cb
   405  8ef0 20e78b             	jsr mli
   406  8ef3 f003               	beq @ok
   407  8ef5 4c308c             	jmp ferr
   408                          @ok:
   409  8ef8 a9f007             	lda #D_FCOL			; the column
   410  8efb 20738c             	jsr fi_at
   411  8efe 5a                 	phy
   412  8eff 8540               	sta t0
   413  8f01 a00000             	ldy #0
   414                          @cl:
   415  8f04 b720               	lda [a0],y
   416  8f06 29ff00             	and #$00ff
   417  8f09 c90d00             	cmp #13
   418  8f0c d004               	bne @cn
   419  8f0e 6440               	stz t0
   420  8f10 8009               	bra @ce
   421                          @cn:
   422  8f12 a540               	lda t0
   423  8f14 c9ff00             	cmp #$ff
   424  8f17 f002               	beq @ce
   425  8f19 e640               	inc t0
   426                          @ce:
   427  8f1b c8                 	iny
   428  8f1c c410               	cpy d4
   429  8f1e d0e4               	bne @cl
   430  8f20 7a                 	ply
   431  8f21 a540               	lda t0
   432  8f23 207d8c             	jsr fi_st
   433  8f26 18                 	clc
   434  8f27 a520               	lda a0
   435  8f29 6510               	adc d4
   436  8f2b 8520               	sta a0
   437  8f2d 9002               	bcc +
   438  8f2f e622               	inc a0+2
   439  8f31 38                 +	sec
   440  8f32 a508               	lda d2
   441  8f34 e510               	sbc d4
   442  8f36 8508               	sta d2
   443  8f38 b083               	bcs @l
   444  8f3a c60a               	dec d2+2
   445  8f3c 827eff             	brl @l
   446                          @x:
   447  8f3f 688520688522       	+POP32 a0
   448  8f45 688510688512       	+POP32 d4
   449  8f4b 68850868850a       	+POP32 d2
   450  8f51 60                 	rts
   451                          
   452                          ; go back D0.L bytes in file index D3 (INPUT # read further than it used), and forget the
   453                          ; CR at the end of the last line (D_FMODE bit 7) -> D0.B = the ProDOS error, Z set if none.
   454                          ; Keeps all but D0-D1
   455                          fback:
   456  8f52 d402d400           	+PUSH32 d0
   457  8f56 a9cf00             	lda #$cf			; GET_MARK
   458  8f59 20ed8d             	jsr fcall2
   459  8f5c d018               	bne @r
   460  8f5e 38                 	sec
   461  8f5f a504               	lda d1
   462  8f61 e301               	sbc 1,s
   463  8f63 8504               	sta d1
   464  8f65 a506               	lda d1+2
   465  8f67 e303               	sbc 3,s
   466  8f69 8506               	sta d1+2
   467  8f6b a9ce00             	lda #$ce			; SET_MARK
   468  8f6e 20ed8d             	jsr fcall2
   469  8f71 d003               	bne @r
   470  8f73 207b8f             	jsr fi_nocr
   471                          @r:
   472  8f76 68                 	pla
   473  8f77 68                 	pla
   474  8f78 a500               	lda d0
   475  8f7a 60                 	rts
   476                          
   477                          ; clear D_FMODE bit 7 of file index D3
   478                          fi_nocr:
   479  8f7b a9e807             	lda #D_FMODE
   480  8f7e 20738c             	jsr fi_at
   481  8f81 297f00             	and #$7f
   482  8f84 4c7d8c             	jmp fi_st
   483                          
   484                          ; read the next line of file index D3 (open for INPUT: NEWLINE stops a READ at a CR) into a
   485                          ; temporary string -> A0 = the text (a zero after it), D1.L = its length, D2.L = how many
   486                          ; bytes ended it (1: a CR or a LF; 0: the end of the file). Carry set (D1 = 0) if the file
   487                          ; was already at its end. A LF right after a CR is skipped (D_FMODE bit 7 says the last line
   488                          ; ended with a CR); if a READ went past a LF, the mark goes back to just after it. Lines
   489                          ; can be up to 65535 characters (else String too long). Keeps D3-D7/A1-A4
   490                          ;   D4 the bytes in the buffer, D5 its size, D6 the bytes read, D7 the request, A4 the buffer
   491                          frdline:
   492  8f87 d412d410           	+PUSH32 d4
   493  8f8b d416d414           	+PUSH32 d5
   494  8f8f d41ad418           	+PUSH32 d6
   495  8f93 d41ed41c           	+PUSH32 d7
   496  8f97 d426d424           	+PUSH32 a1
   497  8f9b d432d430           	+PUSH32 a4
   498  8f9f a90001             	lda #256
   499  8fa2 8514               	sta d5
   500  8fa4 6416               	stz d5+2
   501  8fa6 1a                 	inc
   502  8fa7 8500               	sta d0
   503  8fa9 6402               	stz d0+2
   504  8fab 205f7b             	jsr talloc
   505  8fae a5208530a5228532   	+MOV32 a0, a4
   506  8fb6 6410               	stz d4
   507  8fb8 6412               	stz d4+2
   508  8fba 641a               	stz d6+2
   509  8fbc 641e               	stz d7+2
   510                          @rd:
   511  8fbe a90400             	lda #4
   512  8fc1 20848c             	jsr fi_pref
   513  8fc4 8f000f00           	sta+3 FT
   514  8fc8 18                 	clc
   515  8fc9 a530               	lda a4
   516  8fcb 6510               	adc d4
   517  8fcd 8f020f00           	sta+3 FT+2
   518  8fd1 a532               	lda a4+2
   519  8fd3 690000             	adc #0
   520  8fd6 e220               	+A8
   521  8fd8 8f040f00           	sta+3 FT+4
   522  8fdc c220               	+A16
   523  8fde 38                 	sec
   524  8fdf a514               	lda d5
   525  8fe1 e510               	sbc d4
   526  8fe3 851c               	sta d7				; the request
   527  8fe5 8f050f00           	sta+3 FT+5
   528  8fe9 a9ca00             	lda #$ca
   529  8fec 20e78b             	jsr mli
   530  8fef f01c               	beq @got
   531  8ff1 c94c00             	cmp #$4c
   532  8ff4 f003               	beq @eof
   533  8ff6 4c308c             	jmp ferr
   534                          @eof:
   535  8ff9 6408               	stz d2				; the end of the file
   536  8ffb 640a               	stz d2+2
   537  8ffd a510               	lda d4
   538  8fff f003               	beq +
   539  9001 820c01             	brl @fin
   540  9004 6404               +	stz d1				; nothing at all
   541  9006 6406               	stz d1+2
   542  9008 203491             	jsr fi_pop
   543  900b 38                 	sec
   544  900c 60                 	rts
   545                          @got:
   546  900d af070f00           	lda+3 FT+7
   547  9011 8518               	sta d6				; the bytes read
   548  9013 a9e807             	lda #D_FMODE
   549  9016 20738c             	jsr fi_at
   550  9019 898000             	bit #$80
   551  901c f037               	beq @nsk
   552  901e 207b8f             	jsr fi_nocr
   553  9021 a730               	lda [a4]
   554  9023 29ff00             	and #$00ff
   555  9026 c90a00             	cmp #10				; the LF of a CR LF: drop it
   556  9029 d02a               	bne @nsk
   557  902b c618               	dec d6
   558  902d c61c               	dec d7
   559  902f a5308524a5328526   	+MOV32 a4, a1
   560  9037 a5308520a5328522   	+MOV32 a4, a0
   561  903f e620d002e622       	+INC32 a0
   562  9045 a518               	lda d6
   563  9047 8500               	sta d0
   564  9049 6402               	stz d0+2
   565  904b 209f7b             	jsr copyb
   566  904e a518               	lda d6
   567  9050 d003               	bne @nsk
   568  9052 8269ff             	brl @rd
   569                          @nsk:
   570  9055 18                 	clc				; a LF in what was read?
   571  9056 a530               	lda a4
   572  9058 6510               	adc d4
   573  905a 8520               	sta a0
   574  905c a532               	lda a4+2
   575  905e 690000             	adc #0
   576  9061 8522               	sta a0+2
   577  9063 a00000             	ldy #0
   578                          @lf:
   579  9066 c418               	cpy d6
   580  9068 b029               	bcs @nolf
   581  906a b720               	lda [a0],y
   582  906c 29ff00             	and #$00ff
   583  906f c90a00             	cmp #10
   584  9072 f003               	beq @islf
   585  9074 c8                 	iny
   586  9075 80ef               	bra @lf
   587                          @islf:
   588  9077 98                 	tya				; the line ends there
   589  9078 18                 	clc
   590  9079 6510               	adc d4
   591  907b 8510               	sta d4
   592  907d 8440               	sty t0
   593  907f a518               	lda d6
   594  9081 38                 	sec
   595  9082 e540               	sbc t0
   596  9084 3a                 	dec				; the bytes read after the LF: go back
   597  9085 f02f               	beq @one
   598  9087 8500               	sta d0
   599  9089 6402               	stz d0+2
   600  908b 20528f             	jsr fback
   601  908e f026               	beq @one
   602  9090 4c308c             	jmp ferr
   603                          @nolf:
   604  9093 a518               	lda d6
   605  9095 f075               	beq @short
   606  9097 a418               	ldy d6
   607  9099 88                 	dey
   608  909a b720               	lda [a0],y
   609  909c 29ff00             	and #$00ff
   610  909f c90d00             	cmp #13
   611  90a2 d01b               	bne @nocr
   612  90a4 98                 	tya				; a CR (the NEWLINE stop)
   613  90a5 18                 	clc
   614  90a6 6510               	adc d4
   615  90a8 8510               	sta d4
   616  90aa a9e807             	lda #D_FMODE
   617  90ad 20738c             	jsr fi_at
   618  90b0 098000             	ora #$80
   619  90b3 207d8c             	jsr fi_st
   620                          @one:
   621  90b6 a90100             	lda #1
   622  90b9 8508               	sta d2
   623  90bb 640a               	stz d2+2
   624  90bd 8051               	bra @fin
   625                          @nocr:
   626  90bf a510               	lda d4
   627  90c1 18                 	clc
   628  90c2 6518               	adc d6
   629  90c4 8510               	sta d4
   630  90c6 a518               	lda d6
   631  90c8 c51c               	cmp d7
   632  90ca 9040               	bcc @short			; less than asked for: the end of the file
   633  90cc a514               	lda d5				; the buffer is full: twice the size
   634  90ce c9ffff             	cmp #$ffff
   635  90d1 b05b               	bcs @ls
   636  90d3 0a                 	asl
   637  90d4 9003               	bcc +
   638  90d6 a9ffff             	lda #$ffff
   639  90d9 8514               +	sta d5
   640  90db 8500               	sta d0
   641  90dd 6402               	stz d0+2
   642  90df e600d002e602       	+INC32 d0
   643  90e5 205f7b             	jsr talloc
   644  90e8 a5208524a5228526   	+MOV32 a0, a1
   645  90f0 a5308520a5328522   	+MOV32 a4, a0
   646  90f8 a5248530a5268532   	+MOV32 a1, a4
   647  9100 a510               	lda d4
   648  9102 8500               	sta d0
   649  9104 6402               	stz d0+2
   650  9106 209f7b             	jsr copyb
   651  9109 82b2fe             	brl @rd
   652                          @short:
   653  910c 6408               	stz d2
   654  910e 640a               	stz d2+2
   655                          @fin:
   656  9110 a410               	ldy d4
   657  9112 a90000             	lda #0
   658  9115 e220               	+A8
   659  9117 9730               	sta [a4],y
   660  9119 c220               	+A16
   661  911b a5308520a5328522   	+MOV32 a4, a0
   662  9123 a510               	lda d4
   663  9125 8504               	sta d1
   664  9127 6406               	stz d1+2
   665  9129 203491             	jsr fi_pop
   666  912c 18                 	clc
   667  912d 60                 	rts
   668                          @ls:
   669  912e a90c004cc91c       	+ERROR E_LS
   670                          
   671                          ; frdline's end: pull what it kept (the return address is under them)
   672                          fi_pop:
   673  9134 fa                 	plx				; (this routine's return address)
   674  9135 688530688532       	+POP32 a4
   675  913b 688524688526       	+POP32 a1
   676  9141 68851c68851e       	+POP32 d7
   677  9147 68851868851a       	+POP32 d6
   678  914d 688514688516       	+POP32 d5
   679  9153 688510688512       	+POP32 d4
   680  9159 da                 	phx
   681  915a 60                 	rts
   682                          
   683                          ; S -> A1 (bank 0): the space a statement just took on the stack (tsc, sbc, tcs)
   684                          fi_sa1:
   685  915b 3b                 	tsc
   686  915c 1a                 	inc
   687  915d 1a                 	inc
   688  915e 1a                 	inc				; (above this call's return address)
   689  915f 8524               	sta a1
   690  9161 6426               	stz a1+2
   691  9163 60                 	rts
   692                          
   693                          fi_sn:
   694  9164 a900004cc91c       	+ERROR E_SN
   695                          fi_ao:
   696  916a a923004cc91c       	+ERROR E_AO
   697                          
   698                          ; OPEN path$ FOR INPUT|OUTPUT|APPEND AS [#]n
   699                          ;   INPUT: the file must be there. OUTPUT: made if it isn't (TXT), emptied if it is.
   700                          ;   APPEND: made if it isn't, written at its end
   701                          st_open:
   702  9170 3b                 	tsc				; 66 bytes: the path
   703  9171 38                 	sec
   704  9172 e94200             	sbc #66
   705  9175 1b                 	tcs
   706  9176 205b91             	jsr fi_sa1
   707  9179 208e8d             	jsr getpath
   708  917c a98100850020c70f   	+EXPECT TK_FOR
   709  9184 a90100             	lda #1				; the mode: 1 INPUT, 2 OUTPUT, 3 APPEND
   710  9187 8510               	sta d4
   711  9189 6412               	stz d4+2
   712  918b 20b60f             	jsr peek
   713  918e c98400             	cmp #TK_INPUT
   714  9191 d008               	bne @o
   715  9193 e634d002e636       	+INC32 a5
   716  9199 8014               	bra @as
   717                          @o:
   718  919b e610               	inc d4
   719  919d a2808d             	ldx #w_output
   720  91a0 20338d             	jsr isword
   721  91a3 f00a               	beq @as
   722  91a5 e610               	inc d4
   723  91a7 a2878d             	ldx #w_append
   724  91aa 20338d             	jsr isword
   725  91ad d0b5               	bne fi_sn
   726                          @as:
   727  91af a27d8d             	ldx #w_as
   728  91b2 20338d             	jsr isword
   729  91b5 d0ad               	bne fi_sn
   730  91b7 d410               	pei (d4)
   731  91b9 20ab8c             	jsr fi_hashn
   732  91bc 68                 	pla
   733  91bd 8510               	sta d4
   734  91bf a9e007             	lda #D_FREF
   735  91c2 20738c             	jsr fi_at
   736  91c5 d0a3               	bne fi_ao
   737  91c7 205b91             	jsr fi_sa1
   738  91ca a510               	lda d4
   739  91cc c90100             	cmp #1
   740  91cf f017               	beq @open
   741  91d1 a90400             	lda #$04			; OUTPUT, APPEND: make it if it isn't there (TXT)
   742  91d4 8504               	sta d1
   743  91d6 a90100             	lda #$01
   744  91d9 8508               	sta d2
   745  91db 201a8e             	jsr create
   746  91de f008               	beq @open
   747  91e0 c94700             	cmp #$47			; (it's there already)
   748  91e3 f003               	beq @open
   749  91e5 4c308c             	jmp ferr
   750                          @open:
   751  91e8 a90300             	lda #3
   752  91eb 8f000f00           	sta+3 FT
   753  91ef a20100             	ldx #1
   754  91f2 20238c             	jsr put24			; +1 the path
   755  91f5 a90000             	lda #0
   756  91f8 8f030f00           	sta+3 FT+3
   757  91fc a50c               	lda d3				; +4 the I/O buffer
   758  91fe 0a                 	asl
   759  91ff 0a                 	asl
   760  9200 698017             	adc #(MLI_FBUFS >> 8) & $ffff
   761  9203 8f050f00           	sta+3 FT+5
   762  9207 a9c800             	lda #$c8
   763  920a 20e78b             	jsr mli
   764  920d f003               	beq +
   765  920f 4c308c             	jmp ferr
   766  9212 af070f00           +	lda+3 FT+7			; +7 the ref_num
   767  9216 29ff00             	and #$00ff
   768  9219 8514               	sta d5
   769  921b a9e007             	lda #D_FREF
   770  921e 20738c             	jsr fi_at
   771  9221 a514               	lda d5
   772  9223 207d8c             	jsr fi_st
   773  9226 a9f007             	lda #D_FCOL
   774  9229 20738c             	jsr fi_at
   775  922c a90000             	lda #0
   776  922f 207d8c             	jsr fi_st
   777  9232 a9e807             	lda #D_FMODE
   778  9235 20738c             	jsr fi_at
   779  9238 a510               	lda d4
   780  923a c90100             	cmp #1
   781  923d f026               	beq @in
   782  923f a90200             	lda #2
   783  9242 207d8c             	jsr fi_st
   784  9245 6404               	stz d1
   785  9247 6406               	stz d1+2
   786  9249 a9d000             	lda #$d0			; OUTPUT: SET_EOF 0
   787  924c a610               	ldx d4
   788  924e e00200             	cpx #2
   789  9251 f00b               	beq @set
   790  9253 a9d100             	lda #$d1			; APPEND: GET_EOF, then SET_MARK there
   791  9256 20ed8d             	jsr fcall2
   792  9259 d02d               	bne @cerr
   793  925b a9ce00             	lda #$ce
   794                          @set:
   795  925e 20ed8d             	jsr fcall2
   796  9261 d025               	bne @cerr
   797  9263 801c               	bra @done
   798                          @in:
   799  9265 207d8c             	jsr fi_st			; INPUT: NEWLINE on, at a CR
   800  9268 a90300             	lda #3
   801  926b 20848c             	jsr fi_pref
   802  926e 8f000f00           	sta+3 FT
   803  9272 a9ff0d             	lda #$0dff
   804  9275 8f020f00           	sta+3 FT+2
   805  9279 a9c900             	lda #$c9
   806  927c 20e78b             	jsr mli
   807  927f d007               	bne @cerr
   808                          @done:
   809  9281 3b                 	tsc
   810  9282 18                 	clc
   811  9283 694200             	adc #66
   812  9286 1b                 	tcs
   813  9287 60                 	rts
   814                          @cerr:
   815  9288 d400               	pei (d0)			; close it again
   816  928a 20528e             	jsr closef
   817  928d 68                 	pla
   818  928e 8500               	sta d0
   819  9290 4c308c             	jmp ferr
   820                          
   821                          ; CLOSE [[#]n [, [#]n ...]]: no numbers, every file. Closing a number that isn't open is
   822                          ; nothing
   823                          st_close:
   824  9293 20df8d             	jsr stmtend
   825  9296 f01b               	beq @all
   826                          @l:
   827  9298 20ab8c             	jsr fi_hashn
   828  929b 20528e             	jsr closef
   829  929e f003               	beq +
   830  92a0 4c308c             	jmp ferr
   831  92a3 20b60f             +	jsr peek
   832  92a6 c92c00             	cmp #','
   833  92a9 d029               	bne @r
   834  92ab e634d002e636       	+INC32 a5
   835  92b1 80e5               	bra @l
   836                          @all:
   837  92b3 6410               	stz d4				; the first error
   838  92b5 a90700             	lda #7
   839  92b8 850c               	sta d3
   840  92ba 640e               	stz d3+2
   841                          @a:
   842  92bc 20528e             	jsr closef
   843  92bf f006               	beq @an
   844  92c1 a610               	ldx d4
   845  92c3 d002               	bne @an
   846  92c5 8510               	sta d4
   847                          @an:
   848  92c7 c60c               	dec d3
   849  92c9 10f1               	bpl @a
   850  92cb a510               	lda d4
   851  92cd f005               	beq @r
   852  92cf 8500               	sta d0
   853  92d1 4c308c             	jmp ferr
   854                          @r:
   855  92d4 60                 	rts
   856                          
   857                          ; WRITE [#n,] items: strings in quotes, numbers without spaces, commas between them, then
   858                          ; a CR (to file n, or the screen)
   859                          st_write:
   860  92d5 20d78c             	jsr pfile
   861                          @l:
   862  92d8 20df8d             	jsr stmtend
   863  92db f059               	beq @end
   864  92dd 206c2f             	jsr evalp
   865  92e0 a08000b738         	+LDD D_VA
   866  92e5 c90300             	cmp #T_STR
   867  92e8 d02b               	bne @num
   868  92ea a92200             	lda #'"'
   869  92ed 20040e             	jsr cr_putca
   870  92f0 a08400b7388520c8...	+LDD32 D_VA+4, a0
   871  92fd a08800b7388504c8...	+LDD32 D_VA+8, d1
   872  930a 20930e             	jsr putn
   873  930d a92200             	lda #'"'
   874  9310 20040e             	jsr cr_putca
   875  9313 8006               	bra @sep
   876                          @num:
   877  9315 20f577             	jsr numtext
   878  9318 20480e             	jsr puts
   879                          @sep:
   880  931b 20b60f             	jsr peek
   881  931e c92c00             	cmp #','
   882  9321 f005               	beq @c
   883  9323 c93b00             	cmp #';'
   884  9326 d00e               	bne @end
   885                          @c:
   886  9328 e634d002e636       	+INC32 a5
   887  932e a92c00             	lda #','
   888  9331 20040e             	jsr cr_putca
   889  9334 80a2               	bra @l
   890                          @end:
   891  9336 20fc0d             	jsr crlf
   892  9339 a0f807e220a90097...	+CLRDB D_FOUT
   893  9344 60                 	rts
   894                          
   895                          ; [#]n of INPUT #/LINE INPUT # -> D3: a file open for INPUT (else Bad file mode), then the
   896                          ; comma
   897                          fi_infile:
   898  9345 20be8c             	jsr fileno
   899  9348 a508               	lda d2
   900  934a c90100             	cmp #1
   901  934d f003               	beq +
   902  934f 4c0e8d             	jmp fi_bm
   903  9352 a92c00850020c70f   +	+EXPECT ','
   904  935a 60                 	rts
   905                          
   906                          fi_ie:
   907  935b a927004cc91c       	+ERROR E_IE
   908                          
   909                          ; INPUT #n, var [, var ...]: fields as INPUT reads them (a quoted string, or text up to a
   910                          ; comma), from as many lines as it takes: a field that ends a line without a comma after
   911                          ; it makes the next one start on a new line, and empty lines are skipped there. An empty
   912                          ; field is "" or 0; one that isn't a number for a numeric variable is a Type mismatch.
   913                          ; What's left of the last line is read by the next INPUT # (the file goes back to it)
   914                          ;   on the stack: 1,s where it is in the line (0: no line yet), 5,s the line's end,
   915                          ;   9,s the bytes that ended it, 13,s the index
   916                          st_finput:
   917  9361 204593             	jsr fi_infile
   918  9364 d40e               	pei (d3+2)
   919  9366 d40c               	pei (d3)
   920  9368 a20600             	ldx #6
   921  936b f40000             -	pea 0
   922  936e ca                 	dex
   923  936f d0fa               	bne -
   924                          @var:
   925  9371 204539             	jsr target			; -> A1, D7
   926  9374 a301               	lda 1,s
   927  9376 0303               	ora 3,s
   928  9378 f01d               	beq @rl
   929  937a 204b94             	jsr fi_posa0
   930  937d 20b610             	jsr peeka0
   931  9380 d04b               	bne @fld
   932  9382 204b94             	jsr fi_posa0			; the end of the line: after a comma, an empty field
   933  9385 a520d002c622c620   	+DEC32 a0
   934  938d a72029ff00         	+GETC a0
   935  9392 c92c00             	cmp #','
   936  9395 f036               	beq @fld
   937                          @rl:
   938  9397 a30d               	lda 13,s
   939  9399 850c               	sta d3
   940  939b a30f               	lda 15,s
   941  939d 850e               	sta d3+2
   942  939f 20878f             	jsr frdline			; (keeps A1, D7)
   943  93a2 b0b7               	bcs fi_ie
   944  93a4 a520               	lda a0
   945  93a6 8301               	sta 1,s
   946  93a8 a522               	lda a0+2
   947  93aa 8303               	sta 3,s
   948  93ac 18a52065048520a5...	+ADD32 d1, a0
   949  93b9 a520               	lda a0
   950  93bb 8305               	sta 5,s
   951  93bd a522               	lda a0+2
   952  93bf 8307               	sta 7,s
   953  93c1 a508               	lda d2
   954  93c3 8309               	sta 9,s
   955  93c5 204b94             	jsr fi_posa0
   956  93c8 20b610             	jsr peeka0
   957  93cb f0ca               	beq @rl				; an empty line
   958                          @fld:
   959  93cd 204b94             	jsr fi_posa0
   960  93d0 203f31             	jsr field			; -> A0, D1, A3 after it
   961  93d3 a52c               	lda a3
   962  93d5 8301               	sta 1,s
   963  93d7 a52e               	lda a3+2
   964  93d9 8303               	sta 3,s
   965  93db a51c               	lda d7
   966  93dd c90400             	cmp #K_STR
   967  93e0 f00f               	beq @val
   968  93e2 a504               	lda d1
   969  93e4 0506               	ora d1+2
   970  93e6 d009               	bne @val
   971  93e8 6400               	stz d0				; an empty field: 0
   972  93ea 6402               	stz d0+2
   973  93ec 20aa80             	jsr setint
   974  93ef 8005               	bra @set
   975                          @val:
   976  93f1 20ea30             	jsr io_val
   977  93f4 d04f               	bne @tm
   978                          @set:
   979  93f6 20e03a             	jsr assign
   980  93f9 20b60f             	jsr peek
   981  93fc c92c00             	cmp #','
   982  93ff d009               	bne @done
   983  9401 e634d002e636       	+INC32 a5
   984  9407 8267ff             	brl @var
   985                          @done:
   986  940a a301               	lda 1,s				; anything left on the line? the file goes back to it
   987  940c 0303               	ora 3,s
   988  940e f02e               	beq @x
   989  9410 204b94             	jsr fi_posa0
   990  9413 20b610             	jsr peeka0
   991  9416 f026               	beq @x
   992  9418 38                 	sec
   993  9419 a305               	lda 5,s
   994  941b e301               	sbc 1,s
   995  941d 8500               	sta d0
   996  941f a307               	lda 7,s
   997  9421 e303               	sbc 3,s
   998  9423 8502               	sta d0+2
   999  9425 18                 	clc
  1000  9426 a500               	lda d0
  1001  9428 6309               	adc 9,s
  1002  942a 8500               	sta d0
  1003  942c 9002               	bcc +
  1004  942e e602               	inc d0+2
  1005  9430 a30d               +	lda 13,s
  1006  9432 850c               	sta d3
  1007  9434 640e               	stz d3+2
  1008  9436 20528f             	jsr fback
  1009  9439 f003               	beq @x
  1010  943b 4c308c             	jmp ferr
  1011                          @x:
  1012  943e 3b                 	tsc
  1013  943f 18                 	clc
  1014  9440 691000             	adc #16
  1015  9443 1b                 	tcs
  1016  9444 60                 	rts
  1017                          @tm:
  1018  9445 a903004cc91c       	+ERROR E_TM
  1019                          
  1020                          ; A0 = st_finput's position in the line (3,s after this call's return address)
  1021                          fi_posa0:
  1022  944b a303               	lda 3,s
  1023  944d 8520               	sta a0
  1024  944f a305               	lda 5,s
  1025  9451 8522               	sta a0+2
  1026  9453 60                 	rts
  1027                          
  1028                          ; LINE INPUT #n, var$: the next line, as it is
  1029                          st_flinput:
  1030  9454 204593             	jsr fi_infile
  1031  9457 d40c               	pei (d3)
  1032  9459 204539             	jsr target
  1033  945c 68                 	pla
  1034  945d 850c               	sta d3
  1035  945f 640e               	stz d3+2
  1036  9461 a51c               	lda d7
  1037  9463 c90400             	cmp #K_STR
  1038  9466 d00e               	bne @tm
  1039  9468 20878f             	jsr frdline			; (keeps A1, D7)
  1040  946b 9003               	bcc +
  1041  946d 4c5b93             	jmp fi_ie
  1042                          +
  1043  9470 201a31             	jsr io_vstr
  1044  9473 4ce03a             	jmp assign
  1045                          @tm:
  1046  9476 a903004cc91c       	+ERROR E_TM
  1047                          
  1048                          ; ( [#]n ) -> D3 = the index of open file n, D2 = its mode
  1049                          fparen:
  1050  947c a92800850020c70f   	+EXPECT '('
  1051  9484 20be8c             	jsr fileno
  1052  9487 a92900850020c70f   	+EXPECT ')'
  1053  948f 60                 	rts
  1054                          
  1055                          fi_ferr:
  1056  9490 4c308c             	jmp ferr
  1057                          
  1058                          ; EOF(n): -1 if file n is at its end (nothing more to read), else 0
  1059                          fn_eof:
  1060  9493 207c94             	jsr fparen
  1061  9496 a9d100             	lda #$d1			; GET_EOF
  1062  9499 20ed8d             	jsr fcall2
  1063  949c d0f2               	bne fi_ferr
  1064  949e a5048510a5068512   	+MOV32 d1, d4
  1065  94a6 a9cf00             	lda #$cf			; GET_MARK
  1066  94a9 20ed8d             	jsr fcall2
  1067  94ac d0e2               	bne fi_ferr
  1068  94ae a506c512d004a504...	+CMP32 d4, d1
  1069  94b8 b075               	bcs @yes
  1070  94ba a9e807             	lda #D_FMODE			; one byte left after a line that ended with a CR: the
  1071  94bd 20738c             	jsr fi_at			; end, if it's the LF of a CR LF
  1072  94c0 298000             	and #$80
  1073  94c3 f065               	beq @no
  1074  94c5 a5048514a5068516   	+MOV32 d1, d5
  1075  94cd e604d002e606       	+INC32 d1
  1076  94d3 a506c512d004a504...	+CMP32 d4, d1
  1077  94dd d04b               	bne @no
  1078  94df a90400             	lda #4				; READ it (into FBYTE)
  1079  94e2 20848c             	jsr fi_pref
  1080  94e5 8f000f00           	sta+3 FT
  1081  94e9 a9e00f             	lda #FBYTE & $ffff
  1082  94ec 8f020f00           	sta+3 FT+2
  1083  94f0 a90000             	lda #FBYTE >> 16
  1084  94f3 8f040f00           	sta+3 FT+4
  1085  94f7 a90100             	lda #1
  1086  94fa 8f050f00           	sta+3 FT+5
  1087  94fe a9ca00             	lda #$ca
  1088  9501 20e78b             	jsr mli
  1089  9504 d08a               	bne fi_ferr
  1090  9506 afe00f00           	lda+3 FBYTE
  1091  950a 29ff00             	and #$00ff
  1092  950d c90a00             	cmp #10
  1093  9510 d005               	bne @back
  1094  9512 207b8f             	jsr fi_nocr
  1095  9515 8018               	bra @yes
  1096                          @back:
  1097  9517 a5148504a5168506   	+MOV32 d5, d1			; not a LF: back to it
  1098  951f a9ce00             	lda #$ce
  1099  9522 20ed8d             	jsr fcall2
  1100  9525 f003               	beq +
  1101  9527 4c308c             	jmp ferr
  1102                          +
  1103                          @no:
  1104  952a a90000             	lda #0
  1105  952d 8003               	bra @set
  1106                          @yes:
  1107  952f a9ffff             	lda #$ffff
  1108                          @set:
  1109  9532 8500               	sta d0
  1110  9534 8502               	sta d0+2
  1111  9536 8504               	sta d1
  1112  9538 8506               	sta d1+2
  1113  953a 4caa80             	jmp setint
  1114                          
  1115                          ; LOF(n): the length of file n in bytes
  1116                          fn_lof:
  1117  953d 207c94             	jsr fparen
  1118  9540 a9d100             	lda #$d1			; GET_EOF
  1119  9543 20ed8d             	jsr fcall2
  1120  9546 f003               	beq +
  1121  9548 4c308c             	jmp ferr
  1122  954b 6400               +	stz d0
  1123  954d 6402               	stz d0+2
  1124  954f 4caa80             	jmp setint
  1125                          
  1126                          ; MLI call D4 with a path from A5 and a 1 parameter table: +1 the path (KILL, PREFIX)
  1127                          pathop:
  1128  9552 3b                 	tsc				; 66 bytes: the path
  1129  9553 38                 	sec
  1130  9554 e94200             	sbc #66
  1131  9557 1b                 	tcs
  1132  9558 205b91             	jsr fi_sa1
  1133  955b d410               	pei (d4)
  1134  955d 208e8d             	jsr getpath
  1135  9560 68                 	pla
  1136  9561 8510               	sta d4
  1137  9563 20ba95             	jsr fi_call1x
  1138                          	; fall into fi_drop
  1139                          
  1140                          ; a statement's end: drop the 66 bytes it took on the stack (reached with a branch)
  1141                          fi_drop:
  1142  9566 3b                 	tsc
  1143  9567 18                 	clc
  1144  9568 694200             	adc #66
  1145  956b 1b                 	tcs
  1146  956c 60                 	rts
  1147                          
  1148                          ; KILL path$: delete a file (or an empty directory)
  1149                          st_kill:
  1150  956d a9c100             	lda #$c1			; DESTROY
  1151  9570 8510               	sta d4
  1152  9572 80de               	bra pathop
  1153                          
  1154                          ; PREFIX [path$]: set the prefix (a full path, or partial: from the prefix). Alone: print it
  1155                          st_prefix:
  1156  9574 20df8d             	jsr stmtend
  1157  9577 f007               	beq @show
  1158  9579 a9c600             	lda #$c6			; SET_PREFIX
  1159  957c 8510               	sta d4
  1160  957e 80d2               	bra pathop
  1161                          @show:
  1162  9580 3b                 	tsc				; 66 bytes: the prefix
  1163  9581 38                 	sec
  1164  9582 e94200             	sbc #66
  1165  9585 1b                 	tcs
  1166  9586 205b91             	jsr fi_sa1
  1167  9589 a90000             	lda #0
  1168  958c e220               	+A8
  1169  958e 8724               	sta [a1]
  1170  9590 c220               	+A16
  1171  9592 a9c700             	lda #$c7			; GET_PREFIX
  1172  9595 8510               	sta d4
  1173  9597 20ba95             	jsr fi_call1x
  1174  959a a724               	lda [a1]
  1175  959c 29ff00             	and #$00ff
  1176  959f 8504               	sta d1
  1177  95a1 6406               	stz d1+2
  1178  95a3 a5248520a5268522   	+MOV32 a1, a0
  1179  95ab e620d002e622       	+INC32 a0
  1180  95b1 20930e             	jsr putn
  1181  95b4 20fc0d             	jsr crlf
  1182  95b7 4c6695             	jmp fi_drop
  1183                          
  1184                          ; the 1 parameter table with A1, MLI call D4 (errors: ferr)
  1185                          fi_call1x:
  1186  95ba a90100             	lda #1
  1187  95bd 8f000f00           	sta+3 FT
  1188  95c1 a20100             	ldx #1
  1189  95c4 20238c             	jsr put24
  1190  95c7 a510               	lda d4
  1191  95c9 20e78b             	jsr mli
  1192  95cc f003               	beq +
  1193  95ce 4c308c             	jmp ferr
  1194  95d1 60                 +	rts
  1195                          
  1196                          ; NAME old$ AS new$: rename a file or directory (in the same directory)
  1197                          st_name:
  1198  95d2 3b                 	tsc				; 132 bytes: the old path, the new one (+66)
  1199  95d3 38                 	sec
  1200  95d4 e98400             	sbc #132
  1201  95d7 1b                 	tcs
  1202  95d8 205b91             	jsr fi_sa1
  1203  95db 208e8d             	jsr getpath
  1204  95de a27d8d             	ldx #w_as
  1205  95e1 20338d             	jsr isword
  1206  95e4 f003               	beq +
  1207  95e6 4c6491             	jmp fi_sn
  1208                          +
  1209  95e9 205b91             	jsr fi_sa1
  1210  95ec a524               	lda a1
  1211  95ee 18                 	clc
  1212  95ef 694200             	adc #66
  1213  95f2 8524               	sta a1
  1214  95f4 208e8d             	jsr getpath
  1215  95f7 a90200             	lda #2
  1216  95fa 8f000f00           	sta+3 FT
  1217  95fe a20400             	ldx #4
  1218  9601 20238c             	jsr put24			; +4 the new path
  1219  9604 205b91             	jsr fi_sa1
  1220  9607 a20100             	ldx #1
  1221  960a 20238c             	jsr put24			; +1 the old one
  1222  960d a9c200             	lda #$c2			; RENAME
  1223  9610 20e78b             	jsr mli
  1224  9613 f003               	beq +
  1225  9615 4c308c             	jmp ferr
  1226  9618 3b                 +	tsc
  1227  9619 18                 	clc
  1228  961a 698400             	adc #132
  1229  961d 1b                 	tcs
  1230  961e 60                 	rts
  1231                          
  1232                          ; MKDIR path$: make a directory
  1233                          st_mkdir:
  1234  961f 3b                 	tsc				; 66 bytes: the path
  1235  9620 38                 	sec
  1236  9621 e94200             	sbc #66
  1237  9624 1b                 	tcs
  1238  9625 205b91             	jsr fi_sa1
  1239  9628 208e8d             	jsr getpath
  1240  962b a90f00             	lda #$0f			; DIR
  1241  962e 8504               	sta d1
  1242  9630 a90d00             	lda #$0d
  1243  9633 8508               	sta d2
  1244  9635 201a8e             	jsr create
  1245  9638 d003               	bne +
  1246  963a 4c6695             	jmp fi_drop
  1247  963d 4c308c             +	jmp ferr
  1248                          
  1249                          ; RMDIR path$: delete an empty directory (Path not found if it isn't a directory)
  1250                          st_rmdir:
  1251  9640 3b                 	tsc				; 66 bytes: the path
  1252  9641 38                 	sec
  1253  9642 e94200             	sbc #66
  1254  9645 1b                 	tcs
  1255  9646 205b91             	jsr fi_sa1
  1256  9649 208e8d             	jsr getpath
  1257  964c a90a00             	lda #$0a
  1258  964f 8f000f00           	sta+3 FT
  1259  9653 a20100             	ldx #1
  1260  9656 20238c             	jsr put24
  1261  9659 a9c400             	lda #$c4			; GET_FILE_INFO
  1262  965c 20e78b             	jsr mli
  1263  965f f003               	beq +
  1264  9661 4c308c             	jmp ferr
  1265  9664 af080f00           +	lda+3 FT+8			; the storage type
  1266  9668 29ff00             	and #$00ff
  1267  966b c90d00             	cmp #$0d
  1268  966e d00b               	bne @pn
  1269  9670 a9c100             	lda #$c1			; DESTROY
  1270  9673 8510               	sta d4
  1271  9675 20ba95             	jsr fi_call1x
  1272  9678 4c6695             	jmp fi_drop
  1273                          @pn:
  1274  967b a92c004cc91c       	+ERROR E_PN
  1275                          
  1276                          ; CATALOG [path$]: as the filer's C command (the prefix's directory if no path)
  1277                          st_catalog:
  1278  9681 3b                 	tsc				; 66 bytes: the path
  1279  9682 38                 	sec
  1280  9683 e94200             	sbc #66
  1281  9686 1b                 	tcs
  1282  9687 6424               	stz a1
  1283  9689 6426               	stz a1+2
  1284  968b 20df8d             	jsr stmtend
  1285  968e f006               	beq @p
  1286  9690 205b91             	jsr fi_sa1
  1287  9693 208e8d             	jsr getpath
  1288                          @p:
  1289  9696 200f0e             	jsr col0
  1290  9699 a524               	lda a1
  1291  969b a626               	ldx a1+2
  1292  969d 22201000           	jsl MLI_CATALOG
  1293  96a1 29ff00             	and #$00ff
  1294  96a4 8500               	sta d0
  1295  96a6 6402               	stz d0+2
  1296  96a8 d003               	bne +
  1297  96aa 4c6695             	jmp fi_drop
  1298  96ad 4c308c             +	jmp ferr
  1299                          
  1300                          ; FILER: the ROM filer's command line; back here when it quits
  1301                          st_filer:
  1302  96b0 200f0e             	jsr col0
  1303  96b3 22181000           	jsl MLI_FILER
  1304  96b7 60                 	rts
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
  1315  96b8 3b                 	tsc				; 132 bytes: SAVETEMP's path, then the path
  1316  96b9 38                 	sec
  1317  96ba e98400             	sbc #132
  1318  96bd 1b                 	tcs
  1319  96be 205b91             	jsr fi_sa1
  1320  96c1 207898             	jsr sv_a1p
  1321  96c4 208e8d             	jsr getpath
  1322  96c7 205b91             	jsr fi_sa1			; a final / is allowed
  1323  96ca 207898             	jsr sv_a1p
  1324  96cd a724               	lda [a1]
  1325  96cf 29ff00             	and #$00ff
  1326  96d2 c90200             	cmp #2
  1327  96d5 9014               	bcc +
  1328  96d7 a8                 	tay
  1329  96d8 b724               	lda [a1],y
  1330  96da 29ff00             	and #$00ff
  1331  96dd c92f00             	cmp #'/'
  1332  96e0 d009               	bne +
  1333  96e2 e220               	+A8
  1334  96e4 a724               	lda [a1]
  1335  96e6 3a                 	dec
  1336  96e7 8724               	sta [a1]
  1337  96e9 c220               	+A16
  1338  96eb 208e6b             +	jsr pklen			; D3 = the lines' length, D4 the pack's
  1339  96ee 20aa9e             	jsr lsroom
  1340  96f1 a01c00b7388524c8...	+LDD32 D_STRTOP,a1		; the pack goes in the free memory
  1341  96fe 20cf6b             	jsr packto
  1342  9701 a9fc00851ca90000...	+LDI32 $fc,d7			; BAS
  1343                          	; fall into savecommon
  1344                          
  1345                          ; (SAVE, SAVETEXT, in their 132 byte frame: SAVETEMP's path, then the path) write the D4
  1346                          ; bytes at D_STRTOP as the file, type D7: through SAVETEMP in the same directory, which
  1347                          ; is then renamed to the name (a file there before is replaced; a directory: File
  1348                          ; already exists)
  1349                          savecommon:
  1350  970b a90a00             	lda #$0a			; GET_FILE_INFO: not a directory
  1351  970e 8f000f00           	sta+3 FT
  1352  9712 205b91             	jsr fi_sa1
  1353  9715 207898             	jsr sv_a1p
  1354  9718 a20100             	ldx #1
  1355  971b 20238c             	jsr put24
  1356  971e a9c400             	lda #$c4
  1357  9721 20e78b             	jsr mli
  1358  9724 f008               	beq @gi
  1359  9726 c94600             	cmp #$46			; (not there is fine)
  1360  9729 f01e               	beq @tp
  1361  972b 4c308c             	jmp ferr
  1362                          @gi:
  1363  972e af080f00           	lda+3 FT+8
  1364  9732 29ff00             	and #$00ff
  1365  9735 c90d00             	cmp #$0d
  1366  9738 f005               	beq @fe
  1367  973a c90f00             	cmp #$0f
  1368  973d d00a               	bne @tp
  1369                          @fe:
  1370  973f a94700             	lda #$47			; a directory: File already exists
  1371  9742 8500               	sta d0
  1372  9744 6402               	stz d0+2
  1373  9746 4c308c             	jmp ferr
  1374                          @tp:
  1375  9749 205b91             	jsr fi_sa1			; SAVETEMP's path: the path's directory (up to its
  1376  974c a524               	lda a1				; last /), then the name
  1377  974e 18                 	clc
  1378  974f 694200             	adc #66
  1379  9752 8520               	sta a0
  1380  9754 6422               	stz a0+2
  1381  9756 a720               	lda [a0]
  1382  9758 29ff00             	and #$00ff
  1383  975b a8                 	tay
  1384                          @ld:
  1385  975c c00000             	cpy #0
  1386  975f f00d               	beq @ld2
  1387  9761 b720               	lda [a0],y
  1388  9763 29ff00             	and #$00ff
  1389  9766 c92f00             	cmp #'/'
  1390  9769 f003               	beq @ld2
  1391  976b 88                 	dey
  1392  976c 80ee               	bra @ld
  1393                          @ld2:
  1394  976e 8404               	sty d1
  1395  9770 98                 	tya
  1396  9771 18                 	clc
  1397  9772 690800             	adc #8
  1398  9775 c94100             	cmp #65
  1399  9778 900a               	bcc +
  1400  977a a94000             	lda #$40			; too long: Bad file name
  1401  977d 8500               	sta d0
  1402  977f 6402               	stz d0+2
  1403  9781 4c308c             	jmp ferr
  1404  9784 8508               +	sta d2
  1405  9786 a00000             	ldy #0
  1406                          @c0:
  1407  9789 c404               	cpy d1
  1408  978b f00b               	beq @c1
  1409  978d c8                 	iny
  1410  978e e220               	+A8
  1411  9790 b720               	lda [a0],y
  1412  9792 9724               	sta [a1],y
  1413  9794 c220               	+A16
  1414  9796 80f1               	bra @c0
  1415                          @c1:
  1416  9798 a20000             	ldx #0
  1417                          @c2:
  1418  979b e00800             	cpx #8
  1419  979e f00d               	beq @c3
  1420  97a0 c8                 	iny
  1421  97a1 e220               	+A8
  1422  97a3 bd8198             	lda savetemp,x
  1423  97a6 9724               	sta [a1],y
  1424  97a8 c220               	+A16
  1425  97aa e8                 	inx
  1426  97ab 80ee               	bra @c2
  1427                          @c3:
  1428  97ad e220               	+A8
  1429  97af a508               	lda d2
  1430  97b1 8724               	sta [a1]
  1431  97b3 c220               	+A16
  1432  97b5 a90100             	lda #1				; DESTROY one left behind (not there is fine)
  1433  97b8 8f000f00           	sta+3 FT
  1434  97bc a20100             	ldx #1
  1435  97bf 20238c             	jsr put24
  1436  97c2 a9c100             	lda #$c1
  1437  97c5 20e78b             	jsr mli
  1438  97c8 f008               	beq +
  1439  97ca c94600             	cmp #$46
  1440  97cd f003               	beq +
  1441  97cf 4c308c             	jmp ferr
  1442  97d2 205b91             +	jsr fi_sa1
  1443  97d5 a51c               	lda d7				; the file type
  1444  97d7 8504               	sta d1
  1445  97d9 6406               	stz d1+2
  1446  97db a901008508a90000...	+LDI32 1,d2
  1447  97e5 201a8e             	jsr create
  1448  97e8 f003               	beq +
  1449  97ea 4c308c             	jmp ferr
  1450  97ed 205b91             +	jsr fi_sa1
  1451  97f0 20e49e             	jsr lsopen
  1452  97f3 d060               	bne @fail
  1453  97f5 a01c00b7388528c8...	+LDD32 D_STRTOP,a2
  1454  9802 a9cb01             	lda #$1cb			; WRITE (and CLOSE), errors back here
  1455  9805 20189f             	jsr lsxfer
  1456  9808 d04b               	bne @fail
  1457  980a a90100             	lda #1				; DESTROY the old file (not there is fine)
  1458  980d 8f000f00           	sta+3 FT
  1459  9811 205b91             	jsr fi_sa1
  1460  9814 207898             	jsr sv_a1p
  1461  9817 a20100             	ldx #1
  1462  981a 20238c             	jsr put24
  1463  981d a9c100             	lda #$c1
  1464  9820 20e78b             	jsr mli
  1465  9823 f005               	beq +
  1466  9825 c94600             	cmp #$46
  1467  9828 d02b               	bne @fail
  1468  982a a90200             +	lda #2				; RENAME SAVETEMP to the name (if that fails, the
  1469  982d 8f000f00           	sta+3 FT			; program is in SAVETEMP)
  1470  9831 205b91             	jsr fi_sa1
  1471  9834 a20100             	ldx #1
  1472  9837 20238c             	jsr put24
  1473  983a 207898             	jsr sv_a1p
  1474  983d a20400             	ldx #4
  1475  9840 20238c             	jsr put24
  1476  9843 a9c200             	lda #$c2
  1477  9846 20e78b             	jsr mli
  1478  9849 f003               	beq +
  1479  984b 4c308c             	jmp ferr
  1480  984e 3b                 +	tsc
  1481  984f 18                 	clc
  1482  9850 698400             	adc #132
  1483  9853 1b                 	tcs
  1484  9854 60                 	rts
  1485                          @fail:
  1486  9855 205b91             	jsr fi_sa1			; DESTROY SAVETEMP, then the error
  1487  9858 d402d400           	+PUSH32 d0
  1488  985c a90100             	lda #1
  1489  985f 8f000f00           	sta+3 FT
  1490  9863 a20100             	ldx #1
  1491  9866 20238c             	jsr put24
  1492  9869 a9c100             	lda #$c1
  1493  986c 20e78b             	jsr mli
  1494  986f 688500688502       	+POP32 d0
  1495  9875 4c308c             	jmp ferr
  1496                          
  1497                          ; A1 += 66: from SAVETEMP's path to the path (st_save's stack frame)
  1498                          sv_a1p:
  1499  9878 a524               	lda a1
  1500  987a 18                 	clc
  1501  987b 694200             	adc #66
  1502  987e 8524               	sta a1
  1503  9880 60                 	rts
  1504                          savetemp:
  1505  9881 5341564554454d50   	!tx "SAVETEMP"
  1506                          
  1507                          ; SAVETEXT path$: the program as a text file (TXT): as LIST shows it, each line ending
  1508                          ; with a return. Saved as SAVE does (through SAVETEMP)
  1509                          st_savetext:
  1510  9889 3b                 	tsc				; (the same frame as SAVE's)
  1511  988a 38                 	sec
  1512  988b e98400             	sbc #132
  1513  988e 1b                 	tcs
  1514  988f 205b91             	jsr fi_sa1
  1515  9892 207898             	jsr sv_a1p
  1516  9895 208e8d             	jsr getpath
  1517  9898 205b91             	jsr fi_sa1			; a final / is allowed
  1518  989b 207898             	jsr sv_a1p
  1519  989e a724               	lda [a1]
  1520  98a0 29ff00             	and #$00ff
  1521  98a3 c90200             	cmp #2
  1522  98a6 9014               	bcc +
  1523  98a8 a8                 	tay
  1524  98a9 b724               	lda [a1],y
  1525  98ab 29ff00             	and #$00ff
  1526  98ae c92f00             	cmp #'/'
  1527  98b1 d009               	bne +
  1528  98b3 e220               	+A8
  1529  98b5 a724               	lda [a1]
  1530  98b7 3a                 	dec
  1531  98b8 8724               	sta [a1]
  1532  98ba c220               	+A16
  1533  98bc 204967             +	jsr mltlen			; D4 = the listing's length, with its zero
  1534  98bf 20aa9e             	jsr lsroom
  1535  98c2 a01c00b7388524c8...	+LDD32 D_STRTOP,a1		; the listing goes in the free memory
  1536  98cf 206d67             	jsr mlistto
  1537  98d2 a510d002c612c610   	+DEC32 d4			; (not the zero)
  1538  98da a01c00b7388520c8...	+LDD32 D_STRTOP,a0		; line feeds become returns
  1539  98e7 a5108540a5128542   	+MOV32 d4,t0
  1540  98ef a5400542           -	+TST32 t0
  1541  98f3 f022               	beq +
  1542  98f5 a720               	lda [a0]
  1543  98f7 29ff00             	and #$00ff
  1544  98fa c90a00             	cmp #10
  1545  98fd d008               	bne ++
  1546  98ff e220               	+A8
  1547  9901 a90d               	lda #13
  1548  9903 8720               	sta [a0]
  1549  9905 c220               	+A16
  1550  9907 e620d002e622       ++	+INC32 a0
  1551  990d a540d002c642c640   	+DEC32 t0
  1552  9915 80d8               	bra -
  1553  9917 a90400851ca90000...+	+LDI32 $04,d7			; TXT
  1554  9921 4c0b97             	jmp savecommon
  1555                          
  1556                          ; LOADTEXT path$: replace the program with a text file (TXT; SAVETEXT's, or any): it's
  1557                          ; taken in a line at a time as INGEST does (numbered lines go in, blank lines are skipped;
  1558                          ; lines end with a return, a line feed or both). The variables are cleared and the files
  1559                          ; closed; a running program stops. Lines can be up to LTMAX characters (else Line too
  1560                          ; long). A file that isn't TXT: Bad file mode
  1561                          st_loadtext:
  1562  9924 3b                 	tsc				; 68 bytes: the path, then (67,s) the last line ended
  1563  9925 38                 	sec				; with a return
  1564  9926 e94400             	sbc #68
  1565  9929 1b                 	tcs
  1566  992a 205b91             	jsr fi_sa1
  1567  992d 208e8d             	jsr getpath
  1568  9930 a90a00             	lda #$0a			; GET_FILE_INFO: is it a text file?
  1569  9933 8f000f00           	sta+3 FT
  1570  9937 a20100             	ldx #1
  1571  993a 20238c             	jsr put24
  1572  993d a9c400             	lda #$c4
  1573  9940 20e78b             	jsr mli
  1574  9943 f003               	beq +
  1575  9945 4c308c             	jmp ferr
  1576  9948 af050f00           +	lda+3 FT+5
  1577  994c 29ff00             	and #$00ff
  1578  994f c90400             	cmp #$04
  1579  9952 d00c               	bne @bm
  1580  9954 af080f00           	lda+3 FT+8
  1581  9958 29ff00             	and #$00ff
  1582  995b c90d00             	cmp #$0d
  1583  995e 9006               	bcc +
  1584                          @bm:
  1585  9960 a922004cc91c       	+ERROR E_BM
  1586  9966 205b91             +	jsr fi_sa1
  1587  9969 20e49e             	jsr lsopen
  1588  996c f003               	beq +
  1589  996e 4c308c             	jmp ferr
  1590  9971 a514               +	lda d5
  1591  9973 a0f907e2209738c2...	+STDB D_LSREF			; (an error now closes it: lsabort)
  1592  997c a90300             	lda #3				; NEWLINE: a READ stops at $08-$0F (CR, LF ... tab)
  1593  997f 8f000f00           	sta+3 FT
  1594  9983 e220               	+A8
  1595  9985 a514               	lda d5
  1596  9987 8f010f00           	sta+3 FT+1
  1597  998b a9f8               	lda #$f8
  1598  998d 8f020f00           	sta+3 FT+2
  1599  9991 a908               	lda #$08
  1600  9993 8f030f00           	sta+3 FT+3
  1601  9997 c220               	+A16
  1602  9999 a9c900             	lda #$c9
  1603  999c 20e78b             	jsr mli
  1604  999f f003               	beq +
  1605  99a1 4c308c             	jmp ferr
  1606  99a4 20bb0c             +	jsr do_new			; the old program goes
  1607  99a7 a0d807a900009738...	+CLRD32 D_INGN
  1608  99b3 a0dc07a900009738...	+CLRD32 D_INGL
  1609  99bf a90000             	lda #0
  1610  99c2 8343               	sta 67,s
  1611                          @line:
  1612  99c4 640c               	stz d3				; a line into MLI_LTBUF: its length
  1613                          @rd:
  1614  99c6 a9ff07             	lda #LTMAX
  1615  99c9 38                 	sec
  1616  99ca e50c               	sbc d3
  1617  99cc d006               	bne +
  1618  99ce a914004cc91c       	+ERROR E_LL			; full, and no end yet
  1619  99d4 8508               +	sta d2
  1620  99d6 a90400             	lda #4				; READ (ingline changes D5: the ref is in D_LSREF)
  1621  99d9 8f000f00           	sta+3 FT
  1622  99dd a0f907b73829ff00   	+LDDB D_LSREF
  1623  99e5 e220               	+A8
  1624  99e7 8f010f00           	sta+3 FT+1
  1625  99eb a917               	lda #MLI_LTBUF >> 16
  1626  99ed 8f040f00           	sta+3 FT+4
  1627  99f1 c220               	+A16
  1628  99f3 a900a8             	lda #MLI_LTBUF & $ffff
  1629  99f6 18                 	clc
  1630  99f7 650c               	adc d3
  1631  99f9 8f020f00           	sta+3 FT+2
  1632  99fd a508               	lda d2
  1633  99ff 8f050f00           	sta+3 FT+5
  1634  9a03 a9ca00             	lda #$ca
  1635  9a06 20e78b             	jsr mli
  1636  9a09 f00e               	beq @got
  1637  9a0b c94c00             	cmp #$4c
  1638  9a0e f003               	beq +
  1639  9a10 4c308c             	jmp ferr
  1640  9a13 a50c               +	lda d3
  1641  9a15 f05f               	beq @eof			; the end, after a whole line
  1642  9a17 8036               	bra @end			; the last line, without an end
  1643                          @got:
  1644  9a19 af070f00           	lda+3 FT+7
  1645  9a1d 18                 	clc
  1646  9a1e 650c               	adc d3
  1647  9a20 850c               	sta d3
  1648  9a22 aa                 	tax
  1649  9a23 ca                 	dex
  1650  9a24 bf00a817           	lda+3 MLI_LTBUF,x		; what it stopped at
  1651  9a28 29ff00             	and #$00ff
  1652  9a2b c90d00             	cmp #13
  1653  9a2e f016               	beq @cr
  1654  9a30 c90a00             	cmp #10
  1655  9a33 d091               	bne @rd				; a tab or the like (or the end of the file): read on
  1656  9a35 c60c               	dec d3				; a line feed: right after a return it ends nothing
  1657  9a37 a343               	lda 67,s
  1658  9a39 f014               	beq @end
  1659  9a3b a90000             	lda #0
  1660  9a3e 8343               	sta 67,s
  1661  9a40 a50c               	lda d3
  1662  9a42 f080               	beq @line
  1663  9a44 8009               	bra @end
  1664                          @cr:
  1665  9a46 c60c               	dec d3
  1666  9a48 a90100             	lda #1
  1667  9a4b 8343               	sta 67,s
  1668  9a4d 8005               	bra @end1
  1669                          @end:
  1670  9a4f a90000             	lda #0
  1671  9a52 8343               	sta 67,s
  1672                          @end1:
  1673  9a54 a60c               	ldx d3
  1674  9a56 e220               	+A8
  1675  9a58 a900               	lda #0
  1676  9a5a 9f00a817           	sta+3 MLI_LTBUF,x
  1677  9a5e c220               	+A16
  1678  9a60 a0dc07             	ldy #D_INGL
  1679  9a63 20576a             	jsr pk_incd
  1680  9a66 a900a88528a91700...	+LDI32 MLI_LTBUF,a2
  1681  9a70 20e168             	jsr ingline
  1682  9a73 824eff             	brl @line
  1683                          @eof:
  1684  9a76 a0f907b73829ff00   	+LDDB D_LSREF
  1685  9a7e 8514               	sta d5
  1686  9a80 6416               	stz d5+2
  1687  9a82 a90000             	lda #0
  1688  9a85 a0f907e2209738c2...	+STDB D_LSREF
  1689  9a8e 20bc9f             	jsr lsclose
  1690  9a91 f003               	beq +
  1691  9a93 4c308c             	jmp ferr
  1692  9a96 20666a             +	jsr pk_clr
  1693  9a99 3b                 	tsc
  1694  9a9a 18                 	clc
  1695  9a9b 694400             	adc #68
  1696  9a9e 1b                 	tcs
  1697  9a9f 4c6004             	jmp ready
  1698                          
  1699                          ; EDIT: the program in the screen editor (docs/editor.md), as LIST shows it; when the
  1700                          ; editor ends, the text becomes the program, a line at a time as INGEST takes it (a line
  1701                          ; that has an error: the error is shown, and the next line goes on). The variables are
  1702                          ; cleared and the files closed; a running program stops. The text is in the free memory
  1703                          ; while it's edited (the editor can use all of it), and at the top of memory while it's
  1704                          ; taken in (MEMTOP is lowered below it, so the new program can't reach it)
  1705                          st_edit:
  1706  9aa2 af281000           	lda+3 EDVEC			; is there an editor? (JML to "IMLEDITR" at +8)
  1707  9aa6 29ff00             	and #$00ff
  1708  9aa9 c95c00             	cmp #$5c
  1709  9aac d068               	bne @du
  1710  9aae af291000           	lda+3 EDVEC+1
  1711  9ab2 8520               	sta a0
  1712  9ab4 af2b1000           	lda+3 EDVEC+3
  1713  9ab8 29ff00             	and #$00ff
  1714  9abb 8522               	sta a0+2
  1715  9abd a00800             	ldy #8
  1716  9ac0 a20000             	ldx #0
  1717  9ac3 e220               	+A8
  1718  9ac5 b720               -	lda [a0],y
  1719  9ac7 dd7b9c             	cmp edsig,x
  1720  9aca d048               	bne @du8
  1721  9acc c8                 	iny
  1722  9acd e8                 	inx
  1723  9ace e00800             	cpx #8
  1724  9ad1 90f2               	bcc -
  1725  9ad3 c220               	+A16
  1726  9ad5 20db0c             	jsr clear_all
  1727  9ad8 204967             	jsr mltlen			; D4 = the listing's length, with its zero
  1728  9adb a01c00b7388524c8...	+LDD32 D_STRTOP,a1		; the free memory: the editor's buffer
  1729  9ae8 a00c00b7388514c8...	+LDD32 D_MEMTOP,d5
  1730  9af5 38a514e5248514a5...	+SUB32 a1,d5			; its size
  1731  9b02 a516c512d004a514...	+CMP32 d4,d5
  1732  9b0c b00e               	bcs +
  1733  9b0e a901004cc91c       	+ERROR E_OM
  1734                          @du8:
  1735  9b14 c220               	+A16
  1736                          @du:
  1737  9b16 a92a004cc91c       	+ERROR E_DU
  1738  9b1c d426d424           +	+PUSH32 a1
  1739  9b20 206d67             	jsr mlistto
  1740  9b23 688520688522       	+POP32 a0
  1741  9b29 d422d420           	+PUSH32 a0
  1742  9b2d a720               -	lda [a0]			; line feeds become returns
  1743  9b2f 29ff00             	and #$00ff
  1744  9b32 f015               	beq +
  1745  9b34 c90a00             	cmp #10
  1746  9b37 d008               	bne ++
  1747  9b39 e220               	+A8
  1748  9b3b a90d               	lda #13
  1749  9b3d 8720               	sta [a0]
  1750  9b3f c220               	+A16
  1751  9b41 e620d002e622       ++	+INC32 a0
  1752  9b47 80e4               	bra -
  1753  9b49 68852868852a       +	+POP32 a2			; the table (at FT): the buffer, its size, the length
  1754  9b4f a528               	lda a2
  1755  9b51 8f000f00           	sta+3 FT
  1756  9b55 e220               	+A8
  1757  9b57 a52a               	lda a2+2
  1758  9b59 8f020f00           	sta+3 FT+2
  1759  9b5d c220               	+A16
  1760  9b5f a514               	lda d5
  1761  9b61 8f030f00           	sta+3 FT+3
  1762  9b65 e220               	+A8
  1763  9b67 a516               	lda d5+2
  1764  9b69 8f050f00           	sta+3 FT+5
  1765  9b6d c220               	+A16
  1766  9b6f d42ad428           	+PUSH32 a2
  1767  9b73 22281000           	jsl EDVEC
  1768  9b77 000f00             	!24 FT
  1769  9b7a af060f00           	lda+3 FT+6			; the length
  1770  9b7e 8510               	sta d4
  1771  9b80 af080f00           	lda+3 FT+8
  1772  9b84 29ff00             	and #$00ff
  1773  9b87 8512               	sta d4+2
  1774  9b89 68852868852a       	+POP32 a2			; the text
  1775  9b8f 20bb0c             	jsr do_new
  1776  9b92 a00c00b738852cc8...	+LDD32 D_MEMTOP,a3		; the text (and its zero) to the top of memory
  1777  9b9f 38a52ce510852ca5...	+SUB32 d4,a3
  1778  9bac a52cd002c62ec62c   	+DEC32 a3
  1779  9bb4 a52c               	lda a3
  1780  9bb6 29feff             	and #$fffe
  1781  9bb9 852c               	sta a3
  1782  9bbb a52c8524a52e8526   	+MOV32 a3,a1
  1783  9bc3 a5108504a5128506   	+MOV32 d4,d1
  1784  9bcb e604d002e606       	+INC32 d1
  1785  9bd1 a526c52ad004a524...	+CMP32 a2,a1
  1786  9bdb f002               	beq @dn
  1787  9bdd b024               	bcs @up
  1788                          @dn:
  1789  9bdf e220               	+A8
  1790  9be1 a728               	lda [a2]
  1791  9be3 8724               	sta [a1]
  1792  9be5 c220               	+A16
  1793  9be7 e628d002e62a       	+INC32 a2
  1794  9bed e624d002e626       	+INC32 a1
  1795  9bf3 a504d002c606c604   	+DEC32 d1
  1796  9bfb a5040506           	+TST32 d1
  1797  9bff d0de               	bne @dn
  1798  9c01 8040               	bra @moved
  1799                          @up:
  1800  9c03 18a52865048528a5...	+ADD32 d1,a2
  1801  9c10 18a52465048524a5...	+ADD32 d1,a1
  1802  9c1d a528d002c62ac628   -	+DEC32 a2
  1803  9c25 a524d002c626c624   	+DEC32 a1
  1804  9c2d e220               	+A8
  1805  9c2f a728               	lda [a2]
  1806  9c31 8724               	sta [a1]
  1807  9c33 c220               	+A16
  1808  9c35 a504d002c606c604   	+DEC32 d1
  1809  9c3d a5040506           	+TST32 d1
  1810  9c41 d0da               	bne -
  1811                          @moved:
  1812  9c43 a0fa07a52c9738c8...	+STD32 a3,D_EDP
  1813  9c50 a00c00a52c9738c8...	+STD32 a3,D_MEMTOP		; (the variables and temporaries stay under it)
  1814  9c5d 20db0c             	jsr clear_all
  1815  9c60 a0d807a900009738...	+CLRD32 D_INGN
  1816  9c6c a0dc07a900009738...	+CLRD32 D_INGL
  1817  9c78 4c839c             	jmp edline
  1818                          edsig:
  1819  9c7b 494d4c4544495452   	!tx "IMLEDITR"
  1820                          
  1821                          ; take in the edited text's lines from D_EDP (an error comes back here, at ederr)
  1822                          edline:
  1823  9c83 a0fa07b7388528c8...	+LDD32 D_EDP,a2
  1824  9c90 a728               	lda [a2]
  1825  9c92 29ff00             	and #$00ff
  1826  9c95 f00e               	beq @done
  1827  9c97 a0dc07             	ldy #D_INGL
  1828  9c9a 20576a             	jsr pk_incd
  1829  9c9d 20e168             	jsr ingline			; -> A2 at the line's end
  1830  9ca0 20e29c             	jsr edeol
  1831  9ca3 80de               	bra edline
  1832                          @done:
  1833  9ca5 a0fa07a900009738...	+CLRD32 D_EDP			; memory as it was
  1834  9cb1 20ba9c             	jsr edmemtop
  1835  9cb4 20666a             	jsr pk_clr
  1836  9cb7 4c6004             	jmp ready
  1837                          
  1838                          ; D_MEMTOP from HIMEM again (HIMEM+1, even)
  1839                          edmemtop:
  1840  9cba a00800b7388500c8...	+LDD32 D_HIMEM,d0
  1841  9cc7 e600d002e602       	+INC32 d0
  1842  9ccd a500               	lda d0
  1843  9ccf 29feff             	and #$fffe
  1844  9cd2 8500               	sta d0
  1845  9cd4 a00c00a5009738c8...	+STD32 d0,D_MEMTOP
  1846  9ce1 60                 	rts
  1847                          
  1848                          ; past the line's end at A2 (a return, a line feed, or both) -> D_EDP
  1849                          edeol:
  1850  9ce2 a728               	lda [a2]
  1851  9ce4 29ff00             	and #$00ff
  1852  9ce7 f01b               	beq @s
  1853  9ce9 e628d002e62a       	+INC32 a2
  1854  9cef c90d00             	cmp #13
  1855  9cf2 d010               	bne @s
  1856  9cf4 a728               	lda [a2]
  1857  9cf6 29ff00             	and #$00ff
  1858  9cf9 c90a00             	cmp #10
  1859  9cfc d006               	bne @s
  1860  9cfe e628d002e62a       	+INC32 a2
  1861                          @s:
  1862  9d04 a0fa07a5289738c8...	+STD32 a2,D_EDP
  1863  9d11 60                 	rts
  1864                          
  1865                          ; an error (A) in the line of the edited text at D_EDP: shown with the line's number in
  1866                          ; the text, and on to the next line
  1867                          ederr:
  1868  9d12 851c               	sta d7
  1869  9d14 204c05             	jsr toplevel
  1870  9d17 200f0e             	jsr col0
  1871  9d1a a93f00             	lda #'?'
  1872  9d1d 208419             	jsr tk_putc
  1873  9d20 a51c               	lda d7
  1874  9d22 a2521e             	ldx #errmsgs
  1875  9d25 208d13             	jsr tk_putn
  1876  9d28 20190e             	jsr pstr
  1877  9d2b 206572726f722069...	!tx " error in line ",0
  1878  9d3b 64006402           	+CLR32 d0
  1879  9d3f a0dc07b7388504c8...	+LDD32 D_INGL,d1
  1880  9d4c 20f20e             	jsr pint
  1881  9d4f 20190e             	jsr pstr
  1882  9d52 206f662074686520...	!tx " of the text",0
  1883  9d5f 20fc0d             	jsr crlf
  1884  9d62 a0fa07b7388528c8...	+LDD32 D_EDP,a2			; the rest of the line
  1885  9d6f a728               -	lda [a2]
  1886  9d71 29ff00             	and #$00ff
  1887  9d74 f012               	beq +
  1888  9d76 c90d00             	cmp #13
  1889  9d79 f00d               	beq +
  1890  9d7b c90a00             	cmp #10
  1891  9d7e f008               	beq +
  1892  9d80 e628d002e62a       	+INC32 a2
  1893  9d86 80e7               	bra -
  1894  9d88 20e29c             +	jsr edeol
  1895  9d8b 4c839c             	jmp edline
  1896                          
  1897                          ; an error stopped LOADTEXT while it had its file open: close it
  1898                          lsabort:
  1899  9d8e a0f907b73829ff00   	+LDDB D_LSREF
  1900  9d96 f013               	beq +
  1901  9d98 8514               	sta d5
  1902  9d9a 6416               	stz d5+2
  1903  9d9c a90000             	lda #0
  1904  9d9f a0f907e2209738c2...	+STDB D_LSREF
  1905  9da8 20bc9f             	jsr lsclose
  1906  9dab 60                 +	rts
  1907                          
  1908                          ; LOAD path$: replace the program with a BAS file SAVE made (as UNPACK: the variables are
  1909                          ; cleared and the files closed; a running program stops). A file of another type is a Bad
  1910                          ; file mode
  1911                          st_load:
  1912  9dac 3b                 	tsc				; 66 bytes: the path
  1913  9dad 38                 	sec
  1914  9dae e94200             	sbc #66
  1915  9db1 1b                 	tcs
  1916  9db2 205b91             	jsr fi_sa1
  1917  9db5 208e8d             	jsr getpath
  1918  9db8 a90a00             	lda #$0a			; GET_FILE_INFO: is it a BAS file?
  1919  9dbb 8f000f00           	sta+3 FT
  1920  9dbf a20100             	ldx #1
  1921  9dc2 20238c             	jsr put24
  1922  9dc5 a9c400             	lda #$c4
  1923  9dc8 20e78b             	jsr mli
  1924  9dcb f003               	beq +
  1925  9dcd 4c308c             	jmp ferr
  1926  9dd0 af050f00           +	lda+3 FT+5
  1927  9dd4 29ff00             	and #$00ff
  1928  9dd7 c9fc00             	cmp #$fc
  1929  9dda f006               	beq +
  1930  9ddc a922004cc91c       	+ERROR E_BM
  1931  9de2 205b91             +	jsr fi_sa1
  1932  9de5 20e49e             	jsr lsopen
  1933  9de8 f003               	beq +
  1934  9dea 4c308c             	jmp ferr
  1935  9ded a90200             +	lda #2				; GET_EOF: its length -> D4
  1936  9df0 8f000f00           	sta+3 FT
  1937  9df4 a514               	lda d5
  1938  9df6 e220               	+A8
  1939  9df8 8f010f00           	sta+3 FT+1
  1940  9dfc c220               	+A16
  1941  9dfe a9d100             	lda #$d1
  1942  9e01 20e78b             	jsr mli
  1943  9e04 f003               	beq +
  1944  9e06 828800             	brl @ce
  1945  9e09 af020f00           +	lda+3 FT+2
  1946  9e0d 8510               	sta d4
  1947  9e0f af040f00           	lda+3 FT+4
  1948  9e13 29ff00             	and #$00ff
  1949  9e16 8512               	sta d4+2
  1950  9e18 a02000b7388540c8...	+LDD32 D_TMPPTR,t0		; room for it in the free memory?
  1951  9e25 a01c00b7388544c8...	+LDD32 D_STRTOP,t1
  1952  9e32 38a540e5448540a5...	+SUB32 t1,t0
  1953  9e3f a542c512d004a540...	+CMP32 d4,t0
  1954  9e49 9056               	bcc @om
  1955  9e4b a01c00b7388528c8...	+LDD32 D_STRTOP,a2
  1956  9e58 a9ca00             	lda #$ca			; READ
  1957  9e5b 20189f             	jsr lsxfer
  1958  9e5e f003               	beq +
  1959  9e60 4c308c             	jmp ferr
  1960  9e63 a01c00b7388528c8...+	+LDD32 D_STRTOP,a2
  1961  9e70 a528851ca52a851e   	+MOV32 a2,d7
  1962  9e78 18a51c6510851ca5...	+ADD32 d4,d7			; (the pack can't go past what was read)
  1963  9e85 3b                 	tsc
  1964  9e86 18                 	clc
  1965  9e87 694200             	adc #66
  1966  9e8a 1b                 	tcs
  1967  9e8b 20766c             	jsr unpackfrom
  1968  9e8e 4c6004             	jmp ready
  1969                          @ce:
  1970  9e91 d402d400           	+PUSH32 d0			; an error with the file open: close it first
  1971  9e95 20bc9f             	jsr lsclose
  1972  9e98 688500688502       	+POP32 d0
  1973  9e9e 4c308c             	jmp ferr
  1974                          @om:
  1975  9ea1 20bc9f             	jsr lsclose
  1976  9ea4 a901004cc91c       	+ERROR E_OM
  1977                          
  1978                          ; is there room for D4.L bytes in the free memory (from D_STRTOP up to the temporary
  1979                          ; strings)? Out of memory if not
  1980                          lsroom:
  1981  9eaa a02000b7388540c8...	+LDD32 D_TMPPTR,t0
  1982  9eb7 a01c00b7388544c8...	+LDD32 D_STRTOP,t1
  1983  9ec4 38a540e5448540a5...	+SUB32 t1,t0
  1984  9ed1 a542c512d004a540...	+CMP32 d4,t0
  1985  9edb b006               	bcs +
  1986  9edd a901004cc91c       	+ERROR E_OM
  1987  9ee3 60                 +	rts
  1988                          
  1989                          ; OPEN the counted path at A1 with the LOAD/SAVE I/O buffer -> D5 = the ref_num, D0 = the
  1990                          ; error (Z set if none)
  1991                          lsopen:
  1992  9ee4 a90300             	lda #3
  1993  9ee7 8f000f00           	sta+3 FT
  1994  9eeb a20100             	ldx #1
  1995  9eee 20238c             	jsr put24
  1996  9ef1 a900a48524a91700...	+LDI32 MLI_LSBUF,a1
  1997  9efb a20400             	ldx #4
  1998  9efe 20238c             	jsr put24
  1999  9f01 a9c800             	lda #$c8
  2000  9f04 20e78b             	jsr mli
  2001  9f07 d00e               	bne +
  2002  9f09 af070f00           	lda+3 FT+7
  2003  9f0d 29ff00             	and #$00ff
  2004  9f10 8514               	sta d5
  2005  9f12 6416               	stz d5+2
  2006  9f14 a90000             	lda #0
  2007  9f17 60                 +	rts
  2008                          
  2009                          ; READ (A = $CA) or WRITE ($CB) D4.L bytes at A2 with ref_num D5, 32K at a time, then CLOSE
  2010                          ; -> D0 = the CLOSE's error, Z set if none. Another ProDOS error (or a READ that comes up
  2011                          ; short) closes the file and is a BASIC error, or with bit 8 of A set, comes back in D0 (Z
  2012                          ; clear). Keeps D4/D5/A2
  2013                          lsxfer:
  2014  9f18 8518               	sta d6
  2015  9f1a d412d410           	+PUSH32 d4
  2016  9f1e a528852ca52a852e   	+MOV32 a2,a3
  2017                          @l:
  2018  9f26 a5100512           	+TST32 d4
  2019  9f2a d003               	bne +
  2020  9f2c 828700             	brl @c
  2021  9f2f a512               +	lda d4+2
  2022  9f31 d007               	bne @big
  2023  9f33 a510               	lda d4
  2024  9f35 c90080             	cmp #$8000
  2025  9f38 9003               	bcc @n
  2026                          @big:
  2027  9f3a a90080             	lda #$8000
  2028                          @n:
  2029  9f3d 8508               	sta d2				; this piece
  2030  9f3f a90400             	lda #4
  2031  9f42 8f000f00           	sta+3 FT
  2032  9f46 a514               	lda d5
  2033  9f48 e220               	+A8
  2034  9f4a 8f010f00           	sta+3 FT+1
  2035  9f4e c220               	+A16
  2036  9f50 a52c8524a52e8526   	+MOV32 a3,a1
  2037  9f58 a20200             	ldx #2
  2038  9f5b 20238c             	jsr put24
  2039  9f5e a508               	lda d2
  2040  9f60 8f050f00           	sta+3 FT+5
  2041  9f64 a518               	lda d6
  2042  9f66 20e78b             	jsr mli
  2043  9f69 d02b               	bne @e
  2044  9f6b af070f00           	lda+3 FT+7
  2045  9f6f f01e               	beq @eof
  2046  9f71 8508               	sta d2
  2047  9f73 18                 	clc
  2048  9f74 652c               	adc a3
  2049  9f76 852c               	sta a3
  2050  9f78 a52e               	lda a3+2
  2051  9f7a 690000             	adc #0
  2052  9f7d 852e               	sta a3+2
  2053  9f7f 38                 	sec
  2054  9f80 a510               	lda d4
  2055  9f82 e508               	sbc d2
  2056  9f84 8510               	sta d4
  2057  9f86 a512               	lda d4+2
  2058  9f88 e90000             	sbc #0
  2059  9f8b 8512               	sta d4+2
  2060  9f8d 8097               	bra @l
  2061                          @eof:
  2062  9f8f a94c00             	lda #$4c			; (shorter than it said)
  2063  9f92 8500               	sta d0
  2064  9f94 6402               	stz d0+2
  2065                          @e:
  2066  9f96 d402d400           	+PUSH32 d0
  2067  9f9a 20bc9f             	jsr lsclose
  2068  9f9d 688500688502       	+POP32 d0
  2069  9fa3 a518               	lda d6
  2070  9fa5 290001             	and #$0100
  2071  9fa8 d003               	bne +
  2072  9faa 4c308c             	jmp ferr
  2073  9fad 688510688512       +	+POP32 d4
  2074  9fb3 a500               	lda d0
  2075  9fb5 60                 	rts
  2076                          @c:
  2077  9fb6 688510688512       	+POP32 d4
  2078                          	; fall into lsclose
  2079                          
  2080                          ; CLOSE ref_num D5 -> D0 = the error, Z set if none
  2081                          lsclose:
  2082  9fbc a90100             	lda #1
  2083  9fbf 8f000f00           	sta+3 FT
  2084  9fc3 a514               	lda d5
  2085  9fc5 e220               	+A8
  2086  9fc7 8f010f00           	sta+3 FT+1
  2087  9fcb c220               	+A16
  2088  9fcd a9cc00             	lda #$cc
  2089  9fd0 4ce78b             	jmp mli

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
    11  9fd3 209c42             	jsr textback			; (in a graphics mode the text wouldn't show)
    12  9fd6 2092a2             	jsr pgstart
    13  9fd9 20b60f             	jsr peek
    14  9fdc f00f               	beq @manual
    15  9fde a500               	lda d0
    16  9fe0 29ff00             	and #$00ff
    17  9fe3 c93a00             	cmp #':'
    18  9fe6 f005               	beq @manual
    19  9fe8 c9a200             	cmp #TK_ELSE
    20  9feb d00d               	bne @topic
    21                          @manual:
    22  9fed a930578520a91c00...	+LDI32 manual, a0
    23  9ff7 4c9ba2             	jmp pager
    24                          @topic:
    25                          	; the topic: a keyword (a token) or a word
    26  9ffa 18a5386980018524...	+LEAD D_WORD, a1
    27  a009 a500               	lda d0
    28  a00b 29ff00             	and #$00ff
    29  a00e c98000             	cmp #$80
    30  a011 9032               	bcc @word
    31  a013 e634d002e636       	+INC32 a5
    32  a019 c9ff00             	cmp #TK_EXT
    33  a01c d012               	bne @tk
    34  a01e a73429ff00         	+GETC a5
    35  a023 8500               	sta d0
    36  a025 e634d002e636       	+INC32 a5
    37  a02b 2072a2             	jsr kwname2
    38  a02e 8003               	bra @cp
    39                          @tk:
    40  a030 2067a2             	jsr kwname
    41                          @cp:
    42  a033 a00000             	ldy #0
    43  a036 e220               	+A8
    44                          @cpl:
    45  a038 b720               	lda [a0],y
    46  a03a 9724               	sta [a1],y
    47  a03c f003               	beq @cpe
    48  a03e c8                 	iny
    49  a03f 80f7               	bra @cpl
    50                          @cpe:
    51  a041 c220               	+A16
    52  a043 8062               	bra @find
    53                          @word:
    54  a045 a73429ff00         	+GETC a5
    55  a04a 8500               	sta d0
    56  a04c c92400             	cmp #'$'
    57  a04f f014               	beq @wc
    58  a051 c92500             	cmp #'%'
    59  a054 f00f               	beq @wc
    60  a056 c92600             	cmp #'&'
    61  a059 f00a               	beq @wc
    62  a05b 201610             	jsr islabel
    63  a05e b03f               	bcs @we
    64  a060 a500               	lda d0
    65  a062 29ff00             	and #$00ff
    66                          @wc:
    67  a065 c96100             	cmp #'a'
    68  a068 9008               	bcc @wu
    69  a06a c97b00             	cmp #'z'+1
    70  a06d b003               	bcs @wu
    71  a06f e91f00             	sbc #$20-1			; (carry clear)
    72                          @wu:
    73  a072 e220               	+A8
    74  a074 8724               	sta [a1]
    75  a076 c220               	+A16
    76  a078 e624d002e626       	+INC32 a1
    77  a07e e634d002e636       	+INC32 a5
    78  a084 18a53869a8018520...	+LEAD D_WORD+40, a0
    79  a093 a526c522d004a524...	+CMP32 a0, a1
    80  a09d 90a6               	bcc @word
    81                          @we:
    82  a09f e220               	+A8
    83  a0a1 a900               	lda #0
    84  a0a3 8724               	sta [a1]
    85  a0a5 c220               	+A16
    86                          @find:
    87  a0a7 a5348520a5368522   	+MOV32 a5, a0			; whatever else is on the statement (HELP FNX: FN)
    88  a0af 202710             	jsr skipstmt
    89  a0b2 a5208534a5228536   	+MOV32 a0, a5
    90  a0ba 18a5386980018520...	+LEAD D_WORD, a0
    91  a0c9 a72029ff00         	+GETC a0
    92  a0ce f068               	beq @none
    93  a0d0 a92ca28524a91d00...	+LEAC hp_kws, a1
    94  a0da 2054a2             	jsr strsame
    95  a0dd d003               	bne +
    96  a0df 82b300             	brl @list
    97                          +
    98                          	; the help table: names, an empty name, the text
    99  a0e2 a9161b8528a91c00...	+LDI32 helptab, a2
   100                          @l:
   101  a0ec 2035a2             	jsr hp_a2b
   102  a0ef f047               	beq @none			; the end of the table
   103  a0f1 640c               	stz d3				; matched
   104                          @n:
   105  a0f3 2035a2             	jsr hp_a2b
   106  a0f6 f026               	beq @ne
   107  a0f8 18a5386980018520...	+LEAD D_WORD, a0
   108  a107 a5288524a52a8526   	+MOV32 a2, a1
   109  a10f 2054a2             	jsr strsame
   110  a112 d005               	bne @ns
   111  a114 a90100             	lda #1
   112  a117 850c               	sta d3
   113                          @ns:
   114  a119 203ba2             	jsr hp_skip
   115  a11c 80d5               	bra @n
   116                          @ne:
   117  a11e e628d002e62a       	+INC32 a2			; the text
   118  a124 a50c               	lda d3
   119  a126 d005               	bne @show
   120  a128 203ba2             	jsr hp_skip
   121  a12b 80bf               	bra @l
   122                          @show:
   123  a12d a5288520a52a8522   	+MOV32 a2, a0
   124  a135 4c9ba2             	jmp pager
   125                          @none:
   126  a138 20190e             	jsr pstr
   127  a13b 4e6f2068656c7020...	!tx "No help for ",0
   128  a148 18a5386980018520...	+LEAD D_WORD, a0
   129  a157 20480e             	jsr puts
   130  a15a 20190e             	jsr pstr
   131  a15d 2e2048454c50204b...	!tx ". HELP KEYWORDS lists what there is, HELP the manual.",13,0
   132  a194 60                 	rts
   133                          @list:
   134                          	; HELP KEYWORDS: every name in the help table, in columns
   135  a195 20190e             	jsr pstr
   136  a198 48454c5020697320...	!tx "HELP is there for these (HELP name):",13,0
   137  a1be a9161b8528a91c00...	+LDI32 helptab, a2
   138  a1c8 6410               	stz d4				; column
   139  a1ca a24200             	ldx #66				; the last column a name can start in
   140  a1cd 2049a2             	jsr hp_vm9
   141  a1d0 f003               	beq +
   142  a1d2 a21a00             	ldx #26
   143  a1d5 861c               +	stx d7
   144                          @ll:
   145  a1d7 2035a2             	jsr hp_a2b
   146  a1da f04d               	beq @le
   147                          @ln:
   148  a1dc 2035a2             	jsr hp_a2b
   149  a1df f03d               	beq @lt
   150  a1e1 a5288520a52a8522   	+MOV32 a2, a0
   151  a1e9 a51c               	lda d7				; a new row?
   152  a1eb c510               	cmp d4
   153  a1ed b005               	bcs @lp
   154  a1ef 20fc0d             	jsr crlf
   155  a1f2 6410               	stz d4
   156                          @lp:
   157  a1f4 20480e             	jsr puts
   158                          @lsk:
   159  a1f7 e610               	inc d4
   160  a1f9 2035a2             	jsr hp_a2b
   161  a1fc 08                 	php
   162  a1fd e628d002e62a       	+INC32 a2
   163  a203 28                 	plp
   164  a204 d0f1               	bne @lsk
   165                          @lpad:
   166  a206 a510               	lda d4				; to the next 13 column stop
   167                          @lm:
   168  a208 c90d00             	cmp #13
   169  a20b 9005               	bcc @lr
   170  a20d e90d00             	sbc #13
   171  a210 80f6               	bra @lm
   172                          @lr:
   173  a212 c90000             	cmp #0
   174  a215 f0c5               	beq @ln
   175  a217 20010e             	jsr space
   176  a21a e610               	inc d4
   177  a21c 80e8               	bra @lpad
   178                          @lt:
   179  a21e e628d002e62a       	+INC32 a2			; skip the text
   180  a224 203ba2             	jsr hp_skip
   181  a227 80ae               	bra @ll
   182                          @le:
   183  a229 4cfc0d             	jmp crlf
   184                          
   185                          hp_kws:
   186  a22c 4b4559574f524453...	!tx "KEYWORDS",0
   187                          
   188                          ; A = the byte at A2 (Z set if it's 0)
   189                          hp_a2b:
   190  a235 a728               	lda [a2]
   191  a237 29ff00             	and #$00ff
   192  a23a 60                 	rts
   193                          
   194                          ; move A2 past the zero that ends the string at A2
   195                          hp_skip:
   196  a23b a728               	lda [a2]
   197  a23d e628d002e62a       	+INC32 a2
   198  a243 29ff00             	and #$00ff
   199  a246 d0f3               	bne hp_skip
   200  a248 60                 	rts
   201                          
   202                          ; Z set if IO_VIDMODE is 9 (80 columns)
   203                          hp_vm9:
   204  a249 e220               	+A8
   205  a24b af20fc1b           	lda IO_VIDMODE
   206  a24f c909               	cmp #9
   207  a251 c220               	+A16
   208  a253 60                 	rts
   209                          
   210                          ; are the zero terminated strings at A0 and A1 the same? Z set if so. keeps A2
   211                          ; (A0 and A1 are kept too)
   212                          strsame:
   213  a254 a00000             	ldy #0
   214  a257 e220               	+A8
   215                          @l:
   216  a259 b720               	lda [a0],y
   217  a25b d724               	cmp [a1],y
   218  a25d d005               	bne @r
   219  a25f c8                 	iny
   220  a260 c900               	cmp #0
   221  a262 d0f5               	bne @l
   222                          @r:
   223  a264 c220               	+A16
   224  a266 60                 	rts
   225                          
   226                          ; the name of token D0 -> A0
   227                          kwname:
   228  a267 a500               	lda d0
   229  a269 297f00             	and #$7f
   230  a26c aa                 	tax
   231  a26d a09414             	ldy #kwtab
   232  a270 800a               	bra hp_kwn
   233                          ; the name of two byte token D0 (the TX_ number) -> A0
   234                          kwname2:
   235  a272 a500               	lda d0
   236  a274 291f00             	and #$1f
   237  a277 3a                 	dec
   238  a278 aa                 	tax
   239  a279 a0a513             	ldy #kwtab2
   240                          ; A0 = the address of string X (from 0) of the table at Y (in the code bank)
   241                          hp_kwn:
   242  a27c ca                 	dex
   243  a27d 300b               	bmi @d
   244                          @s:
   245  a27f b90000             	lda+2 0,y
   246  a282 c8                 	iny
   247  a283 29ff00             	and #$00ff
   248  a286 d0f7               	bne @s
   249  a288 80f2               	bra hp_kwn
   250                          @d:
   251  a28a 8420               	sty a0
   252  a28c a91d00             	lda #CB >> 16
   253  a28f 8522               	sta a0+2
   254  a291 60                 	rts
   255                          
   256                          ; the pager: start counting rows (D_PGROW) for a new piece of text
   257                          pgstart:
   258  a292 a90000             	lda #0
   259  a295 a064079738         	+STD D_PGROW
   260  a29a 60                 	rts
   261                          
   262                          ; print the text at A0 (lines end with 10, the text with 0), word wrapped to the screen
   263                          ; width (a long line's next lines keep its indent), stopping every screenful for a key:
   264                          ; space goes on, anything else stops
   265                          pager:
   266  a29b a5208528a522852a   	+MOV32 a0, a2
   267  a2a3 a24f00             	ldx #79				; the width we fill (one less than the screen's)
   268  a2a6 2049a2             	jsr hp_vm9
   269  a2a9 f003               	beq +
   270  a2ab a22700             	ldx #39
   271  a2ae 8614               +	stx d5
   272                          @line:
   273  a2b0 2035a2             	jsr hp_a2b
   274  a2b3 d001               	bne +
   275  a2b5 60                 	rts
   276                          +
   277                          	; the indent
   278  a2b6 6410               	stz d4
   279                          @in:
   280  a2b8 2035a2             	jsr hp_a2b
   281  a2bb c92000             	cmp #' '
   282  a2be d00a               	bne @ie
   283  a2c0 e628d002e62a       	+INC32 a2
   284  a2c6 e610               	inc d4
   285  a2c8 80ee               	bra @in
   286                          @ie:
   287  a2ca a514               	lda d5
   288  a2cc 4a                 	lsr
   289  a2cd c510               	cmp d4				; at most half the width
   290  a2cf b002               	bcs @is
   291  a2d1 8510               	sta d4
   292                          @is:
   293  a2d3 a510               	lda d4
   294  a2d5 850c               	sta d3				; column
   295  a2d7 206da3             	jsr @indent
   296                          @w:
   297                          	; spaces before the next word
   298  a2da 6404               	stz d1
   299                          @sp:
   300  a2dc 2035a2             	jsr hp_a2b
   301  a2df c92000             	cmp #' '
   302  a2e2 d00a               	bne @wl
   303  a2e4 e628d002e62a       	+INC32 a2
   304  a2ea e604               	inc d1
   305  a2ec 80ee               	bra @sp
   306                          @wl:
   307                          	; the word's length
   308  a2ee a00000             	ldy #0
   309                          @wlc:
   310  a2f1 b728               	lda [a2],y
   311  a2f3 29ff00             	and #$00ff
   312  a2f6 f00d               	beq @wle
   313  a2f8 c90a00             	cmp #10
   314  a2fb f008               	beq @wle
   315  a2fd c92000             	cmp #' '
   316  a300 f003               	beq @wle
   317  a302 c8                 	iny
   318  a303 80ec               	bra @wlc
   319                          @wle:
   320  a305 8408               	sty d2
   321  a307 98                 	tya
   322  a308 f04c               	beq @eol			; the end of the line
   323  a30a 18                 	clc
   324  a30b 650c               	adc d3
   325  a30d 6504               	adc d1
   326  a30f c514               	cmp d5
   327  a311 f016               	beq @fit
   328  a313 9014               	bcc @fit
   329  a315 a50c               	lda d3				; doesn't fit: on the next line (unless it's the first word)
   330  a317 c510               	cmp d4
   331  a319 f00e               	beq @fit
   332  a31b 207da3             	jsr @nl
   333  a31e 304c               	bmi @stop
   334  a320 a510               	lda d4
   335  a322 850c               	sta d3
   336  a324 206da3             	jsr @indent
   337  a327 6404               	stz d1
   338                          @fit:
   339  a329 a50c               	lda d3
   340  a32b 18                 	clc
   341  a32c 6504               	adc d1
   342  a32e 850c               	sta d3
   343                          @fs:
   344  a330 a504               	lda d1
   345  a332 f007               	beq @fw
   346  a334 c604               	dec d1
   347  a336 20010e             	jsr space
   348  a339 80f5               	bra @fs
   349                          @fw:
   350  a33b a50c               	lda d3
   351  a33d 18                 	clc
   352  a33e 6508               	adc d2
   353  a340 850c               	sta d3
   354                          @fc:
   355  a342 2035a2             	jsr hp_a2b
   356  a345 8500               	sta d0
   357  a347 e628d002e62a       	+INC32 a2
   358  a34d 205f0d             	jsr putc
   359  a350 c608               	dec d2
   360  a352 d0ee               	bne @fc
   361  a354 8084               	bra @w
   362                          @eol:
   363  a356 2035a2             	jsr hp_a2b
   364  a359 c90a00             	cmp #10
   365  a35c d006               	bne @el
   366  a35e e628d002e62a       	+INC32 a2
   367                          @el:
   368  a364 207da3             	jsr @nl
   369  a367 3003               	bmi @stop
   370  a369 8244ff             	brl @line
   371                          @stop:
   372  a36c 60                 	rts
   373                          ; the indent: D4 spaces
   374                          @indent:
   375  a36d a510               	lda d4
   376  a36f 8500               	sta d0
   377                          @ii:
   378  a371 a500               	lda d0
   379  a373 f007               	beq @ir
   380  a375 c600               	dec d0
   381  a377 20010e             	jsr space
   382  a37a 80f5               	bra @ii
   383                          @ir:
   384  a37c 60                 	rts
   385                          ; a new line, and a pause when the screen is full. N set if the reader wants to stop
   386                          @nl:
   387  a37d 20fc0d             	jsr crlf
   388  a380 a90100             	lda #1
   389  a383 8500               	sta d0
   390  a385 6402               	stz d0+2
   391                          	; (falls into pgrows)
   392                          
   393                          ; D0 more rows have been printed: pause if that fills the screen. N set (D0 = -1) if
   394                          ; the reader wants to stop. keeps D1-D7/A0-A6
   395                          pgrows:
   396  a387 a06407b738         	+LDD D_PGROW
   397  a38c 18                 	clc
   398  a38d 6500               	adc d0
   399  a38f 9738               	sta [a6],y
   400  a391 a22100             	ldx #33				; rows before a pause
   401  a394 2049a2             	jsr hp_vm9
   402  a397 f003               	beq +
   403  a399 a21000             	ldx #16
   404  a39c a06407b738         +	+LDD D_PGROW			; (doesn't change X)
   405  a3a1 8600               	stx d0
   406  a3a3 c500               	cmp d0
   407  a3a5 9047               	bcc pg_ok
   408  a3a7 a90000             	lda #0
   409  a3aa 9738               	sta [a6],y
   410                          ; "-- press space for more --": N set (D0 = -1) if a key other than space was pressed
   411                          pgpause:
   412  a3ac d422d420           	+PUSH32 a0
   413  a3b0 a9fea38520a91d00...	+LEAC pg_more, a0
   414  a3ba 20480e             	jsr puts
   415  a3bd 20f80e             	jsr getkey
   416  a3c0 d400               	pei (d0)
   417  a3c2 a9fea38520a91d00...	+LEAC pg_more, a0		; rub the prompt out
   418                          @rub:
   419  a3cc a72029ff00         	+GETC a0
   420  a3d1 f00b               	beq @rd
   421  a3d3 20190e             	jsr pstr
   422  a3d6 08200800           	!tx 8," ",8,0
   423  a3da e620               	inc a0
   424  a3dc 80ee               	bra @rub
   425                          @rd:
   426  a3de fa                 	plx
   427  a3df 688520688522       	+POP32 a0
   428  a3e5 8a                 	txa
   429  a3e6 29ff00             	and #$00ff
   430  a3e9 c92000             	cmp #' '
   431  a3ec d008               	bne pg_no
   432                          pg_ok:
   433  a3ee 6400               	stz d0
   434  a3f0 6402               	stz d0+2
   435  a3f2 a90000             	lda #0
   436  a3f5 60                 	rts
   437                          pg_no:
   438  a3f6 a9ffff             	lda #$ffff
   439  a3f9 8500               	sta d0
   440  a3fb 8502               	sta d0+2
   441  a3fd 60                 	rts
   442                          pg_more:
   443  a3fe 2d2d207072657373...	!tx "-- press space for more --",0

; ******** Source: b816.a
    35                          	; HELP
    36                          
    37                          codeend
    38                          !if codeend > $10000 {
    39                          	!error "the code doesn't fit in bank $1D"
    40                          }
