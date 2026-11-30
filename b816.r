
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
    36                          FP_INIT = IO+$40	; FP commands: bit 6 = 0 FACC / 1 FARG, $20 = 80 bit
    37                          FP_MUL = IO+$42
    38                          FP_DIV = IO+$43
    39                          FP_ADD = IO+$44
    40                          FP_SUB = IO+$45
    41                          FP_LN = IO+$46
    42                          FP_ILOAD = IO+$47
    43                          FP_EXP = IO+$49
    44                          FP_SIN = IO+$4a
    45                          FP_COS = IO+$4b
    46                          FP_TAN = IO+$4c
    47                          FP_ATN = IO+$4d
    48                          FP_POW = IO+$4e
    49                          FP_CMP = IO+$4f
    50                          FP_FROMA = IO+$50
    51                          FP_TOA = IO+$51
    52                          FP_FUNC = IO+$52	; low bits: 0 log10 1 sqrt 2 abs 3 neg 4 floor 5 ceil 6 trunc 7 round 8 asin 9 acos
    53                          FP_CLASS = IO+$53	; FPCOND: 1 zero, 2 negative, $10 NaN, $20 infinite
    54                          FP_ISAVEC = IO+$54	; to FPINT, FPCOND $20 if out of range
    55                          FP_TOAF = IO+$55	; fixed point text, low bits = decimals
    56                          FP_TOAE = IO+$56	; exponent text
    57                          FPCOND = $1bfcbf
    58                          FPASCII = $1bfcc0
    59                          FPINT = $1bfcd8
    60                          FPACC = $1bfce0
    61                          FPARG = $1bfcf0
    62                          X = $20	; extended (80 bit) operation on FACC
    63                          XA = $60	; extended operation on FARG
    64                          
    65                          BRKKEY = 26	; Ctrl-Z stops a program (Ctrl-C belongs to tconsole)
    66                          DEF_LOMEM = $10000
    67                          DEF_HIMEM = $16ffff
    68                          RAMTOP = $180000	; video memory starts here
    69                          X1CEND = $200000	; the end of memory (UNPACK can read the ROM too)
    70                          
    71                          ; ---------------------------------------------------------------- internal variables (at LOMEM, A6)
    72                          
    73                          D_MAGIC = 0
    74                          D_LOMEM = 4	; where this block was set up (checked by the warm start)
    75                          D_HIMEM = 8	; HIMEM as given (last usable byte)
    76                          D_MEMTOP = 12	; HIMEM+1, even: the variable table grows down from here
    77                          D_PRGEND = 16	; the zero word that ends the program
    78                          D_VARBOT = 20	; bottom of the variable table
    79                          D_STRBOT = 24	; string heap: start
    80                          D_STRTOP = 28	; string heap: next free byte
    81                          D_TMPPTR = 32	; temporary strings: grow down from VARBOT, reset every statement
    82                          D_GARBAGE = 36	; bytes of dead strings in the heap
    83                          D_CURLIN = 40	; line being run (D_DIRBUF for a direct command)
    84                          D_STMT = 44	; start of the statement being run
    85                          D_CSP = 48	; control stack pointer (grows down)
    86                          D_DATLIN = 52	; READ position: line,
    87                          D_DATPTR = 56	; and text pointer
    88                          D_CONTLIN = 60	; CONT: line,
    89                          D_CONTPTR = 64	; and text pointer (0 = can't continue)
    90                          D_GCROOT = 68	; garbage collection: one more string pointer to update
    91                          D_FORVAR = 72	; FOR: variable address
    92                          D_INSAVE = 76	; INPUT: start of the statement, to redo it
    93                          D_SWDEFP = 80	; SWITCH: DEFAULT text pointer (0 = none),
    94                          D_SWDEFL = 84	; and line
    95                          D_SLIF = 88	; .b running the THEN part of a one line IF
    96                          D_TRACE = 89	; .b TRON
    97                          D_DATIN = 90	; .b READ: 0 = find a DATA statement, 1 = at its first item, 2 = after an item
    98                          D_FORKIND = 92	; .w FOR: variable kind
    99                          D_NAMELEN = 94	; .w name just parsed
   100                          D_NAME = 96	; 32 bytes
   101                          D_VA = 128	; value accumulator (16 bytes)
   102                          D_VB = 144	; left operand
   103                          D_VC = 160	; scratch value
   104                          D_VZERO = 176	; 16 zero bytes: the value of a missing array element
   105                          D_SWVAL = 192	; SWITCH value
   106                          D_FORLIM = 208	; FOR limit
   107                          D_FORSTEP = 224	; FOR step
   108                          D_WORK = 240	; 8 bytes
   109                          D_NUMBUF = 256	; 64 bytes: number to text
   110                          D_SCRATCH = 320	; 64 bytes: text to number
   111                          D_WORD = 384	; 64 bytes: keyword being crunched
   112                          D_GARG = 448	; 8 longs: graphics statement arguments
   113                          D_GCNT = 480	; .w how many
   114                          D_GRCOLOR = 482	; .w GRCOLOR
   115                          D_GW = 484	; .w screen width in pixels
   116                          D_GH = 486	; .w height
   117                          D_GROW = 488	; .w bytes per row
   118                          D_GDEEP = 490	; .b 1 = 4096 colors (2 bytes per pixel)
   119                          D_INBUF = 512	; 256 bytes: input line
   120                          D_ONERR = 1800	; ON ERROR GOTO line
   121                          D_ERRLIN = 1804	; the line (pointer) of the last trapped error
   122                          D_ERRSTMT = 1808	; and its statement
   123                          D_FNFRAME = 1812	; the innermost FN call's parameters (0 = none)
   124                          D_UFMT = 1816	; PRINT USING: the format,
   125                          D_UFLEN = 1820	; its length,
   126                          D_UPOS = 1824	; where we are in it
   127                          D_ERRNUM = 1828	; ERR
   128                          D_ERRLINE = 1832	; ERL
   129                          D_ERRCODE = 1836	; .w the error (our number)
   130                          D_ONERRF = 1838	; .b ON ERROR is set
   131                          D_INERR = 1839	; .b running an error handler
   132                          D_UNL = 1840	; .b PRINT USING: no new line at the end
   133                          D_UTYPE = 1841	; .b field: 1 number, 2 !, 3 \ \, 4 &
   134                          D_UBEF = 1842	; .w positions before the point
   135                          D_UDIG = 1844	; .w # positions before the point
   136                          D_UDEC = 1846	; .w digits after the point
   137                          D_UPT = 1848	; .b there is a point
   138                          D_UCOMMA = 1849	; .b commas
   139                          D_UPLUS = 1850	; .b leading +
   140                          D_UTRAIL = 1851	; .b trailing sign: 1 -, 2 +
   141                          D_USTAR = 1852	; .b ** fill
   142                          D_UDOLLAR = 1853	; .b $
   143                          D_UEXP = 1854	; .b ^^^^
   144                          D_UWID = 1856	; .w \ \ width
   145                          D_RNEW = 1860	; RENUM: new first number,
   146                          D_RFROM = 1864	; from this old line,
   147                          D_RSTEP = 1868	; step
   148                          D_LBLCNT = 1872	; .w labels in the cache
   149                          D_LBLOK = 1874	; .b 0 = no cache, 1 = all labels in it, 2 = too many for it
   150                          D_STMTSP = 1876	; the stack pointer each statement starts with
   151                          D_TMPBASE = 1880	; temporary strings start here (0 = at VARBOT)
   152                          D_GCFLOOR = 1884	; garbage collection leaves the heap below this alone (0 = none)
   153                          D_CALLFR = 1888	; the innermost multi-line FN/PROC call's frame (0 = none)
   154                          D_PGROW = 1892	; .w HELP's pager: rows since the last pause
   155                          D_GRAD = 1894	; .b drawing a gradient: pset works out each pixel's color
   156                          D_GDX = 1896	; gradient: the change along x (fixed point, 4096 = 1)
   157                          D_GDY = 1898	; .w and along y
   158                          D_GMIN = 1924	; the value at the start color (64 bits)
   159                          D_GRANGE = 1932	; from there to the end color (64 bits)
   160                          D_ECX = 1940	; big ellipses: the middle x (a float, 10 bytes),
   161                          D_ECY = 1952	; the middle y,
   162                          D_EA = 1964	; half the width,
   163                          D_EB = 1976	; half the height,
   164                          D_ET = 1988	; and a scratch value
   165                          D_OUTPTR = 2000	; when not 0, putc writes here instead (MLIST)
   166                          D_INGP = 2004	; INGEST: where it is in the text,
   167                          D_INGN = 2008	; lines taken in,
   168                          D_INGL = 2012	; and the text line it's on
   169                          D_GSHIFT = 1908	; .w shift that brings the range under 65536
   170                          D_GRNG16 = 1910	; .w the range shifted
   171                          D_GC1 = 1912	; 3 bytes: the start color's red, green, blue
   172                          D_GDR = 1916	; .w end - start: red
   173                          D_GDG = 1918	; .w green
   174                          D_GDB = 1920	; .w blue
   175                          D_NODITHER = 1922	; .b DITHER 0 (zero, the start: gradients are dithered)
   176                          D_CRUNCH = 768	; 512 bytes: crunched program line
   177                          D_DIRBUF = 1280	; a direct command as a line: length, $ffff, text, then a zero word
   178                          D_CSTBOT = 2048	; control stack
   179                          D_CSTTOP = 10240
   180                          D_LBLTAB = 10240	; label cache: LBLMAX entries of LB_SIZE
   181                          D_SIZE = 16384	; the program starts here
   182                          
   183                          ; label cache entries (built when a label is first looked up, dropped when the program
   184                          ; or the variables are cleared)
   185                          LB_NAME = 0	; the name, in the program text (after the *)
   186                          LB_LINE = 4	; the line it starts
   187                          LB_HASH = 8	; .w
   188                          LB_LEN = 10	; .w
   189                          LB_SIZE = 12
   190                          LBLMAX = (D_SIZE-D_LBLTAB)/LB_SIZE
   191                          
   192                          MAXLINE = 500	; crunched line length limit
   193                          
   194                          ; an FN call's parameters, on the stack: entries are laid out like variables
   195                          FN_PREV = 0	; the call outside this one
   196                          FN_CNT = 4	; .w parameters
   197                          FN_KIND = 6	; .w the function's kind
   198                          FN_CALLER = 8	; the caller's text pointer
   199                          FN_EXPR = 12	; the definition's expression
   200                          FN_ENT = 16
   201                          FN_ESIZE = 56	; size.l, kind.b, namelen.b, name (32), data (16)
   202                          FN_MAX = 8
   203                          FN_SIZE = FN_ENT+FN_MAX*FN_ESIZE
   204                          
   205                          ; a program line: length.w (whole line, even), number.l, the crunched text, a zero
   206                          LNUM = 2	; offset of the line number
   207                          LH = 6	; offset of the text
   208                          DIRECT = $ffffffff	; the line number of a direct command
   209                          
   210                          ; values: a 16 byte block. +0 type.w, +4 data: int64 (hi.l, lo.l), 80 bit float (Intel
   211                          ; byte order, 10 bytes), or string (pointer.l, length.l)
   212                          T_INT = 1
   213                          T_FLT = 2
   214                          T_STR = 3
   215                          
   216                          ; variable kinds (the suffix): %, &, none, $. Bit 7 set = array
   217                          K_INT = 1	; 32 bit integer (4 bytes)
   218                          K_LONG = 2	; 64 bit integer (8 bytes)
   219                          K_FLT = 3	; 80 bit float (10 bytes)
   220                          K_STR = 4	; string descriptor: pointer.l, length.l (8 bytes)
   221                          
   222                          ; variable table entry: size.l, kind.b, namelen.b, name (padded to even), data
   223                          ; array data: ndims.w, count.l * ndims, elements
   224                          ; string heap block: owner.l (the descriptor), length.l, the characters (padded to even)
   225                          
   226                          ; control stack frames
   227                          FRAME = 52
   228                          F_FOR = 1
   229                          F_GOSUB = 2
   230                          F_WHILE = 3
   231                          F_REPEAT = 4
   232                          F_CALL = 5	; a multi-line FN/PROC is running (RETURN, NEXT, FOR stop here)
   233                          FR_TYPE = 0	; .w
   234                          FR_KIND = 2	; .w FOR: variable kind
   235                          FR_VAR = 4	; FOR: variable address
   236                          FR_LINE = 8
   237                          FR_TEXT = 12
   238                          FR_LIMIT = 16	; FOR: limit value (16)
   239                          FR_STEP = 32	; FOR: step value (16)
   240                          FR_SLIF = 48	; .b
   241                          
   242                          ; operators for binop
   243                          OP_ADD = 1
   244                          OP_SUB = 2
   245                          OP_MUL = 3
   246                          OP_DIV = 4
   247                          OP_IDIV = 5
   248                          OP_MOD = 6
   249                          OP_POW = 7
   250                          OP_AND = 8
   251                          OP_OR = 9
   252                          OP_XOR = 10
   253                          OP_REL = 16	; relational: OP_REL + mask of 1 = equal, 2 = less, 4 = greater
   254                          OP_EQ = OP_REL+1
   255                          OP_LT = OP_REL+2
   256                          OP_LE = OP_REL+3
   257                          OP_GT = OP_REL+4
   258                          OP_GE = OP_REL+5
   259                          OP_NE = OP_REL+6
   260                          
   261                          ; error numbers (index into errmsgs)
   262                          E_SN = 0	; syntax
   263                          E_OM = 1	; out of memory
   264                          E_US = 2	; undefined statement (line)
   265                          E_TM = 3	; type mismatch
   266                          E_OV = 4	; overflow
   267                          E_DZ = 5	; division by zero
   268                          E_FC = 6	; illegal function call
   269                          E_NF = 7	; NEXT without FOR
   270                          E_RG = 8	; RETURN without GOSUB
   271                          E_OD = 9	; out of data
   272                          E_BS = 10	; bad subscript
   273                          E_DD = 11	; redimensioned array
   274                          E_LS = 12	; string too long
   275                          E_CN = 13	; can't continue
   276                          E_ST = 14	; formula too complex
   277                          E_WW = 15	; WEND without WHILE
   278                          E_UR = 16	; UNTIL without REPEAT
   279                          E_WH = 17	; WHILE without WEND
   280                          E_IF = 18	; IF without ENDIF
   281                          E_SW = 19	; SWITCH without ENDSWITCH
   282                          E_LL = 20	; line too long
   283                          E_UF = 21	; undefined function
   284                          E_RW = 22	; RESUME without error
   285                          E_UP = 23	; unprintable error (ERROR n with a number BASIC doesn't use)
   286                          E_ID = 24	; illegal direct
   287                          E_UL = 25	; undefined label
   288                          E_AN = 26	; array not dimensioned
   289                          E_DF = 27	; DEF without END FN/END PROC
   290                          E_EF = 28	; END FN without RETURN
   291                          E_EP = 29	; END PROC without PROC
   292                          E_NP = 30	; not a packed program (or a damaged one)
   293                          E_PV = 31	; packed by a different version of BASIC
   294                          
   295                          ; ---------------------------------------------------------------- tokens
   296                          
   297                          TK_END = $80	; statements, in the order of stmttab
   298                          TK_FOR = $81
   299                          TK_NEXT = $82
   300                          TK_DATA = $83
   301                          TK_INPUT = $84
   302                          TK_DIM = $85
   303                          TK_READ = $86
   304                          TK_LET = $87
   305                          TK_GOTO = $88
   306                          TK_RUN = $89
   307                          TK_IF = $8a
   308                          TK_RESTORE = $8b
   309                          TK_GOSUB = $8c
   310                          TK_RETURN = $8d
   311                          TK_REM = $8e
   312                          TK_STOP = $8f
   313                          TK_ON = $90
   314                          TK_POKE = $91
   315                          TK_PRINT = $92
   316                          TK_CONT = $93
   317                          TK_LIST = $94
   318                          TK_CLEAR = $95
   319                          TK_NEW = $96
   320                          TK_CLS = $97
   321                          TK_LOCATE = $98
   322                          TK_COLOR = $99
   323                          TK_WHILE = $9a
   324                          TK_WEND = $9b
   325                          TK_REPEAT = $9c
   326                          TK_UNTIL = $9d
   327                          TK_SWITCH = $9e
   328                          TK_CASE = $9f
   329                          TK_DEFAULT = $a0
   330                          TK_ENDSWITCH = $a1
   331                          TK_ELSE = $a2
   332                          TK_ENDIF = $a3
   333                          TK_CALL = $a4
   334                          TK_MONITOR = $a5
   335                          TK_BYE = $a6
   336                          TK_DELETE = $a7
   337                          TK_RANDOMIZE = $a8
   338                          TK_TRON = $a9
   339                          TK_TROFF = $aa
   340                          TK_LINE = $ab
   341                          TK_APOS = $ac	; ' (a REM)
   342                          TK_LOMEM = $ad
   343                          TK_HIMEM = $ae
   344                          TK_GR = $af
   345                          TK_TEXT = $b0
   346                          TK_GRCLS = $b1
   347                          TK_PLOT = $b2
   348                          TK_GRCOLOR = $b3
   349                          TK_RECTANGLE = $b4
   350                          TK_CIRCLE = $b5
   351                          TK_FILLRECT = $b6
   352                          TK_FILLCIRCLE = $b7
   353                          TK_DEF = $b8
   354                          TK_SWAP = $b9
   355                          TK_RENUM = $ba
   356                          TK_RESUME = $bb
   357                          TK_ERROR = $bc
   358                          TK_ELSEIF = $bd
   359                          TK_LABELS = $be
   360                          TK_ARRAYS = $bf
   361                          TK_PROC = $c0
   362                          TK_LASTST = $c0	; last statement token
   363                          TK_THEN = $c1	; other keywords
   364                          TK_TO = $c2
   365                          TK_STEP = $c3
   366                          TK_AND = $c4
   367                          TK_OR = $c5
   368                          TK_XOR = $c6
   369                          TK_NOT = $c7
   370                          TK_MOD = $c8
   371                          TK_TAB = $c9
   372                          TK_SPC = $ca
   373                          TK_USING = $cb
   374                          TK_FN = $cc
   375                          TK_FIRSTFN = $cd	; functions, in the order of fntab
   376                          TK_EXT = $ff	; a two byte token: $ff, then TX_... (1-31, so it never
   377                          					; looks like another token, a quote, a colon or an end of line)
   378                          TX_TIMEGET = 1	; the statement
   379                          TX_FIRSTFN = 2	; then functions, in the order of fntab2
   380                          TX_LASTFN = 11
   381                          TX_HELP = 12	; a statement
   382                          TX_PACK = 13	; a statement
   383                          TX_UNPACK = 14	; a statement
   384                          TX_GRADRECT = 15	; a statement
   385                          TX_GRADCIRCLE = 16	; a statement
   386                          TX_DITHER = 17	; a statement
   387                          TX_DRAWTEXT = 18	; a statement
   388                          TX_TEXTWIDTH = 19	; a function
   389                          TX_MLIST = 20	; a statement
   390                          TX_INGEST = 21	; a statement
   391                          
   392                          ; PACK/UNPACK: a packed program starts with "IMLBPROG", then this (change it whenever
   393                          ; keywords are renumbered, so a pack from an older BASIC isn't misread), the length of
   394                          ; the lines and their checksum, then the lines as they are stored
   395                          PACKVER = 1
   396                          PK_HDR = 20	; header size
   397                          TK_MID = TK_FIRSTFN+27
   398                          TK_LASTFN = $f6
   399                          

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
     1                          manual = $1c0000 + $4dea
     2                          font = $1c0000 + $d200
     3                          fontend = $1c0000 + $d5c0
     4                          helptab = $1c0000 + $1916
     5                          dataend = $1c0000 + $d5c0

; ******** Source: b816.a
    13                          
    14                          	* = $0000
    15                          	!al
    16                          	!rl
    17  0000 4c7401             	jmp cold			; $1D0000
    18  0003 ea                 	nop
    19  0004 4c9b01             	jmp warm			; $1D0004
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
    34  018f 203503             	jsr setup
    35  0192 205c0c             	jsr do_new
    36  0195 20a703             	jsr banner
    37  0198 4c0c04             	jmp ready
    38                          
    39                          warm:
    40  019b 206901             	jsr cr_enter
    41  019e a2ffdf             	ldx #STACKTOP
    42  01a1 9a                 	txs
    43  01a2 af001000           	lda+3 BPTR			; where BASIC was last
    44  01a6 8538               	sta a6
    45  01a8 af021000           	lda+3 BPTR+2
    46  01ac 853a               	sta a6+2
    47  01ae 205e02             	jsr checkblock
    48  01b1 f00f               	beq @ok
    49  01b3 a900008538a90100...	+LDI32 DEF_LOMEM, a6		; or the default place (an image just loaded with bload)
    50  01bd 205e02             	jsr checkblock
    51  01c0 d0b2               	bne cold
    52                          @ok:
    53  01c2 200e02             	jsr cr_setbptr
    54  01c5 20a402             	jsr checkprog			; the program could have been changed from outside
    55  01c8 f02a               	beq @same
    56  01ca 205f0d             	jsr pstr
    57  01cd 50726f6772616d20...	!tx "Program changed: variables cleared",13,0
    58  01f1 207c0c             	jsr clear_all
    59                          @same:
    60  01f4 a05207e220a90097...	+CLRDB D_LBLOK
    61  01ff a04000             	ldy #D_CONTPTR
    62  0202 204302             	jsr cr_sty0
    63  0205 201b02             	jsr cr_cspinit
    64  0208 20a703             	jsr banner
    65  020b 4c0c04             	jmp ready
    66                          
    67                          ; BPTR = A6
    68                          cr_setbptr:
    69  020e a538               	lda a6
    70  0210 8f001000           	sta+3 BPTR
    71  0214 a53a               	lda a6+2
    72  0216 8f021000           	sta+3 BPTR+2
    73  021a 60                 	rts
    74                          
    75                          ; D_CSP = the top of the control stack
    76                          cr_cspinit:
    77  021b 18a5386900288520...	+LEAD D_CSTTOP, a0
    78  022a a03000             	ldy #D_CSP
    79                          	; fall into cr_puta0
    80                          
    81                          ; the long at [A6],Y = A0
    82                          cr_puta0:
    83  022d a520               	lda a0
    84  022f 9738               	sta [a6],y
    85  0231 c8                 	iny
    86  0232 c8                 	iny
    87  0233 a522               	lda a0+2
    88  0235 9738               	sta [a6],y
    89  0237 60                 	rts
    90                          
    91                          ; A0 = the long at [A6],Y
    92                          cr_geta0:
    93  0238 b738               	lda [a6],y
    94  023a 8520               	sta a0
    95  023c c8                 	iny
    96  023d c8                 	iny
    97  023e b738               	lda [a6],y
    98  0240 8522               	sta a0+2
    99  0242 60                 	rts
   100                          
   101                          ; the long at [A6],Y = 0
   102                          cr_sty0:
   103  0243 a90000             	lda #0
   104  0246 9738               	sta [a6],y
   105  0248 c8                 	iny
   106  0249 c8                 	iny
   107  024a 9738               	sta [a6],y
   108  024c 60                 	rts
   109                          
   110                          ; compare the long at direct page X with D_MEMTOP: carry set if >=
   111                          cr_cmpmt:
   112  024d a00e00             	ldy #D_MEMTOP+2
   113  0250 b502               	lda 2,x
   114  0252 d738               	cmp [a6],y
   115  0254 d007               	bne +
   116  0256 a00c00             	ldy #D_MEMTOP
   117  0259 b500               	lda 0,x
   118  025b d738               	cmp [a6],y
   119  025d 60                 +	rts
   120                          
   121                          ; is there a BASIC block at A6? Z set if so
   122                          checkblock:
   123  025e a538               	lda a6
   124  0260 4a                 	lsr
   125  0261 b03d               	bcs @no
   126  0263 a53ac90100d005a5...	+CMPI32 DEF_LOMEM, a6
   127  026f 902f               	bcc @no
   128  0271 a53ac91700d005a5...	+CMPI32 RAMTOP-D_SIZE, a6
   129  027d b021               	bcs @no
   130  027f a738               	lda [a6]
   131  0281 c9494d             	cmp #MAGIC_LO
   132  0284 d019               	bne @r
   133  0286 a00200             	ldy #D_MAGIC+2
   134  0289 b738               	lda [a6],y
   135  028b c94c36             	cmp #MAGIC_HI
   136  028e d00f               	bne @r
   137  0290 a00400             	ldy #D_LOMEM
   138  0293 b738               	lda [a6],y
   139  0295 c538               	cmp a6
   140  0297 d006               	bne @r
   141  0299 c8                 	iny
   142  029a c8                 	iny
   143  029b b738               	lda [a6],y
   144  029d c53a               	cmp a6+2
   145                          @r:
   146  029f 60                 	rts
   147                          @no:
   148  02a0 a90100             	lda #1				; clear Z
   149  02a3 60                 	rts
   150                          
   151                          ; walk the program: Z set if it's intact and ends at D_PRGEND. Otherwise it's cut off at
   152                          ; the first bad line (or emptied), D_PRGEND is updated and Z is clear
   153                          checkprog:
   154  02a4 18a5386900408520...	+LEAD D_SIZE, a0
   155  02b3 640c640e           	+CLR32 d3			; the next line number must be at least this
   156                          @l:
   157  02b7 a720               	lda [a0]
   158  02b9 f05f               	beq @end
   159  02bb 858e               	sta cr_t
   160  02bd 4a                 	lsr
   161  02be b055               	bcs @bad
   162  02c0 a58e               	lda cr_t
   163  02c2 c90700             	cmp #LH+1
   164  02c5 904e               	bcc @bad
   165  02c7 a00200             	ldy #LNUM
   166  02ca b720               	lda [a0],y
   167  02cc 8504               	sta d1
   168  02ce c8                 	iny
   169  02cf c8                 	iny
   170  02d0 b720               	lda [a0],y
   171  02d2 8506               	sta d1+2
   172  02d4 2504               	and d1
   173  02d6 c9ffff             	cmp #$ffff			; DIRECT
   174  02d9 f03a               	beq @bad
   175  02db a506c50ed004a504...	+CMP32 d3, d1
   176  02e5 902e               	bcc @bad
   177  02e7 a504850ca506850e   	+MOV32 d1, d3
   178  02ef e60cd002e60e       	+INC32 d3
   179  02f5 18                 	clc
   180  02f6 a520               	lda a0
   181  02f8 658e               	adc cr_t
   182  02fa 8524               	sta a1
   183  02fc a522               	lda a0+2
   184  02fe 690000             	adc #0
   185  0301 8526               	sta a1+2
   186  0303 a22400             	ldx #a1
   187  0306 204d02             	jsr cr_cmpmt
   188  0309 b00a               	bcs @bad
   189  030b a5248520a5268522   	+MOV32 a1, a0
   190  0313 80a2               	bra @l
   191                          @bad:
   192  0315 a90000             	lda #0
   193  0318 8720               	sta [a0]
   194                          @end:
   195  031a a01000             	ldy #D_PRGEND
   196  031d b738               	lda [a6],y
   197  031f c520               	cmp a0
   198  0321 d008               	bne @ch
   199  0323 c8                 	iny
   200  0324 c8                 	iny
   201  0325 b738               	lda [a6],y
   202  0327 c522               	cmp a0+2
   203  0329 f009               	beq @r
   204                          @ch:
   205  032b a01000             	ldy #D_PRGEND
   206  032e 202d02             	jsr cr_puta0
   207  0331 a90100             	lda #1				; changed: clear Z
   208                          @r:
   209  0334 60                 	rts
   210                          
   211                          ; set up an empty block at A6 with HIMEM D0
   212                          setup:
   213  0335 200e02             	jsr cr_setbptr
   214  0338 a9494d             	lda #MAGIC_LO
   215  033b 8738               	sta [a6]
   216  033d a00200             	ldy #D_MAGIC+2
   217  0340 a94c36             	lda #MAGIC_HI
   218  0343 9738               	sta [a6],y
   219  0345 a00400             	ldy #D_LOMEM
   220  0348 a538               	lda a6
   221  034a 9738               	sta [a6],y
   222  034c c8                 	iny
   223  034d c8                 	iny
   224  034e a53a               	lda a6+2
   225  0350 9738               	sta [a6],y
   226  0352 a00800a5009738c8...	+STD32 d0, D_HIMEM
   227  035f e600d002e602       	+INC32 d0
   228  0365 a500               	lda d0
   229  0367 29feff             	and #$fffe
   230  036a 8500               	sta d0
   231  036c a00c00a5009738c8...	+STD32 d0, D_MEMTOP
   232  0379 a05900e220a90097...	+CLRDB D_TRACE
   233  0384 a9ff0f             	lda #$fff			; white in every mode
   234  0387 a0e2019738         	+STD D_GRCOLOR
   235  038c a08207e220a90097...	+CLRDB D_NODITHER		; gradients dithered
   236  0397 a0b000             	ldy #D_VZERO
   237  039a a90000             	lda #0
   238  039d 9738               -	sta [a6],y
   239  039f c8                 	iny
   240  03a0 c8                 	iny
   241  03a1 c0c000             	cpy #D_VZERO+16
   242  03a4 d0f7               	bne -
   243  03a6 60                 	rts
   244                          
   245                          banner:
   246  03a7 205f0d             	jsr pstr
   247  03aa 494d4c2042415349...	!tx "IML BASIC 65816 1.0",13,0
   248  03bf 20d603             	jsr fre
   249  03c2 20ac0d             	jsr pint
   250  03c5 205f0d             	jsr pstr
   251  03c8 2062797465732066...	!tx " bytes free",13,0
   252  03d5 60                 	rts
   253                          
   254                          ; free bytes in D0:D1 (as an int64)
   255                          fre:
   256  03d6 a02000             	ldy #D_TMPPTR
   257  03d9 b738               	lda [a6],y
   258  03db 8504               	sta d1
   259  03dd c8                 	iny
   260  03de c8                 	iny
   261  03df b738               	lda [a6],y
   262  03e1 8506               	sta d1+2
   263  03e3 a01c00             	ldy #D_STRTOP
   264  03e6 38                 	sec
   265  03e7 a504               	lda d1
   266  03e9 f738               	sbc [a6],y
   267  03eb 8504               	sta d1
   268  03ed c8                 	iny
   269  03ee c8                 	iny
   270  03ef a506               	lda d1+2
   271  03f1 f738               	sbc [a6],y
   272  03f3 8506               	sta d1+2
   273  03f5 a02400             	ldy #D_GARBAGE
   274  03f8 18                 	clc
   275  03f9 a504               	lda d1
   276  03fb 7738               	adc [a6],y
   277  03fd 8504               	sta d1
   278  03ff c8                 	iny
   279  0400 c8                 	iny
   280  0401 a506               	lda d1+2
   281  0403 7738               	adc [a6],y
   282  0405 8506               	sta d1+2
   283  0407 64006402           	+CLR32 d0
   284  040b 60                 	rts
   285                          
   286                          ; ---------------------------------------------------------------- command loop
   287                          
   288                          ready:
   289  040c a2ffdf             	ldx #STACKTOP
   290  040f 9a                 	txs
   291  0410 20f804             	jsr toplevel
   292  0413 20550d             	jsr col0
   293  0416 205f0d             	jsr pstr
   294  0419 52656164790d00     	!tx "Ready",13,0
   295                          main:
   296  0420 a2ffdf             	ldx #STACKTOP
   297  0423 9a                 	txs
   298  0424 20f804             	jsr toplevel
   299  0427 a01400             	ldy #D_VARBOT
   300  042a 203802             	jsr cr_geta0
   301  042d a02000             	ldy #D_TMPPTR
   302  0430 202d02             	jsr cr_puta0
   303  0433 20ce0d             	jsr inputline
   304  0436 30e8               	bmi main			; Ctrl-Z
   305  0438 a5208534a5228536   	+MOV32 a0, a5
   306  0440 206f0e             	jsr peek
   307  0443 f0db               	beq main
   308  0445 c93000             	cmp #'0'
   309  0448 9005               	bcc @direct
   310  044a c93a00             	cmp #'9'+1
   311  044d 9065               	bcc @number
   312                          @direct:
   313  044f 18a5386906058524...	+LEAD D_DIRBUF+LH, a1
   314  045e 20d60f             	jsr crunch
   315  0461 18a5386900058520...	+LEAD D_DIRBUF, a0
   316  0470 a524               	lda a1
   317  0472 38                 	sec
   318  0473 e520               	sbc a0
   319  0475 1a                 	inc
   320  0476 29feff             	and #$fffe
   321  0479 8500               	sta d0
   322  047b 6402               	stz d0+2
   323  047d 8720               	sta [a0]
   324  047f a8                 	tay
   325  0480 a90000             	lda #0
   326  0483 9720               	sta [a0],y			; no line after it
   327  0485 a00200             	ldy #LNUM
   328  0488 a9ffff             	lda #$ffff			; DIRECT
   329  048b 9720               	sta [a0],y
   330  048d c8                 	iny
   331  048e c8                 	iny
   332  048f 9720               	sta [a0],y
   333  0491 a02800             	ldy #D_CURLIN
   334  0494 202d02             	jsr cr_puta0
   335  0497 18                 	clc
   336  0498 a520               	lda a0
   337  049a 690600             	adc #LH
   338  049d 8534               	sta a5
   339  049f a522               	lda a0+2
   340  04a1 690000             	adc #0
   341  04a4 8536               	sta a5+2
   342  04a6 a05800e220a90097...	+CLRDB D_SLIF
   343  04b1 4c6818             	jmp newstmt
   344                          
   345                          @number:
   346  04b4 202505             	jsr linenum
   347  04b7 a500851ca502851e   	+MOV32 d0, d7
   348  04bf 205c0e             	jsr skipsp
   349  04c2 18a5386900038524...	+LEAD D_CRUNCH, a1
   350  04d1 20d60f             	jsr crunch
   351  04d4 a524               	lda a1				; length with the final zero
   352  04d6 38                 	sec
   353  04d7 e538               	sbc a6
   354  04d9 38                 	sec
   355  04da e90003             	sbc #D_CRUNCH
   356  04dd c90100             	cmp #1
   357  04e0 d003               	bne +
   358  04e2 a90000             	lda #0				; no text: delete the line
   359  04e5 8518               +	sta d6
   360  04e7 641a               	stz d6+2
   361  04e9 20e10a             	jsr edit_line
   362  04ec 207c0c             	jsr clear_all
   363  04ef a04000             	ldy #D_CONTPTR
   364  04f2 204302             	jsr cr_sty0
   365  04f5 8228ff             	brl main
   366                          
   367                          ; back at the top level: no FN/PROC is running
   368                          toplevel:
   369  04f8 a06607e220a90097...	+CLRDB D_GRAD
   370  0503 a0d007             	ldy #D_OUTPTR			; output back on the screen
   371  0506 204302             	jsr cr_sty0
   372  0509 a05407             	ldy #D_STMTSP
   373  050c a9ffdf             	lda #STACKTOP
   374  050f 9738               	sta [a6],y
   375  0511 a90000             	lda #0				; and D_TMPBASE, D_GCFLOOR, D_CALLFR = 0
   376  0514 c8                 	iny
   377  0515 c8                 	iny
   378  0516 9738               -	sta [a6],y
   379  0518 c8                 	iny
   380  0519 c8                 	iny
   381  051a c06407             	cpy #D_CALLFR+4
   382  051d d0f7               	bne -
   383  051f a01407             	ldy #D_FNFRAME
   384  0522 4c4302             	jmp cr_sty0
   385                          
   386                          ; parse a line number at A5 into D0 (0-4294967294). keeps D2-D7
   387                          linenum:
   388  0525 206f0e             	jsr peek
   389  0528 c93000             	cmp #'0'
   390  052b 906a               	bcc @sn
   391  052d c93a00             	cmp #'9'+1
   392  0530 b065               	bcs @sn
   393  0532 64006402           	+CLR32 d0
   394                          @l:
   395  0536 a73429ff00         	+GETC a5
   396  053b 38                 	sec
   397  053c e93000             	sbc #'0'
   398  053f 905c               	bcc @e
   399  0541 c90a00             	cmp #10
   400  0544 b057               	bcs @e
   401  0546 8504               	sta d1
   402  0548 6406               	stz d1+2
   403  054a e634d002e636       	+INC32 a5
   404  0550 a502c99919d005a5...	+CMPI32 429496729, d0		; *10 would overflow
   405  055c f002               	beq +
   406  055e b037               	bcs @sn
   407  0560 a5008590a5028592   +	+MOV32 d0, cr_u
   408  0568 06002602           	+LSL32 d0
   409  056c 06002602           	+LSL32 d0
   410  0570 18a50065908500a5...	+ADD32 cr_u, d0
   411  057d 06002602           	+LSL32 d0
   412  0581 18a50065048500a5...	+ADD32 d1, d0
   413  058e b007               	bcs @sn
   414  0590 2500               	and d0
   415  0592 c9ffff             	cmp #$ffff			; DIRECT
   416  0595 d09f               	bne @l
   417                          @sn:
   418  0597 a900004ccf1a       	+ERROR E_SN
   419                          @e:
   420  059d 60                 	rts
   421                          
   422                          ; a line number or a *label at A5 -> D0 = the line number. keeps D2-D7 (and A0-A2)
   423                          jumpline:
   424  059e 206f0e             	jsr peek
   425  05a1 c92a00             	cmp #'*'
   426  05a4 f003               	beq +
   427  05a6 4c2505             	jmp linenum
   428  05a9 d40ad408           +	+PUSH32 d2
   429  05ad d422d420           	+PUSH32 a0
   430  05b1 d42ad428           	+PUSH32 a2
   431  05b5 e634d002e636       	+INC32 a5
   432  05bb a5348528a536852a   	+MOV32 a5, a2			; the name
   433                          @n:
   434  05c3 a73429ff00         	+GETC a5
   435  05c8 8500               	sta d0
   436  05ca 20d40e             	jsr cr_islab
   437  05cd b008               	bcs @e
   438  05cf e634d002e636       	+INC32 a5
   439  05d5 80ec               	bra @n
   440                          @e:
   441  05d7 a534               	lda a5
   442  05d9 38                 	sec
   443  05da e528               	sbc a2
   444  05dc 8508               	sta d2				; its length
   445  05de 640a               	stz d2+2
   446  05e0 f02f               	beq @sn
   447  05e2 201706             	jsr lblfind
   448  05e5 a5200522           	+TST32 a0
   449  05e9 f020               	beq @ul
   450  05eb a00200             	ldy #LNUM
   451  05ee b720               	lda [a0],y
   452  05f0 8500               	sta d0
   453  05f2 c8                 	iny
   454  05f3 c8                 	iny
   455  05f4 b720               	lda [a0],y
   456  05f6 8502               	sta d0+2
   457  05f8 68852868852a       	+POP32 a2
   458  05fe 688520688522       	+POP32 a0
   459  0604 68850868850a       	+POP32 d2
   460  060a 60                 	rts
   461                          @ul:
   462  060b a919004ccf1a       	+ERROR E_UL
   463                          @sn:
   464  0611 a900004ccf1a       	+ERROR E_SN
   465                          
   466                          ; the line that label A2 (D2 characters) starts -> A0, or 0. keeps D2/A2 (and the rest)
   467                          lblfind:
   468  0617 a05207b73829ff00   	+LDDB D_LBLOK
   469  061f d003               	bne +
   470  0621 205c07             	jsr lblbuild
   471  0624 207d06             +	jsr cr_hash
   472  0627 209e06             	jsr cr_lookup
   473  062a b00e               	bcs @nf
   474  062c a00400             	ldy #LB_LINE
   475  062f b780               	lda [cr_p],y
   476  0631 8520               	sta a0
   477  0633 c8                 	iny
   478  0634 c8                 	iny
   479  0635 b780               	lda [cr_p],y
   480  0637 8522               	sta a0+2
   481  0639 60                 	rts
   482                          @nf:
   483  063a 64206422           	+CLR32 a0
   484  063e a05207b73829ff00   	+LDDB D_LBLOK
   485  0646 c90200             	cmp #2
   486  0649 f001               	beq lblscan			; the cache is full: look through the program
   487  064b 60                 	rts
   488                          
   489                          ; look through the program for label A2 (D2 characters) -> A0 line, or 0. keeps D2/A2
   490                          lblscan:
   491  064c 18a5386900408520...	+LEAD D_SIZE, a0
   492                          @l:
   493  065b a720               	lda [a0]
   494  065d f011               	beq @no
   495  065f 201707             	jsr cr_lblat
   496  0662 c508               	cmp d2
   497  0664 d005               	bne @n
   498  0666 20f306             	jsr cr_cmpn
   499  0669 f009               	beq @r
   500                          @n:
   501  066b 205007             	jsr cr_nextline
   502  066e 80eb               	bra @l
   503                          @no:
   504  0670 64206422           	+CLR32 a0
   505                          @r:
   506  0674 60                 	rts
   507                          
   508                          ; hash of the label A2 (D2 characters) -> D3.W. keeps the rest
   509                          lblhash:
   510  0675 207d06             	jsr cr_hash
   511  0678 850c               	sta d3
   512  067a 640e               	stz d3+2
   513  067c 60                 	rts
   514                          
   515                          ; the hash of label A2 (D2 characters) -> A and cr_h. keeps the pseudo registers
   516                          cr_hash:
   517  067d 6488               	stz cr_h
   518  067f a00000             	ldy #0
   519  0682 b728               -	lda [a2],y
   520  0684 29ff00             	and #$ff
   521  0687 858e               	sta cr_t
   522  0689 a588               	lda cr_h
   523  068b 0a                 	asl
   524  068c 0a                 	asl
   525  068d 0a                 	asl
   526  068e 0a                 	asl
   527  068f 0a                 	asl
   528  0690 38                 	sec
   529  0691 e588               	sbc cr_h			; * 31
   530  0693 18                 	clc
   531  0694 658e               	adc cr_t
   532  0696 8588               	sta cr_h
   533  0698 c8                 	iny
   534  0699 c408               	cpy d2
   535  069b d0e5               	bne -
   536  069d 60                 	rts
   537                          
   538                          ; look for label A2 (D2 characters, hash cr_h) in the cache: carry clear and cr_p = its
   539                          ; entry if it's there, else carry set and cr_p = the entry after the last one
   540                          cr_lookup:
   541  069e 18a5386900288580...	+LEAD D_LBLTAB, cr_p
   542  06ad a05007b738         	+LDD D_LBLCNT
   543  06b2 858a               	sta cr_c
   544                          @l:
   545  06b4 a58a               	lda cr_c
   546  06b6 f039               	beq @no
   547  06b8 c68a               	dec cr_c
   548  06ba a00800             	ldy #LB_HASH
   549  06bd b780               	lda [cr_p],y
   550  06bf c588               	cmp cr_h
   551  06c1 d01d               	bne @n
   552  06c3 a00a00             	ldy #LB_LEN
   553  06c6 b780               	lda [cr_p],y
   554  06c8 c508               	cmp d2
   555  06ca d014               	bne @n
   556  06cc a00000             	ldy #LB_NAME
   557  06cf b780               	lda [cr_p],y
   558  06d1 8584               	sta cr_q
   559  06d3 c8                 	iny
   560  06d4 c8                 	iny
   561  06d5 b780               	lda [cr_p],y
   562  06d7 8586               	sta cr_q+2
   563  06d9 20f306             	jsr cr_cmpn
   564  06dc d002               	bne @n
   565  06de 18                 	clc
   566  06df 60                 	rts
   567                          @n:
   568  06e0 18a580690c008580...	+ADDI32 LB_SIZE, cr_p
   569  06ef 80c3               	bra @l
   570                          @no:
   571  06f1 38                 	sec
   572  06f2 60                 	rts
   573                          
   574                          ; compare the D2 characters at cr_q and A2: Z set if they're the same
   575                          cr_cmpn:
   576  06f3 a00000             	ldy #0
   577  06f6 b784               -	lda [cr_q],y
   578  06f8 5728               	eor [a2],y
   579  06fa 29ff00             	and #$ff
   580  06fd d005               	bne +
   581  06ff c8                 	iny
   582  0700 c408               	cpy d2
   583  0702 d0f2               	bne -
   584  0704 60                 +	rts
   585                          
   586                          ; the label at the start of line A0 -> A1 = its name, D0 = its length (0 if none)
   587                          lblat:
   588  0705 201707             	jsr cr_lblat
   589  0708 8500               	sta d0
   590  070a 6402               	stz d0+2
   591  070c a5848524a5868526   	+MOV32 cr_q, a1
   592  0714 a500               	lda d0
   593  0716 60                 	rts
   594                          
   595                          ; the same -> cr_q = the name, A = its length (Z set if none). keeps the pseudo registers
   596                          cr_lblat:
   597  0717 a00600             	ldy #LH
   598  071a b720               -	lda [a0],y
   599  071c 29ff00             	and #$ff
   600  071f c8                 	iny
   601  0720 c92000             	cmp #' '
   602  0723 f0f5               	beq -
   603  0725 c92a00             	cmp #'*'
   604  0728 d022               	bne @none
   605  072a 848c               	sty cr_s
   606  072c b720               -	lda [a0],y
   607  072e 29ff00             	and #$ff
   608  0731 20d40e             	jsr cr_islab
   609  0734 b003               	bcs +
   610  0736 c8                 	iny
   611  0737 80f3               	bra -
   612  0739 18                 +	clc
   613  073a a520               	lda a0
   614  073c 658c               	adc cr_s
   615  073e 8584               	sta cr_q
   616  0740 a522               	lda a0+2
   617  0742 690000             	adc #0
   618  0745 8586               	sta cr_q+2
   619  0747 98                 	tya
   620  0748 38                 	sec
   621  0749 e58c               	sbc cr_s
   622  074b 60                 	rts
   623                          @none:
   624  074c a90000             	lda #0
   625  074f 60                 	rts
   626                          
   627                          ; A0 = the next line
   628                          cr_nextline:
   629  0750 a720               	lda [a0]
   630  0752 18                 	clc
   631  0753 6520               	adc a0
   632  0755 8520               	sta a0
   633  0757 9002               	bcc +
   634  0759 e622               	inc a0+2
   635  075b 60                 +	rts
   636                          
   637                          ; build the label cache from the program (the first line with a label wins). keeps all
   638                          lblbuild:
   639  075c d422d420           	+PUSH32 a0
   640  0760 d42ad428           	+PUSH32 a2
   641  0764 d40ad408           	+PUSH32 d2
   642  0768 a05007             	ldy #D_LBLCNT
   643  076b a90000             	lda #0
   644  076e 9738               	sta [a6],y
   645  0770 a90100             	lda #1
   646  0773 a05207e2209738c2...	+STDB D_LBLOK
   647  077c 18a5386900408520...	+LEAD D_SIZE, a0
   648                          @l:
   649  078b a720               	lda [a0]
   650  078d f066               	beq @done
   651  078f 201707             	jsr cr_lblat
   652  0792 f05c               	beq @nx
   653  0794 8508               	sta d2
   654  0796 640a               	stz d2+2
   655  0798 a5848528a586852a   	+MOV32 cr_q, a2
   656  07a0 207d06             	jsr cr_hash
   657  07a3 209e06             	jsr cr_lookup			; already there?
   658  07a6 9048               	bcc @nx				; a duplicate: the first one counts
   659  07a8 a05007b738         	+LDD D_LBLCNT
   660  07ad c90002             	cmp #LBLMAX
   661  07b0 900e               	bcc @add
   662  07b2 a90200             	lda #2				; full: the rest are found by looking
   663  07b5 a05207e2209738c2...	+STDB D_LBLOK
   664  07be 8030               	bra @nx
   665                          @add:
   666  07c0 a00000             	ldy #LB_NAME
   667  07c3 a528               	lda a2
   668  07c5 9780               	sta [cr_p],y
   669  07c7 c8                 	iny
   670  07c8 c8                 	iny
   671  07c9 a52a               	lda a2+2
   672  07cb 9780               	sta [cr_p],y
   673  07cd a00400             	ldy #LB_LINE
   674  07d0 a520               	lda a0
   675  07d2 9780               	sta [cr_p],y
   676  07d4 c8                 	iny
   677  07d5 c8                 	iny
   678  07d6 a522               	lda a0+2
   679  07d8 9780               	sta [cr_p],y
   680  07da a00800             	ldy #LB_HASH
   681  07dd a588               	lda cr_h
   682  07df 9780               	sta [cr_p],y
   683  07e1 a00a00             	ldy #LB_LEN
   684  07e4 a508               	lda d2
   685  07e6 9780               	sta [cr_p],y
   686  07e8 a05007b738         	+LDD D_LBLCNT
   687  07ed 1a                 	inc
   688  07ee 9738               	sta [a6],y
   689                          @nx:
   690  07f0 205007             	jsr cr_nextline
   691  07f3 8096               	bra @l
   692                          @done:
   693  07f5 68850868850a       	+POP32 d2
   694  07fb 68852868852a       	+POP32 a2
   695  0801 688520688522       	+POP32 a0
   696  0807 60                 	rts
   697                          
   698                          ; A0 = the next variable entry
   699                          cr_nextvar:
   700  0808 a00200             	ldy #2
   701  080b b720               	lda [a0],y
   702  080d aa                 	tax
   703  080e a720               	lda [a0]
   704  0810 18                 	clc
   705  0811 6520               	adc a0
   706  0813 8520               	sta a0
   707  0815 8a                 	txa
   708  0816 6522               	adc a0+2
   709  0818 8522               	sta a0+2
   710                          	; fall into cr_isarr
   711                          
   712                          ; Z clear if the variable entry at A0 is an array
   713                          cr_isarr:
   714  081a a00400             	ldy #4
   715  081d b720               	lda [a0],y
   716  081f 298000             	and #$80
   717  0822 60                 	rts
   718                          
   719                          ; A0 = D_VARBOT
   720                          cr_vbot:
   721  0823 a01400             	ldy #D_VARBOT
   722  0826 4c3802             	jmp cr_geta0
   723                          
   724                          ; ARRAYS: list the arrays (in the order they were made): name(largest indexes),
   725                          ; elements, bytes
   726                          st_arrays:
   727                          	; count them first, then show the oldest (highest in memory) first
   728  0829 64146416           	+CLR32 d5
   729  082d 202308             	jsr cr_vbot
   730                          @c:
   731  0830 a22000             	ldx #a0
   732  0833 204d02             	jsr cr_cmpmt
   733  0836 b010               	bcs @show
   734  0838 201a08             	jsr cr_isarr
   735  083b f006               	beq @cn
   736  083d e614d002e616       	+INC32 d5
   737                          @cn:
   738  0843 200808             	jsr cr_nextvar
   739  0846 80e8               	bra @c
   740                          @show:
   741  0848 a5140516           	+TST32 d5
   742  084c d001               	bne +
   743  084e 60                 	rts
   744  084f a514d002c616c614   +	+DEC32 d5			; the one to show: number D5 from the bottom
   745  0857 202308             	jsr cr_vbot
   746  085a a5148510a5168512   	+MOV32 d5, d4
   747  0862 201a08             	jsr cr_isarr
   748                          @f:
   749  0865 f00e               	beq @fn
   750  0867 a5100512           	+TST32 d4
   751  086b f00d               	beq @got
   752  086d a510d002c612c610   	+DEC32 d4
   753                          @fn:
   754  0875 200808             	jsr cr_nextvar
   755  0878 80eb               	bra @f
   756                          @got:
   757  087a a520851ca522851e   	+MOV32 a0, d7			; the entry (A4 on the 68000)
   758                          	; the name and its suffix
   759  0882 a00500             	ldy #5
   760  0885 b720               	lda [a0],y
   761  0887 29ff00             	and #$ff
   762  088a 8504               	sta d1
   763  088c 6406               	stz d1+2
   764  088e 18a5206906008520...	+ADDI32 6, a0
   765  089d 20870d             	jsr putn
   766  08a0 20da09             	jsr cr_kind
   767  08a3 bdec09             	lda cr_sfx,x
   768  08a6 29ff00             	and #$ff
   769  08a9 f003               	beq +
   770  08ab 204a0d             	jsr cr_putca
   771  08ae a92800             +	lda #'('
   772  08b1 204a0d             	jsr cr_putca
   773  08b4 a51c8520a51e8522   	+MOV32 d7, a0
   774  08bc 205633             	jsr vardata			; A1 = ndims.w, counts
   775  08bf a724               	lda [a1]
   776  08c1 3a                 	dec
   777  08c2 850c               	sta d3
   778  08c4 18                 	clc
   779  08c5 a524               	lda a1
   780  08c7 690200             	adc #2
   781  08ca 8508               	sta d2				; D2 = the counts
   782  08cc a526               	lda a1+2
   783  08ce 690000             	adc #0
   784  08d1 850a               	sta d2+2
   785  08d3 a901008518a90000...	+LDI32 1, d6			; elements
   786                          @d:
   787  08dd a708               	lda [d2]
   788  08df 8504               	sta d1
   789  08e1 a00200             	ldy #2
   790  08e4 b708               	lda [d2],y
   791  08e6 8506               	sta d1+2
   792  08e8 18a5086904008508...	+ADDI32 4, d2
   793  08f7 d406d404           	+PUSH32 d1
   794  08fb a504d002c606c604   	+DEC32 d1			; the largest index
   795  0903 64006402           	+CLR32 d0
   796  0907 20ac0d             	jsr pint
   797  090a 688504688506       	+POP32 d1
   798  0910 a5188500a51a8502   	+MOV32 d6, d0
   799  0918 203172             	jsr mul32lo
   800  091b a5008518a502851a   	+MOV32 d0, d6
   801  0923 a50c               	lda d3
   802  0925 f006               	beq +
   803  0927 a92c00             	lda #','
   804  092a 204a0d             	jsr cr_putca
   805  092d c60c               +	dec d3
   806  092f 10ac               	bpl @d
   807  0931 a92900             	lda #')'
   808  0934 204a0d             	jsr cr_putca
   809  0937 20470d             -	jsr space
   810  093a af14fc1b           	lda IO_CON_CURSORH
   811  093e 29ff00             	and #$ff
   812  0941 c91800             	cmp #24
   813  0944 90f1               	bcc -
   814  0946 64006402           	+CLR32 d0
   815  094a a5188504a51a8506   	+MOV32 d6, d1
   816  0952 20ac0d             	jsr pint
   817  0955 205f0d             	jsr pstr
   818  0958 20656c656d656e74...	!tx " elements, ",0
   819  0964 20da09             	jsr cr_kind			; bytes: elements * size + the header
   820  0967 bd7633             	lda ksize,x
   821  096a 29ff00             	and #$ff
   822  096d 8504               	sta d1
   823  096f 6406               	stz d1+2
   824  0971 a5188500a51a8502   	+MOV32 d6, d0
   825  0979 203172             	jsr mul32lo
   826  097c d402d400           	+PUSH32 d0			; (vardata changes D0)
   827  0980 a51c8520a51e8522   	+MOV32 d7, a0
   828  0988 205633             	jsr vardata
   829  098b 688500688502       	+POP32 d0
   830  0991 a724               	lda [a1]
   831  0993 0a                 	asl
   832  0994 0a                 	asl
   833  0995 18                 	clc
   834  0996 690200             	adc #2
   835  0999 18                 	clc
   836  099a 6500               	adc d0
   837  099c 8500               	sta d0
   838  099e a502               	lda d0+2
   839  09a0 690000             	adc #0
   840  09a3 8502               	sta d0+2
   841  09a5 38                 	sec				; D1 = A1 - the entry + D0
   842  09a6 a524               	lda a1
   843  09a8 e51c               	sbc d7
   844  09aa 8504               	sta d1
   845  09ac a526               	lda a1+2
   846  09ae e51e               	sbc d7+2
   847  09b0 8506               	sta d1+2
   848  09b2 18a50465008504a5...	+ADD32 d0, d1
   849  09bf 64006402           	+CLR32 d0
   850  09c3 20ac0d             	jsr pint
   851  09c6 205f0d             	jsr pstr
   852  09c9 2062797465730d00   	!tx " bytes",13,0
   853  09d1 20dd17             	jsr brkkey
   854  09d4 d003               	bne +
   855  09d6 826ffe             	brl @show
   856  09d9 60                 +	rts
   857                          
   858                          ; X = the kind of the variable entry at D7 (without the array bit)
   859                          cr_kind:
   860  09da a51c8520a51e8522   	+MOV32 d7, a0
   861  09e2 a00400             	ldy #4
   862  09e5 b720               	lda [a0],y
   863  09e7 297f00             	and #$7f
   864  09ea aa                 	tax
   865  09eb 60                 	rts
   866                          
   867                          cr_sfx:
   868  09ec 0025260024         	!by 0,'%','&',0,'$'
   869                          
   870                          ; LABELS: list the labels and their lines
   871                          st_labels:
   872  09f1 18a5386900408520...	+LEAD D_SIZE, a0
   873                          @l:
   874  0a00 a720               	lda [a0]
   875  0a02 d001               	bne +
   876  0a04 60                 	rts
   877  0a05 201707             +	jsr cr_lblat
   878  0a08 d003               	bne +
   879  0a0a 829a00             	brl @nx
   880                          +
   881  0a0d 8508               	sta d2				; D2 = the length, D6 = the name, D7 = the line
   882  0a0f 640a               	stz d2+2
   883  0a11 a520851ca522851e   	+MOV32 a0, d7
   884  0a19 a5848518a586851a   	+MOV32 cr_q, d6
   885  0a21 a92a00             	lda #'*'
   886  0a24 204a0d             	jsr cr_putca
   887  0a27 a5188520a51a8522   	+MOV32 d6, a0
   888  0a2f a5088504a50a8506   	+MOV32 d2, d1
   889  0a37 20870d             	jsr putn
   890  0a3a 20470d             -	jsr space			; the line number in column 20 (or after a space)
   891  0a3d af14fc1b           	lda IO_CON_CURSORH
   892  0a41 29ff00             	and #$ff
   893  0a44 c91400             	cmp #20
   894  0a47 90f1               	bcc -
   895  0a49 a51c8520a51e8522   	+MOV32 d7, a0
   896  0a51 64006402           	+CLR32 d0
   897  0a55 a00200             	ldy #LNUM
   898  0a58 b720               	lda [a0],y
   899  0a5a 8504               	sta d1
   900  0a5c c8                 	iny
   901  0a5d c8                 	iny
   902  0a5e b720               	lda [a0],y
   903  0a60 8506               	sta d1+2
   904  0a62 20ac0d             	jsr pint
   905  0a65 a5188528a51a852a   	+MOV32 d6, a2
   906  0a6d 201706             	jsr lblfind			; the one a jump would go to
   907  0a70 a522c51ed004a520...	+CMP32 d7, a0
   908  0a7a f01b               	beq +
   909  0a7c 205f0d             	jsr pstr
   910  0a7f 2020286475706c69...	!tx "  (duplicate: not used)",0
   911  0a97 20420d             +	jsr crlf
   912  0a9a 20dd17             	jsr brkkey
   913  0a9d d00e               	bne @r
   914  0a9f a51c8520a51e8522   	+MOV32 d7, a0
   915                          @nx:
   916  0aa7 205007             	jsr cr_nextline
   917  0aaa 8253ff             	brl @l
   918                          @r:
   919  0aad 60                 	rts
   920                          
   921                          ; ---------------------------------------------------------------- program lines
   922                          
   923                          ; line D0 -> A0 = the first line with that number or above (or the end of the program).
   924                          ; D1 = 1 if it's that line exactly. keeps D0
   925                          findline:
   926  0aae 18a5386900408520...	+LEAD D_SIZE, a0
   927                          findfrom:
   928  0abd 64046406           	+CLR32 d1
   929                          @l:
   930  0ac1 a720               	lda [a0]
   931  0ac3 f01b               	beq @r
   932  0ac5 a00400             	ldy #LNUM+2
   933  0ac8 b720               	lda [a0],y
   934  0aca c502               	cmp d0+2
   935  0acc d007               	bne +
   936  0ace a00200             	ldy #LNUM
   937  0ad1 b720               	lda [a0],y
   938  0ad3 c500               	cmp d0
   939  0ad5 b005               +	bcs @f				; LNUM >= D0
   940  0ad7 205007             	jsr cr_nextline
   941  0ada 80e5               	bra @l
   942                          @f:
   943  0adc d002               	bne @r
   944  0ade e604               	inc d1
   945                          @r:
   946  0ae0 60                 	rts
   947                          
   948                          ; replace, insert or delete line D7 with the D6 bytes at D_CRUNCH (D6 = 0: delete)
   949                          edit_line:
   950  0ae1 a51c8500a51e8502   	+MOV32 d7, d0
   951  0ae9 20ae0a             	jsr findline
   952  0aec a504               	lda d1
   953  0aee f049               	beq @ins
   954                          	; delete the old line
   955  0af0 a720               	lda [a0]
   956  0af2 8500               	sta d0
   957  0af4 6402               	stz d0+2
   958  0af6 20e70b             	jsr cr_pe2			; A1 = D_PRGEND + 2
   959  0af9 18                 	clc				; cr_u = the end of the line
   960  0afa a520               	lda a0
   961  0afc 6500               	adc d0
   962  0afe 8590               	sta cr_u
   963  0b00 a522               	lda a0+2
   964  0b02 690000             	adc #0
   965  0b05 8592               	sta cr_u+2
   966  0b07 38                 	sec				; bytes to move
   967  0b08 a524               	lda a1
   968  0b0a e590               	sbc cr_u
   969  0b0c 8504               	sta d1
   970  0b0e a526               	lda a1+2
   971  0b10 e592               	sbc cr_u+2
   972  0b12 8506               	sta d1+2
   973  0b14 a5908524a5928526   	+MOV32 cr_u, a1			; from
   974  0b1c a5208528a522852a   	+MOV32 a0, a2
   975  0b24 20fc0b             	jsr movedown
   976  0b27 a01000             	ldy #D_PRGEND
   977  0b2a 38                 	sec
   978  0b2b b738               	lda [a6],y
   979  0b2d e500               	sbc d0
   980  0b2f 9738               	sta [a6],y
   981  0b31 c8                 	iny
   982  0b32 c8                 	iny
   983  0b33 b738               	lda [a6],y
   984  0b35 e502               	sbc d0+2
   985  0b37 9738               	sta [a6],y
   986                          @ins:
   987  0b39 a518051a           	+TST32 d6
   988  0b3d d001               	bne +
   989  0b3f 60                 	rts
   990                          +
   991  0b40 a518               	lda d6
   992  0b42 18                 	clc
   993  0b43 690700             	adc #LH+1
   994  0b46 29feff             	and #$fffe			; new line size
   995  0b49 8514               	sta d5
   996  0b4b 6416               	stz d5+2
   997  0b4d 20e70b             	jsr cr_pe2
   998  0b50 18                 	clc
   999  0b51 a524               	lda a1
  1000  0b53 6514               	adc d5
  1001  0b55 8590               	sta cr_u
  1002  0b57 a526               	lda a1+2
  1003  0b59 690000             	adc #0
  1004  0b5c 8592               	sta cr_u+2
  1005  0b5e 18a5906900048590...	+ADDI32 1024, cr_u
  1006  0b6d a29000             	ldx #cr_u
  1007  0b70 204d02             	jsr cr_cmpmt
  1008  0b73 b06c               	bcs @om
  1009                          	; open a gap
  1010  0b75 38                 	sec				; A1 = the end of the block to move
  1011  0b76 a524               	lda a1
  1012  0b78 e520               	sbc a0
  1013  0b7a 8504               	sta d1				; bytes
  1014  0b7c a526               	lda a1+2
  1015  0b7e e522               	sbc a0+2
  1016  0b80 8506               	sta d1+2
  1017  0b82 20240c             	jsr moveup			; moves [A0, A1) up by D5
  1018  0b85 a01000             	ldy #D_PRGEND
  1019  0b88 18                 	clc
  1020  0b89 b738               	lda [a6],y
  1021  0b8b 6514               	adc d5
  1022  0b8d 9738               	sta [a6],y
  1023  0b8f c8                 	iny
  1024  0b90 c8                 	iny
  1025  0b91 b738               	lda [a6],y
  1026  0b93 690000             	adc #0
  1027  0b96 9738               	sta [a6],y
  1028  0b98 a514               	lda d5
  1029  0b9a 8720               	sta [a0]
  1030  0b9c a00200             	ldy #LNUM
  1031  0b9f a51c               	lda d7
  1032  0ba1 9720               	sta [a0],y
  1033  0ba3 c8                 	iny
  1034  0ba4 c8                 	iny
  1035  0ba5 a51e               	lda d7+2
  1036  0ba7 9720               	sta [a0],y
  1037  0ba9 18a5206906008520...	+ADDI32 LH, a0
  1038  0bb8 18a5386900038524...	+LEAD D_CRUNCH, a1
  1039  0bc7 a00000             	ldy #0
  1040  0bca e220               	+A8
  1041  0bcc b724               -	lda [a1],y
  1042  0bce 9720               	sta [a0],y
  1043  0bd0 c8                 	iny
  1044  0bd1 c418               	cpy d6
  1045  0bd3 d0f7               	bne -
  1046  0bd5 a518               	lda d6				; LH + an odd length: there's a padding byte
  1047  0bd7 4a                 	lsr
  1048  0bd8 9004               	bcc +
  1049  0bda a900               	lda #0
  1050  0bdc 9720               	sta [a0],y
  1051  0bde c220               +	+A16
  1052                          @r:
  1053  0be0 60                 	rts
  1054                          @om:
  1055  0be1 a901004ccf1a       	+ERROR E_OM
  1056                          
  1057                          ; A1 = D_PRGEND + 2
  1058                          cr_pe2:
  1059  0be7 a01000             	ldy #D_PRGEND
  1060  0bea 18                 	clc
  1061  0beb b738               	lda [a6],y
  1062  0bed 690200             	adc #2
  1063  0bf0 8524               	sta a1
  1064  0bf2 c8                 	iny
  1065  0bf3 c8                 	iny
  1066  0bf4 b738               	lda [a6],y
  1067  0bf6 690000             	adc #0
  1068  0bf9 8526               	sta a1+2
  1069  0bfb 60                 	rts
  1070                          
  1071                          ; copy D1 bytes from A1 down to A2 (A2 < A1), word aligned. keeps D0/D5
  1072                          movedown:
  1073  0bfc 46066604           	+LSR32 d1
  1074  0c00 a5040506           	+TST32 d1
  1075  0c04 f01d               	beq @r
  1076  0c06 a00000             	ldy #0
  1077  0c09 b724               -	lda [a1],y
  1078  0c0b 9728               	sta [a2],y
  1079  0c0d c8                 	iny
  1080  0c0e c8                 	iny
  1081  0c0f d004               	bne +
  1082  0c11 e626               	inc a1+2			; on to the next 64K
  1083  0c13 e62a               	inc a2+2
  1084  0c15 a504d002c606c604   +	+DEC32 d1
  1085  0c1d a5040506           	+TST32 d1
  1086  0c21 d0e6               	bne -
  1087                          @r:
  1088  0c23 60                 	rts
  1089                          
  1090                          ; move the D1 bytes ending at A1 up by D5 bytes (word aligned). keeps A0/D5
  1091                          moveup:
  1092  0c24 18                 	clc
  1093  0c25 a524               	lda a1
  1094  0c27 6514               	adc d5
  1095  0c29 8528               	sta a2
  1096  0c2b a526               	lda a1+2
  1097  0c2d 6516               	adc d5+2
  1098  0c2f 852a               	sta a2+2
  1099  0c31 46066604           	+LSR32 d1
  1100  0c35 a5040506           	+TST32 d1
  1101  0c39 f020               	beq @r
  1102  0c3b a00000             	ldy #0
  1103  0c3e c00000             -	cpy #0
  1104  0c41 d004               	bne +
  1105  0c43 c626               	dec a1+2			; Y wraps: down to the 64K below
  1106  0c45 c62a               	dec a2+2
  1107  0c47 88                 +	dey
  1108  0c48 88                 	dey
  1109  0c49 b724               	lda [a1],y
  1110  0c4b 9728               	sta [a2],y
  1111  0c4d a504d002c606c604   	+DEC32 d1
  1112  0c55 a5040506           	+TST32 d1
  1113  0c59 d0e3               	bne -
  1114                          @r:
  1115  0c5b 60                 	rts
  1116                          
  1117                          ; NEW: no program, nothing else either
  1118                          do_new:
  1119  0c5c 18a5386900408520...	+LEAD D_SIZE, a0
  1120  0c6b a90000             	lda #0
  1121  0c6e 8720               	sta [a0]
  1122  0c70 a01000             	ldy #D_PRGEND
  1123  0c73 202d02             	jsr cr_puta0
  1124  0c76 a04000             	ldy #D_CONTPTR
  1125  0c79 204302             	jsr cr_sty0
  1126                          	; fall into clear_all
  1127                          
  1128                          ; CLEAR: forget the variables, strings, the control stack and the READ position
  1129                          clear_all:
  1130  0c7c a00c00             	ldy #D_MEMTOP
  1131  0c7f 203802             	jsr cr_geta0
  1132  0c82 a01400             	ldy #D_VARBOT
  1133  0c85 202d02             	jsr cr_puta0
  1134  0c88 a02000             	ldy #D_TMPPTR
  1135  0c8b 202d02             	jsr cr_puta0
  1136  0c8e 20e70b             	jsr cr_pe2
  1137  0c91 a5248520a5268522   	+MOV32 a1, a0
  1138  0c99 a01800             	ldy #D_STRBOT
  1139  0c9c 202d02             	jsr cr_puta0
  1140  0c9f a01c00             	ldy #D_STRTOP
  1141  0ca2 202d02             	jsr cr_puta0
  1142  0ca5 a02400             	ldy #D_GARBAGE
  1143  0ca8 204302             	jsr cr_sty0
  1144  0cab a04400             	ldy #D_GCROOT
  1145  0cae 204302             	jsr cr_sty0
  1146  0cb1 a02e07             	ldy #D_ONERRF			; and D_INERR
  1147  0cb4 a90000             	lda #0
  1148  0cb7 9738               	sta [a6],y
  1149  0cb9 a05207e220a90097...	+CLRDB D_LBLOK
  1150  0cc4 201b02             	jsr cr_cspinit
  1151  0cc7 18a5386900408520...	+LEAD D_SIZE, a0
  1152                          	; fall into restore_at
  1153                          
  1154                          ; RESTORE to the line at A0
  1155                          restore_at:
  1156  0cd6 a03400             	ldy #D_DATLIN
  1157  0cd9 202d02             	jsr cr_puta0
  1158  0cdc 18a5206906008520...	+ADDI32 LH, a0
  1159  0ceb a03800             	ldy #D_DATPTR
  1160  0cee 202d02             	jsr cr_puta0
  1161  0cf1 a05a00e220a90097...	+CLRDB D_DATIN
  1162  0cfc 60                 	rts
  1163                          
  1164                          ; ---------------------------------------------------------------- console
  1165                          
  1166                          ; print D0.B. keeps all registers
  1167                          putc:
  1168  0cfd a0d007             	ldy #D_OUTPTR
  1169  0d00 b738               	lda [a6],y
  1170  0d02 c8                 	iny
  1171  0d03 c8                 	iny
  1172  0d04 1738               	ora [a6],y
  1173  0d06 d00f               	bne @mem
  1174  0d08 e220               	+A8
  1175  0d0a a500               	lda d0
  1176  0d0c 8f12fc1b           	sta IO_CON_CHAROUT
  1177  0d10 8f13fc1b           	sta IO_CON_REGISTER
  1178  0d14 c220               	+A16
  1179  0d16 60                 	rts
  1180                          @mem:
  1181  0d17 d422d420           	+PUSH32 a0
  1182  0d1b a0d007             	ldy #D_OUTPTR
  1183  0d1e 203802             	jsr cr_geta0
  1184  0d21 e220               	+A8
  1185  0d23 a500               	lda d0
  1186  0d25 c90d               	cmp #13
  1187  0d27 d002               	bne +
  1188  0d29 a90a               	lda #10				; lines end with a line feed in memory
  1189  0d2b 8720               +	sta [a0]
  1190  0d2d c220               	+A16
  1191  0d2f e620d002e622       	+INC32 a0
  1192  0d35 a0d007             	ldy #D_OUTPTR
  1193  0d38 202d02             	jsr cr_puta0
  1194  0d3b 688520688522       	+POP32 a0
  1195  0d41 60                 	rts
  1196                          
  1197                          crlf:
  1198  0d42 a90d00             	lda #13
  1199  0d45 8003               	bra cr_putca
  1200                          
  1201                          space:
  1202  0d47 a92000             	lda #' '
  1203                          	; fall into cr_putca
  1204                          
  1205                          ; print A.B. keeps all the pseudo registers (and X)
  1206                          cr_putca:
  1207  0d4a d400               	pei (d0)
  1208  0d4c 8500               	sta d0
  1209  0d4e 20fd0c             	jsr putc
  1210  0d51 68                 	pla
  1211  0d52 8500               	sta d0
  1212  0d54 60                 	rts
  1213                          
  1214                          ; start a new line unless the cursor is at the left edge
  1215                          col0:
  1216  0d55 af14fc1b           	lda IO_CON_CURSORH
  1217  0d59 29ff00             	and #$ff
  1218  0d5c d0e4               	bne crlf
  1219  0d5e 60                 	rts
  1220                          
  1221                          ; print the zero terminated string after the call. keeps all registers
  1222                          pstr:
  1223  0d5f a301               	lda 1,s				; the JSR's last byte
  1224  0d61 aa                 	tax
  1225  0d62 e8                 -	inx
  1226  0d63 bd0000             	lda+2 0,x			; (DB = the code bank)
  1227  0d66 29ff00             	and #$ff
  1228  0d69 f005               	beq +
  1229  0d6b 204a0d             	jsr cr_putca
  1230  0d6e 80f2               	bra -
  1231  0d70 8a                 +	txa				; return after the zero
  1232  0d71 8301               	sta 1,s
  1233  0d73 60                 	rts
  1234                          
  1235                          ; print the zero terminated string at A0. keeps all registers
  1236                          puts:
  1237  0d74 a00000             	ldy #0
  1238  0d77 b720               -	lda [a0],y
  1239  0d79 29ff00             	and #$ff
  1240  0d7c f008               	beq +
  1241  0d7e 5a                 	phy
  1242  0d7f 204a0d             	jsr cr_putca
  1243  0d82 7a                 	ply
  1244  0d83 c8                 	iny
  1245  0d84 80f1               	bra -
  1246  0d86 60                 +	rts
  1247                          
  1248                          ; print D1 bytes at A0
  1249                          putn:
  1250  0d87 a5040506           	+TST32 d1
  1251  0d8b f01e               	beq @r
  1252  0d8d a72029ff00         -	+GETC a0
  1253  0d92 8500               	sta d0
  1254  0d94 20fd0c             	jsr putc
  1255  0d97 e620d002e622       	+INC32 a0
  1256  0d9d a504d002c606c604   	+DEC32 d1
  1257  0da5 a5040506           	+TST32 d1
  1258  0da9 d0e2               	bne -
  1259                          @r:
  1260  0dab 60                 	rts
  1261                          
  1262                          ; print D0:D1 as a signed decimal number
  1263                          pint:
  1264  0dac 209073             	jsr itoa
  1265  0daf 80c3               	bra puts
  1266                          
  1267                          ; wait for a key -> D0 (Z set if it's 0)
  1268                          getkey:
  1269  0db1 af00fc1b           	lda IO_KEYQ_SIZE
  1270  0db5 29ff00             	and #$ff
  1271  0db8 f0f7               	beq getkey
  1272  0dba e220               	+A8
  1273  0dbc af01fc1b           	lda IO_KEYQ_WAITING
  1274  0dc0 8f02fc1b           	sta IO_KEYQ_DEQUEUE
  1275  0dc4 c220               	+A16
  1276  0dc6 29ff00             	and #$ff
  1277  0dc9 8500               	sta d0
  1278  0dcb 6402               	stz d0+2
  1279  0dcd 60                 	rts
  1280                          
  1281                          ; read a line into D_INBUF -> A0. N set (D0 = -1) if Ctrl-Z was pressed
  1282                          inputline:
  1283  0dce 18a5386900028520...	+LEAD D_INBUF, a0
  1284  0ddd 64046406           	+CLR32 d1
  1285                          @l:
  1286  0de1 20b10d             	jsr getkey
  1287  0de4 c90d00             	cmp #13
  1288  0de7 f042               	beq @cr
  1289  0de9 c90800             	cmp #8
  1290  0dec f026               	beq @bs
  1291  0dee c91a00             	cmp #BRKKEY
  1292  0df1 f05a               	beq @brk
  1293  0df3 c92000             	cmp #' '
  1294  0df6 90e9               	bcc @l
  1295  0df8 a504               	lda d1
  1296  0dfa c9fa00             	cmp #250
  1297  0dfd b0e2               	bcs @l
  1298  0dff e220               	+A8
  1299  0e01 a500               	lda d0
  1300  0e03 8720               	sta [a0]
  1301  0e05 c220               	+A16
  1302  0e07 e620d002e622       	+INC32 a0
  1303  0e0d e604               	inc d1
  1304  0e0f 20fd0c             	jsr putc
  1305  0e12 80cd               	bra @l
  1306                          @bs:
  1307  0e14 a504               	lda d1
  1308  0e16 f0c9               	beq @l
  1309  0e18 c604               	dec d1
  1310  0e1a a520d002c622c620   	+DEC32 a0
  1311  0e22 205f0d             	jsr pstr
  1312  0e25 08200800           	!by 8,' ',8,0
  1313  0e29 80b6               	bra @l
  1314                          @cr:
  1315  0e2b e220               	+A8
  1316  0e2d a900               	lda #0
  1317  0e2f 8720               	sta [a0]
  1318  0e31 c220               	+A16
  1319  0e33 20420d             	jsr crlf
  1320  0e36 18a5386900028520...	+LEAD D_INBUF, a0
  1321  0e45 64006402           	+CLR32 d0
  1322  0e49 a90000             	lda #0				; Z set, N clear
  1323  0e4c 60                 	rts
  1324                          @brk:
  1325  0e4d 205f0d             	jsr pstr
  1326  0e50 5e5a0d00           	!tx "^Z",13,0
  1327  0e54 a9ffff             	lda #$ffff
  1328  0e57 8500               	sta d0
  1329  0e59 8502               	sta d0+2			; N set
  1330  0e5b 60                 	rts
  1331                          
  1332                          ; ---------------------------------------------------------------- text scanning
  1333                          
  1334                          ; skip spaces at A5 (A = the next character)
  1335                          skipsp:
  1336  0e5c a73429ff00         	+GETC a5
  1337  0e61 c92000             	cmp #' '
  1338  0e64 d008               	bne +
  1339  0e66 e634d002e636       	+INC32 a5
  1340  0e6c 80ee               	bra skipsp
  1341  0e6e 60                 +	rts
  1342                          
  1343                          ; skip spaces at A5, then D0 = the next character (not taken). Z set at the end of the line
  1344                          peek:
  1345  0e6f 205c0e             	jsr skipsp
  1346  0e72 c9ac00             	cmp #TK_APOS			; a ' comment counts as the end of the line (D0 = 0),
  1347  0e75 d003               	bne cr_setd0			; so it can follow any statement
  1348  0e77 a90000             	lda #0
  1349                          cr_setd0:
  1350  0e7a 8500               	sta d0
  1351  0e7c 6402               	stz d0+2
  1352  0e7e aa                 	tax				; Z set if it's 0
  1353  0e7f 60                 	rts
  1354                          
  1355                          ; the next character must be D0, take it
  1356                          expect:
  1357  0e80 a500               	lda d0
  1358  0e82 48                 	pha
  1359  0e83 206f0e             	jsr peek
  1360  0e86 68                 	pla
  1361  0e87 4500               	eor d0
  1362  0e89 29ff00             	and #$ff
  1363  0e8c d007               	bne +
  1364  0e8e e634d002e636       	+INC32 a5
  1365  0e94 60                 	rts
  1366  0e95 a900004ccf1a       +	+ERROR E_SN
  1367                          
  1368                          ; is D0.B a letter? carry clear if so
  1369                          isalpha:
  1370  0e9b a500               	lda d0
  1371  0e9d 29ff00             	and #$ff
  1372                          ; the same for A (keeps A, X, Y)
  1373                          cr_isal:
  1374  0ea0 c94100             	cmp #'A'
  1375  0ea3 900e               	bcc cr_no
  1376  0ea5 c95b00             	cmp #'Z'+1
  1377  0ea8 9008               	bcc +
  1378  0eaa c96100             	cmp #'a'
  1379  0ead 9004               	bcc cr_no
  1380  0eaf c97b00             	cmp #'z'+1			; carry clear if below
  1381  0eb2 60                 +	rts
  1382                          cr_no:
  1383  0eb3 38                 	sec
  1384  0eb4 60                 	rts
  1385                          
  1386                          ; is D0.B a digit? carry clear if so
  1387                          isdigit:
  1388  0eb5 a500               	lda d0
  1389  0eb7 29ff00             	and #$ff
  1390                          ; the same for A (keeps A, X, Y)
  1391                          cr_isdg:
  1392  0eba c93000             	cmp #'0'
  1393  0ebd 90f4               	bcc cr_no
  1394  0ebf c93a00             	cmp #'9'+1			; carry clear if below
  1395  0ec2 60                 	rts
  1396                          
  1397                          ; is D0.B the start of a jump target (a digit or the * of a label)? carry clear if so
  1398                          isjump:
  1399  0ec3 a500               	lda d0
  1400  0ec5 29ff00             	and #$ff
  1401  0ec8 c92a00             	cmp #'*'
  1402  0ecb d0ed               	bne cr_isdg
  1403  0ecd 18                 	clc
  1404  0ece 60                 	rts
  1405                          
  1406                          ; can D0.B be in a label (letters, digits, _)? carry clear if so
  1407                          islabel:
  1408  0ecf a500               	lda d0
  1409  0ed1 29ff00             	and #$ff
  1410                          ; the same for A (keeps A, X, Y)
  1411                          cr_islab:
  1412  0ed4 c95f00             	cmp #'_'
  1413  0ed7 f005               	beq +
  1414  0ed9 20a00e             	jsr cr_isal
  1415  0edc b0dc               	bcs cr_isdg
  1416  0ede 18                 +	clc
  1417  0edf 60                 	rts
  1418                          
  1419                          ; A0 at a statement: move it to the ':' or the zero that ends it (keeps D1-D7/A1-A4)
  1420                          skipstmt:
  1421                          @l:
  1422  0ee0 a72029ff00         	+GETC a0
  1423  0ee5 f036               	beq @e
  1424  0ee7 c93a00             	cmp #':'
  1425  0eea f031               	beq @e
  1426  0eec c92200             	cmp #34
  1427  0eef d01a               	bne @t
  1428  0ef1 e620d002e622       	+INC32 a0
  1429                          @q:
  1430  0ef7 a72029ff00         	+GETC a0
  1431  0efc f01f               	beq @e
  1432  0efe e620d002e622       	+INC32 a0
  1433  0f04 c92200             	cmp #34
  1434  0f07 d0ee               	bne @q
  1435  0f09 80d5               	bra @l
  1436                          @t:
  1437  0f0b c98e00             	cmp #TK_REM
  1438  0f0e f012               	beq skipeol
  1439  0f10 c9ac00             	cmp #TK_APOS
  1440  0f13 f00d               	beq skipeol
  1441  0f15 e620d002e622       	+INC32 a0
  1442  0f1b 80c3               	bra @l
  1443                          @e:
  1444  0f1d 8500               	sta d0
  1445  0f1f 6402               	stz d0+2
  1446  0f21 60                 	rts
  1447                          
  1448                          ; A0 to the zero at the end of the line
  1449                          skipeol:
  1450  0f22 a72029ff00         	+GETC a0
  1451  0f27 f008               	beq +
  1452  0f29 e620d002e622       	+INC32 a0
  1453  0f2f 80f1               	bra skipeol
  1454  0f31 60                 +	rts
  1455                          
  1456                          ; A0 at the ':' or zero after a statement in line A1: go to the start of the next statement
  1457                          ; (into the next line if need be). N set (D0 = -1) at the end of the program
  1458                          nextstmt:
  1459  0f32 a72029ff00         	+GETC a0
  1460  0f37 f008               	beq @nl
  1461  0f39 e620d002e622       	+INC32 a0
  1462  0f3f 801e               	bra @ok
  1463                          @nl:
  1464  0f41 a724               	lda [a1]
  1465  0f43 18                 	clc
  1466  0f44 6524               	adc a1
  1467  0f46 8524               	sta a1
  1468  0f48 9002               	bcc +
  1469  0f4a e626               	inc a1+2
  1470  0f4c a724               +	lda [a1]
  1471  0f4e f017               	beq @end
  1472  0f50 18                 	clc
  1473  0f51 a524               	lda a1
  1474  0f53 690600             	adc #LH
  1475  0f56 8520               	sta a0
  1476  0f58 a526               	lda a1+2
  1477  0f5a 690000             	adc #0
  1478  0f5d 8522               	sta a0+2
  1479                          @ok:
  1480  0f5f 64006402           	+CLR32 d0
  1481  0f63 a90000             	lda #0
  1482  0f66 60                 	rts
  1483                          @end:
  1484  0f67 a9ffff             	lda #$ffff
  1485  0f6a 8500               	sta d0
  1486  0f6c 8502               	sta d0+2
  1487  0f6e 60                 	rts
  1488                          
  1489                          ; skip spaces at A0, D0 = the next byte (Z set if it's 0)
  1490                          peeka0:
  1491  0f6f a72029ff00         	+GETC a0
  1492  0f74 c92000             	cmp #' '
  1493  0f77 d008               	bne +
  1494  0f79 e620d002e622       	+INC32 a0
  1495  0f7f 80ee               	bra peeka0
  1496  0f81 4c7a0e             +	jmp cr_setd0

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
     9  0f84 a734               	lda [a5]
    10  0f86 e634d002e636       	+INC32 a5
    11  0f8c 29ff00             	and #$00ff
    12  0f8f 8500               	sta d0
    13  0f91 60                 	rts
    14                          tk_peek5:				; A = d0 = the byte at A5 (not taken), Z set if 0
    15  0f92 a734               	lda [a5]
    16  0f94 29ff00             	and #$00ff
    17  0f97 8500               	sta d0
    18  0f99 60                 	rts
    19                          tk_put:					; the byte at A1 = A, A1 + 1. keeps A
    20  0f9a e220               	+A8
    21  0f9c 8724               	sta [a1]
    22  0f9e c220               	+A16
    23  0fa0 e624d002e626       	+INC32 a1
    24  0fa6 60                 	rts
    25                          tk_g1:					; A = the byte at A1 (taken), Z set if 0
    26  0fa7 a724               	lda [a1]
    27  0fa9 e624d002e626       	+INC32 a1
    28  0faf 29ff00             	and #$00ff
    29  0fb2 60                 	rts
    30                          tk_chk:					; Line too long unless A1 - A3 < MAXLINE
    31  0fb3 a524               	lda a1
    32  0fb5 38                 	sec
    33  0fb6 e52c               	sbc a3
    34  0fb8 c9f401             	cmp #MAXLINE
    35  0fbb b001               	bcs +
    36  0fbd 60                 	rts
    37  0fbe a914004ccf1a       +	+ERROR E_LL
    38                          tk_wput:				; D_WORD(A6) + D2 = A (a byte), D2 + 1
    39  0fc4 48                 	pha
    40  0fc5 a508               	lda d2
    41  0fc7 18                 	clc
    42  0fc8 698001             	adc #D_WORD
    43  0fcb a8                 	tay
    44  0fcc 68                 	pla
    45  0fcd e220               	+A8
    46  0fcf 9738               	sta [a6],y
    47  0fd1 c220               	+A16
    48  0fd3 e608               	inc d2
    49  0fd5 60                 	rts
    50                          
    51                          ; crunch the text at A5 into tokens at A1. Keywords are whole words, so they have to be
    52                          ; separated from names (FOR I=1 TO 10, not FORI=1TO10). Letters outside strings, REM and
    53                          ; DATA are made upper case. Returns A1 after the final zero
    54                          crunch:
    55  0fd6 a524852ca526852e   	+MOV32 a1,a3			; start, for the length check
    56                          @l:
    57  0fde 20b30f             	jsr tk_chk
    58  0fe1 20840f             	jsr tk_get5
    59  0fe4 d003               	bne +
    60  0fe6 82d901             	brl @end
    61  0fe9 c92200             +	cmp #'"'
    62  0fec f02f               	beq @str
    63  0fee c93f00             	cmp #'?'
    64  0ff1 f019               	beq @print
    65  0ff3 c92700             	cmp #$27
    66  0ff6 f01c               	beq @apos
    67  0ff8 c92a00             	cmp #'*'
    68  0ffb f035               	beq @star
    69  0ffd 209b0e             	jsr isalpha
    70  1000 b003               	bcs +
    71  1002 829100             	brl @word
    72  1005 a500               +	lda d0
    73  1007 209a0f             	jsr tk_put
    74  100a 80d2               	bra @l
    75                          @print:
    76  100c a99200             	lda #TK_PRINT
    77  100f 209a0f             	jsr tk_put
    78  1012 80ca               	bra @l
    79                          @apos:
    80  1014 a9ac00             	lda #TK_APOS
    81  1017 209a0f             	jsr tk_put
    82  101a 826101             	brl @raw
    83                          @str:
    84  101d 209a0f             	jsr tk_put
    85                          @sl:
    86  1020 20840f             	jsr tk_get5
    87  1023 d003               	bne +
    88  1025 829a01             	brl @end
    89  1028 209a0f             +	jsr tk_put
    90  102b c92200             	cmp #'"'
    91  102e d0f0               	bne @sl
    92  1030 80ac               	bra @l
    93                          @star:
    94                          	; *name is a label at the start of a statement or after GOTO, GOSUB, THEN, ELSE,
    95                          	; RESTORE, RUN, RESUME or a comma (ON ... GOTO); anywhere else * multiplies
    96  1032 209a0f             	jsr tk_put
    97  1035 20920f             	jsr tk_peek5
    98  1038 209b0e             	jsr isalpha
    99  103b b0a1               	bcs @l
   100  103d a524               	lda a1
   101  103f 18                 	clc				; Y = the offset of the * from the start, minus 1
   102  1040 e52c               	sbc a3
   103  1042 a8                 	tay
   104                          @sb:
   105  1043 c00000             	cpy #0
   106  1046 f020               	beq @lab			; the start of the line
   107  1048 88                 	dey
   108  1049 b72c               	lda [a3],y
   109  104b 29ff00             	and #$00ff
   110  104e c92000             	cmp #' '
   111  1051 f0f0               	beq @sb
   112  1053 8540               	sta t0
   113  1055 a20800             	ldx #@aftere-@after-1
   114  1058 bd8d10             -	lda @after,x
   115  105b 29ff00             	and #$00ff
   116  105e c540               	cmp t0
   117  1060 f006               	beq @lab
   118  1062 ca                 	dex
   119  1063 10f3               	bpl -
   120  1065 8276ff             	brl @l
   121                          @lab:
   122  1068 20920f             	jsr tk_peek5
   123  106b 20cf0e             	jsr islabel
   124  106e 9003               	bcc +
   125  1070 826bff             	brl @l
   126  1073 e634d002e636       +	+INC32 a5
   127  1079 a500               	lda d0
   128  107b c96100             	cmp #'a'
   129  107e 9008               	bcc @lu
   130  1080 c97b00             	cmp #'z'+1
   131  1083 b003               	bcs @lu
   132  1085 29df00             	and #$00df
   133                          @lu:
   134  1088 209a0f             	jsr tk_put
   135  108b 80db               	bra @lab
   136                          @after:
   137  108d 3a2c888cc1a28b89...	!byte ':',',',TK_GOTO,TK_GOSUB,TK_THEN,TK_ELSE,TK_RESTORE,TK_RUN,TK_RESUME
   138                          @aftere:
   139                          @word:
   140                          	; a name or a keyword: letters and digits, then maybe $ % &
   141  1096 6408               	stz d2				; length
   142  1098 a534d002c636c634   	+DEC32 a5
   143                          @wl:
   144  10a0 20920f             	jsr tk_peek5
   145  10a3 209b0e             	jsr isalpha
   146  10a6 9005               	bcc @wc
   147  10a8 20b50e             	jsr isdigit
   148  10ab b01c               	bcs @wsfx
   149                          @wc:
   150  10ad a500               	lda d0
   151  10af c96100             	cmp #'a'
   152  10b2 9003               	bcc @wu
   153  10b4 e92000             	sbc #$20
   154                          @wu:
   155  10b7 e634d002e636       	+INC32 a5
   156  10bd a608               	ldx d2
   157  10bf e02800             	cpx #40
   158  10c2 b0dc               	bcs @wl				; much too long to be anything; the name check catches it
   159  10c4 20c40f             	jsr tk_wput
   160  10c7 80d7               	bra @wl
   161                          @wsfx:
   162  10c9 a500               	lda d0
   163  10cb c92400             	cmp #'$'
   164  10ce f01c               	beq @ws
   165  10d0 c92500             	cmp #'%'
   166  10d3 f017               	beq @ws
   167  10d5 c92600             	cmp #'&'
   168  10d8 d01d               	bne @we
   169  10da a00100             	ldy #1
   170  10dd b734               	lda [a5],y
   171  10df 29ff00             	and #$00ff
   172  10e2 c94800             	cmp #'H'			; A&H.. would be odd; &H after a name is not a suffix
   173  10e5 f010               	beq @we
   174  10e7 c96800             	cmp #'h'
   175  10ea f00b               	beq @we
   176                          @ws:
   177  10ec e634d002e636       	+INC32 a5
   178  10f2 a500               	lda d0
   179  10f4 20c40f             	jsr tk_wput
   180                          @we:
   181  10f7 a90000             	lda #0
   182  10fa 20c40f             	jsr tk_wput
   183  10fd 20d211             	jsr findkw
   184  1100 a500               	lda d0
   185  1102 d03f               	bne @kw
   186                          	; FNname / PROCname: the FN or PROC keyword, then the name
   187  1104 a08001             	ldy #D_WORD
   188  1107 b738               	lda [a6],y
   189  1109 c9464e             	cmp #'F'+'N'*256
   190  110c d013               	bne @pr
   191  110e a08201             	ldy #D_WORD+2
   192  1111 20c811             	jsr tk_isal
   193  1114 b050               	bcs @name
   194  1116 a9cc00             	lda #TK_FN
   195  1119 209a0f             	jsr tk_put
   196  111c a98201             	lda #D_WORD+2
   197  111f 8048               	bra @nl0
   198                          @pr:
   199  1121 c95052             	cmp #'P'+'R'*256
   200  1124 d040               	bne @name
   201  1126 a08201             	ldy #D_WORD+2
   202  1129 b738               	lda [a6],y
   203  112b c94f43             	cmp #'O'+'C'*256
   204  112e d036               	bne @name
   205  1130 a08401             	ldy #D_WORD+4
   206  1133 20c811             	jsr tk_isal
   207  1136 b02e               	bcs @name
   208  1138 a9c000             	lda #TK_PROC
   209  113b 209a0f             	jsr tk_put
   210  113e a98401             	lda #D_WORD+4
   211  1141 8026               	bra @nl0
   212                          @kw:
   213  1143 c900ff             	cmp #TK_EXT*256
   214  1146 900e               	bcc @k1
   215  1148 48                 	pha
   216  1149 a9ff00             	lda #TK_EXT			; a two byte token
   217  114c 209a0f             	jsr tk_put
   218  114f 68                 	pla
   219  1150 209a0f             	jsr tk_put
   220  1153 8288fe             	brl @l
   221                          @k1:
   222  1156 209a0f             	jsr tk_put
   223  1159 c98e00             	cmp #TK_REM
   224  115c f020               	beq @raw
   225  115e c98300             	cmp #TK_DATA
   226  1161 f028               	beq @data
   227  1163 8278fe             	brl @l
   228                          @name:
   229  1166 a98001             	lda #D_WORD
   230                          @nl0:
   231  1169 8508               	sta d2
   232                          @nl:
   233  116b a408               	ldy d2
   234  116d b738               	lda [a6],y
   235  116f 29ff00             	and #$00ff
   236  1172 d003               	bne +
   237  1174 8267fe             	brl @l
   238  1177 209a0f             +	jsr tk_put
   239  117a e608               	inc d2
   240  117c 80ed               	bra @nl
   241                          @raw:
   242                          	; the rest of the line as it is
   243  117e 20b30f             	jsr tk_chk
   244  1181 20840f             	jsr tk_get5
   245  1184 f03c               	beq @end
   246  1186 209a0f             	jsr tk_put
   247  1189 80f3               	bra @raw
   248                          @data:
   249                          	; as it is, up to a ':' outside quotes
   250  118b 6404               	stz d1				; in quotes
   251                          @dl:
   252  118d 20b30f             	jsr tk_chk
   253  1190 20920f             	jsr tk_peek5
   254  1193 f027               	beq @end0
   255  1195 c92200             	cmp #'"'
   256  1198 d007               	bne @dq
   257  119a a504               	lda d1
   258  119c 49ff00             	eor #$00ff
   259  119f 8504               	sta d1
   260                          @dq:
   261  11a1 a504               	lda d1
   262  11a3 d00a               	bne @dc
   263  11a5 a500               	lda d0
   264  11a7 c93a00             	cmp #':'
   265  11aa d003               	bne @dc
   266  11ac 822ffe             	brl @l
   267                          @dc:
   268  11af e634d002e636       	+INC32 a5
   269  11b5 a500               	lda d0
   270  11b7 209a0f             	jsr tk_put
   271  11ba 80d1               	bra @dl
   272                          @end0:
   273  11bc e634d002e636       	+INC32 a5
   274                          @end:
   275  11c2 a90000             	lda #0
   276  11c5 4c9a0f             	jmp tk_put
   277                          
   278                          ; is the byte at D_WORD+Y(A6) a letter? carry clear if so (d0 = it)
   279                          tk_isal:
   280  11c8 b738               	lda [a6],y
   281  11ca 29ff00             	and #$00ff
   282  11cd 8500               	sta d0
   283  11cf 4c9b0e             	jmp isalpha
   284                          
   285                          ; look up the word at D_WORD. D0 = its token, or 0. keeps the pseudo registers but d0
   286                          findkw:
   287  11d2 a21113             	ldx #kwtab
   288  11d5 a98000             	lda #$80
   289  11d8 20e711             	jsr tk_find
   290  11db d009               	bne @r
   291  11dd a25e12             	ldx #kwtab2
   292  11e0 a901ff             	lda #TK_EXT*256+1		; two byte tokens
   293  11e3 20e711             	jsr tk_find
   294                          @r:
   295  11e6 60                 	rts
   296                          
   297                          ; look in table X (numbered from A): D0 = the token, Z clear if found
   298                          tk_find:
   299  11e7 8540               	sta t0
   300                          @l:
   301  11e9 bd0000             	lda+2 0,x
   302  11ec 29ff00             	and #$00ff
   303  11ef f02a               	beq @no				; end of the table
   304  11f1 a08001             	ldy #D_WORD
   305  11f4 e220               	+A8
   306                          @c:
   307  11f6 bd0000             	lda+2 0,x
   308  11f9 d738               	cmp [a6],y
   309  11fb d00f               	bne @skip
   310  11fd e8                 	inx
   311  11fe c8                 	iny
   312  11ff c900               	cmp #0
   313  1201 d0f3               	bne @c
   314  1203 c220               	+A16
   315  1205 a540               	lda t0
   316  1207 8500               	sta d0
   317  1209 6402               	stz d0+2
   318  120b 60                 	rts
   319                          @skip:
   320  120c c220               	+A16
   321                          @s:
   322  120e bd0000             	lda+2 0,x
   323  1211 e8                 	inx
   324  1212 29ff00             	and #$00ff
   325  1215 d0f7               	bne @s
   326  1217 e640               	inc t0
   327  1219 80ce               	bra @l
   328                          @no:
   329  121b 6400               	stz d0
   330  121d 6402               	stz d0+2
   331  121f a90000             	lda #0
   332  1222 60                 	rts
   333                          
   334                          ; X = the address of string A (0 = the first) of the zero separated table X. uses A, Y
   335                          tk_nth:
   336  1223 a8                 	tay
   337  1224 f00c               	beq @r
   338                          @s:
   339  1226 bd0000             	lda+2 0,x
   340  1229 e8                 	inx
   341  122a 29ff00             	and #$00ff
   342  122d d0f7               	bne @s
   343  122f 88                 	dey
   344  1230 d0f4               	bne @s
   345                          @r:
   346  1232 60                 	rts
   347                          
   348                          ; print keyword D0 (a token). keeps the pseudo registers
   349                          putkw:
   350  1233 a500               	lda d0
   351  1235 297f00             	and #$007f
   352  1238 a21113             	ldx #kwtab
   353  123b 8009               	bra tk_putn
   354                          
   355                          ; print two byte keyword D0 (the TX_ number). keeps the pseudo registers
   356                          putkwx:
   357  123d a500               	lda d0
   358  123f 291f00             	and #$001f
   359  1242 3a                 	dec
   360  1243 a25e12             	ldx #kwtab2
   361                          ; print string A of table X (code bank). keeps the pseudo registers
   362                          tk_putn:
   363  1246 202312             	jsr tk_nth
   364  1249 d422d420           	+PUSH32 a0
   365  124d 8620               	stx a0
   366  124f a91d00             	lda #CB>>16
   367  1252 8522               	sta a0+2
   368  1254 20740d             	jsr puts
   369  1257 688520688522       	+POP32 a0
   370  125d 60                 	rts
   371                          
   372                          ; the keywords with two byte tokens ($ff, then 1, 2, ...)
   373                          kwtab2:
   374  125e 54494d4547455400...	!tx "TIMEGET",0,"TIME$",0,"TIMEYEAR",0,"TIMEMONTH",0,"TIMEDOM",0,"TIMEDOW",0
   375  128f 54494d45484f5552...	!tx "TIMEHOUR",0,"TIMEMINUTE",0,"TIMESECOND",0,"TIMEMS",0,"TIMEEPOCH",0
   376  12bf 48454c5000504143...	!tx "HELP",0,"PACK",0,"UNPACK",0,"GRADRECTANGLE",0,"GRADCIRCLE",0,"DITHER",0,"DRAWTEXT",0,"TEXTWIDTH",0,"MLIST",0,"INGEST",0
   377  1310 00                 	!byte 0
   378                          
   379                          ; the keywords in token order (from $80). A word is a keyword only if it matches exactly
   380                          kwtab:
   381  1311 454e4400464f5200...	!tx "END",0,"FOR",0,"NEXT",0,"DATA",0,"INPUT",0,"DIM",0,"READ",0,"LET",0
   382  1336 474f544f0052554e...	!tx "GOTO",0,"RUN",0,"IF",0,"RESTORE",0,"GOSUB",0,"RETURN",0,"REM",0,"STOP",0
   383  1360 4f4e00504f4b4500...	!tx "ON",0,"POKE",0,"PRINT",0,"CONT",0,"LIST",0,"CLEAR",0,"NEW",0,"CLS",0
   384  1386 4c4f434154450043...	!tx "LOCATE",0,"COLOR",0,"WHILE",0,"WEND",0,"REPEAT",0,"UNTIL",0,"SWITCH",0,"CASE",0
   385  13b7 44454641554c5400...	!tx "DEFAULT",0,"ENDSWITCH",0,"ELSE",0,"ENDIF",0,"CALL",0,"MONITOR",0,"BYE",0,"DELETE",0
   386  13ec 52414e444f4d495a...	!tx "RANDOMIZE",0,"TRON",0,"TROFF",0,"LINE",0,"'",0,"LOMEM",0,"HIMEM",0
   387  1414 4752005445585400...	!tx "GR",0,"TEXT",0,"GRCLS",0,"PLOT",0,"GRCOLOR",0,"RECTANGLE",0,"CIRCLE",0
   388  1440 46494c4c52454354...	!tx "FILLRECTANGLE",0,"FILLCIRCLE",0
   389  1459 4445460053574150...	!tx "DEF",0,"SWAP",0,"RENUM",0,"RESUME",0,"ERROR",0,"ELSEIF",0,"LABELS",0,"ARRAYS",0,"PROC",0
   390                          	; $c1
   391  148f 5448454e00544f00...	!tx "THEN",0,"TO",0,"STEP",0,"AND",0,"OR",0,"XOR",0,"NOT",0,"MOD",0,"TAB",0,"SPC",0
   392  14b7 5553494e4700464e...	!tx "USING",0,"FN",0
   393                          	; $cd: functions
   394  14c0 53474e00494e5400...	!tx "SGN",0,"INT",0,"FIX",0,"ABS",0,"SQR",0,"RND",0,"LOG",0,"LN",0
   395  14df 4c4f473130004558...	!tx "LOG10",0,"EXP",0,"SIN",0,"COS",0,"TAN",0,"ATN",0,"ASN",0,"ACS",0
   396  1501 504900524f4f5400...	!tx "PI",0,"ROOT",0,"PEEK",0,"FRE",0,"LEN",0,"ASC",0,"VAL",0,"CHR$",0
   397  1523 53545224004c4546...	!tx "STR$",0,"LEFT$",0,"RIGHT$",0,"MID$",0,"HEX$",0,"DEC",0,"INSTR",0
   398  1549 535452494e472400...	!tx "STRING$",0,"SPACE$",0,"UCASE$",0,"LCASE$",0,"INKEY$",0,"POS",0,"CINT",0
   399  1576 4552520045524c00...	!tx "ERR",0,"ERL",0,"RNDBYTE",0,"IRND",0
   400  158b 00                 	!byte 0
   401                          
   402                          ; ---------------------------------------------------------------- LIST, DELETE
   403                          
   404                          ; parse a line range at A5: [n][-[m]] -> D6 = from, D7 = to. D5 = 1 if anything was given
   405                          range:
   406  158c 6418641a           	+CLR32 d6
   407  1590 a9feff851ca9ffff...	+LDI32 DIRECT-1,d7
   408  159a 64146416           	+CLR32 d5
   409  159e 206f0e             	jsr peek
   410  15a1 20b50e             	jsr isdigit
   411  15a4 b01b               	bcs @dash
   412  15a6 202505             	jsr linenum
   413  15a9 a5008518a502851a   	+MOV32 d0,d6
   414  15b1 a500851ca502851e   	+MOV32 d0,d7
   415  15b9 a90100             	lda #1
   416  15bc 8514               	sta d5
   417  15be 206f0e             	jsr peek
   418                          @dash:
   419  15c1 a500               	lda d0
   420  15c3 29ff00             	and #$00ff
   421  15c6 c92d00             	cmp #'-'
   422  15c9 d028               	bne @r
   423  15cb e634d002e636       	+INC32 a5
   424  15d1 a90100             	lda #1
   425  15d4 8514               	sta d5
   426  15d6 a9feff851ca9ffff...	+LDI32 DIRECT-1,d7
   427  15e0 206f0e             	jsr peek
   428  15e3 20b50e             	jsr isdigit
   429  15e6 b00b               	bcs @r
   430  15e8 202505             	jsr linenum
   431  15eb a500851ca502851e   	+MOV32 d0,d7
   432                          @r:
   433  15f3 60                 	rts
   434                          
   435                          ; d0:d1 = 0:the number of line A0. Z set if it's DIRECT (a direct command)
   436                          tk_lnum:
   437  15f4 6400               	stz d0
   438  15f6 6402               	stz d0+2
   439  15f8 a00200             	ldy #LNUM
   440  15fb b720               	lda [a0],y
   441  15fd 8504               	sta d1
   442  15ff c8                 	iny
   443  1600 c8                 	iny
   444  1601 b720               	lda [a0],y
   445  1603 8506               	sta d1+2
   446  1605 2504               	and d1
   447  1607 c9ffff             	cmp #$ffff
   448  160a 60                 	rts
   449                          
   450                          ; A0 = the next line (A0 + its length). A = the next line's length, Z set if it's the end
   451                          tk_nxl:
   452  160b 18                 	clc
   453  160c a720               	lda [a0]
   454  160e 6520               	adc a0
   455  1610 8520               	sta a0
   456  1612 a522               	lda a0+2
   457  1614 690000             	adc #0
   458  1617 8522               	sta a0+2
   459  1619 a720               	lda [a0]
   460  161b 60                 	rts
   461                          
   462                          st_list:
   463  161c 208c15             	jsr range
   464  161f a5188500a51a8502   	+MOV32 d6,d0
   465  1627 20ae0a             	jsr findline
   466  162a 20a98a             	jsr pgstart
   467                          @l:
   468  162d a720               	lda [a0]
   469  162f f054               	beq @done
   470  1631 20f415             	jsr tk_lnum
   471  1634 a51ec506d004a51c...	+CMP32 d1,d7			; past the end of the range?
   472  163e 9045               	bcc @done
   473  1640 205917             	jsr listline
   474  1643 208816             	jsr linelen			; the rows it took (a long line wraps)
   475  1646 a25000             	ldx #80
   476  1649 af20fc1b           	lda IO_VIDMODE
   477  164d 29ff00             	and #$00ff
   478  1650 c90900             	cmp #9
   479  1653 f003               	beq +
   480  1655 a22800             	ldx #40
   481  1658 8640               +	stx t0
   482  165a a20100             	ldx #1
   483  165d a500               	lda d0
   484  165f c540               -	cmp t0
   485  1661 9005               	bcc +
   486  1663 e540               	sbc t0
   487  1665 e8                 	inx
   488  1666 80f7               	bra -
   489  1668 8600               +	stx d0
   490  166a 6402               	stz d0+2
   491  166c d422d420           	+PUSH32 a0
   492  1670 209e8b             	jsr pgrows			; a full screen: wait for space
   493  1673 688520688522       	+POP32 a0
   494  1679 a500               	lda d0				; (-1: stop)
   495  167b 3008               	bmi @done
   496  167d 200b16             	jsr tk_nxl
   497  1680 20dd17             	jsr brkkey
   498  1683 f0a8               	beq @l
   499                          @done:
   500  1685 4c0c04             	jmp ready
   501                          
   502                          ; how many characters LIST prints for line A0 -> D0. keeps everything else
   503                          linelen:
   504  1688 d406d404           	+PUSH32 d1
   505  168c d40ad408           	+PUSH32 d2
   506  1690 d40ed40c           	+PUSH32 d3
   507  1694 d422d420           	+PUSH32 a0
   508  1698 d42ad428           	+PUSH32 a2
   509  169c a5208528a522852a   	+MOV32 a0,a2
   510  16a4 20f415             	jsr tk_lnum
   511  16a7 209073             	jsr itoa			; the number
   512  16aa a90100             	lda #1				; and the space after it
   513  16ad 850c               	sta d3
   514  16af a00000             	ldy #0
   515                          @n:
   516  16b2 b720               	lda [a0],y
   517  16b4 29ff00             	and #$00ff
   518  16b7 f005               	beq @t
   519  16b9 e60c               	inc d3
   520  16bb c8                 	iny
   521  16bc 80f4               	bra @n
   522                          @t:
   523  16be a90600             	lda #LH
   524  16c1 8544               	sta t1
   525  16c3 6408               	stz d2				; in quotes
   526  16c5 6404               	stz d1				; the last keyword
   527                          @l:
   528  16c7 a444               	ldy t1
   529  16c9 b728               	lda [a2],y
   530  16cb 29ff00             	and #$00ff
   531  16ce f064               	beq @e
   532  16d0 e644               	inc t1
   533  16d2 c92200             	cmp #'"'
   534  16d5 d009               	bne @q
   535  16d7 48                 	pha
   536  16d8 a508               	lda d2
   537  16da 49ff00             	eor #$00ff
   538  16dd 8508               	sta d2
   539  16df 68                 	pla
   540                          @q:
   541  16e0 a608               	ldx d2
   542  16e2 d04c               	bne @one
   543  16e4 c98000             	cmp #$80
   544  16e7 9047               	bcc @one
   545  16e9 c9ff00             	cmp #TK_EXT
   546  16ec d00f               	bne @kw
   547  16ee a444               	ldy t1
   548  16f0 b728               	lda [a2],y
   549  16f2 e644               	inc t1
   550  16f4 291f00             	and #$001f
   551  16f7 3a                 	dec
   552  16f8 a25e12             	ldx #kwtab2
   553  16fb 8008               	bra @kn
   554                          @kw:
   555  16fd 8504               	sta d1
   556  16ff 297f00             	and #$007f
   557  1702 a21113             	ldx #kwtab
   558                          @kn:
   559  1705 202312             	jsr tk_nth
   560                          @kl:
   561  1708 bd0000             	lda+2 0,x
   562  170b e8                 	inx
   563  170c 29ff00             	and #$00ff
   564  170f f004               	beq @kd
   565  1711 e60c               	inc d3
   566  1713 80f3               	bra @kl
   567                          @kd:
   568  1715 a504               	lda d1
   569  1717 c98e00             	cmp #TK_REM
   570  171a f005               	beq @raw
   571  171c c9ac00             	cmp #TK_APOS
   572  171f d0a6               	bne @l
   573                          @raw:
   574  1721 a444               	ldy t1
   575  1723 b728               	lda [a2],y
   576  1725 29ff00             	and #$00ff
   577  1728 f00a               	beq @e
   578  172a e644               	inc t1
   579  172c e60c               	inc d3
   580  172e 80f1               	bra @raw
   581                          @one:
   582  1730 e60c               	inc d3
   583  1732 8093               	bra @l
   584                          @e:
   585  1734 a50c               	lda d3
   586  1736 8500               	sta d0
   587  1738 6402               	stz d0+2
   588  173a 68852868852a       	+POP32 a2
   589  1740 688520688522       	+POP32 a0
   590  1746 68850c68850e       	+POP32 d3
   591  174c 68850868850a       	+POP32 d2
   592  1752 688504688506       	+POP32 d1
   593  1758 60                 	rts
   594                          
   595                          ; print line A0 (number, a space, the text). keeps A0
   596                          listline:
   597  1759 d422d420           	+PUSH32 a0
   598  175d d426d424           	+PUSH32 a1
   599  1761 18                 	clc
   600  1762 a520               	lda a0
   601  1764 690600             	adc #LH
   602  1767 8524               	sta a1
   603  1769 a522               	lda a0+2
   604  176b 690000             	adc #0
   605  176e 8526               	sta a1+2
   606  1770 20f415             	jsr tk_lnum
   607  1773 20ac0d             	jsr pint
   608  1776 20470d             	jsr space
   609  1779 6404               	stz d1				; in quotes
   610                          @l:
   611  177b 20a70f             	jsr tk_g1
   612  177e f048               	beq @e
   613  1780 c92200             	cmp #'"'
   614  1783 d009               	bne @t
   615  1785 48                 	pha
   616  1786 a504               	lda d1
   617  1788 49ff00             	eor #$00ff
   618  178b 8504               	sta d1
   619  178d 68                 	pla
   620                          @t:
   621  178e a604               	ldx d1
   622  1790 d027               	bne @c
   623  1792 c98000             	cmp #$80
   624  1795 9022               	bcc @c
   625  1797 c9ff00             	cmp #TK_EXT
   626  179a d00a               	bne @k
   627  179c 20a70f             	jsr tk_g1
   628  179f 8500               	sta d0
   629  17a1 203d12             	jsr putkwx
   630  17a4 80d5               	bra @l
   631                          @k:
   632  17a6 8500               	sta d0
   633  17a8 203312             	jsr putkw
   634  17ab a500               	lda d0
   635  17ad c98e00             	cmp #TK_REM
   636  17b0 f00c               	beq @raw
   637  17b2 c9ac00             	cmp #TK_APOS
   638  17b5 f007               	beq @raw
   639  17b7 80c2               	bra @l
   640                          @c:
   641  17b9 20d817             	jsr tk_putc
   642  17bc 80bd               	bra @l
   643                          @raw:
   644  17be 20a70f             	jsr tk_g1
   645  17c1 f005               	beq @e
   646  17c3 20d817             	jsr tk_putc
   647  17c6 80f6               	bra @raw
   648                          @e:
   649  17c8 20420d             	jsr crlf
   650  17cb 688524688526       	+POP32 a1
   651  17d1 688520688522       	+POP32 a0
   652  17d7 60                 	rts
   653                          
   654                          ; print the byte in A (d0 = it)
   655                          tk_putc:
   656  17d8 8500               	sta d0
   657  17da 4cfd0c             	jmp putc
   658                          
   659                          ; Ctrl-Z (the break key) waiting? Z clear (and the key taken) if so
   660                          brkkey:
   661  17dd af00fc1b           	lda IO_KEYQ_SIZE
   662  17e1 29ff00             	and #$00ff
   663  17e4 f015               	beq @r
   664  17e6 e220               	+A8
   665  17e8 a91a               	lda #BRKKEY
   666  17ea 8f04fc1b           	sta IO_KEYQ_FIND		; anywhere in the queue
   667  17ee c220               	+A16
   668  17f0 6402               	stz d0+2
   669  17f2 af05fc1b           	lda IO_KEYQ_FOUND
   670  17f6 29ff00             	and #$00ff
   671  17f9 8500               	sta d0
   672                          @r:
   673  17fb 60                 	rts
   674                          
   675                          st_delete:
   676  17fc 208c15             	jsr range
   677  17ff a5140516           	+TST32 d5
   678  1803 f05d               	beq @sn
   679                          @l:
   680  1805 a5188500a51a8502   	+MOV32 d6,d0
   681  180d 20ae0a             	jsr findline
   682  1810 a720               	lda [a0]
   683  1812 f03c               	beq @done
   684  1814 20f415             	jsr tk_lnum
   685  1817 a51ec506d004a51c...	+CMP32 d1,d7
   686  1821 902d               	bcc @done
   687  1823 a5048518a506851a   	+MOV32 d1,d6			; delete this one
   688  182b d41ad418           	+PUSH32 d6
   689  182f d41ed41c           	+PUSH32 d7
   690  1833 a504851ca506851e   	+MOV32 d1,d7
   691  183b 6418641a           	+CLR32 d6
   692  183f 20e10a             	jsr edit_line
   693  1842 68851c68851e       	+POP32 d7
   694  1848 68851868851a       	+POP32 d6
   695  184e 80b5               	bra @l
   696                          @done:
   697  1850 207c0c             	jsr clear_all
   698  1853 a04000a900009738...	+CLRD32 D_CONTPTR
   699  185f 4c0c04             	jmp ready
   700                          @sn:
   701  1862 a900004ccf1a       	+ERROR E_SN
   702                          
   703                          ; ---------------------------------------------------------------- running
   704                          
   705                          ; start the statement at A5 (or the ':' or end of line before it)
   706                          newstmt:
   707  1868 a05407             	ldy #D_STMTSP			; (STACKTOP, or the base of an FN/PROC call)
   708  186b b738               	lda [a6],y
   709  186d 1b                 	tcs
   710  186e 20dd17             	jsr brkkey			; Ctrl-Z? (even behind keys typed ahead)
   711  1871 f003               	beq @nb
   712  1873 4c941e             	jmp do_break
   713                          @nb:
   714  1876 a01400b7388500c8...	+LDD32 D_VARBOT,d0		; temporaries start again (below the caller's, in a call)
   715  1883 a05807b7388504c8...	+LDD32 D_TMPBASE,d1
   716  1890 0504               	ora d1
   717  1892 f014               	beq @tb
   718  1894 a506c502d004a504...	+CMP32 d0,d1
   719  189e b008               	bcs @tb
   720  18a0 a5048500a5068502   	+MOV32 d1,d0
   721                          @tb:
   722  18a8 a02000a5009738c8...	+STD32 d0,D_TMPPTR
   723                          	; low on space and some of the heap is dead: compact it now, while no temporary
   724                          	; string can be pointing into it
   725  18b5 a02400b738c8c817...	+TSTD32 D_GARBAGE
   726  18be f023               	beq @s
   727  18c0 a01c00             	ldy #D_STRTOP
   728  18c3 38                 	sec
   729  18c4 a500               	lda d0
   730  18c6 f738               	sbc [a6],y
   731  18c8 8500               	sta d0
   732  18ca c8                 	iny
   733  18cb c8                 	iny
   734  18cc a502               	lda d0+2
   735  18ce f738               	sbc [a6],y
   736  18d0 8502               	sta d0+2
   737  18d2 a502c90200d005a5...	+CMPI32 $22000,d0
   738  18de b003               	bcs @s
   739  18e0 20957a             	jsr gc
   740                          @s:
   741  18e3 20840f             	jsr tk_get5
   742  18e6 d003               	bne +
   743  18e8 4c381a             	jmp nextline
   744  18eb c92000             +	cmp #' '
   745  18ee f0f3               	beq @s
   746  18f0 c93a00             	cmp #':'
   747  18f3 f0ee               	beq @s
   748  18f5 a02c00             	ldy #D_STMT
   749  18f8 a534               	lda a5
   750  18fa 38                 	sec
   751  18fb e90100             	sbc #1
   752  18fe 9738               	sta [a6],y
   753  1900 c8                 	iny
   754  1901 c8                 	iny
   755  1902 a536               	lda a5+2
   756  1904 e90000             	sbc #0
   757  1907 9738               	sta [a6],y
   758  1909 a500               	lda d0
   759  190b c98000             	cmp #$80
   760  190e 9053               	bcc ns_let
   761  1910 c9e800             	cmp #TK_MID
   762  1913 d005               	bne @nm
   763  1915 203454             	jsr st_midset
   764  1918 802c               	bra after_stmt
   765                          @nm:
   766  191a c9ff00             	cmp #TK_EXT
   767  191d d01a               	bne @nx
   768  191f 20840f             	jsr tk_get5			; a two byte token: TIMEGET, HELP... are statements
   769  1922 a20000             	ldx #0
   770                          @xl:
   771  1925 bd8c19             	lda tk_xst,x
   772  1928 f033               	beq ns_sn
   773  192a c500               	cmp d0
   774  192c f006               	beq @xf
   775  192e e8                 	inx
   776  192f e8                 	inx
   777  1930 e8                 	inx
   778  1931 e8                 	inx
   779  1932 80f1               	bra @xl
   780                          @xf:
   781  1934 fc8e19             	jsr (tk_xst+2,x)
   782  1937 800d               	bra after_stmt
   783                          @nx:
   784  1939 c9c100             	cmp #TK_LASTST+1
   785  193c b01f               	bcs ns_sn
   786  193e 297f00             	and #$007f
   787  1941 0a                 	asl
   788  1942 aa                 	tax
   789  1943 fcb619             	jsr (stmttab,x)
   790                          after_stmt:
   791  1946 206f0e             	jsr peek
   792  1949 f00f               	beq @ns
   793  194b a500               	lda d0
   794  194d 29ff00             	and #$00ff
   795  1950 c93a00             	cmp #':'
   796  1953 f005               	beq @ns
   797  1955 c9a200             	cmp #TK_ELSE
   798  1958 d003               	bne ns_sn
   799                          @ns:
   800  195a 4c6818             	jmp newstmt
   801                          ns_sn:
   802  195d a900004ccf1a       	+ERROR E_SN
   803                          ns_let:
   804  1963 a500               	lda d0
   805  1965 c92a00             	cmp #'*'			; *label: nothing to do
   806  1968 d010               	bne @nl
   807                          @lb:
   808  196a 20920f             	jsr tk_peek5
   809  196d 20cf0e             	jsr islabel
   810  1970 b0d4               	bcs after_stmt
   811  1972 e634d002e636       	+INC32 a5
   812  1978 80f0               	bra @lb
   813                          @nl:
   814  197a a534d002c636c634   	+DEC32 a5
   815  1982 209b0e             	jsr isalpha
   816  1985 b0d6               	bcs ns_sn
   817  1987 205f2b             	jsr st_let
   818  198a 80ba               	bra after_stmt
   819                          
   820                          ; the two byte statements: TX_ number, routine
   821                          tk_xst:
   822  198c 0c00ea870d009567...	!word TX_HELP,st_help,TX_PACK,st_pack,TX_UNPACK,st_unpack
   823  1998 0f00204710002647...	!word TX_GRADRECT,st_gradrect,TX_GRADCIRCLE,st_gradcircle,TX_DITHER,st_dither
   824  19a4 12008d6e14006463...	!word TX_DRAWTEXT,st_drawtext,TX_MLIST,st_mlist,TX_INGEST,st_ingest
   825  19b0 0100777f0000       	!word TX_TIMEGET,st_timeget,0
   826                          
   827                          stmttab:
   828  19b6 bb20252865298321...	!word st_end,st_for,st_next,st_data,st_input,st_dim,st_read,st_let
   829  19c6 2723ed226424d82f...	!word st_goto,st_run,st_if,st_restore,st_gosub,st_return,st_rem,st_stop
   830  19d6 d423c8227f2b2321...	!word st_on,st_poke,st_print,st_cont,st_list,st_clear,st_new,st_cls
   831  19e6 fe217022f8257526...	!word st_locate,st_color,st_while,st_wend,st_repeat,st_until,st_switch,st_case
   832  19f6 fd27f7250d25f725...	!word st_case,st_endsw,st_else,st_endif,st_call,st_monitor,st_monitor,st_delete
   833  1a06 b4219b21a8217e2e...	!word st_randomize,st_tron,st_troff,st_line,st_rem,st_lomem,st_himem
   834  1a14 213f3d3fc33f4543...	!word st_gr,st_text,st_grcls,st_plot,st_grcolor,st_rect,st_circle,st_fillrect,st_fillcircle
   835  1a26 5f4c7f53b25c3456...	!word st_def,st_swap,st_renum,st_resume,st_error,st_elseif,st_labels,st_arrays,st_proc
   836                          
   837                          ; the end of a line: go on to the next one
   838                          nextline:
   839  1a38 a02800b7388520c8...	+LDD32 D_CURLIN,a0
   840  1a45 20f415             	jsr tk_lnum
   841  1a48 f01c               	beq @direct
   842  1a4a 200b16             	jsr tk_nxl
   843  1a4d f006               	beq @end
   844  1a4f 20691a             	jsr enterline
   845  1a52 4c6818             	jmp newstmt
   846                          @end:
   847  1a55 a06007b738c8c817...	+TSTD32 D_CALLFR		; the end of the program in an FN/PROC body
   848  1a5e f006               	beq @direct
   849  1a60 a91b004ccf1a       	+ERROR E_DF
   850                          @direct:
   851  1a66 4c0c04             	jmp ready
   852                          
   853                          ; make A0 the current line, A5 its start
   854                          enterline:
   855  1a69 a02800a5209738c8...	+STD32 a0,D_CURLIN
   856  1a76 18                 	clc
   857  1a77 a520               	lda a0
   858  1a79 690600             	adc #LH
   859  1a7c 8534               	sta a5
   860  1a7e a522               	lda a0+2
   861  1a80 690000             	adc #0
   862  1a83 8536               	sta a5+2
   863  1a85 a05800e220a90097...	+CLRDB D_SLIF
   864  1a90 a05900b73829ff00   	+LDDB D_TRACE
   865  1a98 f01f               	beq @r
   866  1a9a a95b00             	lda #'['
   867  1a9d 20d817             	jsr tk_putc
   868  1aa0 20f415             	jsr tk_lnum
   869  1aa3 20ac0d             	jsr pint
   870  1aa6 a95d00             	lda #']'
   871  1aa9 20d817             	jsr tk_putc
   872  1aac a02800b7388520c8...	+LDD32 D_CURLIN,a0
   873                          @r:
   874  1ab9 60                 	rts
   875                          
   876                          ; go to line D0
   877                          goline:
   878  1aba 20ae0a             	jsr findline
   879  1abd a5040506           	+TST32 d1
   880  1ac1 f006               	beq @us
   881  1ac3 20691a             	jsr enterline
   882  1ac6 4c6818             	jmp newstmt
   883                          @us:
   884  1ac9 a902004ccf1a       	+ERROR E_US
   885                          
   886                          ; ---------------------------------------------------------------- errors and break
   887                          
   888                          ; error A (16 bits)
   889                          error:
   890  1acf a2ffdf             	ldx #STACKTOP
   891  1ad2 9a                 	txs
   892  1ad3 48                 	pha				; the error
   893  1ad4 a06007b738c8c817...	+TSTD32 D_CALLFR		; inside an FN/PROC body: not trapped
   894  1add 48                 	pha
   895  1ade 20f804             	jsr toplevel
   896  1ae1 68                 	pla
   897  1ae2 8508               	sta d2
   898  1ae4 68                 	pla
   899  1ae5 8500               	sta d0
   900  1ae7 6402               	stz d0+2
   901  1ae9 c91700             	cmp #E_UP
   902  1aec f013               	beq @num
   903  1aee aa                 	tax
   904  1aef bd741e             	lda gwnum,x
   905  1af2 29ff00             	and #$00ff
   906  1af5 a02407             	ldy #D_ERRNUM
   907  1af8 9738               	sta [a6],y
   908  1afa c8                 	iny
   909  1afb c8                 	iny
   910  1afc a90000             	lda #0
   911  1aff 9738               	sta [a6],y
   912                          @num:
   913  1b01 a500               	lda d0
   914  1b03 a02c079738         	+STD D_ERRCODE
   915  1b08 a02800b7388520c8...	+LDD32 D_CURLIN,a0
   916  1b15 20f415             	jsr tk_lnum
   917  1b18 08                 	php
   918  1b19 a02807a5049738c8...	+STD32 d1,D_ERRLINE
   919  1b26 28                 	plp
   920  1b27 d00e               	bne @p
   921  1b29 a02807a900009738...	+CLRD32 D_ERRLINE
   922  1b35 806f               	bra @show			; direct commands aren't trapped
   923                          @p:
   924  1b37 a508               	lda d2
   925  1b39 d06b               	bne @show
   926  1b3b a02e07b73829ff00   	+LDDB D_ONERRF
   927  1b43 f061               	beq @show
   928  1b45 a02f07b73829ff00   	+LDDB D_INERR
   929  1b4d d057               	bne @show			; an error in the handler stops the program
   930  1b4f a00c07a5209738c8...	+STD32 a0,D_ERRLIN
   931  1b5c a02c00b7388540c8...	+LDD32 D_STMT,t0
   932  1b69 a01007a5409738c8...	+STD32 t0,D_ERRSTMT
   933  1b76 a500               	lda d0
   934  1b78 851c               	sta d7
   935  1b7a a00807b7388500c8...	+LDD32 D_ONERR,d0
   936  1b87 20ae0a             	jsr findline
   937  1b8a a5040506           	+TST32 d1
   938  1b8e f012               	beq @nh
   939  1b90 a9ff00             	lda #$ff
   940  1b93 a02f07e2209738c2...	+STDB D_INERR
   941  1b9c 20691a             	jsr enterline
   942  1b9f 4c6818             	jmp newstmt
   943                          @nh:
   944  1ba2 a51c               	lda d7
   945  1ba4 8500               	sta d0
   946                          @show:
   947  1ba6 a02f07e220a90097...	+CLRDB D_INERR
   948  1bb1 a02c07b738         	+LDD D_ERRCODE			; (d0 was changed by tk_lnum)
   949  1bb6 48                 	pha
   950  1bb7 200b3f             	jsr textback
   951  1bba 20550d             	jsr col0
   952  1bbd a93f00             	lda #'?'
   953  1bc0 20d817             	jsr tk_putc
   954  1bc3 68                 	pla
   955  1bc4 a2441c             	ldx #errmsgs
   956  1bc7 204612             	jsr tk_putn
   957  1bca a02c07b738         	+LDD D_ERRCODE
   958  1bcf c91700             	cmp #E_UP
   959  1bd2 d017               	bne @e
   960  1bd4 64006402           	+CLR32 d0
   961  1bd8 a02407b7388504c8...	+LDD32 D_ERRNUM,d1
   962  1be5 20470d             	jsr space
   963  1be8 20ac0d             	jsr pint
   964                          @e:
   965  1beb 205f0d             	jsr pstr
   966  1bee 206572726f7200     	!tx " error",0
   967                          ; " in <line>", a new line, no CONT, the control stack empty, and back to Ready
   968                          tk_stop:
   969  1bf5 20261c             	jsr inline
   970  1bf8 20420d             	jsr crlf
   971  1bfb a04000a900009738...	+CLRD32 D_CONTPTR
   972  1c07 18a5386900288540...	+LEAD D_CSTTOP,t0
   973  1c16 a03000a5409738c8...	+STD32 t0,D_CSP
   974  1c23 4c0c04             	jmp ready
   975                          
   976                          ; print " in <line>" unless it was a direct command
   977                          inline:
   978  1c26 a02800b7388520c8...	+LDD32 D_CURLIN,a0
   979  1c33 20f415             	jsr tk_lnum
   980  1c36 f00b               	beq @r
   981  1c38 205f0d             	jsr pstr
   982  1c3b 20696e2000         	!tx " in ",0
   983  1c40 4cac0d             	jmp pint
   984                          @r:
   985  1c43 60                 	rts
   986                          
   987                          errmsgs:
   988  1c44 53796e746178004f...	!tx "Syntax",0,"Out of memory",0,"Undefined line",0,"Type mismatch",0
   989  1c76 4f766572666c6f77...	!tx "Overflow",0,"Division by zero",0,"Illegal function call",0
   990  1ca6 4e45585420776974...	!tx "NEXT without FOR",0,"RETURN without GOSUB",0,"Out of DATA",0
   991  1cd8 4261642073756273...	!tx "Bad subscript",0,"Redimensioned array",0,"String too long",0
   992  1d0a 43616e277420636f...	!tx "Can't continue",0,"Formula too complex",0,"WEND without WHILE",0
   993  1d40 554e54494c207769...	!tx "UNTIL without REPEAT",0,"WHILE without WEND",0,"IF without ENDIF",0
   994  1d79 5357495443482077...	!tx "SWITCH without ENDSWITCH",0,"Line too long",0,"Undefined function",0
   995  1db3 524553554d452077...	!tx "RESUME without",0,"Unprintable",0,"Illegal direct",0,"Undefined label",0,"Array not dimensioned",0
   996  1e03 4445462077697468...	!tx "DEF without END",0,"END FN without RETURN",0,"END PROC without PROC",0
   997  1e3f 4e6f742061207061...	!tx "Not a packed program",0,"Packed by another BASIC version",0
   998                          
   999                          ; the error numbers ERR gives (the GW-BASIC numbers where there is one), by error
  1000                          gwnum:
  1001  1e74 0207080d060b0501...	!byte 2,7,8,13,6,11,5,1,3,4,9,10,15,17,16,30,31,29,32,33,23,18,20,0,12,8,35,36,37,38
  1002  1e92 2728               	!byte 39,40
  1003                          
  1004                          ; Ctrl-Z: stop, remembering where for CONT
  1005                          do_break:
  1006  1e94 200b3f             	jsr textback
  1007  1e97 20550d             	jsr col0
  1008  1e9a a06007b738c8c817...	+TSTD32 D_CALLFR
  1009  1ea3 f009               	beq @top
  1010  1ea5 20f804             	jsr toplevel			; stopped inside an FN/PROC: no CONT
  1011  1ea8 20f21e             	jsr tk_break
  1012  1eab 4cf51b             	jmp tk_stop
  1013                          @top:
  1014  1eae a04000a5349738c8...	+STD32 a5,D_CONTPTR
  1015  1ebb a02800b7388520c8...	+LDD32 D_CURLIN,a0
  1016  1ec8 a03c00a5209738c8...	+STD32 a0,D_CONTLIN
  1017  1ed5 20f415             	jsr tk_lnum
  1018  1ed8 d00c               	bne @p
  1019  1eda a04000a900009738...	+CLRD32 D_CONTPTR		; can't continue a direct command
  1020                          @p:
  1021  1ee6 20f21e             	jsr tk_break
  1022  1ee9 20261c             	jsr inline
  1023  1eec 20420d             	jsr crlf
  1024  1eef 4c0c04             	jmp ready
  1025                          
  1026                          tk_break:
  1027  1ef2 205f0d             	jsr pstr
  1028  1ef5 427265616b00       	!tx "Break",0
  1029  1efb 60                 	rts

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
    12  1efc 206f0e             	jsr peek
    13  1eff a500               	lda d0
    14  1f01 29ff00             	and #$00ff
    15  1f04 60                 	rts
    16                          
    17                          ; A = the byte at A0, A0 + 1, Z set if it's 0
    18                          fl_getb:
    19  1f05 a720               	lda [a0]
    20  1f07 e620d002e622       	+INC32 a0
    21  1f0d 29ff00             	and #$00ff
    22  1f10 60                 	rts
    23                          
    24                          ; A0 to the next token outside strings: A = it, carry clear. carry set at the end of the
    25                          ; line, or at REM or '
    26                          fl_tok:
    27  1f11 20051f             	jsr fl_getb
    28  1f14 f01d               	beq @no
    29  1f16 c92200             	cmp #34
    30  1f19 d00c               	bne @t
    31                          @q:
    32  1f1b 20051f             	jsr fl_getb
    33  1f1e f013               	beq @no
    34  1f20 c92200             	cmp #34
    35  1f23 d0f6               	bne @q
    36  1f25 80ea               	bra fl_tok
    37                          @t:
    38  1f27 c98e00             	cmp #TK_REM
    39  1f2a f007               	beq @no
    40  1f2c c9ac00             	cmp #TK_APOS
    41  1f2f f002               	beq @no
    42  1f31 18                 	clc
    43  1f32 60                 	rts
    44                          @no:
    45  1f33 38                 	sec
    46  1f34 60                 	rts
    47                          
    48                          ; t0 = the long at [A0],Y
    49                          fl_ld0:
    50  1f35 b720               	lda [a0],y
    51  1f37 8540               	sta t0
    52  1f39 c8                 	iny
    53  1f3a c8                 	iny
    54  1f3b b720               	lda [a0],y
    55  1f3d 8542               	sta t0+2
    56  1f3f 60                 	rts
    57                          
    58                          ; the long at [A0],Y = t0
    59                          fl_st0:
    60  1f40 a540               	lda t0
    61  1f42 9720               	sta [a0],y
    62  1f44 c8                 	iny
    63  1f45 c8                 	iny
    64  1f46 a542               	lda t0+2
    65  1f48 9720               	sta [a0],y
    66  1f4a 60                 	rts
    67                          
    68                          ; the long at [A2],Y to the pseudo register at X (a direct page address). Y + 4
    69                          fl_ldl:
    70  1f4b b728               	lda [a2],y
    71  1f4d 9500               	sta 0,x
    72  1f4f c8                 	iny
    73  1f50 c8                 	iny
    74  1f51 b728               	lda [a2],y
    75  1f53 9502               	sta 2,x
    76  1f55 c8                 	iny
    77  1f56 c8                 	iny
    78  1f57 60                 	rts
    79                          
    80                          ; copy 16 bytes (fl_cpv) or A words (fl_cpn) in the block: from D_x (X) to D_y (Y)
    81                          fl_cpv:
    82  1f58 a90800             	lda #8
    83                          fl_cpn:
    84  1f5b 8540               	sta t0
    85                          @l:
    86  1f5d 5a                 	phy
    87  1f5e 9b                 	txy
    88  1f5f b738               	lda [a6],y
    89  1f61 7a                 	ply
    90  1f62 9738               	sta [a6],y
    91  1f64 e8                 	inx
    92  1f65 e8                 	inx
    93  1f66 c8                 	iny
    94  1f67 c8                 	iny
    95  1f68 c640               	dec t0
    96  1f6a d0f1               	bne @l
    97  1f6c 60                 	rts
    98                          
    99                          ; A = the type of the innermost multi-line FN/PROC call (FN_TYPE), 0 if none. -> A0 frame
   100                          fl_calltype:
   101  1f6d a06007b7388520c8...	+LDD32 D_CALLFR, a0
   102  1f7a 0520               	ora a0
   103  1f7c f005               	beq @r
   104  1f7e a0d001             	ldy #FN_TYPE
   105  1f81 b720               	lda [a0],y
   106                          @r:
   107  1f83 60                 	rts
   108                          
   109                          ; A0 = D_CSP, A1 = the top of the control stack
   110                          fl_csp:
   111  1f84 a03000b7388520c8...	+LDD32 D_CSP, a0
   112  1f91 18a5386900288524...	+LEAD D_CSTTOP, a1
   113  1fa0 60                 	rts
   114                          
   115                          ; A = the type of the frame on top of the control stack (A0), 0 (Z set) if it's empty
   116                          fl_toptype:
   117  1fa1 20841f             	jsr fl_csp
   118                          ; A = the type of the frame at A0, 0 (Z set) if A0 is at the top (A1)
   119                          fl_type:
   120  1fa4 a522c526d004a520...	+CMP32 a1, a0
   121  1fae b003               	bcs @e
   122  1fb0 a720               	lda [a0]			; FR_TYPE
   123  1fb2 60                 	rts
   124                          @e:
   125  1fb3 a90000             	lda #0
   126  1fb6 60                 	rts
   127                          
   128                          ; A0 to the next frame
   129                          fl_skip:
   130  1fb7 18a5206934008520...	+ADDI32 FRAME, a0
   131  1fc6 60                 	rts
   132                          
   133                          ; drop the frame at A0 and everything above it: D_CSP = A0 + FRAME
   134                          fl_pop:
   135  1fc7 20b71f             	jsr fl_skip
   136  1fca a03000a5209738c8...	+STD32 a0, D_CSP
   137  1fd7 60                 	rts
   138                          
   139                          ; the frame at A0 -> D_CURLIN, A5, D_SLIF
   140                          fl_resume:
   141  1fd8 a00800             	ldy #FR_LINE
   142  1fdb 20351f             	jsr fl_ld0
   143  1fde a02800a5409738c8...	+STD32 t0, D_CURLIN
   144  1feb a00c00             	ldy #FR_TEXT
   145  1fee b720               	lda [a0],y
   146  1ff0 8534               	sta a5
   147  1ff2 c8                 	iny
   148  1ff3 c8                 	iny
   149  1ff4 b720               	lda [a0],y
   150  1ff6 8536               	sta a5+2
   151  1ff8 a03000             	ldy #FR_SLIF
   152  1ffb b720               	lda [a0],y
   153  1ffd a05800e2209738c2...	+STDB D_SLIF
   154  2006 60                 	rts
   155                          
   156                          ; push a frame of type A that comes back to A5 in this line -> A0
   157                          fl_pushf:
   158  2007 48                 	pha
   159  2008 204623             	jsr pushframe
   160  200b 68                 	pla
   161  200c 8720               	sta [a0]			; FR_TYPE
   162  200e a02800b7388540c8...	+LDD32 D_CURLIN, t0
   163  201b a00800             	ldy #FR_LINE
   164  201e 20401f             	jsr fl_st0
   165  2021 a5348540a5368542   	+MOV32 a5, t0
   166  2029 a00c00             	ldy #FR_TEXT
   167  202c 20401f             	jsr fl_st0
   168  202f a05800b73829ff00   	+LDDB D_SLIF
   169  2037 a03000             	ldy #FR_SLIF
   170  203a e220               	+A8
   171  203c 9720               	sta [a0],y
   172  203e c220               	+A16
   173  2040 60                 	rts
   174                          
   175                          ; Z set if FR_VAR of the frame at A0 is D7
   176                          fl_isvar:
   177  2041 a00400             	ldy #FR_VAR
   178  2044 b720               	lda [a0],y
   179  2046 c51c               	cmp d7
   180  2048 d006               	bne @r
   181  204a c8                 	iny
   182  204b c8                 	iny
   183  204c b720               	lda [a0],y
   184  204e c51e               	cmp d7+2
   185                          @r:
   186  2050 60                 	rts
   187                          
   188                          ; start scanning statements: A0 = A5, A1 = D_CURLIN, D5 = 0 (nesting), past this statement
   189                          fl_scan0:
   190  2051 a5348520a5368522   	+MOV32 a5, a0
   191  2059 a02800b7388524c8...	+LDD32 D_CURLIN, a1
   192  2066 6414               	stz d5
   193  2068 6416               	stz d5+2
   194  206a 4ce00e             	jmp skipstmt
   195                          
   196                          ; the next statement (nextstmt), then its first byte (peeka0): A = it, carry clear.
   197                          ; carry set at the end of the program
   198                          fl_nextpk:
   199  206d 20320f             	jsr nextstmt
   200  2070 300a               	bmi @e
   201  2072 206f0f             	jsr peeka0
   202  2075 a500               	lda d0
   203  2077 29ff00             	and #$00ff
   204  207a 18                 	clc
   205  207b 60                 	rts
   206                          @e:
   207  207c 38                 	sec
   208  207d 60                 	rts
   209                          
   210                          ; carry on at A0 + 1 in line A1 (past the keyword found): after_stmt
   211                          fl_past:
   212  207e e620d002e622       	+INC32 a0
   213  2084 208a20             	jsr fl_go
   214  2087 4c4619             	jmp after_stmt
   215                          
   216                          ; A5 = A0, D_CURLIN = A1, not in a one line IF
   217                          fl_go:
   218  208a a5208534a5228536   	+MOV32 a0, a5
   219  2092 a02800a5249738c8...	+STD32 a1, D_CURLIN
   220  209f a05800e220a90097...	+CLRDB D_SLIF
   221  20aa 60                 	rts
   222                          
   223                          ; RUN: clear everything, no CONT
   224                          fl_clr:
   225  20ab 207c0c             	jsr clear_all
   226  20ae a04000a900009738...	+CLRD32 D_CONTPTR
   227  20ba 60                 	rts
   228                          
   229                          ; ---------------------------------------------------------------- simple statements
   230                          
   231                          st_end:
   232  20bb 20fc1e             	jsr fl_peek
   233  20be c9c000             	cmp #TK_PROC
   234  20c1 f014               	beq @proc
   235  20c3 c9cc00             	cmp #TK_FN
   236  20c6 f023               	beq @fn
   237  20c8 a04000a900009738...	+CLRD32 D_CONTPTR
   238  20d4 4c0c04             	jmp ready
   239                          @proc:
   240  20d7 e634d002e636       	+INC32 a5
   241  20dd 206d1f             	jsr fl_calltype
   242  20e0 c90200             	cmp #2
   243  20e3 f00c               	beq endcall
   244  20e5 a91d004ccf1a       	+ERROR E_EP
   245                          @fn:
   246  20eb a91c004ccf1a       	+ERROR E_EF			; an FN has to end with RETURN value
   247                          
   248                          ; the end of a multi-line FN/PROC: drop its control stack, back to ucall
   249                          endcall:
   250  20f1 20841f             	jsr fl_csp
   251                          @l:
   252  20f4 20a41f             	jsr fl_type
   253  20f7 f017               	beq @r
   254  20f9 c90500             	cmp #F_CALL
   255  20fc 08                 	php
   256  20fd 20b71f             	jsr fl_skip
   257  2100 28                 	plp
   258  2101 d0f1               	bne @l
   259  2103 a03000a5209738c8...	+STD32 a0, D_CSP
   260                          @r:
   261  2110 a05407             	ldy #D_STMTSP
   262  2113 b738               	lda [a6],y
   263  2115 1b                 	tcs
   264  2116 60                 	rts
   265                          
   266                          st_stop:
   267  2117 4c941e             	jmp do_break
   268                          
   269                          st_new:
   270  211a 205c0c             	jsr do_new
   271  211d 4c0c04             	jmp ready
   272                          
   273                          st_clear:
   274  2120 4c7c0c             	jmp clear_all
   275                          
   276                          st_cont:
   277  2123 a04000b7388540c8...	+LDD32 D_CONTPTR, t0
   278  2130 0540               	ora t0
   279  2132 f03c               	beq @cn
   280  2134 a5408534a5428536   	+MOV32 t0, a5
   281  213c a04000a900009738...	+CLRD32 D_CONTPTR
   282  2148 a03c00b7388540c8...	+LDD32 D_CONTLIN, t0
   283  2155 a02800a5409738c8...	+STD32 t0, D_CURLIN
   284  2162 a05800e220a90097...	+CLRDB D_SLIF
   285  216d 4c6818             	jmp newstmt
   286                          @cn:
   287  2170 a90d004ccf1a       	+ERROR E_CN
   288                          
   289                          st_rem:
   290  2176 a5348520a5368522   	+MOV32 a5, a0
   291  217e 20220f             	jsr skipeol
   292  2181 800b               	bra fl_seta5
   293                          
   294                          st_data:
   295  2183 a5348520a5368522   	+MOV32 a5, a0
   296  218b 20e00e             	jsr skipstmt
   297                          fl_seta5:
   298  218e a5208534a5228536   	+MOV32 a0, a5
   299  2196 60                 	rts
   300                          
   301                          st_monitor:
   302  2197 5c03001c           	jml $1c0003
   303                          
   304                          st_tron:
   305  219b a9ff00             	lda #$ff
   306  219e a05900e2209738c2...	+STDB D_TRACE
   307  21a7 60                 	rts
   308                          st_troff:
   309  21a8 a05900e220a90097...	+CLRDB D_TRACE
   310  21b3 60                 	rts
   311                          
   312                          st_randomize:
   313  21b4 20fc1e             	jsr fl_peek			; the random numbers come from the machine: nothing to seed
   314  21b7 f008               	beq @r
   315  21b9 c93a00             	cmp #':'
   316  21bc f003               	beq @r
   317  21be 4c5038             	jmp eval
   318                          @r:
   319  21c1 60                 	rts
   320                          
   321                          st_cls:
   322  21c2 e220               	+A8
   323  21c4 a920               	lda #' '
   324  21c6 8f12fc1b           	sta IO_CON_CHAROUT
   325  21ca a500               	lda d0
   326  21cc 8f10fc1b           	sta IO_CON_CLS
   327  21d0 a900               	lda #0
   328  21d2 8f14fc1b           	sta IO_CON_CURSORH
   329  21d6 8f15fc1b           	sta IO_CON_CURSORV
   330  21da c220               	+A16
   331  21dc 60                 	rts
   332                          
   333                          ; D0 = 1, D1 = 2: gargs
   334                          fl_g12:
   335  21dd a90100             	lda #1
   336  21e0 8500               	sta d0
   337  21e2 6402               	stz d0+2
   338  21e4 1a                 	inc
   339  21e5 8504               	sta d1
   340  21e7 6406               	stz d1+2
   341  21e9 4c563e             	jmp gargs
   342                          
   343                          ; D1 must be below 16
   344                          fl_lt16:
   345  21ec a506               	lda d1+2
   346  21ee d008               	bne fl_fc
   347  21f0 a504               	lda d1
   348  21f2 c91000             	cmp #16
   349  21f5 b001               	bcs fl_fc
   350  21f7 60                 	rts
   351                          
   352                          fl_fc:
   353  21f8 a906004ccf1a       	+ERROR E_FC
   354                          
   355                          ; LOCATE(column, row) or LOCATE(row): move the text cursor (0 based)
   356                          st_locate:
   357  21fe 20dd21             	jsr fl_g12
   358  2201 a0c001b738850cc8...	+LDD32 D_GARG, d3		; column
   359  220e a0c401b7388508c8...	+LDD32 D_GARG+4, d2		; row
   360  221b a0e001b738         	+LDD D_GCNT
   361  2220 c90100             	cmp #1
   362  2223 d00c               	bne @chk
   363  2225 a50c8508a50e850a   	+MOV32 d3, d2			; just a row: column 0
   364  222d 640c640e           	+CLR32 d3
   365                          @chk:
   366  2231 a25000             	ldx #80
   367  2234 a02200             	ldy #34
   368  2237 e220               	+A8
   369  2239 af20fc1b           	lda IO_VIDMODE
   370  223d c909               	cmp #9
   371  223f c220               	+A16
   372  2241 f006               	beq @s
   373  2243 a22800             	ldx #40
   374  2246 a01100             	ldy #17
   375                          @s:
   376  2249 8640               	stx t0
   377  224b 8444               	sty t1
   378  224d a50e               	lda d3+2
   379  224f 050a               	ora d2+2
   380  2251 d0a5               	bne fl_fc
   381  2253 a50c               	lda d3
   382  2255 c540               	cmp t0
   383  2257 b09f               	bcs fl_fc
   384  2259 a508               	lda d2
   385  225b c544               	cmp t1
   386  225d b099               	bcs fl_fc
   387  225f e220               	+A8
   388  2261 a50c               	lda d3
   389  2263 8f14fc1b           	sta IO_CON_CURSORH
   390  2267 a508               	lda d2
   391  2269 8f15fc1b           	sta IO_CON_CURSORV
   392  226d c220               	+A16
   393  226f 60                 	rts
   394                          
   395                          ; COLOR(foreground [, background]): text colors, 0-15
   396                          st_color:
   397  2270 20dd21             	jsr fl_g12
   398  2273 a0c001b7388504c8...	+LDD32 D_GARG, d1
   399  2280 20ec21             	jsr fl_lt16
   400  2283 e220               	+A8
   401  2285 af11fc1b           	lda IO_CON_COLOR
   402  2289 c220               	+A16
   403  228b 29f000             	and #$f0
   404  228e 0504               	ora d1
   405  2290 8508               	sta d2
   406  2292 a0e001b738         	+LDD D_GCNT
   407  2297 c90200             	cmp #2
   408  229a d021               	bne @set
   409  229c a0c401b7388504c8...	+LDD32 D_GARG+4, d1
   410  22a9 20ec21             	jsr fl_lt16
   411  22ac a504               	lda d1
   412  22ae 0a                 	asl
   413  22af 0a                 	asl
   414  22b0 0a                 	asl
   415  22b1 0a                 	asl
   416  22b2 8540               	sta t0
   417  22b4 a508               	lda d2
   418  22b6 290f00             	and #$0f
   419  22b9 0540               	ora t0
   420  22bb 8508               	sta d2
   421                          @set:
   422  22bd e220               	+A8
   423  22bf a508               	lda d2
   424  22c1 8f11fc1b           	sta IO_CON_COLOR
   425  22c5 c220               	+A16
   426  22c7 60                 	rts
   427                          
   428                          ; POKE address, byte
   429                          st_poke:
   430  22c8 203f7c             	jsr evaladdr
   431  22cb d406d404           	+PUSH32 d1
   432  22cf a92c00850020800e   	+EXPECT ','
   433  22d7 20497c             	jsr evalbyte
   434  22da 688520688522       	+POP32 a0
   435  22e0 e220               	+A8
   436  22e2 a504               	lda d1
   437  22e4 8720               	sta [a0]
   438  22e6 c220               	+A16
   439  22e8 60                 	rts
   440                          
   441                          ; CALL address [, D0 [, D1 ...]]
   442                          st_call:
   443  22e9 204482             	jsr docall
   444  22ec 60                 	rts
   445                          
   446                          ; ---------------------------------------------------------------- RUN, GOTO, GOSUB, ON
   447                          
   448                          st_run:
   449  22ed 20fc1e             	jsr fl_peek
   450  22f0 20c30e             	jsr isjump
   451  22f3 b013               	bcs @top
   452  22f5 209e05             	jsr jumpline
   453  22f8 d402d400           	+PUSH32 d0
   454  22fc 20ab20             	jsr fl_clr
   455  22ff 688500688502       	+POP32 d0
   456  2305 4cba1a             	jmp goline
   457                          @top:
   458  2308 20ab20             	jsr fl_clr
   459  230b 18a5386900408520...	+LEAD D_SIZE, a0
   460  231a a720               	lda [a0]
   461  231c f006               	beq @r
   462  231e 20691a             	jsr enterline
   463  2321 4c6818             	jmp newstmt
   464                          @r:
   465  2324 4c0c04             	jmp ready
   466                          
   467                          st_goto:
   468  2327 209e05             	jsr jumpline
   469  232a 4cba1a             	jmp goline
   470                          
   471                          st_gosub:
   472  232d 209e05             	jsr jumpline
   473  2330 d402d400           	+PUSH32 d0
   474  2334 204023             	jsr gosubframe
   475  2337 688500688502       	+POP32 d0
   476  233d 4cba1a             	jmp goline
   477                          
   478                          ; push a GOSUB frame returning to A5
   479                          gosubframe:
   480  2340 a90200             	lda #F_GOSUB
   481  2343 4c0720             	jmp fl_pushf
   482                          
   483                          ; make room for a frame on the control stack -> A0
   484                          pushframe:
   485  2346 a03000b7388520c8...	+LDD32 D_CSP, a0
   486  2353 38a520e934008520...	+SUBI32 FRAME, a0
   487  2362 18a5386900088524...	+LEAD D_CSTBOT, a1
   488  2371 a522c526d004a520...	+CMP32 a1, a0
   489  237b 900e               	bcc @om
   490  237d a03000a5209738c8...	+STD32 a0, D_CSP
   491  238a 60                 	rts
   492                          @om:
   493  238b a901004ccf1a       	+ERROR E_OM
   494                          
   495                          st_return:
   496  2391 20fc1e             	jsr fl_peek			; RETURN value: the end of an FN
   497  2394 f018               	beq @g
   498  2396 c93a00             	cmp #':'
   499  2399 f013               	beq @g
   500  239b c9a200             	cmp #TK_ELSE
   501  239e f00e               	beq @g
   502  23a0 206d1f             	jsr fl_calltype
   503  23a3 c90100             	cmp #1
   504  23a6 d026               	bne @rg
   505  23a8 205038             	jsr eval
   506  23ab 4cf120             	jmp endcall
   507                          @g:
   508  23ae 20841f             	jsr fl_csp
   509                          @l:
   510  23b1 20a41f             	jsr fl_type
   511  23b4 f018               	beq @rg
   512  23b6 c90200             	cmp #F_GOSUB
   513  23b9 f00a               	beq @f
   514  23bb c90500             	cmp #F_CALL
   515  23be f00e               	beq @rg
   516  23c0 20b71f             	jsr fl_skip
   517  23c3 80ec               	bra @l
   518                          @f:
   519  23c5 20d81f             	jsr fl_resume
   520  23c8 20c71f             	jsr fl_pop
   521  23cb 4c4619             	jmp after_stmt
   522                          @rg:
   523  23ce a908004ccf1a       	+ERROR E_RG
   524                          
   525                          ; ON expr GOTO/GOSUB line, line, ...
   526                          st_on:
   527  23d4 20fc1e             	jsr fl_peek
   528  23d7 c9bc00             	cmp #TK_ERROR
   529  23da d003               	bne @ne
   530  23dc 4cb455             	jmp st_onerror
   531                          @ne:
   532  23df 202a7c             	jsr evalint
   533  23e2 a504851ca506851e   	+MOV32 d1, d7			; the choice (only the low long matters if the high is 0)
   534  23ea a5000502           	+TST32 d0
   535  23ee f004               	beq @k
   536  23f0 641c641e           	+CLR32 d7			; way out of range: nothing chosen
   537                          @k:
   538  23f4 20fc1e             	jsr fl_peek
   539  23f7 8518               	sta d6
   540  23f9 c98800             	cmp #TK_GOTO
   541  23fc f00b               	beq @ok
   542  23fe c98c00             	cmp #TK_GOSUB
   543  2401 f006               	beq @ok
   544  2403 a900004ccf1a       	+ERROR E_SN
   545                          @ok:
   546  2409 e634d002e636       	+INC32 a5
   547  240f 64146416           	+CLR32 d5			; the line chosen, if any
   548  2413 6410               	stz d4				; found one
   549                          @l:
   550  2415 209e05             	jsr jumpline
   551  2418 a51cd002c61ec61c   	+DEC32 d7
   552  2420 a51c051e           	+TST32 d7
   553  2424 d00a               	bne @n
   554  2426 a5008514a5028516   	+MOV32 d0, d5
   555  242e e610               	inc d4
   556                          @n:
   557  2430 20fc1e             	jsr fl_peek
   558  2433 c92c00             	cmp #','
   559  2436 d008               	bne @e
   560  2438 e634d002e636       	+INC32 a5
   561  243e 80d5               	bra @l
   562                          @e:
   563  2440 a510               	lda d4
   564  2442 f01f               	beq @r
   565  2444 a518               	lda d6
   566  2446 c98c00             	cmp #TK_GOSUB
   567  2449 d00d               	bne @g
   568  244b d416d414           	+PUSH32 d5
   569  244f 204023             	jsr gosubframe
   570  2452 688514688516       	+POP32 d5
   571                          @g:
   572  2458 a5148500a5168502   	+MOV32 d5, d0
   573  2460 4cba1a             	jmp goline
   574                          @r:
   575  2463 60                 	rts
   576                          
   577                          ; ---------------------------------------------------------------- IF, ELSE, ENDIF
   578                          
   579                          ; IF cond THEN stmts [ELSE stmts]      on one line
   580                          ; IF cond THEN line [ELSE line]
   581                          ; IF cond GOTO line [ELSE ...]
   582                          ; IF cond THEN                         with nothing after THEN: a block, up to ENDIF,
   583                          ;   ... [ELSE ...] ENDIF               with an optional ELSE on a line of its own
   584                          st_if:
   585  2464 20617c             	jsr evaltruth
   586  2467 a500               	lda d0
   587  2469 0502               	ora d0+2
   588  246b 851c               	sta d7				; not 0 if true
   589  246d 20fc1e             	jsr fl_peek
   590  2470 c98800             	cmp #TK_GOTO
   591  2473 f038               	beq @goto
   592  2475 c9c100             	cmp #TK_THEN
   593  2478 f006               	beq @then
   594  247a a900004ccf1a       	+ERROR E_SN
   595                          @then:
   596  2480 e634d002e636       	+INC32 a5
   597  2486 20fc1e             	jsr fl_peek
   598  2489 f032               	beq @block
   599  248b c98e00             	cmp #TK_REM
   600  248e f02d               	beq @block
   601  2490 c9ac00             	cmp #TK_APOS
   602  2493 f028               	beq @block
   603  2495 a51c               	lda d7
   604  2497 f03d               	beq @false
   605  2499 20c30e             	jsr isjump
   606  249c 9019               	bcc @jl
   607  249e a9ff00             	lda #$ff			; THEN statements
   608  24a1 a05800e2209738c2...	+STDB D_SLIF
   609  24aa 4c6818             	jmp newstmt
   610                          @goto:
   611  24ad e634d002e636       	+INC32 a5
   612  24b3 a51c               	lda d7
   613  24b5 f01f               	beq @false
   614                          @jl:
   615  24b7 209e05             	jsr jumpline
   616  24ba 4cba1a             	jmp goline
   617                          @block:
   618  24bd a51c               	lda d7
   619  24bf f00e               	beq @bfalse
   620  24c1 a5348520a5368522   	+MOV32 a5, a0			; true: on to the next line
   621  24c9 20220f             	jsr skipeol
   622  24cc 4c8e21             	jmp fl_seta5
   623                          @bfalse:
   624  24cf 6418               	stz d6				; find ELSE or ENDIF
   625  24d1 641a               	stz d6+2
   626  24d3 4c2c25             	jmp skipblock
   627                          @false:
   628                          	; find this IF's ELSE on the same line (IFs nested on the line have their own ELSEs)
   629  24d6 a5348520a5368522   	+MOV32 a5, a0
   630  24de 6404               	stz d1
   631                          @fl:
   632  24e0 20111f             	jsr fl_tok
   633  24e3 b025               	bcs @none
   634  24e5 c98a00             	cmp #TK_IF
   635  24e8 d004               	bne @fe
   636  24ea e604               	inc d1
   637  24ec 80f2               	bra @fl
   638                          @fe:
   639  24ee c9a200             	cmp #TK_ELSE
   640  24f1 d0ed               	bne @fl
   641  24f3 c604               	dec d1
   642  24f5 10e9               	bpl @fl
   643  24f7 a5208534a5228536   	+MOV32 a0, a5			; after the ELSE
   644  24ff 20fc1e             	jsr fl_peek
   645  2502 20c30e             	jsr isjump
   646  2505 90b0               	bcc @jl
   647  2507 4c6818             	jmp newstmt
   648                          @none:
   649  250a 4c381a             	jmp nextline
   650                          
   651                          ; ELSE reached by running: the end of a THEN part
   652                          st_else:
   653  250d a05800b73829ff00   	+LDDB D_SLIF
   654  2515 f00e               	beq @block
   655  2517 a05800e220a90097...	+CLRDB D_SLIF
   656  2522 4c381a             	jmp nextline
   657                          @block:
   658  2525 a90100             	lda #1				; find ENDIF
   659  2528 8518               	sta d6
   660  252a 641a               	stz d6+2
   661                          	; fall into skipblock
   662                          
   663                          ; skip the rest of an IF block from A5: D6 = 0 to stop after ELSE or ENDIF, 1 for ENDIF only
   664                          skipblock:
   665  252c 205120             	jsr fl_scan0
   666                          @l:
   667  252f 206d20             	jsr fl_nextpk
   668  2532 b078               	bcs @if
   669  2534 c98a00             	cmp #TK_IF
   670  2537 f04d               	beq @nif
   671  2539 c9a300             	cmp #TK_ENDIF
   672  253c f054               	beq @end
   673  253e c9a200             	cmp #TK_ELSE
   674  2541 f05d               	beq @else
   675  2543 c9bd00             	cmp #TK_ELSEIF
   676  2546 f005               	beq @elseif
   677                          @sk:
   678  2548 20e00e             	jsr skipstmt
   679  254b 80e2               	bra @l
   680                          @elseif:
   681  254d a514               	lda d5
   682  254f 0518               	ora d6
   683  2551 d045               	bne @sk1
   684                          	; test it: true runs this part, false keeps looking
   685  2553 20b225             	jsr fl_past1
   686  2556 20617c             	jsr evaltruth
   687  2559 a500               	lda d0
   688  255b 0502               	ora d0+2
   689  255d 851c               	sta d7
   690  255f 20fc1e             	jsr fl_peek
   691  2562 c9c100             	cmp #TK_THEN
   692  2565 d006               	bne @et
   693  2567 e634d002e636       	+INC32 a5
   694                          @et:
   695  256d a05800e220a90097...	+CLRDB D_SLIF
   696  2578 a51c               	lda d7
   697  257a f003               	beq @ef
   698  257c 4c6818             	jmp newstmt
   699                          @ef:
   700  257f 6418               	stz d6
   701  2581 205120             	jsr fl_scan0			; (A0 = A5, A1 = the line, D5 = 0, skipstmt)
   702  2584 80a9               	bra @l
   703                          @nif:
   704  2586 20bb25             	jsr isblockif
   705  2589 d002               	bne @nb
   706  258b e614               	inc d5
   707                          @nb:
   708  258d 20220f             	jsr skipeol
   709  2590 809d               	bra @l
   710                          @end:
   711  2592 c614               	dec d5
   712  2594 1002               	bpl @sk1
   713  2596 800e               	bra @fd				; found: carry on after ENDIF
   714                          @sk1:
   715  2598 e620d002e622       	+INC32 a0
   716  259e 80a8               	bra @sk
   717                          @else:
   718  25a0 a514               	lda d5
   719  25a2 0518               	ora d6
   720  25a4 d0f2               	bne @sk1
   721                          @fd:
   722  25a6 20b225             	jsr fl_past1
   723  25a9 4c6818             	jmp newstmt
   724                          @if:
   725  25ac a912004ccf1a       	+ERROR E_IF
   726                          
   727                          ; A5 = A0 + 1, D_CURLIN = A1, not in a one line IF
   728                          fl_past1:
   729  25b2 e620d002e622       	+INC32 a0
   730  25b8 4c8a20             	jmp fl_go
   731                          
   732                          ; is the IF at A0 the start of a block (nothing after its THEN)? Z set if so. keeps A0
   733                          isblockif:
   734  25bb a5208528a522852a   	+MOV32 a0, a2
   735                          @l:
   736  25c3 20111f             	jsr fl_tok
   737  25c6 b019               	bcs @no
   738  25c8 c9c100             	cmp #TK_THEN
   739  25cb d0f6               	bne @l
   740                          @s:
   741  25cd 20051f             	jsr fl_getb
   742  25d0 f014               	beq @yes
   743  25d2 c92000             	cmp #' '
   744  25d5 f0f6               	beq @s
   745  25d7 c98e00             	cmp #TK_REM
   746  25da f00a               	beq @yes
   747  25dc c9ac00             	cmp #TK_APOS
   748  25df f005               	beq @yes
   749                          @no:
   750  25e1 a20100             	ldx #1
   751  25e4 8003               	bra @r
   752                          @yes:
   753  25e6 a20000             	ldx #0
   754                          @r:
   755  25e9 a5288520a52a8522   	+MOV32 a2, a0
   756  25f1 6402               	stz d0+2
   757  25f3 8600               	stx d0
   758  25f5 8a                 	txa
   759  25f6 60                 	rts
   760                          
   761                          st_endif:
   762                          st_endsw:
   763  25f7 60                 	rts
   764                          
   765                          ; ---------------------------------------------------------------- WHILE, REPEAT
   766                          
   767                          st_while:
   768  25f8 20617c             	jsr evaltruth
   769  25fb a500               	lda d0
   770  25fd 0502               	ora d0+2
   771  25ff f01f               	beq @skip
   772                          	; true: push a frame that comes back to this WHILE, unless it's already there
   773  2601 205026             	jsr fl_topwh
   774  2604 f019               	beq @r
   775  2606 a90300             	lda #F_WHILE
   776  2609 200720             	jsr fl_pushf
   777  260c a02c00b7388540c8...	+LDD32 D_STMT, t0
   778  2619 a00c00             	ldy #FR_TEXT
   779  261c 4c401f             	jmp fl_st0
   780                          @r:
   781  261f 60                 	rts
   782                          @skip:
   783                          	; false: drop this WHILE's frame if it's on top, then go past the matching WEND
   784  2620 205026             	jsr fl_topwh
   785  2623 d003               	bne @s
   786  2625 20c71f             	jsr fl_pop
   787                          @s:
   788  2628 205120             	jsr fl_scan0
   789                          @l:
   790  262b 206d20             	jsr fl_nextpk
   791  262e b01a               	bcs @wh
   792  2630 c99a00             	cmp #TK_WHILE
   793  2633 d004               	bne @w
   794  2635 e614               	inc d5
   795  2637 800c               	bra @n
   796                          @w:
   797  2639 c99b00             	cmp #TK_WEND
   798  263c d007               	bne @n
   799  263e c614               	dec d5
   800  2640 1003               	bpl @n
   801  2642 4c7e20             	jmp fl_past
   802                          @n:
   803  2645 20e00e             	jsr skipstmt
   804  2648 80e1               	bra @l
   805                          @wh:
   806  264a a911004ccf1a       	+ERROR E_WH
   807                          
   808                          ; Z set if the frame on top of the control stack (A0) is this WHILE's (FR_TEXT = D_STMT)
   809                          fl_topwh:
   810  2650 20a11f             	jsr fl_toptype
   811  2653 c90300             	cmp #F_WHILE
   812  2656 d01c               	bne @r
   813  2658 a02c00b7388540c8...	+LDD32 D_STMT, t0
   814  2665 a00c00             	ldy #FR_TEXT
   815  2668 b720               	lda [a0],y
   816  266a c540               	cmp t0
   817  266c d006               	bne @r
   818  266e c8                 	iny
   819  266f c8                 	iny
   820  2670 b720               	lda [a0],y
   821  2672 c542               	cmp t0+2
   822                          @r:
   823  2674 60                 	rts
   824                          
   825                          ; WEND: back to the WHILE, which tests again
   826                          st_wend:
   827  2675 20a11f             	jsr fl_toptype
   828  2678 c90300             	cmp #F_WHILE
   829  267b d006               	bne @ww
   830  267d 20d81f             	jsr fl_resume
   831  2680 4c6818             	jmp newstmt
   832                          @ww:
   833  2683 a90f004ccf1a       	+ERROR E_WW
   834                          
   835                          st_repeat:
   836  2689 a90400             	lda #F_REPEAT
   837  268c 4c0720             	jmp fl_pushf
   838                          
   839                          st_until:
   840  268f 20a11f             	jsr fl_toptype
   841  2692 c90400             	cmp #F_REPEAT
   842  2695 d01f               	bne @ur
   843  2697 20617c             	jsr evaltruth
   844  269a a03000b7388520c8...	+LDD32 D_CSP, a0
   845  26a7 a500               	lda d0
   846  26a9 0502               	ora d0+2
   847  26ab f003               	beq @again
   848  26ad 4cc71f             	jmp fl_pop
   849                          @again:
   850  26b0 20d81f             	jsr fl_resume
   851  26b3 4c6818             	jmp newstmt
   852                          @ur:
   853  26b6 a910004ccf1a       	+ERROR E_UR
   854                          
   855                          ; ---------------------------------------------------------------- SWITCH
   856                          
   857                          ; SWITCH expr
   858                          ; CASE value [, value ...]     (statements for the case; the next CASE/DEFAULT ends them)
   859                          ; DEFAULT                      (statements when no CASE matches)
   860                          ; ENDSWITCH
   861                          st_switch:
   862  26bc 205038             	jsr eval
   863  26bf a28000             	ldx #D_VA
   864  26c2 a0c000             	ldy #D_SWVAL
   865  26c5 20581f             	jsr fl_cpv
   866  26c8 a05000a900009738...	+CLRD32 D_SWDEFP
   867  26d4 205120             	jsr fl_scan0
   868                          @l:
   869  26d7 206d20             	jsr fl_nextpk
   870  26da 9006               	bcc @c
   871  26dc a913004ccf1a       	+ERROR E_SW
   872                          @c:
   873  26e2 c99e00             	cmp #TK_SWITCH
   874  26e5 f018               	beq @nest
   875  26e7 c9a100             	cmp #TK_ENDSWITCH
   876  26ea f017               	beq @endsw
   877  26ec a614               	ldx d5
   878  26ee d00a               	bne @n
   879  26f0 c9a000             	cmp #TK_DEFAULT
   880  26f3 f04c               	beq @def
   881  26f5 c99f00             	cmp #TK_CASE
   882  26f8 f07c               	beq @case
   883                          @n:
   884  26fa 20e00e             	jsr skipstmt
   885  26fd 80d8               	bra @l
   886                          @nest:
   887  26ff e614               	inc d5
   888  2701 80f7               	bra @n
   889                          @endsw:
   890  2703 c614               	dec d5
   891  2705 1032               	bpl @n1
   892                          	; no CASE matched
   893  2707 a05000b7388540c8...	+LDD32 D_SWDEFP, t0
   894  2714 0540               	ora t0
   895  2716 f01b               	beq @past
   896  2718 a5408520a5428522   	+MOV32 t0, a0
   897  2720 a05400b7388524c8...	+LDD32 D_SWDEFL, a1
   898  272d 208a20             	jsr fl_go
   899  2730 4c6818             	jmp newstmt
   900                          @past:
   901  2733 20b225             	jsr fl_past1
   902  2736 4c6818             	jmp newstmt
   903                          @n1:
   904  2739 e620d002e622       	+INC32 a0
   905  273f 80b9               	bra @n
   906                          @def:
   907  2741 a05000b738c8c817...	+TSTD32 D_SWDEFP
   908  274a d0ed               	bne @n1
   909  274c a5208540a5228542   	+MOV32 a0, t0
   910  2754 e640d002e642       	+INC32 t0
   911  275a a05000a5409738c8...	+STD32 t0, D_SWDEFP
   912  2767 a05400a5249738c8...	+STD32 a1, D_SWDEFL
   913  2774 80c3               	bra @n1
   914                          @case:
   915  2776 a5208534a5228536   	+MOV32 a0, a5
   916  277e e634d002e636       	+INC32 a5
   917  2784 a02800a5249738c8...	+STD32 a1, D_CURLIN		; for errors in the values
   918                          @cl:
   919  2791 205038             	jsr eval
   920  2794 a2c000             	ldx #D_SWVAL
   921  2797 a09000             	ldy #D_VB
   922  279a 20581f             	jsr fl_cpv
   923  279d a91100             	lda #OP_EQ
   924  27a0 8500               	sta d0
   925  27a2 6402               	stz d0+2
   926  27a4 202f3c             	jsr binop
   927  27a7 a08800b738c8c817...	+TSTD32 D_VA+8
   928  27b0 d02a               	bne @match
   929  27b2 20fc1e             	jsr fl_peek
   930  27b5 c92c00             	cmp #','
   931  27b8 d008               	bne @cn
   932  27ba e634d002e636       	+INC32 a5
   933  27c0 80cf               	bra @cl
   934                          @cn:
   935  27c2 a5348520a5368522   	+MOV32 a5, a0
   936  27ca a02800b7388524c8...	+LDD32 D_CURLIN, a1
   937  27d7 6414               	stz d5
   938  27d9 821eff             	brl @n
   939                          @match:
   940  27dc a5348520a5368522   	+MOV32 a5, a0
   941  27e4 20e00e             	jsr skipstmt			; past the rest of the values
   942  27e7 a5208534a5228536   	+MOV32 a0, a5
   943  27ef a05800e220a90097...	+CLRDB D_SLIF
   944  27fa 4c6818             	jmp newstmt
   945                          
   946                          ; CASE or DEFAULT reached by running: the end of a case. Go past ENDSWITCH
   947                          st_case:
   948  27fd 205120             	jsr fl_scan0
   949                          @l:
   950  2800 206d20             	jsr fl_nextpk
   951  2803 b01a               	bcs @sw
   952  2805 c99e00             	cmp #TK_SWITCH
   953  2808 d004               	bne @e
   954  280a e614               	inc d5
   955  280c 800c               	bra @n
   956                          @e:
   957  280e c9a100             	cmp #TK_ENDSWITCH
   958  2811 d007               	bne @n
   959  2813 c614               	dec d5
   960  2815 1003               	bpl @n
   961  2817 4c7e20             	jmp fl_past
   962                          @n:
   963  281a 20e00e             	jsr skipstmt
   964  281d 80e1               	bra @l
   965                          @sw:
   966  281f a913004ccf1a       	+ERROR E_SW
   967                          
   968                          ; ---------------------------------------------------------------- FOR, NEXT
   969                          
   970                          st_for:
   971  2825 20cb31             	jsr getname
   972  2828 a73429ff00         	+GETC a5
   973  282d c92800             	cmp #'('
   974  2830 f04e               	beq @sn
   975  2832 a51c               	lda d7
   976  2834 c90400             	cmp #K_STR
   977  2837 d006               	bne @nt
   978  2839 a903004ccf1a       	+ERROR E_TM
   979                          @nt:
   980  283f 207b33             	jsr scalar			; -> A1
   981  2842 a04800a5249738c8...	+STD32 a1, D_FORVAR
   982  284f a51c               	lda d7
   983  2851 a05c009738         	+STD D_FORKIND
   984  2856 a93d00850020800e   	+EXPECT '='
   985  285e 20087c             	jsr evalnum
   986  2861 a04800b7388524c8...	+LDD32 D_FORVAR, a1
   987  286e a05c00b738         	+LDD D_FORKIND
   988  2873 851c               	sta d7
   989  2875 205337             	jsr assign
   990  2878 20fc1e             	jsr fl_peek
   991  287b c9c200             	cmp #TK_TO
   992  287e f006               	beq @to
   993                          @sn:
   994  2880 a900004ccf1a       	+ERROR E_SN
   995                          @to:
   996  2886 e634d002e636       	+INC32 a5
   997  288c 20087c             	jsr evalnum
   998  288f 204629             	jsr forconv
   999  2892 a28000             	ldx #D_VA
  1000  2895 a0d000             	ldy #D_FORLIM
  1001  2898 20581f             	jsr fl_cpv
  1002  289b 20fc1e             	jsr fl_peek
  1003  289e c9c300             	cmp #TK_STEP
  1004  28a1 d00b               	bne @one
  1005  28a3 e634d002e636       	+INC32 a5
  1006  28a9 20087c             	jsr evalnum
  1007  28ac 8028               	bra @st
  1008                          @one:
  1009  28ae a90100             	lda #T_INT
  1010  28b1 a080009738         	+STD D_VA
  1011  28b6 a08400a900009738...	+CLRD32 D_VA+4
  1012  28c2 a08800a900009738...	+CLRD32 D_VA+8
  1013  28ce a90100             	lda #1
  1014  28d1 a088009738         	+STD D_VA+8
  1015                          @st:
  1016  28d6 204629             	jsr forconv
  1017  28d9 a28000             	ldx #D_VA
  1018  28dc a0e000             	ldy #D_FORSTEP
  1019  28df 20581f             	jsr fl_cpv
  1020                          	; a FOR for the same variable that's still on the stack goes, with everything above it
  1021  28e2 20841f             	jsr fl_csp
  1022  28e5 a04800b738851cc8...	+LDD32 D_FORVAR, d7
  1023                          @fl:
  1024  28f2 20a41f             	jsr fl_type
  1025  28f5 f019               	beq @push
  1026  28f7 c90500             	cmp #F_CALL
  1027  28fa f014               	beq @push
  1028  28fc c90100             	cmp #F_FOR
  1029  28ff d00a               	bne @fn
  1030  2901 204120             	jsr fl_isvar
  1031  2904 d005               	bne @fn
  1032  2906 20c71f             	jsr fl_pop
  1033  2909 8005               	bra @push
  1034                          @fn:
  1035  290b 20b71f             	jsr fl_skip
  1036  290e 80e2               	bra @fl
  1037                          @push:
  1038  2910 a90100             	lda #F_FOR
  1039  2913 200720             	jsr fl_pushf
  1040  2916 a05c00b738         	+LDD D_FORKIND
  1041  291b a00200             	ldy #FR_KIND
  1042  291e 9720               	sta [a0],y
  1043  2920 a04800b7388540c8...	+LDD32 D_FORVAR, t0
  1044  292d a00400             	ldy #FR_VAR
  1045  2930 20401f             	jsr fl_st0
  1046  2933 38                 	sec				; limit and step (they're next to each other)
  1047  2934 a520               	lda a0
  1048  2936 e538               	sbc a6
  1049  2938 18                 	clc
  1050  2939 691000             	adc #FR_LIMIT
  1051  293c a8                 	tay
  1052  293d a2d000             	ldx #D_FORLIM
  1053  2940 a91000             	lda #16
  1054  2943 4c5b1f             	jmp fl_cpn
  1055                          
  1056                          ; the FOR limit or step in VA to the type of the loop variable
  1057                          forconv:
  1058  2946 18a5386980008520...	+LEAD D_VA, a0
  1059  2955 a05c00b738         	+LDD D_FORKIND
  1060  295a c90300             	cmp #K_FLT
  1061  295d d003               	bne @i
  1062  295f 4c4c71             	jmp toflt
  1063                          @i:
  1064  2962 4cf470             	jmp toint
  1065                          
  1066                          st_next:
  1067  2965 641c641e           	+CLR32 d7			; variable address, 0 = any
  1068  2969 20fc1e             	jsr fl_peek
  1069  296c 209b0e             	jsr isalpha
  1070  296f b017               	bcs @find
  1071  2971 20cb31             	jsr getname
  1072  2974 20a832             	jsr findvar
  1073  2977 a5200522           	+TST32 a0
  1074  297b f034               	beq @nf
  1075  297d 205633             	jsr vardata
  1076  2980 a524851ca526851e   	+MOV32 a1, d7
  1077                          @find:
  1078  2988 20841f             	jsr fl_csp
  1079                          @l:
  1080  298b 20a41f             	jsr fl_type
  1081  298e f021               	beq @nf
  1082  2990 c90100             	cmp #F_FOR
  1083  2993 d00b               	bne @skip
  1084  2995 a51c051e           	+TST32 d7
  1085  2999 f01c               	beq @found
  1086  299b 204120             	jsr fl_isvar
  1087  299e f017               	beq @found
  1088                          @skip:
  1089  29a0 a720               	lda [a0]
  1090  29a2 c90200             	cmp #F_GOSUB
  1091  29a5 f00a               	beq @nf
  1092  29a7 c90500             	cmp #F_CALL
  1093  29aa f005               	beq @nf
  1094  29ac 20b71f             	jsr fl_skip
  1095  29af 80da               	bra @l
  1096                          @nf:
  1097  29b1 a907004ccf1a       	+ERROR E_NF
  1098                          @found:
  1099  29b7 a03000a5209738c8...	+STD32 a0, D_CSP
  1100  29c4 a5208528a522852a   	+MOV32 a0, a2			; the frame
  1101  29cc a00400             	ldy #FR_VAR
  1102  29cf a22400             	ldx #a1
  1103  29d2 204b1f             	jsr fl_ldl
  1104  29d5 a00200             	ldy #FR_KIND
  1105  29d8 b728               	lda [a2],y
  1106  29da c90300             	cmp #K_FLT
  1107  29dd d003               	bne @int
  1108  29df 4c6a2a             	jmp @flt
  1109                          @int:
  1110                          	; integer: var += step, compare with the limit
  1111  29e2 c90100             	cmp #K_INT
  1112  29e5 d010               	bne @long
  1113  29e7 a724               	lda [a1]
  1114  29e9 8504               	sta d1
  1115  29eb a00200             	ldy #2
  1116  29ee b724               	lda [a1],y
  1117  29f0 8506               	sta d1+2
  1118  29f2 20382b             	jsr fl_sx
  1119  29f5 800f               	bra @ia
  1120                          @long:
  1121  29f7 a00000             	ldy #0
  1122  29fa a20000             	ldx #d0
  1123  29fd 20452b             	jsr fl_lda1
  1124  2a00 a20400             	ldx #d1
  1125  2a03 20452b             	jsr fl_lda1
  1126                          @ia:
  1127  2a06 18                 	clc
  1128  2a07 a02800             	ldy #FR_STEP+8
  1129  2a0a a504               	lda d1
  1130  2a0c 7728               	adc [a2],y
  1131  2a0e 8504               	sta d1
  1132  2a10 c8                 	iny
  1133  2a11 c8                 	iny
  1134  2a12 a506               	lda d1+2
  1135  2a14 7728               	adc [a2],y
  1136  2a16 8506               	sta d1+2
  1137  2a18 a02400             	ldy #FR_STEP+4
  1138  2a1b a500               	lda d0
  1139  2a1d 7728               	adc [a2],y
  1140  2a1f 8500               	sta d0
  1141  2a21 c8                 	iny
  1142  2a22 c8                 	iny
  1143  2a23 a502               	lda d0+2
  1144  2a25 7728               	adc [a2],y
  1145  2a27 8502               	sta d0+2
  1146  2a29 a00200             	ldy #FR_KIND
  1147  2a2c b728               	lda [a2],y
  1148  2a2e c90100             	cmp #K_INT
  1149  2a31 d010               	bne @sl
  1150  2a33 a504               	lda d1
  1151  2a35 8724               	sta [a1]
  1152  2a37 a00200             	ldy #2
  1153  2a3a a506               	lda d1+2
  1154  2a3c 9724               	sta [a1],y
  1155  2a3e 20382b             	jsr fl_sx			; compare the 32 bit value, sign extended
  1156  2a41 800f               	bra @ic
  1157                          @sl:
  1158  2a43 a00000             	ldy #0
  1159  2a46 a20000             	ldx #d0
  1160  2a49 20522b             	jsr fl_sta1
  1161  2a4c a20400             	ldx #d1
  1162  2a4f 20522b             	jsr fl_sta1
  1163                          @ic:
  1164  2a52 a01400             	ldy #FR_LIMIT+4
  1165  2a55 a20800             	ldx #d2
  1166  2a58 204b1f             	jsr fl_ldl
  1167  2a5b a20c00             	ldx #d3
  1168  2a5e 204b1f             	jsr fl_ldl
  1169  2a61 208f71             	jsr cmp64			; D4 = 1 equal, 2 less, 4 greater (var vs limit)
  1170  2a64 a02600             	ldy #FR_STEP+6			; the sign of the step
  1171  2a67 829700             	brl @test
  1172                          @flt:
  1173  2a6a a5248520a5268522   	+MOV32 a1, a0
  1174  2a72 a9e0fc852ca91b00...	+LDI32 FPACC, a3
  1175  2a7c 202470             	jsr fcopy
  1176  2a7f a5288520a52a8522   	+MOV32 a2, a0
  1177  2a87 18a5206924008520...	+ADDI32 FR_STEP+4, a0
  1178  2a96 a9f0fc852ca91b00...	+LDI32 FPARG, a3
  1179  2aa0 202470             	jsr fcopy
  1180  2aa3 e220               	+A8
  1181  2aa5 a920               	lda #X
  1182  2aa7 8f44fc1b           	sta FP_ADD
  1183  2aab c220               	+A16
  1184  2aad 209670             	jsr fcheck
  1185  2ab0 a9e0fc8520a91b00...	+LDI32 FPACC, a0
  1186  2aba a524852ca526852e   	+MOV32 a1, a3
  1187  2ac2 202470             	jsr fcopy
  1188  2ac5 a5288520a52a8522   	+MOV32 a2, a0
  1189  2acd 18a5206914008520...	+ADDI32 FR_LIMIT+4, a0
  1190  2adc a9f0fc852ca91b00...	+LDI32 FPARG, a3
  1191  2ae6 202470             	jsr fcopy
  1192  2ae9 e220               	+A8
  1193  2aeb a920               	lda #X
  1194  2aed 8f4ffc1b           	sta FP_CMP
  1195  2af1 afbffc1b           	lda FPCOND
  1196  2af5 c220               	+A16
  1197  2af7 29ff00             	and #$00ff
  1198  2afa 8510               	sta d4
  1199  2afc 6412               	stz d4+2
  1200  2afe a02c00             	ldy #FR_STEP+12			; the sign of the step (the byte at +13)
  1201                          @test:
  1202  2b01 b728               	lda [a2],y
  1203  2b03 3007               	bmi @neg
  1204  2b05 a510               	lda d4
  1205  2b07 290300             	and #3				; step >= 0: go on while var <= limit
  1206  2b0a 8005               	bra @t
  1207                          @neg:
  1208  2b0c a510               	lda d4
  1209  2b0e 290500             	and #5				; step < 0: go on while var >= limit
  1210                          @t:
  1211  2b11 aa                 	tax
  1212  2b12 a5288520a52a8522   	+MOV32 a2, a0
  1213  2b1a 8a                 	txa
  1214  2b1b f006               	beq @done
  1215  2b1d 20d81f             	jsr fl_resume
  1216  2b20 4c6818             	jmp newstmt
  1217                          @done:
  1218  2b23 20c71f             	jsr fl_pop
  1219  2b26 20fc1e             	jsr fl_peek
  1220  2b29 c92c00             	cmp #','
  1221  2b2c d009               	bne @r
  1222  2b2e e634d002e636       	+INC32 a5
  1223  2b34 4c6529             	jmp st_next
  1224                          @r:
  1225  2b37 60                 	rts
  1226                          
  1227                          ; D0 = the sign of D1, extended
  1228                          fl_sx:
  1229  2b38 a20000             	ldx #0
  1230  2b3b a506               	lda d1+2
  1231  2b3d 1001               	bpl @p
  1232  2b3f ca                 	dex
  1233                          @p:
  1234  2b40 8600               	stx d0
  1235  2b42 8602               	stx d0+2
  1236  2b44 60                 	rts
  1237                          
  1238                          ; the long at [A1],Y to the pseudo register at X (fl_lda1), or back (fl_sta1). Y + 4
  1239                          fl_lda1:
  1240  2b45 b724               	lda [a1],y
  1241  2b47 9500               	sta 0,x
  1242  2b49 c8                 	iny
  1243  2b4a c8                 	iny
  1244  2b4b b724               	lda [a1],y
  1245  2b4d 9502               	sta 2,x
  1246  2b4f c8                 	iny
  1247  2b50 c8                 	iny
  1248  2b51 60                 	rts
  1249                          fl_sta1:
  1250  2b52 b500               	lda 0,x
  1251  2b54 9724               	sta [a1],y
  1252  2b56 c8                 	iny
  1253  2b57 c8                 	iny
  1254  2b58 b502               	lda 2,x
  1255  2b5a 9724               	sta [a1],y
  1256  2b5c c8                 	iny
  1257  2b5d c8                 	iny
  1258  2b5e 60                 	rts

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
    11  2b5f 20b835             	jsr target			; -> A1, D7
    12  2b62 d426d424           	+PUSH32 a1
    13  2b66 d41c               	pei (d7)
    14  2b68 a93d00850020800e   	+EXPECT '='
    15  2b70 205038             	jsr eval
    16  2b73 68                 	pla
    17  2b74 851c               	sta d7
    18  2b76 688524688526       	+POP32 a1
    19  2b7c 4c5337             	jmp assign
    20                          
    21                          st_print:
    22  2b7f 20792c             	jsr io_peek
    23  2b82 c9cb00             	cmp #TK_USING
    24  2b85 d003               	bne @p
    25  2b87 4ce356             	jmp st_using
    26                          @p:
    27  2b8a 641c               	stz d7				; 1: the last item was ; or , (no new line)
    28  2b8c 641e               	stz d7+2
    29  2b8e 800a               	bra @l
    30                          @end:
    31  2b90 a51c051e           	+TST32 d7
    32  2b94 d003               	bne @r
    33  2b96 20420d             	jsr crlf
    34                          @r:
    35  2b99 60                 	rts
    36                          @l:
    37  2b9a 20792c             	jsr io_peek
    38  2b9d f0f1               	beq @end
    39  2b9f c93a00             	cmp #':'
    40  2ba2 f0ec               	beq @end
    41  2ba4 c9a200             	cmp #TK_ELSE
    42  2ba7 f0e7               	beq @end
    43  2ba9 a20100             	ldx #1
    44  2bac 861c               	stx d7
    45  2bae 641e               	stz d7+2
    46  2bb0 c93b00             	cmp #';'
    47  2bb3 d008               	bne @c
    48  2bb5 e634d002e636       	+INC32 a5
    49  2bbb 80dd               	bra @l
    50                          @c:
    51  2bbd c92c00             	cmp #','
    52  2bc0 d01f               	bne @t
    53  2bc2 e634d002e636       	+INC32 a5
    54                          @z:
    55  2bc8 20470d             	jsr space			; to the next 14 column zone
    56  2bcb af14fc1b           	lda IO_CON_CURSORH
    57  2bcf 29ff00             	and #$00ff
    58                          @m:
    59  2bd2 c90e00             	cmp #14
    60  2bd5 9005               	bcc @mz
    61  2bd7 e90e00             	sbc #14
    62  2bda 80f6               	bra @m
    63                          @mz:
    64  2bdc aa                 	tax
    65  2bdd d0e9               	bne @z
    66  2bdf 80b9               	bra @l
    67                          @t:
    68  2be1 c9c900             	cmp #TK_TAB
    69  2be4 d019               	bne @s
    70  2be6 e634d002e636       	+INC32 a5
    71  2bec 20282c             	jsr parenbyte			; TAB(0) is the first column
    72                          @tl:
    73  2bef af14fc1b           	lda IO_CON_CURSORH
    74  2bf3 29ff00             	and #$00ff
    75  2bf6 c504               	cmp d1
    76  2bf8 b0a0               	bcs @l
    77  2bfa 20470d             	jsr space
    78  2bfd 80f0               	bra @tl
    79                          @s:
    80  2bff c9ca00             	cmp #TK_SPC
    81  2c02 d017               	bne @e
    82  2c04 e634d002e636       	+INC32 a5
    83  2c0a 20282c             	jsr parenbyte
    84                          @sl:
    85  2c0d a504               	lda d1
    86  2c0f 29ff00             	and #$00ff
    87  2c12 f086               	beq @l
    88  2c14 20470d             	jsr space
    89  2c17 c604               	dec d1
    90  2c19 80f2               	bra @sl
    91                          @e:
    92  2c1b 205038             	jsr eval
    93  2c1e 203c2c             	jsr printva
    94  2c21 641c               	stz d7
    95  2c23 641e               	stz d7+2
    96  2c25 8272ff             	brl @l
    97                          
    98                          ; ( byte expression ) -> D1
    99                          parenbyte:
   100  2c28 a92800850020800e   	+EXPECT '('
   101  2c30 20497c             	jsr evalbyte
   102  2c33 a92900850020800e   	+EXPECT ')'
   103  2c3b 60                 	rts
   104                          
   105                          ; print VA: strings as they are, numbers with a space (or -) in front and a space after
   106                          printva:
   107  2c3c a08000b738         	+LDD D_VA
   108  2c41 c90300             	cmp #T_STR
   109  2c44 d01d               	bne @n
   110  2c46 a08400b7388520c8...	+LDD32 D_VA+4, a0
   111  2c53 a08800b7388504c8...	+LDD32 D_VA+8, d1
   112  2c60 4c870d             	jmp putn
   113                          @n:
   114  2c63 200c74             	jsr numtext			; -> A0
   115  2c66 a720               	lda [a0]
   116  2c68 29ff00             	and #$00ff
   117  2c6b c92d00             	cmp #'-'
   118  2c6e f003               	beq @p
   119  2c70 20470d             	jsr space
   120                          @p:
   121  2c73 20740d             	jsr puts
   122  2c76 4c470d             	jmp space
   123                          
   124                          ; peek, -> A = the character (high byte 0), Z set at the end of the line
   125                          io_peek:
   126  2c79 206f0e             	jsr peek
   127  2c7c a500               	lda d0
   128  2c7e 29ff00             	and #$00ff
   129  2c81 60                 	rts
   130                          
   131                          ; peeka0 (skip spaces at A0) for the text at A3: A0 = A3 first
   132                          io_pka3:
   133  2c82 a52c8520a52e8522   	+MOV32 a3, a0
   134                          ; skip spaces at A0 -> A = the next byte (high byte 0), Z set if it's 0. keeps all but A0
   135                          io_pka0:
   136  2c8a a720               	lda [a0]
   137  2c8c 29ff00             	and #$00ff
   138  2c8f c92000             	cmp #' '
   139  2c92 d008               	bne @r
   140  2c94 e620d002e622       	+INC32 a0
   141  2c9a 80ee               	bra io_pka0
   142                          @r:
   143  2c9c 29ff00             	and #$00ff			; Z
   144  2c9f 60                 	rts
   145                          
   146                          ; ---------------------------------------------------------------- INPUT, LINE INPUT
   147                          
   148                          ; an optional "prompt" followed by ; or , : print it. carry set if it ended with a comma
   149                          io_prompt:
   150  2ca0 20792c             	jsr io_peek
   151  2ca3 c92200             	cmp #'"'
   152  2ca6 d01e               	bne @n
   153  2ca8 205038             	jsr eval			; the prompt
   154  2cab 203c2c             	jsr printva
   155  2cae 20792c             	jsr io_peek
   156  2cb1 c92c00             	cmp #','
   157  2cb4 d008               	bne @s
   158  2cb6 e634d002e636       	+INC32 a5
   159  2cbc 38                 	sec
   160  2cbd 60                 	rts
   161                          @s:
   162  2cbe a93b00850020800e   	+EXPECT ';'
   163                          @n:
   164  2cc6 18                 	clc
   165  2cc7 60                 	rts
   166                          
   167                          ; Ctrl-Z in INPUT / LINE INPUT
   168                          io_brk:
   169  2cc8 a02c00b7388534c8...	+LDD32 D_STMT, a5
   170  2cd5 4c941e             	jmp do_break
   171                          
   172                          st_input:
   173  2cd8 a04c00a5349738c8...	+STD32 a5, D_INSAVE
   174                          @again:
   175  2ce5 20a02c             	jsr io_prompt
   176  2ce8 b006               	bcs @read
   177  2cea 205f0d             	jsr pstr
   178  2ced 3f2000             	!tx "? ",0
   179                          @read:
   180  2cf0 d436d434           	+PUSH32 a5
   181  2cf4 20ce0d             	jsr inputline
   182  2cf7 a500               	lda d0
   183  2cf9 30cd               	bmi io_brk
   184  2cfb 688534688536       	+POP32 a5
   185  2d01 a520852ca522852e   	+MOV32 a0, a3			; the typed line
   186                          @var:
   187  2d09 d42ed42c           	+PUSH32 a3
   188  2d0d 20b835             	jsr target			; -> A1, D7
   189  2d10 68852c68852e       	+POP32 a3
   190  2d16 a52c8520a52e8522   	+MOV32 a3, a0
   191  2d1e 20db2d             	jsr field			; -> A0 = text, D1 = length, A3 after the field (keeps A1, D7)
   192  2d21 20862d             	jsr io_val
   193  2d24 d03b               	bne @redo
   194  2d26 d42ed42c           	+PUSH32 a3
   195  2d2a 205337             	jsr assign
   196  2d2d 68852c68852e       	+POP32 a3
   197  2d33 20792c             	jsr io_peek
   198  2d36 c92c00             	cmp #','
   199  2d39 d00d               	bne @done
   200  2d3b e634d002e636       	+INC32 a5
   201  2d41 20822c             	jsr io_pka3
   202  2d44 f01b               	beq @redo			; not enough typed
   203  2d46 80c1               	bra @var
   204                          @done:
   205  2d48 20822c             	jsr io_pka3
   206  2d4b f013               	beq @r
   207  2d4d 205f0d             	jsr pstr
   208  2d50 3f45787472612069...	!tx "?Extra ignored",13,0
   209                          @r:
   210  2d60 60                 	rts
   211                          @redo:
   212  2d61 205f0d             	jsr pstr
   213  2d64 3f5265646f206672...	!tx "?Redo from start",13,0
   214  2d76 a04c00b7388534c8...	+LDD32 D_INSAVE, a5
   215  2d83 825fff             	brl @again
   216                          
   217                          ; the text at A0 (length D1) into VA for a variable of kind D7: a string as it is, or a
   218                          ; number (strnum). Z set if fine, clear if the text isn't a number. keeps A1, A3, D7
   219                          io_val:
   220  2d86 a51c               	lda d7
   221  2d88 c90400             	cmp #K_STR
   222  2d8b f029               	beq io_vstr
   223  2d8d a5048500a5068502   	+MOV32 d1, d0
   224  2d95 d426d424           	+PUSH32 a1
   225  2d99 d42ed42c           	+PUSH32 a3
   226  2d9d d41c               	pei (d7)
   227  2d9f 20b476             	jsr strnum
   228  2da2 68                 	pla
   229  2da3 851c               	sta d7
   230  2da5 68852c68852e       	+POP32 a3
   231  2dab 688524688526       	+POP32 a1
   232  2db1 a5000502           	+TST32 d0
   233  2db5 60                 	rts
   234                          ; VA = the string at A0, length D1. Z set
   235                          io_vstr:
   236  2db6 a08400             	ldy #D_VA+4
   237  2db9 a520               	lda a0
   238  2dbb 9738               	sta [a6],y
   239  2dbd c8                 	iny
   240  2dbe c8                 	iny
   241  2dbf a522               	lda a0+2
   242  2dc1 9738               	sta [a6],y
   243  2dc3 c8                 	iny
   244  2dc4 c8                 	iny
   245  2dc5 a504               	lda d1
   246  2dc7 9738               	sta [a6],y
   247  2dc9 c8                 	iny
   248  2dca c8                 	iny
   249  2dcb a506               	lda d1+2
   250  2dcd 9738               	sta [a6],y
   251  2dcf a90300             	lda #T_STR
   252  2dd2 a080009738         	+STD D_VA
   253  2dd7 a90000             	lda #0
   254  2dda 60                 	rts
   255                          
   256                          ; the next field of an INPUT line at A0: a quoted string, or text up to a comma (spaces
   257                          ; around it removed). -> A0 = start, D1 = length, A3 = after it (and after its comma)
   258                          field:
   259  2ddb 208a2c             	jsr io_pka0
   260  2dde c92200             	cmp #'"'
   261  2de1 d00e               	bne @u
   262  2de3 e620d002e622       	+INC32 a0
   263  2de9 20182e             	jsr io_scanq
   264  2dec 208a2c             	jsr io_pka0
   265  2def 8006               	bra @comma
   266                          @u:
   267  2df1 a92c00             	lda #','
   268  2df4 20472e             	jsr io_scanu
   269                          @comma:
   270  2df7 a720               	lda [a0]
   271  2df9 29ff00             	and #$00ff
   272  2dfc c92c00             	cmp #','
   273  2dff d006               	bne @r
   274  2e01 e620d002e622       	+INC32 a0
   275                          @r:
   276  2e07 a520852ca522852e   	+MOV32 a0, a3
   277  2e0f a5288520a52a8522   	+MOV32 a2, a0
   278  2e17 60                 	rts
   279                          
   280                          ; A0 just after an opening quote: A2 = A0, D1 = the length up to the closing quote (or the
   281                          ; end of the line), A0 after the closing quote (or at the zero)
   282                          io_scanq:
   283  2e18 a5208528a522852a   	+MOV32 a0, a2
   284  2e20 a00000             	ldy #0
   285                          @l:
   286  2e23 b728               	lda [a2],y
   287  2e25 29ff00             	and #$00ff
   288  2e28 f00a               	beq @e
   289  2e2a c8                 	iny
   290  2e2b c92200             	cmp #'"'
   291  2e2e d0f3               	bne @l
   292  2e30 98                 	tya
   293  2e31 3a                 	dec
   294  2e32 8001               	bra @s
   295                          @e:
   296  2e34 98                 	tya
   297                          @s:
   298  2e35 8504               	sta d1
   299  2e37 6406               	stz d1+2
   300                          ; A0 = A2 + Y
   301                          io_a0y:
   302  2e39 98                 	tya
   303  2e3a 18                 	clc
   304  2e3b 6528               	adc a2
   305  2e3d 8520               	sta a0
   306  2e3f a52a               	lda a2+2
   307  2e41 690000             	adc #0
   308  2e44 8522               	sta a0+2
   309  2e46 60                 	rts
   310                          
   311                          ; text at A0 up to a zero, a comma or the character A: A2 = A0, A0 at the end, D1 = the
   312                          ; length without the spaces at the end
   313                          io_scanu:
   314  2e47 8580               	sta io_stop
   315  2e49 a5208528a522852a   	+MOV32 a0, a2
   316  2e51 a00000             	ldy #0
   317                          @l:
   318  2e54 b728               	lda [a2],y
   319  2e56 29ff00             	and #$00ff
   320  2e59 f00c               	beq @e
   321  2e5b c92c00             	cmp #','
   322  2e5e f007               	beq @e
   323  2e60 c580               	cmp io_stop
   324  2e62 f003               	beq @e
   325  2e64 c8                 	iny
   326  2e65 80ed               	bra @l
   327                          @e:
   328  2e67 20392e             	jsr io_a0y
   329                          @t:
   330  2e6a 98                 	tya				; trim spaces off the end
   331  2e6b f00c               	beq @z
   332  2e6d 88                 	dey
   333  2e6e b728               	lda [a2],y
   334  2e70 29ff00             	and #$00ff
   335  2e73 c92000             	cmp #' '
   336  2e76 f0f2               	beq @t
   337  2e78 c8                 	iny
   338                          @z:
   339  2e79 8404               	sty d1
   340  2e7b 6406               	stz d1+2
   341  2e7d 60                 	rts
   342                          
   343                          ; LINE INPUT ["prompt";] string variable: the whole line
   344                          st_line:
   345  2e7e 20792c             	jsr io_peek
   346  2e81 c98400             	cmp #TK_INPUT
   347  2e84 f003               	beq @i
   348  2e86 4c5143             	jmp st_gline
   349                          @i:
   350  2e89 e634d002e636       	+INC32 a5
   351  2e8f 20a02c             	jsr io_prompt
   352  2e92 20b835             	jsr target
   353  2e95 a51c               	lda d7
   354  2e97 c90400             	cmp #K_STR
   355  2e9a d03c               	bne @tm
   356  2e9c d426d424           	+PUSH32 a1
   357  2ea0 d436d434           	+PUSH32 a5
   358  2ea4 20ce0d             	jsr inputline
   359  2ea7 a500               	lda d0
   360  2ea9 1003               	bpl @ok
   361  2eab 4cc82c             	jmp io_brk
   362                          @ok:
   363  2eae 688534688536       	+POP32 a5
   364  2eb4 688524688526       	+POP32 a1
   365  2eba a00000             	ldy #0
   366                          @len:
   367  2ebd b720               	lda [a0],y
   368  2ebf 29ff00             	and #$00ff
   369  2ec2 f003               	beq @le
   370  2ec4 c8                 	iny
   371  2ec5 80f6               	bra @len
   372                          @le:
   373  2ec7 8404               	sty d1
   374  2ec9 6406               	stz d1+2
   375  2ecb 20b62d             	jsr io_vstr
   376  2ece a90400             	lda #K_STR
   377  2ed1 851c               	sta d7
   378  2ed3 641e               	stz d7+2
   379  2ed5 4c5337             	jmp assign
   380                          @tm:
   381  2ed8 a903004ccf1a       	+ERROR E_TM
   382                          
   383                          ; ---------------------------------------------------------------- READ, DATA, RESTORE
   384                          
   385                          st_read:
   386                          @l:
   387  2ede 20b835             	jsr target			; -> A1, D7
   388  2ee1 d426d424           	+PUSH32 a1
   389  2ee5 d41c               	pei (d7)
   390  2ee7 202c2f             	jsr dataitem			; -> A0, D1
   391  2eea 68                 	pla
   392  2eeb 851c               	sta d7
   393  2eed 688524688526       	+POP32 a1
   394  2ef3 20862d             	jsr io_val
   395  2ef6 d014               	bne @sn
   396  2ef8 205337             	jsr assign
   397  2efb 20792c             	jsr io_peek
   398  2efe c92c00             	cmp #','
   399  2f01 d008               	bne @r
   400  2f03 e634d002e636       	+INC32 a5
   401  2f09 80d3               	bra @l
   402                          @r:
   403  2f0b 60                 	rts
   404                          @sn:
   405  2f0c a03400b7388540c8...	+LDD32 D_DATLIN, t0		; the error is in the DATA line
   406  2f19 a02800a5409738c8...	+STD32 t0, D_CURLIN
   407  2f26 a900004ccf1a       	+ERROR E_SN
   408                          
   409                          ; the next DATA item -> A0 = text, D1 = length
   410                          dataitem:
   411  2f2c a03800b7388520c8...	+LDD32 D_DATPTR, a0
   412  2f39 a03400b7388524c8...	+LDD32 D_DATLIN, a1
   413  2f46 a05a00b73829ff00   	+LDDB D_DATIN
   414  2f4e f015               	beq @search
   415  2f50 c90100             	cmp #1
   416  2f53 f035               	beq @item
   417  2f55 208a2c             	jsr io_pka0			; after an item: a comma, or the end of the statement
   418  2f58 c92c00             	cmp #','
   419  2f5b d008               	bne @search
   420  2f5d e620d002e622       	+INC32 a0
   421  2f63 8025               	bra @item
   422                          @search:
   423  2f65 a724               	lda [a1]			; no program at all
   424  2f67 f069               	beq @od
   425                          @sl:
   426  2f69 208a2c             	jsr io_pka0
   427  2f6c f00d               	beq @next
   428  2f6e c93a00             	cmp #':'
   429  2f71 f008               	beq @next
   430  2f73 c98300             	cmp #TK_DATA
   431  2f76 f00c               	beq @found
   432  2f78 20e00e             	jsr skipstmt
   433                          @next:
   434  2f7b 20320f             	jsr nextstmt
   435  2f7e a500               	lda d0
   436  2f80 3050               	bmi @od
   437  2f82 80e5               	bra @sl
   438                          @found:
   439  2f84 e620d002e622       	+INC32 a0
   440                          @item:
   441  2f8a 208a2c             	jsr io_pka0
   442  2f8d c92200             	cmp #'"'
   443  2f90 d00b               	bne @u
   444  2f92 e620d002e622       	+INC32 a0
   445  2f98 20182e             	jsr io_scanq
   446  2f9b 8006               	bra @save
   447                          @u:
   448  2f9d a93a00             	lda #':'
   449  2fa0 20472e             	jsr io_scanu
   450                          @save:
   451  2fa3 a03800a5209738c8...	+STD32 a0, D_DATPTR
   452  2fb0 a03400a5249738c8...	+STD32 a1, D_DATLIN
   453  2fbd a90200             	lda #2
   454  2fc0 a05a00e2209738c2...	+STDB D_DATIN
   455  2fc9 a5288520a52a8522   	+MOV32 a2, a0
   456  2fd1 60                 	rts
   457                          @od:
   458  2fd2 a909004ccf1a       	+ERROR E_OD
   459                          
   460                          ; RESTORE [line]
   461                          st_restore:
   462  2fd8 206f0e             	jsr peek
   463  2fdb 20c30e             	jsr isjump
   464  2fde b00f               	bcs @top
   465  2fe0 209e05             	jsr jumpline
   466  2fe3 20ae0a             	jsr findline
   467  2fe6 a5040506           	+TST32 d1
   468  2fea f015               	beq @us
   469  2fec 4cd60c             	jmp restore_at
   470                          @top:
   471  2fef 18a5386900408520...	+LEAD D_SIZE, a0
   472  2ffe 4cd60c             	jmp restore_at
   473                          @us:
   474  3001 a902004ccf1a       	+ERROR E_US
   475                          
   476                          ; ---------------------------------------------------------------- DIM
   477                          
   478                          ; the SUBBLK bytes on the stack (as the caller sees them at S+1) are at A2 (bank 0)
   479                          st_dim:
   480  3007 20cb31             	jsr getname
   481  300a a734               	lda [a5]
   482  300c 29ff00             	and #$00ff
   483  300f c92800             	cmp #'('
   484  3012 d054               	bne @sn
   485  3014 3b                 	tsc
   486  3015 38                 	sec
   487  3016 e94800             	sbc #SUBBLK
   488  3019 1b                 	tcs
   489  301a 20d534             	jsr subscripts			; -> D6 = number of dimensions, the largest indexes at S+1
   490  301d 207430             	jsr io_sub
   491  3020 a618               	ldx d6
   492  3022 a00000             	ldy #0
   493                          @c:
   494  3025 18                 	clc				; counts are one more than the largest index
   495  3026 b728               	lda [a2],y
   496  3028 690100             	adc #1
   497  302b 9728               	sta [a2],y
   498  302d c8                 	iny
   499  302e c8                 	iny
   500  302f b728               	lda [a2],y
   501  3031 690000             	adc #0
   502  3034 9728               	sta [a2],y
   503  3036 c8                 	iny
   504  3037 c8                 	iny
   505  3038 ca                 	dex
   506  3039 d0ea               	bne @c
   507  303b a51c               	lda d7
   508  303d 098000             	ora #$80
   509  3040 851c               	sta d7
   510  3042 20a832             	jsr findvar
   511  3045 a5200522           	+TST32 a0
   512  3049 d023               	bne @dd
   513  304b 207430             	jsr io_sub
   514  304e 209436             	jsr makearray
   515  3051 3b                 	tsc
   516  3052 18                 	clc
   517  3053 694800             	adc #SUBBLK
   518  3056 1b                 	tcs
   519  3057 20792c             	jsr io_peek
   520  305a c92c00             	cmp #','
   521  305d d008               	bne @r
   522  305f e634d002e636       	+INC32 a5
   523  3065 80a0               	bra st_dim
   524                          @r:
   525  3067 60                 	rts
   526                          @sn:
   527  3068 a900004ccf1a       	+ERROR E_SN
   528                          @dd:
   529  306e a90b004ccf1a       	+ERROR E_DD
   530                          
   531                          ; A2 = the caller's S+1 (S+3 here)
   532                          io_sub:
   533  3074 3b                 	tsc
   534  3075 1a                 	inc
   535  3076 1a                 	inc
   536  3077 1a                 	inc
   537  3078 8528               	sta a2
   538  307a 642a               	stz a2+2
   539  307c 60                 	rts
   540                          
   541                          ; ---------------------------------------------------------------- LOMEM, HIMEM
   542                          
   543                          ; HIMEM address: the last byte the variables can use. Clears the variables
   544                          st_himem:
   545  307d 203f7c             	jsr evaladdr
   546  3080 a5048500a5068502   	+MOV32 d1, d0
   547  3088 a502c91800d005a5...	+CMPI32 RAMTOP, d0
   548  3094 b052               	bcs io_fc
   549  3096 a01000b7388508c8...	+LDD32 D_PRGEND, d2
   550  30a3 18a5086900048508...	+ADDI32 1024, d2
   551  30b2 a502c50ad004a500...	+CMP32 d2, d0
   552  30bc 902a               	bcc io_fc
   553  30be a00800a5009738c8...	+STD32 d0, D_HIMEM
   554  30cb e600d002e602       	+INC32 d0
   555  30d1 a500               	lda d0
   556  30d3 29feff             	and #$fffe
   557  30d6 8500               	sta d0
   558  30d8 a00c00a5009738c8...	+STD32 d0, D_MEMTOP
   559  30e5 4c7c0c             	jmp clear_all
   560                          io_fc:
   561  30e8 a906004ccf1a       	+ERROR E_FC
   562                          
   563                          ; LOMEM address: use the BASIC buffer there, or start a new empty one there
   564                          st_lomem:
   565  30ee 203f7c             	jsr evaladdr
   566  30f1 a5048500a5068502   	+MOV32 d1, d0
   567  30f9 a500               	lda d0
   568  30fb 4a                 	lsr
   569  30fc b0ea               	bcs io_fc
   570  30fe a502c90100d005a5...	+CMPI32 DEF_LOMEM, d0
   571  310a 90dc               	bcc io_fc
   572  310c d43ad438           	+PUSH32 a6
   573  3110 a5008538a502853a   	+MOV32 d0, a6
   574  3118 205e02             	jsr checkblock
   575  311b f062               	beq @use
   576                          	; nothing there: a new buffer, up to the same HIMEM (or the default HIMEM if the
   577                          	; current one is below the new buffer)
   578  311d a301               	lda 1,s
   579  311f 8520               	sta a0
   580  3121 a303               	lda 3,s
   581  3123 8522               	sta a0+2
   582  3125 a00800             	ldy #D_HIMEM
   583  3128 b720               	lda [a0],y
   584  312a 8500               	sta d0
   585  312c c8                 	iny
   586  312d c8                 	iny
   587  312e b720               	lda [a0],y
   588  3130 8502               	sta d0+2
   589  3132 a5388504a53a8506   	+MOV32 a6, d1
   590  313a 18a5046900448504...	+ADDI32 D_SIZE+1024, d1
   591  3149 a502c506d004a500...	+CMP32 d1, d0
   592  3153 b01f               	bcs @hm
   593  3155 a9ffff8500a91600...	+LDI32 DEF_HIMEM, d0
   594  315f a502c506d004a500...	+CMP32 d1, d0
   595  3169 b009               	bcs @hm
   596  316b 68853868853a       	+POP32 a6
   597  3171 8274ff             	brl io_fc
   598                          @hm:
   599  3174 203503             	jsr setup
   600  3177 205c0c             	jsr do_new
   601  317a 68                 	pla
   602  317b 68                 	pla
   603  317c 4c0c04             	jmp ready
   604                          @use:
   605  317f 68                 	pla
   606  3180 68                 	pla
   607  3181 a538               	lda a6
   608  3183 8f001000           	sta+3 BPTR
   609  3187 a53a               	lda a6+2
   610  3189 8f021000           	sta+3 BPTR+2
   611  318d a05207e220a90097...	+CLRDB D_LBLOK
   612  3198 20a402             	jsr checkprog
   613  319b f003               	beq @ok
   614  319d 207c0c             	jsr clear_all
   615                          @ok:
   616  31a0 a04000a900009738...	+CLRD32 D_CONTPTR
   617  31ac 18a5386900288520...	+LEAD D_CSTTOP, a0
   618  31bb a03000a5209738c8...	+STD32 a0, D_CSP
   619  31c8 4c0c04             	jmp ready
   620                          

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
    13  31cb 206f0e             	jsr peek
    14  31ce a500               	lda d0
    15  31d0 29ff00             	and #$00ff
    16  31d3 204f32             	jsr xp_alpha
    17  31d6 b071               	bcs @sn
    18  31d8 a06000             	ldy #D_NAME
    19                          @l:
    20  31db a734               	lda [a5]
    21  31dd 29ff00             	and #$00ff
    22  31e0 204f32             	jsr xp_alpha
    23  31e3 9005               	bcc @c
    24  31e5 205c32             	jsr xp_digit
    25  31e8 b01c               	bcs @sfx
    26                          @c:
    27  31ea c96100             	cmp #'a'			; (crunch made it upper case already, apart from DATA/INPUT text)
    28  31ed 9003               	bcc @u
    29  31ef e92000             	sbc #$20
    30                          @u:
    31  31f2 e634d002e636       	+INC32 a5
    32  31f8 c08000             	cpy #D_NAME+32
    33  31fb b04c               	bcs @sn
    34  31fd e220               	+A8
    35  31ff 9738               	sta [a6],y
    36  3201 c220               	+A16
    37  3203 c8                 	iny
    38  3204 80d5               	bra @l
    39                          @sfx:
    40  3206 aa                 	tax				; the character after the name
    41  3207 98                 	tya
    42  3208 38                 	sec
    43  3209 e96000             	sbc #D_NAME
    44  320c a05e009738         	+STD D_NAMELEN
    45  3211 8a                 	txa
    46  3212 a20300             	ldx #K_FLT
    47  3215 c92400             	cmp #'$'
    48  3218 d005               	bne @i
    49  321a a20400             	ldx #K_STR
    50  321d 801f               	bra @t
    51                          @i:
    52  321f c92500             	cmp #'%'
    53  3222 d005               	bne @lg
    54  3224 a20100             	ldx #K_INT
    55  3227 8015               	bra @t
    56                          @lg:
    57  3229 c92600             	cmp #'&'
    58  322c d016               	bne @r
    59  322e a00100             	ldy #1
    60  3231 b734               	lda [a5],y
    61  3233 29ff00             	and #$00ff
    62  3236 c94800             	cmp #'H'			; &H after a name starts a number, not a suffix
    63  3239 f009               	beq @r
    64  323b a20200             	ldx #K_LONG
    65                          @t:
    66  323e e634d002e636       	+INC32 a5
    67                          @r:
    68  3244 861c               	stx d7
    69  3246 641e               	stz d7+2
    70  3248 60                 	rts
    71                          @sn:
    72  3249 a900004ccf1a       	+ERROR E_SN
    73                          
    74                          ; A = a character (high byte 0): carry clear if it's a letter. keeps A, X and Y
    75                          xp_alpha:
    76  324f 48                 	pha
    77  3250 29dfff             	and #$ffdf
    78  3253 38                 	sec
    79  3254 e94100             	sbc #'A'
    80  3257 c91a00             	cmp #26
    81  325a 68                 	pla
    82  325b 60                 	rts
    83                          
    84                          ; A = a character (high byte 0): carry clear if it's a digit. keeps A, X and Y
    85                          xp_digit:
    86  325c 48                 	pha
    87  325d 38                 	sec
    88  325e e93000             	sbc #'0'
    89  3261 c90a00             	cmp #10
    90  3264 68                 	pla
    91  3265 60                 	rts
    92                          
    93                          ; xp_key = D7.b | D_NAMELEN.b << 8, t0 = A6+D_NAME-6 (so [t0],y lines up with [entry],y)
    94                          ; -> X = the name length
    95                          xp_mkkey:
    96  3266 a05e00b738         	+LDD D_NAMELEN
    97  326b aa                 	tax
    98  326c eb                 	xba
    99  326d 8580               	sta xp_key
   100  326f a51c               	lda d7
   101  3271 29ff00             	and #$00ff
   102  3274 0580               	ora xp_key
   103  3276 8580               	sta xp_key
   104  3278 18a538695a008540...	+LEAD D_NAME-6, t0
   105  3287 60                 	rts
   106                          
   107                          ; the entry at A0: Z set if it's D7/D_NAME (xp_mkkey made the key)
   108                          xp_match:
   109  3288 a00400             	ldy #4
   110  328b b720               	lda [a0],y
   111  328d c580               	cmp xp_key
   112  328f d016               	bne @r
   113  3291 eb                 	xba
   114  3292 29ff00             	and #$00ff
   115  3295 aa                 	tax
   116  3296 a00600             	ldy #6
   117  3299 e220               	+A8
   118                          @c:
   119  329b b720               	lda [a0],y
   120  329d d740               	cmp [t0],y
   121  329f d004               	bne @x
   122  32a1 c8                 	iny
   123  32a2 ca                 	dex
   124  32a3 d0f6               	bne @c
   125                          @x:
   126  32a5 c220               	+A16
   127                          @r:
   128  32a7 60                 	rts
   129                          
   130                          ; find the variable D_NAME of kind D7 (bit 7 = array) -> A0 entry, or 0 (Z set if 0).
   131                          ; keeps D7
   132                          findvar:
   133  32a8 206632             	jsr xp_mkkey
   134  32ab a01407b738c8c817...	+TSTD32 D_FNFRAME
   135  32b4 f059               	beq @vars
   136  32b6 a51c               	lda d7
   137  32b8 29ff00             	and #$00ff
   138  32bb c94000             	cmp #$40
   139  32be b04f               	bcs @vars
   140  32c0 a01407b7388528c8...	+LDD32 D_FNFRAME, a2
   141                          @fr:
   142  32cd a00400             	ldy #FN_CNT
   143  32d0 b728               	lda [a2],y
   144  32d2 8582               	sta xp_cnt
   145  32d4 18                 	clc
   146  32d5 a528               	lda a2
   147  32d7 691000             	adc #FN_ENT
   148  32da 8520               	sta a0
   149  32dc a52a               	lda a2+2
   150  32de 690000             	adc #0
   151  32e1 8522               	sta a0+2
   152                          @fl:
   153  32e3 a582               	lda xp_cnt
   154  32e5 f018               	beq @fn
   155  32e7 c682               	dec xp_cnt
   156  32e9 208832             	jsr xp_match
   157  32ec f063               	beq @ok				; a parameter: A0 is laid out like a variable
   158  32ee 18a5206938008520...	+ADDI32 FN_ESIZE, a0
   159  32fd 80e4               	bra @fl
   160                          @fn:
   161  32ff a00200             	ldy #FN_PREV+2			; the next call out
   162  3302 b728               	lda [a2],y
   163  3304 aa                 	tax
   164  3305 a728               	lda [a2]
   165  3307 8528               	sta a2
   166  3309 862a               	stx a2+2
   167  330b 052a               	ora a2+2
   168  330d d0be               	bne @fr
   169                          @vars:
   170  330f a01400b7388520c8...	+LDD32 D_VARBOT, a0
   171  331c a00c00b7388528c8...	+LDD32 D_MEMTOP, a2
   172                          @l:
   173  3329 a522c52ad004a520...	+CMP32 a2, a0
   174  3333 b018               	bcs @nf
   175  3335 208832             	jsr xp_match
   176  3338 f017               	beq @ok
   177  333a 18                 	clc
   178  333b a520               	lda a0
   179  333d 6720               	adc [a0]
   180  333f aa                 	tax
   181  3340 a00200             	ldy #2
   182  3343 a522               	lda a0+2
   183  3345 7720               	adc [a0],y
   184  3347 8522               	sta a0+2
   185  3349 8620               	stx a0
   186  334b 80dc               	bra @l
   187                          @nf:
   188  334d 64206422           	+CLR32 a0
   189                          @ok:
   190  3351 a5200522           	+TST32 a0
   191  3355 60                 	rts
   192                          
   193                          ; A0 = a variable entry -> A1 = its data (D0 = the name length rounded up to even)
   194                          vardata:
   195  3356 a00500             	ldy #5
   196  3359 b720               	lda [a0],y
   197  335b 29ff00             	and #$00ff
   198  335e 1a                 	inc
   199  335f 29feff             	and #$fffe
   200  3362 8500               	sta d0
   201  3364 6402               	stz d0+2
   202  3366 18                 	clc
   203  3367 690600             	adc #6
   204  336a 6520               	adc a0				; (no carry out of the add above)
   205  336c 8524               	sta a1
   206  336e a522               	lda a0+2
   207  3370 690000             	adc #0
   208  3373 8526               	sta a1+2
   209  3375 60                 	rts
   210                          
   211                          ; sizes of the kinds
   212                          ksize:
   213  3376 0004080a08         	!byte 0,4,8,10,8
   214                          
   215                          ; the scalar D_NAME of kind D7: find it or make it -> A1 data. keeps D7
   216                          scalar:
   217  337b 20a832             	jsr findvar
   218  337e f003               	beq @new
   219  3380 4c5633             	jmp vardata
   220                          @new:
   221  3383 a51c               	lda d7
   222  3385 29ff00             	and #$00ff
   223  3388 aa                 	tax
   224  3389 bd7633             	lda ksize,x
   225  338c 29ff00             	and #$00ff
   226  338f 8518               	sta d6
   227  3391 641a               	stz d6+2
   228                          	; fall into newvar
   229                          
   230                          ; make a variable D_NAME of kind D7 with D6 bytes of data (even) -> A0 entry, A1 data
   231                          ; (zeroed). Only done when no temporary strings are in use. keeps D7
   232                          newvar:
   233  3393 a05e00b738         	+LDD D_NAMELEN
   234  3398 1a                 	inc
   235  3399 29feff             	and #$fffe
   236  339c 18                 	clc
   237  339d 690600             	adc #6
   238  33a0 8500               	sta d0
   239  33a2 6402               	stz d0+2
   240  33a4 18a50065188500a5...	+ADD32 d6, d0			; entry size
   241  33b1 209534             	jsr @room
   242  33b4 9037               	bcc @ok
   243  33b6 a02400b738c8c817...	+TSTD32 D_GARBAGE
   244  33bf f026               	beq @om
   245  33c1 d402d400           	+PUSH32 d0
   246  33c5 d41ad418           	+PUSH32 d6
   247  33c9 d41ed41c           	+PUSH32 d7
   248  33cd 20957a             	jsr gc
   249  33d0 68851c68851e       	+POP32 d7
   250  33d6 68851868851a       	+POP32 d6
   251  33dc 688500688502       	+POP32 d0
   252  33e2 209534             	jsr @room
   253  33e5 9006               	bcc @ok
   254                          @om:
   255  33e7 a901004ccf1a       	+ERROR E_OM
   256                          @ok:
   257                          	; the new entry goes below any temporary strings still in use (an FN body making a
   258                          	; variable while the caller is half way through an expression); its size then covers
   259                          	; them too, so the table can still be walked
   260  33ed a02000b7388520c8...	+LDD32 D_TMPPTR, a0
   261  33fa 38a520e5008520a5...	+SUB32 d0, a0
   262  3407 a01400b7388504c8...	+LDD32 D_VARBOT, d1
   263  3414 38a504e5208504a5...	+SUB32 a0, d1
   264  3421 a01400a5209738c8...	+STD32 a0, D_VARBOT
   265  342e a02000a5209738c8...	+STD32 a0, D_TMPPTR
   266  343b a504               	lda d1
   267  343d 8720               	sta [a0]
   268  343f a00200             	ldy #2
   269  3442 a506               	lda d1+2
   270  3444 9720               	sta [a0],y
   271  3446 206632             	jsr xp_mkkey			; -> X = the name length
   272  3449 a00400             	ldy #4
   273  344c a580               	lda xp_key
   274  344e 9720               	sta [a0],y			; kind, name length
   275  3450 a00600             	ldy #6
   276  3453 e220               	+A8
   277                          @n:
   278  3455 b740               	lda [t0],y
   279  3457 9720               	sta [a0],y
   280  3459 c8                 	iny
   281  345a ca                 	dex
   282  345b d0f8               	bne @n
   283  345d c220               	+A16
   284  345f 205633             	jsr vardata
   285  3462 a5248540a5268542   	+MOV32 a1, t0
   286  346a a5188544a51a8546   	+MOV32 d6, t1			; bytes to clear
   287  3472 a00000             	ldy #0
   288                          @z:
   289  3475 a90000             	lda #0
   290  3478 a646               	ldx t1+2
   291  347a f00c               	beq @lo
   292                          @zk:					; 64K at a time
   293  347c 9740               	sta [t0],y
   294  347e c8                 	iny
   295  347f c8                 	iny
   296  3480 d0fa               	bne @zk
   297  3482 e642               	inc t0+2
   298  3484 c646               	dec t1+2
   299  3486 80ed               	bra @z
   300                          @lo:
   301  3488 a644               	ldx t1
   302  348a f008               	beq @r
   303                          @zl:
   304  348c 9740               	sta [t0],y
   305  348e c8                 	iny
   306  348f c8                 	iny
   307  3490 ca                 	dex
   308  3491 ca                 	dex
   309  3492 d0f8               	bne @zl
   310                          @r:
   311  3494 60                 	rts
   312                          @room:					; carry set if D0 bytes don't fit below the variables
   313  3495 a02000b7388504c8...	+LDD32 D_TMPPTR, d1
   314  34a2 a01c00             	ldy #D_STRTOP
   315  34a5 38                 	sec
   316  34a6 a504               	lda d1
   317  34a8 f738               	sbc [a6],y
   318  34aa 8504               	sta d1
   319  34ac c8                 	iny
   320  34ad c8                 	iny
   321  34ae a506               	lda d1+2
   322  34b0 f738               	sbc [a6],y
   323  34b2 8506               	sta d1+2
   324  34b4 38a504e900018504...	+SUBI32 256, d1
   325  34c3 900e               	bcc @no
   326  34c5 a506c502d004a504...	+CMP32 d0, d1
   327  34cf 9002               	bcc @no
   328  34d1 18                 	clc
   329  34d2 60                 	rts
   330                          @no:
   331  34d3 38                 	sec
   332  34d4 60                 	rts
   333                          
   334                          ; subscripts in parentheses at A5, for the array D_NAME of kind D7. The caller makes
   335                          ; SUBBLK bytes on the stack: the values go there (up to 8, longs, at S+1 for the caller).
   336                          ; D6 = how many. Keeps the name and D7 (expressions in the subscripts can use other
   337                          ; variables). Block: +0 the values, +32 name length, +34 kind, +36 name, +68 count
   338                          SUBBLK		= 72
   339                          subscripts:
   340  34d5 a05e00b738         	+LDD D_NAMELEN
   341  34da 8323               	sta 3+32,s
   342  34dc a51c               	lda d7
   343  34de 8325               	sta 3+34,s
   344  34e0 208335             	jsr xp_blk
   345  34e3 a02400             	ldy #36
   346                          @sv:
   347  34e6 b744               	lda [t1],y
   348  34e8 9740               	sta [t0],y
   349  34ea c8                 	iny
   350  34eb c8                 	iny
   351  34ec c04400             	cpy #68
   352  34ef d0f5               	bne @sv
   353  34f1 a90000             	lda #0
   354  34f4 8347               	sta 3+68,s
   355  34f6 e634d002e636       	+INC32 a5			; the (
   356                          @l:
   357  34fc 205038             	jsr eval
   358  34ff 18a5386980008520...	+LEAD D_VA, a0
   359  350e 20f470             	jsr toint
   360  3511 a5000502           	+TST32 d0
   361  3515 d00e               	bne @bs
   362  3517 a506               	lda d1+2
   363  3519 c90001             	cmp #$0100
   364  351c b007               	bcs @bs
   365  351e a347               	lda 3+68,s
   366  3520 c90800             	cmp #8
   367  3523 9006               	bcc @k
   368                          @bs:
   369  3525 a90a004ccf1a       	+ERROR E_BS
   370                          @k:
   371  352b 208335             	jsr xp_blk
   372  352e a347               	lda 3+68,s
   373  3530 0a                 	asl
   374  3531 0a                 	asl
   375  3532 a8                 	tay
   376  3533 a504               	lda d1
   377  3535 9740               	sta [t0],y
   378  3537 c8                 	iny
   379  3538 c8                 	iny
   380  3539 a506               	lda d1+2
   381  353b 9740               	sta [t0],y
   382  353d a347               	lda 3+68,s
   383  353f 1a                 	inc
   384  3540 8347               	sta 3+68,s
   385  3542 206f0e             	jsr peek
   386  3545 e634d002e636       	+INC32 a5
   387  354b a500               	lda d0
   388  354d 29ff00             	and #$00ff
   389  3550 c92c00             	cmp #','
   390  3553 f0a7               	beq @l
   391  3555 c92900             	cmp #')'
   392  3558 d023               	bne @sn
   393  355a a323               	lda 3+32,s
   394  355c a05e009738         	+STD D_NAMELEN
   395  3561 a325               	lda 3+34,s
   396  3563 851c               	sta d7
   397  3565 208335             	jsr xp_blk
   398  3568 a02400             	ldy #36
   399                          @rs:
   400  356b b740               	lda [t0],y
   401  356d 9744               	sta [t1],y
   402  356f c8                 	iny
   403  3570 c8                 	iny
   404  3571 c04400             	cpy #68
   405  3574 d0f5               	bne @rs
   406  3576 a347               	lda 3+68,s
   407  3578 8518               	sta d6
   408  357a 641a               	stz d6+2
   409  357c 60                 	rts
   410                          @sn:
   411  357d a900004ccf1a       	+ERROR E_SN
   412                          
   413                          ; (called by subscripts only) t0 = subscripts' block on the stack, t1 = A6+D_NAME-36
   414                          xp_blk:
   415  3583 3b                 	tsc
   416  3584 18                 	clc
   417  3585 690500             	adc #5
   418  3588 8540               	sta t0
   419  358a 6442               	stz t0+2
   420  358c 18a538693c008544...	+LEAD D_NAME-36, t1
   421  359b 60                 	rts
   422                          
   423                          ; D0 = D0 * D1 (the low 32 bits). keeps the other registers
   424                          xp_mullo:
   425  359c a5008560a5028562   	+MOV32 d0, rt_x
   426  35a4 a5048564a5068566   	+MOV32 d1, rt_y
   427  35ac 20f600             	jsr rt_mulu32
   428  35af a5688500a56a8502   	+MOV32 rt_r, d0
   429  35b7 60                 	rts
   430                          
   431                          ; an assignment target at A5 (variable or array element) -> A1 data, D7 kind
   432                          target:
   433  35b8 20cb31             	jsr getname
   434  35bb a734               	lda [a5]
   435  35bd 29ff00             	and #$00ff
   436  35c0 c92800             	cmp #'('
   437  35c3 f003               	beq @a
   438  35c5 4c7b33             	jmp scalar
   439                          @a:
   440  35c8 a90100             	lda #1				; make the array if it isn't there
   441  35cb 8514               	sta d5
   442  35cd 6416               	stz d5+2
   443                          	; fall into arrayref
   444                          
   445                          ; an array element: D_NAME, kind D7, A5 at the (. The array has to have been made with
   446                          ; DIM (D5 isn't used any more)
   447                          ; -> A1 element, D7 kind
   448                          arrayref:
   449  35cf a514               	lda d5
   450  35d1 48                 	pha
   451  35d2 3b                 	tsc
   452  35d3 38                 	sec
   453  35d4 e94800             	sbc #SUBBLK
   454  35d7 1b                 	tcs
   455  35d8 20d534             	jsr subscripts
   456  35db a349               	lda SUBBLK+1,s
   457  35dd 8514               	sta d5
   458  35df a51c               	lda d7
   459  35e1 098000             	ora #$80
   460  35e4 851c               	sta d7
   461  35e6 20a832             	jsr findvar
   462  35e9 d006               	bne @have
   463  35eb a91a004ccf1a       	+ERROR E_AN			; no DIM for it
   464                          @have:
   465  35f1 205633             	jsr vardata			; A1 = ndims.w, counts
   466  35f4 a724               	lda [a1]
   467  35f6 c518               	cmp d6
   468  35f8 f006               	beq @nd
   469                          @bs:
   470  35fa a90a004ccf1a       	+ERROR E_BS
   471                          @nd:
   472  3600 18a5246902008524...	+ADDI32 2, a1
   473                          	; offset = ((i0 * c1 + i1) * c2 + i2) ...
   474  360f 64006402           	+CLR32 d0
   475  3613 3b                 	tsc
   476  3614 1a                 	inc
   477  3615 8548               	sta t2				; the indexes
   478  3617 644a               	stz t2+2
   479  3619 644c               	stz t3
   480                          @o:
   481  361b a724               	lda [a1]			; count
   482  361d 8504               	sta d1
   483  361f a00200             	ldy #2
   484  3622 b724               	lda [a1],y
   485  3624 8506               	sta d1+2
   486  3626 18a5246904008524...	+ADDI32 4, a1
   487  3635 a44c               	ldy t3				; index
   488  3637 b748               	lda [t2],y
   489  3639 8508               	sta d2
   490  363b c8                 	iny
   491  363c c8                 	iny
   492  363d b748               	lda [t2],y
   493  363f 850a               	sta d2+2
   494  3641 a50ac506d004a508...	+CMP32 d1, d2
   495  364b b0ad               	bcs @bs
   496  364d 209c35             	jsr xp_mullo
   497  3650 18a50065088500a5...	+ADD32 d2, d0
   498  365d a54c               	lda t3
   499  365f 18                 	clc
   500  3660 690400             	adc #4
   501  3663 854c               	sta t3
   502  3665 4a                 	lsr
   503  3666 4a                 	lsr
   504  3667 c518               	cmp d6
   505  3669 d0b0               	bne @o
   506  366b a51c               	lda d7
   507  366d 297f00             	and #$007f
   508  3670 851c               	sta d7
   509  3672 aa                 	tax
   510  3673 bd7633             	lda ksize,x
   511  3676 29ff00             	and #$00ff
   512  3679 8504               	sta d1
   513  367b 6406               	stz d1+2
   514  367d 209c35             	jsr xp_mullo
   515  3680 18a52465008524a5...	+ADD32 d0, a1
   516  368d 3b                 	tsc
   517  368e 18                 	clc
   518  368f 694a00             	adc #SUBBLK+2
   519  3692 1b                 	tcs
   520  3693 60                 	rts
   521                          
   522                          ; make array D_NAME of kind D7 (bit 7 set or not) with D6 dimensions, counts at A2
   523                          makearray:
   524  3694 a51c               	lda d7
   525  3696 098000             	ora #$80
   526  3699 851c               	sta d7
   527  369b a90100             	lda #1				; elements
   528  369e 8510               	sta d4
   529  36a0 6412               	stz d4+2
   530  36a2 644c               	stz t3
   531                          @t:
   532  36a4 a44c               	ldy t3
   533  36a6 b728               	lda [a2],y
   534  36a8 8564               	sta rt_y
   535  36aa c8                 	iny
   536  36ab c8                 	iny
   537  36ac b728               	lda [a2],y
   538  36ae 8566               	sta rt_y+2
   539  36b0 0564               	ora rt_y
   540  36b2 f018               	beq @fc
   541  36b4 a5108560a5128562   	+MOV32 d4, rt_x
   542  36bc 20f600             	jsr rt_mulu32
   543  36bf a56c               	lda rt_r+4
   544  36c1 056e               	ora rt_r+6
   545  36c3 d007               	bne @fc
   546  36c5 a56a               	lda rt_r+2
   547  36c7 c90001             	cmp #$0100
   548  36ca 9006               	bcc @k
   549                          @fc:
   550  36cc a906004ccf1a       	+ERROR E_FC
   551                          @k:
   552  36d2 a5688510a56a8512   	+MOV32 rt_r, d4
   553  36da a54c               	lda t3
   554  36dc 18                 	clc
   555  36dd 690400             	adc #4
   556  36e0 854c               	sta t3
   557  36e2 4a                 	lsr
   558  36e3 4a                 	lsr
   559  36e4 c518               	cmp d6
   560  36e6 d0bc               	bne @t
   561  36e8 a51c               	lda d7
   562  36ea 297f00             	and #$007f
   563  36ed aa                 	tax
   564  36ee bd7633             	lda ksize,x
   565  36f1 29ff00             	and #$00ff
   566  36f4 8504               	sta d1
   567  36f6 6406               	stz d1+2
   568  36f8 a5108500a5128502   	+MOV32 d4, d0
   569  3700 209c35             	jsr xp_mullo			; bytes of elements
   570  3703 d41ad418           	+PUSH32 d6
   571  3707 d42ad428           	+PUSH32 a2
   572  370b a518               	lda d6
   573  370d 0a                 	asl
   574  370e 0a                 	asl
   575  370f 1a                 	inc
   576  3710 1a                 	inc
   577  3711 18                 	clc
   578  3712 6500               	adc d0
   579  3714 8518               	sta d6				; data size
   580  3716 a502               	lda d0+2
   581  3718 690000             	adc #0
   582  371b 851a               	sta d6+2
   583  371d 209333             	jsr newvar
   584  3720 68852868852a       	+POP32 a2
   585  3726 68851868851a       	+POP32 d6
   586  372c a518               	lda d6
   587  372e 8724               	sta [a1]
   588  3730 18a5246902008524...	+ADDI32 2, a1
   589  373f a518               	lda d6
   590  3741 0a                 	asl
   591  3742 0a                 	asl
   592  3743 854c               	sta t3
   593  3745 a00000             	ldy #0
   594                          @c:
   595  3748 b728               	lda [a2],y
   596  374a 9724               	sta [a1],y
   597  374c c8                 	iny
   598  374d c8                 	iny
   599  374e c44c               	cpy t3
   600  3750 d0f6               	bne @c
   601  3752 60                 	rts
   602                          
   603                          ; store VA in the variable at A1 of kind D7
   604                          assign:
   605  3753 a51c               	lda d7
   606  3755 c90400             	cmp #K_STR
   607  3758 f079               	beq @str
   608  375a a08000b738         	+LDD D_VA
   609  375f c90300             	cmp #T_STR
   610  3762 f07c               	beq @tm
   611  3764 18a5386980008520...	+LEAD D_VA, a0
   612  3773 a51c               	lda d7
   613  3775 c90300             	cmp #K_FLT
   614  3778 f03a               	beq @flt
   615  377a d426d424           	+PUSH32 a1
   616  377e d41ed41c           	+PUSH32 d7
   617  3782 20f470             	jsr toint
   618  3785 68851c68851e       	+POP32 d7
   619  378b 688524688526       	+POP32 a1
   620  3791 a00000             	ldy #0
   621  3794 a51c               	lda d7
   622  3796 c90100             	cmp #K_INT
   623  3799 f00e               	beq @i32
   624  379b a500               	lda d0
   625  379d 8724               	sta [a1]
   626  379f a00200             	ldy #2
   627  37a2 a502               	lda d0+2
   628  37a4 9724               	sta [a1],y
   629  37a6 a00400             	ldy #4
   630                          @i32:
   631  37a9 a504               	lda d1
   632  37ab 9724               	sta [a1],y
   633  37ad c8                 	iny
   634  37ae c8                 	iny
   635  37af a506               	lda d1+2
   636  37b1 9724               	sta [a1],y
   637  37b3 60                 	rts
   638                          @flt:
   639  37b4 d426d424           	+PUSH32 a1
   640  37b8 204c71             	jsr toflt
   641  37bb 68852c68852e       	+POP32 a3
   642  37c1 18a5386984008520...	+LEAD D_VA+4, a0
   643  37d0 4c2470             	jmp fcopy
   644                          @str:
   645  37d3 a08000b738         	+LDD D_VA
   646  37d8 c90300             	cmp #T_STR
   647  37db d003               	bne @tm
   648  37dd 4cf378             	jmp strassign
   649                          @tm:
   650  37e0 a903004ccf1a       	+ERROR E_TM
   651                          
   652                          ; load the variable at A1 of kind D7 into VA
   653                          loadvar:
   654  37e6 18a5386980008520...	+LEAD D_VA, a0
   655  37f5 a51c               	lda d7
   656  37f7 c90100             	cmp #K_INT
   657  37fa f039               	beq @i32
   658  37fc a20800             	ldx #8
   659  37ff a00100             	ldy #T_INT
   660  3802 c90400             	cmp #K_STR
   661  3805 d003               	bne @nf
   662  3807 a00300             	ldy #T_STR
   663                          @nf:
   664  380a c90300             	cmp #K_FLT
   665  380d d006               	bne @cp
   666  380f a00200             	ldy #T_FLT
   667  3812 a20a00             	ldx #10
   668                          @cp:
   669  3815 98                 	tya
   670  3816 8720               	sta [a0]			; the type
   671  3818 18a5386984008540...	+LEAD D_VA+4, t0
   672  3827 a00000             	ldy #0
   673                          @l:
   674  382a b724               	lda [a1],y
   675  382c 9740               	sta [t0],y
   676  382e c8                 	iny
   677  382f c8                 	iny
   678  3830 ca                 	dex
   679  3831 ca                 	dex
   680  3832 d0f6               	bne @l
   681  3834 60                 	rts
   682                          @i32:
   683  3835 a724               	lda [a1]
   684  3837 8504               	sta d1
   685  3839 a00200             	ldy #2
   686  383c b724               	lda [a1],y
   687  383e 8506               	sta d1+2
   688  3840 a20000             	ldx #0
   689  3843 c90080             	cmp #$8000
   690  3846 9001               	bcc @p
   691  3848 ca                 	dex
   692                          @p:
   693  3849 8600               	stx d0
   694  384b 8602               	stx d0+2
   695  384d 4cc17c             	jmp setint
   696                          
   697                          ; ---------------------------------------------------------------- expressions
   698                          
   699                          ; evaluate the expression at A5 into VA
   700                          eval:
   701  3850 3b                 	tsc
   702  3851 c90020             	cmp #STKLIMIT
   703  3854 b006               	bcs ex_xor
   704  3856 a90e004ccf1a       	+ERROR E_ST
   705                          
   706                          ex_xor:
   707  385c a20000             	ldx #xp_dxor-xp_d
   708  385f 8021               	bra xp_level
   709                          ex_or:
   710  3861 a20800             	ldx #xp_dor-xp_d
   711  3864 801c               	bra xp_level
   712                          ex_and:
   713  3866 a21000             	ldx #xp_dand-xp_d
   714  3869 8017               	bra xp_level
   715                          ex_add:
   716  386b a21800             	ldx #xp_dadd-xp_d
   717  386e 8012               	bra xp_level
   718                          ex_mod:
   719  3870 a22000             	ldx #xp_dmod-xp_d
   720  3873 800d               	bra xp_level
   721                          ex_idiv:
   722  3875 a22800             	ldx #xp_didiv-xp_d
   723  3878 8008               	bra xp_level
   724                          ex_mul:
   725  387a a23000             	ldx #xp_dmul-xp_d
   726  387d 8003               	bra xp_level
   727                          ex_pow:
   728  387f a23800             	ldx #xp_dpow-xp_d
   729                          	; fall into xp_level
   730                          
   731                          ; a level of binary operators: X = its descriptor in xp_d. left operand, then while one of
   732                          ; the level's operators follows: push VA, the right operand, VA = VB op VA
   733                          xp_level:
   734  3882 da                 	phx
   735  3883 fce538             	jsr (xp_d,x)
   736                          @l:
   737  3886 206f0e             	jsr peek
   738  3889 a301               	lda 1,s
   739  388b aa                 	tax
   740  388c a500               	lda d0
   741  388e 29ff00             	and #$00ff
   742  3891 8540               	sta t0
   743  3893 bde938             	lda xp_d+4,x
   744  3896 29ff00             	and #$00ff
   745  3899 c540               	cmp t0
   746  389b f00f               	beq @o1
   747  389d bdeb38             	lda xp_d+6,x
   748  38a0 29ff00             	and #$00ff
   749  38a3 c540               	cmp t0
   750  38a5 d03c               	bne @r
   751  38a7 bdec38             	lda xp_d+7,x
   752  38aa 8003               	bra @o
   753                          @o1:
   754  38ac bdea38             	lda xp_d+5,x
   755                          @o:
   756  38af 29ff00             	and #$00ff
   757  38b2 48                 	pha				; the operator
   758  38b3 e634d002e636       	+INC32 a5
   759  38b9 a08e00b738488888...	+PUSHVA
   760  38c6 a313               	lda 16+2+1,s			; the level (under VA and the operator)
   761  38c8 aa                 	tax
   762  38c9 fce738             	jsr (xp_d+2,x)
   763  38cc a09000689738c8c8...	+POPVB
   764  38d9 68                 	pla
   765  38da 8500               	sta d0
   766  38dc 6402               	stz d0+2
   767  38de 202f3c             	jsr binop
   768  38e1 80a3               	bra @l
   769                          @r:
   770  38e3 fa                 	plx
   771  38e4 60                 	rts
   772                          
   773                          ; the levels: left operand, right operand, then two operator characters with their
   774                          ; OP_ codes (the same one twice when the level has one operator)
   775                          xp_d:
   776                          xp_dxor:
   777  38e5 61386138           	!word ex_or, ex_or
   778  38e9 c60ac60a           	!byte TK_XOR, OP_XOR, TK_XOR, OP_XOR
   779                          xp_dor:
   780  38ed 66386638           	!word ex_and, ex_and
   781  38f1 c509c509           	!byte TK_OR, OP_OR, TK_OR, OP_OR
   782                          xp_dand:
   783  38f5 25392539           	!word ex_not, ex_not
   784  38f9 c408c408           	!byte TK_AND, OP_AND, TK_AND, OP_AND
   785                          xp_dadd:
   786  38fd 70387038           	!word ex_mod, ex_mod
   787  3901 2b012d02           	!byte '+', OP_ADD, '-', OP_SUB
   788                          xp_dmod:
   789  3905 75387538           	!word ex_idiv, ex_idiv
   790  3909 c806c806           	!byte TK_MOD, OP_MOD, TK_MOD, OP_MOD
   791                          xp_didiv:
   792  390d 7a387a38           	!word ex_mul, ex_mul
   793  3911 5c055c05           	!byte 92, OP_IDIV, 92, OP_IDIV	; backslash
   794                          xp_dmul:
   795  3915 df39df39           	!word ex_neg, ex_neg
   796  3919 2a032f04           	!byte '*', OP_MUL, '/', OP_DIV
   797                          xp_dpow:
   798  391d 673ae439           	!word primary, powarg		; the right side of ^ can have a sign (2^-1)
   799  3921 5e075e07           	!byte '^', OP_POW, '^', OP_POW
   800                          
   801                          ex_not:
   802  3925 206f0e             	jsr peek
   803  3928 a500               	lda d0
   804  392a 29ff00             	and #$00ff
   805  392d c9c700             	cmp #TK_NOT
   806  3930 d03a               	bne ex_rel
   807  3932 e634d002e636       	+INC32 a5
   808  3938 202539             	jsr ex_not
   809  393b 18a5386980008520...	+LEAD D_VA, a0
   810  394a 20f470             	jsr toint
   811  394d a50049ffff8500a5...	+NOT32 d0
   812  395b a50449ffff8504a5...	+NOT32 d1
   813  3969 4cc17c             	jmp setint
   814                          
   815                          ex_rel:
   816  396c 206b38             	jsr ex_add
   817                          @l:
   818  396f 206f0e             	jsr peek
   819  3972 a20000             	ldx #0				; mask
   820  3975 a500               	lda d0
   821                          @o:
   822  3977 29ff00             	and #$00ff
   823  397a c93d00             	cmp #'='
   824  397d d006               	bne @lt
   825  397f 8a                 	txa
   826  3980 090100             	ora #1
   827  3983 8014               	bra @n
   828                          @lt:
   829  3985 c93c00             	cmp #'<'
   830  3988 d006               	bne @gt
   831  398a 8a                 	txa
   832  398b 090200             	ora #2
   833  398e 8009               	bra @n
   834                          @gt:
   835  3990 c93e00             	cmp #'>'
   836  3993 d00f               	bne @e
   837  3995 8a                 	txa
   838  3996 090400             	ora #4
   839                          @n:
   840  3999 aa                 	tax
   841  399a e634d002e636       	+INC32 a5
   842  39a0 a734               	lda [a5]
   843  39a2 80d3               	bra @o
   844                          @e:
   845  39a4 8a                 	txa
   846  39a5 f031               	beq @r
   847  39a7 c90700             	cmp #7				; <=> isn't an operator
   848  39aa f02d               	beq @sn
   849  39ac 48                 	pha
   850  39ad a08e00b738488888...	+PUSHVA
   851  39ba 206b38             	jsr ex_add
   852  39bd a09000689738c8c8...	+POPVB
   853  39ca 68                 	pla
   854  39cb 18                 	clc
   855  39cc 691000             	adc #OP_REL
   856  39cf 8500               	sta d0
   857  39d1 6402               	stz d0+2
   858  39d3 202f3c             	jsr binop
   859  39d6 8097               	bra @l
   860                          @r:
   861  39d8 60                 	rts
   862                          @sn:
   863  39d9 a900004ccf1a       	+ERROR E_SN
   864                          
   865                          ; unary minus binds less tightly than ^ (-2^2 is -4)
   866                          ex_neg:
   867  39df a27f38             	ldx #ex_pow
   868  39e2 8003               	bra xp_sign
   869                          powarg:					; the right side of ^ can have a sign (2^-1)
   870  39e4 a2673a             	ldx #primary
   871                          	; fall into xp_sign
   872                          
   873                          ; signs, then the operand: X = the routine for the operand without a sign
   874                          xp_sign:
   875  39e7 ca                 	dex
   876  39e8 da                 	phx				; rts goes to it
   877                          @l:
   878  39e9 206f0e             	jsr peek
   879  39ec a500               	lda d0
   880  39ee 29ff00             	and #$00ff
   881  39f1 c92b00             	cmp #'+'
   882  39f4 d008               	bne @m
   883  39f6 e634d002e636       	+INC32 a5
   884  39fc 80eb               	bra @l
   885                          @m:
   886  39fe c92d00             	cmp #'-'
   887  3a01 f001               	beq @n
   888  3a03 60                 	rts				; to the routine
   889                          @n:
   890  3a04 e634d002e636       	+INC32 a5
   891  3a0a a301               	lda 1,s
   892  3a0c aa                 	tax
   893  3a0d e8                 	inx
   894  3a0e 20e739             	jsr xp_sign
   895  3a11 68                 	pla
   896                          	; fall into negva
   897                          
   898                          ; VA = -VA
   899                          negva:
   900  3a12 a08000b738         	+LDD D_VA
   901  3a17 c90100             	cmp #T_INT
   902  3a1a d032               	bne @f
   903  3a1c 18a5386980008520...	+LEAD D_VA, a0
   904  3a2b 20f470             	jsr toint
   905  3a2e 38                 	sec
   906  3a2f a90000             	lda #0
   907  3a32 e504               	sbc d1
   908  3a34 8504               	sta d1
   909  3a36 a90000             	lda #0
   910  3a39 e506               	sbc d1+2
   911  3a3b 8506               	sta d1+2
   912  3a3d a90000             	lda #0
   913  3a40 e500               	sbc d0
   914  3a42 8500               	sta d0
   915  3a44 a90000             	lda #0
   916  3a47 e502               	sbc d0+2
   917  3a49 8502               	sta d0+2
   918  3a4b 4cc17c             	jmp setint
   919                          @f:
   920  3a4e c90200             	cmp #T_FLT
   921  3a51 d00e               	bne @tm
   922  3a53 a08d00             	ldy #D_VA+13			; the sign is the top bit of the last byte
   923  3a56 e220               	+A8
   924  3a58 b738               	lda [a6],y
   925  3a5a 4980               	eor #$80
   926  3a5c 9738               	sta [a6],y
   927  3a5e c220               	+A16
   928  3a60 60                 	rts
   929                          @tm:
   930  3a61 a903004ccf1a       	+ERROR E_TM
   931                          
   932                          primary:
   933  3a67 3b                 	tsc
   934  3a68 c90020             	cmp #STKLIMIT
   935  3a6b 9029               	bcc @st
   936  3a6d 206f0e             	jsr peek
   937  3a70 a500               	lda d0
   938  3a72 29ff00             	and #$00ff
   939  3a75 205c32             	jsr xp_digit
   940  3a78 9028               	bcc @num
   941  3a7a c92e00             	cmp #'.'
   942  3a7d f023               	beq @num
   943  3a7f c92600             	cmp #'&'
   944  3a82 f01e               	beq @num
   945  3a84 c92200             	cmp #34
   946  3a87 f031               	beq @str
   947  3a89 c92800             	cmp #'('
   948  3a8c f067               	beq @par
   949  3a8e 204f32             	jsr xp_alpha
   950  3a91 9073               	bcc @var
   951  3a93 4c3a3b             	jmp xp_ptok
   952                          @st:
   953  3a96 a90e004ccf1a       	+ERROR E_ST
   954                          @sn:
   955  3a9c a900004ccf1a       	+ERROR E_SN
   956                          @num:
   957  3aa2 a5348520a5368522   	+MOV32 a5, a0
   958  3aaa 20f774             	jsr parsenum
   959  3aad a500               	lda d0
   960  3aaf 30eb               	bmi @sn				; D0 = -1: not a number
   961  3ab1 a5208534a5228536   	+MOV32 a0, a5
   962  3ab9 60                 	rts
   963                          @str:
   964  3aba e634d002e636       	+INC32 a5
   965  3ac0 a5348500a5368502   	+MOV32 a5, d0			; the pointer
   966  3ac8 a00000             	ldy #0
   967                          @sl:
   968  3acb b734               	lda [a5],y
   969  3acd 29ff00             	and #$00ff
   970  3ad0 f00c               	beq @se
   971  3ad2 c8                 	iny
   972  3ad3 c92200             	cmp #34
   973  3ad6 d0f3               	bne @sl
   974  3ad8 88                 	dey				; the closing quote isn't part of it
   975  3ad9 8404               	sty d1
   976  3adb c8                 	iny
   977  3adc 8002               	bra @sz
   978                          @se:
   979  3ade 8404               	sty d1
   980                          @sz:
   981  3ae0 6406               	stz d1+2
   982  3ae2 98                 	tya
   983  3ae3 18                 	clc
   984  3ae4 6534               	adc a5
   985  3ae6 8534               	sta a5
   986  3ae8 a536               	lda a5+2
   987  3aea 690000             	adc #0
   988  3aed 8536               	sta a5+2
   989  3aef a90300             	lda #T_STR
   990  3af2 4cae3b             	jmp xp_setv
   991                          @par:
   992  3af5 e634d002e636       	+INC32 a5
   993  3afb 205038             	jsr eval
   994  3afe a92900             	lda #')'
   995  3b01 8500               	sta d0
   996  3b03 4c800e             	jmp expect
   997                          @var:
   998  3b06 20cb31             	jsr getname
   999  3b09 a734               	lda [a5]
  1000  3b0b 29ff00             	and #$00ff
  1001  3b0e c92800             	cmp #'('
  1002  3b11 d00a               	bne @scalar
  1003  3b13 6414               	stz d5
  1004  3b15 6416               	stz d5+2
  1005  3b17 20cf35             	jsr arrayref
  1006  3b1a 4ce637             	jmp loadvar
  1007                          @scalar:
  1008  3b1d 20a832             	jsr findvar
  1009  3b20 f006               	beq @zero
  1010  3b22 205633             	jsr vardata
  1011  3b25 4ce637             	jmp loadvar
  1012                          @zero:
  1013  3b28 18a53869b0008524...	+LEAD D_VZERO, a1		; a variable that doesn't exist yet reads as 0 or ""
  1014  3b37 4ce637             	jmp loadvar
  1015                          
  1016                          ; primary: a token (a function, CALL, LOMEM, HIMEM, FN, a two byte token)
  1017                          xp_ptok:
  1018  3b3a c9cd00             	cmp #TK_FIRSTFN
  1019  3b3d 9013               	bcc @kw
  1020  3b3f c9f700             	cmp #TK_LASTFN+1
  1021  3b42 b03a               	bcs @ext
  1022  3b44 e634d002e636       	+INC32 a5
  1023  3b4a e9cc00             	sbc #TK_FIRSTFN-1		; carry is clear
  1024  3b4d 0a                 	asl
  1025  3b4e aa                 	tax
  1026  3b4f 7cdb3b             	jmp (fntab,x)
  1027                          @kw:
  1028  3b52 e634d002e636       	+INC32 a5
  1029  3b58 c9a400             	cmp #TK_CALL
  1030  3b5b d003               	bne @k1
  1031  3b5d 4c4982             	jmp fn_call
  1032                          @k1:
  1033  3b60 c9ad00             	cmp #TK_LOMEM
  1034  3b63 d003               	bne @k2
  1035  3b65 4c2982             	jmp fn_lomem
  1036                          @k2:
  1037  3b68 c9ae00             	cmp #TK_HIMEM
  1038  3b6b d003               	bne @k3
  1039  3b6d 4c3482             	jmp fn_himem
  1040                          @k3:
  1041  3b70 c9cc00             	cmp #TK_FN
  1042  3b73 d003               	bne @sn
  1043  3b75 4c424f             	jmp fn_user
  1044                          @sn:
  1045  3b78 a900004ccf1a       	+ERROR E_SN
  1046                          ; a two byte token in an expression
  1047                          @ext:
  1048  3b7e c9ff00             	cmp #TK_EXT
  1049  3b81 d0f5               	bne @sn
  1050  3b83 e634d002e636       	+INC32 a5
  1051  3b89 a734               	lda [a5]
  1052  3b8b 29ff00             	and #$00ff
  1053  3b8e e634d002e636       	+INC32 a5
  1054  3b94 c91300             	cmp #TX_TEXTWIDTH
  1055  3b97 d003               	bne @x1
  1056  3b99 4cc46f             	jmp fn_textwidth
  1057                          @x1:
  1058  3b9c c90200             	cmp #TX_FIRSTFN
  1059  3b9f 90d7               	bcc @sn
  1060  3ba1 c90c00             	cmp #TX_LASTFN+1
  1061  3ba4 b0d2               	bcs @sn
  1062  3ba6 e90100             	sbc #TX_FIRSTFN-1		; carry is clear
  1063  3ba9 0a                 	asl
  1064  3baa aa                 	tax
  1065  3bab 7cc73b             	jmp (fntab2,x)
  1066                          
  1067                          
  1068                          ; VA = type A, data D0:D1 (8 bytes)
  1069                          xp_setv:
  1070  3bae a08000             	ldy #D_VA
  1071  3bb1 9738               	sta [a6],y
  1072  3bb3 a20000             	ldx #0
  1073  3bb6 a08400             	ldy #D_VA+4
  1074                          @l:
  1075  3bb9 b500               	lda d0,x
  1076  3bbb 9738               	sta [a6],y
  1077  3bbd c8                 	iny
  1078  3bbe c8                 	iny
  1079  3bbf e8                 	inx
  1080  3bc0 e8                 	inx
  1081  3bc1 e00800             	cpx #8
  1082  3bc4 d0f3               	bne @l
  1083  3bc6 60                 	rts
  1084                          
  1085                          fntab2:
  1086  3bc7 1a808c7f9a7fa17f...	!word fn_time,fn_tyear,fn_tmonth,fn_tdom,fn_tdow,fn_thour,fn_tminute,fn_tsecond
  1087  3bd7 937fc47f           	!word fn_tms,fn_tepoch
  1088                          
  1089                          fntab:
  1090  3bdb d17d167e697e737e...	!word fn_sgn,fn_int,fn_fix,fn_abs,fn_sqr,fn_rnd,fn_log,fn_log
  1091  3beb b67ec17ec97ed17e...	!word fn_log10,fn_exp,fn_sin,fn_cos,fn_tan,fn_atn,fn_asn,fn_acs
  1092  3bfb f37e0781ea810282...	!word fn_pi,fn_root,fn_peek,fn_fre,fn_len,fn_asc,fn_val,fn_chr
  1093  3c0b 3383cf83de830a84...	!word fn_str,fn_left,fn_right,fn_mid,fn_hex,fn_dec,fn_instr
  1094  3c19 f98669877b878087...	!word fn_string,fn_space,fn_ucase,fn_lcase,fn_inkey,fn_pos,fn_cint,fn_err,fn_erl,fn_rndbyte,fn_irnd
  1095                          
  1096                          ; ---------------------------------------------------------------- operators
  1097                          
  1098                          ; VA = VB op VA, D0 = the operator (D7 = it too, as on the 68000). The operator stays on
  1099                          ; the stack (3,s in xp_bop) so no callee has to keep D7
  1100                          binop:
  1101  3c2f a500               	lda d0
  1102  3c31 851c               	sta d7
  1103  3c33 641e               	stz d7+2
  1104  3c35 48                 	pha
  1105  3c36 203b3c             	jsr xp_bop
  1106  3c39 68                 	pla
  1107  3c3a 60                 	rts
  1108                          
  1109                          xp_bop:
  1110  3c3b a08000b738         	+LDD D_VA
  1111  3c40 aa                 	tax
  1112  3c41 a09000b738         	+LDD D_VB
  1113  3c46 c90300             	cmp #T_STR
  1114  3c49 d003               	bne @ns
  1115  3c4b 4c853d             	jmp @str
  1116                          @ns:
  1117  3c4e e00300             	cpx #T_STR
  1118  3c51 d003               	bne @nt
  1119  3c53 4ca53d             	jmp @tm
  1120                          @nt:
  1121  3c56 8544               	sta t1				; VB's type
  1122  3c58 8640               	stx t0				; VA's
  1123  3c5a a303               	lda 3,s
  1124  3c5c c91000             	cmp #OP_REL
  1125  3c5f b00e               	bcs @mixed
  1126  3c61 aa                 	tax
  1127  3c62 bdbe3d             	lda xp_cls-1,x
  1128  3c65 29ff00             	and #$00ff
  1129  3c68 f005               	beq @mixed
  1130  3c6a 4a                 	lsr
  1131  3c6b b06d               	bcs @float
  1132  3c6d 800e               	bra @int
  1133                          @mixed:
  1134  3c6f a540               	lda t0				; + - * and comparisons: integers if both are
  1135  3c71 c90100             	cmp #T_INT
  1136  3c74 d064               	bne @float
  1137  3c76 a544               	lda t1
  1138  3c78 c90100             	cmp #T_INT
  1139  3c7b d05d               	bne @float
  1140                          @int:
  1141  3c7d 18a5386990008520...	+LEAD D_VB, a0
  1142  3c8c 20f470             	jsr toint
  1143  3c8f d402d400           	+PUSH32 d0
  1144  3c93 d406d404           	+PUSH32 d1
  1145  3c97 18a5386980008520...	+LEAD D_VA, a0
  1146  3ca6 20f470             	jsr toint
  1147  3ca9 a5008508a502850a   	+MOV32 d0, d2
  1148  3cb1 a504850ca506850e   	+MOV32 d1, d3
  1149  3cb9 688504688506       	+POP32 d1
  1150  3cbf 688500688502       	+POP32 d0
  1151                          	; D0:D1 = left, D2:D3 = right
  1152  3cc5 a303               	lda 3,s
  1153  3cc7 c91000             	cmp #OP_REL
  1154  3cca b008               	bcs @icmp
  1155  3ccc 0a                 	asl
  1156  3ccd aa                 	tax
  1157  3cce fcce3d             	jsr (xp_it-2,x)
  1158  3cd1 4cc17c             	jmp setint
  1159                          @icmp:
  1160  3cd4 208f71             	jsr cmp64
  1161  3cd7 829300             	brl @relres
  1162                          @float:
  1163  3cda 18a5386990008520...	+LEAD D_VB, a0
  1164  3ce9 204c71             	jsr toflt
  1165  3cec 18a5386980008520...	+LEAD D_VA, a0
  1166  3cfb 204c71             	jsr toflt
  1167  3cfe a09400             	ldy #D_VB+4
  1168  3d01 a20000             	ldx #0
  1169  3d04 20ab3d             	jsr xp_tofp
  1170  3d07 a08400             	ldy #D_VA+4
  1171  3d0a a21000             	ldx #FPARG-FPACC
  1172  3d0d 20ab3d             	jsr xp_tofp
  1173  3d10 a303               	lda 3,s
  1174  3d12 c91000             	cmp #OP_REL
  1175  3d15 b043               	bcs @fcmp
  1176  3d17 aa                 	tax
  1177  3d18 bdc83d             	lda xp_ft-1,x
  1178  3d1b 29ff00             	and #$00ff
  1179  3d1e aa                 	tax
  1180  3d1f e220               	+A8
  1181  3d21 a920               	lda #X
  1182  3d23 9f00fc1b           	sta IO,x
  1183  3d27 c220               	+A16
  1184  3d29 a303               	lda 3,s
  1185  3d2b c90400             	cmp #OP_DIV
  1186  3d2e d009               	bne @fk
  1187  3d30 afbffc1b           	lda FPCOND
  1188  3d34 298000             	and #$0080
  1189  3d37 d066               	bne @dz
  1190                          @fk:
  1191  3d39 209670             	jsr fcheck
  1192  3d3c a20000             	ldx #0
  1193  3d3f a08400             	ldy #D_VA+4
  1194                          @fc:
  1195  3d42 bfe0fc1b           	lda FPACC,x
  1196  3d46 9738               	sta [a6],y
  1197  3d48 c8                 	iny
  1198  3d49 c8                 	iny
  1199  3d4a e8                 	inx
  1200  3d4b e8                 	inx
  1201  3d4c e00a00             	cpx #10
  1202  3d4f d0f1               	bne @fc
  1203  3d51 a90200             	lda #T_FLT
  1204  3d54 a080009738         	+STD D_VA
  1205  3d59 60                 	rts
  1206                          @fcmp:
  1207  3d5a e220               	+A8
  1208  3d5c a920               	lda #X
  1209  3d5e 8f4ffc1b           	sta FP_CMP
  1210  3d62 c220               	+A16
  1211  3d64 afbffc1b           	lda FPCOND
  1212  3d68 29ff00             	and #$00ff
  1213  3d6b 8510               	sta d4
  1214                          @relres:
  1215                          	; D4 = what was found (1 equal, 2 less, 4 greater); the operator wants op-OP_REL
  1216  3d6d a303               	lda 3,s
  1217  3d6f 38                 	sec
  1218  3d70 e91000             	sbc #OP_REL
  1219  3d73 2510               	and d4
  1220  3d75 f003               	beq @z
  1221  3d77 a9ffff             	lda #$ffff
  1222                          @z:
  1223  3d7a 8500               	sta d0
  1224  3d7c 8502               	sta d0+2
  1225  3d7e 8504               	sta d1
  1226  3d80 8506               	sta d1+2
  1227  3d82 4cc17c             	jmp setint
  1228                          @str:
  1229  3d85 e00300             	cpx #T_STR
  1230  3d88 d01b               	bne @tm
  1231  3d8a a303               	lda 3,s
  1232  3d8c c90100             	cmp #OP_ADD
  1233  3d8f d003               	bne @s1
  1234  3d91 4c2978             	jmp concat
  1235                          @s1:
  1236  3d94 c91000             	cmp #OP_REL
  1237  3d97 900c               	bcc @tm
  1238  3d99 20c571             	jsr strcmp
  1239  3d9c 82ceff             	brl @relres
  1240                          @dz:
  1241  3d9f a905004ccf1a       	+ERROR E_DZ
  1242                          @tm:
  1243  3da5 a903004ccf1a       	+ERROR E_TM
  1244                          
  1245                          ; 10 bytes from D_xx(A6) (Y) to FPACC+X (X = 0 or 16 for FPARG)
  1246                          xp_tofp:
  1247  3dab b738               	lda [a6],y
  1248  3dad 9fe0fc1b           	sta FPACC,x
  1249  3db1 c8                 	iny
  1250  3db2 c8                 	iny
  1251  3db3 e8                 	inx
  1252  3db4 e8                 	inx
  1253  3db5 8a                 	txa
  1254  3db6 290f00             	and #$000f
  1255  3db9 c90a00             	cmp #10
  1256  3dbc d0ed               	bne xp_tofp
  1257  3dbe 60                 	rts
  1258                          
  1259                          ; how each operator 1-10 is done: 0 integers if both are, 1 float, 2 integers
  1260                          xp_cls:
  1261  3dbf 0000000102020102...	!byte 0,0,0,1,2,2,1,2,2,2
  1262                          
  1263                          ; the FP command for + - * / and ^ (the low byte of its address)
  1264                          xp_ft:
  1265  3dc9 4445424300004e     	!byte <FP_ADD,<FP_SUB,<FP_MUL,<FP_DIV,0,0,<FP_POW
  1266                          
  1267                          ; integer operations: D0:D1 = D0:D1 op D2:D3
  1268                          xp_it:
  1269  3dd0 e43dfe3d64720000...	!word xp_iadd,xp_isub,mul64,0,divs64,xp_imod,0,xp_iand,xp_ior,xp_ixor
  1270                          
  1271                          xp_iadd:
  1272  3de4 18                 	clc
  1273  3de5 a504               	lda d1
  1274  3de7 650c               	adc d3
  1275  3de9 8504               	sta d1
  1276  3deb a506               	lda d1+2
  1277  3ded 650e               	adc d3+2
  1278  3def 8506               	sta d1+2
  1279  3df1 a500               	lda d0
  1280  3df3 6508               	adc d2
  1281  3df5 8500               	sta d0
  1282  3df7 a502               	lda d0+2
  1283  3df9 650a               	adc d2+2
  1284  3dfb 8502               	sta d0+2
  1285  3dfd 60                 	rts
  1286                          xp_isub:
  1287  3dfe 38                 	sec
  1288  3dff a504               	lda d1
  1289  3e01 e50c               	sbc d3
  1290  3e03 8504               	sta d1
  1291  3e05 a506               	lda d1+2
  1292  3e07 e50e               	sbc d3+2
  1293  3e09 8506               	sta d1+2
  1294  3e0b a500               	lda d0
  1295  3e0d e508               	sbc d2
  1296  3e0f 8500               	sta d0
  1297  3e11 a502               	lda d0+2
  1298  3e13 e50a               	sbc d2+2
  1299  3e15 8502               	sta d0+2
  1300  3e17 60                 	rts
  1301                          xp_imod:
  1302  3e18 20e872             	jsr divs64
  1303  3e1b a5088500a50a8502   	+MOV32 d2, d0
  1304  3e23 a50c8504a50e8506   	+MOV32 d3, d1
  1305  3e2b 60                 	rts
  1306                          xp_iand:
  1307  3e2c a20600             	ldx #6
  1308                          @l:
  1309  3e2f b500               	lda d0,x
  1310  3e31 3508               	and d2,x
  1311  3e33 9500               	sta d0,x
  1312  3e35 ca                 	dex
  1313  3e36 ca                 	dex
  1314  3e37 10f6               	bpl @l
  1315  3e39 60                 	rts
  1316                          xp_ior:
  1317  3e3a a20600             	ldx #6
  1318                          @l:
  1319  3e3d b500               	lda d0,x
  1320  3e3f 1508               	ora d2,x
  1321  3e41 9500               	sta d0,x
  1322  3e43 ca                 	dex
  1323  3e44 ca                 	dex
  1324  3e45 10f6               	bpl @l
  1325  3e47 60                 	rts
  1326                          xp_ixor:
  1327  3e48 a20600             	ldx #6
  1328                          @l:
  1329  3e4b b500               	lda d0,x
  1330  3e4d 5508               	eor d2,x
  1331  3e4f 9500               	sta d0,x
  1332  3e51 ca                 	dex
  1333  3e52 ca                 	dex
  1334  3e53 10f6               	bpl @l
  1335  3e55 60                 	rts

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
    65  3e56 a504               	lda d1
    66  3e58 48                 	pha
    67  3e59 a500               	lda d0
    68  3e5b 48                 	pha
    69  3e5c a90000             	lda #0
    70  3e5f a0e001             	ldy #D_GCNT
    71  3e62 9738               	sta [a6],y
    72  3e64 a92800             	lda #'('
    73  3e67 20a93e             	jsr gf_skip
    74  3e6a 48                 	pha				; S+1 parentheses?, S+3 fewest, S+5 most
    75                          @l:
    76  3e6b 20c33e             	jsr gf_int32
    77  3e6e a0e001             	ldy #D_GCNT
    78  3e71 b738               	lda [a6],y
    79  3e73 c305               	cmp 5,s
    80  3e75 b02c               	bcs @sn				; too many
    81  3e77 1a                 	inc
    82  3e78 9738               	sta [a6],y
    83  3e7a 3a                 	dec
    84  3e7b 0a                 	asl
    85  3e7c 0a                 	asl
    86  3e7d 69c001             	adc #D_GARG
    87  3e80 a8                 	tay
    88  3e81 20db3e             	jsr gf_std1
    89  3e84 a92c00             	lda #','
    90  3e87 20a93e             	jsr gf_skip
    91  3e8a d0df               	bne @l
    92  3e8c 68                 	pla
    93  3e8d f008               	beq @c
    94  3e8f a92900850020800e   	+EXPECT ')'
    95                          @c:
    96  3e97 a0e001             	ldy #D_GCNT
    97  3e9a b738               	lda [a6],y
    98  3e9c c301               	cmp 1,s
    99  3e9e fa                 	plx
   100  3e9f fa                 	plx
   101  3ea0 9001               	bcc @sn
   102  3ea2 60                 	rts
   103                          @sn:
   104  3ea3 a900004ccf1a       	+ERROR E_SN
   105                          
   106                          ; A = a character: if it's next (after spaces), take it and return A = 1 (Z clear),
   107                          ; otherwise A = 0 (Z set)
   108                          gf_skip:
   109  3ea9 48                 	pha
   110  3eaa 206f0e             	jsr peek
   111  3ead 68                 	pla
   112  3eae 4500               	eor d0
   113  3eb0 29ff00             	and #$00ff
   114  3eb3 d00a               	bne @n
   115  3eb5 e634d002e636       	+INC32 a5
   116  3ebb a90100             	lda #1
   117  3ebe 60                 	rts
   118                          @n:
   119  3ebf a90000             	lda #0
   120  3ec2 60                 	rts
   121                          
   122                          ; a whole number that fits in 32 bits (signed) -> D1
   123                          gf_int32:
   124  3ec3 202a7c             	jsr evalint
   125  3ec6 a506               	lda d1+2
   126  3ec8 0a                 	asl
   127  3ec9 a90000             	lda #0
   128  3ecc 9001               	bcc @p
   129  3ece 3a                 	dec
   130                          @p:
   131  3ecf c500               	cmp d0
   132  3ed1 d005               	bne @fc
   133  3ed3 c502               	cmp d0+2
   134  3ed5 d001               	bne @fc
   135  3ed7 60                 	rts
   136                          @fc:
   137  3ed8 4c447d             	jmp fcerr
   138                          
   139                          ; the long at D_xx(A6) (Y = xx) = D1
   140                          gf_std1:
   141  3edb a504               	lda d1
   142  3edd 9738               	sta [a6],y
   143  3edf c8                 	iny
   144  3ee0 c8                 	iny
   145  3ee1 a506               	lda d1+2
   146  3ee3 9738               	sta [a6],y
   147  3ee5 60                 	rts
   148                          
   149                          ; gargs with D0 = A, D1 = X
   150                          gf_ga:
   151  3ee6 8500               	sta d0
   152  3ee8 8604               	stx d1
   153  3eea 4c563e             	jmp gargs
   154                          
   155                          ; one argument -> D0
   156                          gf_arg1:
   157  3eed a90100             	lda #1
   158  3ef0 aa                 	tax
   159  3ef1 20e63e             	jsr gf_ga
   160  3ef4 a0c001b7388500c8...	+LDD32 D_GARG,d0
   161  3f01 60                 	rts
   162                          
   163                          ; the video mode = A
   164                          gf_setmode:
   165  3f02 e220               	+A8
   166  3f04 8f20fc1b           	sta IO_VIDMODE
   167  3f08 c220               	+A16
   168  3f0a 60                 	rts
   169                          
   170                          ; after an error or Ctrl-Z in a graphics mode, go back to text so the message shows
   171                          textback:
   172  3f0b af20fc1b           	lda IO_VIDMODE
   173  3f0f 29ff00             	and #$00ff
   174  3f12 c90800             	cmp #8
   175  3f15 b009               	bcs @r
   176  3f17 a90900             	lda #9
   177  3f1a 20023f             	jsr gf_setmode
   178  3f1d 4cc221             	jmp st_cls
   179                          @r:
   180  3f20 60                 	rts
   181                          
   182                          ; GR(mode): 0, 1, 2 (16 colors) or 4, 5, 6 (4096 colors). Clears the screen
   183                          st_gr:
   184  3f21 20ed3e             	jsr gf_arg1
   185  3f24 a502               	lda d0+2
   186  3f26 d012               	bne @fc
   187  3f28 a500               	lda d0
   188  3f2a c90700             	cmp #7
   189  3f2d b00b               	bcs @fc
   190  3f2f c90300             	cmp #3
   191  3f32 f006               	beq @fc
   192  3f34 20023f             	jsr gf_setmode
   193  3f37 4cc33f             	jmp st_grcls
   194                          @fc:
   195  3f3a 4c447d             	jmp fcerr
   196                          
   197                          ; TEXT(mode): 8 (40 columns) or 9 (80 columns). Clears the screen
   198                          st_text:
   199  3f3d 20ed3e             	jsr gf_arg1
   200  3f40 a502               	lda d0+2
   201  3f42 d012               	bne @fc
   202  3f44 a500               	lda d0
   203  3f46 c90800             	cmp #8
   204  3f49 f005               	beq @ok
   205  3f4b c90900             	cmp #9
   206  3f4e d006               	bne @fc
   207                          @ok:
   208  3f50 20023f             	jsr gf_setmode
   209  3f53 4cc221             	jmp st_cls
   210                          @fc:
   211  3f56 4c447d             	jmp fcerr
   212                          
   213                          ; the size of the graphics mode now in use -> D_GW, D_GH, D_GROW, D_GDEEP. Not a
   214                          ; graphics mode: Illegal function call
   215                          gsetup:
   216  3f59 af20fc1b           	lda IO_VIDMODE
   217  3f5d 29ff00             	and #$00ff
   218  3f60 c90700             	cmp #7
   219  3f63 b023               	bcs @fc
   220  3f65 c90300             	cmp #3
   221  3f68 f01e               	beq @fc
   222  3f6a 0a                 	asl
   223  3f6b 0a                 	asl
   224  3f6c 0a                 	asl
   225  3f6d aa                 	tax
   226  3f6e a0e401             	ldy #D_GW
   227                          @l:
   228  3f71 bd8b3f             	lda gf_modes,x
   229  3f74 c0ea01             	cpy #D_GDEEP
   230  3f77 f008               	beq @b
   231  3f79 9738               	sta [a6],y
   232  3f7b e8                 	inx
   233  3f7c e8                 	inx
   234  3f7d c8                 	iny
   235  3f7e c8                 	iny
   236  3f7f 80f0               	bra @l
   237                          @b:
   238  3f81 e220               	+A8
   239  3f83 9738               	sta [a6],y
   240  3f85 c220               	+A16
   241  3f87 60                 	rts
   242                          @fc:
   243  3f88 4c447d             	jmp fcerr
   244                          gf_modes:
   245  3f8b 780044003c000000...	!word 120,68,60,0, 240,136,120,0, 480,272,240,0, 0,0,0,0
   246  3fab 78004400f0000100...	!word 120,68,240,1, 240,136,480,1, 480,272,960,1
   247                          
   248                          ; GRCLS: clear the graphics screen to black
   249                          st_grcls:
   250  3fc3 20593f             	jsr gsetup
   251  3fc6 a0e601             	ldy #D_GH
   252  3fc9 b738               	lda [a6],y
   253  3fcb 8560               	sta rt_x
   254  3fcd a0e801             	ldy #D_GROW
   255  3fd0 b738               	lda [a6],y
   256  3fd2 8564               	sta rt_y
   257  3fd4 200800             	jsr rt_mulu16
   258  3fd7 a5688540a56a8542   	+MOV32 rt_r,t0
   259  3fdf 46426640           	+LSR32 t0			; words
   260  3fe3 a900008520a91800...	+LDI32 VIDSTART,a0
   261  3fed a00000             	ldy #0
   262                          @c:
   263  3ff0 a90000             	lda #0
   264  3ff3 9720               	sta [a0],y
   265  3ff5 c8                 	iny
   266  3ff6 c8                 	iny
   267  3ff7 d002               	bne @n
   268  3ff9 e622               	inc a0+2
   269                          @n:
   270  3ffb a540d002c642c640   	+DEC32 t0
   271  4003 a5400542           	+TST32 t0
   272  4007 d0e7               	bne @c
   273  4009 60                 	rts
   274                          
   275                          ; GRCOLOR(color): the color for drawing when none is given
   276                          st_grcolor:
   277  400a 20ed3e             	jsr gf_arg1
   278  400d a502               	lda d0+2
   279  400f d008               	bne @fc
   280  4011 a500               	lda d0
   281  4013 a0e201             	ldy #D_GRCOLOR
   282  4016 9738               	sta [a6],y
   283  4018 60                 	rts
   284                          @fc:
   285  4019 4c447d             	jmp fcerr
   286                          
   287                          ; D7 = the color to draw with: argument D0 if there are more than D0 arguments, otherwise
   288                          ; GRCOLOR. 16 color modes: 0-15 (GRCOLOR uses its low 4 bits), put in both nibbles.
   289                          ; 4096 color modes: 16 bits (not swapped here: see the top)
   290                          gcolor:
   291  401c a500               	lda d0
   292  401e a0e001             	ldy #D_GCNT
   293  4021 d738               	cmp [a6],y
   294  4023 b025               	bcs @def
   295  4025 0a                 	asl
   296  4026 0a                 	asl
   297  4027 69c001             	adc #D_GARG
   298  402a a8                 	tay
   299  402b b738               	lda [a6],y
   300  402d 851c               	sta d7
   301  402f c8                 	iny
   302  4030 c8                 	iny
   303  4031 b738               	lda [a6],y
   304  4033 851e               	sta d7+2
   305  4035 d036               	bne @fc
   306  4037 a0ea01b73829ff00   	+LDDB D_GDEEP
   307  403f d02b               	bne @r
   308  4041 a51c               	lda d7
   309  4043 c91000             	cmp #16
   310  4046 b025               	bcs @fc
   311  4048 801a               	bra @nib
   312                          @def:
   313  404a 641e               	stz d7+2
   314  404c a0e201             	ldy #D_GRCOLOR
   315  404f b738               	lda [a6],y
   316  4051 851c               	sta d7
   317  4053 a0ea01b73829ff00   	+LDDB D_GDEEP
   318  405b d00f               	bne @r
   319  405d a51c               	lda d7
   320  405f 290f00             	and #15
   321  4062 851c               	sta d7
   322                          @nib:
   323  4064 0a                 	asl
   324  4065 0a                 	asl
   325  4066 0a                 	asl
   326  4067 0a                 	asl
   327  4068 051c               	ora d7
   328  406a 851c               	sta d7
   329                          @r:
   330  406c 60                 	rts
   331                          @fc:
   332  406d 4c447d             	jmp fcerr
   333                          
   334                          ; coordinates in D_GARG must be within -32768..32767
   335                          gcoords:
   336  4070 a0e001             	ldy #D_GCNT
   337  4073 b738               	lda [a6],y
   338  4075 aa                 	tax
   339  4076 a0c001             	ldy #D_GARG
   340                          @l:
   341  4079 b738               	lda [a6],y
   342  407b 0a                 	asl
   343  407c a90000             	lda #0
   344  407f 9001               	bcc @p
   345  4081 3a                 	dec
   346                          @p:
   347  4082 c8                 	iny
   348  4083 c8                 	iny
   349  4084 d738               	cmp [a6],y
   350  4086 d006               	bne @fc
   351  4088 c8                 	iny
   352  4089 c8                 	iny
   353  408a ca                 	dex
   354  408b d0ec               	bne @l
   355  408d 60                 	rts
   356                          @fc:
   357  408e 4c447d             	jmp fcerr
   358                          
   359                          ; plot (D2, D3) in color D7 (off the screen: nothing). keeps everything but D0/D1/A0
   360                          pset:
   361  4091 a50a               	lda d2+2			; whole coordinates: anything off the screen (however
   362  4093 d053               	bne @r				; far) is left out, never wrapped around onto it
   363  4095 a50e               	lda d3+2
   364  4097 d04f               	bne @r
   365  4099 a0e401             	ldy #D_GW
   366  409c a508               	lda d2
   367  409e d738               	cmp [a6],y
   368  40a0 b046               	bcs @r
   369  40a2 a0e601             	ldy #D_GH
   370  40a5 a50c               	lda d3
   371  40a7 d738               	cmp [a6],y
   372  40a9 b03d               	bcs @r
   373  40ab 8560               	sta rt_x
   374  40ad a0e801             	ldy #D_GROW
   375  40b0 b738               	lda [a6],y
   376  40b2 8564               	sta rt_y
   377  40b4 200800             	jsr rt_mulu16
   378  40b7 a568               	lda rt_r
   379  40b9 8520               	sta a0
   380  40bb a56a               	lda rt_r+2
   381  40bd 18                 	clc
   382  40be 691800             	adc #VIDSTART >> 16
   383  40c1 8522               	sta a0+2
   384  40c3 a0ea01b73829ff00   	+LDDB D_GDEEP
   385  40cb f01c               	beq @n
   386  40cd a06607b73829ff00   	+LDDB D_GRAD
   387  40d5 f007               	beq @p
   388  40d7 20194b             	jsr gradpix			; -> D0, the pixel
   389  40da a500               	lda d0
   390  40dc 8002               	bra @s
   391                          @p:
   392  40de a51c               	lda d7
   393                          @s:
   394  40e0 48                 	pha
   395  40e1 a508               	lda d2
   396  40e3 0a                 	asl
   397  40e4 a8                 	tay
   398  40e5 68                 	pla
   399  40e6 9720               	sta [a0],y
   400                          @r:
   401  40e8 60                 	rts
   402                          @n:
   403  40e9 a508               	lda d2
   404  40eb 4a                 	lsr
   405  40ec a8                 	tay				; carry: the odd pixel
   406  40ed e220               	+A8
   407  40ef a9f0               	lda #$f0			; the even pixel is the high nibble
   408  40f1 9002               	bcc @e
   409  40f3 a90f               	lda #$0f
   410                          @e:
   411  40f5 8582               	sta gf_m
   412  40f7 b720               	lda [a0],y
   413  40f9 451c               	eor d7
   414  40fb 2582               	and gf_m
   415  40fd 5720               	eor [a0],y
   416  40ff 9720               	sta [a0],y
   417  4101 c220               	+A16
   418  4103 60                 	rts
   419                          
   420                          ; the long at X (d2 or d3) at least 0 and the one at X+8 (d4 or d5) at most the word at
   421                          ; D_xx(A6) - 1 (Y = xx: D_GW or D_GH)
   422                          gf_clip:
   423  4104 b502               	lda 2,x
   424  4106 1004               	bpl @a
   425  4108 7400               	stz 0,x
   426  410a 7402               	stz 2,x
   427                          @a:
   428  410c b738               	lda [a6],y
   429  410e 3a                 	dec
   430  410f 8540               	sta t0
   431  4111 d508               	cmp 8,x
   432  4113 a90000             	lda #0
   433  4116 f50a               	sbc 10,x
   434  4118 5003               	bvc @v
   435  411a 490080             	eor #$8000
   436                          @v:
   437  411d 1006               	bpl @r
   438  411f a540               	lda t0
   439  4121 9508               	sta 8,x
   440  4123 740a               	stz 10,x
   441                          @r:
   442  4125 60                 	rts
   443                          
   444                          ; a horizontal line from D2 to D4 on row D3 (D2 <= D4). keeps D2-D7
   445                          hline:
   446  4126 a50e               	lda d3+2			; (unsigned: a row above the screen is huge)
   447  4128 d040               	bne @r
   448  412a a0e601             	ldy #D_GH
   449  412d a50c               	lda d3
   450  412f d738               	cmp [a6],y
   451  4131 b037               	bcs @r
   452  4133 d40ad408           	+PUSH32 d2
   453  4137 d412d410           	+PUSH32 d4
   454  413b a20800             	ldx #d2
   455  413e a0e401             	ldy #D_GW
   456  4141 200441             	jsr gf_clip
   457                          @b:
   458  4144 a510c508a512e50a...	+gf_slt d4,d2
   459  4151 300b               	bmi @e
   460  4153 209140             	jsr pset
   461  4156 e608d002e60a       	+INC32 d2
   462  415c 80e6               	bra @b
   463                          @e:
   464  415e 688510688512       	+POP32 d4
   465  4164 68850868850a       	+POP32 d2
   466                          @r:
   467  416a 60                 	rts
   468                          
   469                          ; carry set if the longs at X and X+8 are both negative, or both at least the word at
   470                          ; D_xx(A6) (Y = xx)
   471                          gf_off:
   472  416b b738               	lda [a6],y
   473  416d 8580               	sta gf_k
   474  416f b502               	lda 2,x
   475  4171 350a               	and 10,x
   476  4173 3016               	bmi @y
   477  4175 208041             	jsr @ge
   478  4178 9014               	bcc @r
   479  417a 8a                 	txa
   480  417b 18                 	clc
   481  417c 690800             	adc #8
   482  417f aa                 	tax
   483                          @ge:
   484  4180 b502               	lda 2,x
   485  4182 3009               	bmi @n
   486  4184 d005               	bne @y
   487  4186 b500               	lda 0,x
   488  4188 c580               	cmp gf_k
   489  418a 60                 	rts
   490                          @y:
   491  418b 38                 	sec
   492  418c 60                 	rts
   493                          @n:
   494  418d 18                 	clc
   495                          @r:
   496  418e 60                 	rts
   497                          
   498                          ; D0 = the middle of the longs at X and X+8, worked out without overflowing
   499                          gf_mid:
   500  418f b502               	lda 2,x
   501  4191 c90080             	cmp #$8000
   502  4194 6a                 	ror
   503  4195 8502               	sta d0+2
   504  4197 b500               	lda 0,x
   505  4199 6a                 	ror
   506  419a 8500               	sta d0
   507  419c b50a               	lda 10,x
   508  419e c90080             	cmp #$8000
   509  41a1 6a                 	ror
   510  41a2 8542               	sta t0+2
   511  41a4 b508               	lda 8,x
   512  41a6 6a                 	ror
   513  41a7 8540               	sta t0
   514  41a9 b500               	lda 0,x
   515  41ab 3508               	and 8,x
   516  41ad 290100             	and #1
   517  41b0 18                 	clc
   518  41b1 6540               	adc t0
   519  41b3 8540               	sta t0
   520  41b5 9002               	bcc @n
   521  41b7 e642               	inc t0+2
   522                          @n:
   523  41b9 18a50065408500a5...	+ADD32 t0,d0
   524  41c6 60                 	rts
   525                          
   526                          ; Z set if the longs at X and X+8 are equal
   527                          gf_eq:
   528  41c7 b500               	lda 0,x
   529  41c9 d508               	cmp 8,x
   530  41cb d004               	bne @r
   531  41cd b502               	lda 2,x
   532  41cf d50a               	cmp 10,x
   533                          @r:
   534  41d1 60                 	rts
   535                          
   536                          ; a line from (D2, D3) to (D4, D5) in color D7 (Bresenham)
   537                          dline:
   538                          	; wholly to one side of the screen: nothing to draw
   539  41d2 a20800             	ldx #d2
   540  41d5 a0e401             	ldy #D_GW
   541  41d8 206b41             	jsr gf_off
   542  41db b075               	bcs @r
   543  41dd a20c00             	ldx #d3
   544  41e0 a0e601             	ldy #D_GH
   545  41e3 206b41             	jsr gf_off
   546  41e6 b06a               	bcs @r
   547                          	; short enough to step along (every end within +-16384)?
   548  41e8 a20800             	ldx #d2
   549                          @k:
   550  41eb b500               	lda 0,x
   551  41ed 18                 	clc
   552  41ee 690040             	adc #16384
   553  41f1 a8                 	tay
   554  41f2 b502               	lda 2,x
   555  41f4 690000             	adc #0
   556  41f7 d00f               	bne @split
   557  41f9 98                 	tya
   558  41fa 300c               	bmi @split
   559  41fc e8                 	inx
   560  41fd e8                 	inx
   561  41fe e8                 	inx
   562  41ff e8                 	inx
   563  4200 e01800             	cpx #d5+4
   564  4203 d0e6               	bne @k
   565  4205 4c7542             	jmp dline_raw
   566                          @split:
   567                          	; in two at the middle (worked out without overflowing)
   568  4208 d416d414           	+PUSH32 d5
   569  420c d412d410           	+PUSH32 d4
   570  4210 a20c00             	ldx #d3
   571  4213 208f41             	jsr gf_mid
   572  4216 a5008514a5028516   	+MOV32 d0,d5			; the middle y
   573  421e d402d400           	+PUSH32 d0
   574  4222 a20800             	ldx #d2
   575  4225 208f41             	jsr gf_mid
   576  4228 a5008510a5028512   	+MOV32 d0,d4			; the middle x
   577  4230 d402d400           	+PUSH32 d0
   578  4234 20d241             	jsr dline			; (x0, y0) to the middle
   579  4237 68850868850a       	+POP32 d2
   580  423d 68850c68850e       	+POP32 d3
   581  4243 688510688512       	+POP32 d4
   582  4249 688514688516       	+POP32 d5
   583  424f 4cd241             	jmp dline			; the middle to (x1, y1)
   584                          @r:
   585  4252 60                 	rts
   586                          
   587                          ; the long at X = its absolute value, the long at X+8 = 1 or -1 (its sign)
   588                          gf_abss:
   589  4253 a90100             	lda #1
   590  4256 9508               	sta 8,x
   591  4258 740a               	stz 10,x
   592  425a b502               	lda 2,x
   593  425c 1016               	bpl @r
   594  425e a9ffff             	lda #$ffff
   595  4261 9508               	sta 8,x
   596  4263 950a               	sta 10,x
   597  4265 38                 	sec
   598  4266 a90000             	lda #0
   599  4269 f500               	sbc 0,x
   600  426b 9500               	sta 0,x
   601  426d a90000             	lda #0
   602  4270 f502               	sbc 2,x
   603  4272 9502               	sta 2,x
   604                          @r:
   605  4274 60                 	rts
   606                          
   607                          ; a line from (D2, D3) to (D4, D5), every end within +-16384 (Bresenham)
   608                          dline_raw:
   609  4275 38                 	sec
   610  4276 a510               	lda d4
   611  4278 e508               	sbc d2
   612  427a 8524               	sta a1
   613  427c a512               	lda d4+2
   614  427e e50a               	sbc d2+2
   615  4280 8526               	sta a1+2
   616  4282 a22400             	ldx #a1
   617  4285 205342             	jsr gf_abss			; a1 = dx, a3 = sx
   618  4288 38                 	sec
   619  4289 a514               	lda d5
   620  428b e50c               	sbc d3
   621  428d 8528               	sta a2
   622  428f a516               	lda d5+2
   623  4291 e50e               	sbc d3+2
   624  4293 852a               	sta a2+2
   625  4295 a22800             	ldx #a2
   626  4298 205342             	jsr gf_abss			; a4 = sy
   627  429b 38a90000e5288528...	+NEG32 a2			; -dy
   628  42aa a5248518a526851a   	+MOV32 a1,d6
   629  42b2 18a51865288518a5...	+ADD32 a2,d6			; err
   630                          @l:
   631  42bf 209140             	jsr pset
   632  42c2 a20800             	ldx #d2
   633  42c5 20c741             	jsr gf_eq
   634  42c8 d008               	bne @s
   635  42ca a20c00             	ldx #d3
   636  42cd 20c741             	jsr gf_eq
   637  42d0 f05e               	beq @r
   638                          @s:
   639  42d2 a518               	lda d6
   640  42d4 0a                 	asl
   641  42d5 8500               	sta d0
   642  42d7 a51a               	lda d6+2
   643  42d9 2a                 	rol
   644  42da 8502               	sta d0+2			; e2
   645  42dc a500c528a502e52a...	+gf_slt d0,a2
   646  42e9 301a               	bmi @n1
   647  42eb 18a51865288518a5...	+ADD32 a2,d6
   648  42f8 18a508652c8508a5...	+ADD32 a3,d2
   649                          @n1:
   650  4305 a524c500a526e502...	+gf_slt a1,d0
   651  4312 30ab               	bmi @l
   652  4314 18a51865248518a5...	+ADD32 a1,d6
   653  4321 18a50c6530850ca5...	+ADD32 a4,d3
   654  432e 808f               	bra @l
   655                          @r:
   656  4330 60                 	rts
   657                          
   658                          ; d2-d5 = the first four arguments
   659                          gf_ldargs:
   660  4331 a20000             	ldx #0
   661  4334 a0c001             	ldy #D_GARG
   662                          @l:
   663  4337 b738               	lda [a6],y
   664  4339 9508               	sta d2,x
   665  433b c8                 	iny
   666  433c c8                 	iny
   667  433d e8                 	inx
   668  433e e8                 	inx
   669  433f e01000             	cpx #16
   670  4342 d0f3               	bne @l
   671  4344 60                 	rts
   672                          
   673                          ; PLOT(x, y [, color])
   674                          st_plot:
   675  4345 a90200             	lda #2
   676  4348 a20300             	ldx #3
   677  434b 205d43             	jsr gf_gac
   678  434e 4c9140             	jmp pset
   679                          
   680                          ; LINE(x1, y1, x2, y2 [, color])
   681                          st_gline:
   682  4351 205743             	jsr gfour
   683  4354 4cd241             	jmp dline
   684                          
   685                          ; the four corners and the color of LINE, RECTANGLE and CIRCLE -> D2-D5, D7
   686                          gfour:
   687  4357 a90400             	lda #4
   688  435a a20500             	ldx #5
   689                          ; A to X arguments, the last one the color: gsetup, D7 = the color, D2-D5 = the arguments
   690                          gf_gac:
   691  435d 48                 	pha
   692  435e 20e63e             	jsr gf_ga
   693  4361 20593f             	jsr gsetup
   694  4364 68                 	pla
   695  4365 8500               	sta d0
   696  4367 201c40             	jsr gcolor
   697  436a 4c3143             	jmp gf_ldargs
   698                          
   699                          ; put the corners in order: D2 <= D4, D3 <= D5
   700                          gorder:
   701  436d a20800             	ldx #d2
   702  4370 207643             	jsr gf_ord
   703  4373 a20c00             	ldx #d3
   704                          ; swap the longs at X and X+8 if the one at X+8 is less (signed)
   705                          gf_ord:
   706  4376 b508               	lda 8,x
   707  4378 d500               	cmp 0,x
   708  437a b50a               	lda 10,x
   709  437c f502               	sbc 2,x
   710  437e 5003               	bvc @v
   711  4380 490080             	eor #$8000
   712                          @v:
   713  4383 3001               	bmi gf_swap
   714  4385 60                 	rts
   715                          ; swap the longs at X and X+8
   716                          gf_swap:
   717  4386 b500               	lda 0,x
   718  4388 b408               	ldy 8,x
   719  438a 9508               	sta 8,x
   720  438c 9400               	sty 0,x
   721  438e b502               	lda 2,x
   722  4390 b40a               	ldy 10,x
   723  4392 950a               	sta 10,x
   724  4394 9402               	sty 2,x
   725  4396 60                 	rts
   726                          
   727                          ; RECTANGLE(x1, y1, x2, y2 [, color])
   728                          st_rect:
   729  4397 205743             	jsr gfour
   730  439a 206d43             	jsr gorder
   731  439d 202641             	jsr hline			; top
   732  43a0 a20c00             	ldx #d3
   733  43a3 208643             	jsr gf_swap
   734  43a6 202641             	jsr hline			; bottom
   735  43a9 a20c00             	ldx #d3
   736  43ac 208643             	jsr gf_swap
   737  43af d416d414           	+PUSH32 d5
   738  43b3 d412d410           	+PUSH32 d4
   739  43b7 d40ed40c           	+PUSH32 d3
   740  43bb d40ad408           	+PUSH32 d2
   741  43bf a5088510a50a8512   	+MOV32 d2,d4
   742  43c7 20d241             	jsr dline			; left
   743  43ca 68850868850a       	+POP32 d2
   744  43d0 68850c68850e       	+POP32 d3
   745  43d6 688510688512       	+POP32 d4
   746  43dc 688514688516       	+POP32 d5
   747  43e2 a5108508a512850a   	+MOV32 d4,d2
   748  43ea 4cd241             	jmp dline			; right
   749                          
   750                          ; FILLRECTANGLE(x1, y1, x2, y2 [, color])
   751                          st_fillrect:
   752  43ed 205743             	jsr gfour
   753                          fillrect_core:
   754  43f0 206d43             	jsr gorder
   755  43f3 a20c00             	ldx #d3				; only the rows on the screen
   756  43f6 a0e601             	ldy #D_GH
   757  43f9 200441             	jsr gf_clip
   758                          @l:
   759  43fc a514c50ca516e50e...	+gf_slt d5,d3
   760  4409 300b               	bmi @r
   761  440b 202641             	jsr hline
   762  440e e60cd002e60e       	+INC32 d3
   763  4414 80e6               	bra @l
   764                          @r:
   765  4416 60                 	rts
   766                          
   767                          ; CIRCLE(x1, y1, x2, y2 [, color]): the circle (or ellipse) that fits in the rectangle
   768                          st_circle:
   769  4417 6418               	stz d6
   770  4419 641a               	stz d6+2
   771  441b 8007               	bra ellipse
   772                          ; FILLCIRCLE(x1, y1, x2, y2 [, color])
   773                          st_fillcircle:
   774  441d a90100             	lda #1
   775  4420 8518               	sta d6
   776  4422 641a               	stz d6+2
   777                          
   778                          ; Alois Zingl's ellipse in a rectangle. D6 = 1 to fill. The rectangle can be at most 512
   779                          ; pixels wide and high (to keep the arithmetic in 32 bits)
   780                          ellipse:
   781  4424 d41ad418           	+PUSH32 d6
   782  4428 205743             	jsr gfour
   783  442b 68851868851a       	+POP32 d6
   784                          ellipse_core:
   785  4431 206d43             	jsr gorder
   786  4434 a518               	lda d6
   787  4436 85d8               	sta gf_efill
   788  4438 38                 	sec
   789  4439 a510               	lda d4
   790  443b e508               	sbc d2
   791  443d 85c0               	sta gf_ea			; a
   792  443f a512               	lda d4+2
   793  4441 e50a               	sbc d2+2
   794  4443 d01f               	bne @big
   795  4445 a5c0               	lda gf_ea
   796  4447 c90102             	cmp #513
   797  444a b018               	bcs @big
   798  444c 38                 	sec
   799  444d a514               	lda d5
   800  444f e50c               	sbc d3
   801  4451 85c4               	sta gf_eb			; b
   802  4453 a516               	lda d5+2
   803  4455 e50e               	sbc d3+2
   804  4457 d00b               	bne @big
   805  4459 64c2               	stz gf_ea+2
   806  445b 64c6               	stz gf_eb+2
   807  445d a5c4               	lda gf_eb
   808  445f c90102             	cmp #513
   809  4462 9003               	bcc @ok
   810                          @big:
   811  4464 4c426b             	jmp bigellipse			; more than 512 across: row by row instead
   812                          @ok:
   813  4467 290100             	and #1
   814  446a 8518               	sta d6				; b1 = b & 1
   815  446c 641a               	stz d6+2
   816                          	; dx = 4*(1-a)*b*b
   817  446e a5c4               	lda gf_eb
   818  4470 8560               	sta rt_x
   819  4472 8564               	sta rt_y
   820  4474 200800             	jsr rt_mulu16			; b*b
   821  4477 a56885c8a56a85ca   	+MOV32 rt_r,gf_eb1
   822  447f a5688560a56a8562   	+MOV32 rt_r,rt_x
   823  4487 a5c0               	lda gf_ea
   824  4489 38                 	sec
   825  448a e90100             	sbc #1
   826  448d 8564               	sta rt_y
   827  448f a90000             	lda #0
   828  4492 e90000             	sbc #0
   829  4495 8566               	sta rt_y+2			; a-1
   830  4497 20f600             	jsr rt_mulu32			; (the low 32 bits)
   831  449a a56885cca56a85ce   	+MOV32 rt_r,gf_edx
   832  44a2 06cc26ce           	+LSL32 gf_edx
   833  44a6 06cc26ce           	+LSL32 gf_edx
   834  44aa 38a90000e5cc85cc...	+NEG32 gf_edx
   835                          	; dy = 4*(b1+1)*a*a
   836  44b9 a5c0               	lda gf_ea
   837  44bb 8560               	sta rt_x
   838  44bd 8564               	sta rt_y
   839  44bf 200800             	jsr rt_mulu16			; a*a
   840  44c2 a56885dca56a85de   	+MOV32 rt_r,gf_eaa
   841  44ca a56885d0a56a85d2   	+MOV32 rt_r,gf_edy
   842  44d2 06d026d2           	+LSL32 gf_edy
   843  44d6 06d026d2           	+LSL32 gf_edy
   844  44da a518               	lda d6
   845  44dc f004               	beq @d1
   846  44de 06d026d2           	+LSL32 gf_edy
   847                          @d1:
   848                          	; err = dx + dy + b1*a*a
   849  44e2 a5cc85d4a5ce85d6   	+MOV32 gf_edx,gf_eerr
   850  44ea 18a5d465d085d4a5...	+ADD32 gf_edy,gf_eerr
   851  44f7 a518               	lda d6
   852  44f9 f00d               	beq @e1
   853  44fb 18a5d465dc85d4a5...	+ADD32 gf_eaa,gf_eerr
   854                          @e1:
   855                          	; y0 += (b+1)/2, y1 = y0 - b1
   856  4508 a5c4               	lda gf_eb
   857  450a 1a                 	inc
   858  450b 4a                 	lsr
   859  450c 18                 	clc
   860  450d 650c               	adc d3
   861  450f 850c               	sta d3
   862  4511 a50e               	lda d3+2
   863  4513 690000             	adc #0
   864  4516 850e               	sta d3+2
   865  4518 38                 	sec
   866  4519 a50c               	lda d3
   867  451b e518               	sbc d6
   868  451d 8514               	sta d5
   869  451f a50e               	lda d3+2
   870  4521 e90000             	sbc #0
   871  4524 8516               	sta d5+2
   872                          	; a = 8*a*a, b1 = 8*b*b
   873  4526 a5dc85c0a5de85c2   	+MOV32 gf_eaa,gf_ea
   874  452e a20300             	ldx #3
   875                          @sh:
   876  4531 06c026c2           	+LSL32 gf_ea
   877  4535 06c826ca           	+LSL32 gf_eb1
   878  4539 ca                 	dex
   879  453a d0f5               	bne @sh
   880  453c a20e00             	ldx #14
   881                          @c:
   882  453f b508               	lda d2,x
   883  4541 95b0               	sta gf_ex0,x
   884  4543 ca                 	dex
   885  4544 ca                 	dex
   886  4545 10f8               	bpl @c
   887                          @loop:
   888  4547 204746             	jsr gf_eld			; d2 = x0, d3 = y0, d4 = x1
   889  454a 205346             	jsr gf_row
   890  454d a5bc850ca5be850e   	+MOV32 gf_ey1,d3
   891  4555 205346             	jsr gf_row
   892  4558 a5d4               	lda gf_eerr
   893  455a 0a                 	asl
   894  455b 8500               	sta d0
   895  455d a5d6               	lda gf_eerr+2
   896  455f 2a                 	rol
   897  4560 8502               	sta d0+2			; e2
   898  4562 a5d0c500a5d2e502...	+gf_slt gf_edy,d0
   899  456f 3028               	bmi @nx
   900  4571 e6b4d002e6b6       	+INC32 gf_ey0			; y step
   901  4577 a5bcd002c6bec6bc   	+DEC32 gf_ey1
   902  457f 18a5d065c085d0a5...	+ADD32 gf_ea,gf_edy
   903  458c 18a5d465d085d4a5...	+ADD32 gf_edy,gf_eerr
   904                          @nx:
   905  4599 a500c5cca502e5ce...	+gf_slt d0,gf_edx
   906  45a6 1019               	bpl @xs
   907  45a8 a5d4               	lda gf_eerr
   908  45aa 0a                 	asl
   909  45ab 8504               	sta d1
   910  45ad a5d6               	lda gf_eerr+2
   911  45af 2a                 	rol
   912  45b0 8506               	sta d1+2
   913  45b2 a5d0c504a5d2e506...	+gf_slt gf_edy,d1
   914  45bf 1028               	bpl @ny
   915                          @xs:
   916  45c1 e6b0d002e6b2       	+INC32 gf_ex0			; x step
   917  45c7 a5b8d002c6bac6b8   	+DEC32 gf_ex1
   918  45cf 18a5cc65c885cca5...	+ADD32 gf_eb1,gf_edx
   919  45dc 18a5d465cc85d4a5...	+ADD32 gf_edx,gf_eerr
   920                          @ny:
   921  45e9 a5b8c5b0a5bae5b2...	+gf_slt gf_ex1,gf_ex0
   922  45f6 3003               	bmi @tip
   923  45f8 4c4745             	jmp @loop
   924                          	; flat ellipses: finish the tips
   925                          @tip:
   926  45fb 38                 	sec
   927  45fc a5b4               	lda gf_ey0
   928  45fe e5bc               	sbc gf_ey1
   929  4600 8500               	sta d0
   930  4602 a5b6               	lda gf_ey0+2
   931  4604 e5be               	sbc gf_ey1+2
   932  4606 8502               	sta d0+2
   933  4608 a500c5c4a502e5c6...	+gf_slt d0,gf_eb
   934  4615 102f               	bpl @done
   935  4617 204746             	jsr gf_eld
   936  461a a508d002c60ac608   	+DEC32 d2
   937  4622 e610d002e612       	+INC32 d4
   938  4628 205346             	jsr gf_row
   939  462b e6b4d002e6b6       	+INC32 gf_ey0
   940  4631 a5bc850ca5be850e   	+MOV32 gf_ey1,d3
   941  4639 205346             	jsr gf_row
   942  463c a5bcd002c6bec6bc   	+DEC32 gf_ey1
   943  4644 80b5               	bra @tip
   944                          @done:
   945  4646 60                 	rts
   946                          
   947                          ; d2-d5 = the ellipse's x0, y0, x1, y1
   948                          gf_eld:
   949  4647 a20e00             	ldx #14
   950                          @l:
   951  464a b5b0               	lda gf_ex0,x
   952  464c 9508               	sta d2,x
   953  464e ca                 	dex
   954  464f ca                 	dex
   955  4650 10f8               	bpl @l
   956  4652 60                 	rts
   957                          
   958                          ; row D3: the points D2 and D4, or everything between them
   959                          gf_row:
   960  4653 a5d8               	lda gf_efill
   961  4655 f003               	beq @p
   962  4657 4c2641             	jmp hline
   963                          @p:
   964  465a 209140             	jsr pset
   965  465d a20800             	ldx #d2
   966  4660 208643             	jsr gf_swap
   967  4663 209140             	jsr pset
   968  4666 a20800             	ldx #d2
   969  4669 4c8643             	jmp gf_swap
   970                          
   971                          ; ---------------------------------------------------------------- FP unit helpers
   972                          
   973                          ; FARG = A (a positive integer)
   974                          gf_argn:
   975  466c 8504               	sta d1
   976  466e 6406               	stz d1+2
   977  4670 207b46             	jsr gf_wri
   978  4673 a96000             	lda #XA
   979  4676 a24700             	ldx #FP_ILOAD-IO
   980  4679 8021               	bra gf_fa
   981                          ; FPINT = D1, sign extended
   982                          gf_wri:
   983  467b a504               	lda d1
   984  467d 8fd8fc1b           	sta FPINT
   985  4681 a506               	lda d1+2
   986  4683 8fdafc1b           	sta FPINT+2
   987  4687 c90080             	cmp #$8000
   988  468a a90000             	lda #0
   989  468d 9001               	bcc @p
   990  468f 3a                 	dec
   991                          @p:
   992  4690 8fdcfc1b           	sta FPINT+4
   993  4694 8fdefc1b           	sta FPINT+6
   994  4698 60                 	rts
   995                          
   996                          ; FP command: X = the soft switch (FP_xxx - IO), the command X (gf_fx) or A (gf_fa)
   997                          gf_fx:
   998  4699 a92000             	lda #X
   999                          gf_fa:
  1000  469c e220               	+A8
  1001  469e 9f00fc1b           	sta IO,x
  1002  46a2 c220               	+A16
  1003  46a4 60                 	rts
  1004                          
  1005                          ; FARG (A = xx) = the float at D_xx(A6)
  1006                          gf_argD:
  1007  46a5 20d946             	jsr gf_ptr
  1008  46a8 a91000             	lda #FPARG-FPACC
  1009  46ab 8006               	bra gf_get
  1010                          ; FACC = the float at D_xx(A6) (A = xx)
  1011                          gf_accD:
  1012  46ad 20d946             	jsr gf_ptr
  1013  46b0 a90000             	lda #0
  1014                          ; FACC (A = 0) or FARG (A = 16) = the float at (gf_p)
  1015                          gf_get:
  1016  46b3 8580               	sta gf_k
  1017  46b5 a00800             	ldy #8
  1018                          @l:
  1019  46b8 98                 	tya
  1020  46b9 0580               	ora gf_k
  1021  46bb aa                 	tax
  1022  46bc b798               	lda [gf_p],y
  1023  46be 9fe0fc1b           	sta FPACC,x
  1024  46c2 88                 	dey
  1025  46c3 88                 	dey
  1026  46c4 10f2               	bpl @l
  1027  46c6 60                 	rts
  1028                          
  1029                          ; the float at D_xx(A6) (A = xx) = FACC
  1030                          gf_stD:
  1031  46c7 20d946             	jsr gf_ptr
  1032  46ca a00800             	ldy #8
  1033                          @l:
  1034  46cd bb                 	tyx
  1035  46ce bfe0fc1b           	lda FPACC,x
  1036  46d2 9798               	sta [gf_p],y
  1037  46d4 88                 	dey
  1038  46d5 88                 	dey
  1039  46d6 10f5               	bpl @l
  1040  46d8 60                 	rts
  1041                          
  1042                          ; gf_p = the address of D_xx(A6) (A = xx)
  1043                          gf_ptr:
  1044  46d9 18                 	clc
  1045  46da 6538               	adc a6
  1046  46dc 8598               	sta gf_p
  1047  46de a53a               	lda a6+2
  1048  46e0 690000             	adc #0
  1049  46e3 859a               	sta gf_p+2
  1050  46e5 60                 	rts
  1051                          
  1052                          ; FARG = FACC
  1053                          gf_a2r:
  1054  46e6 a20800             	ldx #8
  1055                          @l:
  1056  46e9 bfe0fc1b           	lda FPACC,x
  1057  46ed 9ff0fc1b           	sta FPARG,x
  1058  46f1 ca                 	dex
  1059  46f2 ca                 	dex
  1060  46f3 10f4               	bpl @l
  1061  46f5 60                 	rts
  1062                          
  1063                          ; Z clear if FACC is negative
  1064                          gf_neg:
  1065  46f6 a25300             	ldx #FP_CLASS-IO
  1066  46f9 209946             	jsr gf_fx
  1067  46fc afbffc1b           	lda FPCOND
  1068  4700 290200             	and #2
  1069  4703 60                 	rts
  1070                          
  1071                          ; ---------------------------------------------------------------- gradients
  1072                          
  1073                          ; DITHER(0 or 1): gradients dithered (1, the start) or in plain bands (0)
  1074                          st_dither:
  1075  4704 20ed3e             	jsr gf_arg1
  1076  4707 a502               	lda d0+2
  1077  4709 d012               	bne @fc
  1078  470b a500               	lda d0
  1079  470d c90200             	cmp #2
  1080  4710 b00b               	bcs @fc
  1081  4712 3a                 	dec				; 0: $ff, no dither
  1082  4713 a08207e2209738c2...	+STDB D_NODITHER
  1083  471c 60                 	rts
  1084                          @fc:
  1085  471d 4c447d             	jmp fcerr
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
  1096  4720 6418               	stz d6
  1097  4722 641a               	stz d6+2
  1098  4724 8007               	bra grad
  1099                          st_gradcircle:
  1100  4726 a90100             	lda #1
  1101  4729 8518               	sta d6
  1102  472b 641a               	stz d6+2
  1103                          grad:
  1104  472d a518               	lda d6
  1105  472f 48                 	pha
  1106  4730 a92800             	lda #'('
  1107  4733 20a93e             	jsr gf_skip
  1108  4736 48                 	pha				; parentheses?
  1109  4737 a90000             	lda #0
  1110  473a 48                 	pha				; the argument
  1111                          @al:
  1112  473b 20c33e             	jsr gf_int32
  1113  473e a301               	lda 1,s
  1114  4740 c90400             	cmp #4
  1115  4743 900d               	bcc @st				; a coordinate
  1116  4745 a506               	lda d1+2			; a color: 12 bits, $RGB
  1117  4747 d076               	bne @fc
  1118  4749 a504               	lda d1
  1119  474b c90010             	cmp #$1000
  1120  474e b06f               	bcs @fc
  1121  4750 a301               	lda 1,s
  1122                          @st:
  1123  4752 0a                 	asl
  1124  4753 0a                 	asl
  1125  4754 69c001             	adc #D_GARG
  1126  4757 a8                 	tay
  1127  4758 20db3e             	jsr gf_std1
  1128  475b a92c00850020800e   	+EXPECT ','
  1129  4763 68                 	pla
  1130  4764 1a                 	inc
  1131  4765 48                 	pha
  1132  4766 c90600             	cmp #6
  1133  4769 90d0               	bcc @al
  1134  476b 68                 	pla
  1135                          	; the angle: 0-360
  1136  476c 20087c             	jsr evalnum
  1137  476f 18a5386980008520...	+LEAD D_VA,a0
  1138  477e 204c71             	jsr toflt
  1139  4781 a98400             	lda #D_VA+4
  1140  4784 20ad46             	jsr gf_accD
  1141  4787 20f646             	jsr gf_neg
  1142  478a d033               	bne @fc				; negative
  1143  478c a96801             	lda #360
  1144  478f 206c46             	jsr gf_argn
  1145  4792 a24f00             	ldx #FP_CMP-IO
  1146  4795 209946             	jsr gf_fx
  1147  4798 afbffc1b           	lda FPCOND
  1148  479c 290400             	and #4
  1149  479f d01e               	bne @fc				; over 360
  1150  47a1 68                 	pla
  1151  47a2 f008               	beq @np
  1152  47a4 a92900850020800e   	+EXPECT ')'
  1153                          @np:
  1154  47ac 20593f             	jsr gsetup			; (not a graphics mode: Illegal function call)
  1155  47af 68                 	pla
  1156  47b0 8518               	sta d6
  1157  47b2 641a               	stz d6+2
  1158  47b4 a0ea01b73829ff00   	+LDDB D_GDEEP
  1159  47bc d004               	bne @go
  1160  47be 60                 	rts				; modes 0-2: nothing to do
  1161                          @fc:
  1162  47bf 4c447d             	jmp fcerr
  1163                          @go:
  1164                          	; the direction: the start color at bearing a (0 = up, clockwise) means values grow
  1165                          	; toward the opposite side, along (-sin a, cos a) on the screen (y goes down). In
  1166                          	; fixed point, 4096 = 1
  1167  47c2 a98400             	lda #D_VA+4
  1168  47c5 20ad46             	jsr gf_accD
  1169  47c8 a97000             	lda #XA+16			; FARG = pi
  1170  47cb a24000             	ldx #FP_INIT-IO
  1171  47ce 209c46             	jsr gf_fa
  1172  47d1 a24200             	ldx #FP_MUL-IO
  1173  47d4 209946             	jsr gf_fx
  1174  47d7 a9b400             	lda #180
  1175  47da 206c46             	jsr gf_argn
  1176  47dd a24300             	ldx #FP_DIV-IO
  1177  47e0 209946             	jsr gf_fx			; radians
  1178  47e3 a9a400             	lda #D_VC+4
  1179  47e6 20c746             	jsr gf_stD
  1180  47e9 a24a00             	ldx #FP_SIN-IO
  1181  47ec 209946             	jsr gf_fx
  1182  47ef 20ab49             	jsr @fix
  1183  47f2 a90000             	lda #0
  1184  47f5 38                 	sec
  1185  47f6 e504               	sbc d1
  1186  47f8 a06807             	ldy #D_GDX
  1187  47fb 9738               	sta [a6],y
  1188  47fd a9a400             	lda #D_VC+4
  1189  4800 20ad46             	jsr gf_accD
  1190  4803 a24b00             	ldx #FP_COS-IO
  1191  4806 209946             	jsr gf_fx
  1192  4809 20ab49             	jsr @fix
  1193  480c a504               	lda d1
  1194  480e a06a07             	ldy #D_GDY
  1195  4811 9738               	sta [a6],y
  1196                          	; the colors: $RGB, each channel 0-15 made 0-255 (so the blend can be dithered)
  1197  4813 a0d001             	ldy #D_GARG+16
  1198  4816 b738               	lda [a6],y
  1199  4818 8592               	sta gf_c0			; start
  1200  481a a0d401             	ldy #D_GARG+20
  1201  481d b738               	lda [a6],y
  1202  481f 8594               	sta gf_c1			; end
  1203  4821 a20000             	ldx #0				; red, then green, then blue
  1204                          @cl:
  1205  4824 a592               	lda gf_c0
  1206  4826 20d349             	jsr @n17
  1207  4829 8580               	sta gf_k
  1208  482b 8a                 	txa
  1209  482c 18                 	clc
  1210  482d 697807             	adc #D_GC1
  1211  4830 a8                 	tay
  1212  4831 a580               	lda gf_k
  1213  4833 e220               	+A8
  1214  4835 9738               	sta [a6],y
  1215  4837 c220               	+A16
  1216  4839 a594               	lda gf_c1
  1217  483b 20d349             	jsr @n17
  1218  483e 38                 	sec
  1219  483f e580               	sbc gf_k
  1220  4841 48                 	pha
  1221  4842 8a                 	txa
  1222  4843 0a                 	asl
  1223  4844 697c07             	adc #D_GDR
  1224  4847 a8                 	tay
  1225  4848 68                 	pla
  1226  4849 9738               	sta [a6],y
  1227  484b a00400             	ldy #4
  1228                          @c4:
  1229  484e 0692               	asl gf_c0
  1230  4850 0694               	asl gf_c1
  1231  4852 88                 	dey
  1232  4853 d0f9               	bne @c4
  1233  4855 e8                 	inx
  1234  4856 e00300             	cpx #3
  1235  4859 d0c9               	bne @cl
  1236                          	; the corners, in order
  1237  485b 203143             	jsr gf_ldargs
  1238  485e 206d43             	jsr gorder
  1239                          	; x and y parts of the value at the corners, 64 bits each: x0*dx x1*dx y0*dy y1*dy
  1240  4861 a20800             	ldx #d2
  1241  4864 a06807             	ldy #D_GDX
  1242  4867 20204a             	jsr gf_m64
  1243  486a a2b000             	ldx #gf_p0
  1244  486d 208b4a             	jsr gf_stq
  1245  4870 a21000             	ldx #d4
  1246  4873 a06807             	ldy #D_GDX
  1247  4876 20204a             	jsr gf_m64
  1248  4879 a2b800             	ldx #gf_p1
  1249  487c 208b4a             	jsr gf_stq
  1250  487f a20c00             	ldx #d3
  1251  4882 a06a07             	ldy #D_GDY
  1252  4885 20204a             	jsr gf_m64
  1253  4888 a2c000             	ldx #gf_p2
  1254  488b 208b4a             	jsr gf_stq
  1255  488e a21400             	ldx #d5
  1256  4891 a06a07             	ldy #D_GDY
  1257  4894 20204a             	jsr gf_m64
  1258  4897 a2c800             	ldx #gf_p3
  1259  489a 208b4a             	jsr gf_stq
  1260  489d a518               	lda d6
  1261  489f d016               	bne @ell
  1262                          	; a rectangle: the smallest and largest of the corners' sums
  1263  48a1 6496               	stz gf_mf
  1264  48a3 20e049             	jsr @mm
  1265  48a6 a2d000             	ldx #gf_mn
  1266  48a9 208b4a             	jsr gf_stq			; the min
  1267  48ac a90080             	lda #$8000
  1268  48af 8596               	sta gf_mf
  1269  48b1 20e049             	jsr @mm				; the max
  1270  48b4 829400             	brl @range
  1271                          @ell:
  1272                          	; an ellipse: the middle +- sqrt(A^2 + B^2), A and B half the x and y spans
  1273  48b7 a2b800             	ldx #gf_p1
  1274  48ba 207a4a             	jsr gf_ldq
  1275  48bd a2b000             	ldx #gf_p0
  1276  48c0 20b64a             	jsr gf_subq
  1277  48c3 20e74a             	jsr gf_asrq			; A
  1278  48c6 20044a             	jsr @sq
  1279  48c9 a9a400             	lda #D_VC+4
  1280  48cc 20c746             	jsr gf_stD
  1281  48cf a2c800             	ldx #gf_p3
  1282  48d2 207a4a             	jsr gf_ldq
  1283  48d5 a2c000             	ldx #gf_p2
  1284  48d8 20b64a             	jsr gf_subq
  1285  48db 20e74a             	jsr gf_asrq			; B
  1286  48de 20044a             	jsr @sq
  1287  48e1 a9a400             	lda #D_VC+4
  1288  48e4 20a546             	jsr gf_argD
  1289  48e7 a24400             	ldx #FP_ADD-IO
  1290  48ea 209946             	jsr gf_fx
  1291  48ed a92100             	lda #X+1			; sqrt
  1292  48f0 a25200             	ldx #FP_FUNC-IO
  1293  48f3 209c46             	jsr gf_fa
  1294  48f6 a92700             	lda #X+7			; rounded
  1295  48f9 a25200             	ldx #FP_FUNC-IO
  1296  48fc 209c46             	jsr gf_fa
  1297  48ff a25400             	ldx #FP_ISAVEC-IO
  1298  4902 209946             	jsr gf_fx
  1299  4905 a20600             	ldx #6
  1300                          @fq:
  1301  4908 bfd8fc1b           	lda FPINT,x
  1302  490c 95a8               	sta gf_t,x			; e
  1303  490e ca                 	dex
  1304  490f ca                 	dex
  1305  4910 10f6               	bpl @fq
  1306  4912 a2b000             	ldx #gf_p0			; the middle: the sum of all four, halved
  1307  4915 207a4a             	jsr gf_ldq
  1308  4918 a2b800             	ldx #gf_p1
  1309  491b 209c4a             	jsr gf_addq
  1310  491e a2c000             	ldx #gf_p2
  1311  4921 209c4a             	jsr gf_addq
  1312  4924 a2c800             	ldx #gf_p3
  1313  4927 209c4a             	jsr gf_addq
  1314  492a 20e74a             	jsr gf_asrq
  1315  492d a2d800             	ldx #gf_mx
  1316  4930 208b4a             	jsr gf_stq
  1317  4933 a2a800             	ldx #gf_t
  1318  4936 20b64a             	jsr gf_subq			; middle - e
  1319  4939 a2d000             	ldx #gf_mn
  1320  493c 208b4a             	jsr gf_stq
  1321  493f a2d800             	ldx #gf_mx
  1322  4942 207a4a             	jsr gf_ldq
  1323  4945 a2a800             	ldx #gf_t
  1324  4948 209c4a             	jsr gf_addq			; middle + e
  1325                          @range:
  1326                          	; Q = the max: the range is max - min
  1327  494b a2d000             	ldx #gf_mn
  1328  494e 20b64a             	jsr gf_subq
  1329  4951 a08c07             	ldy #D_GRANGE
  1330  4954 a2a000             	ldx #gf_q
  1331  4957 20f54a             	jsr gf_xput
  1332  495a a08407             	ldy #D_GMIN
  1333  495d a2d000             	ldx #gf_mn
  1334  4960 20f54a             	jsr gf_xput
  1335  4963 6480               	stz gf_k			; the shift that brings it under 65536
  1336                          @sh:
  1337  4965 a5a2               	lda gf_q+2
  1338  4967 05a4               	ora gf_q+4
  1339  4969 05a6               	ora gf_q+6
  1340  496b f00c               	beq @sd
  1341  496d 46a6               	lsr gf_q+6
  1342  496f 66a4               	ror gf_q+4
  1343  4971 66a2               	ror gf_q+2
  1344  4973 66a0               	ror gf_q
  1345  4975 e680               	inc gf_k
  1346  4977 80ec               	bra @sh
  1347                          @sd:
  1348  4979 a580               	lda gf_k
  1349  497b a07407             	ldy #D_GSHIFT
  1350  497e 9738               	sta [a6],y
  1351  4980 a5a0               	lda gf_q
  1352  4982 a07607             	ldy #D_GRNG16
  1353  4985 9738               	sta [a6],y
  1354  4987 a9ff00             	lda #$ff
  1355  498a a06607e2209738c2...	+STDB D_GRAD
  1356  4993 a518               	lda d6
  1357  4995 d005               	bne @c
  1358  4997 20f043             	jsr fillrect_core
  1359  499a 8003               	bra @done
  1360                          @c:
  1361  499c 203144             	jsr ellipse_core		; (D6 = 1: filled)
  1362                          @done:
  1363  499f a06607e220a90097...	+CLRDB D_GRAD
  1364  49aa 60                 	rts
  1365                          ; FACC * 4096, rounded -> D1
  1366                          @fix:
  1367  49ab a90010             	lda #4096
  1368  49ae 206c46             	jsr gf_argn
  1369  49b1 a24200             	ldx #FP_MUL-IO
  1370  49b4 209946             	jsr gf_fx
  1371  49b7 a92700             	lda #X+7
  1372  49ba a25200             	ldx #FP_FUNC-IO
  1373  49bd 209c46             	jsr gf_fa
  1374  49c0 a25400             	ldx #FP_ISAVEC-IO
  1375  49c3 209946             	jsr gf_fx
  1376  49c6 afd8fc1b           	lda FPINT
  1377  49ca 8504               	sta d1
  1378  49cc afdafc1b           	lda FPINT+2
  1379  49d0 8506               	sta d1+2
  1380  49d2 60                 	rts
  1381                          ; the channel in bits 8-11 of A, 0-15, made 0-255
  1382                          @n17:
  1383  49d3 eb                 	xba
  1384  49d4 290f00             	and #15
  1385  49d7 8584               	sta gf_sg
  1386  49d9 0a                 	asl
  1387  49da 0a                 	asl
  1388  49db 0a                 	asl
  1389  49dc 0a                 	asl
  1390  49dd 0584               	ora gf_sg
  1391  49df 60                 	rts
  1392                          ; Q = the min (gf_mf = 0) or max ($8000) of x0*dx and x1*dx, plus that of y0*dy and y1*dy
  1393                          @mm:
  1394  49e0 a2b000             	ldx #gf_p0
  1395  49e3 207a4a             	jsr gf_ldq
  1396  49e6 a2b800             	ldx #gf_p1
  1397  49e9 20724a             	jsr gf_mmq
  1398  49ec a2a800             	ldx #gf_t
  1399  49ef 208b4a             	jsr gf_stq
  1400  49f2 a2c000             	ldx #gf_p2
  1401  49f5 207a4a             	jsr gf_ldq
  1402  49f8 a2c800             	ldx #gf_p3
  1403  49fb 20724a             	jsr gf_mmq
  1404  49fe a2a800             	ldx #gf_t
  1405  4a01 4c9c4a             	jmp gf_addq
  1406                          ; Q (a 64 bit integer) squared, as a float in FACC
  1407                          @sq:
  1408  4a04 a20600             	ldx #6
  1409                          @sl:
  1410  4a07 b5a0               	lda gf_q,x
  1411  4a09 9fd8fc1b           	sta FPINT,x
  1412  4a0d ca                 	dex
  1413  4a0e ca                 	dex
  1414  4a0f 10f6               	bpl @sl
  1415  4a11 a24700             	ldx #FP_ILOAD-IO
  1416  4a14 209946             	jsr gf_fx
  1417  4a17 20e646             	jsr gf_a2r
  1418  4a1a a24200             	ldx #FP_MUL-IO
  1419  4a1d 4c9946             	jmp gf_fx
  1420                          
  1421                          ; Q (gf_q, 64 bits) = the long at X (32 bits, signed) * the word at D_yy(A6) (Y = yy,
  1422                          ; signed)
  1423                          gf_m64:
  1424  4a20 6484               	stz gf_sg
  1425  4a22 b500               	lda 0,x
  1426  4a24 8560               	sta rt_x
  1427  4a26 b502               	lda 2,x
  1428  4a28 8562               	sta rt_x+2
  1429  4a2a 1011               	bpl @a
  1430  4a2c 38a90000e5608560...	+NEG32 rt_x
  1431  4a3b e684               	inc gf_sg
  1432                          @a:
  1433  4a3d 6466               	stz rt_y+2
  1434  4a3f b738               	lda [a6],y
  1435  4a41 1006               	bpl @b
  1436  4a43 49ffff             	eor #$ffff
  1437  4a46 1a                 	inc
  1438  4a47 e684               	inc gf_sg
  1439                          @b:
  1440  4a49 8564               	sta rt_y
  1441  4a4b 20f600             	jsr rt_mulu32
  1442  4a4e a20600             	ldx #6
  1443                          @c:
  1444  4a51 b568               	lda rt_r,x
  1445  4a53 95a0               	sta gf_q,x
  1446  4a55 ca                 	dex
  1447  4a56 ca                 	dex
  1448  4a57 10f8               	bpl @c
  1449  4a59 a584               	lda gf_sg
  1450  4a5b 4a                 	lsr
  1451  4a5c 9013               	bcc @r
  1452  4a5e a20000             	ldx #0				; Q = -Q
  1453  4a61 38                 	sec
  1454                          @n:
  1455  4a62 a90000             	lda #0
  1456  4a65 f5a0               	sbc gf_q,x
  1457  4a67 95a0               	sta gf_q,x
  1458  4a69 e8                 	inx
  1459  4a6a e8                 	inx
  1460  4a6b 8a                 	txa
  1461  4a6c 290800             	and #8
  1462  4a6f f0f1               	beq @n
  1463                          @r:
  1464  4a71 60                 	rts
  1465                          
  1466                          ; Q = the smaller (gf_mf = 0) or the larger (gf_mf = $8000) of Q and the 64 bits at X
  1467                          ; (signed)
  1468                          gf_mmq:
  1469  4a72 20d04a             	jsr gf_cmpq
  1470  4a75 4596               	eor gf_mf
  1471  4a77 1001               	bpl gf_ldq
  1472  4a79 60                 	rts
  1473                          ; Q = the 64 bits at X (direct page)
  1474                          gf_ldq:
  1475  4a7a b500               	lda 0,x
  1476  4a7c 85a0               	sta gf_q
  1477  4a7e b502               	lda 2,x
  1478  4a80 85a2               	sta gf_q+2
  1479  4a82 b504               	lda 4,x
  1480  4a84 85a4               	sta gf_q+4
  1481  4a86 b506               	lda 6,x
  1482  4a88 85a6               	sta gf_q+6
  1483  4a8a 60                 	rts
  1484                          ; the 64 bits at X = Q
  1485                          gf_stq:
  1486  4a8b a5a0               	lda gf_q
  1487  4a8d 9500               	sta 0,x
  1488  4a8f a5a2               	lda gf_q+2
  1489  4a91 9502               	sta 2,x
  1490  4a93 a5a4               	lda gf_q+4
  1491  4a95 9504               	sta 4,x
  1492  4a97 a5a6               	lda gf_q+6
  1493  4a99 9506               	sta 6,x
  1494  4a9b 60                 	rts
  1495                          ; Q = Q + the 64 bits at X
  1496                          gf_addq:
  1497  4a9c 18                 	clc
  1498  4a9d a5a0               	lda gf_q
  1499  4a9f 7500               	adc 0,x
  1500  4aa1 85a0               	sta gf_q
  1501  4aa3 a5a2               	lda gf_q+2
  1502  4aa5 7502               	adc 2,x
  1503  4aa7 85a2               	sta gf_q+2
  1504  4aa9 a5a4               	lda gf_q+4
  1505  4aab 7504               	adc 4,x
  1506  4aad 85a4               	sta gf_q+4
  1507  4aaf a5a6               	lda gf_q+6
  1508  4ab1 7506               	adc 6,x
  1509  4ab3 85a6               	sta gf_q+6
  1510  4ab5 60                 	rts
  1511                          ; Q = Q - the 64 bits at X
  1512                          gf_subq:
  1513  4ab6 38                 	sec
  1514  4ab7 a5a0               	lda gf_q
  1515  4ab9 f500               	sbc 0,x
  1516  4abb 85a0               	sta gf_q
  1517  4abd a5a2               	lda gf_q+2
  1518  4abf f502               	sbc 2,x
  1519  4ac1 85a2               	sta gf_q+2
  1520  4ac3 a5a4               	lda gf_q+4
  1521  4ac5 f504               	sbc 4,x
  1522  4ac7 85a4               	sta gf_q+4
  1523  4ac9 a5a6               	lda gf_q+6
  1524  4acb f506               	sbc 6,x
  1525  4acd 85a6               	sta gf_q+6
  1526  4acf 60                 	rts
  1527                          ; N set (and bit 15 of A) if Q < the 64 bits at X (signed)
  1528                          gf_cmpq:
  1529  4ad0 38                 	sec
  1530  4ad1 a5a0               	lda gf_q
  1531  4ad3 f500               	sbc 0,x
  1532  4ad5 a5a2               	lda gf_q+2
  1533  4ad7 f502               	sbc 2,x
  1534  4ad9 a5a4               	lda gf_q+4
  1535  4adb f504               	sbc 4,x
  1536  4add a5a6               	lda gf_q+6
  1537  4adf f506               	sbc 6,x
  1538  4ae1 5003               	bvc @v
  1539  4ae3 490080             	eor #$8000
  1540                          @v:
  1541  4ae6 60                 	rts
  1542                          ; Q = Q / 2 (signed)
  1543                          gf_asrq:
  1544  4ae7 a5a6               	lda gf_q+6
  1545  4ae9 c90080             	cmp #$8000
  1546  4aec 66a6               	ror gf_q+6
  1547  4aee 66a4               	ror gf_q+4
  1548  4af0 66a2               	ror gf_q+2
  1549  4af2 66a0               	ror gf_q
  1550  4af4 60                 	rts
  1551                          ; the 64 bits at D_yy(A6) (Y = yy) = the 64 bits at X (direct page)
  1552                          gf_xput:
  1553  4af5 a90400             	lda #4
  1554  4af8 8584               	sta gf_sg
  1555                          @l:
  1556  4afa b500               	lda 0,x
  1557  4afc 9738               	sta [a6],y
  1558  4afe e8                 	inx
  1559  4aff e8                 	inx
  1560  4b00 c8                 	iny
  1561  4b01 c8                 	iny
  1562  4b02 c684               	dec gf_sg
  1563  4b04 d0f4               	bne @l
  1564  4b06 60                 	rts
  1565                          ; the 64 bits at X (direct page) = the 64 bits at D_yy(A6) (Y = yy)
  1566                          gf_xget:
  1567  4b07 a90400             	lda #4
  1568  4b0a 8584               	sta gf_sg
  1569                          @l:
  1570  4b0c b738               	lda [a6],y
  1571  4b0e 9500               	sta 0,x
  1572  4b10 e8                 	inx
  1573  4b11 e8                 	inx
  1574  4b12 c8                 	iny
  1575  4b13 c8                 	iny
  1576  4b14 c684               	dec gf_sg
  1577  4b16 d0f4               	bne @l
  1578  4b18 60                 	rts
  1579                          
  1580                          ; the gradient's color at (D2, D3) -> D0 (a 4096 color pixel, not swapped: see the top).
  1581                          ; keeps everything else
  1582                          gradpix:
  1583  4b19 a508               	lda d2
  1584  4b1b 8560               	sta rt_x
  1585  4b1d a06807             	ldy #D_GDX
  1586  4b20 b738               	lda [a6],y
  1587  4b22 8564               	sta rt_y
  1588  4b24 203100             	jsr rt_muls16
  1589  4b27 a56885a0a56a85a2   	+MOV32 rt_r,gf_q
  1590  4b2f a50c               	lda d3
  1591  4b31 8560               	sta rt_x
  1592  4b33 a06a07             	ldy #D_GDY
  1593  4b36 b738               	lda [a6],y
  1594  4b38 8564               	sta rt_y
  1595  4b3a 203100             	jsr rt_muls16
  1596  4b3d 18a5a0656885a0a5...	+ADD32 rt_r,gf_q		; the value here (64 bits)
  1597  4b4a a5a2               	lda gf_q+2
  1598  4b4c c90080             	cmp #$8000
  1599  4b4f a90000             	lda #0
  1600  4b52 9001               	bcc @x
  1601  4b54 3a                 	dec
  1602                          @x:
  1603  4b55 85a4               	sta gf_q+4
  1604  4b57 85a6               	sta gf_q+6
  1605  4b59 a20000             	ldx #0				; how far along from the start
  1606  4b5c a08407             	ldy #D_GMIN
  1607  4b5f 38                 	sec
  1608                          @s:
  1609  4b60 b5a0               	lda gf_q,x
  1610  4b62 f738               	sbc [a6],y
  1611  4b64 95a0               	sta gf_q,x
  1612  4b66 c8                 	iny
  1613  4b67 c8                 	iny
  1614  4b68 e8                 	inx
  1615  4b69 e8                 	inx
  1616  4b6a 8a                 	txa
  1617  4b6b 290800             	and #8
  1618  4b6e f0f0               	beq @s
  1619  4b70 a5a6               	lda gf_q+6
  1620  4b72 1008               	bpl @p
  1621  4b74 64a0               	stz gf_q
  1622  4b76 64a2               	stz gf_q+2
  1623  4b78 64a4               	stz gf_q+4
  1624  4b7a 64a6               	stz gf_q+6
  1625                          @p:
  1626  4b7c a20000             	ldx #0				; no further than the end
  1627  4b7f a08c07             	ldy #D_GRANGE
  1628  4b82 38                 	sec
  1629                          @c:
  1630  4b83 b738               	lda [a6],y
  1631  4b85 f5a0               	sbc gf_q,x
  1632  4b87 c8                 	iny
  1633  4b88 c8                 	iny
  1634  4b89 e8                 	inx
  1635  4b8a e8                 	inx
  1636  4b8b 8a                 	txa
  1637  4b8c 290800             	and #8
  1638  4b8f f0f2               	beq @c
  1639  4b91 b009               	bcs @q
  1640  4b93 a08c07             	ldy #D_GRANGE
  1641  4b96 a2a000             	ldx #gf_q
  1642  4b99 20074b             	jsr gf_xget
  1643                          @q:
  1644  4b9c 6486               	stz gf_f			; the fraction, 0-256
  1645  4b9e a07607             	ldy #D_GRNG16
  1646  4ba1 b738               	lda [a6],y
  1647  4ba3 f033               	beq @f
  1648  4ba5 8564               	sta rt_y
  1649  4ba7 a07407             	ldy #D_GSHIFT			; shift right: then it's under 65536
  1650  4baa b738               	lda [a6],y
  1651  4bac aa                 	tax
  1652                          @sl:
  1653  4bad ca                 	dex
  1654  4bae 300a               	bmi @sd
  1655  4bb0 46a6               	lsr gf_q+6
  1656  4bb2 66a4               	ror gf_q+4
  1657  4bb4 66a2               	ror gf_q+2
  1658  4bb6 66a0               	ror gf_q
  1659  4bb8 80f3               	bra @sl
  1660                          @sd:
  1661  4bba a5a0               	lda gf_q			; (that, 16 bits) << 8 / the range
  1662  4bbc eb                 	xba
  1663  4bbd aa                 	tax
  1664  4bbe 2900ff             	and #$ff00
  1665  4bc1 8560               	sta rt_x
  1666  4bc3 8a                 	txa
  1667  4bc4 29ff00             	and #$00ff
  1668  4bc7 8562               	sta rt_x+2
  1669  4bc9 206300             	jsr rt_divu16
  1670  4bcc a568               	lda rt_r
  1671  4bce c90101             	cmp #257
  1672  4bd1 9003               	bcc @fs
  1673  4bd3 a90001             	lda #256
  1674                          @fs:
  1675  4bd6 8586               	sta gf_f
  1676                          @f:
  1677                          	; the dither for this pixel
  1678  4bd8 a50c               	lda d3
  1679  4bda 290300             	and #3
  1680  4bdd 0a                 	asl
  1681  4bde 0a                 	asl
  1682  4bdf 8580               	sta gf_k
  1683  4be1 a508               	lda d2
  1684  4be3 290300             	and #3
  1685  4be6 0580               	ora gf_k
  1686  4be8 aa                 	tax
  1687  4be9 a90800             	lda #8				; no dither: round to the nearest level
  1688  4bec 8588               	sta gf_dt
  1689  4bee a08207b73829ff00   	+LDDB D_NODITHER
  1690  4bf6 d008               	bne @nd
  1691  4bf8 bd4f4c             	lda gf_bayer,x
  1692  4bfb 29ff00             	and #$00ff
  1693  4bfe 8588               	sta gf_dt
  1694                          @nd:
  1695                          	; each channel: start + (end - start) * f / 256, then 8 bits -> 4
  1696  4c00 6400               	stz d0				; the pixel
  1697  4c02 6402               	stz d0+2
  1698  4c04 a20000             	ldx #0
  1699                          @ch:
  1700  4c07 da                 	phx
  1701  4c08 8a                 	txa
  1702  4c09 0a                 	asl
  1703  4c0a 697c07             	adc #D_GDR
  1704  4c0d a8                 	tay
  1705  4c0e b738               	lda [a6],y
  1706  4c10 8560               	sta rt_x
  1707  4c12 a586               	lda gf_f
  1708  4c14 8564               	sta rt_y
  1709  4c16 203100             	jsr rt_muls16
  1710  4c19 a569               	lda rt_r+1			; (asr 8, the low word)
  1711  4c1b 8580               	sta gf_k
  1712  4c1d a301               	lda 1,s
  1713  4c1f 18                 	clc
  1714  4c20 697807             	adc #D_GC1
  1715  4c23 a8                 	tay
  1716  4c24 b738               	lda [a6],y
  1717  4c26 29ff00             	and #$00ff
  1718  4c29 18                 	clc
  1719  4c2a 6580               	adc gf_k
  1720  4c2c 18                 	clc
  1721  4c2d 6588               	adc gf_dt			; dither
  1722  4c2f 4a                 	lsr
  1723  4c30 4a                 	lsr
  1724  4c31 4a                 	lsr
  1725  4c32 4a                 	lsr
  1726  4c33 c91000             	cmp #16
  1727  4c36 9003               	bcc @cc
  1728  4c38 a90f00             	lda #15
  1729                          @cc:
  1730  4c3b 8580               	sta gf_k
  1731  4c3d a500               	lda d0
  1732  4c3f 0a                 	asl
  1733  4c40 0a                 	asl
  1734  4c41 0a                 	asl
  1735  4c42 0a                 	asl
  1736  4c43 0580               	ora gf_k
  1737  4c45 8500               	sta d0
  1738  4c47 fa                 	plx
  1739  4c48 e8                 	inx
  1740  4c49 e00300             	cpx #3
  1741  4c4c d0b9               	bne @ch
  1742  4c4e 60                 	rts
  1743                          gf_bayer:
  1744  4c4f 0008020a0c040e06...	!byte 0,8,2,10, 12,4,14,6, 3,11,1,9, 15,7,13,5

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
    37  4c5f a02800b7388520c8...	+LDD32 D_CURLIN,a0
    38  4c6c a00200             	ldy #LNUM
    39  4c6f b720               	lda [a0],y
    40  4c71 c8                 	iny
    41  4c72 c8                 	iny
    42  4c73 3720               	and [a0],y
    43  4c75 1a                 	inc				; DIRECT ($ffffffff)?
    44  4c76 d006               	bne +
    45  4c78 a918004ccf1a       	+ERROR E_ID
    46  4c7e 206d53             +	jsr df_peek
    47  4c81 a2cc00             	ldx #TK_FN
    48  4c84 c9cc00             	cmp #TK_FN
    49  4c87 f00e               	beq @ok
    50  4c89 a2c000             	ldx #TK_PROC
    51  4c8c c9c000             	cmp #TK_PROC
    52  4c8f f006               	beq @ok
    53                          @sn:
    54  4c91 a900004ccf1a       	+ERROR E_SN
    55                          @ok:
    56  4c97 8618               	stx d6
    57  4c99 641a               	stz d6+2
    58  4c9b e634d002e636       	+INC32 a5
    59  4ca1 d418               	pei (d6)
    60  4ca3 20cb31             	jsr getname
    61  4ca6 68                 	pla
    62  4ca7 8518               	sta d6
    63  4ca9 641a               	stz d6+2
    64  4cab c9c000             	cmp #TK_PROC
    65  4cae d007               	bne @k
    66  4cb0 a90500             	lda #K_PROC
    67  4cb3 851c               	sta d7
    68  4cb5 641e               	stz d7+2
    69                          @k:
    70  4cb7 a51c               	lda d7
    71  4cb9 094000             	ora #$40
    72  4cbc 851c               	sta d7
    73  4cbe d418               	pei (d6)
    74  4cc0 20a832             	jsr findvar
    75  4cc3 a5200522           	+TST32 a0
    76  4cc7 f005               	beq @new
    77  4cc9 205633             	jsr vardata
    78  4ccc 800d               	bra @set
    79                          @new:
    80  4cce a908008518a90000...	+LDI32 8,d6
    81  4cd8 209333             	jsr newvar
    82                          @set:
    83  4cdb 68                 	pla
    84  4cdc 8518               	sta d6
    85  4cde 641a               	stz d6+2
    86  4ce0 a534               	lda a5				; the parameters, then = expression or the body
    87  4ce2 8724               	sta [a1]
    88  4ce4 a00200             	ldy #2
    89  4ce7 a536               	lda a5+2
    90  4ce9 9724               	sta [a1],y
    91  4ceb a02800             	ldy #D_CURLIN
    92  4cee b738               	lda [a6],y
    93  4cf0 aa                 	tax
    94  4cf1 c8                 	iny
    95  4cf2 c8                 	iny
    96  4cf3 b738               	lda [a6],y
    97  4cf5 a00600             	ldy #6
    98  4cf8 9724               	sta [a1],y
    99  4cfa 88                 	dey
   100  4cfb 88                 	dey
   101  4cfc 8a                 	txa
   102  4cfd 9724               	sta [a1],y
   103                          	; past the parameters
   104  4cff 206d53             	jsr df_peek
   105  4d02 c92800             	cmp #'('
   106  4d05 d014               	bne @np
   107                          @pp:
   108  4d07 a73429ff00         	+GETC a5
   109  4d0c aa                 	tax
   110  4d0d e634d002e636       	+INC32 a5
   111  4d13 8a                 	txa
   112  4d14 f028               	beq @sn1
   113  4d16 c92900             	cmp #')'
   114  4d19 d0ec               	bne @pp
   115                          @np:
   116  4d1b 206d53             	jsr df_peek
   117  4d1e c93d00             	cmp #'='
   118  4d21 d021               	bne @multi
   119  4d23 a518               	lda d6
   120  4d25 c9c000             	cmp #TK_PROC
   121  4d28 f014               	beq @sn1
   122  4d2a a5348520a5368522   	+MOV32 a5,a0			; one line: nothing to run here
   123  4d32 20e00e             	jsr skipstmt
   124  4d35 a5208534a5228536   	+MOV32 a0,a5
   125  4d3d 60                 	rts
   126                          @sn1:
   127  4d3e a900004ccf1a       	+ERROR E_SN
   128                          @multi:
   129                          	; running into a multi-line definition: go past its END FN / END PROC
   130  4d44 a5348520a5368522   	+MOV32 a5,a0
   131  4d4c a02800b7388524c8...	+LDD32 D_CURLIN,a1
   132  4d59 64146416           	+CLR32 d5			; block IF depth
   133  4d5d 20e00e             	jsr skipstmt
   134                          @l:
   135  4d60 20320f             	jsr nextstmt
   136  4d63 a500               	lda d0
   137  4d65 3077               	bmi @df
   138  4d67 207653             	jsr df_pk0
   139  4d6a c98a00             	cmp #TK_IF
   140  4d6d f04a               	beq @if
   141  4d6f c9a300             	cmp #TK_ENDIF
   142  4d72 f057               	beq @endif
   143  4d74 c98000             	cmp #TK_END
   144  4d77 d060               	bne @n
   145  4d79 a5140516           	+TST32 d5
   146  4d7d d05a               	bne @n
   147  4d7f a00100             	ldy #1
   148                          @e:
   149  4d82 b720               	lda [a0],y
   150  4d84 29ff00             	and #$00ff
   151  4d87 c8                 	iny
   152  4d88 c92000             	cmp #' '
   153  4d8b f0f5               	beq @e
   154  4d8d c518               	cmp d6
   155  4d8f d048               	bne @n
   156  4d91 98                 	tya				; found: carry on after it
   157  4d92 18                 	clc
   158  4d93 6520               	adc a0
   159  4d95 8534               	sta a5
   160  4d97 a522               	lda a0+2
   161  4d99 690000             	adc #0
   162  4d9c 8536               	sta a5+2
   163  4d9e a02800a5249738c8...	+STD32 a1,D_CURLIN
   164  4dab a05800e220a90097...	+CLRDB D_SLIF
   165  4db6 4c4619             	jmp after_stmt
   166                          @if:
   167  4db9 20bb25             	jsr isblockif
   168  4dbc a500               	lda d0
   169  4dbe d006               	bne @ie
   170  4dc0 e614d002e616       	+INC32 d5
   171                          @ie:
   172  4dc6 20220f             	jsr skipeol
   173  4dc9 8095               	bra @l
   174                          @endif:
   175  4dcb a5140516           	+TST32 d5
   176  4dcf f008               	beq @n
   177  4dd1 a514d002c616c614   	+DEC32 d5
   178                          @n:
   179  4dd9 20e00e             	jsr skipstmt
   180  4ddc 8082               	bra @l
   181                          @df:
   182  4dde a91b004ccf1a       	+ERROR E_DF
   183                          
   184                          ; the definition of FN/PROC D_NAME of kind D7 ($40 set) -> A1 = its data (pointer to the
   185                          ; parameters, line). If it hasn't been DEFined yet, it's looked for in the program
   186                          udef:
   187  4de4 20a832             	jsr findvar
   188  4de7 a5200522           	+TST32 a0
   189  4deb f003               	beq +
   190  4ded 4c5633             	jmp vardata
   191  4df0 d41ad418           +	+PUSH32 d6
   192  4df4 d41ed41c           	+PUSH32 d7
   193  4df8 a9cc00             	lda #TK_FN
   194  4dfb a61c               	ldx d7
   195  4dfd e04500             	cpx #$40+K_PROC
   196  4e00 d003               	bne +
   197  4e02 a9c000             	lda #TK_PROC
   198  4e05 8518               +	sta d6
   199  4e07 641a               	stz d6+2
   200  4e09 18a5386900408524...	+LEAD D_SIZE,a1
   201                          @l:
   202  4e18 a724               	lda [a1]
   203  4e1a d012               	bne +
   204  4e1c 68851c68851e       	+POP32 d7
   205  4e22 68851868851a       	+POP32 d6
   206  4e28 a915004ccf1a       	+ERROR E_UF
   207  4e2e 18                 +	clc
   208  4e2f a524               	lda a1
   209  4e31 690600             	adc #LH
   210  4e34 8520               	sta a0
   211  4e36 a526               	lda a1+2
   212  4e38 690000             	adc #0
   213  4e3b 8522               	sta a0+2
   214  4e3d 207653             	jsr df_pk0
   215  4e40 c9b800             	cmp #TK_DEF
   216  4e43 d018               	bne @nx
   217  4e45 e620d002e622       	+INC32 a0
   218  4e4b 207653             	jsr df_pk0
   219  4e4e c518               	cmp d6
   220  4e50 d00b               	bne @nx
   221  4e52 e620d002e622       	+INC32 a0
   222  4e58 207653             	jsr df_pk0
   223  4e5b 800e               	bra @nm
   224                          @nx:
   225  4e5d a724               	lda [a1]
   226  4e5f 18                 	clc
   227  4e60 6524               	adc a1
   228  4e62 8524               	sta a1
   229  4e64 9002               	bcc +
   230  4e66 e626               	inc a1+2
   231  4e68 4c184e             +	jmp @l
   232                          @nm:
   233                          	; the same name? (a3 = a0 - D_NAME, so [a3],y and [a6],y go side by side)
   234  4e6b 38                 	sec
   235  4e6c a520               	lda a0
   236  4e6e e96000             	sbc #D_NAME
   237  4e71 852c               	sta a3
   238  4e73 a522               	lda a0+2
   239  4e75 e90000             	sbc #0
   240  4e78 852e               	sta a3+2
   241  4e7a a05e00b738         	+LDD D_NAMELEN
   242  4e7f 18                 	clc
   243  4e80 696000             	adc #D_NAME
   244  4e83 858e               	sta df_t
   245  4e85 a06000             	ldy #D_NAME
   246                          @c:
   247  4e88 b72c               	lda [a3],y
   248  4e8a 5738               	eor [a6],y
   249  4e8c 29ff00             	and #$00ff
   250  4e8f d0cc               	bne @nx
   251  4e91 c8                 	iny
   252  4e92 c48e               	cpy df_t
   253  4e94 d0f2               	bne @c
   254  4e96 98                 	tya
   255  4e97 18                 	clc
   256  4e98 652c               	adc a3
   257  4e9a 8520               	sta a0
   258  4e9c a52e               	lda a3+2
   259  4e9e 690000             	adc #0
   260  4ea1 8522               	sta a0+2
   261  4ea3 a72029ff00         	+GETC a0			; the name has to end here
   262  4ea8 8500               	sta d0
   263  4eaa 209b0e             	jsr isalpha
   264  4ead 90ae               	bcc @nx
   265  4eaf a72029ff00         	+GETC a0
   266  4eb4 8500               	sta d0
   267  4eb6 20b50e             	jsr isdigit
   268  4eb9 90a2               	bcc @nx
   269                          	; and have the same type
   270  4ebb a72029ff00         	+GETC a0
   271  4ec0 a20400             	ldx #K_STR
   272  4ec3 c92400             	cmp #'$'
   273  4ec6 f015               	beq @s3
   274  4ec8 a20100             	ldx #K_INT
   275  4ecb c92500             	cmp #'%'
   276  4ece f00d               	beq @s3
   277  4ed0 a20200             	ldx #K_LONG
   278  4ed3 c92600             	cmp #'&'
   279  4ed6 f005               	beq @s3
   280  4ed8 a20300             	ldx #K_FLT
   281  4edb 8006               	bra @s4
   282                          @s3:
   283  4edd e620d002e622       	+INC32 a0			; past the suffix
   284                          @s4:
   285  4ee3 a518               	lda d6
   286  4ee5 c9c000             	cmp #TK_PROC
   287  4ee8 d008               	bne @s5
   288  4eea e00300             	cpx #K_FLT			; a PROC name has no suffix
   289  4eed d00b               	bne @nx2
   290  4eef a20500             	ldx #K_PROC
   291                          @s5:
   292  4ef2 8a                 	txa
   293  4ef3 094000             	ora #$40
   294  4ef6 c51c               	cmp d7
   295  4ef8 f003               	beq +
   296                          @nx2:
   297  4efa 4c5d4e             	jmp @nx
   298                          +	; found: remember it
   299  4efd d422d420           	+PUSH32 a0
   300  4f01 d426d424           	+PUSH32 a1
   301  4f05 a908008518a90000...	+LDI32 8,d6
   302  4f0f 209333             	jsr newvar
   303  4f12 68852868852a       	+POP32 a2
   304  4f18 688520688522       	+POP32 a0
   305  4f1e a520               	lda a0
   306  4f20 8724               	sta [a1]
   307  4f22 a00200             	ldy #2
   308  4f25 a522               	lda a0+2
   309  4f27 9724               	sta [a1],y
   310  4f29 c8                 	iny
   311  4f2a c8                 	iny
   312  4f2b a528               	lda a2
   313  4f2d 9724               	sta [a1],y
   314  4f2f c8                 	iny
   315  4f30 c8                 	iny
   316  4f31 a52a               	lda a2+2
   317  4f33 9724               	sta [a1],y
   318  4f35 68851c68851e       	+POP32 d7
   319  4f3b 68851868851a       	+POP32 d6
   320  4f41 60                 	rts
   321                          
   322                          ; FNname[(arg, ...)]: a user function
   323                          fn_user:
   324  4f42 20cb31             	jsr getname
   325  4f45 a51c               	lda d7
   326  4f47 094000             	ora #$40
   327  4f4a 851c               	sta d7
   328  4f4c a90100             	lda #1
   329  4f4f 801a               	bra df_uc
   330                          
   331                          ; PROCname[(arg, ...)]: run a procedure
   332                          st_proc:
   333  4f51 20cb31             	jsr getname
   334  4f54 a51c               	lda d7
   335  4f56 c90300             	cmp #K_FLT			; no suffix
   336  4f59 f006               	beq +
   337  4f5b a900004ccf1a       	+ERROR E_SN
   338  4f61 a94500             +	lda #$40+K_PROC
   339  4f64 851c               	sta d7
   340  4f66 641e               	stz d7+2
   341  4f68 a90200             	lda #2
   342                          df_uc:
   343  4f6b 8514               	sta d5
   344  4f6d 6416               	stz d5+2
   345                          	; fall into ucall
   346                          
   347                          ; call FN/PROC D_NAME (kind D7, $40 set; D5 = 1 FN, 2 PROC), A5 at its arguments
   348                          ucall:
   349  4f6f d414               	pei (d5)
   350  4f71 20e44d             	jsr udef			; -> A1
   351  4f74 68                 	pla
   352  4f75 8514               	sta d5
   353  4f77 3b                 	tsc				; the frame
   354  4f78 38                 	sec
   355  4f79 e98802             	sbc #FN_XSIZE
   356  4f7c 1b                 	tcs
   357  4f7d 20a452             	jsr df_setfp
   358  4f80 a0d001             	ldy #FN_TYPE
   359  4f83 a514               	lda d5
   360  4f85 9780               	sta [df_fp],y
   361  4f87 a00400             	ldy #FN_CNT
   362  4f8a a90000             	lda #0
   363  4f8d 9780               	sta [df_fp],y
   364  4f8f a51c               	lda d7
   365  4f91 293f00             	and #$3f
   366  4f94 a00600             	ldy #FN_KIND
   367  4f97 9780               	sta [df_fp],y
   368  4f99 a23400             	ldx #a5
   369  4f9c a00800             	ldy #FN_CALLER
   370  4f9f 20ce52             	jsr df_putl
   371  4fa2 a00400             	ldy #4
   372  4fa5 b724               	lda [a1],y
   373  4fa7 8540               	sta t0
   374  4fa9 c8                 	iny
   375  4faa c8                 	iny
   376  4fab b724               	lda [a1],y
   377  4fad 8542               	sta t0+2
   378  4faf a24000             	ldx #t0
   379  4fb2 a0d401             	ldy #FN_LINE
   380  4fb5 20ce52             	jsr df_putl
   381  4fb8 a724               	lda [a1]			; the definition
   382  4fba 8534               	sta a5
   383  4fbc a00200             	ldy #2
   384  4fbf b724               	lda [a1],y
   385  4fc1 8536               	sta a5+2
   386                          	; the parameter names
   387  4fc3 206d53             	jsr df_peek
   388  4fc6 c92800             	cmp #'('
   389  4fc9 d064               	bne @np
   390  4fcb e634d002e636       	+INC32 a5
   391                          @pl:
   392  4fd1 20b252             	jsr df_cnt
   393  4fd4 c90800             	cmp #FN_MAX
   394  4fd7 b078               	bcs @sn
   395  4fd9 20cb31             	jsr getname
   396  4fdc 20a452             	jsr df_setfp
   397  4fdf 20b252             	jsr df_cnt
   398  4fe2 20b852             	jsr df_ent			; A0 = the entry
   399  4fe5 a05e00b738         	+LDD D_NAMELEN
   400  4fea eb                 	xba				; kind.b, namelen.b
   401  4feb 051c               	ora d7
   402  4fed a00400             	ldy #4
   403  4ff0 9720               	sta [a0],y
   404  4ff2 a05e00b738         	+LDD D_NAMELEN			; the name (padded to even: the pad is before the data)
   405  4ff7 18                 	clc
   406  4ff8 696000             	adc #D_NAME
   407  4ffb 858e               	sta df_t
   408  4ffd 18                 	clc
   409  4ffe a520               	lda a0
   410  5000 69a6ff             	adc #6-D_NAME
   411  5003 852c               	sta a3
   412  5005 642e               	stz a3+2
   413  5007 a06000             	ldy #D_NAME
   414  500a b738               -	lda [a6],y
   415  500c 972c               	sta [a3],y
   416  500e c8                 	iny
   417  500f c8                 	iny
   418  5010 c48e               	cpy df_t
   419  5012 90f6               	bcc -
   420  5014 20b252             	jsr df_cnt
   421  5017 1a                 	inc
   422  5018 9780               	sta [df_fp],y
   423  501a 206d53             	jsr df_peek
   424  501d aa                 	tax
   425  501e e634d002e636       	+INC32 a5
   426  5024 8a                 	txa
   427  5025 c92c00             	cmp #','
   428  5028 f0a7               	beq @pl
   429  502a c92900             	cmp #')'
   430  502d d022               	bne @sn
   431                          @np:
   432  502f a0d201             	ldy #FN_MULTI
   433  5032 a90000             	lda #0
   434  5035 9780               	sta [df_fp],y
   435  5037 206d53             	jsr df_peek
   436  503a c93d00             	cmp #'='
   437  503d d01e               	bne @mul
   438  503f a0d001             	ldy #FN_TYPE
   439  5042 b780               	lda [df_fp],y
   440  5044 c90200             	cmp #2
   441  5047 f008               	beq @sn
   442  5049 e634d002e636       	+INC32 a5
   443  504f 8014               	bra @ex
   444                          @sn:
   445  5051 a900004ccf1a       	+ERROR E_SN
   446                          @tm:
   447  5057 a903004ccf1a       	+ERROR E_TM
   448                          @mul:
   449  505d a90100             	lda #1				; the body starts after the DEF statement
   450  5060 a0d201             	ldy #FN_MULTI
   451  5063 9780               	sta [df_fp],y
   452                          @ex:
   453  5065 a23400             	ldx #a5
   454  5068 a00c00             	ldy #FN_EXPR
   455  506b 20ce52             	jsr df_putl
   456                          	; the arguments, worked out where the function is used
   457  506e a23400             	ldx #a5
   458  5071 a00800             	ldy #FN_CALLER
   459  5074 20d952             	jsr df_getl
   460  5077 20b252             	jsr df_cnt
   461  507a d003               	bne +
   462  507c 4c0451             	jmp @go
   463  507f a92800850020800e   +	+EXPECT '('
   464  5087 a90000             	lda #0
   465                          @al:
   466  508a 48                 	pha				; the argument's number
   467  508b 205038             	jsr eval
   468  508e 209f52             	jsr df_setfp2
   469  5091 a301               	lda 1,s
   470  5093 20b852             	jsr df_ent			; A0 = the parameter
   471  5096 a00400             	ldy #4
   472  5099 b720               	lda [a0],y
   473  509b 29ff00             	and #$00ff
   474  509e 851c               	sta d7
   475  50a0 641e               	stz d7+2
   476  50a2 205633             	jsr vardata			; A1 = the parameter's data
   477  50a5 a90000             	lda #0				; (a fresh parameter: nothing to free)
   478  50a8 a00600             	ldy #6
   479  50ab 9724               -	sta [a1],y
   480  50ad 88                 	dey
   481  50ae 88                 	dey
   482  50af 10fa               	bpl -
   483  50b1 a51c               	lda d7
   484  50b3 c90400             	cmp #K_STR
   485  50b6 d029               	bne @an
   486  50b8 a08000b738         	+LDD D_VA
   487  50bd c90300             	cmp #T_STR
   488  50c0 d095               	bne @tm
   489  50c2 38                 	sec				; strings are passed as they are
   490  50c3 a524               	lda a1
   491  50c5 e98400             	sbc #D_VA+4
   492  50c8 852c               	sta a3
   493  50ca a526               	lda a1+2
   494  50cc e90000             	sbc #0
   495  50cf 852e               	sta a3+2
   496  50d1 a08400             	ldy #D_VA+4
   497  50d4 b738               -	lda [a6],y
   498  50d6 972c               	sta [a3],y
   499  50d8 c8                 	iny
   500  50d9 c8                 	iny
   501  50da c08c00             	cpy #D_VA+12
   502  50dd d0f5               	bne -
   503  50df 8003               	bra @ad
   504                          @an:
   505  50e1 205337             	jsr assign
   506                          @ad:
   507  50e4 209f52             	jsr df_setfp2
   508  50e7 68                 	pla
   509  50e8 1a                 	inc
   510  50e9 a00400             	ldy #FN_CNT
   511  50ec d780               	cmp [df_fp],y
   512  50ee f00c               	beq @ae
   513  50f0 48                 	pha
   514  50f1 a92c00850020800e   	+EXPECT ','
   515  50f9 68                 	pla
   516  50fa 808e               	bra @al
   517                          @ae:
   518  50fc a92900850020800e   	+EXPECT ')'
   519                          @go:
   520  5104 20a452             	jsr df_setfp
   521  5107 a01407b7388540c8...	+LDD32 D_FNFRAME,t0
   522  5114 a24000             	ldx #t0
   523  5117 a00000             	ldy #FN_PREV
   524  511a 20ce52             	jsr df_putl
   525  511d a01407a5809738c8...	+STD32 df_fp,D_FNFRAME
   526  512a a23400             	ldx #a5
   527  512d a00800             	ldy #FN_CALLER
   528  5130 20ce52             	jsr df_putl
   529  5133 a0d201             	ldy #FN_MULTI
   530  5136 b780               	lda [df_fp],y
   531  5138 d01c               	bne @body
   532                          	; one line: the expression
   533  513a a23400             	ldx #a5
   534  513d a00c00             	ldy #FN_EXPR
   535  5140 20d952             	jsr df_getl
   536  5143 205038             	jsr eval
   537  5146 206d53             	jsr df_peek			; the definition has to end there
   538  5149 f008               	beq +
   539  514b c93a00             	cmp #':'
   540  514e f003               	beq +
   541  5150 82fefe             	brl @sn
   542  5153 82a700             +	brl @end
   543                          @body:
   544                          	; run the body like a program, until RETURN value or END PROC
   545  5156 a90000             	lda #0
   546  5159 201e53             	jsr df_xfer			; save the caller's state
   547  515c 204623             	jsr pushframe
   548  515f a90500             	lda #F_CALL
   549  5162 a00000             	ldy #FR_TYPE
   550  5165 9720               	sta [a0],y
   551  5167 20a452             	jsr df_setfp
   552  516a a06007a5809738c8...	+STD32 df_fp,D_CALLFR
   553  5177 a22000             	ldx #D_TMPPTR			; the caller's temporaries stay put
   554  517a a05807             	ldy #D_TMPBASE
   555  517d 20e452             	jsr df_dd
   556  5180 a21c00             	ldx #D_STRTOP			; and so do the strings it can see
   557  5183 a05c07             	ldy #D_GCFLOOR
   558  5186 20e452             	jsr df_dd
   559  5189 a24000             	ldx #t0
   560  518c a0d401             	ldy #FN_LINE
   561  518f 20d952             	jsr df_getl
   562  5192 a02800a5409738c8...	+STD32 t0,D_CURLIN
   563  519f a23400             	ldx #a5
   564  51a2 a00c00             	ldy #FN_EXPR
   565  51a5 20d952             	jsr df_getl
   566  51a8 a05800e220a90097...	+CLRDB D_SLIF
   567  51b3 208f52             	jsr @run			; comes back at RETURN value / END PROC
   568  51b6 20a452             	jsr df_setfp
   569  51b9 a90100             	lda #1
   570  51bc 201e53             	jsr df_xfer			; and put it back
   571                          	; string parameters given new values in the body own heap blocks: let them go
   572  51bf a00400             	ldy #FN_CNT
   573  51c2 b780               	lda [df_fp],y
   574  51c4 850c               	sta d3
   575  51c6 18                 	clc
   576  51c7 a580               	lda df_fp
   577  51c9 691000             	adc #FN_ENT
   578  51cc 8520               	sta a0
   579  51ce 6422               	stz a0+2
   580                          @fp:
   581  51d0 c60c               	dec d3
   582  51d2 3029               	bmi @end
   583  51d4 a00400             	ldy #4
   584  51d7 b720               	lda [a0],y
   585  51d9 29ff00             	and #$00ff
   586  51dc c90400             	cmp #K_STR
   587  51df d012               	bne @fx
   588  51e1 d40c               	pei (d3)
   589  51e3 d420               	pei (a0)
   590  51e5 205633             	jsr vardata
   591  51e8 20fb79             	jsr freestr
   592  51eb 68                 	pla
   593  51ec 8520               	sta a0
   594  51ee 6422               	stz a0+2
   595  51f0 68                 	pla
   596  51f1 850c               	sta d3
   597                          @fx:
   598  51f3 18                 	clc
   599  51f4 a520               	lda a0
   600  51f6 693800             	adc #FN_ESIZE
   601  51f9 8520               	sta a0
   602  51fb 80d3               	bra @fp
   603                          @end:
   604  51fd 20a452             	jsr df_setfp
   605  5200 a24000             	ldx #t0
   606  5203 a00000             	ldy #FN_PREV
   607  5206 20d952             	jsr df_getl
   608  5209 a01407a5409738c8...	+STD32 t0,D_FNFRAME
   609  5216 a23400             	ldx #a5
   610  5219 a00800             	ldy #FN_CALLER
   611  521c 20d952             	jsr df_getl
   612  521f a00600             	ldy #FN_KIND
   613  5222 b780               	lda [df_fp],y
   614  5224 851c               	sta d7
   615  5226 641e               	stz d7+2
   616  5228 a0d001             	ldy #FN_TYPE
   617  522b b780               	lda [df_fp],y
   618  522d 8514               	sta d5
   619  522f 6416               	stz d5+2
   620  5231 3b                 	tsc				; drop the frame
   621  5232 18                 	clc
   622  5233 698802             	adc #FN_XSIZE
   623  5236 1b                 	tcs
   624  5237 a514               	lda d5
   625  5239 c90200             	cmp #2
   626  523c f04a               	beq @rts			; a PROC gives nothing back
   627                          	; the result as the function's type
   628  523e a08000b738         	+LDD D_VA
   629  5243 a61c               	ldx d7
   630  5245 e00400             	cpx #K_STR
   631  5248 d006               	bne @rn
   632  524a c90300             	cmp #T_STR
   633  524d d03a               	bne @tm2
   634  524f 60                 	rts
   635                          @rn:
   636  5250 c90300             	cmp #T_STR
   637  5253 f034               	beq @tm2
   638  5255 18a5386980008520...	+LEAD D_VA,a0
   639  5264 a51c               	lda d7
   640  5266 c90300             	cmp #K_FLT
   641  5269 d003               	bne +
   642  526b 4c4c71             	jmp toflt
   643  526e d41c               +	pei (d7)
   644  5270 20f470             	jsr toint
   645  5273 68                 	pla
   646  5274 c90100             	cmp #K_INT
   647  5277 d00f               	bne @rts
   648  5279 a90000             	lda #0				; 32 bits
   649  527c a606               	ldx d1+2
   650  527e 1001               	bpl +
   651  5280 3a                 	dec
   652  5281 8500               +	sta d0
   653  5283 8502               	sta d0+2
   654  5285 4cc17c             	jmp setint
   655                          @rts:
   656  5288 60                 	rts
   657                          @tm2:
   658  5289 a903004ccf1a       	+ERROR E_TM
   659                          @run:
   660  528f 3b                 	tsc				; each statement in the body starts from here
   661  5290 a05407             	ldy #D_STMTSP
   662  5293 9738               	sta [a6],y
   663  5295 c8                 	iny
   664  5296 c8                 	iny
   665  5297 a90000             	lda #0
   666  529a 9738               	sta [a6],y
   667  529c 4c6818             	jmp newstmt
   668                          
   669                          ; df_fp = the frame of the call being set up: called from ucall with nothing else on the
   670                          ; stack (df_setfp), or with one word on it (df_setfp2)
   671                          df_setfp2:
   672  529f a90500             	lda #5
   673  52a2 8003               	bra +
   674                          df_setfp:
   675  52a4 a90300             	lda #3
   676  52a7 8580               +	sta df_fp
   677  52a9 3b                 	tsc
   678  52aa 18                 	clc
   679  52ab 6580               	adc df_fp
   680  52ad 8580               	sta df_fp
   681  52af 6482               	stz df_fp+2
   682  52b1 60                 	rts
   683                          
   684                          ; A = FN_CNT of the frame at df_fp (Z set if 0; Y = FN_CNT)
   685                          df_cnt:
   686  52b2 a00400             	ldy #FN_CNT
   687  52b5 b780               	lda [df_fp],y
   688  52b7 60                 	rts
   689                          
   690                          ; A = a parameter's number -> A0 = its entry in the frame at df_fp
   691                          df_ent:
   692  52b8 0a                 	asl
   693  52b9 0a                 	asl
   694  52ba 0a                 	asl
   695  52bb 858e               	sta df_t			; * 8
   696  52bd 0a                 	asl
   697  52be 0a                 	asl
   698  52bf 0a                 	asl				; * 64
   699  52c0 38                 	sec
   700  52c1 e58e               	sbc df_t			; * 56
   701  52c3 18                 	clc
   702  52c4 691000             	adc #FN_ENT
   703  52c7 6580               	adc df_fp
   704  52c9 8520               	sta a0
   705  52cb 6422               	stz a0+2
   706  52cd 60                 	rts
   707                          
   708                          ; the long at frame offset Y = the direct page long at X / the other way round
   709                          df_putl:
   710  52ce b500               	lda 0,x
   711  52d0 9780               	sta [df_fp],y
   712  52d2 c8                 	iny
   713  52d3 c8                 	iny
   714  52d4 b502               	lda 2,x
   715  52d6 9780               	sta [df_fp],y
   716  52d8 60                 	rts
   717                          df_getl:
   718  52d9 b780               	lda [df_fp],y
   719  52db 9500               	sta 0,x
   720  52dd c8                 	iny
   721  52de c8                 	iny
   722  52df b780               	lda [df_fp],y
   723  52e1 9502               	sta 2,x
   724  52e3 60                 	rts
   725                          
   726                          ; the long at D_x(A6) (X = x) to D_y(A6) (Y = y)
   727                          df_dd:
   728  52e4 848e               	sty df_t
   729  52e6 9b                 	txy
   730  52e7 b738               	lda [a6],y
   731  52e9 aa                 	tax
   732  52ea c8                 	iny
   733  52eb c8                 	iny
   734  52ec b738               	lda [a6],y
   735  52ee a48e               	ldy df_t
   736  52f0 c8                 	iny
   737  52f1 c8                 	iny
   738  52f2 9738               	sta [a6],y
   739  52f4 88                 	dey
   740  52f5 88                 	dey
   741  52f6 8a                 	txa
   742  52f7 9738               	sta [a6],y
   743  52f9 60                 	rts
   744                          
   745                          ; what a multi-line call saves: D_xxx offset, frame offset, bytes
   746                          df_xtab:
   747  52fa 2800d8010800       	!word D_CURLIN, FN_SCURL, 8	; D_CURLIN, D_STMT
   748  5300 5407e0011000       	!word D_STMTSP, FN_SSP, 16	; D_STMTSP, D_TMPBASE, D_GCFLOOR, D_CALLFR
   749  5306 5800f0010100       	!word D_SLIF, FN_SSLIF, 1
   750  530c 4800f4013800       	!word 72, FN_SAVE1, 56
   751  5312 c0002c023000       	!word D_SWVAL, FN_SAVE2, 48
   752  5318 18075c022c00       	!word D_UFMT, FN_SAVE3, 44
   753                          df_xend:
   754                          
   755                          ; A = 0: copy the caller's state (df_xtab) into the frame at df_fp; A <> 0: put it back
   756                          df_xfer:
   757  531e 858c               	sta df_dir
   758  5320 a20000             	ldx #0
   759                          @e:
   760  5323 18                 	clc
   761  5324 a538               	lda a6
   762  5326 7dfa52             	adc df_xtab,x
   763  5329 8584               	sta df_src
   764  532b a53a               	lda a6+2
   765  532d 690000             	adc #0
   766  5330 8586               	sta df_src+2
   767  5332 18                 	clc
   768  5333 a580               	lda df_fp
   769  5335 7dfc52             	adc df_xtab+2,x
   770  5338 8588               	sta df_dst
   771  533a 648a               	stz df_dst+2
   772  533c a58c               	lda df_dir
   773  533e f010               	beq @c
   774  5340 a584               	lda df_src			; the other way round
   775  5342 a488               	ldy df_dst
   776  5344 8588               	sta df_dst
   777  5346 8484               	sty df_src
   778  5348 a586               	lda df_src+2
   779  534a a48a               	ldy df_dst+2
   780  534c 858a               	sta df_dst+2
   781  534e 8486               	sty df_src+2
   782                          @c:
   783  5350 bcfe52             	ldy df_xtab+4,x
   784  5353 e220               	+A8
   785  5355 88                 -	dey
   786  5356 b784               	lda [df_src],y
   787  5358 9788               	sta [df_dst],y
   788  535a c00000             	cpy #0
   789  535d d0f6               	bne -
   790  535f c220               	+A16
   791  5361 8a                 	txa
   792  5362 18                 	clc
   793  5363 690600             	adc #6
   794  5366 aa                 	tax
   795  5367 e02400             	cpx #df_xend-df_xtab
   796  536a d0b7               	bne @e
   797  536c 60                 	rts
   798                          
   799                          ; peek, with A = the character (high byte 0, Z set if it's 0)
   800                          df_peek:
   801  536d 206f0e             	jsr peek
   802  5370 a500               	lda d0
   803  5372 29ff00             	and #$00ff
   804  5375 60                 	rts
   805                          
   806                          ; peeka0, the same way
   807                          df_pk0:
   808  5376 206f0f             	jsr peeka0
   809  5379 a500               	lda d0
   810  537b 29ff00             	and #$00ff
   811  537e 60                 	rts
   812                          
   813                          ; ---------------------------------------------------------------- SWAP, MID$ =
   814                          
   815                          ; SWAP var, var (the same type)
   816                          st_swap:
   817  537f 20b835             	jsr target
   818  5382 d426d424           	+PUSH32 a1
   819  5386 d41c               	pei (d7)
   820  5388 a92c00850020800e   	+EXPECT ','
   821  5390 20b835             	jsr target
   822  5393 68                 	pla
   823  5394 8518               	sta d6
   824  5396 68852868852a       	+POP32 a2
   825  539c a518               	lda d6
   826  539e c51c               	cmp d7
   827  53a0 d07c               	bne @tm
   828  53a2 a61c               	ldx d7
   829  53a4 bd7633             	lda ksize,x
   830  53a7 29ff00             	and #$00ff
   831  53aa aa                 	tax
   832  53ab a00000             	ldy #0
   833                          @s:
   834  53ae b724               	lda [a1],y
   835  53b0 48                 	pha
   836  53b1 b728               	lda [a2],y
   837  53b3 9724               	sta [a1],y
   838  53b5 68                 	pla
   839  53b6 9728               	sta [a2],y
   840  53b8 c8                 	iny
   841  53b9 c8                 	iny
   842  53ba ca                 	dex
   843  53bb ca                 	dex
   844  53bc d0f0               	bne @s
   845  53be a51c               	lda d7
   846  53c0 c90400             	cmp #K_STR
   847  53c3 d058               	bne @r
   848                          	; the heap blocks know who owns them
   849  53c5 a5248520a5268522   	+MOV32 a1,a0
   850  53cd a528852ca52a852e   	+MOV32 a2,a3
   851  53d5 20e853             	jsr @own
   852  53d8 a5288520a52a8522   	+MOV32 a2,a0
   853  53e0 a524852ca526852e   	+MOV32 a1,a3
   854                          @own:					; A0 now holds what A3 had
   855  53e8 a720               	lda [a0]
   856  53ea 8530               	sta a4
   857  53ec a00200             	ldy #2
   858  53ef b720               	lda [a0],y
   859  53f1 8532               	sta a4+2
   860  53f3 0530               	ora a4
   861  53f5 f026               	beq @r
   862  53f7 38a530e908008530...	+SUBI32 8,a4
   863  5406 a730               	lda [a4]
   864  5408 c52c               	cmp a3
   865  540a d011               	bne @r
   866  540c a00200             	ldy #2
   867  540f b730               	lda [a4],y
   868  5411 c52e               	cmp a3+2
   869  5413 d008               	bne @r
   870  5415 a520               	lda a0
   871  5417 8730               	sta [a4]
   872  5419 a522               	lda a0+2
   873  541b 9730               	sta [a4],y
   874                          @r:
   875  541d 60                 	rts
   876                          @tm:
   877  541e a903004ccf1a       	+ERROR E_TM
   878                          
   879                          ; evalint, which has to fit in 32 bits (D0 = 0) -> D1
   880                          df_eint:
   881  5424 202a7c             	jsr evalint
   882  5427 a5000502           	+TST32 d0
   883  542b d001               	bne df_fc
   884  542d 60                 	rts
   885                          df_fc:
   886  542e a906004ccf1a       	+ERROR E_FC
   887                          
   888                          ; MID$(var$, start [, n]) = string: replace characters (the length doesn't change)
   889                          st_midset:
   890  5434 a92800850020800e   	+EXPECT '('
   891  543c 20b835             	jsr target
   892  543f a51c               	lda d7
   893  5441 c90400             	cmp #K_STR
   894  5444 f006               	beq +
   895  5446 a903004ccf1a       	+ERROR E_TM
   896  544c d426d424           +	+PUSH32 a1
   897  5450 a92c00850020800e   	+EXPECT ','
   898  5458 202454             	jsr df_eint
   899  545b a5040506           	+TST32 d1
   900  545f f0cd               	beq df_fc
   901  5461 d406d404           	+PUSH32 d1
   902  5465 a9ffff8504a90000...	+LDI32 65535,d1
   903  546f 206d53             	jsr df_peek
   904  5472 c92c00             	cmp #','
   905  5475 d009               	bne @nn
   906  5477 e634d002e636       	+INC32 a5
   907  547d 202454             	jsr df_eint
   908                          @nn:
   909  5480 d406d404           	+PUSH32 d1
   910  5484 a92900850020800e   	+EXPECT ')'
   911  548c a93d00850020800e   	+EXPECT '='
   912  5494 20197c             	jsr evalstr
   913  5497 68850868850a       	+POP32 d2			; n
   914  549d 688504688506       	+POP32 d1			; start
   915  54a3 688524688526       	+POP32 a1			; the variable
   916  54a9 a00400             	ldy #4				; its length
   917  54ac b724               	lda [a1],y
   918  54ae 850c               	sta d3
   919  54b0 c8                 	iny
   920  54b1 c8                 	iny
   921  54b2 b724               	lda [a1],y
   922  54b4 850e               	sta d3+2
   923  54b6 a50ec506d004a50c...	+CMP32 d1,d3
   924  54c0 b003               	bcs +
   925  54c2 4c2e54             	jmp df_fc
   926  54c5 38a50ce504850ca5...+	+SUB32 d1,d3
   927  54d2 e60cd002e60e       	+INC32 d3			; room from start to the end
   928  54d8 a08800b7388500c8...	+LDD32 D_VA+8,d0
   929  54e5 a502c50ad004a500...	+CMP32 d2,d0
   930  54ef 9008               	bcc +
   931  54f1 a5088500a50a8502   	+MOV32 d2,d0
   932  54f9 a502c50ed004a500...+	+CMP32 d3,d0
   933  5503 9008               	bcc +
   934  5505 a50c8500a50e8502   	+MOV32 d3,d0
   935  550d a724               +	lda [a1]
   936  550f 18                 	clc
   937  5510 6504               	adc d1
   938  5512 aa                 	tax
   939  5513 a00200             	ldy #2
   940  5516 b724               	lda [a1],y
   941  5518 6506               	adc d1+2
   942  551a 8526               	sta a1+2
   943  551c 8624               	stx a1
   944  551e a524d002c626c624   	+DEC32 a1
   945  5526 a08400b7388520c8...	+LDD32 D_VA+4,a0
   946  5533 4c3655             	jmp movebytes
   947                          
   948                          ; copy D0 bytes from A0 to A1, the right way round if they overlap
   949                          movebytes:
   950  5536 a5000502           	+TST32 d0
   951  553a f06d               	beq @r
   952  553c a526c522d004a524...	+CMP32 a0,a1
   953  5546 b003               	bcs +
   954  5548 4cb677             	jmp copyb
   955  554b f05c               +	beq @r
   956  554d 18a52065008520a5...	+ADD32 d0,a0
   957  555a 18a52465008524a5...	+ADD32 d0,a1
   958                          @c:					; backwards, up to 32K at a time
   959  5567 a500               	lda d0
   960  5569 a602               	ldx d0+2
   961  556b f003               	beq +
   962  556d a90080             	lda #$8000
   963  5570 8590               +	sta df_n
   964  5572 38                 	sec
   965  5573 a520               	lda a0
   966  5575 e590               	sbc df_n
   967  5577 8520               	sta a0
   968  5579 b002               	bcs +
   969  557b c622               	dec a0+2
   970  557d 38                 +	sec
   971  557e a524               	lda a1
   972  5580 e590               	sbc df_n
   973  5582 8524               	sta a1
   974  5584 b002               	bcs +
   975  5586 c626               	dec a1+2
   976  5588 38                 +	sec
   977  5589 a500               	lda d0
   978  558b e590               	sbc df_n
   979  558d 8500               	sta d0
   980  558f b002               	bcs +
   981  5591 c602               	dec d0+2
   982  5593 a490               +	ldy df_n
   983  5595 e220               	+A8
   984  5597 88                 -	dey
   985  5598 b720               	lda [a0],y
   986  559a 9724               	sta [a1],y
   987  559c c00000             	cpy #0
   988  559f d0f6               	bne -
   989  55a1 c220               	+A16
   990  55a3 a5000502           	+TST32 d0
   991  55a7 d0be               	bne @c
   992                          @r:
   993  55a9 60                 	rts
   994                          
   995                          ; ELSEIF reached by running: the end of a THEN part, go past ENDIF
   996                          st_elseif:
   997  55aa a90100             	lda #1
   998  55ad 8518               	sta d6
   999  55af 641a               	stz d6+2
  1000  55b1 4c2c25             	jmp skipblock
  1001                          
  1002                          ; ---------------------------------------------------------------- ON ERROR, RESUME, ERROR
  1003                          
  1004                          ; ON ERROR GOTO line (0 = off)
  1005                          st_onerror:
  1006  55b4 e634d002e636       	+INC32 a5
  1007  55ba 206d53             	jsr df_peek
  1008  55bd c98800             	cmp #TK_GOTO
  1009  55c0 d04a               	bne @sn
  1010  55c2 e634d002e636       	+INC32 a5
  1011  55c8 209e05             	jsr jumpline
  1012  55cb a5000502           	+TST32 d0
  1013  55cf f01a               	beq @off
  1014  55d1 a00807a5009738c8...	+STD32 d0,D_ONERR
  1015  55de a9ff00             	lda #$ff
  1016  55e1 a02e07e2209738c2...	+STDB D_ONERRF
  1017  55ea 60                 	rts
  1018                          @off:
  1019  55eb a02e07e220a90097...	+CLRDB D_ONERRF
  1020  55f6 a02f07b73829ff00   	+LDDB D_INERR
  1021  55fe f00b               	beq @r
  1022                          	; inside the handler: stop with the error after all
  1023  5600 201256             	jsr df_rsm
  1024  5603 a02c07b738         	+LDD D_ERRCODE
  1025  5608 4ccf1a             	jmp error
  1026                          @r:
  1027  560b 60                 	rts
  1028                          @sn:
  1029  560c a900004ccf1a       	+ERROR E_SN
  1030                          
  1031                          ; leave the handler: back in the line of the error -> A0 = its statement
  1032                          df_rsm:
  1033  5612 a02f07e220a90097...	+CLRDB D_INERR
  1034  561d a20c07             	ldx #D_ERRLIN
  1035  5620 a02800             	ldy #D_CURLIN
  1036  5623 20e452             	jsr df_dd
  1037  5626 a01007b7388520c8...	+LDD32 D_ERRSTMT,a0
  1038  5633 60                 	rts
  1039                          
  1040                          ; RESUME [0 | NEXT | line]
  1041                          st_resume:
  1042  5634 a02f07b73829ff00   	+LDDB D_INERR
  1043  563c f04c               	beq @rw
  1044  563e 206d53             	jsr df_peek
  1045  5641 f026               	beq @same
  1046  5643 c93a00             	cmp #':'
  1047  5646 f021               	beq @same
  1048  5648 c9a200             	cmp #TK_ELSE
  1049  564b f01c               	beq @same
  1050  564d c98200             	cmp #TK_NEXT
  1051  5650 f01c               	beq @next
  1052  5652 209e05             	jsr jumpline
  1053  5655 a5000502           	+TST32 d0
  1054  5659 f00e               	beq @same
  1055  565b a02f07e220a90097...	+CLRDB D_INERR
  1056  5666 4cba1a             	jmp goline
  1057                          @same:
  1058  5669 201256             	jsr df_rsm
  1059  566c 8006               	bra @go
  1060                          @next:
  1061  566e 201256             	jsr df_rsm
  1062  5671 20e00e             	jsr skipstmt
  1063                          @go:
  1064  5674 a5208534a5228536   	+MOV32 a0,a5
  1065  567c a05800e220a90097...	+CLRDB D_SLIF
  1066  5687 4c6818             	jmp newstmt
  1067                          @rw:
  1068  568a a916004ccf1a       	+ERROR E_RW
  1069                          
  1070                          ; ERROR n: cause error n (1-255)
  1071                          st_error:
  1072  5690 202454             	jsr df_eint
  1073  5693 a506               	lda d1+2
  1074  5695 d030               	bne @fc
  1075  5697 a504               	lda d1
  1076  5699 f02c               	beq @fc
  1077  569b c90001             	cmp #256
  1078  569e b027               	bcs @fc
  1079  56a0 a20000             	ldx #0
  1080                          @l:
  1081  56a3 bd741e             	lda gwnum,x
  1082  56a6 29ff00             	and #$00ff
  1083  56a9 c504               	cmp d1
  1084  56ab f016               	beq @e
  1085  56ad e8                 	inx
  1086  56ae e02000             	cpx #E_PV+1
  1087  56b1 90f0               	bcc @l
  1088  56b3 a02407a5049738c8...	+STD32 d1,D_ERRNUM
  1089  56c0 a21700             	ldx #E_UP
  1090                          @e:
  1091  56c3 8a                 	txa
  1092  56c4 4ccf1a             	jmp error
  1093                          @fc:
  1094  56c7 4c2e54             	jmp df_fc
  1095                          
  1096                          fn_err:
  1097  56ca a02407             	ldy #D_ERRNUM
  1098  56cd 8003               	bra +
  1099                          fn_erl:
  1100  56cf a02807             	ldy #D_ERRLINE
  1101  56d2 b738               +	lda [a6],y
  1102  56d4 8504               	sta d1
  1103  56d6 c8                 	iny
  1104  56d7 c8                 	iny
  1105  56d8 b738               	lda [a6],y
  1106  56da 8506               	sta d1+2
  1107  56dc 64006402           	+CLR32 d0
  1108  56e0 4cc17c             	jmp setint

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
    24  56e3 e634d002e636       	+INC32 a5
    25  56e9 20197c             	jsr evalstr
    26  56ec a08400b7388540c8...	+LDD32 D_VA+4, t0
    27  56f9 a01807a5409738c8...	+STD32 t0, D_UFMT
    28  5706 a08800b7388540c8...	+LDD32 D_VA+8, t0
    29  5713 a01c07a5409738c8...	+STD32 t0, D_UFLEN
    30  5720 a5400542           	+TST32 t0
    31  5724 d006               	bne +
    32  5726 a906004ccf1a       	+ERROR E_FC
    33  572c a02007a900009738...+	+CLRD32 D_UPOS
    34  5738 a03007e220a90097...	+CLRDB D_UNL
    35  5743 20e457             	jsr us_peek
    36  5746 c93b00             	cmp #';'
    37  5749 f00b               	beq @s
    38  574b c92c00             	cmp #','
    39  574e f006               	beq @s
    40  5750 a900004ccf1a       	+ERROR E_SN
    41                          @s:
    42  5756 e634d002e636       	+INC32 a5
    43                          @item:
    44  575c 20e457             	jsr us_peek
    45  575f f06a               	beq @fin
    46  5761 c93a00             	cmp #':'
    47  5764 f065               	beq @fin
    48  5766 c9a200             	cmp #TK_ELSE
    49  5769 f060               	beq @fin
    50  576b a90100             	lda #1				; print up to the next field, going round if need be
    51  576e 8500               	sta d0
    52  5770 20f657             	jsr ufield
    53  5773 205038             	jsr eval
    54  5776 a03107b73829ff00   	+LDDB D_UTYPE
    55  577e c90100             	cmp #1
    56  5781 f00f               	beq @num
    57  5783 a08000b738         	+LDD D_VA
    58  5788 c90300             	cmp #T_STR
    59  578b d051               	bne @tm
    60  578d 20595a             	jsr ustr
    61  5790 800d               	bra @sep
    62                          @num:
    63  5792 a08000b738         	+LDD D_VA
    64  5797 c90300             	cmp #T_STR
    65  579a f042               	beq @tm
    66  579c 20d75a             	jsr unum
    67                          @sep:
    68  579f a03007e220a90097...	+CLRDB D_UNL
    69  57aa 20e457             	jsr us_peek
    70  57ad c93b00             	cmp #';'
    71  57b0 f005               	beq @more
    72  57b2 c92c00             	cmp #','
    73  57b5 d014               	bne @fin
    74                          @more:
    75  57b7 e634d002e636       	+INC32 a5
    76  57bd a9ff00             	lda #$ff
    77  57c0 a03007e2209738c2...	+STDB D_UNL
    78  57c9 8091               	bra @item
    79                          @fin:
    80  57cb 6400               	stz d0				; the text after the last field
    81  57cd 20f657             	jsr ufield
    82  57d0 a03007b73829ff00   	+LDDB D_UNL
    83  57d8 d003               	bne @r
    84  57da 20420d             	jsr crlf
    85                          @r:
    86  57dd 60                 	rts
    87                          @tm:
    88  57de a903004ccf1a       	+ERROR E_TM
    89                          
    90                          ; peek, then A = the character (high byte 0), Z set at the end of the line
    91                          us_peek:
    92  57e4 206f0e             	jsr peek
    93  57e7 a500               	lda d0
    94  57e9 29ff00             	and #$00ff
    95  57ec 60                 	rts
    96                          
    97                          ; D_UPOS = D_UPOS + 1 -> A (the format is at most 65535 bytes: the high word stays 0)
    98                          us_incpos:
    99  57ed a02007             	ldy #D_UPOS
   100  57f0 b738               	lda [a6],y
   101  57f2 1a                 	inc
   102  57f3 9738               	sta [a6],y
   103  57f5 60                 	rts
   104                          
   105                          ; print the format's text from D_UPOS up to the next field and read that field into D_U...
   106                          ; D0 = 1: go round to the start at the end (there must be a field somewhere); 0: stop at
   107                          ; the end
   108                          ufield:
   109  57f6 a500               	lda d0
   110  57f8 8510               	sta d4
   111  57fa 6414               	stz d5				; went round already
   112  57fc a01807b7388528c8...	+LDD32 D_UFMT, a2
   113                          @l:
   114  5809 a02007b738         	+LDD D_UPOS
   115  580e 850c               	sta d3
   116  5810 a01c07             	ldy #D_UFLEN
   117  5813 d738               	cmp [a6],y
   118  5815 9018               	bcc @c
   119  5817 a510               	lda d4
   120  5819 f052               	beq @none
   121  581b a514               	lda d5
   122  581d d05a               	bne @fc
   123  581f e614               	inc d5
   124  5821 a02007a900009738...	+CLRD32 D_UPOS
   125  582d 80da               	bra @l
   126                          @c:
   127  582f 18                 	clc				; A0 = the format + D_UPOS
   128  5830 a528               	lda a2
   129  5832 650c               	adc d3
   130  5834 8520               	sta a0
   131  5836 a52a               	lda a2+2
   132  5838 690000             	adc #0
   133  583b 8522               	sta a0+2
   134  583d 209558             	jsr ustart			; a field here?
   135  5840 a03107b73829ff00   	+LDDB D_UTYPE
   136  5848 d02e               	bne @r
   137  584a a72029ff00         	+GETC a0
   138  584f c95f00             	cmp #'_'			; _ prints the next character as it is
   139  5852 d00f               	bne @p
   140  5854 20ed57             	jsr us_incpos
   141  5857 a01c07             	ldy #D_UFLEN
   142  585a d738               	cmp [a6],y
   143  585c b0ab               	bcs @l
   144  585e a00100             	ldy #1
   145  5861 b720               	lda [a0],y
   146                          @p:
   147  5863 8500               	sta d0
   148  5865 20fd0c             	jsr putc
   149  5868 20ed57             	jsr us_incpos
   150  586b 809c               	bra @l
   151                          @none:
   152  586d a03107e220a90097...	+CLRDB D_UTYPE
   153                          @r:
   154  5878 60                 	rts
   155                          @fc:
   156  5879 a906004ccf1a       	+ERROR E_FC
   157                          
   158                          ; D_UTYPE = A, D_UPOS = D_UPOS + Y
   159                          us_settype:
   160  587f 8482               	sty us_tmp
   161  5881 a03107e2209738c2...	+STDB D_UTYPE
   162  588a a02007             	ldy #D_UPOS
   163  588d b738               	lda [a6],y
   164  588f 18                 	clc
   165  5890 6582               	adc us_tmp
   166  5892 9738               	sta [a6],y
   167  5894 60                 	rts
   168                          
   169                          ; is there a field at A0 (position D_UPOS)? sets D_UTYPE (0 = no) and moves D_UPOS past it
   170                          ; (Y below is the 68000's A3 - A0, us_rem is A1 - A0)
   171                          ustart:
   172  5895 a03107e220a90097...	+CLRDB D_UTYPE
   173  58a0 a01c07             	ldy #D_UFLEN
   174  58a3 b738               	lda [a6],y
   175  58a5 a02007             	ldy #D_UPOS
   176  58a8 38                 	sec
   177  58a9 f738               	sbc [a6],y
   178  58ab 8580               	sta us_rem
   179  58ad a72029ff00         	+GETC a0
   180  58b2 c92100             	cmp #'!'
   181  58b5 d005               	bne @bs
   182  58b7 a90200             	lda #2
   183  58ba 8008               	bra @one
   184                          @bs:
   185  58bc c92600             	cmp #'&'
   186  58bf d008               	bne @bk
   187  58c1 a90400             	lda #4
   188                          @one:
   189  58c4 a00100             	ldy #1
   190  58c7 80b6               	bra us_settype
   191                          @bk:
   192  58c9 c95c00             	cmp #92				; backslash
   193  58cc d023               	bne @n
   194  58ce a00100             	ldy #1
   195                          @bl:
   196  58d1 20fc59             	jsr us_chr
   197  58d4 b01a               	bcs @no				; no closing \: just text
   198  58d6 c92000             	cmp #' '
   199  58d9 d003               	bne @be
   200  58db c8                 	iny
   201  58dc 80f3               	bra @bl
   202                          @be:
   203  58de c95c00             	cmp #92
   204  58e1 d00d               	bne @no
   205  58e3 c8                 	iny
   206  58e4 98                 	tya
   207  58e5 a040079738         	+STD D_UWID
   208  58ea a8                 	tay
   209  58eb a90300             	lda #3
   210  58ee 808f               	bra us_settype
   211                          @no:
   212  58f0 60                 	rts
   213                          @n:
   214                          	; a number field? + # . $$ ** **$
   215  58f1 a20c00             	ldx #12
   216  58f4 7484               -	stz us_f,x			; UBEF UDIG UDEC UPT UCOMMA UPLUS UTRAIL USTAR UDOLLAR UEXP
   217  58f6 ca                 	dex
   218  58f7 ca                 	dex
   219  58f8 10fa               	bpl -
   220  58fa a00000             	ldy #0
   221  58fd c92b00             	cmp #'+'
   222  5900 d00e               	bne @st
   223                          	; + only starts a field if # or . (then #) or $$ or ** follows
   224  5902 c8                 	iny
   225  5903 20105a             	jsr us_numahead
   226  5906 b0e8               	bcs @no
   227  5908 a28c00             	ldx #us_plus
   228  590b 20065a             	jsr us_setff
   229  590e e684               	inc us_bef
   230                          @st:
   231  5910 20495a             	jsr us_is2star
   232  5913 d018               	bne @dl
   233  5915 a28e00             	ldx #us_star
   234  5918 20065a             	jsr us_setff
   235  591b e684               	inc us_bef
   236  591d e684               	inc us_bef
   237  591f c8                 	iny
   238  5920 c8                 	iny
   239  5921 20fc59             	jsr us_chr
   240  5924 b02c               	bcs @digs
   241  5926 c92400             	cmp #'$'
   242  5929 d027               	bne @digs
   243  592b 8015               	bra @dol1
   244                          @dl:
   245  592d 20fc59             	jsr us_chr
   246  5930 c92400             	cmp #'$'
   247  5933 d018               	bne @digs0
   248  5935 c8                 	iny
   249  5936 20fc59             	jsr us_chr
   250  5939 b0b5               	bcs @no
   251  593b c92400             	cmp #'$'
   252  593e d0b0               	bne @no
   253  5940 e684               	inc us_bef
   254                          @dol1:
   255  5942 a28f00             	ldx #us_dollar
   256  5945 20065a             	jsr us_setff
   257  5948 e684               	inc us_bef
   258  594a c8                 	iny
   259  594b 8005               	bra @digs
   260                          @digs0:
   261                          	; it has to start with # or .#
   262  594d 20105a             	jsr us_numahead
   263  5950 b09e               	bcs @no
   264                          @digs:
   265  5952 20fc59             	jsr us_chr
   266  5955 9003               	bcc +
   267  5957 828700             	brl @end
   268  595a c92300             +	cmp #'#'
   269  595d d007               	bne @cm
   270  595f e684               	inc us_bef
   271  5961 e686               	inc us_dig
   272  5963 c8                 	iny
   273  5964 80ec               	bra @digs
   274                          @cm:
   275  5966 c92c00             	cmp #','
   276  5969 d00f               	bne @pt
   277  596b a584               	lda us_bef			; a comma only counts inside the digits
   278  596d f072               	beq @end
   279  596f a28b00             	ldx #us_comma
   280  5972 20065a             	jsr us_setff
   281  5975 e684               	inc us_bef
   282  5977 c8                 	iny
   283  5978 80d8               	bra @digs
   284                          @pt:
   285  597a c92e00             	cmp #'.'
   286  597d d016               	bne @ex
   287  597f a28a00             	ldx #us_pt
   288  5982 20065a             	jsr us_setff
   289  5985 c8                 	iny
   290                          @dd:
   291  5986 20fc59             	jsr us_chr
   292  5989 b056               	bcs @end
   293  598b c92300             	cmp #'#'
   294  598e d005               	bne @ex
   295  5990 e688               	inc us_dec
   296  5992 c8                 	iny
   297  5993 80f1               	bra @dd
   298                          @ex:
   299                          	; ^^^^
   300  5995 98                 	tya
   301  5996 18                 	clc
   302  5997 690400             	adc #4
   303  599a c580               	cmp us_rem
   304  599c f002               	beq +
   305  599e b01c               	bcs @tr
   306  59a0 bb                 +	tyx
   307  59a1 b720               	lda [a0],y
   308  59a3 c95e5e             	cmp #'^'+'^'*256
   309  59a6 d013               	bne @tr0
   310  59a8 c8                 	iny
   311  59a9 c8                 	iny
   312  59aa b720               	lda [a0],y
   313  59ac c95e5e             	cmp #'^'+'^'*256
   314  59af d00a               	bne @tr0
   315  59b1 a29000             	ldx #us_exp
   316  59b4 20065a             	jsr us_setff
   317  59b7 c8                 	iny
   318  59b8 c8                 	iny
   319  59b9 8001               	bra @tr
   320                          @tr0:
   321  59bb 9b                 	txy
   322                          @tr:
   323  59bc 20fc59             	jsr us_chr
   324  59bf b020               	bcs @end
   325  59c1 c92d00             	cmp #'-'
   326  59c4 d005               	bne @tp
   327  59c6 a90100             	lda #1
   328  59c9 800f               	bra @tset
   329                          @tp:
   330  59cb c92b00             	cmp #'+'
   331  59ce d011               	bne @end
   332  59d0 a58c               	lda us_plus
   333  59d2 29ff00             	and #$00ff
   334  59d5 d00a               	bne @end
   335  59d7 a90200             	lda #2
   336                          @tset:
   337  59da a28d00             	ldx #us_trail
   338  59dd 20095a             	jsr us_setb
   339  59e0 c8                 	iny
   340                          @end:
   341  59e1 a20000             	ldx #0				; the field's description to D_UBEF..D_UEXP
   342  59e4 5a                 	phy
   343  59e5 a03207             	ldy #D_UBEF
   344  59e8 b584               -	lda us_f,x
   345  59ea 9738               	sta [a6],y
   346  59ec e8                 	inx
   347  59ed e8                 	inx
   348  59ee c8                 	iny
   349  59ef c8                 	iny
   350  59f0 e00e00             	cpx #14
   351  59f3 d0f3               	bne -
   352  59f5 7a                 	ply
   353  59f6 a90100             	lda #1
   354  59f9 4c7f58             	jmp us_settype
   355                          
   356                          ; the format byte at A0+Y -> A (carry clear), or carry set at the end of the format
   357                          us_chr:
   358  59fc c480               	cpy us_rem
   359  59fe b005               	bcs +
   360  5a00 b720               	lda [a0],y
   361  5a02 29ff00             	and #$00ff
   362  5a05 60                 +	rts
   363                          
   364                          ; the byte at direct page X = $ff (us_setff) or A (us_setb)
   365                          us_setff:
   366  5a06 a9ff00             	lda #$ff
   367                          us_setb:
   368  5a09 e220               	+A8
   369  5a0b 9500               	sta 0,x
   370  5a0d c220               	+A16
   371  5a0f 60                 	rts
   372                          
   373                          ; does a number field start at A0+Y? (# or .# or $$ or **) carry clear if so. keeps Y
   374                          us_numahead:
   375  5a10 5a                 	phy
   376  5a11 20fc59             	jsr us_chr
   377  5a14 b02d               	bcs @nah
   378  5a16 c92300             	cmp #'#'
   379  5a19 f02b               	beq @yes
   380  5a1b c92e00             	cmp #'.'
   381  5a1e d00d               	bne @na2
   382  5a20 c8                 	iny
   383  5a21 20fc59             	jsr us_chr
   384  5a24 b01d               	bcs @nah
   385  5a26 c92300             	cmp #'#'
   386  5a29 f01b               	beq @yes
   387  5a2b 8016               	bra @nah
   388                          @na2:
   389  5a2d c92400             	cmp #'$'
   390  5a30 f005               	beq @na3
   391  5a32 c92a00             	cmp #'*'
   392  5a35 d00c               	bne @nah
   393                          @na3:
   394  5a37 8582               	sta us_tmp
   395  5a39 c8                 	iny
   396  5a3a 20fc59             	jsr us_chr
   397  5a3d b004               	bcs @nah
   398  5a3f c582               	cmp us_tmp
   399  5a41 f003               	beq @yes
   400                          @nah:
   401  5a43 7a                 	ply
   402  5a44 38                 	sec
   403  5a45 60                 	rts
   404                          @yes:
   405  5a46 7a                 	ply
   406  5a47 18                 	clc
   407  5a48 60                 	rts
   408                          
   409                          ; ** at A0+Y? Z set if so. keeps Y
   410                          us_is2star:
   411  5a49 98                 	tya
   412  5a4a 1a                 	inc
   413  5a4b c580               	cmp us_rem
   414  5a4d b006               	bcs +
   415  5a4f b720               	lda [a0],y
   416  5a51 c92a2a             	cmp #'*'+'*'*256
   417  5a54 60                 	rts
   418  5a55 a90100             +	lda #1
   419  5a58 60                 	rts
   420                          
   421                          ; print the string VA in the field just read
   422                          ustr:
   423  5a59 a08400b7388520c8...	+LDD32 D_VA+4, a0
   424  5a66 a08800b7388504c8...	+LDD32 D_VA+8, d1
   425  5a73 a03107b73829ff00   	+LDDB D_UTYPE
   426  5a7b c90400             	cmp #4
   427  5a7e d003               	bne +
   428  5a80 4c870d             	jmp putn			; & all of it
   429  5a83 a20100             +	ldx #1				; ! one character
   430  5a86 c90200             	cmp #2
   431  5a89 f006               	beq @w
   432  5a8b a04007b738         	+LDD D_UWID
   433  5a90 aa                 	tax
   434                          @w:
   435  5a91 8608               	stx d2
   436  5a93 640a               	stz d2+2
   437  5a95 a50ac506d004a508...	+CMP32 d1, d2			; D1 <= D2: all of it
   438  5a9f b008               	bcs @p
   439  5aa1 a5088504a50a8506   	+MOV32 d2, d1
   440                          @p:
   441  5aa9 38a508e5048508a5...	+SUB32 d1, d2			; padding
   442  5ab6 d408               	pei (d2)
   443  5ab8 20870d             	jsr putn
   444  5abb 68                 	pla
   445  5abc 8508               	sta d2
   446                          @sp:
   447  5abe a508               	lda d2
   448  5ac0 f007               	beq @r
   449  5ac2 20470d             	jsr space
   450  5ac5 c608               	dec d2
   451  5ac7 80f5               	bra @sp
   452                          @r:
   453  5ac9 60                 	rts
   454                          
   455                          ; A (low byte) to (A1)+, for unum. keeps X and Y
   456                          us_out:
   457  5aca e220               	+A8
   458  5acc 8724               	sta [a1]
   459  5ace c220               	+A16
   460  5ad0 e624d002e626       	+INC32 a1
   461  5ad6 60                 	rts
   462                          
   463                          ; print the number VA in the field just read
   464                          unum:
   465  5ad7 18a5386980008520...	+LEAD D_VA, a0
   466  5ae6 204c71             	jsr toflt
   467  5ae9 a20000             	ldx #0				; the float to FPACC (both little endian)
   468  5aec a08400             	ldy #D_VA+4
   469  5aef b738               -	lda [a6],y
   470  5af1 9fe0fc1b           	sta FPACC,x
   471  5af5 c8                 	iny
   472  5af6 c8                 	iny
   473  5af7 e8                 	inx
   474  5af8 e8                 	inx
   475  5af9 e00a00             	cpx #10
   476  5afc d0f1               	bne -
   477  5afe e220               	+A8
   478  5b00 a920               	lda #X
   479  5b02 8f53fc1b           	sta FP_CLASS
   480  5b06 c220               	+A16
   481  5b08 afbffc1b           	lda FPCOND
   482  5b0c 290200             	and #2
   483  5b0f 851c               	sta d7				; D7 = negative
   484  5b11 641e               	stz d7+2
   485  5b13 e220               	+A8
   486  5b15 a922               	lda #X+2			; |x|
   487  5b17 8f52fc1b           	sta FP_FUNC
   488  5b1b c220               	+A16
   489  5b1d a03e07b73829ff00   	+LDDB D_UEXP
   490  5b25 aa                 	tax
   491  5b26 a03607b738         	+LDD D_UDEC
   492  5b2b c91400             	cmp #20
   493  5b2e 9003               	bcc +
   494  5b30 a91300             	lda #19
   495  5b33 092000             +	ora #X
   496  5b36 e220               	+A8
   497  5b38 e00000             	cpx #0
   498  5b3b d006               	bne @e
   499  5b3d 8f55fc1b           	sta FP_TOAF
   500  5b41 8004               	bra @t
   501                          @e:
   502  5b43 8f56fc1b           	sta FP_TOAE
   503                          @t:
   504  5b47 afbffc1b           	lda FPCOND
   505  5b4b c220               	+A16
   506  5b4d 292000             	and #$20
   507  5b50 f003               	beq +
   508  5b52 824f01             	brl @over
   509                          +	; the digits before the point (or the mantissa's one digit), then the rest
   510  5b55 a20000             	ldx #0				; integer digits
   511  5b58 a04001             	ldy #D_SCRATCH
   512  5b5b e220               	+A8
   513                          @i:
   514  5b5d bfc0fc1b           	lda FPASCII,x
   515  5b61 f00e               	beq @ie
   516  5b63 c92e               	cmp #'.'
   517  5b65 f00a               	beq @ie
   518  5b67 c945               	cmp #'E'
   519  5b69 f006               	beq @ie
   520  5b6b 9738               	sta [a6],y
   521  5b6d e8                 	inx
   522  5b6e c8                 	iny
   523  5b6f 80ec               	bra @i
   524                          @ie:
   525  5b71 c220               	+A16
   526  5b73 860c               	stx d3
   527  5b75 8a                 	txa				; A4 = the rest: .digits and/or E+nn
   528  5b76 18                 	clc
   529  5b77 69c0fc             	adc #FPASCII & $ffff
   530  5b7a 8530               	sta a4
   531  5b7c a91b00             	lda #FPASCII >> 16
   532  5b7f 8532               	sta a4+2
   533                          	; "0" with no # before the point prints nothing there
   534  5b81 e00100             	cpx #1
   535  5b84 d016               	bne @bl
   536  5b86 a04001b73829ff00   	+LDDB D_SCRATCH
   537  5b8e c93000             	cmp #'0'
   538  5b91 d009               	bne @bl
   539  5b93 a03407b738         	+LDD D_UDIG
   540  5b98 d002               	bne @bl
   541  5b9a 640c               	stz d3
   542                          @bl:
   543                          	; build the left part at D_NUMBUF: sign, $, digits with commas
   544  5b9c 18a5386900018524...	+LEAD D_NUMBUF, a1
   545  5bab a03a07b73829ff00   	+LDDB D_UPLUS
   546  5bb3 f00f               	beq @ns
   547  5bb5 a92b00             	lda #'+'
   548  5bb8 a61c               	ldx d7
   549  5bba f003               	beq @ps
   550  5bbc a92d00             	lda #'-'
   551                          @ps:
   552  5bbf 20ca5a             	jsr us_out
   553  5bc2 8014               	bra @dol
   554                          @ns:
   555  5bc4 a03b07b73829ff00   	+LDDB D_UTRAIL
   556  5bcc d00a               	bne @dol
   557  5bce a51c               	lda d7
   558  5bd0 f006               	beq @dol
   559  5bd2 a92d00             	lda #'-'
   560  5bd5 20ca5a             	jsr us_out
   561                          @dol:
   562  5bd8 a03d07b73829ff00   	+LDDB D_UDOLLAR
   563  5be0 f006               	beq @dg
   564  5be2 a92400             	lda #'$'
   565  5be5 20ca5a             	jsr us_out
   566                          @dg:
   567  5be8 a03907b73829ff00   	+LDDB D_UCOMMA
   568  5bf0 8544               	sta t1
   569  5bf2 a50c               	lda d3
   570  5bf4 8510               	sta d4				; digits left
   571  5bf6 a04001             	ldy #D_SCRATCH
   572  5bf9 8020               	bra @de
   573                          @dl:
   574  5bfb b738               	lda [a6],y
   575  5bfd c8                 	iny
   576  5bfe 20ca5a             	jsr us_out
   577  5c01 c610               	dec d4
   578  5c03 f016               	beq @de
   579  5c05 a544               	lda t1
   580  5c07 f012               	beq @de
   581  5c09 a510               	lda d4				; a comma when the digits left are a multiple of 3
   582  5c0b 38                 	sec
   583  5c0c e90300             -	sbc #3
   584  5c0f f004               	beq +
   585  5c11 b0f9               	bcs -
   586  5c13 8006               	bra @de
   587  5c15 a92c00             +	lda #','
   588  5c18 20ca5a             	jsr us_out
   589                          @de:
   590  5c1b a510               	lda d4
   591  5c1d d0dc               	bne @dl
   592                          	; pad to the width
   593  5c1f a524               	lda a1
   594  5c21 38                 	sec
   595  5c22 e538               	sbc a6
   596  5c24 38                 	sec
   597  5c25 e90001             	sbc #D_NUMBUF
   598  5c28 8540               	sta t0				; length
   599  5c2a a90000             	lda #0
   600  5c2d 20ca5a             	jsr us_out
   601  5c30 a03207b738         	+LDD D_UBEF
   602  5c35 38                 	sec
   603  5c36 e540               	sbc t0
   604  5c38 b00b               	bcs @pad
   605  5c3a a92500             	lda #'%'			; too wide: % and all of it
   606  5c3d 8500               	sta d0
   607  5c3f 20fd0c             	jsr putc
   608  5c42 a90000             	lda #0
   609                          @pad:
   610  5c45 8508               	sta d2
   611  5c47 a22000             	ldx #' '
   612  5c4a a03c07b73829ff00   	+LDDB D_USTAR
   613  5c52 f003               	beq +
   614  5c54 a22a00             	ldx #'*'
   615  5c57 8600               +	stx d0
   616                          @pl:
   617  5c59 a508               	lda d2
   618  5c5b f007               	beq @pp
   619  5c5d 20fd0c             	jsr putc
   620  5c60 c608               	dec d2
   621  5c62 80f5               	bra @pl
   622                          @pp:
   623  5c64 18a5386900018520...	+LEAD D_NUMBUF, a0
   624  5c73 20740d             	jsr puts
   625                          	; the point, the decimals and the exponent
   626  5c76 a5308520a5328522   	+MOV32 a4, a0
   627  5c7e 20740d             	jsr puts
   628                          	; a trailing sign
   629  5c81 a03b07b73829ff00   	+LDDB D_UTRAIL
   630  5c89 f018               	beq @r
   631  5c8b aa                 	tax
   632  5c8c a92d00             	lda #'-'
   633  5c8f a41c               	ldy d7
   634  5c91 d00b               	bne @tc
   635  5c93 a92000             	lda #' '
   636  5c96 e00200             	cpx #2
   637  5c99 d003               	bne @tc
   638  5c9b a92b00             	lda #'+'
   639                          @tc:
   640  5c9e 8500               	sta d0
   641  5ca0 4cfd0c             	jmp putc
   642                          @r:
   643  5ca3 60                 	rts
   644                          @over:
   645  5ca4 a92500             	lda #'%'			; doesn't fit at all
   646  5ca7 8500               	sta d0
   647  5ca9 20fd0c             	jsr putc
   648  5cac 200c74             	jsr numtext
   649  5caf 4c740d             	jmp puts
   650                          
   651                          ; ---------------------------------------------------------------- RENUM
   652                          
   653                          ; RENUM [new [, from [, step]]]: renumber the lines from line "from" on (default: all),
   654                          ; starting at new (default 10), step apart (default 10), and change the line numbers in
   655                          ; GOTO, GOSUB, THEN, ELSE, ON ... GOTO/GOSUB, RESTORE, RUN and RESUME to match
   656                          st_renum:
   657  5cb2 a90000             	lda #0				; D_RNEW, D_RFROM, D_RSTEP
   658  5cb5 a04407             	ldy #D_RNEW
   659  5cb8 9738               -	sta [a6],y
   660  5cba c8                 	iny
   661  5cbb c8                 	iny
   662  5cbc c05007             	cpy #D_RNEW+12
   663  5cbf d0f7               	bne -
   664  5cc1 a90a00             	lda #10
   665  5cc4 a04407             	ldy #D_RNEW
   666  5cc7 9738               	sta [a6],y
   667  5cc9 a04c07             	ldy #D_RSTEP
   668  5ccc 9738               	sta [a6],y
   669  5cce a94407             	lda #D_RNEW
   670  5cd1 8508               	sta d2
   671  5cd3 201d5e             	jsr us_optnum
   672  5cd6 d02d               	bne @go
   673  5cd8 e634d002e636       	+INC32 a5
   674  5cde a94807             	lda #D_RFROM
   675  5ce1 8508               	sta d2
   676  5ce3 201d5e             	jsr us_optnum
   677  5ce6 d01d               	bne @go
   678  5ce8 e634d002e636       	+INC32 a5
   679  5cee 202505             	jsr linenum
   680  5cf1 a5000502           	+TST32 d0
   681  5cf5 d006               	bne +
   682  5cf7 a906004ccf1a       	+ERROR E_FC
   683  5cfd a94c07             +	lda #D_RSTEP
   684  5d00 8508               	sta d2
   685  5d02 20375e             	jsr us_stnum
   686                          @go:
   687                          	; the line before "from" has to stay below the new numbers, and the last new number
   688                          	; has to fit
   689  5d05 64106412           	+CLR32 d4			; lines being renumbered
   690  5d09 a9ffff             	lda #$ffff			; the line before "from" (none)
   691  5d0c 8514               	sta d5
   692  5d0e 8516               	sta d5+2
   693  5d10 20445e             	jsr us_first
   694                          @c:
   695  5d13 f020               	beq @ce
   696  5d15 20635e             	jsr us_cmpfrom
   697  5d18 b010               	bcs @in
   698  5d1a a00200             	ldy #LNUM
   699  5d1d b720               	lda [a0],y
   700  5d1f 8514               	sta d5
   701  5d21 a00400             	ldy #LNUM+2
   702  5d24 b720               	lda [a0],y
   703  5d26 8516               	sta d5+2
   704  5d28 8006               	bra @cn
   705                          @in:
   706  5d2a e610d002e612       	+INC32 d4
   707                          @cn:
   708  5d30 20555e             	jsr us_next
   709  5d33 80de               	bra @c
   710                          @ce:
   711  5d35 a5100512           	+TST32 d4
   712  5d39 d003               	bne +
   713  5d3b 82cd00             	brl @done
   714  5d3e a514               +	lda d5
   715  5d40 2516               	and d5+2
   716  5d42 c9ffff             	cmp #$ffff
   717  5d45 f019               	beq @lo
   718  5d47 a04407b7388540c8...	+LDD32 D_RNEW, t0
   719  5d54 a516c542d004a514...	+CMP32 t0, d5
   720  5d5e b062               	bcs @fc
   721                          @lo:
   722  5d60 a5108500a5128502   	+MOV32 d4, d0
   723  5d68 a500d002c602c600   	+DEC32 d0
   724  5d70 a04c07b7388504c8...	+LDD32 D_RSTEP, d1
   725  5d7d 203d72             	jsr umul32
   726  5d80 a5000502           	+TST32 d0
   727  5d84 d03c               	bne @fc
   728  5d86 a04407b7388540c8...	+LDD32 D_RNEW, t0
   729  5d93 18a50465408504a5...	+ADD32 t0, d1
   730  5da0 b020               	bcs @fc
   731  5da2 a504               	lda d1
   732  5da4 2506               	and d1+2
   733  5da6 c9ffff             	cmp #$ffff			; DIRECT
   734  5da9 f017               	beq @fc
   735                          	; pass 1: the references (the line numbers aren't changed yet)
   736  5dab 20445e             	jsr us_first
   737                          @p1:
   738  5dae f018               	beq @p2
   739  5db0 d422d420           	+PUSH32 a0
   740  5db4 20175f             	jsr rnline
   741  5db7 688520688522       	+POP32 a0
   742  5dbd 20555e             	jsr us_next
   743  5dc0 80ec               	bra @p1
   744                          @fc:
   745  5dc2 a906004ccf1a       	+ERROR E_FC
   746                          @p2:
   747                          	; pass 2: the line numbers
   748  5dc8 a04407b7388504c8...	+LDD32 D_RNEW, d1
   749  5dd5 20445e             	jsr us_first
   750                          @q:
   751  5dd8 f031               	beq @done
   752  5dda 20635e             	jsr us_cmpfrom
   753  5ddd 9027               	bcc @qn
   754  5ddf a00200             	ldy #LNUM
   755  5de2 a504               	lda d1
   756  5de4 9720               	sta [a0],y
   757  5de6 c8                 	iny
   758  5de7 c8                 	iny
   759  5de8 a506               	lda d1+2
   760  5dea 9720               	sta [a0],y
   761  5dec a04c07b7388540c8...	+LDD32 D_RSTEP, t0
   762  5df9 18a50465408504a5...	+ADD32 t0, d1
   763                          @qn:
   764  5e06 20555e             	jsr us_next
   765  5e09 80cd               	bra @q
   766                          @done:
   767  5e0b 207c0c             	jsr clear_all
   768  5e0e a04000a900009738...	+CLRD32 D_CONTPTR
   769  5e1a 4c0c04             	jmp ready
   770                          
   771                          ; an optional line number at A5 to the long at D2(A6), then Z set if a comma follows
   772                          us_optnum:
   773  5e1d 20e457             	jsr us_peek
   774  5e20 20b50e             	jsr isdigit
   775  5e23 b009               	bcs +
   776  5e25 202505             	jsr linenum
   777  5e28 20375e             	jsr us_stnum
   778  5e2b 206f0e             	jsr peek
   779  5e2e a500               +	lda d0
   780  5e30 29ff00             	and #$00ff
   781  5e33 c92c00             	cmp #','
   782  5e36 60                 	rts
   783                          
   784                          ; the long at D2(A6) = D0
   785                          us_stnum:
   786  5e37 a408               	ldy d2
   787  5e39 a500               	lda d0
   788  5e3b 9738               	sta [a6],y
   789  5e3d c8                 	iny
   790  5e3e c8                 	iny
   791  5e3f a502               	lda d0+2
   792  5e41 9738               	sta [a6],y
   793  5e43 60                 	rts
   794                          
   795                          ; A0 = the first program line, then as us_next
   796                          us_first:
   797  5e44 18a5386900408520...	+LEAD D_SIZE, a0
   798  5e53 800b               	bra +
   799                          ; A0 = the next line; A = its length word, Z set at the end of the program
   800                          us_next:
   801  5e55 18                 	clc
   802  5e56 a720               	lda [a0]
   803  5e58 6520               	adc a0
   804  5e5a 8520               	sta a0
   805  5e5c 9002               	bcc +
   806  5e5e e622               	inc a0+2
   807  5e60 a720               +	lda [a0]
   808  5e62 60                 	rts
   809                          
   810                          ; compare line A0's number with D_RFROM: carry set if LNUM(A0) >= D_RFROM. keeps X
   811                          us_cmpfrom:
   812  5e63 a00400             	ldy #LNUM+2
   813  5e66 b720               	lda [a0],y
   814  5e68 a04a07             	ldy #D_RFROM+2
   815  5e6b d738               	cmp [a6],y
   816  5e6d d00a               	bne +
   817  5e6f a00200             	ldy #LNUM
   818  5e72 b720               	lda [a0],y
   819  5e74 a04807             	ldy #D_RFROM
   820  5e77 d738               	cmp [a6],y
   821  5e79 60                 +	rts
   822                          
   823                          ; the new number for old line D0 -> D1, carry set if there's no such line
   824                          rnmap:
   825  5e7a d40ad408           	+PUSH32 d2
   826  5e7e d422d420           	+PUSH32 a0
   827  5e82 6408640a           	+CLR32 d2			; index among the renumbered lines
   828  5e86 20445e             	jsr us_first
   829                          @l:
   830  5e89 f064               	beq @no
   831  5e8b a00200             	ldy #LNUM
   832  5e8e b720               	lda [a0],y
   833  5e90 c500               	cmp d0
   834  5e92 d04b               	bne @n
   835  5e94 a00400             	ldy #LNUM+2
   836  5e97 b720               	lda [a0],y
   837  5e99 c502               	cmp d0+2
   838  5e9b d042               	bne @n
   839  5e9d a5008504a5028506   	+MOV32 d0, d1			; found; it keeps its number if it's before "from"
   840  5ea5 20635e             	jsr us_cmpfrom
   841  5ea8 9032               	bcc @yes
   842  5eaa a5088500a50a8502   	+MOV32 d2, d0
   843  5eb2 a04c07b7388504c8...	+LDD32 D_RSTEP, d1
   844  5ebf 203172             	jsr mul32lo
   845  5ec2 a04407b7388504c8...	+LDD32 D_RNEW, d1
   846  5ecf 18a50465008504a5...	+ADD32 d0, d1
   847                          @yes:
   848  5edc 18                 	clc
   849  5edd 8011               	bra +
   850                          @n:
   851  5edf 20635e             	jsr us_cmpfrom
   852  5ee2 9006               	bcc @nx
   853  5ee4 e608d002e60a       	+INC32 d2
   854                          @nx:
   855  5eea 20555e             	jsr us_next
   856  5eed 809a               	bra @l
   857                          @no:
   858  5eef 38                 	sec
   859  5ef0 688520688522       +	+POP32 a0			; (POP32 keeps the carry)
   860  5ef6 68850868850a       	+POP32 d2
   861  5efc 60                 	rts
   862                          
   863                          ; (A2)+ -> (A3)+ and A, Z set if it's 0
   864                          us_mv:
   865  5efd a728               	lda [a2]
   866  5eff 29ff00             	and #$00ff
   867  5f02 e628d002e62a       	+INC32 a2
   868                          ; A (low byte) -> (A3)+. keeps A and gives Z for it
   869                          us_st3:
   870  5f08 aa                 	tax
   871  5f09 e220               	+A8
   872  5f0b 872c               	sta [a3]
   873  5f0d c220               	+A16
   874  5f0f e62cd002e62e       	+INC32 a3
   875  5f15 8a                 	txa
   876  5f16 60                 	rts
   877                          
   878                          ; rewrite the references in line A0 (into D_CRUNCH, then back into the line)
   879                          rnline:
   880  5f17 a5208530a5228532   	+MOV32 a0, a4			; the line
   881  5f1f 18                 	clc				; from
   882  5f20 a520               	lda a0
   883  5f22 690600             	adc #LH
   884  5f25 8528               	sta a2
   885  5f27 a522               	lda a0+2
   886  5f29 690000             	adc #0
   887  5f2c 852a               	sta a2+2
   888  5f2e 18a538690003852c...	+LEAD D_CRUNCH, a3		; to
   889                          @l:
   890  5f3d 20fd5e             	jsr us_mv
   891  5f40 d003               	bne +
   892  5f42 82f701             	brl @end
   893  5f45 c92200             +	cmp #34
   894  5f48 f05a               	beq @str
   895  5f4a c98e00             	cmp #TK_REM
   896  5f4d f064               	beq @raw
   897  5f4f c9ac00             	cmp #TK_APOS
   898  5f52 f05f               	beq @raw
   899  5f54 c98300             	cmp #TK_DATA
   900  5f57 f065               	beq @data
   901  5f59 c98800             	cmp #TK_GOTO
   902  5f5c f023               	beq @list
   903  5f5e c98c00             	cmp #TK_GOSUB
   904  5f61 f01e               	beq @list
   905  5f63 c9c100             	cmp #TK_THEN
   906  5f66 f014               	beq @one
   907  5f68 c9a200             	cmp #TK_ELSE
   908  5f6b f00f               	beq @one
   909  5f6d c98b00             	cmp #TK_RESTORE
   910  5f70 f00a               	beq @one
   911  5f72 c98900             	cmp #TK_RUN
   912  5f75 f005               	beq @one
   913  5f77 c9bb00             	cmp #TK_RESUME
   914  5f7a d0c1               	bne @l
   915                          @one:
   916  5f7c 20e35f             	jsr @num
   917  5f7f 80bc               	bra @l
   918                          @list:
   919  5f81 20e35f             	jsr @num
   920  5f84 b0b7               	bcs @l
   921                          @ll:
   922  5f86 a728               	lda [a2]			; , another number (ON ... GOTO)
   923  5f88 29ff00             	and #$00ff
   924  5f8b c92000             	cmp #' '
   925  5f8e d005               	bne @lc
   926  5f90 20fd5e             	jsr us_mv
   927  5f93 80f1               	bra @ll
   928                          @lc:
   929  5f95 c92c00             	cmp #','
   930  5f98 d0a3               	bne @l
   931  5f9a 20fd5e             	jsr us_mv
   932  5f9d 20e35f             	jsr @num
   933  5fa0 90e4               	bcc @ll
   934  5fa2 8099               	bra @l
   935                          @str:
   936  5fa4 20fd5e             	jsr us_mv
   937  5fa7 d003               	bne +
   938  5fa9 829001             	brl @end
   939  5fac c92200             +	cmp #34
   940  5faf d0f3               	bne @str
   941  5fb1 808a               	bra @l
   942                          @raw:
   943  5fb3 20fd5e             	jsr us_mv
   944  5fb6 d0fb               	bne @raw
   945  5fb8 828101             	brl @end
   946                          @tol:
   947  5fbb 827fff             	brl @l
   948                          @data:
   949  5fbe 6404               	stz d1
   950                          @dl:
   951  5fc0 a728               	lda [a2]
   952  5fc2 29ff00             	and #$00ff
   953  5fc5 f0f4               	beq @tol
   954  5fc7 c92200             	cmp #34
   955  5fca d009               	bne @dq
   956  5fcc aa                 	tax
   957  5fcd a504               	lda d1
   958  5fcf 490100             	eor #1
   959  5fd2 8504               	sta d1
   960  5fd4 8a                 	txa
   961                          @dq:
   962  5fd5 a604               	ldx d1
   963  5fd7 d005               	bne @dc
   964  5fd9 c93a00             	cmp #':'
   965  5fdc f0dd               	beq @tol
   966                          @dc:
   967  5fde 20fd5e             	jsr us_mv
   968  5fe1 80dd               	bra @dl
   969                          ; spaces, then a line number to change. carry set if there was no number
   970                          @num:
   971  5fe3 a728               	lda [a2]
   972  5fe5 29ff00             	and #$00ff
   973  5fe8 c92000             	cmp #' '
   974  5feb d005               	bne @nd
   975  5fed 20fd5e             	jsr us_mv
   976  5ff0 80f1               	bra @num
   977                          @nd:
   978  5ff2 8500               	sta d0
   979  5ff4 20b50e             	jsr isdigit
   980  5ff7 9001               	bcc +
   981  5ff9 60                 	rts				; carry set: no number
   982                          +	; read it (an overflowing number is left alone)
   983  5ffa a5288524a52a8526   	+MOV32 a2, a1
   984  6002 64006402           	+CLR32 d0
   985                          @nr:
   986  6006 a728               	lda [a2]
   987  6008 29ff00             	and #$00ff
   988  600b 38                 	sec
   989  600c e93000             	sbc #'0'
   990  600f 9055               	bcc @ne
   991  6011 c90a00             	cmp #10
   992  6014 b050               	bcs @ne
   993  6016 8504               	sta d1
   994  6018 e628d002e62a       	+INC32 a2
   995  601e a502c99919d005a5...	+CMPI32 429496730, d0
   996  602a b031               	bcs @nbig
   997  602c a5008540a5028542   	+MOV32 d0, t0			; D0 = D0 * 10 + the digit
   998  6034 06002602           	+LSL32 d0
   999  6038 06002602           	+LSL32 d0
  1000  603c 18a50065408500a5...	+ADD32 t0, d0
  1001  6049 06002602           	+LSL32 d0
  1002  604d 18                 	clc
  1003  604e a500               	lda d0
  1004  6050 6504               	adc d1
  1005  6052 8500               	sta d0
  1006  6054 a502               	lda d0+2
  1007  6056 690000             	adc #0
  1008  6059 8502               	sta d0+2
  1009  605b 90a9               	bcc @nr
  1010                          @nbig:
  1011  605d a9ffff             	lda #$ffff
  1012  6060 8500               	sta d0
  1013  6062 8502               	sta d0+2
  1014  6064 80a0               	bra @nr
  1015                          @ne:
  1016  6066 a5008514a5028516   	+MOV32 d0, d5
  1017  606e 207a5e             	jsr rnmap
  1018  6071 b039               	bcs @nf
  1019                          	; write the new number
  1020  6073 64006402           	+CLR32 d0
  1021  6077 d42ad428           	+PUSH32 a2
  1022  607b d42ed42c           	+PUSH32 a3
  1023  607f d432d430           	+PUSH32 a4
  1024  6083 209073             	jsr itoa
  1025  6086 688530688532       	+POP32 a4
  1026  608c 68852c68852e       	+POP32 a3
  1027  6092 68852868852a       	+POP32 a2
  1028                          @nw:
  1029  6098 a72029ff00         	+GETC a0
  1030  609d f00b               	beq @nok
  1031  609f 20085f             	jsr us_st3
  1032  60a2 e620d002e622       	+INC32 a0
  1033  60a8 80ee               	bra @nw
  1034                          @nok:
  1035  60aa 18                 	clc
  1036  60ab 60                 	rts
  1037                          @nf:
  1038                          	; no such line: leave it, and say so
  1039  60ac d426d424           	+PUSH32 a1
  1040  60b0 d42ad428           	+PUSH32 a2
  1041  60b4 d42ed42c           	+PUSH32 a3
  1042  60b8 d432d430           	+PUSH32 a4
  1043  60bc 205f0d             	jsr pstr
  1044  60bf 556e646566696e65...	!tx "Undefined line ",0
  1045  60cf 64006402           	+CLR32 d0
  1046  60d3 a5148504a5168506   	+MOV32 d5, d1
  1047  60db 20ac0d             	jsr pint
  1048  60de 205f0d             	jsr pstr
  1049  60e1 20696e2000         	!tx " in ",0
  1050  60e6 a301               	lda 1,s				; A4 again (pint can change it)
  1051  60e8 8530               	sta a4
  1052  60ea a303               	lda 3,s
  1053  60ec 8532               	sta a4+2
  1054  60ee 64006402           	+CLR32 d0
  1055  60f2 a00200             	ldy #LNUM
  1056  60f5 b730               	lda [a4],y
  1057  60f7 8504               	sta d1
  1058  60f9 a00400             	ldy #LNUM+2
  1059  60fc b730               	lda [a4],y
  1060  60fe 8506               	sta d1+2
  1061  6100 20ac0d             	jsr pint
  1062  6103 20420d             	jsr crlf
  1063  6106 688530688532       	+POP32 a4
  1064  610c 68852c68852e       	+POP32 a3
  1065  6112 68852868852a       	+POP32 a2
  1066  6118 688524688526       	+POP32 a1
  1067                          @nc:
  1068  611e a526c52ad004a524...	+CMP32 a2, a1
  1069  6128 b010               	bcs @nok2
  1070  612a a72429ff00         	+GETC a1
  1071  612f 20085f             	jsr us_st3
  1072  6132 e624d002e626       	+INC32 a1
  1073  6138 80e4               	bra @nc
  1074                          @nok2:
  1075  613a 18                 	clc
  1076  613b 60                 	rts
  1077                          @end:
  1078                          	; put it back in the line, which may be longer or shorter now
  1079  613c a52c               	lda a3
  1080  613e 38                 	sec
  1081  613f e538               	sbc a6
  1082  6141 38                 	sec
  1083  6142 e90003             	sbc #D_CRUNCH
  1084  6145 8518               	sta d6				; the text with its zero
  1085  6147 641a               	stz d6+2
  1086  6149 c9f501             	cmp #MAXLINE+1
  1087  614c 9006               	bcc +
  1088  614e a914004ccf1a       	+ERROR E_LL
  1089  6154 18                 +	clc
  1090  6155 690700             	adc #LH+1
  1091  6158 29feff             	and #$fffe
  1092  615b 8514               	sta d5				; the new size
  1093  615d 6416               	stz d5+2
  1094  615f a730               	lda [a4]
  1095  6161 8510               	sta d4				; the old size
  1096  6163 6412               	stz d4+2
  1097  6165 a514               	lda d5
  1098  6167 38                 	sec
  1099  6168 e510               	sbc d4
  1100  616a 8504               	sta d1				; how much longer
  1101  616c a90000             	lda #0
  1102  616f e90000             	sbc #0
  1103  6172 8506               	sta d1+2
  1104  6174 a504               	lda d1
  1105  6176 d003               	bne +
  1106  6178 824701             	brl @copy
  1107  617b d406d404           +	+PUSH32 d1
  1108  617f d416d414           	+PUSH32 d5
  1109  6183 d41ad418           	+PUSH32 d6
  1110  6187 d432d430           	+PUSH32 a4
  1111  618b a506               	lda d1+2
  1112  618d 1003               	bpl +
  1113  618f 829b00             	brl @shrink
  1114  6192 a01000b7388524c8...+	+LDD32 D_PRGEND, a1
  1115  619f 18a52465048524a5...	+ADD32 d1, a1
  1116  61ac 18a5246902048524...	+ADDI32 2+1024, a1
  1117  61bb a00c00b7388540c8...	+LDD32 D_MEMTOP, t0
  1118  61c8 a526c542d004a524...	+CMP32 t0, a1
  1119  61d2 9006               	bcc +
  1120  61d4 a901004ccf1a       	+ERROR E_OM
  1121  61da a5308520a5328522   +	+MOV32 a4, a0			; the rest of the program moves up
  1122  61e2 18a52065108520a5...	+ADD32 d4, a0
  1123  61ef a01000b7388524c8...	+LDD32 D_PRGEND, a1
  1124  61fc 18a5246902008524...	+ADDI32 2, a1
  1125  620b a5048514a5068516   	+MOV32 d1, d5
  1126  6213 a5248504a5268506   	+MOV32 a1, d1
  1127  621b 38a504e5208504a5...	+SUB32 a0, d1
  1128  6228 20240c             	jsr moveup
  1129  622b 8056               	bra @moved
  1130                          @shrink:
  1131  622d a5308524a5328526   	+MOV32 a4, a1			; the rest of the program moves down
  1132  6235 18a52465108524a5...	+ADD32 d4, a1
  1133  6242 a5308528a532852a   	+MOV32 a4, a2
  1134  624a 18a52865148528a5...	+ADD32 d5, a2
  1135  6257 a01000b7388504c8...	+LDD32 D_PRGEND, d1
  1136  6264 18a5046902008504...	+ADDI32 2, d1
  1137  6273 38a504e5248504a5...	+SUB32 a1, d1
  1138  6280 20fc0b             	jsr movedown
  1139                          @moved:
  1140  6283 688530688532       	+POP32 a4
  1141  6289 68851868851a       	+POP32 d6
  1142  628f 688514688516       	+POP32 d5
  1143  6295 688504688506       	+POP32 d1
  1144  629b a01000b7388540c8...	+LDD32 D_PRGEND, t0
  1145  62a8 18a54065048540a5...	+ADD32 d1, t0
  1146  62b5 a01000a5409738c8...	+STD32 t0, D_PRGEND
  1147                          @copy:
  1148  62c2 a514               	lda d5
  1149  62c4 8730               	sta [a4]
  1150  62c6 18a53869fa028540...	+LEAD D_CRUNCH-LH, t0		; D_CRUNCH to LH(A4), D6 bytes
  1151  62d5 a518               	lda d6
  1152  62d7 18                 	clc
  1153  62d8 690600             	adc #LH
  1154  62db 8544               	sta t1
  1155  62dd a00600             	ldy #LH
  1156  62e0 e220               	+A8
  1157  62e2 b740               -	lda [t0],y
  1158  62e4 9730               	sta [a4],y
  1159  62e6 c8                 	iny
  1160  62e7 c444               	cpy t1
  1161  62e9 d0f7               	bne -
  1162  62eb a518               	lda d6				; LH + an odd length: there's a padding byte
  1163  62ed 4a                 	lsr
  1164  62ee 9004               	bcc +
  1165  62f0 a900               	lda #0
  1166  62f2 9730               	sta [a4],y
  1167  62f4 c220               +	+A16
  1168  62f6 60                 	rts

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
    12  62f7 200963             	jsr pk_inblk
    13  62fa a542c91800d005a5...	+CMPI32 RAMTOP+1,t0		; ends above RAMTOP?
    14  6306 b04a               	bcs pk_fc
    15  6308 60                 	rts
    16                          
    17                          ; [A1, A1+D4) at or above DEF_LOMEM and not in the block (else Illegal function call).
    18                          ; t0 = A1+D4 afterwards. keeps everything else
    19                          pk_inblk:
    20  6309 a526c90100d005a5...	+CMPI32 DEF_LOMEM,a1
    21  6315 903b               	bcc pk_fc
    22  6317 18                 	clc
    23  6318 a524               	lda a1
    24  631a 6510               	adc d4
    25  631c 8540               	sta t0
    26  631e a526               	lda a1+2
    27  6320 6512               	adc d4+2
    28  6322 8542               	sta t0+2
    29  6324 a00800b7388544c8...	+LDD32 D_HIMEM,t1
    30  6331 e644d002e646       	+INC32 t1			; the block is [LOMEM, HIMEM+1)
    31  6337 a526c546d004a524...	+CMP32 t1,a1
    32  6341 b00e               	bcs @ok				; starts above it
    33  6343 a542c53ad004a540...	+CMP32 a6,t0
    34  634d f002               	beq @ok
    35  634f b001               	bcs pk_fc			; ends inside or above its start
    36                          @ok:
    37  6351 60                 	rts
    38                          pk_fc:
    39  6352 a906004ccf1a       	+ERROR E_FC
    40                          
    41                          ; A0 = A0 + the word at (A0): the next line
    42                          pk_nxt:
    43  6358 a720               	lda [a0]
    44  635a 18                 	clc
    45  635b 6520               	adc a0
    46  635d 8520               	sta a0
    47  635f 9002               	bcc @r
    48  6361 e622               	inc a0+2
    49                          @r:
    50  6363 60                 	rts
    51                          
    52                          ; MLIST address: the program listing (as LIST shows it, each line ending with a line
    53                          ; feed) at address, then a zero byte. Says how long that is, the zero included
    54                          st_mlist:
    55  6364 203f7c             	jsr evaladdr
    56  6367 a5048524a5068526   	+MOV32 d1,a1
    57  636f a90100             	lda #1				; the length: the zero, and every line with its line feed
    58  6372 8510               	sta d4
    59  6374 6412               	stz d4+2
    60  6376 202c64             	jsr pk_first
    61                          @n:
    62  6379 a720               	lda [a0]
    63  637b f015               	beq @ne
    64  637d 208816             	jsr linelen
    65  6380 38                 	sec				; + 1
    66  6381 a510               	lda d4
    67  6383 6500               	adc d0
    68  6385 8510               	sta d4
    69  6387 a512               	lda d4+2
    70  6389 6502               	adc d0+2
    71  638b 8512               	sta d4+2
    72  638d 205863             	jsr pk_nxt
    73  6390 80e7               	bra @n
    74                          @ne:
    75  6392 20f762             	jsr memrange
    76  6395 d412d410           	+PUSH32 d4
    77  6399 d426d424           	+PUSH32 a1
    78  639d a0d007a5249738c8...	+STD32 a1,D_OUTPTR		; putc writes there now
    79  63aa 202c64             	jsr pk_first
    80                          @l:
    81  63ad a720               	lda [a0]
    82  63af f008               	beq @e
    83  63b1 205917             	jsr listline
    84  63b4 205863             	jsr pk_nxt
    85  63b7 80f4               	bra @l
    86                          @e:
    87  63b9 a0d007b7388520c8...	+LDD32 D_OUTPTR,a0
    88  63c6 e220               	+A8
    89  63c8 a900               	lda #0
    90  63ca 8720               	sta [a0]
    91  63cc c220               	+A16
    92  63ce a0d007a900009738...	+CLRD32 D_OUTPTR		; back on the screen
    93  63da 205f0d             	jsr pstr
    94  63dd 4c69737465642000   	!tx "Listed ",0
    95  63e5 688514688516       	+POP32 d5
    96  63eb 688510688512       	+POP32 d4
    97                          	; fall into pk_tail
    98                          
    99                          ; print D4 as pdechex does, then " bytes at $" and D5 in 6 hex digits, a new line
   100                          pk_tail:
   101  63f1 d416d414           	+PUSH32 d5
   102  63f5 a5108504a5128506   	+MOV32 d4,d1
   103  63fd 202b67             	jsr pdechex
   104  6400 205f0d             	jsr pstr
   105  6403 2062797465732061...	!tx " bytes at $",0
   106  640f 688504688506       	+POP32 d1
   107  6415 a90600             	lda #6
   108  6418 201e64             	jsr pk_hex
   109  641b 4c420d             	jmp crlf
   110                          
   111                          ; print D1 in hex, at least A digits
   112                          pk_hex:
   113  641e 8508               	sta d2
   114  6420 640a               	stz d2+2
   115  6422 64006402           	+CLR32 d0
   116  6426 208f84             	jsr hextext
   117  6429 4c740d             	jmp puts
   118                          
   119                          ; A0 = the first line (D_SIZE(A6))
   120                          pk_first:
   121  642c a90040             	lda #D_SIZE
   122  642f a22000             	ldx #a0
   123                          	; fall into pk_lea
   124                          
   125                          ; the pseudo register at X = A6 + A
   126                          pk_lea:
   127  6432 18                 	clc
   128  6433 6538               	adc a6
   129  6435 9500               	sta 0,x
   130  6437 a53a               	lda a6+2
   131  6439 690000             	adc #0
   132  643c 9502               	sta 2,x
   133  643e 60                 	rts
   134                          
   135                          ; INGEST address: the text at address, up to a zero byte, is merged into the program a
   136                          ; line at a time, as if it had been typed: a numbered line goes in (replacing one with
   137                          ; that number), a number on its own deletes that line. Blank lines are skipped; lines
   138                          ; end with a line feed, a carriage return, or both. The variables are cleared afterwards
   139                          st_ingest:
   140  643f 203f7c             	jsr evaladdr
   141  6442 a5048528a506852a   	+MOV32 d1,a2
   142  644a a5048520a5068522   	+MOV32 d1,a0			; find the end
   143                          @z:
   144  6452 a522c92000d005a5...	+CMPI32 X1CEND,a0
   145  645e 9003               	bcc @z1
   146  6460 4c5263             	jmp pk_fc			; no zero before the end of memory
   147                          @z1:
   148  6463 a720               	lda [a0]
   149  6465 e620d002e622       	+INC32 a0
   150  646b 29ff00             	and #$00ff
   151  646e d0e2               	bne @z
   152  6470 a5208510a5228512   	+MOV32 a0,d4
   153  6478 38a510e5288510a5...	+SUB32 a2,d4			; its length (with the zero)
   154  6485 a5288524a52a8526   	+MOV32 a2,a1
   155  648d 200963             	jsr pk_inblk			; it mustn't be where the program goes (or in low memory)
   156  6490 a0d407a5289738c8...	+STD32 a2,D_INGP
   157  649d a0d807a900009738...	+CLRD32 D_INGN
   158  64a9 a0dc07a900009738...	+CLRD32 D_INGL
   159                          @line:
   160  64b5 a0dc07             	ldy #D_INGL
   161  64b8 209266             	jsr pk_incd
   162  64bb a0d407b7388528c8...	+LDD32 D_INGP,a2
   163                          @sp:
   164  64c8 a728               	lda [a2]			; leading spaces and tabs
   165  64ca 29ff00             	and #$00ff
   166  64cd c92000             	cmp #' '
   167  64d0 f005               	beq @sk
   168  64d2 c90900             	cmp #9
   169  64d5 d008               	bne @se
   170                          @sk:
   171  64d7 e628d002e62a       	+INC32 a2
   172  64dd 80e9               	bra @sp
   173                          @se:
   174  64df c90000             	cmp #0
   175  64e2 d003               	bne @s1
   176  64e4 4c1a66             	jmp @done
   177                          @s1:
   178  64e7 c90d00             	cmp #13
   179  64ea f005               	beq @e1				; a blank line
   180  64ec c90a00             	cmp #10
   181  64ef d003               	bne @s2
   182                          @e1:
   183  64f1 4ce865             	jmp @eol
   184                          @s2:
   185                          	; the line, up to its end, into a temporary copy (tabs made spaces)
   186  64f4 a00000             	ldy #0
   187                          @ll:
   188  64f7 b728               	lda [a2],y
   189  64f9 29ff00             	and #$00ff
   190  64fc f013               	beq @le
   191  64fe c90d00             	cmp #13
   192  6501 f00e               	beq @le
   193  6503 c90a00             	cmp #10
   194  6506 f009               	beq @le
   195  6508 c8                 	iny
   196  6509 d0ec               	bne @ll				; (65536 or more: too long)
   197                          @ls:
   198  650b a914004ccf1a       	+ERROR E_LL
   199                          @le:
   200  6511 c0ffff             	cpy #$ffff
   201  6514 f0f5               	beq @ls				; (with the zero, more than 65535)
   202  6516 840c               	sty d3
   203  6518 640e               	stz d3+2
   204  651a c8                 	iny
   205  651b 8400               	sty d0
   206  651d 6402               	stz d0+2
   207  651f d42ad428           	+PUSH32 a2
   208  6523 d40ed40c           	+PUSH32 d3
   209  6527 207677             	jsr talloc			; -> A0
   210  652a 68850c68850e       	+POP32 d3
   211  6530 68852868852a       	+POP32 a2
   212  6536 a5208534a5228536   	+MOV32 a0,a5
   213  653e a00000             	ldy #0
   214  6541 e220               	+A8
   215                          @cl:
   216  6543 c40c               	cpy d3
   217  6545 f00d               	beq @ce
   218  6547 b728               	lda [a2],y
   219  6549 c909               	cmp #9
   220  654b d002               	bne @cs
   221  654d a920               	lda #' '
   222                          @cs:
   223  654f 9720               	sta [a0],y
   224  6551 c8                 	iny
   225  6552 80ef               	bra @cl
   226                          @ce:
   227  6554 a900               	lda #0
   228  6556 9720               	sta [a0],y
   229  6558 c220               	+A16
   230  655a 18a528650c8528a5...	+ADD32 d3,a2
   231  6567 a0d407a5289738c8...	+STD32 a2,D_INGP		; (at the end of this line)
   232  6574 a73429ff00         	+GETC a5
   233  6579 8500               	sta d0
   234  657b 6402               	stz d0+2
   235  657d 20b50e             	jsr isdigit
   236  6580 9003               	bcc @dg
   237  6582 4c3966             	jmp @nonum
   238                          @dg:
   239                          	; the same as a line typed in
   240  6585 202505             	jsr linenum
   241  6588 a500851ca502851e   	+MOV32 d0,d7
   242  6590 205c0e             	jsr skipsp
   243  6593 a90003             	lda #D_CRUNCH
   244  6596 a22400             	ldx #a1
   245  6599 203264             	jsr pk_lea
   246  659c 20d60f             	jsr crunch
   247  659f a5248518a526851a   	+MOV32 a1,d6
   248  65a7 a90003             	lda #D_CRUNCH
   249  65aa a22000             	ldx #a0
   250  65ad 203264             	jsr pk_lea
   251  65b0 38a518e5208518a5...	+SUB32 a0,d6
   252  65bd a51ac90000d005a5...	+CMPI32 1,d6
   253  65c9 d004               	bne @ins
   254  65cb 6418641a           	+CLR32 d6			; just a number: delete that line
   255                          @ins:
   256  65cf 20e10a             	jsr edit_line
   257  65d2 207c0c             	jsr clear_all
   258  65d5 a0d807             	ldy #D_INGN
   259  65d8 209266             	jsr pk_incd
   260  65db a0d407b7388528c8...	+LDD32 D_INGP,a2
   261                          @eol:
   262  65e8 a728               	lda [a2]			; past the line end: CR, LF or CR LF
   263  65ea 29ff00             	and #$00ff
   264  65ed f02b               	beq @done
   265  65ef e628d002e62a       	+INC32 a2
   266  65f5 c90d00             	cmp #13
   267  65f8 d010               	bne @nx
   268  65fa a728               	lda [a2]
   269  65fc 29ff00             	and #$00ff
   270  65ff c90a00             	cmp #10
   271  6602 d006               	bne @nx
   272  6604 e628d002e62a       	+INC32 a2
   273                          @nx:
   274  660a a0d407a5289738c8...	+STD32 a2,D_INGP
   275  6617 4cb564             	jmp @line
   276                          @done:
   277  661a 20a166             	jsr pk_clr
   278  661d 205f0d             	jsr pstr
   279  6620 496e676573746564...	!tx "Ingested ",0
   280  662a a0d807b7388504c8...	+LDD32 D_INGN,d1
   281  6637 8078               	bra pk_lines
   282                          @nonum:
   283  6639 20a166             	jsr pk_clr
   284  663c 205f0d             	jsr pstr
   285  663f 4c696e652000       	!tx "Line ",0
   286  6645 64006402           	+CLR32 d0
   287  6649 a0dc07b7388504c8...	+LDD32 D_INGL,d1
   288  6656 20ac0d             	jsr pint
   289  6659 205f0d             	jsr pstr
   290  665c 206f662074686520...	!tx " of the text has no line number: ",0
   291  667e a5348520a5368522   	+MOV32 a5,a0
   292  6686 20740d             	jsr puts
   293  6689 20420d             	jsr crlf
   294  668c a900004ccf1a       	+ERROR E_SN
   295                          
   296                          ; the long at D_x(A6) (Y = x) plus one
   297                          pk_incd:
   298  6692 b738               	lda [a6],y
   299  6694 1a                 	inc
   300  6695 9738               	sta [a6],y
   301  6697 d007               	bne @r
   302  6699 c8                 	iny
   303  669a c8                 	iny
   304  669b b738               	lda [a6],y
   305  669d 1a                 	inc
   306  669e 9738               	sta [a6],y
   307                          @r:
   308  66a0 60                 	rts
   309                          
   310                          ; the program has changed: clear the variables, can't CONTinue
   311                          pk_clr:
   312  66a1 207c0c             	jsr clear_all
   313  66a4 a04000a900009738...	+CLRD32 D_CONTPTR
   314  66b0 60                 	rts
   315                          
   316                          ; print D1 (unsigned), then " lines", a new line, and back to Ready
   317                          pk_lines:
   318  66b1 64006402           	+CLR32 d0
   319  66b5 20ac0d             	jsr pint
   320  66b8 205f0d             	jsr pstr
   321  66bb 206c696e65730d00   	!tx " lines",13,0
   322  66c3 4c0c04             	jmp ready			; (the program has changed: anything running stops)
   323                          
   324                          ; ---------------------------------------------------------------- PACK, UNPACK
   325                          
   326                          ; a big endian long at A0 (any address) -> D0, A0 after it
   327                          getlong:
   328  66c6 a00200             	ldy #2
   329  66c9 b720               	lda [a0],y
   330  66cb eb                 	xba
   331  66cc 8500               	sta d0
   332  66ce a720               	lda [a0]
   333  66d0 eb                 	xba
   334  66d1 8502               	sta d0+2
   335  66d3 18a5206904008520...	+ADDI32 4,a0
   336  66e2 60                 	rts
   337                          ; D0 as a big endian long at A1 (any address), A1 after it. keeps D0
   338                          putlong:
   339  66e3 a502               	lda d0+2
   340  66e5 eb                 	xba
   341  66e6 8724               	sta [a1]
   342  66e8 a00200             	ldy #2
   343  66eb a500               	lda d0
   344  66ed eb                 	xba
   345  66ee 9724               	sta [a1],y
   346  66f0 18a5246904008524...	+ADDI32 4,a1
   347  66ff 60                 	rts
   348                          
   349                          ; the sum of D1 bytes at A0 -> D0 (a byte sum: the same whichever way round the words
   350                          ; and longs are). changes A0, D1
   351                          cksum:
   352  6700 64006402           	+CLR32 d0
   353  6704 a00000             	ldy #0
   354                          @l:
   355  6707 a5040506           	+TST32 d1
   356  670b f01d               	beq @r
   357  670d b720               	lda [a0],y
   358  670f 29ff00             	and #$00ff
   359  6712 18                 	clc
   360  6713 6500               	adc d0
   361  6715 8500               	sta d0
   362  6717 9002               	bcc @n
   363  6719 e602               	inc d0+2
   364                          @n:
   365  671b c8                 	iny
   366  671c d002               	bne @d
   367  671e e622               	inc a0+2			; on to the next 64K
   368                          @d:
   369  6720 a504d002c606c604   	+DEC32 d1
   370  6728 80dd               	bra @l
   371                          @r:
   372  672a 60                 	rts
   373                          
   374                          ; print D1 as decimal, then " ($hex)"
   375                          pdechex:
   376  672b d406d404           	+PUSH32 d1
   377  672f 64006402           	+CLR32 d0
   378  6733 20ac0d             	jsr pint
   379  6736 205f0d             	jsr pstr
   380  6739 20282400           	!tx " ($",0
   381  673d 688504688506       	+POP32 d1
   382  6743 a90100             	lda #1
   383  6746 201e64             	jsr pk_hex
   384  6749 a92900             	lda #')'
   385  674c 8500               	sta d0
   386  674e 4cfd0c             	jmp putc
   387                          
   388                          ; one line header from A0 to A1 with its words and long the other way round (A0 = A1
   389                          ; is fine): little endian <-> big endian. -> X = the length word as it was at A0, A =
   390                          ; that word swapped
   391                          pk_swl:
   392  6751 a00400             	ldy #4
   393  6754 b720               	lda [a0],y
   394  6756 eb                 	xba
   395  6757 48                 	pha
   396  6758 a00200             	ldy #2
   397  675b b720               	lda [a0],y
   398  675d eb                 	xba
   399  675e a00400             	ldy #4
   400  6761 9724               	sta [a1],y			; (the high and low words change places too)
   401  6763 68                 	pla
   402  6764 a00200             	ldy #2
   403  6767 9724               	sta [a1],y
   404  6769 a720               	lda [a0]
   405  676b aa                 	tax
   406  676c eb                 	xba
   407  676d 8724               	sta [a1]
   408  676f 60                 	rts
   409                          
   410                          ; the line headers from A0 to A1 (the text is already there), up to the zero word.
   411                          ; Carry set: A0 is little endian (PACK); clear: A0 is big endian (UNPACK). A0 ends at
   412                          ; the zero word
   413                          pk_conv:
   414  6770 08                 	php
   415                          @l:
   416  6771 a720               	lda [a0]
   417  6773 f01e               	beq @d
   418  6775 205167             	jsr pk_swl
   419  6778 28                 	plp
   420  6779 08                 	php
   421  677a 9001               	bcc @a
   422  677c 8a                 	txa
   423                          @a:
   424  677d 48                 	pha
   425  677e 18                 	clc
   426  677f 6520               	adc a0
   427  6781 8520               	sta a0
   428  6783 9002               	bcc @b
   429  6785 e622               	inc a0+2
   430                          @b:
   431  6787 68                 	pla
   432  6788 18                 	clc
   433  6789 6524               	adc a1
   434  678b 8524               	sta a1
   435  678d 90e2               	bcc @l
   436  678f e626               	inc a1+2
   437  6791 80de               	bra @l
   438                          @d:
   439  6793 28                 	plp
   440  6794 60                 	rts
   441                          
   442                          ; PACK address: the program, packed (see PACKVER) at address
   443                          st_pack:
   444  6795 203f7c             	jsr evaladdr
   445  6798 a5048524a5068526   	+MOV32 d1,a1			; where
   446  67a0 a01000b738850cc8...	+LDD32 D_PRGEND,d3
   447  67ad 18a50c6902c0850c...	+ADDI32 2-D_SIZE,d3
   448  67bc 38a50ce538850ca5...	+SUB32 a6,d3			; the lines' length, with the zero word
   449  67c9 a50c8510a50e8512   	+MOV32 d3,d4
   450  67d1 18a5106914008510...	+ADDI32 PK_HDR,d4		; the whole thing
   451                          	; it has to be in RAM, not in the stack's low memory, not in BASIC's own block
   452  67e0 20f762             	jsr memrange
   453  67e3 d426d424           	+PUSH32 a1
   454  67e7 a00600             	ldy #6
   455                          @s:
   456  67ea b96b68             	lda pk_sig,y
   457  67ed 9724               	sta [a1],y
   458  67ef 88                 	dey
   459  67f0 88                 	dey
   460  67f1 10f7               	bpl @s
   461  67f3 18a5246908008524...	+ADDI32 8,a1
   462  6802 a901008500a90000...	+LDI32 PACKVER,d0
   463  680c 20e366             	jsr putlong
   464  680f a50c8500a50e8502   	+MOV32 d3,d0
   465  6817 20e366             	jsr putlong
   466  681a 202c64             	jsr pk_first
   467  681d a50c8504a50e8506   	+MOV32 d3,d1
   468  6825 200067             	jsr cksum
   469  6828 20e366             	jsr putlong
   470  682b 202c64             	jsr pk_first			; the lines
   471  682e a50c8500a50e8502   	+MOV32 d3,d0
   472  6836 20b677             	jsr copyb
   473                          	; their headers big endian, as the 68000 has them
   474  6839 a301               	lda 1,s
   475  683b 8524               	sta a1
   476  683d a303               	lda 3,s
   477  683f 8526               	sta a1+2
   478  6841 18a5246914008524...	+ADDI32 PK_HDR,a1
   479  6850 202c64             	jsr pk_first
   480  6853 38                 	sec
   481  6854 207067             	jsr pk_conv
   482  6857 688514688516       	+POP32 d5
   483  685d 205f0d             	jsr pstr
   484  6860 5061636b65642000   	!tx "Packed ",0
   485  6868 4cf163             	jmp pk_tail
   486                          pk_sig:
   487  686b 494d4c4250524f47   	!tx "IMLBPROG"
   488                          
   489                          ; UNPACK address: replace the program with the one packed at address (the variables
   490                          ; are cleared). Everything is checked before the program is touched
   491                          st_unpack:
   492  6873 203f7c             	jsr evaladdr
   493  6876 a5048528a506852a   	+MOV32 d1,a2			; the pack
   494  687e a5048500a5068502   	+MOV32 d1,d0
   495  6886 18a5006914008500...	+ADDI32 PK_HDR,d0
   496  6895 a502c92000d005a5...	+CMPI32 X1CEND+1,d0
   497  68a1 b03c               	bcs @np
   498  68a3 a00600             	ldy #6
   499                          @s:
   500  68a6 b728               	lda [a2],y
   501  68a8 d96b68             	cmp pk_sig,y
   502  68ab d032               	bne @np
   503  68ad 88                 	dey
   504  68ae 88                 	dey
   505  68af 10f5               	bpl @s
   506  68b1 a5288520a52a8522   	+MOV32 a2,a0
   507  68b9 18a5206908008520...	+ADDI32 8,a0
   508  68c8 20c666             	jsr getlong
   509  68cb a502c90000d005a5...	+CMPI32 PACKVER,d0
   510  68d7 f012               	beq @v
   511  68d9 a91f004ccf1a       	+ERROR E_PV
   512                          @np:
   513  68df a91e004ccf1a       	+ERROR E_NP
   514                          @om:
   515  68e5 a901004ccf1a       	+ERROR E_OM
   516                          @v:
   517  68eb 20c666             	jsr getlong
   518  68ee a500850ca502850e   	+MOV32 d0,d3			; the lines' length
   519  68f6 20c666             	jsr getlong
   520  68f9 a5008510a5028512   	+MOV32 d0,d4			; their checksum
   521                          	; a sensible length that fits (with room to spare) in this block
   522  6901 a50ec90000d005a5...	+CMPI32 LH+1+2,d3
   523  690d 90d0               	bcc @np
   524  690f a50c               	lda d3
   525  6911 4a                 	lsr
   526  6912 b0cb               	bcs @np
   527  6914 a5288500a52a8502   	+MOV32 a2,d0
   528  691c 18a5006914008500...	+ADDI32 PK_HDR,d0
   529  692b 18a500650c8500a5...	+ADD32 d3,d0
   530  6938 a502c92000d005a5...	+CMPI32 X1CEND+1,d0
   531  6944 b099               	bcs @np
   532  6946 a90044             	lda #D_SIZE+1024
   533  6949 a22000             	ldx #a0
   534  694c 203264             	jsr pk_lea
   535  694f 18a520650c8520a5...	+ADD32 d3,a0
   536  695c a00c00b7388540c8...	+LDD32 D_MEMTOP,t0
   537  6969 a522c542d004a520...	+CMP32 t0,a0
   538  6973 9003               	bcc @o1
   539  6975 4ce568             	jmp @om
   540                          @o1:
   541  6978 20b76a             	jsr pk_pkl			; A0 = the pack's lines
   542  697b a50c8504a50e8506   	+MOV32 d3,d1
   543  6983 200067             	jsr cksum
   544  6986 a502c512d004a500...	+CMP32 d4,d0
   545  6990 f003               	beq @c1
   546  6992 4cdf68             	jmp @np
   547                          @c1:
   548                          	; the lines: each one's length is even and big enough, the numbers go up, the
   549                          	; text ends with a zero, and the zero word comes right at the end
   550  6995 20b76a             	jsr pk_pkl			; this line
   551  6998 a520852ca522852e   	+MOV32 a0,a3
   552  69a0 18a52c650c852ca5...	+ADD32 d3,a3
   553  69ad 38a52ce90200852c...	+SUBI32 2,a3			; where the zero word has to be
   554  69bc 64146416           	+CLR32 d5			; lines
   555  69c0 6418641a           	+CLR32 d6			; the next number has to be at least this
   556                          @ln:
   557  69c4 a720               	lda [a0]			; the length (big endian)
   558  69c6 eb                 	xba
   559  69c7 8500               	sta d0
   560  69c9 6402               	stz d0+2
   561  69cb a500               	lda d0				; (xba sets Z from 8 bits only)
   562  69cd d003               	bne @nz
   563  69cf 4c5b6a             	jmp @end
   564                          @nz:
   565  69d2 4a                 	lsr
   566  69d3 b072               	bcs @np2
   567  69d5 a500               	lda d0
   568  69d7 c90700             	cmp #LH+1
   569  69da 906b               	bcc @np2
   570  69dc a5208524a5228526   	+MOV32 a0,a1
   571  69e4 18a52465008524a5...	+ADD32 d0,a1			; the next line
   572  69f1 a526c52ed004a524...	+CMP32 a3,a1
   573  69fb f002               	beq @in
   574  69fd b048               	bcs @np2
   575                          @in:
   576  69ff a00200             	ldy #2				; the number (big endian)
   577  6a02 b720               	lda [a0],y
   578  6a04 eb                 	xba
   579  6a05 8506               	sta d1+2
   580  6a07 a00400             	ldy #4
   581  6a0a b720               	lda [a0],y
   582  6a0c eb                 	xba
   583  6a0d 8504               	sta d1
   584  6a0f a506c9ffffd005a5...	+CMPI32 DIRECT,d1
   585  6a1b b02a               	bcs @np2
   586  6a1d a506c51ad004a504...	+CMP32 d6,d1
   587  6a27 901e               	bcc @np2
   588  6a29 a5048518a506851a   	+MOV32 d1,d6
   589  6a31 e618d002e61a       	+INC32 d6
   590  6a37 a400               	ldy d0				; the text's zero (or the padding after it)
   591  6a39 88                 	dey
   592  6a3a 88                 	dey
   593  6a3b b720               	lda [a0],y
   594  6a3d 8900ff             	bit #$ff00
   595  6a40 f008               	beq @zok
   596  6a42 89ff00             	bit #$00ff
   597  6a45 f003               	beq @zok
   598                          @np2:
   599  6a47 4cdf68             	jmp @np
   600                          @zok:
   601  6a4a e614d002e616       	+INC32 d5
   602  6a50 a5248520a5268522   	+MOV32 a1,a0
   603  6a58 4cc469             	jmp @ln
   604                          @end:
   605  6a5b a522c52ed004a520...	+CMP32 a3,a0
   606  6a65 d0e0               	bne @np2
   607                          	; all good: in it goes
   608  6a67 d416d414           	+PUSH32 d5
   609  6a6b 20b76a             	jsr pk_pkl
   610  6a6e a90040             	lda #D_SIZE
   611  6a71 a22400             	ldx #a1
   612  6a74 203264             	jsr pk_lea
   613  6a77 a50c8500a50e8502   	+MOV32 d3,d0
   614  6a7f 203655             	jsr movebytes
   615  6a82 202c64             	jsr pk_first			; the headers little endian
   616  6a85 a5208524a5228526   	+MOV32 a0,a1
   617  6a8d 18                 	clc
   618  6a8e 207067             	jsr pk_conv
   619  6a91 a01000a5209738c8...	+STD32 a0,D_PRGEND		; (the zero word)
   620  6a9e 20a166             	jsr pk_clr
   621  6aa1 205f0d             	jsr pstr
   622  6aa4 556e7061636b6564...	!tx "Unpacked ",0
   623  6aae 688504688506       	+POP32 d1
   624  6ab4 4cb166             	jmp pk_lines
   625                          
   626                          ; A0 = the pack's lines (A2 + PK_HDR)
   627                          pk_pkl:
   628  6ab7 a5288520a52a8522   	+MOV32 a2,a0
   629  6abf 18a5206914008520...	+ADDI32 PK_HDR,a0
   630  6ace 60                 	rts
   631                          
   632                          ; ---------------------------------------------------------------- big ellipses
   633                          
   634                          ; FACC (or FARG) = ((the long at X) op (the long at Y)) / 2, op: carry clear +, set -;
   635                          ; then stored at D_xxx(A6), A = xxx
   636                          pk_eh:
   637  6acf 48                 	pha
   638  6ad0 08                 	php
   639  6ad1 5a                 	phy
   640  6ad2 20f66a             	jsr pk_ldx
   641  6ad5 20e16d             	jsr bf_ldi
   642  6ad8 fa                 	plx
   643  6ad9 20f66a             	jsr pk_ldx
   644  6adc 20e66d             	jsr bf_argi
   645  6adf a20400             	ldx #FP_ADD-FP_INIT
   646  6ae2 28                 	plp
   647  6ae3 9001               	bcc @a
   648  6ae5 e8                 	inx				; FP_SUB
   649                          @a:
   650  6ae6 20366e             	jsr pk_fx
   651  6ae9 202a6e             	jsr bf_half
   652  6aec 68                 	pla
   653  6aed a22c00             	ldx #a3
   654  6af0 203264             	jsr pk_lea
   655  6af3 4c126e             	jmp bf_st
   656                          
   657                          ; D1 = the pseudo register at X
   658                          pk_ldx:
   659  6af6 b500               	lda 0,x
   660  6af8 8504               	sta d1
   661  6afa b502               	lda 2,x
   662  6afc 8506               	sta d1+2
   663  6afe 60                 	rts
   664                          
   665                          ; A1-A4 = the four D_E.. addresses from pk_etab+Y (Y = 0 rows, 8 columns)
   666                          pk_ld4:
   667  6aff a22400             	ldx #a1
   668                          @l:
   669  6b02 b9146b             	lda pk_etab,y
   670  6b05 203264             	jsr pk_lea
   671  6b08 c8                 	iny
   672  6b09 c8                 	iny
   673  6b0a e8                 	inx
   674  6b0b e8                 	inx
   675  6b0c e8                 	inx
   676  6b0d e8                 	inx
   677  6b0e e03400             	cpx #a1+16
   678  6b11 d0ef               	bne @l
   679  6b13 60                 	rts
   680                          pk_etab:
   681  6b14 a007b8079407ac07   	!word D_ECY, D_EB, D_ECX, D_EA	; rows
   682  6b1c 9407ac07a007b807   	!word D_ECX, D_EA, D_ECY, D_EB	; columns
   683                          
   684                          ; is the loop over: the pseudo register at X (not negative) >= A (the screen size), or
   685                          ; greater than D0 (signed)? carry set if so
   686                          pk_lim:
   687  6b24 8540               	sta t0
   688  6b26 b502               	lda 2,x
   689  6b28 d016               	bne @y
   690  6b2a b500               	lda 0,x
   691  6b2c c540               	cmp t0
   692  6b2e b010               	bcs @y
   693  6b30 38                 	sec
   694  6b31 a500               	lda d0
   695  6b33 f500               	sbc 0,x
   696  6b35 a502               	lda d0+2
   697  6b37 f502               	sbc 2,x
   698  6b39 5003               	bvc @v
   699  6b3b 490080             	eor #$8000
   700                          @v:
   701  6b3e 0a                 	asl				; carry = the sign of D0 - it
   702  6b3f 60                 	rts
   703                          @y:
   704  6b40 38                 	sec
   705  6b41 60                 	rts
   706                          
   707                          ; an ellipse in the rectangle D2-D5 (in order) more than 512 pixels across: worked out a
   708                          ; row (and, for the outline, a column) at a time on the screen, with floats. D6 = fill
   709                          ; (stack, after the pushes: D2 at 1,s, D3 5, D4 9, D5 13, D6 17, D7 21)
   710                          bigellipse:
   711  6b42 a50ac512d004a508...	+CMP32 d4,d2
   712  6b4c d003               	bne @w
   713  6b4e 4cd241             	jmp dline			; no width: a line (D4 = D2 already)
   714                          @w:
   715  6b51 a50ec516d004a50c...	+CMP32 d5,d3
   716  6b5b d003               	bne @h
   717  6b5d 4c2641             	jmp hline			; no height
   718                          @h:
   719  6b60 d41ed41c           	+PUSH32 d7
   720  6b64 d41ad418           	+PUSH32 d6
   721  6b68 d416d414           	+PUSH32 d5
   722  6b6c d412d410           	+PUSH32 d4
   723  6b70 d40ed40c           	+PUSH32 d3
   724  6b74 d40ad408           	+PUSH32 d2
   725                          	; the middle and the half sizes
   726  6b78 a20800             	ldx #d2
   727  6b7b a01000             	ldy #d4
   728  6b7e a99407             	lda #D_ECX
   729  6b81 18                 	clc
   730  6b82 20cf6a             	jsr pk_eh
   731  6b85 a21000             	ldx #d4
   732  6b88 a00800             	ldy #d2
   733  6b8b a9ac07             	lda #D_EA
   734  6b8e 38                 	sec
   735  6b8f 20cf6a             	jsr pk_eh
   736  6b92 a20c00             	ldx #d3
   737  6b95 a01400             	ldy #d5
   738  6b98 a9a007             	lda #D_ECY
   739  6b9b 18                 	clc
   740  6b9c 20cf6a             	jsr pk_eh
   741  6b9f a21400             	ldx #d5
   742  6ba2 a00c00             	ldy #d3
   743  6ba5 a9b807             	lda #D_EB
   744  6ba8 38                 	sec
   745  6ba9 20cf6a             	jsr pk_eh
   746                          	; the rows on the screen: x = middle +- a * sqrt(1 - ((y - middle) / b)^2)
   747  6bac a305               	lda 5,s
   748  6bae 850c               	sta d3
   749  6bb0 a307               	lda 7,s
   750  6bb2 850e               	sta d3+2
   751  6bb4 1004               	bpl @rl
   752  6bb6 640c640e           	+CLR32 d3
   753                          @rl:
   754  6bba a30d               	lda 13,s
   755  6bbc 8500               	sta d0
   756  6bbe a30f               	lda 15,s
   757  6bc0 8502               	sta d0+2
   758  6bc2 a0e601b738         	+LDD D_GH
   759  6bc7 a20c00             	ldx #d3
   760  6bca 20246b             	jsr pk_lim
   761  6bcd b044               	bcs @rd
   762  6bcf a50c8504a50e8506   	+MOV32 d3,d1
   763  6bd7 a00000             	ldy #0
   764  6bda 20ff6a             	jsr pk_ld4
   765  6bdd 20ac6c             	jsr bf_span			; -> D2, D4 (or N set: no span)
   766  6be0 3029               	bmi @rn
   767  6be2 a315               	lda 21,s			; the color
   768  6be4 851c               	sta d7
   769  6be6 a317               	lda 23,s
   770  6be8 851e               	sta d7+2
   771  6bea a311               	lda 17,s			; fill?
   772  6bec 0313               	ora 19,s
   773  6bee d018               	bne @rf
   774  6bf0 209140             	jsr pset
   775  6bf3 a508               	lda d2				; exg d2,d4
   776  6bf5 a610               	ldx d4
   777  6bf7 8510               	sta d4
   778  6bf9 8608               	stx d2
   779  6bfb a50a               	lda d2+2
   780  6bfd a612               	ldx d4+2
   781  6bff 8512               	sta d4+2
   782  6c01 860a               	stx d2+2
   783  6c03 209140             	jsr pset
   784  6c06 8003               	bra @rn
   785                          @rf:
   786  6c08 202641             	jsr hline
   787                          @rn:
   788  6c0b e60cd002e60e       	+INC32 d3
   789  6c11 80a7               	bra @rl
   790                          @rd:
   791  6c13 a311               	lda 17,s
   792  6c15 0313               	ora 19,s
   793  6c17 d06e               	bne @done
   794                          	; the outline needs the columns too (where it's steep, rows leave gaps)
   795  6c19 a301               	lda 1,s
   796  6c1b 8508               	sta d2
   797  6c1d a303               	lda 3,s
   798  6c1f 850a               	sta d2+2
   799  6c21 1004               	bpl @cl
   800  6c23 6408640a           	+CLR32 d2
   801                          @cl:
   802  6c27 a309               	lda 9,s
   803  6c29 8500               	sta d0
   804  6c2b a30b               	lda 11,s
   805  6c2d 8502               	sta d0+2
   806  6c2f a0e401b738         	+LDD D_GW
   807  6c34 a20800             	ldx #d2
   808  6c37 20246b             	jsr pk_lim
   809  6c3a b04b               	bcs @done
   810  6c3c a5088504a50a8506   	+MOV32 d2,d1
   811  6c44 d40ad408           	+PUSH32 d2
   812  6c48 a00800             	ldy #8
   813  6c4b 20ff6a             	jsr pk_ld4
   814  6c4e 20ac6c             	jsr bf_span			; -> D2, D4: the top and bottom
   815  6c51 3026               	bmi @cn
   816  6c53 a508850ca50a850e   	+MOV32 d2,d3
   817  6c5b a301               	lda 1,s
   818  6c5d 8508               	sta d2
   819  6c5f a303               	lda 3,s
   820  6c61 850a               	sta d2+2
   821  6c63 a319               	lda 25,s
   822  6c65 851c               	sta d7
   823  6c67 a31b               	lda 27,s
   824  6c69 851e               	sta d7+2
   825  6c6b 209140             	jsr pset
   826  6c6e a510850ca512850e   	+MOV32 d4,d3
   827  6c76 209140             	jsr pset
   828                          @cn:
   829  6c79 68850868850a       	+POP32 d2
   830  6c7f e608d002e60a       	+INC32 d2
   831  6c85 80a0               	bra @cl
   832                          @done:
   833  6c87 68850868850a       	+POP32 d2
   834  6c8d 68850c68850e       	+POP32 d3
   835  6c93 688510688512       	+POP32 d4
   836  6c99 688514688516       	+POP32 d5
   837  6c9f 68851868851a       	+POP32 d6
   838  6ca5 68851c68851e       	+POP32 d7
   839  6cab 60                 	rts
   840                          
   841                          ; for row (or column) D1 of an ellipse with middle (A1) and half size (A2) that way,
   842                          ; and middle (A3) and half size (A4) the other way: the two ends of the span across it
   843                          ; -> D2, D4 (clamped to -1..32767). N set (D0 = -1) if it doesn't reach that row. keeps
   844                          ; D3, D5-D7, A1-A4
   845                          bf_span:
   846  6cac d42ed42c           	+PUSH32 a3			; the other middle
   847  6cb0 20e16d             	jsr bf_ldi			; ((D1 - middle) / half) ^ 2
   848  6cb3 a5248520a5268522   	+MOV32 a1,a0
   849  6cbb 20fa6d             	jsr bf_arg
   850  6cbe a20500             	ldx #FP_SUB-FP_INIT
   851  6cc1 20366e             	jsr pk_fx
   852  6cc4 a5288520a52a8522   	+MOV32 a2,a0
   853  6ccc 20fa6d             	jsr bf_arg
   854  6ccf a20300             	ldx #FP_DIV-FP_INIT
   855  6cd2 20366e             	jsr pk_fx
   856  6cd5 a9e0fc8520a91b00...	+LDI32 FPACC,a0
   857  6cdf 20fa6d             	jsr bf_arg
   858  6ce2 a20200             	ldx #FP_MUL-FP_INIT
   859  6ce5 20366e             	jsr pk_fx
   860  6ce8 20c26d             	jsr pk_stet
   861  6ceb a92100             	lda #X+1			; 1 - that
   862  6cee a20000             	ldx #0
   863  6cf1 20396e             	jsr pk_fv
   864  6cf4 20cd6d             	jsr pk_aret
   865  6cf7 a20500             	ldx #FP_SUB-FP_INIT
   866  6cfa 20366e             	jsr pk_fx
   867  6cfd a21300             	ldx #FP_CLASS-FP_INIT
   868  6d00 20366e             	jsr pk_fx
   869  6d03 e220               	+A8
   870  6d05 afbffc1b           	lda FPCOND
   871  6d09 c220               	+A16
   872  6d0b 290200             	and #2
   873  6d0e d047               	bne @none			; negative: the ellipse doesn't reach this far
   874  6d10 a92100             	lda #X+1			; sqrt * the other half: how far either side
   875  6d13 a21200             	ldx #FP_FUNC-FP_INIT
   876  6d16 20396e             	jsr pk_fv
   877  6d19 a5308520a5328522   	+MOV32 a4,a0
   878  6d21 20fa6d             	jsr bf_arg
   879  6d24 a20200             	ldx #FP_MUL-FP_INIT
   880  6d27 20366e             	jsr pk_fx
   881  6d2a 20c26d             	jsr pk_stet
   882  6d2d a20500             	ldx #FP_SUB-FP_INIT		; other middle - that
   883  6d30 206b6d             	jsr pk_end
   884  6d33 a5048508a506850a   	+MOV32 d1,d2
   885  6d3b a20400             	ldx #FP_ADD-FP_INIT		; other middle + that
   886  6d3e 206b6d             	jsr pk_end
   887  6d41 a5048510a5068512   	+MOV32 d1,d4
   888  6d49 68852c68852e       	+POP32 a3
   889  6d4f 64006402           	+CLR32 d0
   890  6d53 a90000             	lda #0
   891  6d56 60                 	rts
   892                          @none:
   893  6d57 68852c68852e       	+POP32 a3
   894  6d5d a9ffff8500a9ffff...	+LDI32 -1,d0
   895  6d67 a9ffff             	lda #$ffff
   896  6d6a 60                 	rts
   897                          
   898                          ; (bf_span) FACC = the other middle (pushed by bf_span) op D_ET (X = op) -> D1
   899                          pk_end:
   900  6d6b da                 	phx
   901  6d6c a305               	lda 5,s
   902  6d6e 8520               	sta a0
   903  6d70 a307               	lda 7,s
   904  6d72 8522               	sta a0+2
   905  6d74 a9e0fc852ca91b00...	+LDI32 FPACC,a3
   906  6d7e 202470             	jsr fcopy
   907  6d81 20cd6d             	jsr pk_aret
   908  6d84 fa                 	plx
   909  6d85 20366e             	jsr pk_fx
   910                          	; fall into bf_int
   911                          
   912                          ; FACC rounded -> D1, clamped to -1..32767 (off the screen either way)
   913                          bf_int:
   914  6d88 a92700             	lda #X+7
   915  6d8b a21200             	ldx #FP_FUNC-FP_INIT
   916  6d8e 20396e             	jsr pk_fv
   917  6d91 a21400             	ldx #FP_ISAVEC-FP_INIT
   918  6d94 20366e             	jsr pk_fx
   919  6d97 20bd70             	jsr rdfpint
   920  6d9a a502               	lda d0+2
   921  6d9c 300e               	bmi @neg
   922  6d9e 0500               	ora d0
   923  6da0 0506               	ora d1+2
   924  6da2 d013               	bne @big
   925  6da4 a504               	lda d1
   926  6da6 c90080             	cmp #32768
   927  6da9 b00c               	bcs @big
   928  6dab 60                 	rts
   929                          @neg:
   930  6dac a9ffff8504a9ffff...	+LDI32 -1,d1
   931  6db6 60                 	rts
   932                          @big:
   933  6db7 a9ff7f8504a90000...	+LDI32 32767,d1
   934  6dc1 60                 	rts
   935                          
   936                          ; D_ET(A6) = FACC; FARG = D_ET(A6)
   937                          pk_stet:
   938  6dc2 a9c407             	lda #D_ET
   939  6dc5 a22c00             	ldx #a3
   940  6dc8 203264             	jsr pk_lea
   941  6dcb 8045               	bra bf_st
   942                          pk_aret:
   943  6dcd a9c407             	lda #D_ET
   944  6dd0 a22000             	ldx #a0
   945  6dd3 203264             	jsr pk_lea
   946  6dd6 8022               	bra bf_arg
   947                          
   948                          ; A = the sign of D1 as a word ($0000 or $ffff)
   949                          pk_sgn:
   950  6dd8 a90000             	lda #0
   951  6ddb a606               	ldx d1+2
   952  6ddd 1001               	bpl @r
   953  6ddf 3a                 	dec
   954                          @r:
   955  6de0 60                 	rts
   956                          
   957                          ; D1 (32 bits, signed) -> FACC / FARG (D0 = its sign; keeps D1)
   958                          bf_ldi:
   959  6de1 a92000             	lda #X
   960  6de4 8003               	bra pk_ild
   961                          bf_argi:
   962  6de6 a96000             	lda #XA
   963                          pk_ild:
   964  6de9 48                 	pha
   965  6dea 20d86d             	jsr pk_sgn
   966  6ded 8500               	sta d0
   967  6def 8502               	sta d0+2
   968  6df1 20a470             	jsr wrfpint
   969  6df4 68                 	pla
   970  6df5 a20700             	ldx #FP_ILOAD-FP_INIT
   971  6df8 803f               	bra pk_fv
   972                          ; FARG = the float at A0
   973                          bf_arg:
   974  6dfa d42ed42c           	+PUSH32 a3
   975  6dfe a9f0fc852ca91b00...	+LDI32 FPARG,a3
   976  6e08 202470             	jsr fcopy
   977  6e0b 68852c68852e       	+POP32 a3
   978  6e11 60                 	rts
   979                          ; the float at A3 = FACC
   980                          bf_st:
   981  6e12 d422d420           	+PUSH32 a0
   982  6e16 a9e0fc8520a91b00...	+LDI32 FPACC,a0
   983  6e20 202470             	jsr fcopy
   984  6e23 688520688522       	+POP32 a0
   985  6e29 60                 	rts
   986                          ; FACC = FACC / 2
   987                          bf_half:
   988  6e2a a96200             	lda #XA+2
   989  6e2d a20000             	ldx #0
   990  6e30 20396e             	jsr pk_fv
   991  6e33 a20300             	ldx #FP_DIV-FP_INIT
   992                          	; fall into pk_fx
   993                          
   994                          ; an FP command: A (8 bits) to FP_INIT+X; pk_fx sends X (FACC, 80 bit)
   995                          pk_fx:
   996  6e36 a92000             	lda #X
   997                          pk_fv:
   998  6e39 e220               	+A8
   999  6e3b 9f40fc1b           	sta FP_INIT,x
  1000  6e3f c220               	+A16
  1001  6e41 60                 	rts
  1002                          
  1003                          
  1004                          ; ---------------------------------------------------------------- DRAWTEXT, TEXTWIDTH
  1005                          
  1006                          ; A1 = the glyph in "font" of character A (not in the font: the box)
  1007                          pk_glyph:
  1008  6e42 38                 	sec
  1009  6e43 e92000             	sbc #32
  1010  6e46 9005               	bcc @box
  1011  6e48 c95f00             	cmp #95
  1012  6e4b 9003               	bcc @g
  1013                          @box:
  1014  6e4d a95f00             	lda #95
  1015                          @g:
  1016  6e50 8524               	sta a1				; * 10
  1017  6e52 0a                 	asl
  1018  6e53 0a                 	asl
  1019  6e54 6524               	adc a1
  1020  6e56 0a                 	asl
  1021  6e57 18                 	clc
  1022  6e58 6900d2             	adc #font & $ffff
  1023  6e5b 8524               	sta a1
  1024  6e5d a91c00             	lda #(font >> 16) & $ffff
  1025  6e60 690000             	adc #0
  1026  6e63 8526               	sta a1+2
  1027  6e65 60                 	rts
  1028                          
  1029                          ; a whole number (32 bits) to the long at D_xxx(A6), A = xxx
  1030                          pk_crd:
  1031  6e66 48                 	pha
  1032  6e67 202a7c             	jsr evalint
  1033  6e6a 20d86d             	jsr pk_sgn
  1034  6e6d c500               	cmp d0
  1035  6e6f d010               	bne @fc
  1036  6e71 c502               	cmp d0+2
  1037  6e73 d00c               	bne @fc
  1038  6e75 7a                 	ply
  1039  6e76 a504               	lda d1
  1040  6e78 9738               	sta [a6],y
  1041  6e7a c8                 	iny
  1042  6e7b c8                 	iny
  1043  6e7c a506               	lda d1+2
  1044  6e7e 9738               	sta [a6],y
  1045  6e80 60                 	rts
  1046                          @fc:
  1047  6e81 4c447d             	jmp fcerr
  1048                          
  1049                          ; D0 = the next character (peek): A = it, 8 bits
  1050                          pk_peek:
  1051  6e84 206f0e             	jsr peek
  1052  6e87 a500               	lda d0
  1053  6e89 29ff00             	and #$00ff
  1054  6e8c 60                 	rts
  1055                          
  1056                          ; DRAWTEXT(x, y, text$ [, color]): text in BASIC's font (see "font" at the end), the top
  1057                          ; left corner of the first letter at (x, y), in GRCOLOR or the color given. Only the
  1058                          ; letters' pixels are drawn; anything off the screen is left out
  1059                          st_drawtext:
  1060  6e8d f40000             	pea 0				; parentheses?
  1061  6e90 20846e             	jsr pk_peek
  1062  6e93 c92800             	cmp #'('
  1063  6e96 d00b               	bne @a
  1064  6e98 e634d002e636       	+INC32 a5
  1065  6e9e a90100             	lda #1
  1066  6ea1 8301               	sta 1,s
  1067                          @a:
  1068  6ea3 a9c001             	lda #D_GARG
  1069  6ea6 20666e             	jsr pk_crd
  1070  6ea9 a92c00850020800e   	+EXPECT ','
  1071  6eb1 a9c401             	lda #D_GARG+4
  1072  6eb4 20666e             	jsr pk_crd
  1073  6eb7 a92c00850020800e   	+EXPECT ','
  1074  6ebf 20197c             	jsr evalstr
  1075  6ec2 a08600             	ldy #D_VA+6			; the text: pointer, then length (on top)
  1076  6ec5 b738               	lda [a6],y
  1077  6ec7 48                 	pha
  1078  6ec8 a08400             	ldy #D_VA+4
  1079  6ecb b738               	lda [a6],y
  1080  6ecd 48                 	pha
  1081  6ece a08a00             	ldy #D_VA+10
  1082  6ed1 b738               	lda [a6],y
  1083  6ed3 48                 	pha
  1084  6ed4 a08800             	ldy #D_VA+8
  1085  6ed7 b738               	lda [a6],y
  1086  6ed9 48                 	pha
  1087  6eda a90200             	lda #2
  1088  6edd a0e0019738         	+STD D_GCNT
  1089  6ee2 20846e             	jsr pk_peek
  1090  6ee5 c92c00             	cmp #','
  1091  6ee8 d014               	bne @nc
  1092  6eea e634d002e636       	+INC32 a5
  1093  6ef0 a9c801             	lda #D_GARG+8
  1094  6ef3 20666e             	jsr pk_crd
  1095  6ef6 a90300             	lda #3
  1096  6ef9 a0e0019738         	+STD D_GCNT
  1097                          @nc:
  1098  6efe a309               	lda 9,s
  1099  6f00 f008               	beq @np
  1100  6f02 a92900850020800e   	+EXPECT ')'
  1101                          @np:
  1102  6f0a 20593f             	jsr gsetup			; (not a graphics mode: Illegal function call)
  1103  6f0d a90200             	lda #2
  1104  6f10 8500               	sta d0
  1105  6f12 6402               	stz d0+2
  1106  6f14 201c40             	jsr gcolor			; -> D7
  1107  6f17 688510688512       	+POP32 d4			; characters
  1108  6f1d 68852868852a       	+POP32 a2
  1109  6f23 68                 	pla
  1110  6f24 a0c001b7388514c8...	+LDD32 D_GARG,d5		; x
  1111  6f31 a0c401b7388518c8...	+LDD32 D_GARG+4,d6		; y
  1112                          @ch:
  1113  6f3e a5100512           	+TST32 d4
  1114  6f42 f07f               	beq @r
  1115  6f44 a510d002c612c610   	+DEC32 d4
  1116  6f4c a728               	lda [a2]
  1117  6f4e 29ff00             	and #$00ff
  1118  6f51 e628d002e62a       	+INC32 a2
  1119  6f57 20426e             	jsr pk_glyph
  1120  6f5a a724               	lda [a1]			; its width
  1121  6f5c 29ff00             	and #$00ff
  1122  6f5f 48                 	pha
  1123  6f60 e624d002e626       	+INC32 a1
  1124  6f66 a518850ca51a850e   	+MOV32 d6,d3			; row by row
  1125  6f6e a90800             	lda #8
  1126  6f71 8530               	sta a4
  1127                          @row:
  1128  6f73 a724               	lda [a1]
  1129  6f75 29ff00             	and #$00ff
  1130  6f78 852c               	sta a3
  1131  6f7a e624d002e626       	+INC32 a1
  1132  6f80 a52c               	lda a3
  1133  6f82 f025               	beq @rn				; nothing on this row
  1134  6f84 a5148508a516850a   	+MOV32 d5,d2
  1135                          @col:
  1136  6f8c a508               	lda d2
  1137  6f8e 38                 	sec
  1138  6f8f e514               	sbc d5
  1139  6f91 c301               	cmp 1,s
  1140  6f93 b014               	bcs @rn
  1141  6f95 062c               	asl a3				; bit 7 is the left pixel
  1142  6f97 a52c               	lda a3
  1143  6f99 890001             	bit #$0100
  1144  6f9c f003               	beq @cn
  1145  6f9e 209140             	jsr pset
  1146                          @cn:
  1147  6fa1 e608d002e60a       	+INC32 d2
  1148  6fa7 80e3               	bra @col
  1149                          @rn:
  1150  6fa9 e60cd002e60e       	+INC32 d3
  1151  6faf c630               	dec a4
  1152  6fb1 10c0               	bpl @row
  1153  6fb3 68                 	pla
  1154  6fb4 38                 	sec				; on to the next letter, a pixel further
  1155  6fb5 6514               	adc d5
  1156  6fb7 8514               	sta d5
  1157  6fb9 a516               	lda d5+2
  1158  6fbb 690000             	adc #0
  1159  6fbe 8516               	sta d5+2
  1160  6fc0 4c3e6f             	jmp @ch
  1161                          @r:
  1162  6fc3 60                 	rts
  1163                          
  1164                          ; TEXTWIDTH(text$): how many pixels wide DRAWTEXT draws it (the letters and the 1 pixel
  1165                          ; gaps between them; 0 for "")
  1166                          fn_textwidth:
  1167  6fc4 20ad7c             	jsr pstrarg
  1168  6fc7 a08400b7388528c8...	+LDD32 D_VA+4,a2
  1169  6fd4 a08800b7388510c8...	+LDD32 D_VA+8,d4
  1170  6fe1 64046406           	+CLR32 d1			; the width
  1171  6fe5 a5100512           	+TST32 d4
  1172  6fe9 f032               	beq @r
  1173                          @l:
  1174  6feb a728               	lda [a2]
  1175  6fed 29ff00             	and #$00ff
  1176  6ff0 e628d002e62a       	+INC32 a2
  1177  6ff6 20426e             	jsr pk_glyph
  1178  6ff9 a724               	lda [a1]
  1179  6ffb 29ff00             	and #$00ff
  1180  6ffe 38                 	sec				; and the gap after it
  1181  6fff 6504               	adc d1
  1182  7001 8504               	sta d1
  1183  7003 9002               	bcc @n
  1184  7005 e606               	inc d1+2
  1185                          @n:
  1186  7007 a510d002c612c610   	+DEC32 d4
  1187  700f a5100512           	+TST32 d4
  1188  7013 d0d6               	bne @l
  1189  7015 a504d002c606c604   	+DEC32 d1			; (no gap after the last one)
  1190                          @r:
  1191  701d 64006402           	+CLR32 d0
  1192  7021 4cc17c             	jmp setint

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
    29  7024 a00800             	ldy #8
    30  7027 b720               -	lda [a0],y
    31  7029 972c               	sta [a3],y
    32  702b 88                 	dey
    33  702c 88                 	dey
    34  702d 10f8               	bpl -
    35  702f 60                 	rts
    36                          
    37                          ; FPACC = the 10 bytes at D_VA+4 / at A0+4; and back. They keep the pseudo registers
    38                          nm_vain:
    39  7030 206470             	jsr nm_pva
    40                          nm_fin:
    41  7033 a00000             	ldy #0
    42  7036 bb                 -	tyx
    43  7037 b780               	lda [nm_p],y
    44  7039 9fe0fc1b           	sta FPACC,x
    45  703d c8                 	iny
    46  703e c8                 	iny
    47  703f c00a00             	cpy #10
    48  7042 d0f2               	bne -
    49  7044 60                 	rts
    50                          nm_a0in:
    51  7045 207470             	jsr nm_pa0
    52  7048 80e9               	bra nm_fin
    53                          nm_vaout:
    54  704a 206470             	jsr nm_pva
    55  704d 8003               	bra nm_fout
    56                          nm_a0out:
    57  704f 207470             	jsr nm_pa0
    58                          nm_fout:
    59  7052 a00000             	ldy #0
    60  7055 bb                 -	tyx
    61  7056 bfe0fc1b           	lda FPACC,x
    62  705a 9780               	sta [nm_p],y
    63  705c c8                 	iny
    64  705d c8                 	iny
    65  705e c00a00             	cpy #10
    66  7061 d0f2               	bne -
    67  7063 60                 	rts
    68                          nm_pva:
    69  7064 18a5386984008580...	+LEAD D_VA+4,nm_p
    70  7073 60                 	rts
    71                          nm_pa0:
    72  7074 18                 	clc
    73  7075 a520               	lda a0
    74  7077 690400             	adc #4
    75  707a 8580               	sta nm_p
    76  707c a522               	lda a0+2
    77  707e 690000             	adc #0
    78  7081 8582               	sta nm_p+2
    79  7083 60                 	rts
    80                          
    81                          ; FP_CLASS on FACC -> A = FPCOND
    82                          nm_class:
    83  7084 e220               	+A8
    84  7086 a920               	lda #X
    85  7088 8f53fc1b           	sta FP_CLASS
    86  708c afbffc1b           	lda FPCOND
    87  7090 c220               	+A16
    88  7092 29ff00             	and #$00ff
    89  7095 60                 	rts
    90                          
    91                          ; FACC after an operation: infinite -> Overflow, not a number -> Illegal function call
    92                          fcheck:
    93  7096 208470             	jsr nm_class
    94  7099 892000             	bit #$20
    95  709c d038               	bne nm_ov
    96  709e 891000             	bit #$10
    97  70a1 d039               	bne nm_fc
    98  70a3 60                 	rts
    99                          
   100                          ; D0:D1 to FPINT (little endian). keeps all registers
   101                          wrfpint:
   102  70a4 a504               	lda d1
   103  70a6 8fd8fc1b           	sta FPINT
   104  70aa a506               	lda d1+2
   105  70ac 8fdafc1b           	sta FPINT+2
   106  70b0 a500               	lda d0
   107  70b2 8fdcfc1b           	sta FPINT+4
   108  70b6 a502               	lda d0+2
   109  70b8 8fdefc1b           	sta FPINT+6
   110  70bc 60                 	rts
   111                          
   112                          ; FPINT -> D0:D1
   113                          rdfpint:
   114  70bd afd8fc1b           	lda FPINT
   115  70c1 8504               	sta d1
   116  70c3 afdafc1b           	lda FPINT+2
   117  70c7 8506               	sta d1+2
   118  70c9 afdcfc1b           	lda FPINT+4
   119  70cd 8500               	sta d0
   120  70cf afdefc1b           	lda FPINT+6
   121  70d3 8502               	sta d0+2
   122  70d5 60                 	rts
   123                          
   124                          nm_ov:
   125  70d6 a904004ccf1a       	+ERROR E_OV
   126                          nm_fc:
   127  70dc a906004ccf1a       	+ERROR E_FC
   128                          nm_tm:
   129  70e2 a903004ccf1a       	+ERROR E_TM
   130                          nm_om:
   131  70e8 a901004ccf1a       	+ERROR E_OM
   132                          nm_ls:
   133  70ee a90c004ccf1a       	+ERROR E_LS
   134                          
   135                          ; the value at A0 to an integer (floats are rounded), in place -> D0:D1. keeps A0-A2
   136                          toint:
   137  70f4 a720               	lda [a0]
   138  70f6 c90100             	cmp #T_INT
   139  70f9 d014               	bne @f
   140  70fb a00400             	ldy #4				; D0:D1 = the 8 bytes at A0+4 (high long first)
   141  70fe a20000             	ldx #0
   142  7101 b720               -	lda [a0],y
   143  7103 9500               	sta d0,x
   144  7105 c8                 	iny
   145  7106 c8                 	iny
   146  7107 e8                 	inx
   147  7108 e8                 	inx
   148  7109 e00800             	cpx #8
   149  710c d0f3               	bne -
   150  710e 60                 	rts
   151                          @f:
   152  710f c90200             	cmp #T_FLT
   153  7112 d0ce               	bne nm_tm
   154  7114 204570             	jsr nm_a0in
   155  7117 e220               	+A8
   156  7119 a927               	lda #X+7			; round
   157  711b 8f52fc1b           	sta FP_FUNC
   158  711f a920               	lda #X
   159  7121 8f54fc1b           	sta FP_ISAVEC
   160  7125 afbffc1b           	lda FPCOND
   161  7129 c220               	+A16
   162  712b 292000             	and #$20
   163  712e d0a6               	bne nm_ov
   164  7130 20bd70             	jsr rdfpint
   165  7133 a90100             	lda #T_INT
   166  7136 8720               	sta [a0]
   167  7138 a00400             	ldy #4
   168  713b a20000             	ldx #0
   169  713e b500               -	lda d0,x
   170  7140 9720               	sta [a0],y
   171  7142 c8                 	iny
   172  7143 c8                 	iny
   173  7144 e8                 	inx
   174  7145 e8                 	inx
   175  7146 e00800             	cpx #8
   176  7149 d0f3               	bne -
   177  714b 60                 	rts
   178                          
   179                          ; the value at A0 to a float, in place. keeps A0-A2 (and all the others)
   180                          toflt:
   181  714c a720               	lda [a0]
   182  714e c90200             	cmp #T_FLT
   183  7151 f03b               	beq @r
   184  7153 c90100             	cmp #T_INT
   185  7156 d08a               	bne nm_tm
   186  7158 a00800             	ldy #8				; FPINT = the low long, then the high long
   187  715b b720               	lda [a0],y
   188  715d 8fd8fc1b           	sta FPINT
   189  7161 a00a00             	ldy #10
   190  7164 b720               	lda [a0],y
   191  7166 8fdafc1b           	sta FPINT+2
   192  716a a00400             	ldy #4
   193  716d b720               	lda [a0],y
   194  716f 8fdcfc1b           	sta FPINT+4
   195  7173 a00600             	ldy #6
   196  7176 b720               	lda [a0],y
   197  7178 8fdefc1b           	sta FPINT+6
   198  717c e220               	+A8
   199  717e a920               	lda #X
   200  7180 8f47fc1b           	sta FP_ILOAD
   201  7184 c220               	+A16
   202  7186 a90200             	lda #T_FLT
   203  7189 8720               	sta [a0]
   204  718b 204f70             	jsr nm_a0out
   205                          @r:
   206  718e 60                 	rts
   207                          
   208                          ; compare D0:D1 with D2:D3 (signed) -> D4 = 1 equal, 2 less, 4 greater
   209                          cmp64:
   210  718f a50a               	lda d2+2
   211  7191 490080             	eor #$8000
   212  7194 8598               	sta nm_s
   213  7196 a502               	lda d0+2
   214  7198 490080             	eor #$8000
   215  719b c598               	cmp nm_s
   216  719d d012               	bne @ne
   217  719f a500               	lda d0
   218  71a1 c508               	cmp d2
   219  71a3 d00c               	bne @ne
   220  71a5 a506               	lda d1+2
   221  71a7 c50e               	cmp d3+2
   222  71a9 d006               	bne @ne
   223  71ab a504               	lda d1
   224  71ad c50c               	cmp d3
   225  71af f00c               	beq nm_eq
   226                          @ne:
   227  71b1 9005               	bcc nm_lt
   228                          nm_gt:
   229  71b3 a90400             	lda #4
   230  71b6 8008               	bra nm_d4
   231                          nm_lt:
   232  71b8 a90200             	lda #2
   233  71bb 8003               	bra nm_d4
   234                          nm_eq:
   235  71bd a90100             	lda #1
   236                          nm_d4:
   237  71c0 8510               	sta d4
   238  71c2 6412               	stz d4+2
   239  71c4 60                 	rts
   240                          
   241                          ; compare the strings VB and VA -> D4 = 1 equal, 2 less, 4 greater
   242                          strcmp:
   243  71c5 a09400b7388520c8...	+LDD32 D_VB+4,a0
   244  71d2 a09800b7388500c8...	+LDD32 D_VB+8,d0
   245  71df a08400b7388524c8...	+LDD32 D_VA+4,a1
   246  71ec a08800b7388504c8...	+LDD32 D_VA+8,d1
   247  71f9 a502c506d004a500...	+CMP32 d1,d0			; the shorter length (strings are at most 65535 long)
   248  7203 a600               	ldx d0
   249  7205 9002               	bcc @m
   250  7207 a604               	ldx d1
   251                          @m:
   252  7209 a00000             	ldy #0
   253  720c e00000             	cpx #0
   254  720f f010               	beq @len
   255                          @l:
   256  7211 e220               	+A8
   257  7213 b720               	lda [a0],y
   258  7215 d724               	cmp [a1],y
   259  7217 c220               	+A16
   260  7219 909d               	bcc nm_lt
   261  721b d096               	bne nm_gt
   262  721d c8                 	iny
   263  721e ca                 	dex
   264  721f d0f0               	bne @l
   265                          @len:
   266  7221 a502c506d004a500...	+CMP32 d1,d0
   267  722b 908b               	bcc nm_lt
   268  722d d084               	bne nm_gt
   269  722f 808c               	bra nm_eq
   270                          
   271                          ; D0 = D0 * D1, the low 32 bits. keeps D1-D7
   272                          mul32lo:
   273  7231 205172             	jsr nm_mu
   274  7234 a5688500a56a8502   	+MOV32 rt_r,d0
   275  723c 60                 	rts
   276                          
   277                          ; D0:D1 = D0 * D1 (unsigned 32 x 32 -> 64). keeps D2-D7
   278                          umul32:
   279  723d 205172             	jsr nm_mu
   280  7240 a5688504a56a8506   	+MOV32 rt_r,d1
   281  7248 a56c8500a56e8502   	+MOV32 rt_r+4,d0
   282  7250 60                 	rts
   283                          
   284                          nm_mu:
   285  7251 a5008560a5028562   	+MOV32 d0,rt_x
   286  7259 a5048564a5068566   	+MOV32 d1,rt_y
   287  7261 4cf600             	jmp rt_mulu32
   288                          
   289                          ; D0:D1 = D0:D1 * D2:D3 (the low 64 bits). keeps D2-D7
   290                          mul64:
   291  7264 a5048560a5068562   	+MOV32 d1,rt_x			; alo*blo, 64 bits
   292  726c a50c8564a50e8566   	+MOV32 d3,rt_y
   293  7274 20f600             	jsr rt_mulu32
   294  7277 a20600             	ldx #6
   295  727a b568               -	lda rt_r,x
   296  727c 9588               	sta nm_w,x
   297  727e ca                 	dex
   298  727f ca                 	dex
   299  7280 10f8               	bpl -
   300  7282 a5008560a5028562   	+MOV32 d0,rt_x			; + ahi*blo << 32
   301  728a a50c8564a50e8566   	+MOV32 d3,rt_y
   302  7292 20b972             	jsr nm_mad
   303  7295 a5048560a5068562   	+MOV32 d1,rt_x			; + alo*bhi << 32
   304  729d a5088564a50a8566   	+MOV32 d2,rt_y
   305  72a5 20b972             	jsr nm_mad
   306  72a8 a5888504a58a8506   	+MOV32 nm_w,d1
   307  72b0 a58c8500a58e8502   	+MOV32 nm_w+4,d0
   308  72b8 60                 	rts
   309                          
   310                          nm_mad:
   311  72b9 20f600             	jsr rt_mulu32
   312  72bc 18                 	clc
   313  72bd a58c               	lda nm_w+4
   314  72bf 6568               	adc rt_r
   315  72c1 858c               	sta nm_w+4
   316  72c3 a58e               	lda nm_w+6
   317  72c5 656a               	adc rt_r+2
   318  72c7 858e               	sta nm_w+6
   319  72c9 60                 	rts
   320                          
   321                          ; the 64 bit number at direct page X (high long), X+4 (low long) = -itself
   322                          nm_neg64:
   323  72ca 38                 	sec
   324  72cb a90000             	lda #0
   325  72ce f504               	sbc 4,x
   326  72d0 9504               	sta 4,x
   327  72d2 a90000             	lda #0
   328  72d5 f506               	sbc 6,x
   329  72d7 9506               	sta 6,x
   330  72d9 a90000             	lda #0
   331  72dc f500               	sbc 0,x
   332  72de 9500               	sta 0,x
   333  72e0 a90000             	lda #0
   334  72e3 f502               	sbc 2,x
   335  72e5 9502               	sta 2,x
   336  72e7 60                 	rts
   337                          
   338                          ; D0:D1 / D2:D3 (signed, rounding toward zero) -> D0:D1 quotient, D2:D3 remainder (with
   339                          ; the sign of the dividend). keeps D4-D7
   340                          divs64:
   341  72e8 a508               	lda d2
   342  72ea 050a               	ora d2+2
   343  72ec 050c               	ora d3
   344  72ee 050e               	ora d3+2
   345  72f0 d006               	bne @go
   346  72f2 a905004ccf1a       	+ERROR E_DZ
   347                          @go:
   348  72f8 6498               	stz nm_s
   349  72fa a502               	lda d0+2
   350  72fc 100b               	bpl @p1
   351  72fe a20000             	ldx #d0
   352  7301 20ca72             	jsr nm_neg64
   353  7304 a90300             	lda #3
   354  7307 8598               	sta nm_s
   355                          @p1:
   356  7309 a50a               	lda d2+2
   357  730b 100d               	bpl @p2
   358  730d a20800             	ldx #d2
   359  7310 20ca72             	jsr nm_neg64
   360  7313 a598               	lda nm_s
   361  7315 490100             	eor #1
   362  7318 8598               	sta nm_s
   363                          @p2:
   364  731a 6488               	stz nm_w			; the remainder (little endian)
   365  731c 648a               	stz nm_w+2
   366  731e 648c               	stz nm_w+4
   367  7320 648e               	stz nm_w+6
   368  7322 a24000             	ldx #64
   369                          @l:
   370  7325 0604               	asl d1
   371  7327 2606               	rol d1+2
   372  7329 2600               	rol d0
   373  732b 2602               	rol d0+2
   374  732d 2688               	rol nm_w
   375  732f 268a               	rol nm_w+2
   376  7331 268c               	rol nm_w+4
   377  7333 268e               	rol nm_w+6
   378  7335 a58e               	lda nm_w+6
   379  7337 c50a               	cmp d2+2
   380  7339 d010               	bne @c
   381  733b a58c               	lda nm_w+4
   382  733d c508               	cmp d2
   383  733f d00a               	bne @c
   384  7341 a58a               	lda nm_w+2
   385  7343 c50e               	cmp d3+2
   386  7345 d004               	bne @c
   387  7347 a588               	lda nm_w
   388  7349 c50c               	cmp d3
   389                          @c:
   390  734b 901b               	bcc @nx
   391  734d 38                 	sec
   392  734e a588               	lda nm_w
   393  7350 e50c               	sbc d3
   394  7352 8588               	sta nm_w
   395  7354 a58a               	lda nm_w+2
   396  7356 e50e               	sbc d3+2
   397  7358 858a               	sta nm_w+2
   398  735a a58c               	lda nm_w+4
   399  735c e508               	sbc d2
   400  735e 858c               	sta nm_w+4
   401  7360 a58e               	lda nm_w+6
   402  7362 e50a               	sbc d2+2
   403  7364 858e               	sta nm_w+6
   404  7366 e604               	inc d1				; a quotient bit (bit 0 is clear after the shift)
   405                          @nx:
   406  7368 ca                 	dex
   407  7369 d0ba               	bne @l
   408  736b a588850ca58a850e   	+MOV32 nm_w,d3
   409  7373 a58c8508a58e850a   	+MOV32 nm_w+4,d2
   410  737b 4698               	lsr nm_s
   411  737d 9006               	bcc @q
   412  737f a20000             	ldx #d0
   413  7382 20ca72             	jsr nm_neg64
   414                          @q:
   415  7385 4698               	lsr nm_s
   416  7387 9006               	bcc @r
   417  7389 a20800             	ldx #d2
   418  738c 20ca72             	jsr nm_neg64
   419                          @r:
   420  738f 60                 	rts
   421                          
   422                          ; D0:D1 as signed decimal text -> A0 (zero terminated, in D_NUMBUF). keeps D0-D7/A1-A6
   423                          itoa:
   424  7390 a5008588a502858a   	+MOV32 d0,nm_w			; nm_w = |D0:D1| (high long first)
   425  7398 a504858ca506858e   	+MOV32 d1,nm_w+4
   426  73a0 6498               	stz nm_s
   427  73a2 a502               	lda d0+2
   428  73a4 1008               	bpl @p
   429  73a6 e698               	inc nm_s
   430  73a8 a28800             	ldx #nm_w
   431  73ab 20ca72             	jsr nm_neg64
   432                          @p:
   433  73ae a02801             	ldy #D_NUMBUF+40
   434  73b1 a90000             	lda #0
   435                          @l:
   436  73b4 e220               	+A8
   437  73b6 9738               	sta [a6],y
   438  73b8 c220               	+A16
   439  73ba a90000             	lda #0				; nm_w = nm_w / 10, A = the remainder
   440  73bd a24000             	ldx #64
   441                          @d:
   442  73c0 068c               	asl nm_w+4
   443  73c2 268e               	rol nm_w+6
   444  73c4 2688               	rol nm_w
   445  73c6 268a               	rol nm_w+2
   446  73c8 2a                 	rol
   447  73c9 c90a00             	cmp #10
   448  73cc 9005               	bcc @n
   449  73ce e90a00             	sbc #10
   450  73d1 e68c               	inc nm_w+4
   451                          @n:
   452  73d3 ca                 	dex
   453  73d4 d0ea               	bne @d
   454  73d6 093000             	ora #'0'
   455  73d9 88                 	dey
   456  73da a688               	ldx nm_w
   457  73dc d0d6               	bne @l
   458  73de a68a               	ldx nm_w+2
   459  73e0 d0d2               	bne @l
   460  73e2 a68c               	ldx nm_w+4
   461  73e4 d0ce               	bne @l
   462  73e6 a68e               	ldx nm_w+6
   463  73e8 d0ca               	bne @l
   464  73ea e220               	+A8
   465  73ec 9738               	sta [a6],y
   466  73ee c220               	+A16
   467  73f0 a598               	lda nm_s
   468  73f2 f00a               	beq nm_a0y
   469  73f4 88                 	dey
   470  73f5 a92d00             	lda #'-'
   471  73f8 e220               	+A8
   472  73fa 9738               	sta [a6],y
   473  73fc c220               	+A16
   474                          ; A0 = A6 + Y
   475                          nm_a0y:
   476  73fe 98                 	tya
   477  73ff 18                 	clc
   478  7400 6538               	adc a6
   479  7402 8520               	sta a0
   480  7404 a53a               	lda a6+2
   481  7406 690000             	adc #0
   482  7409 8522               	sta a0+2
   483  740b 60                 	rts
   484                          
   485                          ; VA (a number) as text -> A0 (zero terminated), no spaces added
   486                          numtext:
   487  740c a08000b738         	+LDD D_VA
   488  7411 c90100             	cmp #T_INT
   489  7414 d01d               	bne @f
   490  7416 a08400b7388500c8...	+LDD32 D_VA+4,d0
   491  7423 a08800b7388504c8...	+LDD32 D_VA+8,d1
   492  7430 4c9073             	jmp itoa
   493                          @f:
   494  7433 203070             	jsr nm_vain
   495  7436 e220               	+A8
   496  7438 a932               	lda #X+18			; 18 significant digits
   497  743a 8f51fc1b           	sta FP_TOA
   498  743e a20000             	ldx #0
   499  7441 a00001             	ldy #D_NUMBUF
   500  7444 bfc0fc1b           -	lda FPASCII,x
   501  7448 9738               	sta [a6],y
   502  744a f00b               	beq @z
   503  744c e8                 	inx
   504  744d c8                 	iny
   505  744e e02000             	cpx #32
   506  7451 d0f1               	bne -
   507  7453 a900               	lda #0
   508  7455 9738               	sta [a6],y
   509                          @z:
   510  7457 c220               	+A16
   511  7459 a00001             	ldy #D_NUMBUF
   512  745c 20fe73             	jsr nm_a0y
   513  745f a720               	lda [a0]			; -0 is 0
   514  7461 c92d30             	cmp #'-'+'0'*256
   515  7464 d010               	bne @r
   516  7466 a00200             	ldy #2
   517  7469 b720               	lda [a0],y
   518  746b 29ff00             	and #$00ff
   519  746e d006               	bne @r
   520  7470 e620d002e622       	+INC32 a0
   521                          @r:
   522  7476 60                 	rts
   523                          
   524                          ; is the character in A (low byte) a hex digit? -> carry clear and A = its value if so
   525                          nm_hexa:
   526  7477 29ff00             	and #$00ff
   527  747a c96100             	cmp #'a'
   528  747d 9003               	bcc @u
   529  747f e92000             	sbc #$20
   530                          @u:
   531  7482 38                 	sec
   532  7483 e93000             	sbc #'0'
   533  7486 9014               	bcc @no
   534  7488 c90a00             	cmp #10
   535  748b 900d               	bcc @ok
   536  748d e90700             	sbc #7
   537  7490 c90a00             	cmp #10
   538  7493 9007               	bcc @no
   539  7495 c91000             	cmp #16
   540  7498 b001               	bcs @r
   541                          @ok:
   542  749a 18                 	clc
   543                          @r:
   544  749b 60                 	rts
   545                          @no:
   546  749c 38                 	sec
   547  749d 60                 	rts
   548                          
   549                          ; is the character in A a digit? carry clear if so. keeps A
   550                          nm_dig:
   551  749e c93000             	cmp #'0'
   552  74a1 9004               	bcc @no
   553  74a3 c93a00             	cmp #'9'+1
   554  74a6 60                 	rts
   555                          @no:
   556  74a7 38                 	sec
   557  74a8 60                 	rts
   558                          
   559                          ; is D0.B a hex digit? -> D0 = its value, carry clear if so
   560                          hexval:
   561  74a9 a500               	lda d0
   562  74ab 207774             	jsr nm_hexa
   563  74ae b002               	bcs @r
   564  74b0 8500               	sta d0
   565                          @r:
   566  74b2 60                 	rts
   567                          
   568                          ; D0:D1 = D0:D1 << 1
   569                          nm_x2:
   570  74b3 0604               	asl d1
   571  74b5 2606               	rol d1+2
   572  74b7 2600               	rol d0
   573  74b9 2602               	rol d0+2
   574  74bb 60                 	rts
   575                          
   576                          ; hex digits at A0 -> D0:D1, D2 = how many. Overflow if more than 16
   577                          hexnum:
   578  74bc 64006402           	+CLR32 d0
   579  74c0 64046406           	+CLR32 d1
   580  74c4 6408640a           	+CLR32 d2
   581                          @l:
   582  74c8 a720               	lda [a0]
   583  74ca 207774             	jsr nm_hexa
   584  74cd b024               	bcs @e
   585  74cf 850c               	sta d3
   586  74d1 640e               	stz d3+2
   587  74d3 e620d002e622       	+INC32 a0
   588  74d9 e608               	inc d2
   589  74db a508               	lda d2
   590  74dd c91100             	cmp #17
   591  74e0 b012               	bcs @ov
   592  74e2 a20400             	ldx #4
   593  74e5 20b374             -	jsr nm_x2
   594  74e8 ca                 	dex
   595  74e9 d0fa               	bne -
   596  74eb a504               	lda d1
   597  74ed 050c               	ora d3
   598  74ef 8504               	sta d1
   599  74f1 80d5               	bra @l
   600                          @e:
   601  74f3 60                 	rts
   602                          @ov:
   603  74f4 4cd670             	jmp nm_ov
   604                          
   605                          ; a number at A0 -> VA, A0 after it. N set (D0 = -1) if there isn't one. Forms: 123 (an
   606                          ; integer), 1.5 or 1E10 (a float), &HFF or 0FFh (hex, 64 bits)
   607                          parsenum:
   608  74f7 a720               	lda [a0]
   609  74f9 29ff00             	and #$00ff
   610  74fc c92600             	cmp #'&'
   611  74ff d02b               	bne @h
   612  7501 a00100             	ldy #1
   613  7504 b720               	lda [a0],y
   614  7506 29ff00             	and #$00ff
   615  7509 c94800             	cmp #'H'
   616  750c f005               	beq @amp
   617  750e c96800             	cmp #'h'
   618  7511 d016               	bne @fl
   619                          @amp:
   620  7513 18a5206902008520...	+ADDI32 2,a0
   621  7522 20bc74             	jsr hexnum
   622  7525 a508               	lda d2
   623  7527 d02d               	bne @int
   624                          @fl:
   625  7529 828001             	brl @fail
   626                          @h:
   627  752c a00000             	ldy #0				; hex with an h at the end? (it has to start with a digit)
   628                          @hl:
   629  752f b720               	lda [a0],y
   630  7531 207774             	jsr nm_hexa
   631  7534 b003               	bcs @he
   632  7536 c8                 	iny
   633  7537 80f6               	bra @hl
   634                          @he:
   635  7539 c00000             	cpy #0
   636  753c f023               	beq @dec
   637  753e b720               	lda [a0],y
   638  7540 29ff00             	and #$00ff
   639  7543 c94800             	cmp #'H'
   640  7546 f005               	beq @hx
   641  7548 c96800             	cmp #'h'
   642  754b d014               	bne @dec
   643                          @hx:
   644  754d 20bc74             	jsr hexnum
   645  7550 e620d002e622       	+INC32 a0			; the h
   646                          @int:
   647  7556 20c17c             	jsr setint
   648  7559 a90000             	lda #0
   649  755c 8500               	sta d0
   650  755e 8502               	sta d0+2
   651  7560 60                 	rts
   652                          @dec:
   653  7561 a00000             	ldy #0				; Y: length so far
   654  7564 a20000             	ldx #0				; digits
   655  7567 649a               	stz nm_f			; float?
   656                          @d1:
   657  7569 b720               	lda [a0],y
   658  756b 29ff00             	and #$00ff
   659  756e 209e74             	jsr nm_dig
   660  7571 b004               	bcs @pt
   661  7573 c8                 	iny
   662  7574 e8                 	inx
   663  7575 80f2               	bra @d1
   664                          @pt:
   665  7577 c92e00             	cmp #'.'
   666  757a d011               	bne @ex
   667  757c e69a               	inc nm_f
   668  757e c8                 	iny
   669                          @d2:
   670  757f b720               	lda [a0],y
   671  7581 29ff00             	and #$00ff
   672  7584 209e74             	jsr nm_dig
   673  7587 b004               	bcs @ex
   674  7589 c8                 	iny
   675  758a e8                 	inx
   676  758b 80f2               	bra @d2
   677                          @ex:
   678  758d 869c               	stx nm_n
   679  758f 8a                 	txa
   680  7590 f03b               	beq @chk			; no digits: fails below
   681  7592 b720               	lda [a0],y
   682  7594 29ff00             	and #$00ff
   683  7597 c94500             	cmp #'E'
   684  759a f005               	beq @e1
   685  759c c96500             	cmp #'e'
   686  759f d02c               	bne @chk
   687                          @e1:
   688  75a1 bb                 	tyx				; in case it isn't an exponent
   689  75a2 c8                 	iny
   690  75a3 b720               	lda [a0],y
   691  75a5 29ff00             	and #$00ff
   692  75a8 c92b00             	cmp #'+'
   693  75ab f005               	beq @e2
   694  75ad c92d00             	cmp #'-'
   695  75b0 d001               	bne @e3
   696                          @e2:
   697  75b2 c8                 	iny
   698                          @e3:
   699  75b3 b720               	lda [a0],y
   700  75b5 29ff00             	and #$00ff
   701  75b8 209e74             	jsr nm_dig
   702  75bb 9003               	bcc @e4
   703  75bd 9b                 	txy				; not an exponent after all
   704  75be 800d               	bra @chk
   705                          @e4:
   706  75c0 e69a               	inc nm_f
   707                          @e5:
   708  75c2 c8                 	iny
   709  75c3 b720               	lda [a0],y
   710  75c5 29ff00             	and #$00ff
   711  75c8 209e74             	jsr nm_dig
   712  75cb 90f5               	bcc @e5
   713                          @chk:
   714  75cd 849e               	sty nm_len			; nm_st = the start, A0 after the number
   715  75cf a52085a0a52285a2   	+MOV32 a0,nm_st
   716  75d7 98                 	tya
   717  75d8 18                 	clc
   718  75d9 6520               	adc a0
   719  75db 8520               	sta a0
   720  75dd a522               	lda a0+2
   721  75df 690000             	adc #0
   722  75e2 8522               	sta a0+2
   723  75e4 a59c               	lda nm_n
   724  75e6 d003               	bne @nz
   725  75e8 4cac76             	jmp @fail
   726                          @nz:
   727  75eb a59a               	lda nm_f
   728  75ed d075               	bne @flt
   729  75ef a59c               	lda nm_n
   730  75f1 c91400             	cmp #20
   731  75f4 b06e               	bcs @flt
   732                          	; an integer of up to 19 digits (too big for 64 bits signed: a float)
   733  75f6 64006402           	+CLR32 d0
   734  75fa 64046406           	+CLR32 d1
   735  75fe a00000             	ldy #0
   736                          @il:
   737  7601 c49e               	cpy nm_len
   738  7603 f058               	beq @ichk
   739  7605 20b374             	jsr nm_x2			; *2
   740  7608 a5008590a5028592   	+MOV32 d0,nm_t
   741  7610 a5048594a5068596   	+MOV32 d1,nm_t+4
   742  7618 20b374             	jsr nm_x2			; *8
   743  761b 20b374             	jsr nm_x2
   744  761e b7a0               	lda [nm_st],y			; + the digit
   745  7620 29ff00             	and #$00ff
   746  7623 38                 	sec
   747  7624 e93000             	sbc #'0'
   748  7627 18                 	clc
   749  7628 6504               	adc d1
   750  762a 8504               	sta d1
   751  762c a506               	lda d1+2
   752  762e 690000             	adc #0
   753  7631 8506               	sta d1+2
   754  7633 a500               	lda d0
   755  7635 690000             	adc #0
   756  7638 8500               	sta d0
   757  763a a502               	lda d0+2
   758  763c 690000             	adc #0
   759  763f 8502               	sta d0+2
   760  7641 18                 	clc				; + *2
   761  7642 a504               	lda d1
   762  7644 6594               	adc nm_t+4
   763  7646 8504               	sta d1
   764  7648 a506               	lda d1+2
   765  764a 6596               	adc nm_t+6
   766  764c 8506               	sta d1+2
   767  764e a500               	lda d0
   768  7650 6590               	adc nm_t
   769  7652 8500               	sta d0
   770  7654 a502               	lda d0+2
   771  7656 6592               	adc nm_t+2
   772  7658 8502               	sta d0+2
   773  765a c8                 	iny
   774  765b 80a4               	bra @il
   775                          @ichk:
   776  765d a502               	lda d0+2
   777  765f 3003               	bmi @flt
   778  7661 4c5675             	jmp @int
   779                          @flt:
   780                          	; the driver reads it
   781  7664 a59e               	lda nm_len
   782  7666 c92000             	cmp #32
   783  7669 b041               	bcs @fail
   784  766b a00000             	ldy #0
   785  766e e220               	+A8
   786  7670 c49e               -	cpy nm_len
   787  7672 f00a               	beq +
   788  7674 b7a0               	lda [nm_st],y
   789  7676 bb                 	tyx
   790  7677 9fc0fc1b           	sta FPASCII,x
   791  767b c8                 	iny
   792  767c 80f2               	bra -
   793  767e bb                 +	tyx
   794  767f a900               	lda #0
   795  7681 9fc0fc1b           	sta FPASCII,x
   796  7685 a920               	lda #X
   797  7687 8f50fc1b           	sta FP_FROMA
   798  768b afbffc1b           	lda FPCOND
   799  768f c220               	+A16
   800  7691 294000             	and #$40
   801  7694 d016               	bne @fail
   802  7696 209670             	jsr fcheck
   803  7699 204a70             	jsr nm_vaout
   804  769c a90200             	lda #T_FLT
   805  769f a080009738         	+STD D_VA
   806  76a4 a90000             	lda #0
   807  76a7 8500               	sta d0
   808  76a9 8502               	sta d0+2
   809  76ab 60                 	rts
   810                          @fail:
   811  76ac a9ffff             	lda #$ffff
   812  76af 8500               	sta d0
   813  76b1 8502               	sta d0+2
   814  76b3 60                 	rts
   815                          
   816                          ; text at A0, length D0, to a number in VA. D0 = 0 if it was all a number (spaces around
   817                          ; it are fine), 1 if a number had other text after it, -1 if there was no number (VA = 0)
   818                          strnum:
   819  76b4 a502               	lda d0+2
   820  76b6 d007               	bne @63
   821  76b8 a500               	lda d0
   822  76ba c94000             	cmp #64
   823  76bd 9003               	bcc @c
   824                          @63:
   825  76bf a93f00             	lda #63
   826                          @c:
   827  76c2 aa                 	tax
   828  76c3 18a5386940018524...	+LEAD D_SCRATCH,a1
   829  76d2 a00000             	ldy #0
   830  76d5 e220               	+A8
   831  76d7 e00000             	cpx #0
   832  76da f008               	beq @z
   833  76dc b720               -	lda [a0],y
   834  76de 9724               	sta [a1],y
   835  76e0 c8                 	iny
   836  76e1 ca                 	dex
   837  76e2 d0f8               	bne -
   838                          @z:
   839  76e4 a900               	lda #0
   840  76e6 9724               	sta [a1],y
   841  76e8 c220               	+A16
   842  76ea a5248520a5268522   	+MOV32 a1,a0
   843  76f2 206f0f             	jsr peeka0
   844  76f5 641c641e           	+CLR32 d7			; negative
   845  76f9 a500               	lda d0
   846  76fb 29ff00             	and #$00ff
   847  76fe c92d00             	cmp #'-'
   848  7701 d004               	bne @pl
   849  7703 e61c               	inc d7
   850  7705 8005               	bra @sg
   851                          @pl:
   852  7707 c92b00             	cmp #'+'
   853  770a d006               	bne @n
   854                          @sg:
   855  770c e620d002e622       	+INC32 a0
   856                          @n:
   857  7712 a720               	lda [a0]
   858  7714 29ff00             	and #$00ff
   859  7717 c92e00             	cmp #'.'
   860  771a f00a               	beq @p
   861  771c c92600             	cmp #'&'
   862  771f f005               	beq @p
   863  7721 209e74             	jsr nm_dig
   864  7724 b02a               	bcs @none
   865                          @p:
   866  7726 20f774             	jsr parsenum			; (keeps D7)
   867  7729 a502               	lda d0+2
   868  772b 3023               	bmi @none
   869  772d a51c               	lda d7
   870  772f f00d               	beq @e
   871  7731 d422d420           	+PUSH32 a0
   872  7735 20123a             	jsr negva
   873  7738 688520688522       	+POP32 a0
   874                          @e:
   875  773e 206f0f             	jsr peeka0
   876  7741 a500               	lda d0
   877  7743 29ff00             	and #$00ff
   878  7746 f003               	beq @s
   879  7748 a90100             	lda #1
   880                          @s:
   881  774b 6402               	stz d0+2
   882  774d 8500               	sta d0
   883  774f 60                 	rts
   884                          @none:
   885  7750 64006402           	+CLR32 d0
   886  7754 64046406           	+CLR32 d1
   887  7758 20c17c             	jsr setint
   888  775b a9ffff             	lda #$ffff
   889  775e 8500               	sta d0
   890  7760 8502               	sta d0+2
   891  7762 60                 	rts
   892                          
   893                          ; ---------------------------------------------------------------- strings
   894                          
   895                          ; D1 = (D0 + 1) and -2
   896                          nm_even:
   897  7763 18                 	clc
   898  7764 a500               	lda d0
   899  7766 690100             	adc #1
   900  7769 29feff             	and #$fffe
   901  776c 8504               	sta d1
   902  776e a502               	lda d0+2
   903  7770 690000             	adc #0
   904  7773 8506               	sta d1+2
   905  7775 60                 	rts
   906                          
   907                          ; room for D0 bytes of temporary string -> A0. keeps D0
   908                          talloc:
   909  7776 206377             	jsr nm_even
   910  7779 a02000b7388520c8...	+LDD32 D_TMPPTR,a0
   911  7786 38a520e5048520a5...	+SUB32 d1,a0
   912  7793 a01e00             	ldy #D_STRTOP+2
   913  7796 a522               	lda a0+2
   914  7798 d738               	cmp [a6],y
   915  779a d007               	bne @c
   916  779c a01c00             	ldy #D_STRTOP
   917  779f a520               	lda a0
   918  77a1 d738               	cmp [a6],y
   919                          @c:
   920  77a3 b003               	bcs @ok
   921  77a5 4ce870             	jmp nm_om
   922                          @ok:
   923  77a8 a02000a5209738c8...	+STD32 a0,D_TMPPTR
   924  77b5 60                 	rts
   925                          
   926                          ; copy D0 bytes from A0 to A1 (A0 and A1 end after them, D0 = 0)
   927                          copyb:
   928  77b6 a500               	lda d0
   929  77b8 0502               	ora d0+2
   930  77ba f03f               	beq @r
   931  77bc a00000             	ldy #0
   932  77bf a600               	ldx d0				; X: the count mod 65536, D0+2: the 64K rounds left
   933  77c1 d002               	bne @l
   934  77c3 c602               	dec d0+2
   935                          @l:
   936  77c5 e220               	+A8
   937  77c7 b720               	lda [a0],y
   938  77c9 9724               	sta [a1],y
   939  77cb c220               	+A16
   940  77cd c8                 	iny
   941  77ce d004               	bne @n
   942  77d0 e622               	inc a0+2
   943  77d2 e626               	inc a1+2
   944                          @n:
   945  77d4 ca                 	dex
   946  77d5 d0ee               	bne @l
   947  77d7 a502               	lda d0+2
   948  77d9 f004               	beq @d
   949  77db c602               	dec d0+2
   950  77dd 80e6               	bra @l
   951                          @d:
   952  77df 6400               	stz d0
   953  77e1 98                 	tya
   954  77e2 18                 	clc
   955  77e3 6520               	adc a0
   956  77e5 8520               	sta a0
   957  77e7 a522               	lda a0+2
   958  77e9 690000             	adc #0
   959  77ec 8522               	sta a0+2
   960  77ee 98                 	tya
   961  77ef 18                 	clc
   962  77f0 6524               	adc a1
   963  77f2 8524               	sta a1
   964  77f4 a526               	lda a1+2
   965  77f6 690000             	adc #0
   966  77f9 8526               	sta a1+2
   967                          @r:
   968  77fb 60                 	rts
   969                          
   970                          ; VA = a new temporary string of D0 bytes -> A0 = where to put them. keeps D0
   971                          mkstr:
   972  77fc a502               	lda d0+2
   973  77fe d026               	bne nm_lsj
   974  7800 207677             	jsr talloc
   975                          nm_setstr:
   976  7803 a90300             	lda #T_STR
   977  7806 a080009738         	+STD D_VA
   978  780b a08400a5209738c8...	+STD32 a0,D_VA+4
   979  7818 a08800a5009738c8...	+STD32 d0,D_VA+8
   980  7825 60                 	rts
   981                          nm_lsj:
   982  7826 4cee70             	jmp nm_ls
   983                          
   984                          ; VA = VB + VA (strings)
   985                          concat:
   986  7829 a09800b7388500c8...	+LDD32 D_VB+8,d0
   987  7836 a08800             	ldy #D_VA+8
   988  7839 18                 	clc
   989  783a a500               	lda d0
   990  783c 7738               	adc [a6],y
   991  783e 8500               	sta d0
   992  7840 c8                 	iny
   993  7841 c8                 	iny
   994  7842 a502               	lda d0+2
   995  7844 7738               	adc [a6],y
   996  7846 8502               	sta d0+2
   997  7848 d0dc               	bne nm_lsj
   998  784a 207677             	jsr talloc
   999  784d a5208524a5228526   	+MOV32 a0,a1
  1000  7855 d422d420           	+PUSH32 a0
  1001  7859 d402d400           	+PUSH32 d0
  1002  785d a09400b7388520c8...	+LDD32 D_VB+4,a0
  1003  786a a09800b7388500c8...	+LDD32 D_VB+8,d0
  1004  7877 20b677             	jsr copyb
  1005  787a a08400b7388520c8...	+LDD32 D_VA+4,a0
  1006  7887 a08800b7388500c8...	+LDD32 D_VA+8,d0
  1007  7894 20b677             	jsr copyb
  1008  7897 688500688502       	+POP32 d0
  1009  789d 688520688522       	+POP32 a0
  1010  78a3 825dff             	brl nm_setstr
  1011                          
  1012                          ; nm_sz = the size of a heap block holding as many characters as the long at direct
  1013                          ; page X (BLKSIZE: ((n + 1) and -2) + 8)
  1014                          nm_bsz:
  1015  78a6 18                 	clc
  1016  78a7 b500               	lda 0,x
  1017  78a9 690900             	adc #9
  1018  78ac 29feff             	and #$fffe
  1019  78af 85ac               	sta nm_sz
  1020  78b1 b502               	lda 2,x
  1021  78b3 690000             	adc #0
  1022  78b6 85ae               	sta nm_sz+2
  1023  78b8 60                 	rts
  1024                          
  1025                          ; D1 = BLKSIZE(D0)
  1026                          nm_blksz:
  1027  78b9 a20000             	ldx #d0
  1028  78bc 20a678             	jsr nm_bsz
  1029  78bf a5ac8504a5ae8506   	+MOV32 nm_sz,d1
  1030  78c7 60                 	rts
  1031                          
  1032                          ; A0 = STRTOP, A2 = A0 + D1: carry set if A2 <= TMPPTR (it fits)
  1033                          nm_fit:
  1034  78c8 a01c00b7388520c8...	+LDD32 D_STRTOP,a0
  1035  78d5 18                 	clc
  1036  78d6 a520               	lda a0
  1037  78d8 6504               	adc d1
  1038  78da 8528               	sta a2
  1039  78dc a522               	lda a0+2
  1040  78de 6506               	adc d1+2
  1041  78e0 852a               	sta a2+2
  1042  78e2 a02200             	ldy #D_TMPPTR+2
  1043  78e5 b738               	lda [a6],y
  1044  78e7 c52a               	cmp a2+2
  1045  78e9 d007               	bne @r
  1046  78eb a02000             	ldy #D_TMPPTR
  1047  78ee b738               	lda [a6],y
  1048  78f0 c528               	cmp a2
  1049                          @r:
  1050  78f2 60                 	rts
  1051                          
  1052                          ; store the string VA in the descriptor at A1 (a string variable)
  1053                          strassign:
  1054  78f3 a08800b7388500c8...	+LDD32 D_VA+8,d0
  1055  7900 a500               	lda d0
  1056  7902 0502               	ora d0+2
  1057  7904 d018               	bne @ne
  1058  7906 20fb79             	jsr freestr			; empty
  1059  7909 a90000             	lda #0
  1060  790c 8724               	sta [a1]
  1061  790e a00200             	ldy #2
  1062  7911 9724               	sta [a1],y
  1063  7913 a00400             	ldy #4
  1064  7916 9724               	sta [a1],y
  1065  7918 a00600             	ldy #6
  1066  791b 9724               	sta [a1],y
  1067  791d 60                 	rts
  1068                          @ne:
  1069  791e 20b978             	jsr nm_blksz
  1070  7921 20c878             	jsr nm_fit
  1071  7924 b045               	bcs @ok
  1072  7926 d402d400           	+PUSH32 d0
  1073  792a d406d404           	+PUSH32 d1
  1074  792e d426d424           	+PUSH32 a1
  1075  7932 18a5386984008540...	+LEAD D_VA+4,t0			; the source can move too
  1076  7941 a04400a5409738c8...	+STD32 t0,D_GCROOT
  1077  794e 20957a             	jsr gc
  1078  7951 688524688526       	+POP32 a1
  1079  7957 688504688506       	+POP32 d1
  1080  795d 688500688502       	+POP32 d0
  1081  7963 20c878             	jsr nm_fit
  1082  7966 b003               	bcs @ok
  1083  7968 4ce870             	jmp nm_om
  1084                          @ok:
  1085  796b a01c00a5289738c8...	+STD32 a2,D_STRTOP
  1086  7978 a524               	lda a1				; owner
  1087  797a 8720               	sta [a0]
  1088  797c a00200             	ldy #2
  1089  797f a526               	lda a1+2
  1090  7981 9720               	sta [a0],y
  1091  7983 a00400             	ldy #4				; length
  1092  7986 a500               	lda d0
  1093  7988 9720               	sta [a0],y
  1094  798a a00600             	ldy #6
  1095  798d a502               	lda d0+2
  1096  798f 9720               	sta [a0],y
  1097  7991 18a5206908008520...	+ADDI32 8,a0
  1098  79a0 a520852ca522852e   	+MOV32 a0,a3			; the characters
  1099  79a8 d402d400           	+PUSH32 d0
  1100  79ac d426d424           	+PUSH32 a1
  1101  79b0 d42ed42c           	+PUSH32 a3
  1102  79b4 a5208524a5228526   	+MOV32 a0,a1
  1103  79bc a08400b7388520c8...	+LDD32 D_VA+4,a0
  1104  79c9 20b677             	jsr copyb
  1105  79cc 68852c68852e       	+POP32 a3
  1106  79d2 688524688526       	+POP32 a1
  1107  79d8 688500688502       	+POP32 d0
  1108  79de 20fb79             	jsr freestr
  1109  79e1 a52c               	lda a3
  1110  79e3 8724               	sta [a1]
  1111  79e5 a00200             	ldy #2
  1112  79e8 a52e               	lda a3+2
  1113  79ea 9724               	sta [a1],y
  1114  79ec a00400             	ldy #4
  1115  79ef a500               	lda d0
  1116  79f1 9724               	sta [a1],y
  1117  79f3 a00600             	ldy #6
  1118  79f6 a502               	lda d0+2
  1119  79f8 9724               	sta [a1],y
  1120                          nm_rts:
  1121  79fa 60                 	rts
  1122                          
  1123                          ; the descriptor at A1 lets go of its heap block. keeps D0/A1/A3
  1124                          freestr:
  1125  79fb a724               	lda [a1]
  1126  79fd 8508               	sta d2
  1127  79ff a00200             	ldy #2
  1128  7a02 b724               	lda [a1],y
  1129  7a04 850a               	sta d2+2
  1130  7a06 0508               	ora d2
  1131  7a08 f0f0               	beq nm_rts
  1132  7a0a a508               	lda d2				; only a heap block can be let go of (a parameter can
  1133  7a0c 4a                 	lsr				; point at program text or a temporary string)
  1134  7a0d b0eb               	bcs nm_rts
  1135  7a0f a01800b7388540c8...	+LDD32 D_STRBOT,t0
  1136  7a1c a50ac542d004a508...	+CMP32 t0,d2
  1137  7a26 906c               	bcc @r
  1138  7a28 a01c00b7388540c8...	+LDD32 D_STRTOP,t0
  1139  7a35 a50ac542d004a508...	+CMP32 t0,d2
  1140  7a3f b053               	bcs @r
  1141  7a41 38                 	sec
  1142  7a42 a508               	lda d2
  1143  7a44 e90800             	sbc #8
  1144  7a47 8528               	sta a2
  1145  7a49 a50a               	lda d2+2
  1146  7a4b e90000             	sbc #0
  1147  7a4e 852a               	sta a2+2
  1148  7a50 a728               	lda [a2]			; the block's owner must be A1
  1149  7a52 c524               	cmp a1
  1150  7a54 d03e               	bne @r
  1151  7a56 a00200             	ldy #2
  1152  7a59 b728               	lda [a2],y
  1153  7a5b c526               	cmp a1+2
  1154  7a5d d035               	bne @r
  1155  7a5f a90000             	lda #0
  1156  7a62 8728               	sta [a2]
  1157  7a64 9728               	sta [a2],y
  1158  7a66 a00400             	ldy #4				; its length
  1159  7a69 b728               	lda [a2],y
  1160  7a6b 8540               	sta t0
  1161  7a6d a00600             	ldy #6
  1162  7a70 b728               	lda [a2],y
  1163  7a72 8542               	sta t0+2
  1164  7a74 a24000             	ldx #t0
  1165  7a77 20a678             	jsr nm_bsz
  1166  7a7a a5ac8504a5ae8506   	+MOV32 nm_sz,d1
  1167  7a82 a02400             	ldy #D_GARBAGE
  1168  7a85 18                 	clc
  1169  7a86 b738               	lda [a6],y
  1170  7a88 6504               	adc d1
  1171  7a8a 9738               	sta [a6],y
  1172  7a8c c8                 	iny
  1173  7a8d c8                 	iny
  1174  7a8e b738               	lda [a6],y
  1175  7a90 6506               	adc d1+2
  1176  7a92 9738               	sta [a6],y
  1177                          @r:
  1178  7a94 60                 	rts
  1179                          
  1180                          ; garbage collection: slide the live strings in the heap down over the dead ones. A live
  1181                          ; block's owner still points at it. D_GCROOT, if set, is one more string pointer to update.
  1182                          ; keeps all the pseudo registers
  1183                          gc:
  1184  7a95 a05c07b7388580c8...	+LDD32 D_GCFLOOR,nm_p		; in an FN/PROC call: only what the call made
  1185  7aa2 a5800582           	+TST32 nm_p
  1186  7aa6 d00d               	bne @fl
  1187  7aa8 a01800b7388580c8...	+LDD32 D_STRBOT,nm_p
  1188                          @fl:
  1189  7ab5 a5808584a5828586   	+MOV32 nm_p,nm_q		; nm_p: from, nm_q: to
  1190  7abd a01c00b73885a4c8...	+LDD32 D_STRTOP,nm_top
  1191  7aca a04400b73885b4c8...	+LDD32 D_GCROOT,nm_root
  1192                          @l:
  1193  7ad7 a582c5a6d004a580...	+CMP32 nm_top,nm_p
  1194  7ae1 9042               	bcc @go
  1195  7ae3 a01c00a5849738c8...	+STD32 nm_q,D_STRTOP
  1196  7af0 a02400a900009738...	+CLRD32 D_GARBAGE
  1197  7afc a04400a900009738...	+CLRD32 D_GCROOT
  1198  7b08 60                 	rts
  1199                          @same:
  1200  7b09 18a58465ac8584a5...	+ADD32 nm_sz,nm_q
  1201                          @dead:
  1202  7b16 18a58065ac8580a5...	+ADD32 nm_sz,nm_p
  1203  7b23 80b2               	bra @l
  1204                          @go:
  1205  7b25 a00400             	ldy #4				; the length
  1206  7b28 b780               	lda [nm_p],y
  1207  7b2a 85a8               	sta nm_bl
  1208  7b2c c8                 	iny
  1209  7b2d c8                 	iny
  1210  7b2e b780               	lda [nm_p],y
  1211  7b30 85aa               	sta nm_bl+2
  1212  7b32 a2a800             	ldx #nm_bl
  1213  7b35 20a678             	jsr nm_bsz
  1214  7b38 a780               	lda [nm_p]			; owner
  1215  7b3a 85b0               	sta nm_own
  1216  7b3c a00200             	ldy #2
  1217  7b3f b780               	lda [nm_p],y
  1218  7b41 85b2               	sta nm_own+2
  1219  7b43 05b0               	ora nm_own
  1220  7b45 f0cf               	beq @dead
  1221  7b47 18                 	clc				; nm_e = from + 8
  1222  7b48 a580               	lda nm_p
  1223  7b4a 690800             	adc #8
  1224  7b4d 85bc               	sta nm_e
  1225  7b4f a582               	lda nm_p+2
  1226  7b51 690000             	adc #0
  1227  7b54 85be               	sta nm_e+2
  1228  7b56 a7b0               	lda [nm_own]
  1229  7b58 c5bc               	cmp nm_e
  1230  7b5a d0ba               	bne @dead
  1231  7b5c b7b0               	lda [nm_own],y
  1232  7b5e c5be               	cmp nm_e+2
  1233  7b60 d0b4               	bne @dead
  1234  7b62 18                 	clc				; the owner points at the new place
  1235  7b63 a584               	lda nm_q
  1236  7b65 690800             	adc #8
  1237  7b68 87b0               	sta [nm_own]
  1238  7b6a a586               	lda nm_q+2
  1239  7b6c 690000             	adc #0
  1240  7b6f 97b0               	sta [nm_own],y
  1241  7b71 a5b4               	lda nm_root
  1242  7b73 05b6               	ora nm_root+2
  1243  7b75 f04c               	beq @mv
  1244  7b77 a7b4               	lda [nm_root]			; root pointer
  1245  7b79 85b8               	sta nm_r
  1246  7b7b b7b4               	lda [nm_root],y
  1247  7b7d 85ba               	sta nm_r+2
  1248  7b7f a5bac5bed004a5b8...	+CMP32 nm_e,nm_r
  1249  7b89 9038               	bcc @mv
  1250  7b8b 18a5bc65a885bca5...	+ADD32 nm_bl,nm_e
  1251  7b98 a5bac5bed004a5b8...	+CMP32 nm_e,nm_r
  1252  7ba2 f002               	beq @rt
  1253  7ba4 b01d               	bcs @mv
  1254                          @rt:
  1255  7ba6 18                 	clc
  1256  7ba7 a5b8               	lda nm_r
  1257  7ba9 6584               	adc nm_q
  1258  7bab 85b8               	sta nm_r
  1259  7bad a5ba               	lda nm_r+2
  1260  7baf 6586               	adc nm_q+2
  1261  7bb1 85ba               	sta nm_r+2
  1262  7bb3 38                 	sec
  1263  7bb4 a5b8               	lda nm_r
  1264  7bb6 e580               	sbc nm_p
  1265  7bb8 87b4               	sta [nm_root]
  1266  7bba a00200             	ldy #2
  1267  7bbd a5ba               	lda nm_r+2
  1268  7bbf e582               	sbc nm_p+2
  1269  7bc1 97b4               	sta [nm_root],y
  1270                          @mv:
  1271  7bc3 a586c582d004a584...	+CMP32 nm_p,nm_q
  1272  7bcd d003               	bne @cp
  1273  7bcf 4c097b             	jmp @same
  1274                          @cp:
  1275  7bd2 a5ae               	lda nm_sz+2			; X = words to move
  1276  7bd4 4a                 	lsr
  1277  7bd5 a5ac               	lda nm_sz
  1278  7bd7 6a                 	ror
  1279  7bd8 aa                 	tax
  1280  7bd9 a00000             	ldy #0
  1281                          @c:
  1282  7bdc b780               	lda [nm_p],y
  1283  7bde 9784               	sta [nm_q],y
  1284  7be0 c8                 	iny
  1285  7be1 c8                 	iny
  1286  7be2 d004               	bne @cn
  1287  7be4 e682               	inc nm_p+2
  1288  7be6 e686               	inc nm_q+2
  1289                          @cn:
  1290  7be8 ca                 	dex
  1291  7be9 d0f1               	bne @c
  1292  7beb 98                 	tya
  1293  7bec 18                 	clc
  1294  7bed 6580               	adc nm_p
  1295  7bef 8580               	sta nm_p
  1296  7bf1 a582               	lda nm_p+2
  1297  7bf3 690000             	adc #0
  1298  7bf6 8582               	sta nm_p+2
  1299  7bf8 98                 	tya
  1300  7bf9 18                 	clc
  1301  7bfa 6584               	adc nm_q
  1302  7bfc 8584               	sta nm_q
  1303  7bfe a586               	lda nm_q+2
  1304  7c00 690000             	adc #0
  1305  7c03 8586               	sta nm_q+2
  1306  7c05 82cffe             	brl @l
  1307                          
  1308                          ; ---------------------------------------------------------------- evaluation helpers
  1309                          
  1310                          evalnum:
  1311  7c08 205038             	jsr eval
  1312  7c0b a08000b738         	+LDD D_VA
  1313  7c10 c90300             	cmp #T_STR
  1314  7c13 f001               	beq @tm
  1315  7c15 60                 	rts
  1316                          @tm:
  1317  7c16 4ce270             	jmp nm_tm
  1318                          
  1319                          evalstr:
  1320  7c19 205038             	jsr eval
  1321  7c1c a08000b738         	+LDD D_VA
  1322  7c21 c90300             	cmp #T_STR
  1323  7c24 d001               	bne @tm
  1324  7c26 60                 	rts
  1325                          @tm:
  1326  7c27 4ce270             	jmp nm_tm
  1327                          
  1328                          ; -> D0:D1
  1329                          evalint:
  1330  7c2a 20087c             	jsr evalnum
  1331  7c2d 18a5386980008520...	+LEAD D_VA,a0
  1332  7c3c 4cf470             	jmp toint
  1333                          
  1334                          ; a 24 bit address -> D1
  1335                          evaladdr:
  1336  7c3f 202a7c             	jsr evalint
  1337  7c42 a506               	lda d1+2
  1338  7c44 c90001             	cmp #$0100
  1339  7c47 800c               	bra nm_chk
  1340                          
  1341                          ; 0-255 -> D1
  1342                          evalbyte:
  1343  7c49 202a7c             	jsr evalint
  1344  7c4c a506               	lda d1+2
  1345  7c4e d00e               	bne nm_fcj
  1346  7c50 a504               	lda d1
  1347  7c52 c90001             	cmp #256
  1348                          nm_chk:					; carry clear and D0 = 0, or Illegal function call
  1349  7c55 b007               	bcs nm_fcj
  1350  7c57 a500               	lda d0
  1351  7c59 0502               	ora d0+2
  1352  7c5b d001               	bne nm_fcj
  1353  7c5d 60                 	rts
  1354                          nm_fcj:
  1355  7c5e 4cdc70             	jmp nm_fc
  1356                          
  1357                          ; a condition -> D0 = 0 if false (Z set if so)
  1358                          evaltruth:
  1359  7c61 20087c             	jsr evalnum
  1360  7c64 a08000b738         	+LDD D_VA
  1361  7c69 c90100             	cmp #T_INT
  1362  7c6c d021               	bne @f
  1363  7c6e a08400b7388500c8...	+LDD32 D_VA+4,d0
  1364  7c7b a08800             	ldy #D_VA+8
  1365  7c7e b738               	lda [a6],y
  1366  7c80 0500               	ora d0
  1367  7c82 8500               	sta d0
  1368  7c84 c8                 	iny
  1369  7c85 c8                 	iny
  1370  7c86 b738               	lda [a6],y
  1371  7c88 0502               	ora d0+2
  1372  7c8a 8502               	sta d0+2
  1373  7c8c 0500               	ora d0
  1374  7c8e 60                 	rts
  1375                          @f:
  1376  7c8f 203070             	jsr nm_vain
  1377  7c92 208470             	jsr nm_class
  1378  7c95 290100             	and #1
  1379  7c98 490100             	eor #1
  1380  7c9b 6402               	stz d0+2
  1381  7c9d 8500               	sta d0
  1382  7c9f 60                 	rts
  1383                          
  1384                          ; ( number ) -> VA
  1385                          pnum:
  1386  7ca0 a92800850020800e   	+EXPECT '('
  1387  7ca8 20087c             	jsr evalnum
  1388  7cab 800b               	bra nm_close
  1389                          
  1390                          ; ( string ) -> VA
  1391                          pstrarg:
  1392  7cad a92800850020800e   	+EXPECT '('
  1393  7cb5 20197c             	jsr evalstr
  1394                          nm_close:
  1395  7cb8 a92900850020800e   	+EXPECT ')'
  1396  7cc0 60                 	rts
  1397                          
  1398                          ; VA = the integer D0:D1
  1399                          setint:
  1400  7cc1 a90100             	lda #T_INT
  1401  7cc4 a080009738         	+STD D_VA
  1402  7cc9 a08400             	ldy #D_VA+4
  1403  7ccc a20000             	ldx #0
  1404  7ccf b500               -	lda d0,x
  1405  7cd1 9738               	sta [a6],y
  1406  7cd3 c8                 	iny
  1407  7cd4 c8                 	iny
  1408  7cd5 e8                 	inx
  1409  7cd6 e8                 	inx
  1410  7cd7 e00800             	cpx #8
  1411  7cda d0f3               	bne -
  1412  7cdc 60                 	rts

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
    16  7cdd 20a07c             	jsr pnum
    17  7ce0 204a7d             	jsr fu_vaflt
    18  7ce3 a08400             	ldy #D_VA+4
    19                          ; the float at D_Y(A6) -> FACC (fu_yarg: -> FARG). changes A, X, Y, t0
    20                          fu_yacc:
    21  7ce6 a20000             	ldx #0
    22                          fu_yfp:
    23  7ce9 a90500             	lda #5
    24  7cec 8540               	sta t0
    25  7cee b738               -	lda [a6],y
    26  7cf0 9fe0fc1b           	sta FPACC,x
    27  7cf4 c8                 	iny
    28  7cf5 c8                 	iny
    29  7cf6 e8                 	inx
    30  7cf7 e8                 	inx
    31  7cf8 c640               	dec t0
    32  7cfa d0f2               	bne -
    33  7cfc 60                 	rts
    34                          fu_yarg:
    35  7cfd a21000             	ldx #FPARG-FPACC
    36  7d00 80e7               	bra fu_yfp
    37                          
    38                          ; FACC -> the float at D_Y(A6). changes A, X, Y
    39                          fu_accy:
    40  7d02 a20000             	ldx #0
    41  7d05 bfe0fc1b           -	lda FPACC,x
    42  7d09 9738               	sta [a6],y
    43  7d0b c8                 	iny
    44  7d0c c8                 	iny
    45  7d0d e8                 	inx
    46  7d0e e8                 	inx
    47  7d0f e00a00             	cpx #10
    48  7d12 d0f1               	bne -
    49  7d14 60                 	rts
    50                          
    51                          ; FP command: write A (8 bits) to the switch at IO+X -> A = FPCOND (16 bits, Z if 0)
    52                          fu_class:
    53  7d15 a92000             	lda #X
    54  7d18 a25300             	ldx #FP_CLASS-IO
    55                          fu_fp:
    56  7d1b e220               	+A8
    57  7d1d 9f00fc1b           	sta IO,x
    58  7d21 c220               	+A16
    59  7d23 afbffc1b           	lda FPCOND
    60  7d27 29ff00             	and #$00ff
    61  7d2a 60                 	rts
    62                          
    63                          fu_positive:
    64  7d2b 20157d             	jsr fu_class
    65  7d2e 290300             	and #3
    66  7d31 d011               	bne fcerr
    67  7d33 60                 	rts
    68                          
    69                          ; A = the byte limit check: D0:D1 must be 0-255 (fu_u8) or 0-65535 (fu_u16)
    70                          fu_u8:
    71  7d34 a504               	lda d1
    72  7d36 c90001             	cmp #256
    73  7d39 b009               	bcs fcerr
    74                          fu_u16:
    75  7d3b a500               	lda d0
    76  7d3d 0502               	ora d0+2
    77  7d3f 0506               	ora d1+2
    78  7d41 d001               	bne fcerr
    79  7d43 60                 	rts
    80                          
    81                          fcerr:
    82  7d44 a906004ccf1a       	+ERROR E_FC
    83                          
    84                          ; VA to a float / an integer (-> D0:D1), in place
    85                          fu_vaflt:
    86  7d4a 18a5386980008520...	+LEAD D_VA,a0
    87  7d59 4c4c71             	jmp toflt
    88                          fu_vaint:
    89  7d5c 18a5386980008520...	+LEAD D_VA,a0
    90  7d6b 4cf470             	jmp toint
    91                          
    92                          ; VA (a string) -> A0 = its text, D0 = its length
    93                          fu_vastr:
    94  7d6e a08400b7388520c8...	+LDD32 D_VA+4,a0
    95  7d7b a08800b7388500c8...	+LDD32 D_VA+8,d0
    96  7d88 60                 	rts
    97                          
    98                          ; Z set if the next character at A5 (after spaces) is A. fu_take also takes it
    99                          fu_isnext:
   100  7d89 48                 	pha
   101  7d8a 206f0e             	jsr peek
   102  7d8d 68                 	pla
   103  7d8e 4500               	eor d0
   104  7d90 29ff00             	and #$00ff
   105  7d93 60                 	rts
   106                          fu_take:
   107  7d94 20897d             	jsr fu_isnext
   108  7d97 d009               	bne +
   109  7d99 e634d002e636       	+INC32 a5
   110  7d9f a90000             	lda #0
   111  7da2 60                 +	rts
   112                          
   113                          ; VA = an integer: fu_setsx: A (signed 16 bits); fu_set32s: D1 (signed 32 bits);
   114                          ; fu_setb: A.b; fu_setw: A.w; fu_setd1: D1 (unsigned); fu_zero: 0
   115                          fu_setsx:
   116  7da3 8504               	sta d1
   117  7da5 0a                 	asl
   118  7da6 a90000             	lda #0
   119  7da9 9001               	bcc +
   120  7dab 3a                 	dec
   121  7dac 8506               +	sta d1+2
   122  7dae 801a               	bra fu_setd0a
   123                          fu_set32s:
   124  7db0 a506               	lda d1+2
   125  7db2 0a                 	asl
   126  7db3 a90000             	lda #0
   127  7db6 9012               	bcc fu_setd0a
   128  7db8 3a                 	dec
   129  7db9 800f               	bra fu_setd0a
   130                          fu_zero:
   131  7dbb a90000             	lda #0
   132  7dbe 8003               	bra fu_setw
   133                          fu_setb:
   134  7dc0 29ff00             	and #$00ff
   135                          fu_setw:
   136  7dc3 8504               	sta d1
   137  7dc5 6406               	stz d1+2
   138                          fu_setd1:
   139  7dc7 a90000             	lda #0
   140                          fu_setd0a:
   141  7dca 8500               	sta d0
   142  7dcc 8502               	sta d0+2
   143  7dce 4cc17c             	jmp setint
   144                          
   145                          fn_sgn:
   146  7dd1 20a07c             	jsr pnum
   147  7dd4 a08000b738         	+LDD D_VA
   148  7dd9 c90100             	cmp #T_INT
   149  7ddc d01a               	bne @f
   150  7dde a08600             	ldy #D_VA+6
   151  7de1 b738               	lda [a6],y			; the top word
   152  7de3 302c               	bmi @neg
   153  7de5 a08400             	ldy #D_VA+4
   154  7de8 1738               	ora [a6],y
   155  7dea a08800             	ldy #D_VA+8
   156  7ded 1738               	ora [a6],y
   157  7def a08a00             	ldy #D_VA+10
   158  7df2 1738               	ora [a6],y
   159  7df4 f0ad               	beq fu_setsx
   160  7df6 800f               	bra @one
   161                          @f:
   162  7df8 a08400             	ldy #D_VA+4
   163  7dfb 20e67c             	jsr fu_yacc
   164  7dfe 20157d             	jsr fu_class
   165  7e01 4a                 	lsr
   166  7e02 b008               	bcs @zero
   167  7e04 4a                 	lsr
   168  7e05 b00a               	bcs @neg
   169                          @one:
   170  7e07 a90100             	lda #1
   171  7e0a 8097               	bra fu_setsx
   172                          @zero:
   173  7e0c a90000             	lda #0
   174  7e0f 8092               	bra fu_setsx
   175                          @neg:
   176  7e11 a9ffff             	lda #$ffff
   177  7e14 808d               	bra fu_setsx
   178                          
   179                          ; INT(number or string): the largest integer not above it. A string that isn't a number is 0
   180                          ; (fn_round: A = the FP_FUNC command instead of D6)
   181                          fn_int:
   182  7e16 a92400             	lda #X+4			; floor
   183                          fn_round:
   184  7e19 48                 	pha
   185  7e1a 200b82             	jsr pnum0
   186  7e1d a08000b738         	+LDD D_VA
   187  7e22 c90300             	cmp #T_STR
   188  7e25 d00f               	bne @n
   189  7e27 206e7d             	jsr fu_vastr
   190  7e2a 20b476             	jsr strnum
   191  7e2d a5000502           	+TST32 d0
   192  7e31 f003               	beq @n
   193  7e33 68                 	pla
   194  7e34 8085               	bra fu_zero
   195                          @n:
   196  7e36 a08000b738         	+LDD D_VA
   197  7e3b c90100             	cmp #T_INT
   198  7e3e f021               	beq @r
   199  7e40 a08400             	ldy #D_VA+4
   200  7e43 20e67c             	jsr fu_yacc
   201  7e46 68                 	pla
   202  7e47 a25200             	ldx #FP_FUNC-IO
   203  7e4a 201b7d             	jsr fu_fp
   204  7e4d a92000             	lda #X
   205  7e50 a25400             	ldx #FP_ISAVEC-IO
   206  7e53 201b7d             	jsr fu_fp
   207  7e56 292000             	and #$20
   208  7e59 d008               	bne @ov
   209  7e5b 20bd70             	jsr rdfpint
   210  7e5e 4cc17c             	jmp setint
   211                          @r:
   212  7e61 68                 	pla
   213  7e62 60                 	rts
   214                          @ov:
   215  7e63 a904004ccf1a       	+ERROR E_OV
   216                          
   217                          fn_fix:
   218  7e69 a92600             	lda #X+6			; toward zero
   219  7e6c 80ab               	bra fn_round
   220                          fn_cint:
   221  7e6e a92700             	lda #X+7			; nearest
   222  7e71 80a6               	bra fn_round
   223                          
   224                          fn_abs:
   225  7e73 20a07c             	jsr pnum
   226  7e76 a08000b738         	+LDD D_VA
   227  7e7b c90100             	cmp #T_INT
   228  7e7e d00a               	bne @f
   229  7e80 a08600             	ldy #D_VA+6
   230  7e83 b738               	lda [a6],y
   231  7e85 100d               	bpl @r
   232  7e87 4c123a             	jmp negva
   233                          @f:
   234  7e8a a08c00             	ldy #D_VA+12			; the sign and exponent word
   235  7e8d b738               	lda [a6],y
   236  7e8f 29ff7f             	and #$7fff
   237  7e92 9738               	sta [a6],y
   238                          @r:
   239  7e94 60                 	rts
   240                          
   241                          fn_sqr:
   242  7e95 20dd7c             	jsr pflt
   243  7e98 20157d             	jsr fu_class
   244  7e9b 290200             	and #2
   245  7e9e f003               	beq +
   246  7ea0 4c447d             	jmp fcerr
   247  7ea3 a92100             +	lda #X+1
   248  7ea6 805f               	bra fu_fpfunc
   249                          
   250                          fn_log:
   251  7ea8 20dd7c             	jsr pflt
   252  7eab 202b7d             	+POSITIVE
   253  7eae a92000             	lda #X
   254  7eb1 a24600             	ldx #FP_LN-IO
   255  7eb4 8054               	bra fu_fpres
   256                          
   257                          fn_log10:
   258  7eb6 20dd7c             	jsr pflt
   259  7eb9 202b7d             	+POSITIVE
   260  7ebc a92000             	lda #X+0
   261  7ebf 8046               	bra fu_fpfunc
   262                          
   263                          fn_exp:
   264  7ec1 a92000             	lda #X
   265  7ec4 a24900             	ldx #FP_EXP-IO
   266  7ec7 8035               	bra fu_pfx
   267                          fn_sin:
   268  7ec9 a92000             	lda #X
   269  7ecc a24a00             	ldx #FP_SIN-IO
   270  7ecf 802d               	bra fu_pfx
   271                          fn_cos:
   272  7ed1 a92000             	lda #X
   273  7ed4 a24b00             	ldx #FP_COS-IO
   274  7ed7 8025               	bra fu_pfx
   275                          fn_tan:
   276  7ed9 a92000             	lda #X
   277  7edc a24c00             	ldx #FP_TAN-IO
   278  7edf 801d               	bra fu_pfx
   279                          fn_atn:
   280  7ee1 a92000             	lda #X
   281  7ee4 a24d00             	ldx #FP_ATN-IO
   282  7ee7 8015               	bra fu_pfx
   283                          fn_asn:
   284  7ee9 a92800             	lda #X+8
   285  7eec 800d               	bra fu_pffunc
   286                          fn_acs:
   287  7eee a92900             	lda #X+9
   288  7ef1 8008               	bra fu_pffunc
   289                          
   290                          fn_pi:
   291  7ef3 a93000             	lda #X+16
   292  7ef6 a24000             	ldx #FP_INIT-IO
   293  7ef9 800f               	bra fu_fpres
   294                          
   295                          ; ( number ) to FACC, then the FP command A at IO+X, then fresult (fu_pffunc: an FP_FUNC)
   296                          fu_pffunc:
   297  7efb a25200             	ldx #FP_FUNC-IO
   298                          fu_pfx:
   299  7efe 48                 	pha
   300  7eff da                 	phx
   301  7f00 20dd7c             	jsr pflt
   302  7f03 fa                 	plx
   303  7f04 68                 	pla
   304  7f05 8003               	bra fu_fpres
   305                          fu_fpfunc:
   306  7f07 a25200             	ldx #FP_FUNC-IO
   307                          fu_fpres:
   308  7f0a 201b7d             	jsr fu_fp
   309                          ; FACC -> VA, after checking it
   310                          fresult:
   311  7f0d 209670             	jsr fcheck
   312  7f10 a08400             	ldy #D_VA+4
   313  7f13 20027d             	jsr fu_accy
   314  7f16 a90200             	lda #T_FLT
   315  7f19 a080009738         	+STD D_VA
   316  7f1e 60                 	rts
   317                          
   318                          ; D0:D1 = 8 random bytes
   319                          fu_rnd8:
   320  7f1f a20700             	ldx #7
   321  7f22 e220               	+A8
   322  7f24 8f21fc1b           -	sta IO_RANDBYTE			; makes a new random byte
   323  7f28 af21fc1b           	lda IO_RANDBYTE
   324  7f2c 9500               	sta d0,x
   325  7f2e ca                 	dex
   326  7f2f 10f3               	bpl -
   327  7f31 c220               	+A16
   328  7f33 60                 	rts
   329                          
   330                          ; RND or RND(x): a random number from 0 up to (not including) 1
   331                          fn_rnd:
   332  7f34 a92800             	lda #'('
   333  7f37 20897d             	jsr fu_isnext
   334  7f3a d003               	bne @g
   335  7f3c 20a07c             	jsr pnum
   336                          @g:
   337  7f3f 201f7f             	jsr fu_rnd8
   338  7f42 a502               	lda d0+2
   339  7f44 29ff3f             	and #$3fff			; 62 bits
   340  7f47 8502               	sta d0+2
   341  7f49 20a470             	jsr wrfpint
   342  7f4c a92000             	lda #X
   343  7f4f a24700             	ldx #FP_ILOAD-IO
   344  7f52 201b7d             	jsr fu_fp
   345  7f55 a900008500a90040...	+LDI32 $40000000,d0		; 2^62
   346  7f5f 64046406           	+CLR32 d1
   347  7f63 20a470             	jsr wrfpint
   348  7f66 a96000             	lda #XA
   349  7f69 a24700             	ldx #FP_ILOAD-IO
   350  7f6c 201b7d             	jsr fu_fp
   351  7f6f a92000             	lda #X
   352  7f72 a24300             	ldx #FP_DIV-IO
   353  7f75 8093               	bra fu_fpres
   354                          
   355                          ; ---------------------------------------------------------------- time
   356                          
   357                          ; TIMEGET: read the clock. TIME$ and the TIME... variables all describe that moment
   358                          st_timeget:
   359  7f77 e220               	+A8
   360  7f79 8fb2fc1b           	sta IO_CLOCK_UPDATE
   361  7f7d c220               	+A16
   362  7f7f 60                 	rts
   363                          
   364                          ; a clock byte at A0 -> VA
   365                          tbyte:
   366  7f80 a720               	lda [a0]
   367  7f82 4cc07d             	jmp fu_setb
   368                          ; a 16 bit little endian clock value at A0 -> D1
   369                          tword:
   370  7f85 a720               	lda [a0]
   371  7f87 8504               	sta d1
   372  7f89 6406               	stz d1+2
   373  7f8b 60                 	rts
   374                          
   375                          fn_tyear:
   376  7f8c afaffc1b           	lda IO_CLOCK_YEAR
   377  7f90 4cc37d             	jmp fu_setw
   378                          fn_tms:
   379  7f93 afa8fc1b           	lda IO_CLOCK_MS
   380  7f97 4cc37d             	jmp fu_setw
   381                          fn_tmonth:
   382  7f9a afadfc1b           	lda IO_CLOCK_MONTH
   383  7f9e 4cc07d             	jmp fu_setb
   384                          fn_tdom:
   385  7fa1 afaefc1b           	lda IO_CLOCK_DOM
   386  7fa5 4cc07d             	jmp fu_setb
   387                          fn_tdow:
   388  7fa8 afb1fc1b           	lda IO_CLOCK_DOW
   389  7fac 4cc07d             	jmp fu_setb
   390                          fn_thour:
   391  7faf afaafc1b           	lda IO_CLOCK_HOUR
   392  7fb3 4cc07d             	jmp fu_setb
   393                          fn_tminute:
   394  7fb6 afabfc1b           	lda IO_CLOCK_MINUTE
   395  7fba 4cc07d             	jmp fu_setb
   396                          fn_tsecond:
   397  7fbd afacfc1b           	lda IO_CLOCK_SECOND
   398  7fc1 4cc07d             	jmp fu_setb
   399                          fn_tepoch:
   400  7fc4 a20200             	ldx #2				; 8 bytes, little endian: low long -> D1, high -> D0
   401  7fc7 bfa0fc1b           -	lda IO_CLOCK_EPOCH,x
   402  7fcb 9504               	sta d1,x
   403  7fcd bfa4fc1b           	lda IO_CLOCK_EPOCH+4,x
   404  7fd1 9500               	sta d0,x
   405  7fd3 ca                 	dex
   406  7fd4 ca                 	dex
   407  7fd5 10f0               	bpl -
   408  7fd7 4cc17c             	jmp setint
   409                          
   410                          ; D1.W as D2.W decimal digits (with leading zeros, more digits if it needs them) at A1
   411                          ; (A1 advances). keeps D0-D3/A0
   412                          tdec:
   413  7fda a504               	lda d1
   414  7fdc 8560               	sta rt_x
   415  7fde a20000             	ldx #0				; digits (pushed on the stack, last first)
   416                          @l:
   417  7fe1 6462               	stz rt_x+2
   418  7fe3 a90a00             	lda #10
   419  7fe6 8564               	sta rt_y
   420  7fe8 da                 	phx
   421  7fe9 206300             	jsr rt_divu16
   422  7fec fa                 	plx
   423  7fed a56a               	lda rt_r+2
   424  7fef 093000             	ora #'0'
   425  7ff2 48                 	pha
   426  7ff3 e8                 	inx
   427  7ff4 a568               	lda rt_r
   428  7ff6 8560               	sta rt_x
   429  7ff8 d0e7               	bne @l
   430                          @z:
   431  7ffa e408               	cpx d2
   432  7ffc b007               	bcs @c
   433  7ffe a93000             	lda #'0'
   434  8001 48                 	pha
   435  8002 e8                 	inx
   436  8003 80f5               	bra @z
   437                          @c:
   438  8005 68                 	pla
   439  8006 200d80             	jsr fu_put1
   440  8009 ca                 	dex
   441  800a d0f9               	bne @c
   442  800c 60                 	rts
   443                          
   444                          ; the byte A at A1, A1 + 1
   445                          fu_put1:
   446  800d e220               	+A8
   447  800f 8724               	sta [a1]
   448  8011 c220               	+A16
   449  8013 e624d002e626       	+INC32 a1
   450  8019 60                 	rts
   451                          
   452                          ; TIME$: the time in ISO 8601 form, YYYY-MM-DDTHH:MM:SS.mmm (local time)
   453                          fn_time:
   454  801a 18a5386900018524...	+LEAD D_NUMBUF,a1
   455  8029 a20000             	ldx #0
   456                          @l:
   457  802c da                 	phx
   458  802d bd8a80             	lda fu_ttab+3,x			; added to it
   459  8030 29ff00             	and #$00ff
   460  8033 8504               	sta d1
   461  8035 bd8880             	lda fu_ttab+1,x			; digits
   462  8038 29ff00             	and #$00ff
   463  803b 8508               	sta d2
   464  803d bd8780             	lda fu_ttab,x			; the clock field
   465  8040 29ff00             	and #$00ff
   466  8043 aa                 	tax
   467  8044 bf00fc1b           	lda IO,x
   468  8048 a408               	ldy d2
   469  804a c00200             	cpy #2
   470  804d d003               	bne @w
   471  804f 29ff00             	and #$00ff			; 2 digits: a byte
   472                          @w:
   473  8052 18                 	clc
   474  8053 6504               	adc d1
   475  8055 8504               	sta d1
   476  8057 20da7f             	jsr tdec
   477  805a fa                 	plx
   478  805b bd8980             	lda fu_ttab+2,x			; what follows it
   479  805e 29ff00             	and #$00ff
   480  8061 f009               	beq @e
   481  8063 200d80             	jsr fu_put1
   482  8066 e8                 	inx
   483  8067 e8                 	inx
   484  8068 e8                 	inx
   485  8069 e8                 	inx
   486  806a 80c0               	bra @l
   487                          @e:
   488  806c 18a5386900018520...	+LEAD D_NUMBUF,a0
   489  807b 38                 	sec
   490  807c a524               	lda a1
   491  807e e520               	sbc a0
   492  8080 8500               	sta d0
   493  8082 6402               	stz d0+2
   494  8084 4cf184             	jmp copystr
   495                          
   496                          fu_ttab:				; clock field, digits, what follows, added to it
   497  8087 af042d00           	!byte IO_CLOCK_YEAR-IO, 4, '-', 0
   498  808b ad022d01           	!byte IO_CLOCK_MONTH-IO, 2, '-', 1
   499  808f ae025400           	!byte IO_CLOCK_DOM-IO, 2, 'T', 0
   500  8093 aa023a00           	!byte IO_CLOCK_HOUR-IO, 2, ':', 0
   501  8097 ab023a00           	!byte IO_CLOCK_MINUTE-IO, 2, ':', 0
   502  809b ac022e00           	!byte IO_CLOCK_SECOND-IO, 2, '.', 0
   503  809f a8030000           	!byte IO_CLOCK_MS-IO, 3, 0, 0
   504                          
   505                          ; RNDBYTE or RNDBYTE(): a random byte, 0-255
   506                          fn_rndbyte:
   507  80a3 a92800             	lda #'('
   508  80a6 20947d             	jsr fu_take
   509  80a9 d008               	bne @g
   510  80ab a92900850020800e   	+EXPECT ')'
   511                          @g:
   512  80b3 e220               	+A8
   513  80b5 8f21fc1b           	sta IO_RANDBYTE
   514  80b9 af21fc1b           	lda IO_RANDBYTE
   515  80bd c220               	+A16
   516  80bf 4cc07d             	jmp fu_setb
   517                          
   518                          ; IRND(limit): a random integer from 0 to limit-1 (limit 1 or more, up to 64 bits)
   519                          fn_irnd:
   520  80c2 20a07c             	jsr pnum
   521  80c5 205c7d             	jsr fu_vaint
   522  80c8 a502               	lda d0+2
   523  80ca 3038               	bmi @fc
   524  80cc 0500               	ora d0
   525  80ce 0504               	ora d1
   526  80d0 0506               	ora d1+2
   527  80d2 f030               	beq @fc
   528  80d4 a5008508a502850a   	+MOV32 d0,d2			; the limit
   529  80dc a504850ca506850e   	+MOV32 d1,d3
   530  80e4 201f7f             	jsr fu_rnd8			; 64 random bits, top bit cleared (so it's positive)
   531  80e7 a502               	lda d0+2
   532  80e9 29ff7f             	and #$7fff
   533  80ec 8502               	sta d0+2
   534  80ee 20e872             	jsr divs64			; the remainder
   535  80f1 a5088500a50a8502   	+MOV32 d2,d0
   536  80f9 a50c8504a50e8506   	+MOV32 d3,d1
   537  8101 4cc17c             	jmp setint
   538                          @fc:
   539  8104 4c447d             	jmp fcerr
   540                          
   541                          ; ROOT(x, n): the nth root of x (an odd root of a negative number is negative)
   542                          fn_root:
   543  8107 a92800850020800e   	+EXPECT '('
   544  810f 20087c             	jsr evalnum
   545  8112 204a7d             	jsr fu_vaflt
   546  8115 a08e00b738488888...	+PUSHVA
   547  8122 a92c00850020800e   	+EXPECT ','
   548  812a 20087c             	jsr evalnum
   549  812d a92900850020800e   	+EXPECT ')'
   550  8135 a09000689738c8c8...	+POPVB				; VB = x, VA = n
   551  8142 204a7d             	jsr fu_vaflt
   552                          	; VC = 1/n
   553  8145 a08400             	ldy #D_VA+4
   554  8148 20fd7c             	jsr fu_yarg
   555  814b a96000             	lda #XA
   556  814e a25300             	ldx #FP_CLASS-IO
   557  8151 201b7d             	jsr fu_fp
   558  8154 4a                 	lsr
   559  8155 9003               	bcc +
   560  8157 4c447d             	jmp fcerr
   561                          +
   562  815a a92100             	lda #X+1
   563  815d a24000             	ldx #FP_INIT-IO
   564  8160 201b7d             	jsr fu_fp
   565  8163 a92000             	lda #X
   566  8166 a24300             	ldx #FP_DIV-IO
   567  8169 201b7d             	jsr fu_fp
   568  816c a0a400             	ldy #D_VC+4
   569  816f 20027d             	jsr fu_accy
   570  8172 641c               	stz d7				; negate the result?
   571  8174 a09400             	ldy #D_VB+4
   572  8177 20e67c             	jsr fu_yacc
   573  817a 20157d             	jsr fu_class
   574  817d 290200             	and #2
   575  8180 f049               	beq @pos
   576                          	; x < 0: n has to be an odd integer. FACC = n, FARG = n rounded
   577  8182 a08400             	ldy #D_VA+4
   578  8185 20e67c             	jsr fu_yacc
   579  8188 a92700             	lda #X+7
   580  818b a25200             	ldx #FP_FUNC-IO
   581  818e 201b7d             	jsr fu_fp
   582  8191 a20800             	ldx #8
   583  8194 bfe0fc1b           -	lda FPACC,x
   584  8198 9ff0fc1b           	sta FPARG,x
   585  819c ca                 	dex
   586  819d ca                 	dex
   587  819e 10f4               	bpl -
   588  81a0 a08400             	ldy #D_VA+4
   589  81a3 20e67c             	jsr fu_yacc
   590  81a6 a92000             	lda #X
   591  81a9 a24f00             	ldx #FP_CMP-IO
   592  81ac 201b7d             	jsr fu_fp
   593  81af 4a                 	lsr
   594  81b0 9035               	bcc @fc				; not an integer
   595  81b2 205c7d             	jsr fu_vaint
   596  81b5 a504               	lda d1
   597  81b7 4a                 	lsr
   598  81b8 902d               	bcc @fc				; even
   599  81ba a09400             	ldy #D_VB+4
   600  81bd 20e67c             	jsr fu_yacc
   601  81c0 a92200             	lda #X+2			; |x|
   602  81c3 a25200             	ldx #FP_FUNC-IO
   603  81c6 201b7d             	jsr fu_fp
   604  81c9 e61c               	inc d7
   605                          @pos:
   606  81cb a0a400             	ldy #D_VC+4
   607  81ce 20fd7c             	jsr fu_yarg
   608  81d1 a92000             	lda #X
   609  81d4 a24e00             	ldx #FP_POW-IO
   610  81d7 201b7d             	jsr fu_fp
   611  81da a51c               	lda d7
   612  81dc d003               	bne +
   613  81de 4c0d7f             	jmp fresult
   614  81e1 a92300             +	lda #X+3			; negate
   615  81e4 4c077f             	jmp fu_fpfunc
   616                          @fc:
   617  81e7 4c447d             	jmp fcerr
   618                          
   619                          fn_peek:
   620  81ea a92800850020800e   	+EXPECT '('
   621  81f2 203f7c             	jsr evaladdr
   622  81f5 a92900850020800e   	+EXPECT ')'
   623  81fd a704               	lda [d1]
   624  81ff 4cc07d             	jmp fu_setb
   625                          
   626                          fn_fre:
   627  8202 200b82             	jsr pnum0
   628  8205 20d603             	jsr fre
   629  8208 4cc17c             	jmp setint
   630                          
   631                          ; ( anything ), ignored
   632                          pnum0:
   633  820b a92800850020800e   	+EXPECT '('
   634  8213 205038             	jsr eval
   635  8216 a92900850020800e   	+EXPECT ')'
   636  821e 60                 	rts
   637                          
   638                          fn_pos:
   639  821f 200b82             	jsr pnum0
   640  8222 af14fc1b           	lda IO_CON_CURSORH		; 0 = the first column, like LOCATE
   641  8226 4cc07d             	jmp fu_setb
   642                          
   643                          fn_lomem:
   644  8229 a5388504a53a8506   	+MOV32 a6,d1
   645  8231 4cc77d             	jmp fu_setd1
   646                          fn_himem:
   647  8234 a00800b7388504c8...	+LDD32 D_HIMEM,d1
   648  8241 4cc77d             	jmp fu_setd1
   649                          
   650                          ; ---------------------------------------------------------------- CALL
   651                          
   652                          ; CALL address [, A [, X [, Y]]]    (a statement)
   653                          ; CALL(address [, A ...])           (a function: X:A when it returns, X the high word)
   654                          ; JSL to the address in native mode, A/X/Y 16 bits, D = 0, DB = its bank. It returns with RTL
   655                          docall:
   656  8244 a90000             	lda #0
   657  8247 800b               	bra callcore
   658                          fn_call:
   659  8249 a92800850020800e   	+EXPECT '('
   660  8251 a90100             	lda #1
   661                          callcore:
   662  8254 48                 	pha				; the form
   663  8255 203f7c             	jsr evaladdr
   664  8258 d406d404           	+PUSH32 d1			; the address
   665  825c f40000             	pea 0				; the count (in bytes)
   666  825f f40000             	pea 0				; Y
   667  8262 f40000             	pea 0				; X
   668  8265 f40000             	pea 0				; A: the frame is S+1: A, X, Y, count, address, form
   669                          @l:
   670  8268 a92c00             	lda #','
   671  826b 20947d             	jsr fu_take
   672  826e d020               	bne @e
   673  8270 202a7c             	jsr evalint
   674  8273 a307               	lda 7,s
   675  8275 c90600             	cmp #6
   676  8278 9003               	bcc +
   677  827a 4c447d             	jmp fcerr			; more than three
   678  827d 3b                 +	tsc
   679  827e 18                 	clc
   680  827f 6307               	adc 7,s
   681  8281 aa                 	tax
   682  8282 a504               	lda d1
   683  8284 9f010000           	sta+3 1,x			; bank 0: the frame
   684  8288 a307               	lda 7,s
   685  828a 1a                 	inc
   686  828b 1a                 	inc
   687  828c 8307               	sta 7,s
   688  828e 80d8               	bra @l
   689                          @e:
   690  8290 a30d               	lda 13,s
   691  8292 f008               	beq @go
   692  8294 a92900850020800e   	+EXPECT ')'
   693                          @go:
   694  829c d436d434           	+PUSH32 a5			; (the frame is now at S+9)
   695  82a0 d43ad438           	+PUSH32 a6
   696  82a4 4b                 	phk				; the return address (S+12)
   697  82a5 f4c782             	pea @ret-1
   698  82a8 e220               	+A8
   699  82aa a316               	lda 22,s			; the bank of the routine, for the RTL (S+13)
   700  82ac 48                 	pha
   701  82ad c220               	+A16
   702  82af a315               	lda 21,s			; the address - 1 (S+15)
   703  82b1 3a                 	dec
   704  82b2 48                 	pha
   705  82b3 e220               	+A8
   706  82b5 a319               	lda 25,s			; DB = the routine's bank
   707  82b7 48                 	pha
   708  82b8 ab                 	plb
   709  82b9 c220               	+A16
   710  82bb a90000             	lda #0
   711  82be 5b                 	tcd
   712  82bf a313               	lda 19,s			; Y
   713  82c1 a8                 	tay
   714  82c2 a311               	lda 17,s			; X
   715  82c4 aa                 	tax
   716  82c5 a30f               	lda 15,s			; A
   717  82c7 6b                 	rtl				; "JSL" to the routine
   718                          @ret:
   719  82c8 c238               	rep #$38			; back: 16 bits, binary
   720  82ca 4b                 	phk
   721  82cb ab                 	plb
   722  82cc 48                 	pha
   723  82cd a90002             	lda #BDP
   724  82d0 5b                 	tcd
   725  82d1 68                 	pla
   726  82d2 8504               	sta d1
   727  82d4 8606               	stx d1+2
   728  82d6 68853868853a       	+POP32 a6
   729  82dc 688534688536       	+POP32 a5
   730  82e2 3b                 	tsc
   731  82e3 18                 	clc
   732  82e4 690e00             	adc #14
   733  82e7 1b                 	tcs
   734  82e8 4cb07d             	jmp fu_set32s
   735                          
   736                          ; ---------------------------------------------------------------- string functions
   737                          
   738                          fn_len:
   739  82eb 20ad7c             	jsr pstrarg
   740  82ee a08800b7388504c8...	+LDD32 D_VA+8,d1
   741  82fb 4cc77d             	jmp fu_setd1
   742                          
   743                          fn_asc:
   744  82fe 20ad7c             	jsr pstrarg
   745  8301 a08800b738c8c817...	+TSTD32 D_VA+8
   746  830a d003               	bne +
   747  830c 4c447d             	jmp fcerr
   748  830f 206e7d             +	jsr fu_vastr
   749  8312 a720               	lda [a0]
   750  8314 4cc07d             	jmp fu_setb
   751                          
   752                          ; VAL(string): the number at the start of it (0 if none)
   753                          fn_val:
   754  8317 20ad7c             	jsr pstrarg
   755  831a 206e7d             	jsr fu_vastr
   756  831d 4cb476             	jmp strnum
   757                          
   758                          fn_chr:
   759  8320 20a07c             	jsr pnum
   760  8323 205c7d             	jsr fu_vaint
   761  8326 20347d             	jsr fu_u8
   762  8329 a504               	lda d1
   763  832b 8508               	sta d2
   764  832d a90100             	lda #1
   765  8330 4c4b87             	jmp fu_fill
   766                          
   767                          fn_str:
   768  8333 20a07c             	jsr pnum
   769  8336 200c74             	jsr numtext
   770  8339 6408               	stz d2				; add a space?
   771  833b a720               	lda [a0]
   772  833d 29ff00             	and #$00ff
   773  8340 c92d00             	cmp #'-'
   774  8343 f002               	beq +
   775  8345 e608               	inc d2
   776  8347 a00000             +	ldy #0
   777  834a b720               -	lda [a0],y
   778  834c 29ff00             	and #$00ff
   779  834f f003               	beq +
   780  8351 c8                 	iny
   781  8352 80f6               	bra -
   782  8354 98                 +	tya				; (the digits are copied without the 68000's extra zero)
   783  8355 18                 	clc
   784  8356 6508               	adc d2
   785  8358 8500               	sta d0
   786  835a 6402               	stz d0+2
   787  835c a5208528a522852a   	+MOV32 a0,a2
   788  8364 20fc77             	jsr mkstr
   789  8367 a5208524a5228526   	+MOV32 a0,a1
   790  836f a508               	lda d2
   791  8371 f00e               	beq +
   792  8373 a92000             	lda #' '
   793  8376 200d80             	jsr fu_put1
   794  8379 a500d002c602c600   	+DEC32 d0
   795  8381 a5288520a52a8522   +	+MOV32 a2,a0
   796  8389 4cb677             	jmp copyb
   797                          
   798                          ; ( string , n ) -> VA = the string, D1 = n (0-65535)
   799                          strn:
   800  838c a92800850020800e   	+EXPECT '('
   801  8394 20197c             	jsr evalstr
   802  8397 a08e00b738488888...	+PUSHVA
   803  83a4 a92c00850020800e   	+EXPECT ','
   804  83ac 202a7c             	jsr evalint
   805  83af 203b7d             	jsr fu_u16
   806  83b2 d404               	pei (d1)
   807  83b4 a92900850020800e   	+EXPECT ')'
   808  83bc fa                 	plx
   809  83bd a08000             	ldy #D_VA			; the string back into VA (the 68000 also leaves it in VB)
   810  83c0 68                 -	pla
   811  83c1 9738               	sta [a6],y
   812  83c3 c8                 	iny
   813  83c4 c8                 	iny
   814  83c5 c09000             	cpy #D_VA+16
   815  83c8 d0f6               	bne -
   816  83ca 8604               	stx d1
   817  83cc 6406               	stz d1+2
   818  83ce 60                 	rts
   819                          
   820                          fn_left:
   821  83cf 208c83             	jsr strn
   822  83d2 a08800             	ldy #D_VA+8
   823  83d5 a504               	lda d1
   824  83d7 d738               	cmp [a6],y
   825  83d9 b002               	bcs +
   826  83db 9738               	sta [a6],y
   827  83dd 60                 +	rts
   828                          
   829                          fn_right:
   830  83de 208c83             	jsr strn
   831  83e1 a08800             	ldy #D_VA+8
   832  83e4 a504               	lda d1
   833  83e6 d738               	cmp [a6],y
   834  83e8 b00d               	bcs +
   835  83ea b738               	lda [a6],y
   836  83ec 38                 	sec
   837  83ed e504               	sbc d1
   838  83ef 48                 	pha
   839  83f0 a504               	lda d1
   840  83f2 9738               	sta [a6],y
   841  83f4 68                 	pla
   842  83f5 8001               	bra fu_vaadd
   843  83f7 60                 +	rts
   844                          
   845                          ; D_VA+4 (the string pointer) + A
   846                          fu_vaadd:
   847  83f8 18                 	clc
   848  83f9 a08400             	ldy #D_VA+4
   849  83fc 7738               	adc [a6],y
   850  83fe 9738               	sta [a6],y
   851  8400 c8                 	iny
   852  8401 c8                 	iny
   853  8402 b738               	lda [a6],y
   854  8404 690000             	adc #0
   855  8407 9738               	sta [a6],y
   856  8409 60                 	rts
   857                          
   858                          ; MID$(string, start [, length])
   859                          fn_mid:
   860  840a a92800850020800e   	+EXPECT '('
   861  8412 20197c             	jsr evalstr
   862  8415 a08e00b738488888...	+PUSHVA
   863  8422 a92c00850020800e   	+EXPECT ','
   864  842a 202a7c             	jsr evalint
   865  842d 203b7d             	jsr fu_u16
   866  8430 a504               	lda d1
   867  8432 d003               	bne +
   868  8434 4c447d             	jmp fcerr
   869  8437 d404               +	pei (d1)			; start
   870  8439 a9ffff             	lda #65535			; the length if none is given
   871  843c 8504               	sta d1
   872  843e a92c00             	lda #','
   873  8441 20947d             	jsr fu_take
   874  8444 d006               	bne @nl
   875  8446 202a7c             	jsr evalint
   876  8449 203b7d             	jsr fu_u16
   877                          @nl:
   878  844c d404               	pei (d1)
   879  844e a92900850020800e   	+EXPECT ')'
   880  8456 68                 	pla
   881  8457 8514               	sta d5				; length
   882  8459 68                 	pla
   883  845a 8518               	sta d6				; start
   884  845c a08000             	ldy #D_VA
   885  845f 68                 -	pla
   886  8460 9738               	sta [a6],y
   887  8462 c8                 	iny
   888  8463 c8                 	iny
   889  8464 c09000             	cpy #D_VA+16
   890  8467 d0f6               	bne -
   891  8469 a08800             	ldy #D_VA+8
   892  846c a518               	lda d6
   893  846e 3a                 	dec
   894  846f d738               	cmp [a6],y
   895  8471 9006               	bcc @in
   896  8473 a90000             	lda #0				; past the end
   897  8476 9738               	sta [a6],y
   898  8478 60                 	rts
   899                          @in:
   900  8479 8504               	sta d1
   901  847b 20f883             	jsr fu_vaadd
   902  847e a08800             	ldy #D_VA+8
   903  8481 b738               	lda [a6],y
   904  8483 38                 	sec
   905  8484 e504               	sbc d1				; what's left
   906  8486 c514               	cmp d5
   907  8488 9002               	bcc +
   908  848a a514               	lda d5
   909  848c 9738               +	sta [a6],y
   910  848e 60                 	rts
   911                          
   912                          ; D0:D1 as hex digits (at least D2.W of them) -> A0 text, D0 length
   913                          hextext:
   914  848f a02801             	ldy #D_NUMBUF+40
   915  8492 a90000             	lda #0
   916  8495 e220               	+A8
   917  8497 9738               	sta [a6],y
   918  8499 c220               	+A16
   919  849b 640c               	stz d3				; digits
   920                          @l:
   921  849d 88                 	dey
   922  849e a504               	lda d1
   923  84a0 290f00             	and #15
   924  84a3 aa                 	tax
   925  84a4 bde184             	lda fu_hexdig,x
   926  84a7 e220               	+A8
   927  84a9 9738               	sta [a6],y
   928  84ab c220               	+A16
   929  84ad e60c               	inc d3
   930  84af a20400             	ldx #4
   931  84b2 4602               -	lsr d0+2
   932  84b4 6600               	ror d0
   933  84b6 6606               	ror d1+2
   934  84b8 6604               	ror d1
   935  84ba ca                 	dex
   936  84bb d0f5               	bne -
   937  84bd a50c               	lda d3
   938  84bf c508               	cmp d2
   939  84c1 90da               	bcc @l
   940  84c3 a500               	lda d0
   941  84c5 0502               	ora d0+2
   942  84c7 0504               	ora d1
   943  84c9 0506               	ora d1+2
   944  84cb d0d0               	bne @l
   945  84cd 98                 	tya
   946  84ce 18                 	clc
   947  84cf 6538               	adc a6
   948  84d1 8520               	sta a0
   949  84d3 a53a               	lda a6+2
   950  84d5 690000             	adc #0
   951  84d8 8522               	sta a0+2
   952  84da a50c               	lda d3
   953  84dc 8500               	sta d0
   954  84de 6402               	stz d0+2
   955  84e0 60                 	rts
   956                          fu_hexdig:
   957  84e1 3031323334353637...	!tx "0123456789ABCDEF"
   958                          
   959                          ; VA = a temporary copy of D0 bytes at A0
   960                          copystr:
   961  84f1 a5208528a522852a   	+MOV32 a0,a2
   962  84f9 20fc77             	jsr mkstr
   963  84fc a5208524a5228526   	+MOV32 a0,a1
   964  8504 a5288520a52a8522   	+MOV32 a2,a0
   965  850c 4cb677             	jmp copyb
   966                          
   967                          ; HEX$(n): hex digits without leading zeros. A negative number is shown as its 64 bit
   968                          ; two's complement (HEX$(-1) = "FFFFFFFFFFFFFFFF")
   969                          fn_hex:
   970  850f 20a07c             	jsr pnum
   971  8512 205c7d             	jsr fu_vaint
   972  8515 a90100             	lda #1
   973  8518 8508               	sta d2
   974  851a 208f84             	jsr hextext
   975  851d 80d2               	bra copystr
   976                          
   977                          ; DEC(hex string): its value. A $, 0x or &H in front or an h after are allowed. Anything
   978                          ; else that isn't hex gives 0
   979                          fn_dec:
   980  851f 20ad7c             	jsr pstrarg
   981  8522 206e7d             	jsr fu_vastr
   982  8525 a500               	lda d0				; (a string is 65535 bytes at most)
   983  8527 c93f00             	cmp #63
   984  852a 9003               	bcc +
   985  852c a93f00             	lda #63
   986  852f 8540               +	sta t0
   987  8531 18a5386940018524...	+LEAD D_SCRATCH,a1
   988  8540 a00000             	ldy #0
   989  8543 e220               	+A8
   990  8545 c440               -	cpy t0
   991  8547 f007               	beq +
   992  8549 b720               	lda [a0],y
   993  854b 9724               	sta [a1],y
   994  854d c8                 	iny
   995  854e 80f5               	bra -
   996  8550 a900               +	lda #0
   997  8552 9724               	sta [a1],y
   998  8554 c220               	+A16
   999  8556 a5248520a5268522   	+MOV32 a1,a0
  1000  855e 206f0f             	jsr peeka0
  1001  8561 a500               	lda d0
  1002  8563 29ff00             	and #$00ff
  1003  8566 c92400             	cmp #'$'
  1004  8569 f02c               	beq @p1
  1005  856b c92600             	cmp #'&'
  1006  856e f014               	beq @amp
  1007  8570 c93000             	cmp #'0'
  1008  8573 d028               	bne @num
  1009  8575 20dd85             	jsr fu_dec1
  1010  8578 c97800             	cmp #'x'
  1011  857b f014               	beq @p2
  1012  857d c95800             	cmp #'X'
  1013  8580 f00f               	beq @p2
  1014  8582 8019               	bra @num
  1015                          @amp:
  1016  8584 20dd85             	jsr fu_dec1
  1017  8587 c94800             	cmp #'H'
  1018  858a f005               	beq @p2
  1019  858c c96800             	cmp #'h'
  1020  858f d049               	bne @zero
  1021                          @p2:
  1022  8591 e620d002e622       	+INC32 a0
  1023                          @p1:
  1024  8597 e620d002e622       	+INC32 a0
  1025                          @num:
  1026  859d 20bc74             	jsr hexnum
  1027  85a0 a508               	lda d2
  1028  85a2 f036               	beq @zero
  1029  85a4 a720               	lda [a0]
  1030  85a6 29ff00             	and #$00ff
  1031  85a9 c96800             	cmp #'h'
  1032  85ac f005               	beq @h
  1033  85ae c94800             	cmp #'H'
  1034  85b1 d006               	bne @e
  1035                          @h:
  1036  85b3 e620d002e622       	+INC32 a0
  1037                          @e:
  1038  85b9 d402d400           	+PUSH32 d0
  1039  85bd d406d404           	+PUSH32 d1
  1040  85c1 206f0f             	jsr peeka0
  1041  85c4 688504688506       	+POP32 d1
  1042  85ca 688500688502       	+POP32 d0
  1043  85d0 a720               	lda [a0]
  1044  85d2 29ff00             	and #$00ff
  1045  85d5 d003               	bne @zero
  1046  85d7 4cc17c             	jmp setint
  1047                          @zero:
  1048  85da 4cbb7d             	jmp fu_zero
  1049                          ; A = the byte at 1(A0)
  1050                          fu_dec1:
  1051  85dd a00100             	ldy #1
  1052  85e0 b720               	lda [a0],y
  1053  85e2 29ff00             	and #$00ff
  1054  85e5 60                 	rts
  1055                          
  1056                          ; INSTR([start,] string, find): where find is in string (1 = the first character), or 0
  1057                          fn_instr:
  1058  85e6 a92800850020800e   	+EXPECT '('
  1059  85ee f40000             	pea 0
  1060  85f1 f40100             	pea 1				; start
  1061  85f4 205038             	jsr eval
  1062  85f7 a08000b738         	+LDD D_VA
  1063  85fc c90300             	cmp #T_STR
  1064  85ff f026               	beq @s
  1065  8601 205c7d             	jsr fu_vaint
  1066  8604 a500               	lda d0
  1067  8606 0502               	ora d0+2
  1068  8608 f003               	beq +
  1069  860a 4c447d             	jmp fcerr
  1070                          +
  1071  860d a504               	lda d1
  1072  860f 0506               	ora d1+2
  1073  8611 d003               	bne +
  1074  8613 4c447d             	jmp fcerr
  1075                          +
  1076  8616 68                 	pla
  1077  8617 68                 	pla
  1078  8618 d406d404           	+PUSH32 d1
  1079  861c a92c00850020800e   	+EXPECT ','
  1080  8624 20197c             	jsr evalstr
  1081                          @s:
  1082  8627 a08e00b738488888...	+PUSHVA
  1083  8634 a92c00850020800e   	+EXPECT ','
  1084  863c 20197c             	jsr evalstr
  1085  863f a92900850020800e   	+EXPECT ')'
  1086  8647 a09000689738c8c8...	+POPVB
  1087  8654 688514688516       	+POP32 d5			; start
  1088  865a a09400b7388520c8...	+LDD32 D_VB+4,a0		; string
  1089  8667 a09800b7388500c8...	+LDD32 D_VB+8,d0
  1090  8674 a08400b7388524c8...	+LDD32 D_VA+4,a1		; find
  1091  8681 a08800b7388504c8...	+LDD32 D_VA+8,d1
  1092  868e 38                 	sec				; last place it could start (0 based)
  1093  868f a500               	lda d0
  1094  8691 e504               	sbc d1
  1095  8693 8508               	sta d2
  1096  8695 a502               	lda d0+2
  1097  8697 e506               	sbc d1+2
  1098  8699 850a               	sta d2+2
  1099  869b 9056               	bcc @no
  1100  869d a514850ca516850e   	+MOV32 d5,d3
  1101  86a5 a50cd002c60ec60c   	+DEC32 d3			; place (0 based)
  1102                          @l:
  1103  86ad a50ac50ed004a508...	+CMP32 d3,d2
  1104  86b7 903a               	bcc @no
  1105  86b9 18                 	clc
  1106  86ba a520               	lda a0
  1107  86bc 650c               	adc d3
  1108  86be 8528               	sta a2
  1109  86c0 a522               	lda a0+2
  1110  86c2 650e               	adc d3+2
  1111  86c4 852a               	sta a2+2
  1112  86c6 a00000             	ldy #0
  1113                          @c:
  1114  86c9 c404               	cpy d1
  1115  86cb f00d               	beq @yes
  1116  86cd e220               	+A8
  1117  86cf b728               	lda [a2],y
  1118  86d1 d724               	cmp [a1],y
  1119  86d3 c220               	+A16
  1120  86d5 d014               	bne @n
  1121  86d7 c8                 	iny
  1122  86d8 80ef               	bra @c
  1123                          @yes:
  1124  86da a50c8504a50e8506   	+MOV32 d3,d1
  1125  86e2 e604d002e606       	+INC32 d1
  1126  86e8 4cc77d             	jmp fu_setd1
  1127                          @n:
  1128  86eb e60cd002e60e       	+INC32 d3
  1129  86f1 80ba               	bra @l
  1130                          @no:
  1131  86f3 4cbb7d             	jmp fu_zero
  1132                          @fc:
  1133  86f6 4c447d             	jmp fcerr
  1134                          
  1135                          ; STRING$(n, character code or string)
  1136                          fn_string:
  1137  86f9 a92800850020800e   	+EXPECT '('
  1138  8701 202a7c             	jsr evalint
  1139  8704 203b7d             	jsr fu_u16
  1140  8707 d404               	pei (d1)
  1141  8709 a92c00850020800e   	+EXPECT ','
  1142  8711 205038             	jsr eval
  1143  8714 a92900850020800e   	+EXPECT ')'
  1144  871c a08000b738         	+LDD D_VA
  1145  8721 c90300             	cmp #T_STR
  1146  8724 d01a               	bne @n
  1147  8726 a08800b738c8c817...	+TSTD32 D_VA+8
  1148  872f d003               	bne +
  1149  8731 4c447d             	jmp fcerr
  1150  8734 206e7d             +	jsr fu_vastr
  1151  8737 a720               	lda [a0]
  1152  8739 29ff00             	and #$00ff
  1153  873c 8508               	sta d2
  1154  873e 800a               	bra @m
  1155                          @n:
  1156  8740 205c7d             	jsr fu_vaint
  1157  8743 20347d             	jsr fu_u8
  1158  8746 a504               	lda d1
  1159  8748 8508               	sta d2
  1160                          @m:
  1161  874a 68                 	pla
  1162                          ; VA = A copies of the byte D2
  1163                          fu_fill:
  1164  874b 8500               	sta d0
  1165  874d 6402               	stz d0+2
  1166                          ; VA = D0 copies of the byte D2
  1167                          fillstr:
  1168  874f 20fc77             	jsr mkstr
  1169  8752 a5000502           	+TST32 d0
  1170  8756 f010               	beq @r
  1171  8758 a00000             	ldy #0
  1172  875b a508               	lda d2
  1173  875d e220               	+A8
  1174  875f 9720               -	sta [a0],y
  1175  8761 c8                 	iny
  1176  8762 c400               	cpy d0
  1177  8764 d0f9               	bne -
  1178  8766 c220               	+A16
  1179                          @r:
  1180  8768 60                 	rts
  1181                          
  1182                          fn_space:
  1183  8769 20a07c             	jsr pnum
  1184  876c 205c7d             	jsr fu_vaint
  1185  876f 203b7d             	jsr fu_u16
  1186  8772 a92000             	lda #' '
  1187  8775 8508               	sta d2
  1188  8777 a504               	lda d1
  1189  8779 80d0               	bra fu_fill
  1190                          
  1191                          ; (casestr: D5 = 'a' to make capitals, 'A' for small letters)
  1192                          fn_ucase:
  1193  877b a96100             	lda #'a'
  1194  877e 8003               	bra casestr
  1195                          fn_lcase:
  1196  8780 a94100             	lda #'A'
  1197                          casestr:
  1198  8783 48                 	pha
  1199  8784 20ad7c             	jsr pstrarg
  1200  8787 68                 	pla
  1201  8788 8514               	sta d5
  1202  878a 206e7d             	jsr fu_vastr
  1203  878d a5208528a522852a   	+MOV32 a0,a2
  1204  8795 20fc77             	jsr mkstr
  1205  8798 a5000502           	+TST32 d0
  1206  879c f020               	beq @r
  1207  879e a00000             	ldy #0
  1208                          @l:
  1209  87a1 b728               	lda [a2],y
  1210  87a3 29ff00             	and #$00ff
  1211  87a6 aa                 	tax
  1212  87a7 38                 	sec
  1213  87a8 e514               	sbc d5
  1214  87aa c91a00             	cmp #26
  1215  87ad 8a                 	txa
  1216  87ae b003               	bcs +
  1217  87b0 492000             	eor #$20
  1218  87b3 e220               +	+A8
  1219  87b5 9720               	sta [a0],y
  1220  87b7 c220               	+A16
  1221  87b9 c8                 	iny
  1222  87ba c400               	cpy d0
  1223  87bc d0e3               	bne @l
  1224                          @r:
  1225  87be 60                 	rts
  1226                          
  1227                          ; INKEY$: the key waiting, or "" if there's none
  1228                          fn_inkey:
  1229  87bf 64006402           	+CLR32 d0
  1230  87c3 e220               	+A8
  1231  87c5 af00fc1b           	lda IO_KEYQ_SIZE
  1232  87c9 c220               	+A16
  1233  87cb 29ff00             	and #$00ff
  1234  87ce d003               	bne +
  1235  87d0 4cfc77             	jmp mkstr
  1236  87d3 af01fc1b           +	lda IO_KEYQ_WAITING
  1237  87d7 29ff00             	and #$00ff
  1238  87da 8508               	sta d2
  1239  87dc e220               	+A8
  1240  87de 8f02fc1b           	sta IO_KEYQ_DEQUEUE
  1241  87e2 c220               	+A16
  1242  87e4 a90100             	lda #1
  1243  87e7 4c4b87             	jmp fu_fill

; ******** Source: b816.a
    33                          	; numeric functions, time, CALL, string functions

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
    11  87ea 200b3f             	jsr textback			; (in a graphics mode the text wouldn't show)
    12  87ed 20a98a             	jsr pgstart
    13  87f0 206f0e             	jsr peek
    14  87f3 f00f               	beq @manual
    15  87f5 a500               	lda d0
    16  87f7 29ff00             	and #$00ff
    17  87fa c93a00             	cmp #':'
    18  87fd f005               	beq @manual
    19  87ff c9a200             	cmp #TK_ELSE
    20  8802 d00d               	bne @topic
    21                          @manual:
    22  8804 a9ea4d8520a91c00...	+LDI32 manual, a0
    23  880e 4cb28a             	jmp pager
    24                          @topic:
    25                          	; the topic: a keyword (a token) or a word
    26  8811 18a5386980018524...	+LEAD D_WORD, a1
    27  8820 a500               	lda d0
    28  8822 29ff00             	and #$00ff
    29  8825 c98000             	cmp #$80
    30  8828 9032               	bcc @word
    31  882a e634d002e636       	+INC32 a5
    32  8830 c9ff00             	cmp #TK_EXT
    33  8833 d012               	bne @tk
    34  8835 a73429ff00         	+GETC a5
    35  883a 8500               	sta d0
    36  883c e634d002e636       	+INC32 a5
    37  8842 20898a             	jsr kwname2
    38  8845 8003               	bra @cp
    39                          @tk:
    40  8847 207e8a             	jsr kwname
    41                          @cp:
    42  884a a00000             	ldy #0
    43  884d e220               	+A8
    44                          @cpl:
    45  884f b720               	lda [a0],y
    46  8851 9724               	sta [a1],y
    47  8853 f003               	beq @cpe
    48  8855 c8                 	iny
    49  8856 80f7               	bra @cpl
    50                          @cpe:
    51  8858 c220               	+A16
    52  885a 8062               	bra @find
    53                          @word:
    54  885c a73429ff00         	+GETC a5
    55  8861 8500               	sta d0
    56  8863 c92400             	cmp #'$'
    57  8866 f014               	beq @wc
    58  8868 c92500             	cmp #'%'
    59  886b f00f               	beq @wc
    60  886d c92600             	cmp #'&'
    61  8870 f00a               	beq @wc
    62  8872 20cf0e             	jsr islabel
    63  8875 b03f               	bcs @we
    64  8877 a500               	lda d0
    65  8879 29ff00             	and #$00ff
    66                          @wc:
    67  887c c96100             	cmp #'a'
    68  887f 9008               	bcc @wu
    69  8881 c97b00             	cmp #'z'+1
    70  8884 b003               	bcs @wu
    71  8886 e91f00             	sbc #$20-1			; (carry clear)
    72                          @wu:
    73  8889 e220               	+A8
    74  888b 8724               	sta [a1]
    75  888d c220               	+A16
    76  888f e624d002e626       	+INC32 a1
    77  8895 e634d002e636       	+INC32 a5
    78  889b 18a53869a8018520...	+LEAD D_WORD+40, a0
    79  88aa a526c522d004a524...	+CMP32 a0, a1
    80  88b4 90a6               	bcc @word
    81                          @we:
    82  88b6 e220               	+A8
    83  88b8 a900               	lda #0
    84  88ba 8724               	sta [a1]
    85  88bc c220               	+A16
    86                          @find:
    87  88be a5348520a5368522   	+MOV32 a5, a0			; whatever else is on the statement (HELP FNX: FN)
    88  88c6 20e00e             	jsr skipstmt
    89  88c9 a5208534a5228536   	+MOV32 a0, a5
    90  88d1 18a5386980018520...	+LEAD D_WORD, a0
    91  88e0 a72029ff00         	+GETC a0
    92  88e5 f068               	beq @none
    93  88e7 a9438a8524a91d00...	+LEAC hp_kws, a1
    94  88f1 206b8a             	jsr strsame
    95  88f4 d003               	bne +
    96  88f6 82b300             	brl @list
    97                          +
    98                          	; the help table: names, an empty name, the text
    99  88f9 a916198528a91c00...	+LDI32 helptab, a2
   100                          @l:
   101  8903 204c8a             	jsr hp_a2b
   102  8906 f047               	beq @none			; the end of the table
   103  8908 640c               	stz d3				; matched
   104                          @n:
   105  890a 204c8a             	jsr hp_a2b
   106  890d f026               	beq @ne
   107  890f 18a5386980018520...	+LEAD D_WORD, a0
   108  891e a5288524a52a8526   	+MOV32 a2, a1
   109  8926 206b8a             	jsr strsame
   110  8929 d005               	bne @ns
   111  892b a90100             	lda #1
   112  892e 850c               	sta d3
   113                          @ns:
   114  8930 20528a             	jsr hp_skip
   115  8933 80d5               	bra @n
   116                          @ne:
   117  8935 e628d002e62a       	+INC32 a2			; the text
   118  893b a50c               	lda d3
   119  893d d005               	bne @show
   120  893f 20528a             	jsr hp_skip
   121  8942 80bf               	bra @l
   122                          @show:
   123  8944 a5288520a52a8522   	+MOV32 a2, a0
   124  894c 4cb28a             	jmp pager
   125                          @none:
   126  894f 205f0d             	jsr pstr
   127  8952 4e6f2068656c7020...	!tx "No help for ",0
   128  895f 18a5386980018520...	+LEAD D_WORD, a0
   129  896e 20740d             	jsr puts
   130  8971 205f0d             	jsr pstr
   131  8974 2e2048454c50204b...	!tx ". HELP KEYWORDS lists what there is, HELP the manual.",13,0
   132  89ab 60                 	rts
   133                          @list:
   134                          	; HELP KEYWORDS: every name in the help table, in columns
   135  89ac 205f0d             	jsr pstr
   136  89af 48454c5020697320...	!tx "HELP is there for these (HELP name):",13,0
   137  89d5 a916198528a91c00...	+LDI32 helptab, a2
   138  89df 6410               	stz d4				; column
   139  89e1 a24200             	ldx #66				; the last column a name can start in
   140  89e4 20608a             	jsr hp_vm9
   141  89e7 f003               	beq +
   142  89e9 a21a00             	ldx #26
   143  89ec 861c               +	stx d7
   144                          @ll:
   145  89ee 204c8a             	jsr hp_a2b
   146  89f1 f04d               	beq @le
   147                          @ln:
   148  89f3 204c8a             	jsr hp_a2b
   149  89f6 f03d               	beq @lt
   150  89f8 a5288520a52a8522   	+MOV32 a2, a0
   151  8a00 a51c               	lda d7				; a new row?
   152  8a02 c510               	cmp d4
   153  8a04 b005               	bcs @lp
   154  8a06 20420d             	jsr crlf
   155  8a09 6410               	stz d4
   156                          @lp:
   157  8a0b 20740d             	jsr puts
   158                          @lsk:
   159  8a0e e610               	inc d4
   160  8a10 204c8a             	jsr hp_a2b
   161  8a13 08                 	php
   162  8a14 e628d002e62a       	+INC32 a2
   163  8a1a 28                 	plp
   164  8a1b d0f1               	bne @lsk
   165                          @lpad:
   166  8a1d a510               	lda d4				; to the next 13 column stop
   167                          @lm:
   168  8a1f c90d00             	cmp #13
   169  8a22 9005               	bcc @lr
   170  8a24 e90d00             	sbc #13
   171  8a27 80f6               	bra @lm
   172                          @lr:
   173  8a29 c90000             	cmp #0
   174  8a2c f0c5               	beq @ln
   175  8a2e 20470d             	jsr space
   176  8a31 e610               	inc d4
   177  8a33 80e8               	bra @lpad
   178                          @lt:
   179  8a35 e628d002e62a       	+INC32 a2			; skip the text
   180  8a3b 20528a             	jsr hp_skip
   181  8a3e 80ae               	bra @ll
   182                          @le:
   183  8a40 4c420d             	jmp crlf
   184                          
   185                          hp_kws:
   186  8a43 4b4559574f524453...	!tx "KEYWORDS",0
   187                          
   188                          ; A = the byte at A2 (Z set if it's 0)
   189                          hp_a2b:
   190  8a4c a728               	lda [a2]
   191  8a4e 29ff00             	and #$00ff
   192  8a51 60                 	rts
   193                          
   194                          ; move A2 past the zero that ends the string at A2
   195                          hp_skip:
   196  8a52 a728               	lda [a2]
   197  8a54 e628d002e62a       	+INC32 a2
   198  8a5a 29ff00             	and #$00ff
   199  8a5d d0f3               	bne hp_skip
   200  8a5f 60                 	rts
   201                          
   202                          ; Z set if IO_VIDMODE is 9 (80 columns)
   203                          hp_vm9:
   204  8a60 e220               	+A8
   205  8a62 af20fc1b           	lda IO_VIDMODE
   206  8a66 c909               	cmp #9
   207  8a68 c220               	+A16
   208  8a6a 60                 	rts
   209                          
   210                          ; are the zero terminated strings at A0 and A1 the same? Z set if so. keeps A2
   211                          ; (A0 and A1 are kept too)
   212                          strsame:
   213  8a6b a00000             	ldy #0
   214  8a6e e220               	+A8
   215                          @l:
   216  8a70 b720               	lda [a0],y
   217  8a72 d724               	cmp [a1],y
   218  8a74 d005               	bne @r
   219  8a76 c8                 	iny
   220  8a77 c900               	cmp #0
   221  8a79 d0f5               	bne @l
   222                          @r:
   223  8a7b c220               	+A16
   224  8a7d 60                 	rts
   225                          
   226                          ; the name of token D0 -> A0
   227                          kwname:
   228  8a7e a500               	lda d0
   229  8a80 297f00             	and #$7f
   230  8a83 aa                 	tax
   231  8a84 a01113             	ldy #kwtab
   232  8a87 800a               	bra hp_kwn
   233                          ; the name of two byte token D0 (the TX_ number) -> A0
   234                          kwname2:
   235  8a89 a500               	lda d0
   236  8a8b 291f00             	and #$1f
   237  8a8e 3a                 	dec
   238  8a8f aa                 	tax
   239  8a90 a05e12             	ldy #kwtab2
   240                          ; A0 = the address of string X (from 0) of the table at Y (in the code bank)
   241                          hp_kwn:
   242  8a93 ca                 	dex
   243  8a94 300b               	bmi @d
   244                          @s:
   245  8a96 b90000             	lda+2 0,y
   246  8a99 c8                 	iny
   247  8a9a 29ff00             	and #$00ff
   248  8a9d d0f7               	bne @s
   249  8a9f 80f2               	bra hp_kwn
   250                          @d:
   251  8aa1 8420               	sty a0
   252  8aa3 a91d00             	lda #CB >> 16
   253  8aa6 8522               	sta a0+2
   254  8aa8 60                 	rts
   255                          
   256                          ; the pager: start counting rows (D_PGROW) for a new piece of text
   257                          pgstart:
   258  8aa9 a90000             	lda #0
   259  8aac a064079738         	+STD D_PGROW
   260  8ab1 60                 	rts
   261                          
   262                          ; print the text at A0 (lines end with 10, the text with 0), word wrapped to the screen
   263                          ; width (a long line's next lines keep its indent), stopping every screenful for a key:
   264                          ; space goes on, anything else stops
   265                          pager:
   266  8ab2 a5208528a522852a   	+MOV32 a0, a2
   267  8aba a24f00             	ldx #79				; the width we fill (one less than the screen's)
   268  8abd 20608a             	jsr hp_vm9
   269  8ac0 f003               	beq +
   270  8ac2 a22700             	ldx #39
   271  8ac5 8614               +	stx d5
   272                          @line:
   273  8ac7 204c8a             	jsr hp_a2b
   274  8aca d001               	bne +
   275  8acc 60                 	rts
   276                          +
   277                          	; the indent
   278  8acd 6410               	stz d4
   279                          @in:
   280  8acf 204c8a             	jsr hp_a2b
   281  8ad2 c92000             	cmp #' '
   282  8ad5 d00a               	bne @ie
   283  8ad7 e628d002e62a       	+INC32 a2
   284  8add e610               	inc d4
   285  8adf 80ee               	bra @in
   286                          @ie:
   287  8ae1 a514               	lda d5
   288  8ae3 4a                 	lsr
   289  8ae4 c510               	cmp d4				; at most half the width
   290  8ae6 b002               	bcs @is
   291  8ae8 8510               	sta d4
   292                          @is:
   293  8aea a510               	lda d4
   294  8aec 850c               	sta d3				; column
   295  8aee 20848b             	jsr @indent
   296                          @w:
   297                          	; spaces before the next word
   298  8af1 6404               	stz d1
   299                          @sp:
   300  8af3 204c8a             	jsr hp_a2b
   301  8af6 c92000             	cmp #' '
   302  8af9 d00a               	bne @wl
   303  8afb e628d002e62a       	+INC32 a2
   304  8b01 e604               	inc d1
   305  8b03 80ee               	bra @sp
   306                          @wl:
   307                          	; the word's length
   308  8b05 a00000             	ldy #0
   309                          @wlc:
   310  8b08 b728               	lda [a2],y
   311  8b0a 29ff00             	and #$00ff
   312  8b0d f00d               	beq @wle
   313  8b0f c90a00             	cmp #10
   314  8b12 f008               	beq @wle
   315  8b14 c92000             	cmp #' '
   316  8b17 f003               	beq @wle
   317  8b19 c8                 	iny
   318  8b1a 80ec               	bra @wlc
   319                          @wle:
   320  8b1c 8408               	sty d2
   321  8b1e 98                 	tya
   322  8b1f f04c               	beq @eol			; the end of the line
   323  8b21 18                 	clc
   324  8b22 650c               	adc d3
   325  8b24 6504               	adc d1
   326  8b26 c514               	cmp d5
   327  8b28 f016               	beq @fit
   328  8b2a 9014               	bcc @fit
   329  8b2c a50c               	lda d3				; doesn't fit: on the next line (unless it's the first word)
   330  8b2e c510               	cmp d4
   331  8b30 f00e               	beq @fit
   332  8b32 20948b             	jsr @nl
   333  8b35 304c               	bmi @stop
   334  8b37 a510               	lda d4
   335  8b39 850c               	sta d3
   336  8b3b 20848b             	jsr @indent
   337  8b3e 6404               	stz d1
   338                          @fit:
   339  8b40 a50c               	lda d3
   340  8b42 18                 	clc
   341  8b43 6504               	adc d1
   342  8b45 850c               	sta d3
   343                          @fs:
   344  8b47 a504               	lda d1
   345  8b49 f007               	beq @fw
   346  8b4b c604               	dec d1
   347  8b4d 20470d             	jsr space
   348  8b50 80f5               	bra @fs
   349                          @fw:
   350  8b52 a50c               	lda d3
   351  8b54 18                 	clc
   352  8b55 6508               	adc d2
   353  8b57 850c               	sta d3
   354                          @fc:
   355  8b59 204c8a             	jsr hp_a2b
   356  8b5c 8500               	sta d0
   357  8b5e e628d002e62a       	+INC32 a2
   358  8b64 20fd0c             	jsr putc
   359  8b67 c608               	dec d2
   360  8b69 d0ee               	bne @fc
   361  8b6b 8084               	bra @w
   362                          @eol:
   363  8b6d 204c8a             	jsr hp_a2b
   364  8b70 c90a00             	cmp #10
   365  8b73 d006               	bne @el
   366  8b75 e628d002e62a       	+INC32 a2
   367                          @el:
   368  8b7b 20948b             	jsr @nl
   369  8b7e 3003               	bmi @stop
   370  8b80 8244ff             	brl @line
   371                          @stop:
   372  8b83 60                 	rts
   373                          ; the indent: D4 spaces
   374                          @indent:
   375  8b84 a510               	lda d4
   376  8b86 8500               	sta d0
   377                          @ii:
   378  8b88 a500               	lda d0
   379  8b8a f007               	beq @ir
   380  8b8c c600               	dec d0
   381  8b8e 20470d             	jsr space
   382  8b91 80f5               	bra @ii
   383                          @ir:
   384  8b93 60                 	rts
   385                          ; a new line, and a pause when the screen is full. N set if the reader wants to stop
   386                          @nl:
   387  8b94 20420d             	jsr crlf
   388  8b97 a90100             	lda #1
   389  8b9a 8500               	sta d0
   390  8b9c 6402               	stz d0+2
   391                          	; (falls into pgrows)
   392                          
   393                          ; D0 more rows have been printed: pause if that fills the screen. N set (D0 = -1) if
   394                          ; the reader wants to stop. keeps D1-D7/A0-A6
   395                          pgrows:
   396  8b9e a06407b738         	+LDD D_PGROW
   397  8ba3 18                 	clc
   398  8ba4 6500               	adc d0
   399  8ba6 9738               	sta [a6],y
   400  8ba8 a22100             	ldx #33				; rows before a pause
   401  8bab 20608a             	jsr hp_vm9
   402  8bae f003               	beq +
   403  8bb0 a21000             	ldx #16
   404  8bb3 a06407b738         +	+LDD D_PGROW			; (doesn't change X)
   405  8bb8 8600               	stx d0
   406  8bba c500               	cmp d0
   407  8bbc 9047               	bcc pg_ok
   408  8bbe a90000             	lda #0
   409  8bc1 9738               	sta [a6],y
   410                          ; "-- press space for more --": N set (D0 = -1) if a key other than space was pressed
   411                          pgpause:
   412  8bc3 d422d420           	+PUSH32 a0
   413  8bc7 a9158c8520a91d00...	+LEAC pg_more, a0
   414  8bd1 20740d             	jsr puts
   415  8bd4 20b10d             	jsr getkey
   416  8bd7 d400               	pei (d0)
   417  8bd9 a9158c8520a91d00...	+LEAC pg_more, a0		; rub the prompt out
   418                          @rub:
   419  8be3 a72029ff00         	+GETC a0
   420  8be8 f00b               	beq @rd
   421  8bea 205f0d             	jsr pstr
   422  8bed 08200800           	!tx 8," ",8,0
   423  8bf1 e620               	inc a0
   424  8bf3 80ee               	bra @rub
   425                          @rd:
   426  8bf5 fa                 	plx
   427  8bf6 688520688522       	+POP32 a0
   428  8bfc 8a                 	txa
   429  8bfd 29ff00             	and #$00ff
   430  8c00 c92000             	cmp #' '
   431  8c03 d008               	bne pg_no
   432                          pg_ok:
   433  8c05 6400               	stz d0
   434  8c07 6402               	stz d0+2
   435  8c09 a90000             	lda #0
   436  8c0c 60                 	rts
   437                          pg_no:
   438  8c0d a9ffff             	lda #$ffff
   439  8c10 8500               	sta d0
   440  8c12 8502               	sta d0+2
   441  8c14 60                 	rts
   442                          pg_more:
   443  8c15 2d2d207072657373...	!tx "-- press space for more --",0

; ******** Source: b816.a
    34                          	; HELP
    35                          
    36                          codeend
    37                          !if codeend > $10000 {
    38                          	!error "the code doesn't fit in bank $1D"
    39                          }
