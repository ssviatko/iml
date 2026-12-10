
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
    35                          IO_SND_REG_WRITE = IO+$101	; the sound (docs/audio.md), for BEEP: write a voice
    36                          IO_SND_REG = IO+$102	; 4 bytes: a register's value
    37                          IO_SND_REG_SELECT = IO+$106	; the register
    38                          IO_SND_TRIGGER = IO+$107	; write a voice: it starts
    39                          IO_SND_OFF = IO+$109	; write a voice: it stops
    40                          IO_SND_ON = IO+$111	; $80: sound on
    41                          IO_SND_MIX = IO+$128	; the mix: the voices' sum / 2^n
    42                          BEEPVOICE = 31	; BEEP's voice
    43                          
    44                          MLI_ENTRY = $1010	; the ProDOS 8 MLI in ROM (docs/mli.md): D6.B call, A6 table
    45                          MLI_FILER = $1018	; the ROM filer's command line (returns when it quits)
    46                          MLI_CATALOG = $1020	; print a catalog: A0 = counted path (0 = the prefix)
    47                          EDVEC = $1028	; the screen editor (docs/editor.md): JMP abs.l, A6 = its table
    48                          MLI_FBUFS = $178000	; the I/O buffers of files #1-#8, 1024 bytes each
    49                          MLI_LSBUF = $17a400	; the I/O buffer of LOAD and SAVE
    50                          MLI_LTBUF = $17a800	; LOADTEXT: a line of the file (2048 bytes)
    51                          LTMAX = 2047	; (the longest line LOADTEXT takes)
    52                          BASTOP = MLI_FBUFS	; BASIC's memory (blocks, packs, listings) ends here: the
    53                          					; file, filer and LOAD/SAVE buffers are above it
    54                          
    55                          FP_INIT = IO+$40	; FP commands: bit 6 = 0 FACC / 1 FARG, $20 = 80 bit
    56                          FP_MUL = IO+$42
    57                          FP_DIV = IO+$43
    58                          FP_ADD = IO+$44
    59                          FP_SUB = IO+$45
    60                          FP_LN = IO+$46
    61                          FP_ILOAD = IO+$47
    62                          FP_EXP = IO+$49
    63                          FP_SIN = IO+$4a
    64                          FP_COS = IO+$4b
    65                          FP_TAN = IO+$4c
    66                          FP_ATN = IO+$4d
    67                          FP_POW = IO+$4e
    68                          FP_CMP = IO+$4f
    69                          FP_FROMA = IO+$50
    70                          FP_TOA = IO+$51
    71                          FP_FUNC = IO+$52	; low bits: 0 log10 1 sqrt 2 abs 3 neg 4 floor 5 ceil 6 trunc 7 round 8 asin 9 acos
    72                          FP_CLASS = IO+$53	; FPCOND: 1 zero, 2 negative, $10 NaN, $20 infinite
    73                          FP_ISAVEC = IO+$54	; to FPINT, FPCOND $20 if out of range
    74                          FP_TOAF = IO+$55	; fixed point text, low bits = decimals
    75                          FP_TOAE = IO+$56	; exponent text
    76                          FPCOND = $1bfcbf
    77                          FPASCII = $1bfcc0
    78                          FPINT = $1bfcd8
    79                          FPACC = $1bfce0
    80                          FPARG = $1bfcf0
    81                          X = $20	; extended (80 bit) operation on FACC
    82                          XA = $60	; extended operation on FARG
    83                          
    84                          BRKKEY = 26	; Ctrl-Z stops a program (Ctrl-C belongs to tconsole)
    85                          DEF_LOMEM = $10000
    86                          DEF_HIMEM = $16ffff
    87                          RAMTOP = $180000	; video memory starts here
    88                          X1CEND = $200000	; the end of memory (UNPACK can read the ROM too)
    89                          
    90                          ; ---------------------------------------------------------------- internal variables (at LOMEM, A6)
    91                          
    92                          D_MAGIC = 0
    93                          D_LOMEM = 4	; where this block was set up (checked by the warm start)
    94                          D_HIMEM = 8	; HIMEM as given (last usable byte)
    95                          D_MEMTOP = 12	; HIMEM+1, even: the variable table grows down from here
    96                          D_PRGEND = 16	; the zero word that ends the program
    97                          D_VARBOT = 20	; bottom of the variable table
    98                          D_STRBOT = 24	; string heap: start
    99                          D_STRTOP = 28	; string heap: next free byte
   100                          D_TMPPTR = 32	; temporary strings: grow down from VARBOT, reset every statement
   101                          D_GARBAGE = 36	; bytes of dead strings in the heap
   102                          D_CURLIN = 40	; line being run (D_DIRBUF for a direct command)
   103                          D_STMT = 44	; start of the statement being run
   104                          D_CSP = 48	; control stack pointer (grows down)
   105                          D_DATLIN = 52	; READ position: line,
   106                          D_DATPTR = 56	; and text pointer
   107                          D_CONTLIN = 60	; CONT: line,
   108                          D_CONTPTR = 64	; and text pointer (0 = can't continue)
   109                          D_GCROOT = 68	; garbage collection: one more string pointer to update
   110                          D_FORVAR = 72	; FOR: variable address
   111                          D_INSAVE = 76	; INPUT: start of the statement, to redo it
   112                          D_SWDEFP = 80	; SWITCH: DEFAULT text pointer (0 = none),
   113                          D_SWDEFL = 84	; and line
   114                          D_SLIF = 88	; .b running the THEN part of a one line IF
   115                          D_TRACE = 89	; .b TRON
   116                          D_DATIN = 90	; .b READ: 0 = find a DATA statement, 1 = at its first item, 2 = after an item
   117                          D_FORKIND = 92	; .w FOR: variable kind
   118                          D_NAMELEN = 94	; .w name just parsed
   119                          D_NAME = 96	; 32 bytes
   120                          D_VA = 128	; value accumulator (16 bytes)
   121                          D_VB = 144	; left operand
   122                          D_VC = 160	; scratch value
   123                          D_VZERO = 176	; 16 zero bytes: the value of a missing array element
   124                          D_SWVAL = 192	; SWITCH value
   125                          D_FORLIM = 208	; FOR limit
   126                          D_FORSTEP = 224	; FOR step
   127                          D_WORK = 240	; 8 bytes
   128                          D_NUMBUF = 256	; 64 bytes: number to text
   129                          D_SCRATCH = 320	; 64 bytes: text to number
   130                          D_WORD = 384	; 64 bytes: keyword being crunched
   131                          D_GARG = 448	; 8 longs: graphics statement arguments
   132                          D_GCNT = 480	; .w how many
   133                          D_GRCOLOR = 482	; .w GRCOLOR
   134                          D_GW = 484	; .w screen width in pixels
   135                          D_GH = 486	; .w height
   136                          D_GROW = 488	; .w bytes per row
   137                          D_GDEEP = 490	; .b 1 = 4096 colors (2 bytes per pixel)
   138                          D_INBUF = 512	; 256 bytes: input line
   139                          D_ONERR = 1800	; ON ERROR GOTO line
   140                          D_ERRLIN = 1804	; the line (pointer) of the last trapped error
   141                          D_ERRSTMT = 1808	; and its statement
   142                          D_FNFRAME = 1812	; the innermost FN call's parameters (0 = none)
   143                          D_UFMT = 1816	; PRINT USING: the format,
   144                          D_UFLEN = 1820	; its length,
   145                          D_UPOS = 1824	; where we are in it
   146                          D_ERRNUM = 1828	; ERR
   147                          D_ERRLINE = 1832	; ERL
   148                          D_ERRCODE = 1836	; .w the error (our number)
   149                          D_ONERRF = 1838	; .b ON ERROR is set
   150                          D_INERR = 1839	; .b running an error handler
   151                          D_UNL = 1840	; .b PRINT USING: no new line at the end
   152                          D_UTYPE = 1841	; .b field: 1 number, 2 !, 3 \ \, 4 &
   153                          D_UBEF = 1842	; .w positions before the point
   154                          D_UDIG = 1844	; .w # positions before the point
   155                          D_UDEC = 1846	; .w digits after the point
   156                          D_UPT = 1848	; .b there is a point
   157                          D_UCOMMA = 1849	; .b commas
   158                          D_UPLUS = 1850	; .b leading +
   159                          D_UTRAIL = 1851	; .b trailing sign: 1 -, 2 +
   160                          D_USTAR = 1852	; .b ** fill
   161                          D_UDOLLAR = 1853	; .b $
   162                          D_UEXP = 1854	; .b ^^^^
   163                          D_UWID = 1856	; .w \ \ width
   164                          D_RNEW = 1860	; RENUM: new first number,
   165                          D_RFROM = 1864	; from this old line,
   166                          D_RSTEP = 1868	; step
   167                          D_LBLCNT = 1872	; .w labels in the cache
   168                          D_LBLOK = 1874	; .b 0 = no cache, 1 = all labels in it, 2 = too many for it
   169                          D_STMTSP = 1876	; the stack pointer each statement starts with
   170                          D_TMPBASE = 1880	; temporary strings start here (0 = at VARBOT)
   171                          D_GCFLOOR = 1884	; garbage collection leaves the heap below this alone (0 = none)
   172                          D_CALLFR = 1888	; the innermost multi-line FN/PROC call's frame (0 = none)
   173                          D_PGROW = 1892	; .w HELP's pager: rows since the last pause
   174                          D_GRAD = 1894	; .b drawing a gradient: pset works out each pixel's color
   175                          D_GDX = 1896	; gradient: the change along x (fixed point, 4096 = 1)
   176                          D_GDY = 1898	; .w and along y
   177                          D_GMIN = 1924	; the value at the start color (64 bits)
   178                          D_GRANGE = 1932	; from there to the end color (64 bits)
   179                          D_ECX = 1940	; big ellipses: the middle x (a float, 10 bytes),
   180                          D_ECY = 1952	; the middle y,
   181                          D_EA = 1964	; half the width,
   182                          D_EB = 1976	; half the height,
   183                          D_ET = 1988	; and a scratch value
   184                          D_OUTPTR = 2000	; when not 0, putc writes here instead (MLIST)
   185                          D_INGP = 2004	; INGEST: where it is in the text,
   186                          D_INGN = 2008	; lines taken in,
   187                          D_INGL = 2012	; and the text line it's on
   188                          D_FREF = 2016	; 8 bytes: files #1-#8: the ProDOS ref_num (0 = not open)
   189                          D_FMODE = 2024	; 8 bytes: 0 closed, 1 INPUT, 2 OUTPUT or APPEND; bit 7 (INPUT):
   190                          					; the last line ended with a CR (a LF next is skipped)
   191                          D_FCOL = 2032	; 8 bytes: the column PRINT # is at in each file (stops at 255)
   192                          D_FOUT = 2040	; .b putc writes to this file (1-8; PRINT #, WRITE #), 0 = screen
   193                          D_LSREF = 2041	; .b LOADTEXT's file (its ref_num) while it reads it, else 0
   194                          D_EDP = 2042	; EDIT: where it is in the edited text (0 = not taking it in)
   195                          					; (2046-2047 free)
   196                          D_GSHIFT = 1908	; .w shift that brings the range under 65536
   197                          D_GRNG16 = 1910	; .w the range shifted
   198                          D_GC1 = 1912	; 3 bytes: the start color's red, green, blue
   199                          D_GDR = 1916	; .w end - start: red
   200                          D_GDG = 1918	; .w green
   201                          D_GDB = 1920	; .w blue
   202                          D_NODITHER = 1922	; .b DITHER 0 (zero, the start: gradients are dithered)
   203                          D_CRUNCH = 768	; 512 bytes: crunched program line
   204                          D_DIRBUF = 1280	; a direct command as a line: length, $ffff, text, then a zero word
   205                          D_CSTBOT = 2048	; control stack
   206                          D_CSTTOP = 10240
   207                          D_LBLTAB = 10240	; label cache: LBLMAX entries of LB_SIZE
   208                          D_SIZE = 16384	; the program starts here
   209                          
   210                          ; label cache entries (built when a label is first looked up, dropped when the program
   211                          ; or the variables are cleared)
   212                          LB_NAME = 0	; the name, in the program text (after the *)
   213                          LB_LINE = 4	; the line it starts
   214                          LB_HASH = 8	; .w
   215                          LB_LEN = 10	; .w
   216                          LB_SIZE = 12
   217                          LBLMAX = (D_SIZE-D_LBLTAB)/LB_SIZE
   218                          
   219                          MAXLINE = 500	; crunched line length limit
   220                          
   221                          ; an FN call's parameters, on the stack: entries are laid out like variables
   222                          FN_PREV = 0	; the call outside this one
   223                          FN_CNT = 4	; .w parameters
   224                          FN_KIND = 6	; .w the function's kind
   225                          FN_CALLER = 8	; the caller's text pointer
   226                          FN_EXPR = 12	; the definition's expression
   227                          FN_ENT = 16
   228                          FN_ESIZE = 56	; size.l, kind.b, namelen.b, name (32), data (16)
   229                          FN_MAX = 8
   230                          FN_SIZE = FN_ENT+FN_MAX*FN_ESIZE
   231                          
   232                          ; a program line: length.w (whole line, even), number.l, the crunched text, a zero
   233                          LNUM = 2	; offset of the line number
   234                          LH = 6	; offset of the text
   235                          DIRECT = $ffffffff	; the line number of a direct command
   236                          
   237                          ; values: a 16 byte block. +0 type.w, +4 data: int64 (hi.l, lo.l), 80 bit float (Intel
   238                          ; byte order, 10 bytes), or string (pointer.l, length.l)
   239                          T_INT = 1
   240                          T_FLT = 2
   241                          T_STR = 3
   242                          
   243                          ; variable kinds (the suffix): %, &, none, $. Bit 7 set = array
   244                          K_INT = 1	; 32 bit integer (4 bytes)
   245                          K_LONG = 2	; 64 bit integer (8 bytes)
   246                          K_FLT = 3	; 80 bit float (10 bytes)
   247                          K_STR = 4	; string descriptor: pointer.l, length.l (8 bytes)
   248                          
   249                          ; variable table entry: size.l, kind.b, namelen.b, name (padded to even), data
   250                          ; array data: ndims.w, count.l * ndims, elements
   251                          ; string heap block: owner.l (the descriptor), length.l, the characters (padded to even)
   252                          
   253                          ; control stack frames
   254                          FRAME = 52
   255                          F_FOR = 1
   256                          F_GOSUB = 2
   257                          F_WHILE = 3
   258                          F_REPEAT = 4
   259                          F_CALL = 5	; a multi-line FN/PROC is running (RETURN, NEXT, FOR stop here)
   260                          FR_TYPE = 0	; .w
   261                          FR_KIND = 2	; .w FOR: variable kind
   262                          FR_VAR = 4	; FOR: variable address
   263                          FR_LINE = 8
   264                          FR_TEXT = 12
   265                          FR_LIMIT = 16	; FOR: limit value (16)
   266                          FR_STEP = 32	; FOR: step value (16)
   267                          FR_SLIF = 48	; .b
   268                          
   269                          ; operators for binop
   270                          OP_ADD = 1
   271                          OP_SUB = 2
   272                          OP_MUL = 3
   273                          OP_DIV = 4
   274                          OP_IDIV = 5
   275                          OP_MOD = 6
   276                          OP_POW = 7
   277                          OP_AND = 8
   278                          OP_OR = 9
   279                          OP_XOR = 10
   280                          OP_REL = 16	; relational: OP_REL + mask of 1 = equal, 2 = less, 4 = greater
   281                          OP_EQ = OP_REL+1
   282                          OP_LT = OP_REL+2
   283                          OP_LE = OP_REL+3
   284                          OP_GT = OP_REL+4
   285                          OP_GE = OP_REL+5
   286                          OP_NE = OP_REL+6
   287                          
   288                          ; error numbers (index into errmsgs)
   289                          E_SN = 0	; syntax
   290                          E_OM = 1	; out of memory
   291                          E_US = 2	; undefined statement (line)
   292                          E_TM = 3	; type mismatch
   293                          E_OV = 4	; overflow
   294                          E_DZ = 5	; division by zero
   295                          E_FC = 6	; illegal function call
   296                          E_NF = 7	; NEXT without FOR
   297                          E_RG = 8	; RETURN without GOSUB
   298                          E_OD = 9	; out of data
   299                          E_BS = 10	; bad subscript
   300                          E_DD = 11	; redimensioned array
   301                          E_LS = 12	; string too long
   302                          E_CN = 13	; can't continue
   303                          E_ST = 14	; formula too complex
   304                          E_WW = 15	; WEND without WHILE
   305                          E_UR = 16	; UNTIL without REPEAT
   306                          E_WH = 17	; WHILE without WEND
   307                          E_IF = 18	; IF without ENDIF
   308                          E_SW = 19	; SWITCH without ENDSWITCH
   309                          E_LL = 20	; line too long
   310                          E_UF = 21	; undefined function
   311                          E_RW = 22	; RESUME without error
   312                          E_UP = 23	; unprintable error (ERROR n with a number BASIC doesn't use)
   313                          E_ID = 24	; illegal direct
   314                          E_UL = 25	; undefined label
   315                          E_AN = 26	; array not dimensioned
   316                          E_DF = 27	; DEF without END FN/END PROC
   317                          E_EF = 28	; END FN without RETURN
   318                          E_EP = 29	; END PROC without PROC
   319                          E_NP = 30	; not a packed program (or a damaged one)
   320                          E_PV = 31	; packed by a different version of BASIC
   321                          E_BN = 32	; bad file number (not 1-8, or not open)
   322                          E_FNF = 33	; file not found
   323                          E_BM = 34	; bad file mode (INPUT # from an output file, ...)
   324                          E_AO = 35	; file already open
   325                          E_IO = 36	; device I/O error (and any other ProDOS error)
   326                          E_FE = 37	; file already exists
   327                          E_DK = 38	; disk full
   328                          E_IE = 39	; input past end
   329                          E_NM = 40	; bad file name
   330                          E_TF = 41	; too many files
   331                          E_DU = 42	; device unavailable
   332                          E_PD = 43	; permission denied
   333                          E_PN = 44	; path not found
   334                          E_LAST = 44	; the last error number
   335                          
   336                          ; ---------------------------------------------------------------- tokens
   337                          
   338                          TK_END = $80	; statements, in the order of stmttab
   339                          TK_FOR = $81
   340                          TK_NEXT = $82
   341                          TK_DATA = $83
   342                          TK_INPUT = $84
   343                          TK_DIM = $85
   344                          TK_READ = $86
   345                          TK_LET = $87
   346                          TK_GOTO = $88
   347                          TK_RUN = $89
   348                          TK_IF = $8a
   349                          TK_RESTORE = $8b
   350                          TK_GOSUB = $8c
   351                          TK_RETURN = $8d
   352                          TK_REM = $8e
   353                          TK_STOP = $8f
   354                          TK_ON = $90
   355                          TK_POKE = $91
   356                          TK_PRINT = $92
   357                          TK_CONT = $93
   358                          TK_LIST = $94
   359                          TK_CLEAR = $95
   360                          TK_NEW = $96
   361                          TK_CLS = $97
   362                          TK_LOCATE = $98
   363                          TK_COLOR = $99
   364                          TK_WHILE = $9a
   365                          TK_WEND = $9b
   366                          TK_REPEAT = $9c
   367                          TK_UNTIL = $9d
   368                          TK_SWITCH = $9e
   369                          TK_CASE = $9f
   370                          TK_DEFAULT = $a0
   371                          TK_ENDSWITCH = $a1
   372                          TK_ELSE = $a2
   373                          TK_ENDIF = $a3
   374                          TK_CALL = $a4
   375                          TK_MONITOR = $a5
   376                          TK_BYE = $a6
   377                          TK_DELETE = $a7
   378                          TK_RANDOMIZE = $a8
   379                          TK_TRON = $a9
   380                          TK_TROFF = $aa
   381                          TK_LINE = $ab
   382                          TK_APOS = $ac	; ' (a REM)
   383                          TK_LOMEM = $ad
   384                          TK_HIMEM = $ae
   385                          TK_GR = $af
   386                          TK_TEXT = $b0
   387                          TK_GRCLS = $b1
   388                          TK_PLOT = $b2
   389                          TK_GRCOLOR = $b3
   390                          TK_RECTANGLE = $b4
   391                          TK_CIRCLE = $b5
   392                          TK_FILLRECT = $b6
   393                          TK_FILLCIRCLE = $b7
   394                          TK_DEF = $b8
   395                          TK_SWAP = $b9
   396                          TK_RENUM = $ba
   397                          TK_RESUME = $bb
   398                          TK_ERROR = $bc
   399                          TK_ELSEIF = $bd
   400                          TK_LABELS = $be
   401                          TK_ARRAYS = $bf
   402                          TK_PROC = $c0
   403                          TK_LASTST = $c0	; last statement token
   404                          TK_THEN = $c1	; other keywords
   405                          TK_TO = $c2
   406                          TK_STEP = $c3
   407                          TK_AND = $c4
   408                          TK_OR = $c5
   409                          TK_XOR = $c6
   410                          TK_NOT = $c7
   411                          TK_MOD = $c8
   412                          TK_TAB = $c9
   413                          TK_SPC = $ca
   414                          TK_USING = $cb
   415                          TK_FN = $cc
   416                          TK_FIRSTFN = $cd	; functions, in the order of fntab
   417                          TK_EXT = $ff	; a two byte token: $ff, then TX_... (1-32, so it never
   418                          					; looks like another token, a quote, a colon or an end of line)
   419                          TX_TIMEGET = 1	; the statement
   420                          TX_FIRSTFN = 2	; then functions, in the order of fntab2
   421                          TX_LASTFN = 11
   422                          TX_HELP = 12	; a statement
   423                          TX_PACK = 13	; a statement
   424                          TX_UNPACK = 14	; a statement
   425                          TX_GRADRECT = 15	; a statement
   426                          TX_GRADCIRCLE = 16	; a statement
   427                          TX_DITHER = 17	; a statement
   428                          TX_DRAWTEXT = 18	; a statement
   429                          TX_TEXTWIDTH = 19	; a function
   430                          TX_MLIST = 20	; a statement
   431                          TX_INGEST = 21	; a statement
   432                          TX_OPEN = 22	; statements: files (OPEN ... RMDIR, in the order of fsttab)
   433                          TX_CLOSE = 23
   434                          TX_WRITE = 24
   435                          TX_KILL = 25
   436                          TX_NAME = 26
   437                          TX_PREFIX = 27
   438                          TX_CATALOG = 28
   439                          TX_FILER = 29
   440                          TX_MKDIR = 30
   441                          TX_RMDIR = 31
   442                          TX_SLEEP = 32	; a statement (32: a space, never a quote, colon or token)
   443                          
   444                          ; PACK/UNPACK: a packed program starts with "IMLBPROG", then this (change it whenever
   445                          ; keywords are renumbered, so a pack from an older BASIC isn't misread), the length of
   446                          ; the lines and their checksum, then the lines as they are stored
   447                          PACKVER = 1
   448                          PK_HDR = 20	; header size
   449                          TK_MID = TK_FIRSTFN+27
   450                          TK_ERR = TK_FIRSTFN+38	; (ON ERR GOTO: ON ERROR GOTO, as Applesoft's ONERR)
   451                          TK_EOF = $f7
   452                          TK_LOF = $f8
   453                          TK_SAVE = $f9	; statements after the functions (newstmt checks for them)
   454                          TK_LOAD = $fa
   455                          TK_SAVETEXT = $fb
   456                          TK_LOADTEXT = $fc
   457                          TK_EDIT = $fd
   458                          TK_BEEP = $fe
   459                          TK_LASTFN = $f8
   460                          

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
     1                          manual = $1c0000 + $5abc
     2                          font = $1c0000 + $fa00
     3                          fontend = $1c0000 + $fdc0
     4                          helptab = $1c0000 + $1c16
     5                          dataend = $1c0000 + $fdc0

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
    35  0192 20f78e             	jsr mliclose0			; (files left open before a reset)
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
    58  01df 209a9f             	jsr edmemtop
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
   373  0505 4c1f1a             	jmp newstmt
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
   449  05f6 a900004ce31c       	+ERROR E_SN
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
   493  066a a919004ce31c       	+ERROR E_UL
   494                          @sn:
   495  0670 a900004ce31c       	+ERROR E_SN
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
   805  091b 201b37             	jsr vardata			; A1 = ndims.w, counts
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
   830  0977 205276             	jsr mul32lo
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
   851  09c6 bd3b37             	lda ksize,x
   852  09c9 29ff00             	and #$ff
   853  09cc 8504               	sta d1
   854  09ce 6406               	stz d1+2
   855  09d0 a5188500a51a8502   	+MOV32 d6, d0
   856  09d8 205276             	jsr mul32lo
   857  09db d402d400           	+PUSH32 d0			; (vardata changes D0)
   858  09df a51c8520a51e8522   	+MOV32 d7, a0
   859  09e7 201b37             	jsr vardata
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
   884  0a30 209419             	jsr brkkey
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
   943  0af9 209419             	jsr brkkey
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
  1086  0c40 a901004ce31c       	+ERROR E_OM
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
  1162  0cdb 206391             	jsr closeall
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
  1232  0db4 209191             	jsr fwrite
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
  1351  0eb2 209191             	jsr fwrite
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
  1371  0ef2 20b177             	jsr itoa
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
  1473  0fdc a900004ce31c       +	+ERROR E_SN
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
    37  1105 a914004ce31c       +	+ERROR E_LL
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
   287  1319 a29a14             	ldx #kwtab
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
   352  137f a29a14             	ldx #kwtab
   353  1382 8009               	bra tk_putn
   354                          
   355                          ; print two byte keyword D0 (the TX_ number). keeps the pseudo registers
   356                          putkwx:
   357  1384 a500               	lda d0
   358  1386 29ff00             	and #$00ff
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
   379  1493 534c45455000       	!tx "SLEEP",0
   380  1499 00                 	!byte 0
   381                          
   382                          ; the keywords in token order (from $80). A word is a keyword only if it matches exactly
   383                          kwtab:
   384  149a 454e4400464f5200...	!tx "END",0,"FOR",0,"NEXT",0,"DATA",0,"INPUT",0,"DIM",0,"READ",0,"LET",0
   385  14bf 474f544f0052554e...	!tx "GOTO",0,"RUN",0,"IF",0,"RESTORE",0,"GOSUB",0,"RETURN",0,"REM",0,"STOP",0
   386  14e9 4f4e00504f4b4500...	!tx "ON",0,"POKE",0,"PRINT",0,"CONT",0,"LIST",0,"CLEAR",0,"NEW",0,"CLS",0
   387  150f 4c4f434154450043...	!tx "LOCATE",0,"COLOR",0,"WHILE",0,"WEND",0,"REPEAT",0,"UNTIL",0,"SWITCH",0,"CASE",0
   388  1540 44454641554c5400...	!tx "DEFAULT",0,"ENDSWITCH",0,"ELSE",0,"ENDIF",0,"CALL",0,"MONITOR",0,"BYE",0,"DELETE",0
   389  1575 52414e444f4d495a...	!tx "RANDOMIZE",0,"TRON",0,"TROFF",0,"LINE",0,"'",0,"LOMEM",0,"HIMEM",0
   390  159d 4752005445585400...	!tx "GR",0,"TEXT",0,"GRCLS",0,"PLOT",0,"GRCOLOR",0,"RECTANGLE",0,"CIRCLE",0
   391  15c9 46494c4c52454354...	!tx "FILLRECTANGLE",0,"FILLCIRCLE",0
   392  15e2 4445460053574150...	!tx "DEF",0,"SWAP",0,"RENUM",0,"RESUME",0,"ERROR",0,"ELSEIF",0,"LABELS",0,"ARRAYS",0,"PROC",0
   393                          	; $c1
   394  1618 5448454e00544f00...	!tx "THEN",0,"TO",0,"STEP",0,"AND",0,"OR",0,"XOR",0,"NOT",0,"MOD",0,"TAB",0,"SPC",0
   395  1640 5553494e4700464e...	!tx "USING",0,"FN",0
   396                          	; $cd: functions
   397  1649 53474e00494e5400...	!tx "SGN",0,"INT",0,"FIX",0,"ABS",0,"SQR",0,"RND",0,"LOG",0,"LN",0
   398  1668 4c4f473130004558...	!tx "LOG10",0,"EXP",0,"SIN",0,"COS",0,"TAN",0,"ATN",0,"ASN",0,"ACS",0
   399  168a 504900524f4f5400...	!tx "PI",0,"ROOT",0,"PEEK",0,"FRE",0,"LEN",0,"ASC",0,"VAL",0,"CHR$",0
   400  16ac 53545224004c4546...	!tx "STR$",0,"LEFT$",0,"RIGHT$",0,"MID$",0,"HEX$",0,"DEC",0,"INSTR",0
   401  16d2 535452494e472400...	!tx "STRING$",0,"SPACE$",0,"UCASE$",0,"LCASE$",0,"INKEY$",0,"POS",0,"CINT",0
   402  16ff 4552520045524c00...	!tx "ERR",0,"ERL",0,"RNDBYTE",0,"IRND",0,"EOF",0,"LOF",0,"SAVE",0,"LOAD",0,"SAVETEXT",0,"LOADTEXT",0,"EDIT",0,"BEEP",0
   403  1742 00                 	!byte 0
   404                          
   405                          ; ---------------------------------------------------------------- LIST, DELETE
   406                          
   407                          ; parse a line range at A5: [n][-[m]] -> D6 = from, D7 = to. D5 = 1 if anything was given
   408                          range:
   409  1743 6418641a           	+CLR32 d6
   410  1747 a9feff851ca9ffff...	+LDI32 DIRECT-1,d7
   411  1751 64146416           	+CLR32 d5
   412  1755 20b60f             	jsr peek
   413  1758 20fc0f             	jsr isdigit
   414  175b b01b               	bcs @dash
   415  175d 208405             	jsr linenum
   416  1760 a5008518a502851a   	+MOV32 d0,d6
   417  1768 a500851ca502851e   	+MOV32 d0,d7
   418  1770 a90100             	lda #1
   419  1773 8514               	sta d5
   420  1775 20b60f             	jsr peek
   421                          @dash:
   422  1778 a500               	lda d0
   423  177a 29ff00             	and #$00ff
   424  177d c92d00             	cmp #'-'
   425  1780 d028               	bne @r
   426  1782 e634d002e636       	+INC32 a5
   427  1788 a90100             	lda #1
   428  178b 8514               	sta d5
   429  178d a9feff851ca9ffff...	+LDI32 DIRECT-1,d7
   430  1797 20b60f             	jsr peek
   431  179a 20fc0f             	jsr isdigit
   432  179d b00b               	bcs @r
   433  179f 208405             	jsr linenum
   434  17a2 a500851ca502851e   	+MOV32 d0,d7
   435                          @r:
   436  17aa 60                 	rts
   437                          
   438                          ; d0:d1 = 0:the number of line A0. Z set if it's DIRECT (a direct command)
   439                          tk_lnum:
   440  17ab 6400               	stz d0
   441  17ad 6402               	stz d0+2
   442  17af a00200             	ldy #LNUM
   443  17b2 b720               	lda [a0],y
   444  17b4 8504               	sta d1
   445  17b6 c8                 	iny
   446  17b7 c8                 	iny
   447  17b8 b720               	lda [a0],y
   448  17ba 8506               	sta d1+2
   449  17bc 2504               	and d1
   450  17be c9ffff             	cmp #$ffff
   451  17c1 60                 	rts
   452                          
   453                          ; A0 = the next line (A0 + its length). A = the next line's length, Z set if it's the end
   454                          tk_nxl:
   455  17c2 18                 	clc
   456  17c3 a720               	lda [a0]
   457  17c5 6520               	adc a0
   458  17c7 8520               	sta a0
   459  17c9 a522               	lda a0+2
   460  17cb 690000             	adc #0
   461  17ce 8522               	sta a0+2
   462  17d0 a720               	lda [a0]
   463  17d2 60                 	rts
   464                          
   465                          st_list:
   466  17d3 204317             	jsr range
   467  17d6 a5188500a51a8502   	+MOV32 d6,d0
   468  17de 200d0b             	jsr findline
   469  17e1 2072a5             	jsr pgstart
   470                          @l:
   471  17e4 a720               	lda [a0]
   472  17e6 f054               	beq @done
   473  17e8 20ab17             	jsr tk_lnum
   474  17eb a51ec506d004a51c...	+CMP32 d1,d7			; past the end of the range?
   475  17f5 9045               	bcc @done
   476  17f7 201019             	jsr listline
   477  17fa 203f18             	jsr linelen			; the rows it took (a long line wraps)
   478  17fd a25000             	ldx #80
   479  1800 af20fc1b           	lda IO_VIDMODE
   480  1804 29ff00             	and #$00ff
   481  1807 c90900             	cmp #9
   482  180a f003               	beq +
   483  180c a22800             	ldx #40
   484  180f 8640               +	stx t0
   485  1811 a20100             	ldx #1
   486  1814 a500               	lda d0
   487  1816 c540               -	cmp t0
   488  1818 9005               	bcc +
   489  181a e540               	sbc t0
   490  181c e8                 	inx
   491  181d 80f7               	bra -
   492  181f 8600               +	stx d0
   493  1821 6402               	stz d0+2
   494  1823 d422d420           	+PUSH32 a0
   495  1827 2067a6             	jsr pgrows			; a full screen: wait for space
   496  182a 688520688522       	+POP32 a0
   497  1830 a500               	lda d0				; (-1: stop)
   498  1832 3008               	bmi @done
   499  1834 20c217             	jsr tk_nxl
   500  1837 209419             	jsr brkkey
   501  183a f0a8               	beq @l
   502                          @done:
   503  183c 4c6004             	jmp ready
   504                          
   505                          ; how many characters LIST prints for line A0 -> D0. keeps everything else
   506                          linelen:
   507  183f d406d404           	+PUSH32 d1
   508  1843 d40ad408           	+PUSH32 d2
   509  1847 d40ed40c           	+PUSH32 d3
   510  184b d422d420           	+PUSH32 a0
   511  184f d42ad428           	+PUSH32 a2
   512  1853 a5208528a522852a   	+MOV32 a0,a2
   513  185b 20ab17             	jsr tk_lnum
   514  185e 20b177             	jsr itoa			; the number
   515  1861 a90100             	lda #1				; and the space after it
   516  1864 850c               	sta d3
   517  1866 a00000             	ldy #0
   518                          @n:
   519  1869 b720               	lda [a0],y
   520  186b 29ff00             	and #$00ff
   521  186e f005               	beq @t
   522  1870 e60c               	inc d3
   523  1872 c8                 	iny
   524  1873 80f4               	bra @n
   525                          @t:
   526  1875 a90600             	lda #LH
   527  1878 8544               	sta t1
   528  187a 6408               	stz d2				; in quotes
   529  187c 6404               	stz d1				; the last keyword
   530                          @l:
   531  187e a444               	ldy t1
   532  1880 b728               	lda [a2],y
   533  1882 29ff00             	and #$00ff
   534  1885 f064               	beq @e
   535  1887 e644               	inc t1
   536  1889 c92200             	cmp #'"'
   537  188c d009               	bne @q
   538  188e 48                 	pha
   539  188f a508               	lda d2
   540  1891 49ff00             	eor #$00ff
   541  1894 8508               	sta d2
   542  1896 68                 	pla
   543                          @q:
   544  1897 a608               	ldx d2
   545  1899 d04c               	bne @one
   546  189b c98000             	cmp #$80
   547  189e 9047               	bcc @one
   548  18a0 c9ff00             	cmp #TK_EXT
   549  18a3 d00f               	bne @kw
   550  18a5 a444               	ldy t1
   551  18a7 b728               	lda [a2],y
   552  18a9 e644               	inc t1
   553  18ab 29ff00             	and #$00ff
   554  18ae 3a                 	dec
   555  18af a2a513             	ldx #kwtab2
   556  18b2 8008               	bra @kn
   557                          @kw:
   558  18b4 8504               	sta d1
   559  18b6 297f00             	and #$007f
   560  18b9 a29a14             	ldx #kwtab
   561                          @kn:
   562  18bc 206a13             	jsr tk_nth
   563                          @kl:
   564  18bf bd0000             	lda+2 0,x
   565  18c2 e8                 	inx
   566  18c3 29ff00             	and #$00ff
   567  18c6 f004               	beq @kd
   568  18c8 e60c               	inc d3
   569  18ca 80f3               	bra @kl
   570                          @kd:
   571  18cc a504               	lda d1
   572  18ce c98e00             	cmp #TK_REM
   573  18d1 f005               	beq @raw
   574  18d3 c9ac00             	cmp #TK_APOS
   575  18d6 d0a6               	bne @l
   576                          @raw:
   577  18d8 a444               	ldy t1
   578  18da b728               	lda [a2],y
   579  18dc 29ff00             	and #$00ff
   580  18df f00a               	beq @e
   581  18e1 e644               	inc t1
   582  18e3 e60c               	inc d3
   583  18e5 80f1               	bra @raw
   584                          @one:
   585  18e7 e60c               	inc d3
   586  18e9 8093               	bra @l
   587                          @e:
   588  18eb a50c               	lda d3
   589  18ed 8500               	sta d0
   590  18ef 6402               	stz d0+2
   591  18f1 68852868852a       	+POP32 a2
   592  18f7 688520688522       	+POP32 a0
   593  18fd 68850c68850e       	+POP32 d3
   594  1903 68850868850a       	+POP32 d2
   595  1909 688504688506       	+POP32 d1
   596  190f 60                 	rts
   597                          
   598                          ; print line A0 (number, a space, the text). keeps A0
   599                          listline:
   600  1910 d422d420           	+PUSH32 a0
   601  1914 d426d424           	+PUSH32 a1
   602  1918 18                 	clc
   603  1919 a520               	lda a0
   604  191b 690600             	adc #LH
   605  191e 8524               	sta a1
   606  1920 a522               	lda a0+2
   607  1922 690000             	adc #0
   608  1925 8526               	sta a1+2
   609  1927 20ab17             	jsr tk_lnum
   610  192a 20f20e             	jsr pint
   611  192d 20010e             	jsr space
   612  1930 6404               	stz d1				; in quotes
   613                          @l:
   614  1932 20ee10             	jsr tk_g1
   615  1935 f048               	beq @e
   616  1937 c92200             	cmp #'"'
   617  193a d009               	bne @t
   618  193c 48                 	pha
   619  193d a504               	lda d1
   620  193f 49ff00             	eor #$00ff
   621  1942 8504               	sta d1
   622  1944 68                 	pla
   623                          @t:
   624  1945 a604               	ldx d1
   625  1947 d027               	bne @c
   626  1949 c98000             	cmp #$80
   627  194c 9022               	bcc @c
   628  194e c9ff00             	cmp #TK_EXT
   629  1951 d00a               	bne @k
   630  1953 20ee10             	jsr tk_g1
   631  1956 8500               	sta d0
   632  1958 208413             	jsr putkwx
   633  195b 80d5               	bra @l
   634                          @k:
   635  195d 8500               	sta d0
   636  195f 207a13             	jsr putkw
   637  1962 a500               	lda d0
   638  1964 c98e00             	cmp #TK_REM
   639  1967 f00c               	beq @raw
   640  1969 c9ac00             	cmp #TK_APOS
   641  196c f007               	beq @raw
   642  196e 80c2               	bra @l
   643                          @c:
   644  1970 208f19             	jsr tk_putc
   645  1973 80bd               	bra @l
   646                          @raw:
   647  1975 20ee10             	jsr tk_g1
   648  1978 f005               	beq @e
   649  197a 208f19             	jsr tk_putc
   650  197d 80f6               	bra @raw
   651                          @e:
   652  197f 20fc0d             	jsr crlf
   653  1982 688524688526       	+POP32 a1
   654  1988 688520688522       	+POP32 a0
   655  198e 60                 	rts
   656                          
   657                          ; print the byte in A (d0 = it)
   658                          tk_putc:
   659  198f 8500               	sta d0
   660  1991 4c5f0d             	jmp putc
   661                          
   662                          ; Ctrl-Z (the break key) waiting? Z clear (and the key taken) if so
   663                          brkkey:
   664  1994 af00fc1b           	lda IO_KEYQ_SIZE
   665  1998 29ff00             	and #$00ff
   666  199b f015               	beq @r
   667  199d e220               	+A8
   668  199f a91a               	lda #BRKKEY
   669  19a1 8f04fc1b           	sta IO_KEYQ_FIND		; anywhere in the queue
   670  19a5 c220               	+A16
   671  19a7 6402               	stz d0+2
   672  19a9 af05fc1b           	lda IO_KEYQ_FOUND
   673  19ad 29ff00             	and #$00ff
   674  19b0 8500               	sta d0
   675                          @r:
   676  19b2 60                 	rts
   677                          
   678                          st_delete:
   679  19b3 204317             	jsr range
   680  19b6 a5140516           	+TST32 d5
   681  19ba f05d               	beq @sn
   682                          @l:
   683  19bc a5188500a51a8502   	+MOV32 d6,d0
   684  19c4 200d0b             	jsr findline
   685  19c7 a720               	lda [a0]
   686  19c9 f03c               	beq @done
   687  19cb 20ab17             	jsr tk_lnum
   688  19ce a51ec506d004a51c...	+CMP32 d1,d7
   689  19d8 902d               	bcc @done
   690  19da a5048518a506851a   	+MOV32 d1,d6			; delete this one
   691  19e2 d41ad418           	+PUSH32 d6
   692  19e6 d41ed41c           	+PUSH32 d7
   693  19ea a504851ca506851e   	+MOV32 d1,d7
   694  19f2 6418641a           	+CLR32 d6
   695  19f6 20400b             	jsr edit_line
   696  19f9 68851c68851e       	+POP32 d7
   697  19ff 68851868851a       	+POP32 d6
   698  1a05 80b5               	bra @l
   699                          @done:
   700  1a07 20db0c             	jsr clear_all
   701  1a0a a04000a900009738...	+CLRD32 D_CONTPTR
   702  1a16 4c6004             	jmp ready
   703                          @sn:
   704  1a19 a900004ce31c       	+ERROR E_SN
   705                          
   706                          ; ---------------------------------------------------------------- running
   707                          
   708                          ; start the statement at A5 (or the ':' or end of line before it)
   709                          newstmt:
   710  1a1f a05407             	ldy #D_STMTSP			; (STACKTOP, or the base of an FN/PROC call)
   711  1a22 b738               	lda [a6],y
   712  1a24 1b                 	tcs
   713  1a25 209419             	jsr brkkey			; Ctrl-Z? (even behind keys typed ahead)
   714  1a28 f003               	beq @nb
   715  1a2a 4c9721             	jmp do_break
   716                          @nb:
   717  1a2d a01400b7388500c8...	+LDD32 D_VARBOT,d0		; temporaries start again (below the caller's, in a call)
   718  1a3a a05807b7388504c8...	+LDD32 D_TMPBASE,d1
   719  1a47 0504               	ora d1
   720  1a49 f014               	beq @tb
   721  1a4b a506c502d004a504...	+CMP32 d0,d1
   722  1a55 b008               	bcs @tb
   723  1a57 a5048500a5068502   	+MOV32 d1,d0
   724                          @tb:
   725  1a5f a02000a5009738c8...	+STD32 d0,D_TMPPTR
   726                          	; low on space and some of the heap is dead: compact it now, while no temporary
   727                          	; string can be pointing into it
   728  1a6c a02400b738c8c817...	+TSTD32 D_GARBAGE
   729  1a75 f023               	beq @s
   730  1a77 a01c00             	ldy #D_STRTOP
   731  1a7a 38                 	sec
   732  1a7b a500               	lda d0
   733  1a7d f738               	sbc [a6],y
   734  1a7f 8500               	sta d0
   735  1a81 c8                 	iny
   736  1a82 c8                 	iny
   737  1a83 a502               	lda d0+2
   738  1a85 f738               	sbc [a6],y
   739  1a87 8502               	sta d0+2
   740  1a89 a502c90200d005a5...	+CMPI32 $22000,d0
   741  1a95 b003               	bcs @s
   742  1a97 20b67e             	jsr gc
   743                          @s:
   744  1a9a 20cb10             	jsr tk_get5
   745  1a9d d003               	bne +
   746  1a9f 4c491c             	jmp nextline
   747  1aa2 c92000             +	cmp #' '
   748  1aa5 f0f3               	beq @s
   749  1aa7 c93a00             	cmp #':'
   750  1aaa f0ee               	beq @s
   751  1aac a02c00             	ldy #D_STMT
   752  1aaf a534               	lda a5
   753  1ab1 38                 	sec
   754  1ab2 e90100             	sbc #1
   755  1ab5 9738               	sta [a6],y
   756  1ab7 c8                 	iny
   757  1ab8 c8                 	iny
   758  1ab9 a536               	lda a5+2
   759  1abb e90000             	sbc #0
   760  1abe 9738               	sta [a6],y
   761  1ac0 a500               	lda d0
   762  1ac2 c98000             	cmp #$80
   763  1ac5 b003               	bcs +
   764  1ac7 4c701b             	jmp ns_let
   765  1aca c9e800             +	cmp #TK_MID
   766  1acd d005               	bne @nm
   767  1acf 20fd57             	jsr st_midset
   768  1ad2 807f               	bra after_stmt
   769                          @nm:
   770  1ad4 c9f900             	cmp #TK_SAVE
   771  1ad7 d006               	bne @nl
   772  1ad9 209899             	jsr st_save
   773  1adc 827400             	brl after_stmt
   774                          @nl:
   775  1adf c9fa00             	cmp #TK_LOAD
   776  1ae2 d006               	bne @nt
   777  1ae4 208ca0             	jsr st_load
   778  1ae7 826900             	brl after_stmt
   779                          @nt:
   780  1aea c9fb00             	cmp #TK_SAVETEXT
   781  1aed d006               	bne @nu
   782  1aef 20699b             	jsr st_savetext
   783  1af2 825e00             	brl after_stmt
   784                          @nu:
   785  1af5 c9fc00             	cmp #TK_LOADTEXT
   786  1af8 d006               	bne @nk
   787  1afa 20049c             	jsr st_loadtext
   788  1afd 825300             	brl after_stmt
   789                          @nk:
   790  1b00 c9fd00             	cmp #TK_EDIT
   791  1b03 d003               	bne @nb2
   792  1b05 4c829d             	jmp st_edit			; (it ends at ready)
   793                          @nb2:
   794  1b08 c9fe00             	cmp #TK_BEEP
   795  1b0b d006               	bne @ne
   796  1b0d 20f983             	jsr st_beep
   797  1b10 824000             	brl after_stmt
   798                          @ne:
   799  1b13 c9ff00             	cmp #TK_EXT
   800  1b16 d02e               	bne @nx
   801  1b18 20cb10             	jsr tk_get5			; a two byte token: TIMEGET, HELP... are statements
   802  1b1b c91600             	cmp #TX_OPEN			; the file statements: from a table
   803  1b1e 900f               	bcc @xs
   804  1b20 c92000             	cmp #TX_RMDIR+1
   805  1b23 b00a               	bcs @xs				; (SLEEP: from the table)
   806  1b25 e91500             	sbc #TX_OPEN-1			; (carry clear)
   807  1b28 0a                 	asl
   808  1b29 aa                 	tax
   809  1b2a fcb38e             	jsr (fsttab,x)
   810  1b2d 8024               	bra after_stmt
   811                          @xs:
   812  1b2f a20000             	ldx #0
   813                          @xl:
   814  1b32 bd991b             	lda tk_xst,x
   815  1b35 f033               	beq ns_sn
   816  1b37 c500               	cmp d0
   817  1b39 f006               	beq @xf
   818  1b3b e8                 	inx
   819  1b3c e8                 	inx
   820  1b3d e8                 	inx
   821  1b3e e8                 	inx
   822  1b3f 80f1               	bra @xl
   823                          @xf:
   824  1b41 fc9b1b             	jsr (tk_xst+2,x)
   825  1b44 800d               	bra after_stmt
   826                          @nx:
   827  1b46 c9c100             	cmp #TK_LASTST+1
   828  1b49 b01f               	bcs ns_sn
   829  1b4b 297f00             	and #$007f
   830  1b4e 0a                 	asl
   831  1b4f aa                 	tax
   832  1b50 fcc71b             	jsr (stmttab,x)
   833                          after_stmt:
   834  1b53 20b60f             	jsr peek
   835  1b56 f00f               	beq @ns
   836  1b58 a500               	lda d0
   837  1b5a 29ff00             	and #$00ff
   838  1b5d c93a00             	cmp #':'
   839  1b60 f005               	beq @ns
   840  1b62 c9a200             	cmp #TK_ELSE
   841  1b65 d003               	bne ns_sn
   842                          @ns:
   843  1b67 4c1f1a             	jmp newstmt
   844                          ns_sn:
   845  1b6a a900004ce31c       	+ERROR E_SN
   846                          ns_let:
   847  1b70 a500               	lda d0
   848  1b72 c92a00             	cmp #'*'			; *label: nothing to do
   849  1b75 d010               	bne @nl
   850                          @lb:
   851  1b77 20d910             	jsr tk_peek5
   852  1b7a 201610             	jsr islabel
   853  1b7d b0d4               	bcs after_stmt
   854  1b7f e634d002e636       	+INC32 a5
   855  1b85 80f0               	bra @lb
   856                          @nl:
   857  1b87 a534d002c636c634   	+DEC32 a5
   858  1b8f 20e20f             	jsr isalpha
   859  1b92 b0d6               	bcs ns_sn
   860  1b94 20832e             	jsr st_let
   861  1b97 80ba               	bra after_stmt
   862                          
   863                          ; the two byte statements: TX_ number, routine
   864                          tk_xst:
   865  1b99 0c00b3a20d00926b...	!word TX_HELP,st_help,TX_PACK,st_pack,TX_UNPACK,st_unpack
   866  1ba5 0f00e94a1000ef4a...	!word TX_GRADRECT,st_gradrect,TX_GRADCIRCLE,st_gradcircle,TX_DITHER,st_dither
   867  1bb1 1200ae7214004b67...	!word TX_DRAWTEXT,st_drawtext,TX_MLIST,st_mlist,TX_INGEST,st_ingest
   868  1bbd 010098832000a183...	!word TX_TIMEGET,st_timeget,TX_SLEEP,st_sleep,0
   869                          
   870                          stmttab:
   871  1bc7 be23492b892c8924...	!word st_end,st_for,st_next,st_data,st_input,st_dim,st_read,st_let
   872  1bd7 2d26f32588277f33...	!word st_goto,st_run,st_if,st_restore,st_gosub,st_return,st_rem,st_stop
   873  1be7 da26ce25a32e2924...	!word st_on,st_poke,st_print,st_cont,st_list,st_clear,st_new,st_cls
   874  1bf7 042576251c299929...	!word st_locate,st_color,st_while,st_wend,st_repeat,st_until,st_switch,st_case
   875  1c07 212b1b2931281b29...	!word st_case,st_endsw,st_else,st_endif,st_call,st_monitor,st_monitor,st_delete
   876  1c17 ba24a124ae241a32...	!word st_randomize,st_tron,st_troff,st_line,st_rem,st_lomem,st_himem
   877  1c25 ea4206438c430e47...	!word st_gr,st_text,st_grcls,st_plot,st_grcolor,st_rect,st_circle,st_fillrect,st_fillcircle
   878  1c37 285048579960fd59...	!word st_def,st_swap,st_renum,st_resume,st_error,st_elseif,st_labels,st_arrays,st_proc
   879                          
   880                          ; the end of a line: go on to the next one
   881                          nextline:
   882  1c49 a02800b7388520c8...	+LDD32 D_CURLIN,a0
   883  1c56 20ab17             	jsr tk_lnum
   884  1c59 f01f               	beq @direct
   885  1c5b 20c217             	jsr tk_nxl
   886  1c5e f006               	beq @end
   887  1c60 207d1c             	jsr enterline
   888  1c63 4c1f1a             	jmp newstmt
   889                          @end:
   890  1c66 a06007b738c8c817...	+TSTD32 D_CALLFR		; the end of the program in an FN/PROC body
   891  1c6f f006               	beq @pend
   892  1c71 a91b004ce31c       	+ERROR E_DF
   893                          @pend:
   894  1c77 206391             	jsr closeall			; the program ended: as END
   895                          @direct:
   896  1c7a 4c6004             	jmp ready
   897                          
   898                          ; make A0 the current line, A5 its start
   899                          enterline:
   900  1c7d a02800a5209738c8...	+STD32 a0,D_CURLIN
   901  1c8a 18                 	clc
   902  1c8b a520               	lda a0
   903  1c8d 690600             	adc #LH
   904  1c90 8534               	sta a5
   905  1c92 a522               	lda a0+2
   906  1c94 690000             	adc #0
   907  1c97 8536               	sta a5+2
   908  1c99 a05800e220a90097...	+CLRDB D_SLIF
   909  1ca4 a05900b73829ff00   	+LDDB D_TRACE
   910  1cac f01f               	beq @r
   911  1cae a95b00             	lda #'['
   912  1cb1 208f19             	jsr tk_putc
   913  1cb4 20ab17             	jsr tk_lnum
   914  1cb7 20f20e             	jsr pint
   915  1cba a95d00             	lda #']'
   916  1cbd 208f19             	jsr tk_putc
   917  1cc0 a02800b7388520c8...	+LDD32 D_CURLIN,a0
   918                          @r:
   919  1ccd 60                 	rts
   920                          
   921                          ; go to line D0
   922                          goline:
   923  1cce 200d0b             	jsr findline
   924  1cd1 a5040506           	+TST32 d1
   925  1cd5 f006               	beq @us
   926  1cd7 207d1c             	jsr enterline
   927  1cda 4c1f1a             	jmp newstmt
   928                          @us:
   929  1cdd a902004ce31c       	+ERROR E_US
   930                          
   931                          ; ---------------------------------------------------------------- errors and break
   932                          
   933                          ; error A (16 bits)
   934                          error:
   935  1ce3 a2ffdf             	ldx #STACKTOP
   936  1ce6 9a                 	txs
   937  1ce7 48                 	pha
   938  1ce8 206ea0             	jsr lsabort			; (LOADTEXT's file, if it was reading one)
   939  1ceb a0fa07b738c8c817...	+TSTD32 D_EDP
   940  1cf4 f004               	beq +
   941  1cf6 68                 	pla
   942  1cf7 4cf29f             	jmp ederr			; EDIT taking in its text: on to the next line
   943  1cfa 68                 +	pla
   944  1cfb 48                 	pha				; the error
   945  1cfc a06007b738c8c817...	+TSTD32 D_CALLFR		; inside an FN/PROC body: not trapped
   946  1d05 48                 	pha
   947  1d06 204c05             	jsr toplevel
   948  1d09 68                 	pla
   949  1d0a 8508               	sta d2
   950  1d0c 68                 	pla
   951  1d0d 8500               	sta d0
   952  1d0f 6402               	stz d0+2
   953  1d11 c91700             	cmp #E_UP
   954  1d14 f013               	beq @num
   955  1d16 aa                 	tax
   956  1d17 bd6a21             	lda gwnum,x
   957  1d1a 29ff00             	and #$00ff
   958  1d1d a02407             	ldy #D_ERRNUM
   959  1d20 9738               	sta [a6],y
   960  1d22 c8                 	iny
   961  1d23 c8                 	iny
   962  1d24 a90000             	lda #0
   963  1d27 9738               	sta [a6],y
   964                          @num:
   965  1d29 a500               	lda d0
   966  1d2b a02c079738         	+STD D_ERRCODE
   967  1d30 a02800b7388520c8...	+LDD32 D_CURLIN,a0
   968  1d3d 20ab17             	jsr tk_lnum
   969  1d40 08                 	php
   970  1d41 a02807a5049738c8...	+STD32 d1,D_ERRLINE
   971  1d4e 28                 	plp
   972  1d4f d00e               	bne @p
   973  1d51 a02807a900009738...	+CLRD32 D_ERRLINE
   974  1d5d 806f               	bra @show			; direct commands aren't trapped
   975                          @p:
   976  1d5f a508               	lda d2
   977  1d61 d06b               	bne @show
   978  1d63 a02e07b73829ff00   	+LDDB D_ONERRF
   979  1d6b f061               	beq @show
   980  1d6d a02f07b73829ff00   	+LDDB D_INERR
   981  1d75 d057               	bne @show			; an error in the handler stops the program
   982  1d77 a00c07a5209738c8...	+STD32 a0,D_ERRLIN
   983  1d84 a02c00b7388540c8...	+LDD32 D_STMT,t0
   984  1d91 a01007a5409738c8...	+STD32 t0,D_ERRSTMT
   985  1d9e a500               	lda d0
   986  1da0 851c               	sta d7
   987  1da2 a00807b7388500c8...	+LDD32 D_ONERR,d0
   988  1daf 200d0b             	jsr findline
   989  1db2 a5040506           	+TST32 d1
   990  1db6 f012               	beq @nh
   991  1db8 a9ff00             	lda #$ff
   992  1dbb a02f07e2209738c2...	+STDB D_INERR
   993  1dc4 207d1c             	jsr enterline
   994  1dc7 4c1f1a             	jmp newstmt
   995                          @nh:
   996  1dca a51c               	lda d7
   997  1dcc 8500               	sta d0
   998                          @show:
   999  1dce a02f07e220a90097...	+CLRDB D_INERR
  1000  1dd9 a02c07b738         	+LDD D_ERRCODE			; (d0 was changed by tk_lnum)
  1001  1dde 48                 	pha
  1002  1ddf 20d442             	jsr textback
  1003  1de2 200f0e             	jsr col0
  1004  1de5 a93f00             	lda #'?'
  1005  1de8 208f19             	jsr tk_putc
  1006  1deb 68                 	pla
  1007  1dec a26c1e             	ldx #errmsgs
  1008  1def 208d13             	jsr tk_putn
  1009  1df2 a02c07b738         	+LDD D_ERRCODE
  1010  1df7 c91700             	cmp #E_UP
  1011  1dfa d017               	bne @e
  1012  1dfc 64006402           	+CLR32 d0
  1013  1e00 a02407b7388504c8...	+LDD32 D_ERRNUM,d1
  1014  1e0d 20010e             	jsr space
  1015  1e10 20f20e             	jsr pint
  1016                          @e:
  1017  1e13 20190e             	jsr pstr
  1018  1e16 206572726f7200     	!tx " error",0
  1019                          ; " in <line>", a new line, no CONT, the control stack empty, and back to Ready
  1020                          tk_stop:
  1021  1e1d 204e1e             	jsr inline
  1022  1e20 20fc0d             	jsr crlf
  1023  1e23 a04000a900009738...	+CLRD32 D_CONTPTR
  1024  1e2f 18a5386900288540...	+LEAD D_CSTTOP,t0
  1025  1e3e a03000a5409738c8...	+STD32 t0,D_CSP
  1026  1e4b 4c6004             	jmp ready
  1027                          
  1028                          ; print " in <line>" unless it was a direct command
  1029                          inline:
  1030  1e4e a02800b7388520c8...	+LDD32 D_CURLIN,a0
  1031  1e5b 20ab17             	jsr tk_lnum
  1032  1e5e f00b               	beq @r
  1033  1e60 20190e             	jsr pstr
  1034  1e63 20696e2000         	!tx " in ",0
  1035  1e68 4cf20e             	jmp pint
  1036                          @r:
  1037  1e6b 60                 	rts
  1038                          
  1039                          errmsgs:
  1040  1e6c 53796e746178004f...	!tx "Syntax",0,"Out of memory",0,"Undefined line",0,"Type mismatch",0
  1041  1e9e 4f766572666c6f77...	!tx "Overflow",0,"Division by zero",0,"Illegal function call",0
  1042  1ece 4e45585420776974...	!tx "NEXT without FOR",0,"RETURN without GOSUB",0,"Out of DATA",0
  1043  1f00 4261642073756273...	!tx "Bad subscript",0,"Redimensioned array",0,"String too long",0
  1044  1f32 43616e277420636f...	!tx "Can't continue",0,"Formula too complex",0,"WEND without WHILE",0
  1045  1f68 554e54494c207769...	!tx "UNTIL without REPEAT",0,"WHILE without WEND",0,"IF without ENDIF",0
  1046  1fa1 5357495443482077...	!tx "SWITCH without ENDSWITCH",0,"Line too long",0,"Undefined function",0
  1047  1fdb 524553554d452077...	!tx "RESUME without",0,"Unprintable",0,"Illegal direct",0,"Undefined label",0,"Array not dimensioned",0
  1048  202b 4445462077697468...	!tx "DEF without END",0,"END FN without RETURN",0,"END PROC without PROC",0
  1049  2067 4e6f742061207061...	!tx "Not a packed program",0,"Packed by another BASIC version",0
  1050  209c 4261642066696c65...	!tx "Bad file number",0,"File not found",0,"Bad file mode",0,"File already open",0
  1051  20db 4465766963652049...	!tx "Device I/O error",0,"File already exists",0,"Disk full",0,"Input past end",0
  1052  2119 4261642066696c65...	!tx "Bad file name",0,"Too many files",0,"Device unavailable",0,"Permission denied",0
  1053  215b 50617468206e6f74...	!tx "Path not found",0
  1054                          
  1055                          ; the error numbers ERR gives (the GW-BASIC numbers where there is one), by error
  1056                          gwnum:
  1057  216a 0207080d060b0501...	!byte 2,7,8,13,6,11,5,1,3,4,9,10,15,17,16,30,31,29,32,33,23,18,20,0,12,8,35,36,37,38
  1058  2188 2728               	!byte 39,40
  1059  218a 34353637393a3d3e...	!byte 52,53,54,55,57,58,61,62,64,67,68,70,76
  1060                          
  1061                          ; Ctrl-Z: stop, remembering where for CONT
  1062                          do_break:
  1063  2197 20d442             	jsr textback
  1064  219a 200f0e             	jsr col0
  1065  219d a06007b738c8c817...	+TSTD32 D_CALLFR
  1066  21a6 f009               	beq @top
  1067  21a8 204c05             	jsr toplevel			; stopped inside an FN/PROC: no CONT
  1068  21ab 20f521             	jsr tk_break
  1069  21ae 4c1d1e             	jmp tk_stop
  1070                          @top:
  1071  21b1 a04000a5349738c8...	+STD32 a5,D_CONTPTR
  1072  21be a02800b7388520c8...	+LDD32 D_CURLIN,a0
  1073  21cb a03c00a5209738c8...	+STD32 a0,D_CONTLIN
  1074  21d8 20ab17             	jsr tk_lnum
  1075  21db d00c               	bne @p
  1076  21dd a04000a900009738...	+CLRD32 D_CONTPTR		; can't continue a direct command
  1077                          @p:
  1078  21e9 20f521             	jsr tk_break
  1079  21ec 204e1e             	jsr inline
  1080  21ef 20fc0d             	jsr crlf
  1081  21f2 4c6004             	jmp ready
  1082                          
  1083                          tk_break:
  1084  21f5 20190e             	jsr pstr
  1085  21f8 427265616b00       	!tx "Break",0
  1086  21fe 60                 	rts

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
    12  21ff 20b60f             	jsr peek
    13  2202 a500               	lda d0
    14  2204 29ff00             	and #$00ff
    15  2207 60                 	rts
    16                          
    17                          ; A = the byte at A0, A0 + 1, Z set if it's 0
    18                          fl_getb:
    19  2208 a720               	lda [a0]
    20  220a e620d002e622       	+INC32 a0
    21  2210 29ff00             	and #$00ff
    22  2213 60                 	rts
    23                          
    24                          ; A0 to the next token outside strings: A = it, carry clear. carry set at the end of the
    25                          ; line, or at REM or '
    26                          fl_tok:
    27  2214 200822             	jsr fl_getb
    28  2217 f01d               	beq @no
    29  2219 c92200             	cmp #34
    30  221c d00c               	bne @t
    31                          @q:
    32  221e 200822             	jsr fl_getb
    33  2221 f013               	beq @no
    34  2223 c92200             	cmp #34
    35  2226 d0f6               	bne @q
    36  2228 80ea               	bra fl_tok
    37                          @t:
    38  222a c98e00             	cmp #TK_REM
    39  222d f007               	beq @no
    40  222f c9ac00             	cmp #TK_APOS
    41  2232 f002               	beq @no
    42  2234 18                 	clc
    43  2235 60                 	rts
    44                          @no:
    45  2236 38                 	sec
    46  2237 60                 	rts
    47                          
    48                          ; t0 = the long at [A0],Y
    49                          fl_ld0:
    50  2238 b720               	lda [a0],y
    51  223a 8540               	sta t0
    52  223c c8                 	iny
    53  223d c8                 	iny
    54  223e b720               	lda [a0],y
    55  2240 8542               	sta t0+2
    56  2242 60                 	rts
    57                          
    58                          ; the long at [A0],Y = t0
    59                          fl_st0:
    60  2243 a540               	lda t0
    61  2245 9720               	sta [a0],y
    62  2247 c8                 	iny
    63  2248 c8                 	iny
    64  2249 a542               	lda t0+2
    65  224b 9720               	sta [a0],y
    66  224d 60                 	rts
    67                          
    68                          ; the long at [A2],Y to the pseudo register at X (a direct page address). Y + 4
    69                          fl_ldl:
    70  224e b728               	lda [a2],y
    71  2250 9500               	sta 0,x
    72  2252 c8                 	iny
    73  2253 c8                 	iny
    74  2254 b728               	lda [a2],y
    75  2256 9502               	sta 2,x
    76  2258 c8                 	iny
    77  2259 c8                 	iny
    78  225a 60                 	rts
    79                          
    80                          ; copy 16 bytes (fl_cpv) or A words (fl_cpn) in the block: from D_x (X) to D_y (Y)
    81                          fl_cpv:
    82  225b a90800             	lda #8
    83                          fl_cpn:
    84  225e 8540               	sta t0
    85                          @l:
    86  2260 5a                 	phy
    87  2261 9b                 	txy
    88  2262 b738               	lda [a6],y
    89  2264 7a                 	ply
    90  2265 9738               	sta [a6],y
    91  2267 e8                 	inx
    92  2268 e8                 	inx
    93  2269 c8                 	iny
    94  226a c8                 	iny
    95  226b c640               	dec t0
    96  226d d0f1               	bne @l
    97  226f 60                 	rts
    98                          
    99                          ; A = the type of the innermost multi-line FN/PROC call (FN_TYPE), 0 if none. -> A0 frame
   100                          fl_calltype:
   101  2270 a06007b7388520c8...	+LDD32 D_CALLFR, a0
   102  227d 0520               	ora a0
   103  227f f005               	beq @r
   104  2281 a0d001             	ldy #FN_TYPE
   105  2284 b720               	lda [a0],y
   106                          @r:
   107  2286 60                 	rts
   108                          
   109                          ; A0 = D_CSP, A1 = the top of the control stack
   110                          fl_csp:
   111  2287 a03000b7388520c8...	+LDD32 D_CSP, a0
   112  2294 18a5386900288524...	+LEAD D_CSTTOP, a1
   113  22a3 60                 	rts
   114                          
   115                          ; A = the type of the frame on top of the control stack (A0), 0 (Z set) if it's empty
   116                          fl_toptype:
   117  22a4 208722             	jsr fl_csp
   118                          ; A = the type of the frame at A0, 0 (Z set) if A0 is at the top (A1)
   119                          fl_type:
   120  22a7 a522c526d004a520...	+CMP32 a1, a0
   121  22b1 b003               	bcs @e
   122  22b3 a720               	lda [a0]			; FR_TYPE
   123  22b5 60                 	rts
   124                          @e:
   125  22b6 a90000             	lda #0
   126  22b9 60                 	rts
   127                          
   128                          ; A0 to the next frame
   129                          fl_skip:
   130  22ba 18a5206934008520...	+ADDI32 FRAME, a0
   131  22c9 60                 	rts
   132                          
   133                          ; drop the frame at A0 and everything above it: D_CSP = A0 + FRAME
   134                          fl_pop:
   135  22ca 20ba22             	jsr fl_skip
   136  22cd a03000a5209738c8...	+STD32 a0, D_CSP
   137  22da 60                 	rts
   138                          
   139                          ; the frame at A0 -> D_CURLIN, A5, D_SLIF
   140                          fl_resume:
   141  22db a00800             	ldy #FR_LINE
   142  22de 203822             	jsr fl_ld0
   143  22e1 a02800a5409738c8...	+STD32 t0, D_CURLIN
   144  22ee a00c00             	ldy #FR_TEXT
   145  22f1 b720               	lda [a0],y
   146  22f3 8534               	sta a5
   147  22f5 c8                 	iny
   148  22f6 c8                 	iny
   149  22f7 b720               	lda [a0],y
   150  22f9 8536               	sta a5+2
   151  22fb a03000             	ldy #FR_SLIF
   152  22fe b720               	lda [a0],y
   153  2300 a05800e2209738c2...	+STDB D_SLIF
   154  2309 60                 	rts
   155                          
   156                          ; push a frame of type A that comes back to A5 in this line -> A0
   157                          fl_pushf:
   158  230a 48                 	pha
   159  230b 204c26             	jsr pushframe
   160  230e 68                 	pla
   161  230f 8720               	sta [a0]			; FR_TYPE
   162  2311 a02800b7388540c8...	+LDD32 D_CURLIN, t0
   163  231e a00800             	ldy #FR_LINE
   164  2321 204322             	jsr fl_st0
   165  2324 a5348540a5368542   	+MOV32 a5, t0
   166  232c a00c00             	ldy #FR_TEXT
   167  232f 204322             	jsr fl_st0
   168  2332 a05800b73829ff00   	+LDDB D_SLIF
   169  233a a03000             	ldy #FR_SLIF
   170  233d e220               	+A8
   171  233f 9720               	sta [a0],y
   172  2341 c220               	+A16
   173  2343 60                 	rts
   174                          
   175                          ; Z set if FR_VAR of the frame at A0 is D7
   176                          fl_isvar:
   177  2344 a00400             	ldy #FR_VAR
   178  2347 b720               	lda [a0],y
   179  2349 c51c               	cmp d7
   180  234b d006               	bne @r
   181  234d c8                 	iny
   182  234e c8                 	iny
   183  234f b720               	lda [a0],y
   184  2351 c51e               	cmp d7+2
   185                          @r:
   186  2353 60                 	rts
   187                          
   188                          ; start scanning statements: A0 = A5, A1 = D_CURLIN, D5 = 0 (nesting), past this statement
   189                          fl_scan0:
   190  2354 a5348520a5368522   	+MOV32 a5, a0
   191  235c a02800b7388524c8...	+LDD32 D_CURLIN, a1
   192  2369 6414               	stz d5
   193  236b 6416               	stz d5+2
   194  236d 4c2710             	jmp skipstmt
   195                          
   196                          ; the next statement (nextstmt), then its first byte (peeka0): A = it, carry clear.
   197                          ; carry set at the end of the program
   198                          fl_nextpk:
   199  2370 207910             	jsr nextstmt
   200  2373 300a               	bmi @e
   201  2375 20b610             	jsr peeka0
   202  2378 a500               	lda d0
   203  237a 29ff00             	and #$00ff
   204  237d 18                 	clc
   205  237e 60                 	rts
   206                          @e:
   207  237f 38                 	sec
   208  2380 60                 	rts
   209                          
   210                          ; carry on at A0 + 1 in line A1 (past the keyword found): after_stmt
   211                          fl_past:
   212  2381 e620d002e622       	+INC32 a0
   213  2387 208d23             	jsr fl_go
   214  238a 4c531b             	jmp after_stmt
   215                          
   216                          ; A5 = A0, D_CURLIN = A1, not in a one line IF
   217                          fl_go:
   218  238d a5208534a5228536   	+MOV32 a0, a5
   219  2395 a02800a5249738c8...	+STD32 a1, D_CURLIN
   220  23a2 a05800e220a90097...	+CLRDB D_SLIF
   221  23ad 60                 	rts
   222                          
   223                          ; RUN: clear everything, no CONT
   224                          fl_clr:
   225  23ae 20db0c             	jsr clear_all
   226  23b1 a04000a900009738...	+CLRD32 D_CONTPTR
   227  23bd 60                 	rts
   228                          
   229                          ; ---------------------------------------------------------------- simple statements
   230                          
   231                          st_end:
   232  23be 20ff21             	jsr fl_peek
   233  23c1 c9c000             	cmp #TK_PROC
   234  23c4 f017               	beq @proc
   235  23c6 c9cc00             	cmp #TK_FN
   236  23c9 f026               	beq @fn
   237  23cb a04000a900009738...	+CLRD32 D_CONTPTR
   238  23d7 206391             	jsr closeall
   239  23da 4c6004             	jmp ready
   240                          @proc:
   241  23dd e634d002e636       	+INC32 a5
   242  23e3 207022             	jsr fl_calltype
   243  23e6 c90200             	cmp #2
   244  23e9 f00c               	beq endcall
   245  23eb a91d004ce31c       	+ERROR E_EP
   246                          @fn:
   247  23f1 a91c004ce31c       	+ERROR E_EF			; an FN has to end with RETURN value
   248                          
   249                          ; the end of a multi-line FN/PROC: drop its control stack, back to ucall
   250                          endcall:
   251  23f7 208722             	jsr fl_csp
   252                          @l:
   253  23fa 20a722             	jsr fl_type
   254  23fd f017               	beq @r
   255  23ff c90500             	cmp #F_CALL
   256  2402 08                 	php
   257  2403 20ba22             	jsr fl_skip
   258  2406 28                 	plp
   259  2407 d0f1               	bne @l
   260  2409 a03000a5209738c8...	+STD32 a0, D_CSP
   261                          @r:
   262  2416 a05407             	ldy #D_STMTSP
   263  2419 b738               	lda [a6],y
   264  241b 1b                 	tcs
   265  241c 60                 	rts
   266                          
   267                          st_stop:
   268  241d 4c9721             	jmp do_break
   269                          
   270                          st_new:
   271  2420 20bb0c             	jsr do_new
   272  2423 4c6004             	jmp ready
   273                          
   274                          st_clear:
   275  2426 4cdb0c             	jmp clear_all
   276                          
   277                          st_cont:
   278  2429 a04000b7388540c8...	+LDD32 D_CONTPTR, t0
   279  2436 0540               	ora t0
   280  2438 f03c               	beq @cn
   281  243a a5408534a5428536   	+MOV32 t0, a5
   282  2442 a04000a900009738...	+CLRD32 D_CONTPTR
   283  244e a03c00b7388540c8...	+LDD32 D_CONTLIN, t0
   284  245b a02800a5409738c8...	+STD32 t0, D_CURLIN
   285  2468 a05800e220a90097...	+CLRDB D_SLIF
   286  2473 4c1f1a             	jmp newstmt
   287                          @cn:
   288  2476 a90d004ce31c       	+ERROR E_CN
   289                          
   290                          st_rem:
   291  247c a5348520a5368522   	+MOV32 a5, a0
   292  2484 206910             	jsr skipeol
   293  2487 800b               	bra fl_seta5
   294                          
   295                          st_data:
   296  2489 a5348520a5368522   	+MOV32 a5, a0
   297  2491 202710             	jsr skipstmt
   298                          fl_seta5:
   299  2494 a5208534a5228536   	+MOV32 a0, a5
   300  249c 60                 	rts
   301                          
   302                          st_monitor:
   303  249d 5c03001c           	jml $1c0003
   304                          
   305                          st_tron:
   306  24a1 a9ff00             	lda #$ff
   307  24a4 a05900e2209738c2...	+STDB D_TRACE
   308  24ad 60                 	rts
   309                          st_troff:
   310  24ae a05900e220a90097...	+CLRDB D_TRACE
   311  24b9 60                 	rts
   312                          
   313                          st_randomize:
   314  24ba 20ff21             	jsr fl_peek			; the random numbers come from the machine: nothing to seed
   315  24bd f008               	beq @r
   316  24bf c93a00             	cmp #':'
   317  24c2 f003               	beq @r
   318  24c4 4c153c             	jmp eval
   319                          @r:
   320  24c7 60                 	rts
   321                          
   322                          st_cls:
   323  24c8 e220               	+A8
   324  24ca a920               	lda #' '
   325  24cc 8f12fc1b           	sta IO_CON_CHAROUT
   326  24d0 a500               	lda d0
   327  24d2 8f10fc1b           	sta IO_CON_CLS
   328  24d6 a900               	lda #0
   329  24d8 8f14fc1b           	sta IO_CON_CURSORH
   330  24dc 8f15fc1b           	sta IO_CON_CURSORV
   331  24e0 c220               	+A16
   332  24e2 60                 	rts
   333                          
   334                          ; D0 = 1, D1 = 2: gargs
   335                          fl_g12:
   336  24e3 a90100             	lda #1
   337  24e6 8500               	sta d0
   338  24e8 6402               	stz d0+2
   339  24ea 1a                 	inc
   340  24eb 8504               	sta d1
   341  24ed 6406               	stz d1+2
   342  24ef 4c1f42             	jmp gargs
   343                          
   344                          ; D1 must be below 16
   345                          fl_lt16:
   346  24f2 a506               	lda d1+2
   347  24f4 d008               	bne fl_fc
   348  24f6 a504               	lda d1
   349  24f8 c91000             	cmp #16
   350  24fb b001               	bcs fl_fc
   351  24fd 60                 	rts
   352                          
   353                          fl_fc:
   354  24fe a906004ce31c       	+ERROR E_FC
   355                          
   356                          ; LOCATE(column, row) or LOCATE(row): move the text cursor (0 based)
   357                          st_locate:
   358  2504 20e324             	jsr fl_g12
   359  2507 a0c001b738850cc8...	+LDD32 D_GARG, d3		; column
   360  2514 a0c401b7388508c8...	+LDD32 D_GARG+4, d2		; row
   361  2521 a0e001b738         	+LDD D_GCNT
   362  2526 c90100             	cmp #1
   363  2529 d00c               	bne @chk
   364  252b a50c8508a50e850a   	+MOV32 d3, d2			; just a row: column 0
   365  2533 640c640e           	+CLR32 d3
   366                          @chk:
   367  2537 a25000             	ldx #80
   368  253a a02200             	ldy #34
   369  253d e220               	+A8
   370  253f af20fc1b           	lda IO_VIDMODE
   371  2543 c909               	cmp #9
   372  2545 c220               	+A16
   373  2547 f006               	beq @s
   374  2549 a22800             	ldx #40
   375  254c a01100             	ldy #17
   376                          @s:
   377  254f 8640               	stx t0
   378  2551 8444               	sty t1
   379  2553 a50e               	lda d3+2
   380  2555 050a               	ora d2+2
   381  2557 d0a5               	bne fl_fc
   382  2559 a50c               	lda d3
   383  255b c540               	cmp t0
   384  255d b09f               	bcs fl_fc
   385  255f a508               	lda d2
   386  2561 c544               	cmp t1
   387  2563 b099               	bcs fl_fc
   388  2565 e220               	+A8
   389  2567 a50c               	lda d3
   390  2569 8f14fc1b           	sta IO_CON_CURSORH
   391  256d a508               	lda d2
   392  256f 8f15fc1b           	sta IO_CON_CURSORV
   393  2573 c220               	+A16
   394  2575 60                 	rts
   395                          
   396                          ; COLOR(foreground [, background]): text colors, 0-15
   397                          st_color:
   398  2576 20e324             	jsr fl_g12
   399  2579 a0c001b7388504c8...	+LDD32 D_GARG, d1
   400  2586 20f224             	jsr fl_lt16
   401  2589 e220               	+A8
   402  258b af11fc1b           	lda IO_CON_COLOR
   403  258f c220               	+A16
   404  2591 29f000             	and #$f0
   405  2594 0504               	ora d1
   406  2596 8508               	sta d2
   407  2598 a0e001b738         	+LDD D_GCNT
   408  259d c90200             	cmp #2
   409  25a0 d021               	bne @set
   410  25a2 a0c401b7388504c8...	+LDD32 D_GARG+4, d1
   411  25af 20f224             	jsr fl_lt16
   412  25b2 a504               	lda d1
   413  25b4 0a                 	asl
   414  25b5 0a                 	asl
   415  25b6 0a                 	asl
   416  25b7 0a                 	asl
   417  25b8 8540               	sta t0
   418  25ba a508               	lda d2
   419  25bc 290f00             	and #$0f
   420  25bf 0540               	ora t0
   421  25c1 8508               	sta d2
   422                          @set:
   423  25c3 e220               	+A8
   424  25c5 a508               	lda d2
   425  25c7 8f11fc1b           	sta IO_CON_COLOR
   426  25cb c220               	+A16
   427  25cd 60                 	rts
   428                          
   429                          ; POKE address, byte
   430                          st_poke:
   431  25ce 206080             	jsr evaladdr
   432  25d1 d406d404           	+PUSH32 d1
   433  25d5 a92c00850020c70f   	+EXPECT ','
   434  25dd 206a80             	jsr evalbyte
   435  25e0 688520688522       	+POP32 a0
   436  25e6 e220               	+A8
   437  25e8 a504               	lda d1
   438  25ea 8720               	sta [a0]
   439  25ec c220               	+A16
   440  25ee 60                 	rts
   441                          
   442                          ; CALL address [, D0 [, D1 ...]]
   443                          st_call:
   444  25ef 200d89             	jsr docall
   445  25f2 60                 	rts
   446                          
   447                          ; ---------------------------------------------------------------- RUN, GOTO, GOSUB, ON
   448                          
   449                          st_run:
   450  25f3 20ff21             	jsr fl_peek
   451  25f6 200a10             	jsr isjump
   452  25f9 b013               	bcs @top
   453  25fb 20fd05             	jsr jumpline
   454  25fe d402d400           	+PUSH32 d0
   455  2602 20ae23             	jsr fl_clr
   456  2605 688500688502       	+POP32 d0
   457  260b 4cce1c             	jmp goline
   458                          @top:
   459  260e 20ae23             	jsr fl_clr
   460  2611 18a5386900408520...	+LEAD D_SIZE, a0
   461  2620 a720               	lda [a0]
   462  2622 f006               	beq @r
   463  2624 207d1c             	jsr enterline
   464  2627 4c1f1a             	jmp newstmt
   465                          @r:
   466  262a 4c6004             	jmp ready
   467                          
   468                          st_goto:
   469  262d 20fd05             	jsr jumpline
   470  2630 4cce1c             	jmp goline
   471                          
   472                          st_gosub:
   473  2633 20fd05             	jsr jumpline
   474  2636 d402d400           	+PUSH32 d0
   475  263a 204626             	jsr gosubframe
   476  263d 688500688502       	+POP32 d0
   477  2643 4cce1c             	jmp goline
   478                          
   479                          ; push a GOSUB frame returning to A5
   480                          gosubframe:
   481  2646 a90200             	lda #F_GOSUB
   482  2649 4c0a23             	jmp fl_pushf
   483                          
   484                          ; make room for a frame on the control stack -> A0
   485                          pushframe:
   486  264c a03000b7388520c8...	+LDD32 D_CSP, a0
   487  2659 38a520e934008520...	+SUBI32 FRAME, a0
   488  2668 18a5386900088524...	+LEAD D_CSTBOT, a1
   489  2677 a522c526d004a520...	+CMP32 a1, a0
   490  2681 900e               	bcc @om
   491  2683 a03000a5209738c8...	+STD32 a0, D_CSP
   492  2690 60                 	rts
   493                          @om:
   494  2691 a901004ce31c       	+ERROR E_OM
   495                          
   496                          st_return:
   497  2697 20ff21             	jsr fl_peek			; RETURN value: the end of an FN
   498  269a f018               	beq @g
   499  269c c93a00             	cmp #':'
   500  269f f013               	beq @g
   501  26a1 c9a200             	cmp #TK_ELSE
   502  26a4 f00e               	beq @g
   503  26a6 207022             	jsr fl_calltype
   504  26a9 c90100             	cmp #1
   505  26ac d026               	bne @rg
   506  26ae 20153c             	jsr eval
   507  26b1 4cf723             	jmp endcall
   508                          @g:
   509  26b4 208722             	jsr fl_csp
   510                          @l:
   511  26b7 20a722             	jsr fl_type
   512  26ba f018               	beq @rg
   513  26bc c90200             	cmp #F_GOSUB
   514  26bf f00a               	beq @f
   515  26c1 c90500             	cmp #F_CALL
   516  26c4 f00e               	beq @rg
   517  26c6 20ba22             	jsr fl_skip
   518  26c9 80ec               	bra @l
   519                          @f:
   520  26cb 20db22             	jsr fl_resume
   521  26ce 20ca22             	jsr fl_pop
   522  26d1 4c531b             	jmp after_stmt
   523                          @rg:
   524  26d4 a908004ce31c       	+ERROR E_RG
   525                          
   526                          ; ON expr GOTO/GOSUB line, line, ...
   527                          st_on:
   528  26da 20ff21             	jsr fl_peek
   529  26dd c9bc00             	cmp #TK_ERROR
   530  26e0 f01e               	beq @oe
   531  26e2 c9f300             	cmp #TK_ERR			; ON ERR GOTO line: the same as ON ERROR GOTO (ON (ERR)
   532  26e5 d01c               	bne @ne				; GOTO ... is the computed GOTO)
   533  26e7 d436d434           	+PUSH32 a5
   534  26eb e634d002e636       	+INC32 a5
   535  26f1 20ff21             	jsr fl_peek
   536  26f4 aa                 	tax
   537  26f5 688534688536       	+POP32 a5
   538  26fb e08800             	cpx #TK_GOTO
   539  26fe d003               	bne @ne
   540                          @oe:
   541  2700 4c7d59             	jmp st_onerror
   542                          @ne:
   543  2703 204b80             	jsr evalint
   544  2706 a504851ca506851e   	+MOV32 d1, d7			; the choice (only the low long matters if the high is 0)
   545  270e a5000502           	+TST32 d0
   546  2712 f004               	beq @k
   547  2714 641c641e           	+CLR32 d7			; way out of range: nothing chosen
   548                          @k:
   549  2718 20ff21             	jsr fl_peek
   550  271b 8518               	sta d6
   551  271d c98800             	cmp #TK_GOTO
   552  2720 f00b               	beq @ok
   553  2722 c98c00             	cmp #TK_GOSUB
   554  2725 f006               	beq @ok
   555  2727 a900004ce31c       	+ERROR E_SN
   556                          @ok:
   557  272d e634d002e636       	+INC32 a5
   558  2733 64146416           	+CLR32 d5			; the line chosen, if any
   559  2737 6410               	stz d4				; found one
   560                          @l:
   561  2739 20fd05             	jsr jumpline
   562  273c a51cd002c61ec61c   	+DEC32 d7
   563  2744 a51c051e           	+TST32 d7
   564  2748 d00a               	bne @n
   565  274a a5008514a5028516   	+MOV32 d0, d5
   566  2752 e610               	inc d4
   567                          @n:
   568  2754 20ff21             	jsr fl_peek
   569  2757 c92c00             	cmp #','
   570  275a d008               	bne @e
   571  275c e634d002e636       	+INC32 a5
   572  2762 80d5               	bra @l
   573                          @e:
   574  2764 a510               	lda d4
   575  2766 f01f               	beq @r
   576  2768 a518               	lda d6
   577  276a c98c00             	cmp #TK_GOSUB
   578  276d d00d               	bne @g
   579  276f d416d414           	+PUSH32 d5
   580  2773 204626             	jsr gosubframe
   581  2776 688514688516       	+POP32 d5
   582                          @g:
   583  277c a5148500a5168502   	+MOV32 d5, d0
   584  2784 4cce1c             	jmp goline
   585                          @r:
   586  2787 60                 	rts
   587                          
   588                          ; ---------------------------------------------------------------- IF, ELSE, ENDIF
   589                          
   590                          ; IF cond THEN stmts [ELSE stmts]      on one line
   591                          ; IF cond THEN line [ELSE line]
   592                          ; IF cond GOTO line [ELSE ...]
   593                          ; IF cond THEN                         with nothing after THEN: a block, up to ENDIF,
   594                          ;   ... [ELSE ...] ENDIF               with an optional ELSE on a line of its own
   595                          st_if:
   596  2788 208280             	jsr evaltruth
   597  278b a500               	lda d0
   598  278d 0502               	ora d0+2
   599  278f 851c               	sta d7				; not 0 if true
   600  2791 20ff21             	jsr fl_peek
   601  2794 c98800             	cmp #TK_GOTO
   602  2797 f038               	beq @goto
   603  2799 c9c100             	cmp #TK_THEN
   604  279c f006               	beq @then
   605  279e a900004ce31c       	+ERROR E_SN
   606                          @then:
   607  27a4 e634d002e636       	+INC32 a5
   608  27aa 20ff21             	jsr fl_peek
   609  27ad f032               	beq @block
   610  27af c98e00             	cmp #TK_REM
   611  27b2 f02d               	beq @block
   612  27b4 c9ac00             	cmp #TK_APOS
   613  27b7 f028               	beq @block
   614  27b9 a51c               	lda d7
   615  27bb f03d               	beq @false
   616  27bd 200a10             	jsr isjump
   617  27c0 9019               	bcc @jl
   618  27c2 a9ff00             	lda #$ff			; THEN statements
   619  27c5 a05800e2209738c2...	+STDB D_SLIF
   620  27ce 4c1f1a             	jmp newstmt
   621                          @goto:
   622  27d1 e634d002e636       	+INC32 a5
   623  27d7 a51c               	lda d7
   624  27d9 f01f               	beq @false
   625                          @jl:
   626  27db 20fd05             	jsr jumpline
   627  27de 4cce1c             	jmp goline
   628                          @block:
   629  27e1 a51c               	lda d7
   630  27e3 f00e               	beq @bfalse
   631  27e5 a5348520a5368522   	+MOV32 a5, a0			; true: on to the next line
   632  27ed 206910             	jsr skipeol
   633  27f0 4c9424             	jmp fl_seta5
   634                          @bfalse:
   635  27f3 6418               	stz d6				; find ELSE or ENDIF
   636  27f5 641a               	stz d6+2
   637  27f7 4c5028             	jmp skipblock
   638                          @false:
   639                          	; find this IF's ELSE on the same line (IFs nested on the line have their own ELSEs)
   640  27fa a5348520a5368522   	+MOV32 a5, a0
   641  2802 6404               	stz d1
   642                          @fl:
   643  2804 201422             	jsr fl_tok
   644  2807 b025               	bcs @none
   645  2809 c98a00             	cmp #TK_IF
   646  280c d004               	bne @fe
   647  280e e604               	inc d1
   648  2810 80f2               	bra @fl
   649                          @fe:
   650  2812 c9a200             	cmp #TK_ELSE
   651  2815 d0ed               	bne @fl
   652  2817 c604               	dec d1
   653  2819 10e9               	bpl @fl
   654  281b a5208534a5228536   	+MOV32 a0, a5			; after the ELSE
   655  2823 20ff21             	jsr fl_peek
   656  2826 200a10             	jsr isjump
   657  2829 90b0               	bcc @jl
   658  282b 4c1f1a             	jmp newstmt
   659                          @none:
   660  282e 4c491c             	jmp nextline
   661                          
   662                          ; ELSE reached by running: the end of a THEN part
   663                          st_else:
   664  2831 a05800b73829ff00   	+LDDB D_SLIF
   665  2839 f00e               	beq @block
   666  283b a05800e220a90097...	+CLRDB D_SLIF
   667  2846 4c491c             	jmp nextline
   668                          @block:
   669  2849 a90100             	lda #1				; find ENDIF
   670  284c 8518               	sta d6
   671  284e 641a               	stz d6+2
   672                          	; fall into skipblock
   673                          
   674                          ; skip the rest of an IF block from A5: D6 = 0 to stop after ELSE or ENDIF, 1 for ENDIF only
   675                          skipblock:
   676  2850 205423             	jsr fl_scan0
   677                          @l:
   678  2853 207023             	jsr fl_nextpk
   679  2856 b078               	bcs @if
   680  2858 c98a00             	cmp #TK_IF
   681  285b f04d               	beq @nif
   682  285d c9a300             	cmp #TK_ENDIF
   683  2860 f054               	beq @end
   684  2862 c9a200             	cmp #TK_ELSE
   685  2865 f05d               	beq @else
   686  2867 c9bd00             	cmp #TK_ELSEIF
   687  286a f005               	beq @elseif
   688                          @sk:
   689  286c 202710             	jsr skipstmt
   690  286f 80e2               	bra @l
   691                          @elseif:
   692  2871 a514               	lda d5
   693  2873 0518               	ora d6
   694  2875 d045               	bne @sk1
   695                          	; test it: true runs this part, false keeps looking
   696  2877 20d628             	jsr fl_past1
   697  287a 208280             	jsr evaltruth
   698  287d a500               	lda d0
   699  287f 0502               	ora d0+2
   700  2881 851c               	sta d7
   701  2883 20ff21             	jsr fl_peek
   702  2886 c9c100             	cmp #TK_THEN
   703  2889 d006               	bne @et
   704  288b e634d002e636       	+INC32 a5
   705                          @et:
   706  2891 a05800e220a90097...	+CLRDB D_SLIF
   707  289c a51c               	lda d7
   708  289e f003               	beq @ef
   709  28a0 4c1f1a             	jmp newstmt
   710                          @ef:
   711  28a3 6418               	stz d6
   712  28a5 205423             	jsr fl_scan0			; (A0 = A5, A1 = the line, D5 = 0, skipstmt)
   713  28a8 80a9               	bra @l
   714                          @nif:
   715  28aa 20df28             	jsr isblockif
   716  28ad d002               	bne @nb
   717  28af e614               	inc d5
   718                          @nb:
   719  28b1 206910             	jsr skipeol
   720  28b4 809d               	bra @l
   721                          @end:
   722  28b6 c614               	dec d5
   723  28b8 1002               	bpl @sk1
   724  28ba 800e               	bra @fd				; found: carry on after ENDIF
   725                          @sk1:
   726  28bc e620d002e622       	+INC32 a0
   727  28c2 80a8               	bra @sk
   728                          @else:
   729  28c4 a514               	lda d5
   730  28c6 0518               	ora d6
   731  28c8 d0f2               	bne @sk1
   732                          @fd:
   733  28ca 20d628             	jsr fl_past1
   734  28cd 4c1f1a             	jmp newstmt
   735                          @if:
   736  28d0 a912004ce31c       	+ERROR E_IF
   737                          
   738                          ; A5 = A0 + 1, D_CURLIN = A1, not in a one line IF
   739                          fl_past1:
   740  28d6 e620d002e622       	+INC32 a0
   741  28dc 4c8d23             	jmp fl_go
   742                          
   743                          ; is the IF at A0 the start of a block (nothing after its THEN)? Z set if so. keeps A0
   744                          isblockif:
   745  28df a5208528a522852a   	+MOV32 a0, a2
   746                          @l:
   747  28e7 201422             	jsr fl_tok
   748  28ea b019               	bcs @no
   749  28ec c9c100             	cmp #TK_THEN
   750  28ef d0f6               	bne @l
   751                          @s:
   752  28f1 200822             	jsr fl_getb
   753  28f4 f014               	beq @yes
   754  28f6 c92000             	cmp #' '
   755  28f9 f0f6               	beq @s
   756  28fb c98e00             	cmp #TK_REM
   757  28fe f00a               	beq @yes
   758  2900 c9ac00             	cmp #TK_APOS
   759  2903 f005               	beq @yes
   760                          @no:
   761  2905 a20100             	ldx #1
   762  2908 8003               	bra @r
   763                          @yes:
   764  290a a20000             	ldx #0
   765                          @r:
   766  290d a5288520a52a8522   	+MOV32 a2, a0
   767  2915 6402               	stz d0+2
   768  2917 8600               	stx d0
   769  2919 8a                 	txa
   770  291a 60                 	rts
   771                          
   772                          st_endif:
   773                          st_endsw:
   774  291b 60                 	rts
   775                          
   776                          ; ---------------------------------------------------------------- WHILE, REPEAT
   777                          
   778                          st_while:
   779  291c 208280             	jsr evaltruth
   780  291f a500               	lda d0
   781  2921 0502               	ora d0+2
   782  2923 f01f               	beq @skip
   783                          	; true: push a frame that comes back to this WHILE, unless it's already there
   784  2925 207429             	jsr fl_topwh
   785  2928 f019               	beq @r
   786  292a a90300             	lda #F_WHILE
   787  292d 200a23             	jsr fl_pushf
   788  2930 a02c00b7388540c8...	+LDD32 D_STMT, t0
   789  293d a00c00             	ldy #FR_TEXT
   790  2940 4c4322             	jmp fl_st0
   791                          @r:
   792  2943 60                 	rts
   793                          @skip:
   794                          	; false: drop this WHILE's frame if it's on top, then go past the matching WEND
   795  2944 207429             	jsr fl_topwh
   796  2947 d003               	bne @s
   797  2949 20ca22             	jsr fl_pop
   798                          @s:
   799  294c 205423             	jsr fl_scan0
   800                          @l:
   801  294f 207023             	jsr fl_nextpk
   802  2952 b01a               	bcs @wh
   803  2954 c99a00             	cmp #TK_WHILE
   804  2957 d004               	bne @w
   805  2959 e614               	inc d5
   806  295b 800c               	bra @n
   807                          @w:
   808  295d c99b00             	cmp #TK_WEND
   809  2960 d007               	bne @n
   810  2962 c614               	dec d5
   811  2964 1003               	bpl @n
   812  2966 4c8123             	jmp fl_past
   813                          @n:
   814  2969 202710             	jsr skipstmt
   815  296c 80e1               	bra @l
   816                          @wh:
   817  296e a911004ce31c       	+ERROR E_WH
   818                          
   819                          ; Z set if the frame on top of the control stack (A0) is this WHILE's (FR_TEXT = D_STMT)
   820                          fl_topwh:
   821  2974 20a422             	jsr fl_toptype
   822  2977 c90300             	cmp #F_WHILE
   823  297a d01c               	bne @r
   824  297c a02c00b7388540c8...	+LDD32 D_STMT, t0
   825  2989 a00c00             	ldy #FR_TEXT
   826  298c b720               	lda [a0],y
   827  298e c540               	cmp t0
   828  2990 d006               	bne @r
   829  2992 c8                 	iny
   830  2993 c8                 	iny
   831  2994 b720               	lda [a0],y
   832  2996 c542               	cmp t0+2
   833                          @r:
   834  2998 60                 	rts
   835                          
   836                          ; WEND: back to the WHILE, which tests again
   837                          st_wend:
   838  2999 20a422             	jsr fl_toptype
   839  299c c90300             	cmp #F_WHILE
   840  299f d006               	bne @ww
   841  29a1 20db22             	jsr fl_resume
   842  29a4 4c1f1a             	jmp newstmt
   843                          @ww:
   844  29a7 a90f004ce31c       	+ERROR E_WW
   845                          
   846                          st_repeat:
   847  29ad a90400             	lda #F_REPEAT
   848  29b0 4c0a23             	jmp fl_pushf
   849                          
   850                          st_until:
   851  29b3 20a422             	jsr fl_toptype
   852  29b6 c90400             	cmp #F_REPEAT
   853  29b9 d01f               	bne @ur
   854  29bb 208280             	jsr evaltruth
   855  29be a03000b7388520c8...	+LDD32 D_CSP, a0
   856  29cb a500               	lda d0
   857  29cd 0502               	ora d0+2
   858  29cf f003               	beq @again
   859  29d1 4cca22             	jmp fl_pop
   860                          @again:
   861  29d4 20db22             	jsr fl_resume
   862  29d7 4c1f1a             	jmp newstmt
   863                          @ur:
   864  29da a910004ce31c       	+ERROR E_UR
   865                          
   866                          ; ---------------------------------------------------------------- SWITCH
   867                          
   868                          ; SWITCH expr
   869                          ; CASE value [, value ...]     (statements for the case; the next CASE/DEFAULT ends them)
   870                          ; DEFAULT                      (statements when no CASE matches)
   871                          ; ENDSWITCH
   872                          st_switch:
   873  29e0 20153c             	jsr eval
   874  29e3 a28000             	ldx #D_VA
   875  29e6 a0c000             	ldy #D_SWVAL
   876  29e9 205b22             	jsr fl_cpv
   877  29ec a05000a900009738...	+CLRD32 D_SWDEFP
   878  29f8 205423             	jsr fl_scan0
   879                          @l:
   880  29fb 207023             	jsr fl_nextpk
   881  29fe 9006               	bcc @c
   882  2a00 a913004ce31c       	+ERROR E_SW
   883                          @c:
   884  2a06 c99e00             	cmp #TK_SWITCH
   885  2a09 f018               	beq @nest
   886  2a0b c9a100             	cmp #TK_ENDSWITCH
   887  2a0e f017               	beq @endsw
   888  2a10 a614               	ldx d5
   889  2a12 d00a               	bne @n
   890  2a14 c9a000             	cmp #TK_DEFAULT
   891  2a17 f04c               	beq @def
   892  2a19 c99f00             	cmp #TK_CASE
   893  2a1c f07c               	beq @case
   894                          @n:
   895  2a1e 202710             	jsr skipstmt
   896  2a21 80d8               	bra @l
   897                          @nest:
   898  2a23 e614               	inc d5
   899  2a25 80f7               	bra @n
   900                          @endsw:
   901  2a27 c614               	dec d5
   902  2a29 1032               	bpl @n1
   903                          	; no CASE matched
   904  2a2b a05000b7388540c8...	+LDD32 D_SWDEFP, t0
   905  2a38 0540               	ora t0
   906  2a3a f01b               	beq @past
   907  2a3c a5408520a5428522   	+MOV32 t0, a0
   908  2a44 a05400b7388524c8...	+LDD32 D_SWDEFL, a1
   909  2a51 208d23             	jsr fl_go
   910  2a54 4c1f1a             	jmp newstmt
   911                          @past:
   912  2a57 20d628             	jsr fl_past1
   913  2a5a 4c1f1a             	jmp newstmt
   914                          @n1:
   915  2a5d e620d002e622       	+INC32 a0
   916  2a63 80b9               	bra @n
   917                          @def:
   918  2a65 a05000b738c8c817...	+TSTD32 D_SWDEFP
   919  2a6e d0ed               	bne @n1
   920  2a70 a5208540a5228542   	+MOV32 a0, t0
   921  2a78 e640d002e642       	+INC32 t0
   922  2a7e a05000a5409738c8...	+STD32 t0, D_SWDEFP
   923  2a8b a05400a5249738c8...	+STD32 a1, D_SWDEFL
   924  2a98 80c3               	bra @n1
   925                          @case:
   926  2a9a a5208534a5228536   	+MOV32 a0, a5
   927  2aa2 e634d002e636       	+INC32 a5
   928  2aa8 a02800a5249738c8...	+STD32 a1, D_CURLIN		; for errors in the values
   929                          @cl:
   930  2ab5 20153c             	jsr eval
   931  2ab8 a2c000             	ldx #D_SWVAL
   932  2abb a09000             	ldy #D_VB
   933  2abe 205b22             	jsr fl_cpv
   934  2ac1 a91100             	lda #OP_EQ
   935  2ac4 8500               	sta d0
   936  2ac6 6402               	stz d0+2
   937  2ac8 20f83f             	jsr binop
   938  2acb a08800b738c8c817...	+TSTD32 D_VA+8
   939  2ad4 d02a               	bne @match
   940  2ad6 20ff21             	jsr fl_peek
   941  2ad9 c92c00             	cmp #','
   942  2adc d008               	bne @cn
   943  2ade e634d002e636       	+INC32 a5
   944  2ae4 80cf               	bra @cl
   945                          @cn:
   946  2ae6 a5348520a5368522   	+MOV32 a5, a0
   947  2aee a02800b7388524c8...	+LDD32 D_CURLIN, a1
   948  2afb 6414               	stz d5
   949  2afd 821eff             	brl @n
   950                          @match:
   951  2b00 a5348520a5368522   	+MOV32 a5, a0
   952  2b08 202710             	jsr skipstmt			; past the rest of the values
   953  2b0b a5208534a5228536   	+MOV32 a0, a5
   954  2b13 a05800e220a90097...	+CLRDB D_SLIF
   955  2b1e 4c1f1a             	jmp newstmt
   956                          
   957                          ; CASE or DEFAULT reached by running: the end of a case. Go past ENDSWITCH
   958                          st_case:
   959  2b21 205423             	jsr fl_scan0
   960                          @l:
   961  2b24 207023             	jsr fl_nextpk
   962  2b27 b01a               	bcs @sw
   963  2b29 c99e00             	cmp #TK_SWITCH
   964  2b2c d004               	bne @e
   965  2b2e e614               	inc d5
   966  2b30 800c               	bra @n
   967                          @e:
   968  2b32 c9a100             	cmp #TK_ENDSWITCH
   969  2b35 d007               	bne @n
   970  2b37 c614               	dec d5
   971  2b39 1003               	bpl @n
   972  2b3b 4c8123             	jmp fl_past
   973                          @n:
   974  2b3e 202710             	jsr skipstmt
   975  2b41 80e1               	bra @l
   976                          @sw:
   977  2b43 a913004ce31c       	+ERROR E_SW
   978                          
   979                          ; ---------------------------------------------------------------- FOR, NEXT
   980                          
   981                          st_for:
   982  2b49 209035             	jsr getname
   983  2b4c a73429ff00         	+GETC a5
   984  2b51 c92800             	cmp #'('
   985  2b54 f04e               	beq @sn
   986  2b56 a51c               	lda d7
   987  2b58 c90400             	cmp #K_STR
   988  2b5b d006               	bne @nt
   989  2b5d a903004ce31c       	+ERROR E_TM
   990                          @nt:
   991  2b63 204037             	jsr scalar			; -> A1
   992  2b66 a04800a5249738c8...	+STD32 a1, D_FORVAR
   993  2b73 a51c               	lda d7
   994  2b75 a05c009738         	+STD D_FORKIND
   995  2b7a a93d00850020c70f   	+EXPECT '='
   996  2b82 202980             	jsr evalnum
   997  2b85 a04800b7388524c8...	+LDD32 D_FORVAR, a1
   998  2b92 a05c00b738         	+LDD D_FORKIND
   999  2b97 851c               	sta d7
  1000  2b99 20183b             	jsr assign
  1001  2b9c 20ff21             	jsr fl_peek
  1002  2b9f c9c200             	cmp #TK_TO
  1003  2ba2 f006               	beq @to
  1004                          @sn:
  1005  2ba4 a900004ce31c       	+ERROR E_SN
  1006                          @to:
  1007  2baa e634d002e636       	+INC32 a5
  1008  2bb0 202980             	jsr evalnum
  1009  2bb3 206a2c             	jsr forconv
  1010  2bb6 a28000             	ldx #D_VA
  1011  2bb9 a0d000             	ldy #D_FORLIM
  1012  2bbc 205b22             	jsr fl_cpv
  1013  2bbf 20ff21             	jsr fl_peek
  1014  2bc2 c9c300             	cmp #TK_STEP
  1015  2bc5 d00b               	bne @one
  1016  2bc7 e634d002e636       	+INC32 a5
  1017  2bcd 202980             	jsr evalnum
  1018  2bd0 8028               	bra @st
  1019                          @one:
  1020  2bd2 a90100             	lda #T_INT
  1021  2bd5 a080009738         	+STD D_VA
  1022  2bda a08400a900009738...	+CLRD32 D_VA+4
  1023  2be6 a08800a900009738...	+CLRD32 D_VA+8
  1024  2bf2 a90100             	lda #1
  1025  2bf5 a088009738         	+STD D_VA+8
  1026                          @st:
  1027  2bfa 206a2c             	jsr forconv
  1028  2bfd a28000             	ldx #D_VA
  1029  2c00 a0e000             	ldy #D_FORSTEP
  1030  2c03 205b22             	jsr fl_cpv
  1031                          	; a FOR for the same variable that's still on the stack goes, with everything above it
  1032  2c06 208722             	jsr fl_csp
  1033  2c09 a04800b738851cc8...	+LDD32 D_FORVAR, d7
  1034                          @fl:
  1035  2c16 20a722             	jsr fl_type
  1036  2c19 f019               	beq @push
  1037  2c1b c90500             	cmp #F_CALL
  1038  2c1e f014               	beq @push
  1039  2c20 c90100             	cmp #F_FOR
  1040  2c23 d00a               	bne @fn
  1041  2c25 204423             	jsr fl_isvar
  1042  2c28 d005               	bne @fn
  1043  2c2a 20ca22             	jsr fl_pop
  1044  2c2d 8005               	bra @push
  1045                          @fn:
  1046  2c2f 20ba22             	jsr fl_skip
  1047  2c32 80e2               	bra @fl
  1048                          @push:
  1049  2c34 a90100             	lda #F_FOR
  1050  2c37 200a23             	jsr fl_pushf
  1051  2c3a a05c00b738         	+LDD D_FORKIND
  1052  2c3f a00200             	ldy #FR_KIND
  1053  2c42 9720               	sta [a0],y
  1054  2c44 a04800b7388540c8...	+LDD32 D_FORVAR, t0
  1055  2c51 a00400             	ldy #FR_VAR
  1056  2c54 204322             	jsr fl_st0
  1057  2c57 38                 	sec				; limit and step (they're next to each other)
  1058  2c58 a520               	lda a0
  1059  2c5a e538               	sbc a6
  1060  2c5c 18                 	clc
  1061  2c5d 691000             	adc #FR_LIMIT
  1062  2c60 a8                 	tay
  1063  2c61 a2d000             	ldx #D_FORLIM
  1064  2c64 a91000             	lda #16
  1065  2c67 4c5e22             	jmp fl_cpn
  1066                          
  1067                          ; the FOR limit or step in VA to the type of the loop variable
  1068                          forconv:
  1069  2c6a 18a5386980008520...	+LEAD D_VA, a0
  1070  2c79 a05c00b738         	+LDD D_FORKIND
  1071  2c7e c90300             	cmp #K_FLT
  1072  2c81 d003               	bne @i
  1073  2c83 4c6d75             	jmp toflt
  1074                          @i:
  1075  2c86 4c1575             	jmp toint
  1076                          
  1077                          st_next:
  1078  2c89 641c641e           	+CLR32 d7			; variable address, 0 = any
  1079  2c8d 20ff21             	jsr fl_peek
  1080  2c90 20e20f             	jsr isalpha
  1081  2c93 b017               	bcs @find
  1082  2c95 209035             	jsr getname
  1083  2c98 206d36             	jsr findvar
  1084  2c9b a5200522           	+TST32 a0
  1085  2c9f f034               	beq @nf
  1086  2ca1 201b37             	jsr vardata
  1087  2ca4 a524851ca526851e   	+MOV32 a1, d7
  1088                          @find:
  1089  2cac 208722             	jsr fl_csp
  1090                          @l:
  1091  2caf 20a722             	jsr fl_type
  1092  2cb2 f021               	beq @nf
  1093  2cb4 c90100             	cmp #F_FOR
  1094  2cb7 d00b               	bne @skip
  1095  2cb9 a51c051e           	+TST32 d7
  1096  2cbd f01c               	beq @found
  1097  2cbf 204423             	jsr fl_isvar
  1098  2cc2 f017               	beq @found
  1099                          @skip:
  1100  2cc4 a720               	lda [a0]
  1101  2cc6 c90200             	cmp #F_GOSUB
  1102  2cc9 f00a               	beq @nf
  1103  2ccb c90500             	cmp #F_CALL
  1104  2cce f005               	beq @nf
  1105  2cd0 20ba22             	jsr fl_skip
  1106  2cd3 80da               	bra @l
  1107                          @nf:
  1108  2cd5 a907004ce31c       	+ERROR E_NF
  1109                          @found:
  1110  2cdb a03000a5209738c8...	+STD32 a0, D_CSP
  1111  2ce8 a5208528a522852a   	+MOV32 a0, a2			; the frame
  1112  2cf0 a00400             	ldy #FR_VAR
  1113  2cf3 a22400             	ldx #a1
  1114  2cf6 204e22             	jsr fl_ldl
  1115  2cf9 a00200             	ldy #FR_KIND
  1116  2cfc b728               	lda [a2],y
  1117  2cfe c90300             	cmp #K_FLT
  1118  2d01 d003               	bne @int
  1119  2d03 4c8e2d             	jmp @flt
  1120                          @int:
  1121                          	; integer: var += step, compare with the limit
  1122  2d06 c90100             	cmp #K_INT
  1123  2d09 d010               	bne @long
  1124  2d0b a724               	lda [a1]
  1125  2d0d 8504               	sta d1
  1126  2d0f a00200             	ldy #2
  1127  2d12 b724               	lda [a1],y
  1128  2d14 8506               	sta d1+2
  1129  2d16 205c2e             	jsr fl_sx
  1130  2d19 800f               	bra @ia
  1131                          @long:
  1132  2d1b a00000             	ldy #0
  1133  2d1e a20000             	ldx #d0
  1134  2d21 20692e             	jsr fl_lda1
  1135  2d24 a20400             	ldx #d1
  1136  2d27 20692e             	jsr fl_lda1
  1137                          @ia:
  1138  2d2a 18                 	clc
  1139  2d2b a02800             	ldy #FR_STEP+8
  1140  2d2e a504               	lda d1
  1141  2d30 7728               	adc [a2],y
  1142  2d32 8504               	sta d1
  1143  2d34 c8                 	iny
  1144  2d35 c8                 	iny
  1145  2d36 a506               	lda d1+2
  1146  2d38 7728               	adc [a2],y
  1147  2d3a 8506               	sta d1+2
  1148  2d3c a02400             	ldy #FR_STEP+4
  1149  2d3f a500               	lda d0
  1150  2d41 7728               	adc [a2],y
  1151  2d43 8500               	sta d0
  1152  2d45 c8                 	iny
  1153  2d46 c8                 	iny
  1154  2d47 a502               	lda d0+2
  1155  2d49 7728               	adc [a2],y
  1156  2d4b 8502               	sta d0+2
  1157  2d4d a00200             	ldy #FR_KIND
  1158  2d50 b728               	lda [a2],y
  1159  2d52 c90100             	cmp #K_INT
  1160  2d55 d010               	bne @sl
  1161  2d57 a504               	lda d1
  1162  2d59 8724               	sta [a1]
  1163  2d5b a00200             	ldy #2
  1164  2d5e a506               	lda d1+2
  1165  2d60 9724               	sta [a1],y
  1166  2d62 205c2e             	jsr fl_sx			; compare the 32 bit value, sign extended
  1167  2d65 800f               	bra @ic
  1168                          @sl:
  1169  2d67 a00000             	ldy #0
  1170  2d6a a20000             	ldx #d0
  1171  2d6d 20762e             	jsr fl_sta1
  1172  2d70 a20400             	ldx #d1
  1173  2d73 20762e             	jsr fl_sta1
  1174                          @ic:
  1175  2d76 a01400             	ldy #FR_LIMIT+4
  1176  2d79 a20800             	ldx #d2
  1177  2d7c 204e22             	jsr fl_ldl
  1178  2d7f a20c00             	ldx #d3
  1179  2d82 204e22             	jsr fl_ldl
  1180  2d85 20b075             	jsr cmp64			; D4 = 1 equal, 2 less, 4 greater (var vs limit)
  1181  2d88 a02600             	ldy #FR_STEP+6			; the sign of the step
  1182  2d8b 829700             	brl @test
  1183                          @flt:
  1184  2d8e a5248520a5268522   	+MOV32 a1, a0
  1185  2d96 a9e0fc852ca91b00...	+LDI32 FPACC, a3
  1186  2da0 204574             	jsr fcopy
  1187  2da3 a5288520a52a8522   	+MOV32 a2, a0
  1188  2dab 18a5206924008520...	+ADDI32 FR_STEP+4, a0
  1189  2dba a9f0fc852ca91b00...	+LDI32 FPARG, a3
  1190  2dc4 204574             	jsr fcopy
  1191  2dc7 e220               	+A8
  1192  2dc9 a920               	lda #X
  1193  2dcb 8f44fc1b           	sta FP_ADD
  1194  2dcf c220               	+A16
  1195  2dd1 20b774             	jsr fcheck
  1196  2dd4 a9e0fc8520a91b00...	+LDI32 FPACC, a0
  1197  2dde a524852ca526852e   	+MOV32 a1, a3
  1198  2de6 204574             	jsr fcopy
  1199  2de9 a5288520a52a8522   	+MOV32 a2, a0
  1200  2df1 18a5206914008520...	+ADDI32 FR_LIMIT+4, a0
  1201  2e00 a9f0fc852ca91b00...	+LDI32 FPARG, a3
  1202  2e0a 204574             	jsr fcopy
  1203  2e0d e220               	+A8
  1204  2e0f a920               	lda #X
  1205  2e11 8f4ffc1b           	sta FP_CMP
  1206  2e15 afbffc1b           	lda FPCOND
  1207  2e19 c220               	+A16
  1208  2e1b 29ff00             	and #$00ff
  1209  2e1e 8510               	sta d4
  1210  2e20 6412               	stz d4+2
  1211  2e22 a02c00             	ldy #FR_STEP+12			; the sign of the step (the byte at +13)
  1212                          @test:
  1213  2e25 b728               	lda [a2],y
  1214  2e27 3007               	bmi @neg
  1215  2e29 a510               	lda d4
  1216  2e2b 290300             	and #3				; step >= 0: go on while var <= limit
  1217  2e2e 8005               	bra @t
  1218                          @neg:
  1219  2e30 a510               	lda d4
  1220  2e32 290500             	and #5				; step < 0: go on while var >= limit
  1221                          @t:
  1222  2e35 aa                 	tax
  1223  2e36 a5288520a52a8522   	+MOV32 a2, a0
  1224  2e3e 8a                 	txa
  1225  2e3f f006               	beq @done
  1226  2e41 20db22             	jsr fl_resume
  1227  2e44 4c1f1a             	jmp newstmt
  1228                          @done:
  1229  2e47 20ca22             	jsr fl_pop
  1230  2e4a 20ff21             	jsr fl_peek
  1231  2e4d c92c00             	cmp #','
  1232  2e50 d009               	bne @r
  1233  2e52 e634d002e636       	+INC32 a5
  1234  2e58 4c892c             	jmp st_next
  1235                          @r:
  1236  2e5b 60                 	rts
  1237                          
  1238                          ; D0 = the sign of D1, extended
  1239                          fl_sx:
  1240  2e5c a20000             	ldx #0
  1241  2e5f a506               	lda d1+2
  1242  2e61 1001               	bpl @p
  1243  2e63 ca                 	dex
  1244                          @p:
  1245  2e64 8600               	stx d0
  1246  2e66 8602               	stx d0+2
  1247  2e68 60                 	rts
  1248                          
  1249                          ; the long at [A1],Y to the pseudo register at X (fl_lda1), or back (fl_sta1). Y + 4
  1250                          fl_lda1:
  1251  2e69 b724               	lda [a1],y
  1252  2e6b 9500               	sta 0,x
  1253  2e6d c8                 	iny
  1254  2e6e c8                 	iny
  1255  2e6f b724               	lda [a1],y
  1256  2e71 9502               	sta 2,x
  1257  2e73 c8                 	iny
  1258  2e74 c8                 	iny
  1259  2e75 60                 	rts
  1260                          fl_sta1:
  1261  2e76 b500               	lda 0,x
  1262  2e78 9724               	sta [a1],y
  1263  2e7a c8                 	iny
  1264  2e7b c8                 	iny
  1265  2e7c b502               	lda 2,x
  1266  2e7e 9724               	sta [a1],y
  1267  2e80 c8                 	iny
  1268  2e81 c8                 	iny
  1269  2e82 60                 	rts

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
    11  2e83 207d39             	jsr target			; -> A1, D7
    12  2e86 d426d424           	+PUSH32 a1
    13  2e8a d41c               	pei (d7)
    14  2e8c a93d00850020c70f   	+EXPECT '='
    15  2e94 20153c             	jsr eval
    16  2e97 68                 	pla
    17  2e98 851c               	sta d7
    18  2e9a 688524688526       	+POP32 a1
    19  2ea0 4c183b             	jmp assign
    20                          
    21                          ; PRINT [#n,] items: to file n if there's a #n (D_FOUT, for putc), else to the screen
    22                          st_print:
    23  2ea3 20b78f             	jsr pfile
    24  2ea6 200a30             	jsr io_peek
    25  2ea9 c9cb00             	cmp #TK_USING
    26  2eac d005               	bne @p
    27  2eae 20ac5a             	jsr st_using
    28  2eb1 800f               	bra @r
    29                          @p:
    30  2eb3 641c               	stz d7				; 1: the last item was ; or , (no new line)
    31  2eb5 641e               	stz d7+2
    32  2eb7 8015               	bra @l
    33                          @end:
    34  2eb9 a51c051e           	+TST32 d7
    35  2ebd d003               	bne @r
    36  2ebf 20fc0d             	jsr crlf
    37                          @r:
    38  2ec2 a0f807e220a90097...	+CLRDB D_FOUT			; output back on the screen
    39  2ecd 60                 	rts
    40                          @l:
    41  2ece 200a30             	jsr io_peek
    42  2ed1 f0e6               	beq @end
    43  2ed3 c93a00             	cmp #':'
    44  2ed6 f0e1               	beq @end
    45  2ed8 c9a200             	cmp #TK_ELSE
    46  2edb f0dc               	beq @end
    47  2edd a20100             	ldx #1
    48  2ee0 861c               	stx d7
    49  2ee2 641e               	stz d7+2
    50  2ee4 c93b00             	cmp #';'
    51  2ee7 d008               	bne @c
    52  2ee9 e634d002e636       	+INC32 a5
    53  2eef 80dd               	bra @l
    54                          @c:
    55  2ef1 c92c00             	cmp #','
    56  2ef4 d04a               	bne @t
    57  2ef6 e634d002e636       	+INC32 a5
    58  2efc a0f807b73829ff00   	+LDDB D_FOUT
    59  2f04 d019               	bne @fz
    60                          @z:
    61  2f06 20010e             	jsr space			; to the next 14 column zone
    62  2f09 af14fc1b           	lda IO_CON_CURSORH
    63  2f0d 29ff00             	and #$00ff
    64                          @m:
    65  2f10 c90e00             	cmp #14
    66  2f13 9005               	bcc @mz
    67  2f15 e90e00             	sbc #14
    68  2f18 80f6               	bra @m
    69                          @mz:
    70  2f1a aa                 	tax
    71  2f1b d0e9               	bne @z
    72  2f1d 80af               	bra @l
    73                          @fz:
    74  2f1f 20f48f             	jsr outcol			; a file: 14 - column MOD 14 spaces
    75  2f22 a500               	lda d0
    76                          @fm:
    77  2f24 c90e00             	cmp #14
    78  2f27 9005               	bcc @fmz
    79  2f29 e90e00             	sbc #14
    80  2f2c 80f6               	bra @fm
    81                          @fmz:
    82  2f2e 49ffff             	eor #$ffff
    83  2f31 38                 	sec
    84  2f32 690e00             	adc #14
    85  2f35 8504               	sta d1
    86                          @fzl:
    87  2f37 20010e             	jsr space
    88  2f3a c604               	dec d1
    89  2f3c d0f9               	bne @fzl
    90  2f3e 808e               	bra @l
    91                          @t:
    92  2f40 c9c900             	cmp #TK_TAB
    93  2f43 d017               	bne @s
    94  2f45 e634d002e636       	+INC32 a5
    95  2f4b 209c2f             	jsr parenbytep			; TAB(0) is the first column
    96                          @tl:
    97  2f4e 20f48f             	jsr outcol
    98  2f51 a500               	lda d0
    99  2f53 c504               	cmp d1
   100  2f55 b021               	bcs @gl
   101  2f57 20010e             	jsr space
   102  2f5a 80f2               	bra @tl
   103                          @s:
   104  2f5c c9ca00             	cmp #TK_SPC
   105  2f5f d01a               	bne @e
   106  2f61 e634d002e636       	+INC32 a5
   107  2f67 209c2f             	jsr parenbytep
   108                          @sl:
   109  2f6a a504               	lda d1
   110  2f6c 29ff00             	and #$00ff
   111  2f6f f007               	beq @gl
   112  2f71 20010e             	jsr space
   113  2f74 c604               	dec d1
   114  2f76 80f2               	bra @sl
   115                          @gl:
   116  2f78 8253ff             	brl @l
   117                          @e:
   118  2f7b 20a42f             	jsr evalp
   119  2f7e 20cd2f             	jsr printva
   120  2f81 641c               	stz d7
   121  2f83 641e               	stz d7+2
   122  2f85 8246ff             	brl @l
   123                          
   124                          ; ( byte expression ) -> D1
   125                          parenbyte:
   126  2f88 a92800850020c70f   	+EXPECT '('
   127  2f90 206a80             	jsr evalbyte
   128  2f93 a92900850020c70f   	+EXPECT ')'
   129  2f9b 60                 	rts
   130                          
   131                          ; parenbyte while printing to a file: as evalp
   132                          parenbytep:
   133  2f9c 20b52f             	jsr io_fsave
   134  2f9f 20882f             	jsr parenbyte
   135  2fa2 8006               	bra io_frest
   136                          
   137                          ; eval while printing (PRINT, WRITE): the expression could call a function that prints
   138                          ; (to the screen or another file), so D_FOUT is 0 while it runs and put back after it
   139                          evalp:
   140  2fa4 20b52f             	jsr io_fsave
   141  2fa7 20153c             	jsr eval
   142                          	; fall into io_frest
   143                          
   144                          ; (branch here) D_FOUT = what io_fsave kept on the stack, then return
   145                          io_frest:
   146  2faa 68                 	pla
   147  2fab a0f807e2209738c2...	+STDB D_FOUT
   148  2fb4 60                 	rts
   149                          
   150                          ; D_FOUT on the stack (under the return address: the caller pulls it with io_frest), then 0
   151                          io_fsave:
   152  2fb5 a0f807b73829ff00   	+LDDB D_FOUT
   153  2fbd aa                 	tax
   154  2fbe 68                 	pla
   155  2fbf da                 	phx
   156  2fc0 48                 	pha
   157  2fc1 a0f807e220a90097...	+CLRDB D_FOUT
   158  2fcc 60                 	rts
   159                          
   160                          ; print VA: strings as they are, numbers with a space (or -) in front and a space after
   161                          printva:
   162  2fcd a08000b738         	+LDD D_VA
   163  2fd2 c90300             	cmp #T_STR
   164  2fd5 d01d               	bne @n
   165  2fd7 a08400b7388520c8...	+LDD32 D_VA+4, a0
   166  2fe4 a08800b7388504c8...	+LDD32 D_VA+8, d1
   167  2ff1 4c930e             	jmp putn
   168                          @n:
   169  2ff4 202d78             	jsr numtext			; -> A0
   170  2ff7 a720               	lda [a0]
   171  2ff9 29ff00             	and #$00ff
   172  2ffc c92d00             	cmp #'-'
   173  2fff f003               	beq @p
   174  3001 20010e             	jsr space
   175                          @p:
   176  3004 20480e             	jsr puts
   177  3007 4c010e             	jmp space
   178                          
   179                          ; peek, -> A = the character (high byte 0), Z set at the end of the line
   180                          io_peek:
   181  300a 20b60f             	jsr peek
   182  300d a500               	lda d0
   183  300f 29ff00             	and #$00ff
   184  3012 60                 	rts
   185                          
   186                          ; peeka0 (skip spaces at A0) for the text at A3: A0 = A3 first
   187                          io_pka3:
   188  3013 a52c8520a52e8522   	+MOV32 a3, a0
   189                          ; skip spaces at A0 -> A = the next byte (high byte 0), Z set if it's 0. keeps all but A0
   190                          io_pka0:
   191  301b a720               	lda [a0]
   192  301d 29ff00             	and #$00ff
   193  3020 c92000             	cmp #' '
   194  3023 d008               	bne @r
   195  3025 e620d002e622       	+INC32 a0
   196  302b 80ee               	bra io_pka0
   197                          @r:
   198  302d 29ff00             	and #$00ff			; Z
   199  3030 60                 	rts
   200                          
   201                          ; ---------------------------------------------------------------- INPUT, LINE INPUT
   202                          
   203                          ; an optional "prompt" followed by ; or , : print it. carry set if it ended with a comma
   204                          io_prompt:
   205  3031 200a30             	jsr io_peek
   206  3034 c92200             	cmp #'"'
   207  3037 d01e               	bne @n
   208  3039 20153c             	jsr eval			; the prompt
   209  303c 20cd2f             	jsr printva
   210  303f 200a30             	jsr io_peek
   211  3042 c92c00             	cmp #','
   212  3045 d008               	bne @s
   213  3047 e634d002e636       	+INC32 a5
   214  304d 38                 	sec
   215  304e 60                 	rts
   216                          @s:
   217  304f a93b00850020c70f   	+EXPECT ';'
   218                          @n:
   219  3057 18                 	clc
   220  3058 60                 	rts
   221                          
   222                          ; Ctrl-Z in INPUT / LINE INPUT
   223                          io_brk:
   224  3059 a02c00b7388534c8...	+LDD32 D_STMT, a5
   225  3066 4c9721             	jmp do_break
   226                          
   227                          st_input:
   228  3069 200a30             	jsr io_peek
   229  306c c92300             	cmp #'#'
   230  306f d003               	bne @nf
   231  3071 4c4196             	jmp st_finput
   232                          @nf:
   233  3074 a04c00a5349738c8...	+STD32 a5, D_INSAVE
   234                          @again:
   235  3081 203130             	jsr io_prompt
   236  3084 b006               	bcs @read
   237  3086 20190e             	jsr pstr
   238  3089 3f2000             	!tx "? ",0
   239                          @read:
   240  308c d436d434           	+PUSH32 a5
   241  3090 20150f             	jsr inputline
   242  3093 a500               	lda d0
   243  3095 30c2               	bmi io_brk
   244  3097 688534688536       	+POP32 a5
   245  309d a520852ca522852e   	+MOV32 a0, a3			; the typed line
   246                          @var:
   247  30a5 d42ed42c           	+PUSH32 a3
   248  30a9 207d39             	jsr target			; -> A1, D7
   249  30ac 68852c68852e       	+POP32 a3
   250  30b2 a52c8520a52e8522   	+MOV32 a3, a0
   251  30ba 207731             	jsr field			; -> A0 = text, D1 = length, A3 after the field (keeps A1, D7)
   252  30bd 202231             	jsr io_val
   253  30c0 d03b               	bne @redo
   254  30c2 d42ed42c           	+PUSH32 a3
   255  30c6 20183b             	jsr assign
   256  30c9 68852c68852e       	+POP32 a3
   257  30cf 200a30             	jsr io_peek
   258  30d2 c92c00             	cmp #','
   259  30d5 d00d               	bne @done
   260  30d7 e634d002e636       	+INC32 a5
   261  30dd 201330             	jsr io_pka3
   262  30e0 f01b               	beq @redo			; not enough typed
   263  30e2 80c1               	bra @var
   264                          @done:
   265  30e4 201330             	jsr io_pka3
   266  30e7 f013               	beq @r
   267  30e9 20190e             	jsr pstr
   268  30ec 3f45787472612069...	!tx "?Extra ignored",13,0
   269                          @r:
   270  30fc 60                 	rts
   271                          @redo:
   272  30fd 20190e             	jsr pstr
   273  3100 3f5265646f206672...	!tx "?Redo from start",13,0
   274  3112 a04c00b7388534c8...	+LDD32 D_INSAVE, a5
   275  311f 825fff             	brl @again
   276                          
   277                          ; the text at A0 (length D1) into VA for a variable of kind D7: a string as it is, or a
   278                          ; number (strnum). Z set if fine, clear if the text isn't a number. keeps A1, A3, D7
   279                          io_val:
   280  3122 a51c               	lda d7
   281  3124 c90400             	cmp #K_STR
   282  3127 f029               	beq io_vstr
   283  3129 a5048500a5068502   	+MOV32 d1, d0
   284  3131 d426d424           	+PUSH32 a1
   285  3135 d42ed42c           	+PUSH32 a3
   286  3139 d41c               	pei (d7)
   287  313b 20d57a             	jsr strnum
   288  313e 68                 	pla
   289  313f 851c               	sta d7
   290  3141 68852c68852e       	+POP32 a3
   291  3147 688524688526       	+POP32 a1
   292  314d a5000502           	+TST32 d0
   293  3151 60                 	rts
   294                          ; VA = the string at A0, length D1. Z set
   295                          io_vstr:
   296  3152 a08400             	ldy #D_VA+4
   297  3155 a520               	lda a0
   298  3157 9738               	sta [a6],y
   299  3159 c8                 	iny
   300  315a c8                 	iny
   301  315b a522               	lda a0+2
   302  315d 9738               	sta [a6],y
   303  315f c8                 	iny
   304  3160 c8                 	iny
   305  3161 a504               	lda d1
   306  3163 9738               	sta [a6],y
   307  3165 c8                 	iny
   308  3166 c8                 	iny
   309  3167 a506               	lda d1+2
   310  3169 9738               	sta [a6],y
   311  316b a90300             	lda #T_STR
   312  316e a080009738         	+STD D_VA
   313  3173 a90000             	lda #0
   314  3176 60                 	rts
   315                          
   316                          ; the next field of an INPUT line at A0: a quoted string, or text up to a comma (spaces
   317                          ; around it removed). -> A0 = start, D1 = length, A3 = after it (and after its comma)
   318                          field:
   319  3177 201b30             	jsr io_pka0
   320  317a c92200             	cmp #'"'
   321  317d d00e               	bne @u
   322  317f e620d002e622       	+INC32 a0
   323  3185 20b431             	jsr io_scanq
   324  3188 201b30             	jsr io_pka0
   325  318b 8006               	bra @comma
   326                          @u:
   327  318d a92c00             	lda #','
   328  3190 20e331             	jsr io_scanu
   329                          @comma:
   330  3193 a720               	lda [a0]
   331  3195 29ff00             	and #$00ff
   332  3198 c92c00             	cmp #','
   333  319b d006               	bne @r
   334  319d e620d002e622       	+INC32 a0
   335                          @r:
   336  31a3 a520852ca522852e   	+MOV32 a0, a3
   337  31ab a5288520a52a8522   	+MOV32 a2, a0
   338  31b3 60                 	rts
   339                          
   340                          ; A0 just after an opening quote: A2 = A0, D1 = the length up to the closing quote (or the
   341                          ; end of the line), A0 after the closing quote (or at the zero)
   342                          io_scanq:
   343  31b4 a5208528a522852a   	+MOV32 a0, a2
   344  31bc a00000             	ldy #0
   345                          @l:
   346  31bf b728               	lda [a2],y
   347  31c1 29ff00             	and #$00ff
   348  31c4 f00a               	beq @e
   349  31c6 c8                 	iny
   350  31c7 c92200             	cmp #'"'
   351  31ca d0f3               	bne @l
   352  31cc 98                 	tya
   353  31cd 3a                 	dec
   354  31ce 8001               	bra @s
   355                          @e:
   356  31d0 98                 	tya
   357                          @s:
   358  31d1 8504               	sta d1
   359  31d3 6406               	stz d1+2
   360                          ; A0 = A2 + Y
   361                          io_a0y:
   362  31d5 98                 	tya
   363  31d6 18                 	clc
   364  31d7 6528               	adc a2
   365  31d9 8520               	sta a0
   366  31db a52a               	lda a2+2
   367  31dd 690000             	adc #0
   368  31e0 8522               	sta a0+2
   369  31e2 60                 	rts
   370                          
   371                          ; text at A0 up to a zero, a comma or the character A: A2 = A0, A0 at the end, D1 = the
   372                          ; length without the spaces at the end
   373                          io_scanu:
   374  31e3 8580               	sta io_stop
   375  31e5 a5208528a522852a   	+MOV32 a0, a2
   376  31ed a00000             	ldy #0
   377                          @l:
   378  31f0 b728               	lda [a2],y
   379  31f2 29ff00             	and #$00ff
   380  31f5 f00c               	beq @e
   381  31f7 c92c00             	cmp #','
   382  31fa f007               	beq @e
   383  31fc c580               	cmp io_stop
   384  31fe f003               	beq @e
   385  3200 c8                 	iny
   386  3201 80ed               	bra @l
   387                          @e:
   388  3203 20d531             	jsr io_a0y
   389                          @t:
   390  3206 98                 	tya				; trim spaces off the end
   391  3207 f00c               	beq @z
   392  3209 88                 	dey
   393  320a b728               	lda [a2],y
   394  320c 29ff00             	and #$00ff
   395  320f c92000             	cmp #' '
   396  3212 f0f2               	beq @t
   397  3214 c8                 	iny
   398                          @z:
   399  3215 8404               	sty d1
   400  3217 6406               	stz d1+2
   401  3219 60                 	rts
   402                          
   403                          ; LINE INPUT ["prompt";] string variable: the whole line
   404                          st_line:
   405  321a 200a30             	jsr io_peek
   406  321d c98400             	cmp #TK_INPUT
   407  3220 f003               	beq @i
   408  3222 4c1a47             	jmp st_gline
   409                          @i:
   410  3225 e634d002e636       	+INC32 a5
   411  322b 200a30             	jsr io_peek
   412  322e c92300             	cmp #'#'
   413  3231 d003               	bne @nf
   414  3233 4c3497             	jmp st_flinput
   415                          @nf:
   416  3236 203130             	jsr io_prompt
   417  3239 207d39             	jsr target
   418  323c a51c               	lda d7
   419  323e c90400             	cmp #K_STR
   420  3241 d03c               	bne @tm
   421  3243 d426d424           	+PUSH32 a1
   422  3247 d436d434           	+PUSH32 a5
   423  324b 20150f             	jsr inputline
   424  324e a500               	lda d0
   425  3250 1003               	bpl @ok
   426  3252 4c5930             	jmp io_brk
   427                          @ok:
   428  3255 688534688536       	+POP32 a5
   429  325b 688524688526       	+POP32 a1
   430  3261 a00000             	ldy #0
   431                          @len:
   432  3264 b720               	lda [a0],y
   433  3266 29ff00             	and #$00ff
   434  3269 f003               	beq @le
   435  326b c8                 	iny
   436  326c 80f6               	bra @len
   437                          @le:
   438  326e 8404               	sty d1
   439  3270 6406               	stz d1+2
   440  3272 205231             	jsr io_vstr
   441  3275 a90400             	lda #K_STR
   442  3278 851c               	sta d7
   443  327a 641e               	stz d7+2
   444  327c 4c183b             	jmp assign
   445                          @tm:
   446  327f a903004ce31c       	+ERROR E_TM
   447                          
   448                          ; ---------------------------------------------------------------- READ, DATA, RESTORE
   449                          
   450                          st_read:
   451                          @l:
   452  3285 207d39             	jsr target			; -> A1, D7
   453  3288 d426d424           	+PUSH32 a1
   454  328c d41c               	pei (d7)
   455  328e 20d332             	jsr dataitem			; -> A0, D1
   456  3291 68                 	pla
   457  3292 851c               	sta d7
   458  3294 688524688526       	+POP32 a1
   459  329a 202231             	jsr io_val
   460  329d d014               	bne @sn
   461  329f 20183b             	jsr assign
   462  32a2 200a30             	jsr io_peek
   463  32a5 c92c00             	cmp #','
   464  32a8 d008               	bne @r
   465  32aa e634d002e636       	+INC32 a5
   466  32b0 80d3               	bra @l
   467                          @r:
   468  32b2 60                 	rts
   469                          @sn:
   470  32b3 a03400b7388540c8...	+LDD32 D_DATLIN, t0		; the error is in the DATA line
   471  32c0 a02800a5409738c8...	+STD32 t0, D_CURLIN
   472  32cd a900004ce31c       	+ERROR E_SN
   473                          
   474                          ; the next DATA item -> A0 = text, D1 = length
   475                          dataitem:
   476  32d3 a03800b7388520c8...	+LDD32 D_DATPTR, a0
   477  32e0 a03400b7388524c8...	+LDD32 D_DATLIN, a1
   478  32ed a05a00b73829ff00   	+LDDB D_DATIN
   479  32f5 f015               	beq @search
   480  32f7 c90100             	cmp #1
   481  32fa f035               	beq @item
   482  32fc 201b30             	jsr io_pka0			; after an item: a comma, or the end of the statement
   483  32ff c92c00             	cmp #','
   484  3302 d008               	bne @search
   485  3304 e620d002e622       	+INC32 a0
   486  330a 8025               	bra @item
   487                          @search:
   488  330c a724               	lda [a1]			; no program at all
   489  330e f069               	beq @od
   490                          @sl:
   491  3310 201b30             	jsr io_pka0
   492  3313 f00d               	beq @next
   493  3315 c93a00             	cmp #':'
   494  3318 f008               	beq @next
   495  331a c98300             	cmp #TK_DATA
   496  331d f00c               	beq @found
   497  331f 202710             	jsr skipstmt
   498                          @next:
   499  3322 207910             	jsr nextstmt
   500  3325 a500               	lda d0
   501  3327 3050               	bmi @od
   502  3329 80e5               	bra @sl
   503                          @found:
   504  332b e620d002e622       	+INC32 a0
   505                          @item:
   506  3331 201b30             	jsr io_pka0
   507  3334 c92200             	cmp #'"'
   508  3337 d00b               	bne @u
   509  3339 e620d002e622       	+INC32 a0
   510  333f 20b431             	jsr io_scanq
   511  3342 8006               	bra @save
   512                          @u:
   513  3344 a93a00             	lda #':'
   514  3347 20e331             	jsr io_scanu
   515                          @save:
   516  334a a03800a5209738c8...	+STD32 a0, D_DATPTR
   517  3357 a03400a5249738c8...	+STD32 a1, D_DATLIN
   518  3364 a90200             	lda #2
   519  3367 a05a00e2209738c2...	+STDB D_DATIN
   520  3370 a5288520a52a8522   	+MOV32 a2, a0
   521  3378 60                 	rts
   522                          @od:
   523  3379 a909004ce31c       	+ERROR E_OD
   524                          
   525                          ; RESTORE [line]
   526                          st_restore:
   527  337f 20b60f             	jsr peek
   528  3382 200a10             	jsr isjump
   529  3385 b00f               	bcs @top
   530  3387 20fd05             	jsr jumpline
   531  338a 200d0b             	jsr findline
   532  338d a5040506           	+TST32 d1
   533  3391 f015               	beq @us
   534  3393 4c380d             	jmp restore_at
   535                          @top:
   536  3396 18a5386900408520...	+LEAD D_SIZE, a0
   537  33a5 4c380d             	jmp restore_at
   538                          @us:
   539  33a8 a902004ce31c       	+ERROR E_US
   540                          
   541                          ; ---------------------------------------------------------------- DIM
   542                          
   543                          ; the SUBBLK bytes on the stack (as the caller sees them at S+1) are at A2 (bank 0)
   544                          st_dim:
   545  33ae 209035             	jsr getname
   546  33b1 a734               	lda [a5]
   547  33b3 29ff00             	and #$00ff
   548  33b6 c92800             	cmp #'('
   549  33b9 d054               	bne @sn
   550  33bb 3b                 	tsc
   551  33bc 38                 	sec
   552  33bd e94800             	sbc #SUBBLK
   553  33c0 1b                 	tcs
   554  33c1 209a38             	jsr subscripts			; -> D6 = number of dimensions, the largest indexes at S+1
   555  33c4 201b34             	jsr io_sub
   556  33c7 a618               	ldx d6
   557  33c9 a00000             	ldy #0
   558                          @c:
   559  33cc 18                 	clc				; counts are one more than the largest index
   560  33cd b728               	lda [a2],y
   561  33cf 690100             	adc #1
   562  33d2 9728               	sta [a2],y
   563  33d4 c8                 	iny
   564  33d5 c8                 	iny
   565  33d6 b728               	lda [a2],y
   566  33d8 690000             	adc #0
   567  33db 9728               	sta [a2],y
   568  33dd c8                 	iny
   569  33de c8                 	iny
   570  33df ca                 	dex
   571  33e0 d0ea               	bne @c
   572  33e2 a51c               	lda d7
   573  33e4 098000             	ora #$80
   574  33e7 851c               	sta d7
   575  33e9 206d36             	jsr findvar
   576  33ec a5200522           	+TST32 a0
   577  33f0 d023               	bne @dd
   578  33f2 201b34             	jsr io_sub
   579  33f5 20593a             	jsr makearray
   580  33f8 3b                 	tsc
   581  33f9 18                 	clc
   582  33fa 694800             	adc #SUBBLK
   583  33fd 1b                 	tcs
   584  33fe 200a30             	jsr io_peek
   585  3401 c92c00             	cmp #','
   586  3404 d008               	bne @r
   587  3406 e634d002e636       	+INC32 a5
   588  340c 80a0               	bra st_dim
   589                          @r:
   590  340e 60                 	rts
   591                          @sn:
   592  340f a900004ce31c       	+ERROR E_SN
   593                          @dd:
   594  3415 a90b004ce31c       	+ERROR E_DD
   595                          
   596                          ; A2 = the caller's S+1 (S+3 here)
   597                          io_sub:
   598  341b 3b                 	tsc
   599  341c 1a                 	inc
   600  341d 1a                 	inc
   601  341e 1a                 	inc
   602  341f 8528               	sta a2
   603  3421 642a               	stz a2+2
   604  3423 60                 	rts
   605                          
   606                          ; ---------------------------------------------------------------- LOMEM, HIMEM
   607                          
   608                          ; HIMEM address: the last byte the variables can use. Clears the variables
   609                          st_himem:
   610  3424 206080             	jsr evaladdr
   611  3427 a5048500a5068502   	+MOV32 d1, d0
   612  342f a502c91700d005a5...	+CMPI32 BASTOP, d0		; (below the file buffers)
   613  343b b052               	bcs io_fc
   614  343d a01000b7388508c8...	+LDD32 D_PRGEND, d2
   615  344a 18a5086900048508...	+ADDI32 1024, d2
   616  3459 a502c50ad004a500...	+CMP32 d2, d0
   617  3463 902a               	bcc io_fc
   618  3465 a00800a5009738c8...	+STD32 d0, D_HIMEM
   619  3472 e600d002e602       	+INC32 d0
   620  3478 a500               	lda d0
   621  347a 29feff             	and #$fffe
   622  347d 8500               	sta d0
   623  347f a00c00a5009738c8...	+STD32 d0, D_MEMTOP
   624  348c 4cdb0c             	jmp clear_all
   625                          io_fc:
   626  348f a906004ce31c       	+ERROR E_FC
   627                          
   628                          ; LOMEM address: use the BASIC buffer there, or start a new empty one there
   629                          st_lomem:
   630  3495 206080             	jsr evaladdr
   631  3498 a5048500a5068502   	+MOV32 d1, d0
   632  34a0 a500               	lda d0
   633  34a2 4a                 	lsr
   634  34a3 b0ea               	bcs io_fc
   635  34a5 a502c90100d005a5...	+CMPI32 DEF_LOMEM, d0
   636  34b1 90dc               	bcc io_fc
   637  34b3 206391             	jsr closeall			; (the files belong to this block)
   638  34b6 d43ad438           	+PUSH32 a6
   639  34ba a5008538a502853a   	+MOV32 d0, a6
   640  34c2 207e02             	jsr checkblock
   641  34c5 f07a               	beq @use
   642                          	; nothing there: a new buffer, up to the same HIMEM (or the default HIMEM if the
   643                          	; current one is below the new buffer)
   644  34c7 a301               	lda 1,s
   645  34c9 8520               	sta a0
   646  34cb a303               	lda 3,s
   647  34cd 8522               	sta a0+2
   648  34cf a00800             	ldy #D_HIMEM
   649  34d2 b720               	lda [a0],y
   650  34d4 8500               	sta d0
   651  34d6 c8                 	iny
   652  34d7 c8                 	iny
   653  34d8 b720               	lda [a0],y
   654  34da 8502               	sta d0+2
   655  34dc a502c91700d005a5...	+CMPI32 BASTOP, d0
   656  34e8 900a               	bcc @hb
   657  34ea a9ffff8500a91600...	+LDI32 DEF_HIMEM, d0
   658                          @hb:
   659  34f4 a5388504a53a8506   	+MOV32 a6, d1
   660  34fc 18a5046900448504...	+ADDI32 D_SIZE+1024, d1
   661  350b a502c506d004a500...	+CMP32 d1, d0
   662  3515 b01f               	bcs @hm
   663  3517 a9ffff8500a91600...	+LDI32 DEF_HIMEM, d0
   664  3521 a502c506d004a500...	+CMP32 d1, d0
   665  352b b009               	bcs @hm
   666  352d 68853868853a       	+POP32 a6
   667  3533 8259ff             	brl io_fc
   668                          @hm:
   669  3536 207a03             	jsr setup
   670  3539 20bb0c             	jsr do_new
   671  353c 68                 	pla
   672  353d 68                 	pla
   673  353e 4c6004             	jmp ready
   674                          @use:
   675  3541 68                 	pla
   676  3542 68                 	pla
   677  3543 a538               	lda a6
   678  3545 8f001000           	sta+3 BPTR
   679  3549 a53a               	lda a6+2
   680  354b 8f021000           	sta+3 BPTR+2
   681  354f 206a03             	jsr nofiles			; (closed with the old block: none of its files are open)
   682  3552 a05207e220a90097...	+CLRDB D_LBLOK
   683  355d 20d902             	jsr checkprog
   684  3560 f003               	beq @ok
   685  3562 20db0c             	jsr clear_all
   686                          @ok:
   687  3565 a04000a900009738...	+CLRD32 D_CONTPTR
   688  3571 18a5386900288520...	+LEAD D_CSTTOP, a0
   689  3580 a03000a5209738c8...	+STD32 a0, D_CSP
   690  358d 4c6004             	jmp ready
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
    13  3590 20b60f             	jsr peek
    14  3593 a500               	lda d0
    15  3595 29ff00             	and #$00ff
    16  3598 201436             	jsr xp_alpha
    17  359b b071               	bcs @sn
    18  359d a06000             	ldy #D_NAME
    19                          @l:
    20  35a0 a734               	lda [a5]
    21  35a2 29ff00             	and #$00ff
    22  35a5 201436             	jsr xp_alpha
    23  35a8 9005               	bcc @c
    24  35aa 202136             	jsr xp_digit
    25  35ad b01c               	bcs @sfx
    26                          @c:
    27  35af c96100             	cmp #'a'			; (crunch made it upper case already, apart from DATA/INPUT text)
    28  35b2 9003               	bcc @u
    29  35b4 e92000             	sbc #$20
    30                          @u:
    31  35b7 e634d002e636       	+INC32 a5
    32  35bd c08000             	cpy #D_NAME+32
    33  35c0 b04c               	bcs @sn
    34  35c2 e220               	+A8
    35  35c4 9738               	sta [a6],y
    36  35c6 c220               	+A16
    37  35c8 c8                 	iny
    38  35c9 80d5               	bra @l
    39                          @sfx:
    40  35cb aa                 	tax				; the character after the name
    41  35cc 98                 	tya
    42  35cd 38                 	sec
    43  35ce e96000             	sbc #D_NAME
    44  35d1 a05e009738         	+STD D_NAMELEN
    45  35d6 8a                 	txa
    46  35d7 a20300             	ldx #K_FLT
    47  35da c92400             	cmp #'$'
    48  35dd d005               	bne @i
    49  35df a20400             	ldx #K_STR
    50  35e2 801f               	bra @t
    51                          @i:
    52  35e4 c92500             	cmp #'%'
    53  35e7 d005               	bne @lg
    54  35e9 a20100             	ldx #K_INT
    55  35ec 8015               	bra @t
    56                          @lg:
    57  35ee c92600             	cmp #'&'
    58  35f1 d016               	bne @r
    59  35f3 a00100             	ldy #1
    60  35f6 b734               	lda [a5],y
    61  35f8 29ff00             	and #$00ff
    62  35fb c94800             	cmp #'H'			; &H after a name starts a number, not a suffix
    63  35fe f009               	beq @r
    64  3600 a20200             	ldx #K_LONG
    65                          @t:
    66  3603 e634d002e636       	+INC32 a5
    67                          @r:
    68  3609 861c               	stx d7
    69  360b 641e               	stz d7+2
    70  360d 60                 	rts
    71                          @sn:
    72  360e a900004ce31c       	+ERROR E_SN
    73                          
    74                          ; A = a character (high byte 0): carry clear if it's a letter. keeps A, X and Y
    75                          xp_alpha:
    76  3614 48                 	pha
    77  3615 29dfff             	and #$ffdf
    78  3618 38                 	sec
    79  3619 e94100             	sbc #'A'
    80  361c c91a00             	cmp #26
    81  361f 68                 	pla
    82  3620 60                 	rts
    83                          
    84                          ; A = a character (high byte 0): carry clear if it's a digit. keeps A, X and Y
    85                          xp_digit:
    86  3621 48                 	pha
    87  3622 38                 	sec
    88  3623 e93000             	sbc #'0'
    89  3626 c90a00             	cmp #10
    90  3629 68                 	pla
    91  362a 60                 	rts
    92                          
    93                          ; xp_key = D7.b | D_NAMELEN.b << 8, t0 = A6+D_NAME-6 (so [t0],y lines up with [entry],y)
    94                          ; -> X = the name length
    95                          xp_mkkey:
    96  362b a05e00b738         	+LDD D_NAMELEN
    97  3630 aa                 	tax
    98  3631 eb                 	xba
    99  3632 8580               	sta xp_key
   100  3634 a51c               	lda d7
   101  3636 29ff00             	and #$00ff
   102  3639 0580               	ora xp_key
   103  363b 8580               	sta xp_key
   104  363d 18a538695a008540...	+LEAD D_NAME-6, t0
   105  364c 60                 	rts
   106                          
   107                          ; the entry at A0: Z set if it's D7/D_NAME (xp_mkkey made the key)
   108                          xp_match:
   109  364d a00400             	ldy #4
   110  3650 b720               	lda [a0],y
   111  3652 c580               	cmp xp_key
   112  3654 d016               	bne @r
   113  3656 eb                 	xba
   114  3657 29ff00             	and #$00ff
   115  365a aa                 	tax
   116  365b a00600             	ldy #6
   117  365e e220               	+A8
   118                          @c:
   119  3660 b720               	lda [a0],y
   120  3662 d740               	cmp [t0],y
   121  3664 d004               	bne @x
   122  3666 c8                 	iny
   123  3667 ca                 	dex
   124  3668 d0f6               	bne @c
   125                          @x:
   126  366a c220               	+A16
   127                          @r:
   128  366c 60                 	rts
   129                          
   130                          ; find the variable D_NAME of kind D7 (bit 7 = array) -> A0 entry, or 0 (Z set if 0).
   131                          ; keeps D7
   132                          findvar:
   133  366d 202b36             	jsr xp_mkkey
   134  3670 a01407b738c8c817...	+TSTD32 D_FNFRAME
   135  3679 f059               	beq @vars
   136  367b a51c               	lda d7
   137  367d 29ff00             	and #$00ff
   138  3680 c94000             	cmp #$40
   139  3683 b04f               	bcs @vars
   140  3685 a01407b7388528c8...	+LDD32 D_FNFRAME, a2
   141                          @fr:
   142  3692 a00400             	ldy #FN_CNT
   143  3695 b728               	lda [a2],y
   144  3697 8582               	sta xp_cnt
   145  3699 18                 	clc
   146  369a a528               	lda a2
   147  369c 691000             	adc #FN_ENT
   148  369f 8520               	sta a0
   149  36a1 a52a               	lda a2+2
   150  36a3 690000             	adc #0
   151  36a6 8522               	sta a0+2
   152                          @fl:
   153  36a8 a582               	lda xp_cnt
   154  36aa f018               	beq @fn
   155  36ac c682               	dec xp_cnt
   156  36ae 204d36             	jsr xp_match
   157  36b1 f063               	beq @ok				; a parameter: A0 is laid out like a variable
   158  36b3 18a5206938008520...	+ADDI32 FN_ESIZE, a0
   159  36c2 80e4               	bra @fl
   160                          @fn:
   161  36c4 a00200             	ldy #FN_PREV+2			; the next call out
   162  36c7 b728               	lda [a2],y
   163  36c9 aa                 	tax
   164  36ca a728               	lda [a2]
   165  36cc 8528               	sta a2
   166  36ce 862a               	stx a2+2
   167  36d0 052a               	ora a2+2
   168  36d2 d0be               	bne @fr
   169                          @vars:
   170  36d4 a01400b7388520c8...	+LDD32 D_VARBOT, a0
   171  36e1 a00c00b7388528c8...	+LDD32 D_MEMTOP, a2
   172                          @l:
   173  36ee a522c52ad004a520...	+CMP32 a2, a0
   174  36f8 b018               	bcs @nf
   175  36fa 204d36             	jsr xp_match
   176  36fd f017               	beq @ok
   177  36ff 18                 	clc
   178  3700 a520               	lda a0
   179  3702 6720               	adc [a0]
   180  3704 aa                 	tax
   181  3705 a00200             	ldy #2
   182  3708 a522               	lda a0+2
   183  370a 7720               	adc [a0],y
   184  370c 8522               	sta a0+2
   185  370e 8620               	stx a0
   186  3710 80dc               	bra @l
   187                          @nf:
   188  3712 64206422           	+CLR32 a0
   189                          @ok:
   190  3716 a5200522           	+TST32 a0
   191  371a 60                 	rts
   192                          
   193                          ; A0 = a variable entry -> A1 = its data (D0 = the name length rounded up to even)
   194                          vardata:
   195  371b a00500             	ldy #5
   196  371e b720               	lda [a0],y
   197  3720 29ff00             	and #$00ff
   198  3723 1a                 	inc
   199  3724 29feff             	and #$fffe
   200  3727 8500               	sta d0
   201  3729 6402               	stz d0+2
   202  372b 18                 	clc
   203  372c 690600             	adc #6
   204  372f 6520               	adc a0				; (no carry out of the add above)
   205  3731 8524               	sta a1
   206  3733 a522               	lda a0+2
   207  3735 690000             	adc #0
   208  3738 8526               	sta a1+2
   209  373a 60                 	rts
   210                          
   211                          ; sizes of the kinds
   212                          ksize:
   213  373b 0004080a08         	!byte 0,4,8,10,8
   214                          
   215                          ; the scalar D_NAME of kind D7: find it or make it -> A1 data. keeps D7
   216                          scalar:
   217  3740 206d36             	jsr findvar
   218  3743 f003               	beq @new
   219  3745 4c1b37             	jmp vardata
   220                          @new:
   221  3748 a51c               	lda d7
   222  374a 29ff00             	and #$00ff
   223  374d aa                 	tax
   224  374e bd3b37             	lda ksize,x
   225  3751 29ff00             	and #$00ff
   226  3754 8518               	sta d6
   227  3756 641a               	stz d6+2
   228                          	; fall into newvar
   229                          
   230                          ; make a variable D_NAME of kind D7 with D6 bytes of data (even) -> A0 entry, A1 data
   231                          ; (zeroed). Only done when no temporary strings are in use. keeps D7
   232                          newvar:
   233  3758 a05e00b738         	+LDD D_NAMELEN
   234  375d 1a                 	inc
   235  375e 29feff             	and #$fffe
   236  3761 18                 	clc
   237  3762 690600             	adc #6
   238  3765 8500               	sta d0
   239  3767 6402               	stz d0+2
   240  3769 18a50065188500a5...	+ADD32 d6, d0			; entry size
   241  3776 205a38             	jsr @room
   242  3779 9037               	bcc @ok
   243  377b a02400b738c8c817...	+TSTD32 D_GARBAGE
   244  3784 f026               	beq @om
   245  3786 d402d400           	+PUSH32 d0
   246  378a d41ad418           	+PUSH32 d6
   247  378e d41ed41c           	+PUSH32 d7
   248  3792 20b67e             	jsr gc
   249  3795 68851c68851e       	+POP32 d7
   250  379b 68851868851a       	+POP32 d6
   251  37a1 688500688502       	+POP32 d0
   252  37a7 205a38             	jsr @room
   253  37aa 9006               	bcc @ok
   254                          @om:
   255  37ac a901004ce31c       	+ERROR E_OM
   256                          @ok:
   257                          	; the new entry goes below any temporary strings still in use (an FN body making a
   258                          	; variable while the caller is half way through an expression); its size then covers
   259                          	; them too, so the table can still be walked
   260  37b2 a02000b7388520c8...	+LDD32 D_TMPPTR, a0
   261  37bf 38a520e5008520a5...	+SUB32 d0, a0
   262  37cc a01400b7388504c8...	+LDD32 D_VARBOT, d1
   263  37d9 38a504e5208504a5...	+SUB32 a0, d1
   264  37e6 a01400a5209738c8...	+STD32 a0, D_VARBOT
   265  37f3 a02000a5209738c8...	+STD32 a0, D_TMPPTR
   266  3800 a504               	lda d1
   267  3802 8720               	sta [a0]
   268  3804 a00200             	ldy #2
   269  3807 a506               	lda d1+2
   270  3809 9720               	sta [a0],y
   271  380b 202b36             	jsr xp_mkkey			; -> X = the name length
   272  380e a00400             	ldy #4
   273  3811 a580               	lda xp_key
   274  3813 9720               	sta [a0],y			; kind, name length
   275  3815 a00600             	ldy #6
   276  3818 e220               	+A8
   277                          @n:
   278  381a b740               	lda [t0],y
   279  381c 9720               	sta [a0],y
   280  381e c8                 	iny
   281  381f ca                 	dex
   282  3820 d0f8               	bne @n
   283  3822 c220               	+A16
   284  3824 201b37             	jsr vardata
   285  3827 a5248540a5268542   	+MOV32 a1, t0
   286  382f a5188544a51a8546   	+MOV32 d6, t1			; bytes to clear
   287  3837 a00000             	ldy #0
   288                          @z:
   289  383a a90000             	lda #0
   290  383d a646               	ldx t1+2
   291  383f f00c               	beq @lo
   292                          @zk:					; 64K at a time
   293  3841 9740               	sta [t0],y
   294  3843 c8                 	iny
   295  3844 c8                 	iny
   296  3845 d0fa               	bne @zk
   297  3847 e642               	inc t0+2
   298  3849 c646               	dec t1+2
   299  384b 80ed               	bra @z
   300                          @lo:
   301  384d a644               	ldx t1
   302  384f f008               	beq @r
   303                          @zl:
   304  3851 9740               	sta [t0],y
   305  3853 c8                 	iny
   306  3854 c8                 	iny
   307  3855 ca                 	dex
   308  3856 ca                 	dex
   309  3857 d0f8               	bne @zl
   310                          @r:
   311  3859 60                 	rts
   312                          @room:					; carry set if D0 bytes don't fit below the variables
   313  385a a02000b7388504c8...	+LDD32 D_TMPPTR, d1
   314  3867 a01c00             	ldy #D_STRTOP
   315  386a 38                 	sec
   316  386b a504               	lda d1
   317  386d f738               	sbc [a6],y
   318  386f 8504               	sta d1
   319  3871 c8                 	iny
   320  3872 c8                 	iny
   321  3873 a506               	lda d1+2
   322  3875 f738               	sbc [a6],y
   323  3877 8506               	sta d1+2
   324  3879 38a504e900018504...	+SUBI32 256, d1
   325  3888 900e               	bcc @no
   326  388a a506c502d004a504...	+CMP32 d0, d1
   327  3894 9002               	bcc @no
   328  3896 18                 	clc
   329  3897 60                 	rts
   330                          @no:
   331  3898 38                 	sec
   332  3899 60                 	rts
   333                          
   334                          ; subscripts in parentheses at A5, for the array D_NAME of kind D7. The caller makes
   335                          ; SUBBLK bytes on the stack: the values go there (up to 8, longs, at S+1 for the caller).
   336                          ; D6 = how many. Keeps the name and D7 (expressions in the subscripts can use other
   337                          ; variables). Block: +0 the values, +32 name length, +34 kind, +36 name, +68 count
   338                          SUBBLK		= 72
   339                          subscripts:
   340  389a a05e00b738         	+LDD D_NAMELEN
   341  389f 8323               	sta 3+32,s
   342  38a1 a51c               	lda d7
   343  38a3 8325               	sta 3+34,s
   344  38a5 204839             	jsr xp_blk
   345  38a8 a02400             	ldy #36
   346                          @sv:
   347  38ab b744               	lda [t1],y
   348  38ad 9740               	sta [t0],y
   349  38af c8                 	iny
   350  38b0 c8                 	iny
   351  38b1 c04400             	cpy #68
   352  38b4 d0f5               	bne @sv
   353  38b6 a90000             	lda #0
   354  38b9 8347               	sta 3+68,s
   355  38bb e634d002e636       	+INC32 a5			; the (
   356                          @l:
   357  38c1 20153c             	jsr eval
   358  38c4 18a5386980008520...	+LEAD D_VA, a0
   359  38d3 201575             	jsr toint
   360  38d6 a5000502           	+TST32 d0
   361  38da d00e               	bne @bs
   362  38dc a506               	lda d1+2
   363  38de c90001             	cmp #$0100
   364  38e1 b007               	bcs @bs
   365  38e3 a347               	lda 3+68,s
   366  38e5 c90800             	cmp #8
   367  38e8 9006               	bcc @k
   368                          @bs:
   369  38ea a90a004ce31c       	+ERROR E_BS
   370                          @k:
   371  38f0 204839             	jsr xp_blk
   372  38f3 a347               	lda 3+68,s
   373  38f5 0a                 	asl
   374  38f6 0a                 	asl
   375  38f7 a8                 	tay
   376  38f8 a504               	lda d1
   377  38fa 9740               	sta [t0],y
   378  38fc c8                 	iny
   379  38fd c8                 	iny
   380  38fe a506               	lda d1+2
   381  3900 9740               	sta [t0],y
   382  3902 a347               	lda 3+68,s
   383  3904 1a                 	inc
   384  3905 8347               	sta 3+68,s
   385  3907 20b60f             	jsr peek
   386  390a e634d002e636       	+INC32 a5
   387  3910 a500               	lda d0
   388  3912 29ff00             	and #$00ff
   389  3915 c92c00             	cmp #','
   390  3918 f0a7               	beq @l
   391  391a c92900             	cmp #')'
   392  391d d023               	bne @sn
   393  391f a323               	lda 3+32,s
   394  3921 a05e009738         	+STD D_NAMELEN
   395  3926 a325               	lda 3+34,s
   396  3928 851c               	sta d7
   397  392a 204839             	jsr xp_blk
   398  392d a02400             	ldy #36
   399                          @rs:
   400  3930 b740               	lda [t0],y
   401  3932 9744               	sta [t1],y
   402  3934 c8                 	iny
   403  3935 c8                 	iny
   404  3936 c04400             	cpy #68
   405  3939 d0f5               	bne @rs
   406  393b a347               	lda 3+68,s
   407  393d 8518               	sta d6
   408  393f 641a               	stz d6+2
   409  3941 60                 	rts
   410                          @sn:
   411  3942 a900004ce31c       	+ERROR E_SN
   412                          
   413                          ; (called by subscripts only) t0 = subscripts' block on the stack, t1 = A6+D_NAME-36
   414                          xp_blk:
   415  3948 3b                 	tsc
   416  3949 18                 	clc
   417  394a 690500             	adc #5
   418  394d 8540               	sta t0
   419  394f 6442               	stz t0+2
   420  3951 18a538693c008544...	+LEAD D_NAME-36, t1
   421  3960 60                 	rts
   422                          
   423                          ; D0 = D0 * D1 (the low 32 bits). keeps the other registers
   424                          xp_mullo:
   425  3961 a5008560a5028562   	+MOV32 d0, rt_x
   426  3969 a5048564a5068566   	+MOV32 d1, rt_y
   427  3971 20f600             	jsr rt_mulu32
   428  3974 a5688500a56a8502   	+MOV32 rt_r, d0
   429  397c 60                 	rts
   430                          
   431                          ; an assignment target at A5 (variable or array element) -> A1 data, D7 kind
   432                          target:
   433  397d 209035             	jsr getname
   434  3980 a734               	lda [a5]
   435  3982 29ff00             	and #$00ff
   436  3985 c92800             	cmp #'('
   437  3988 f003               	beq @a
   438  398a 4c4037             	jmp scalar
   439                          @a:
   440  398d a90100             	lda #1				; make the array if it isn't there
   441  3990 8514               	sta d5
   442  3992 6416               	stz d5+2
   443                          	; fall into arrayref
   444                          
   445                          ; an array element: D_NAME, kind D7, A5 at the (. The array has to have been made with
   446                          ; DIM (D5 isn't used any more)
   447                          ; -> A1 element, D7 kind
   448                          arrayref:
   449  3994 a514               	lda d5
   450  3996 48                 	pha
   451  3997 3b                 	tsc
   452  3998 38                 	sec
   453  3999 e94800             	sbc #SUBBLK
   454  399c 1b                 	tcs
   455  399d 209a38             	jsr subscripts
   456  39a0 a349               	lda SUBBLK+1,s
   457  39a2 8514               	sta d5
   458  39a4 a51c               	lda d7
   459  39a6 098000             	ora #$80
   460  39a9 851c               	sta d7
   461  39ab 206d36             	jsr findvar
   462  39ae d006               	bne @have
   463  39b0 a91a004ce31c       	+ERROR E_AN			; no DIM for it
   464                          @have:
   465  39b6 201b37             	jsr vardata			; A1 = ndims.w, counts
   466  39b9 a724               	lda [a1]
   467  39bb c518               	cmp d6
   468  39bd f006               	beq @nd
   469                          @bs:
   470  39bf a90a004ce31c       	+ERROR E_BS
   471                          @nd:
   472  39c5 18a5246902008524...	+ADDI32 2, a1
   473                          	; offset = ((i0 * c1 + i1) * c2 + i2) ...
   474  39d4 64006402           	+CLR32 d0
   475  39d8 3b                 	tsc
   476  39d9 1a                 	inc
   477  39da 8548               	sta t2				; the indexes
   478  39dc 644a               	stz t2+2
   479  39de 644c               	stz t3
   480                          @o:
   481  39e0 a724               	lda [a1]			; count
   482  39e2 8504               	sta d1
   483  39e4 a00200             	ldy #2
   484  39e7 b724               	lda [a1],y
   485  39e9 8506               	sta d1+2
   486  39eb 18a5246904008524...	+ADDI32 4, a1
   487  39fa a44c               	ldy t3				; index
   488  39fc b748               	lda [t2],y
   489  39fe 8508               	sta d2
   490  3a00 c8                 	iny
   491  3a01 c8                 	iny
   492  3a02 b748               	lda [t2],y
   493  3a04 850a               	sta d2+2
   494  3a06 a50ac506d004a508...	+CMP32 d1, d2
   495  3a10 b0ad               	bcs @bs
   496  3a12 206139             	jsr xp_mullo
   497  3a15 18a50065088500a5...	+ADD32 d2, d0
   498  3a22 a54c               	lda t3
   499  3a24 18                 	clc
   500  3a25 690400             	adc #4
   501  3a28 854c               	sta t3
   502  3a2a 4a                 	lsr
   503  3a2b 4a                 	lsr
   504  3a2c c518               	cmp d6
   505  3a2e d0b0               	bne @o
   506  3a30 a51c               	lda d7
   507  3a32 297f00             	and #$007f
   508  3a35 851c               	sta d7
   509  3a37 aa                 	tax
   510  3a38 bd3b37             	lda ksize,x
   511  3a3b 29ff00             	and #$00ff
   512  3a3e 8504               	sta d1
   513  3a40 6406               	stz d1+2
   514  3a42 206139             	jsr xp_mullo
   515  3a45 18a52465008524a5...	+ADD32 d0, a1
   516  3a52 3b                 	tsc
   517  3a53 18                 	clc
   518  3a54 694a00             	adc #SUBBLK+2
   519  3a57 1b                 	tcs
   520  3a58 60                 	rts
   521                          
   522                          ; make array D_NAME of kind D7 (bit 7 set or not) with D6 dimensions, counts at A2
   523                          makearray:
   524  3a59 a51c               	lda d7
   525  3a5b 098000             	ora #$80
   526  3a5e 851c               	sta d7
   527  3a60 a90100             	lda #1				; elements
   528  3a63 8510               	sta d4
   529  3a65 6412               	stz d4+2
   530  3a67 644c               	stz t3
   531                          @t:
   532  3a69 a44c               	ldy t3
   533  3a6b b728               	lda [a2],y
   534  3a6d 8564               	sta rt_y
   535  3a6f c8                 	iny
   536  3a70 c8                 	iny
   537  3a71 b728               	lda [a2],y
   538  3a73 8566               	sta rt_y+2
   539  3a75 0564               	ora rt_y
   540  3a77 f018               	beq @fc
   541  3a79 a5108560a5128562   	+MOV32 d4, rt_x
   542  3a81 20f600             	jsr rt_mulu32
   543  3a84 a56c               	lda rt_r+4
   544  3a86 056e               	ora rt_r+6
   545  3a88 d007               	bne @fc
   546  3a8a a56a               	lda rt_r+2
   547  3a8c c90001             	cmp #$0100
   548  3a8f 9006               	bcc @k
   549                          @fc:
   550  3a91 a906004ce31c       	+ERROR E_FC
   551                          @k:
   552  3a97 a5688510a56a8512   	+MOV32 rt_r, d4
   553  3a9f a54c               	lda t3
   554  3aa1 18                 	clc
   555  3aa2 690400             	adc #4
   556  3aa5 854c               	sta t3
   557  3aa7 4a                 	lsr
   558  3aa8 4a                 	lsr
   559  3aa9 c518               	cmp d6
   560  3aab d0bc               	bne @t
   561  3aad a51c               	lda d7
   562  3aaf 297f00             	and #$007f
   563  3ab2 aa                 	tax
   564  3ab3 bd3b37             	lda ksize,x
   565  3ab6 29ff00             	and #$00ff
   566  3ab9 8504               	sta d1
   567  3abb 6406               	stz d1+2
   568  3abd a5108500a5128502   	+MOV32 d4, d0
   569  3ac5 206139             	jsr xp_mullo			; bytes of elements
   570  3ac8 d41ad418           	+PUSH32 d6
   571  3acc d42ad428           	+PUSH32 a2
   572  3ad0 a518               	lda d6
   573  3ad2 0a                 	asl
   574  3ad3 0a                 	asl
   575  3ad4 1a                 	inc
   576  3ad5 1a                 	inc
   577  3ad6 18                 	clc
   578  3ad7 6500               	adc d0
   579  3ad9 8518               	sta d6				; data size
   580  3adb a502               	lda d0+2
   581  3add 690000             	adc #0
   582  3ae0 851a               	sta d6+2
   583  3ae2 205837             	jsr newvar
   584  3ae5 68852868852a       	+POP32 a2
   585  3aeb 68851868851a       	+POP32 d6
   586  3af1 a518               	lda d6
   587  3af3 8724               	sta [a1]
   588  3af5 18a5246902008524...	+ADDI32 2, a1
   589  3b04 a518               	lda d6
   590  3b06 0a                 	asl
   591  3b07 0a                 	asl
   592  3b08 854c               	sta t3
   593  3b0a a00000             	ldy #0
   594                          @c:
   595  3b0d b728               	lda [a2],y
   596  3b0f 9724               	sta [a1],y
   597  3b11 c8                 	iny
   598  3b12 c8                 	iny
   599  3b13 c44c               	cpy t3
   600  3b15 d0f6               	bne @c
   601  3b17 60                 	rts
   602                          
   603                          ; store VA in the variable at A1 of kind D7
   604                          assign:
   605  3b18 a51c               	lda d7
   606  3b1a c90400             	cmp #K_STR
   607  3b1d f079               	beq @str
   608  3b1f a08000b738         	+LDD D_VA
   609  3b24 c90300             	cmp #T_STR
   610  3b27 f07c               	beq @tm
   611  3b29 18a5386980008520...	+LEAD D_VA, a0
   612  3b38 a51c               	lda d7
   613  3b3a c90300             	cmp #K_FLT
   614  3b3d f03a               	beq @flt
   615  3b3f d426d424           	+PUSH32 a1
   616  3b43 d41ed41c           	+PUSH32 d7
   617  3b47 201575             	jsr toint
   618  3b4a 68851c68851e       	+POP32 d7
   619  3b50 688524688526       	+POP32 a1
   620  3b56 a00000             	ldy #0
   621  3b59 a51c               	lda d7
   622  3b5b c90100             	cmp #K_INT
   623  3b5e f00e               	beq @i32
   624  3b60 a500               	lda d0
   625  3b62 8724               	sta [a1]
   626  3b64 a00200             	ldy #2
   627  3b67 a502               	lda d0+2
   628  3b69 9724               	sta [a1],y
   629  3b6b a00400             	ldy #4
   630                          @i32:
   631  3b6e a504               	lda d1
   632  3b70 9724               	sta [a1],y
   633  3b72 c8                 	iny
   634  3b73 c8                 	iny
   635  3b74 a506               	lda d1+2
   636  3b76 9724               	sta [a1],y
   637  3b78 60                 	rts
   638                          @flt:
   639  3b79 d426d424           	+PUSH32 a1
   640  3b7d 206d75             	jsr toflt
   641  3b80 68852c68852e       	+POP32 a3
   642  3b86 18a5386984008520...	+LEAD D_VA+4, a0
   643  3b95 4c4574             	jmp fcopy
   644                          @str:
   645  3b98 a08000b738         	+LDD D_VA
   646  3b9d c90300             	cmp #T_STR
   647  3ba0 d003               	bne @tm
   648  3ba2 4c147d             	jmp strassign
   649                          @tm:
   650  3ba5 a903004ce31c       	+ERROR E_TM
   651                          
   652                          ; load the variable at A1 of kind D7 into VA
   653                          loadvar:
   654  3bab 18a5386980008520...	+LEAD D_VA, a0
   655  3bba a51c               	lda d7
   656  3bbc c90100             	cmp #K_INT
   657  3bbf f039               	beq @i32
   658  3bc1 a20800             	ldx #8
   659  3bc4 a00100             	ldy #T_INT
   660  3bc7 c90400             	cmp #K_STR
   661  3bca d003               	bne @nf
   662  3bcc a00300             	ldy #T_STR
   663                          @nf:
   664  3bcf c90300             	cmp #K_FLT
   665  3bd2 d006               	bne @cp
   666  3bd4 a00200             	ldy #T_FLT
   667  3bd7 a20a00             	ldx #10
   668                          @cp:
   669  3bda 98                 	tya
   670  3bdb 8720               	sta [a0]			; the type
   671  3bdd 18a5386984008540...	+LEAD D_VA+4, t0
   672  3bec a00000             	ldy #0
   673                          @l:
   674  3bef b724               	lda [a1],y
   675  3bf1 9740               	sta [t0],y
   676  3bf3 c8                 	iny
   677  3bf4 c8                 	iny
   678  3bf5 ca                 	dex
   679  3bf6 ca                 	dex
   680  3bf7 d0f6               	bne @l
   681  3bf9 60                 	rts
   682                          @i32:
   683  3bfa a724               	lda [a1]
   684  3bfc 8504               	sta d1
   685  3bfe a00200             	ldy #2
   686  3c01 b724               	lda [a1],y
   687  3c03 8506               	sta d1+2
   688  3c05 a20000             	ldx #0
   689  3c08 c90080             	cmp #$8000
   690  3c0b 9001               	bcc @p
   691  3c0d ca                 	dex
   692                          @p:
   693  3c0e 8600               	stx d0
   694  3c10 8602               	stx d0+2
   695  3c12 4ce280             	jmp setint
   696                          
   697                          ; ---------------------------------------------------------------- expressions
   698                          
   699                          ; evaluate the expression at A5 into VA
   700                          eval:
   701  3c15 3b                 	tsc
   702  3c16 c90020             	cmp #STKLIMIT
   703  3c19 b006               	bcs ex_xor
   704  3c1b a90e004ce31c       	+ERROR E_ST
   705                          
   706                          ex_xor:
   707  3c21 a20000             	ldx #xp_dxor-xp_d
   708  3c24 8021               	bra xp_level
   709                          ex_or:
   710  3c26 a20800             	ldx #xp_dor-xp_d
   711  3c29 801c               	bra xp_level
   712                          ex_and:
   713  3c2b a21000             	ldx #xp_dand-xp_d
   714  3c2e 8017               	bra xp_level
   715                          ex_add:
   716  3c30 a21800             	ldx #xp_dadd-xp_d
   717  3c33 8012               	bra xp_level
   718                          ex_mod:
   719  3c35 a22000             	ldx #xp_dmod-xp_d
   720  3c38 800d               	bra xp_level
   721                          ex_idiv:
   722  3c3a a22800             	ldx #xp_didiv-xp_d
   723  3c3d 8008               	bra xp_level
   724                          ex_mul:
   725  3c3f a23000             	ldx #xp_dmul-xp_d
   726  3c42 8003               	bra xp_level
   727                          ex_pow:
   728  3c44 a23800             	ldx #xp_dpow-xp_d
   729                          	; fall into xp_level
   730                          
   731                          ; a level of binary operators: X = its descriptor in xp_d. left operand, then while one of
   732                          ; the level's operators follows: push VA, the right operand, VA = VB op VA
   733                          xp_level:
   734  3c47 da                 	phx
   735  3c48 fcaa3c             	jsr (xp_d,x)
   736                          @l:
   737  3c4b 20b60f             	jsr peek
   738  3c4e a301               	lda 1,s
   739  3c50 aa                 	tax
   740  3c51 a500               	lda d0
   741  3c53 29ff00             	and #$00ff
   742  3c56 8540               	sta t0
   743  3c58 bdae3c             	lda xp_d+4,x
   744  3c5b 29ff00             	and #$00ff
   745  3c5e c540               	cmp t0
   746  3c60 f00f               	beq @o1
   747  3c62 bdb03c             	lda xp_d+6,x
   748  3c65 29ff00             	and #$00ff
   749  3c68 c540               	cmp t0
   750  3c6a d03c               	bne @r
   751  3c6c bdb13c             	lda xp_d+7,x
   752  3c6f 8003               	bra @o
   753                          @o1:
   754  3c71 bdaf3c             	lda xp_d+5,x
   755                          @o:
   756  3c74 29ff00             	and #$00ff
   757  3c77 48                 	pha				; the operator
   758  3c78 e634d002e636       	+INC32 a5
   759  3c7e a08e00b738488888...	+PUSHVA
   760  3c8b a313               	lda 16+2+1,s			; the level (under VA and the operator)
   761  3c8d aa                 	tax
   762  3c8e fcac3c             	jsr (xp_d+2,x)
   763  3c91 a09000689738c8c8...	+POPVB
   764  3c9e 68                 	pla
   765  3c9f 8500               	sta d0
   766  3ca1 6402               	stz d0+2
   767  3ca3 20f83f             	jsr binop
   768  3ca6 80a3               	bra @l
   769                          @r:
   770  3ca8 fa                 	plx
   771  3ca9 60                 	rts
   772                          
   773                          ; the levels: left operand, right operand, then two operator characters with their
   774                          ; OP_ codes (the same one twice when the level has one operator)
   775                          xp_d:
   776                          xp_dxor:
   777  3caa 263c263c           	!word ex_or, ex_or
   778  3cae c60ac60a           	!byte TK_XOR, OP_XOR, TK_XOR, OP_XOR
   779                          xp_dor:
   780  3cb2 2b3c2b3c           	!word ex_and, ex_and
   781  3cb6 c509c509           	!byte TK_OR, OP_OR, TK_OR, OP_OR
   782                          xp_dand:
   783  3cba ea3cea3c           	!word ex_not, ex_not
   784  3cbe c408c408           	!byte TK_AND, OP_AND, TK_AND, OP_AND
   785                          xp_dadd:
   786  3cc2 353c353c           	!word ex_mod, ex_mod
   787  3cc6 2b012d02           	!byte '+', OP_ADD, '-', OP_SUB
   788                          xp_dmod:
   789  3cca 3a3c3a3c           	!word ex_idiv, ex_idiv
   790  3cce c806c806           	!byte TK_MOD, OP_MOD, TK_MOD, OP_MOD
   791                          xp_didiv:
   792  3cd2 3f3c3f3c           	!word ex_mul, ex_mul
   793  3cd6 5c055c05           	!byte 92, OP_IDIV, 92, OP_IDIV	; backslash
   794                          xp_dmul:
   795  3cda a43da43d           	!word ex_neg, ex_neg
   796  3cde 2a032f04           	!byte '*', OP_MUL, '/', OP_DIV
   797                          xp_dpow:
   798  3ce2 2c3ea93d           	!word primary, powarg		; the right side of ^ can have a sign (2^-1)
   799  3ce6 5e075e07           	!byte '^', OP_POW, '^', OP_POW
   800                          
   801                          ex_not:
   802  3cea 20b60f             	jsr peek
   803  3ced a500               	lda d0
   804  3cef 29ff00             	and #$00ff
   805  3cf2 c9c700             	cmp #TK_NOT
   806  3cf5 d03a               	bne ex_rel
   807  3cf7 e634d002e636       	+INC32 a5
   808  3cfd 20ea3c             	jsr ex_not
   809  3d00 18a5386980008520...	+LEAD D_VA, a0
   810  3d0f 201575             	jsr toint
   811  3d12 a50049ffff8500a5...	+NOT32 d0
   812  3d20 a50449ffff8504a5...	+NOT32 d1
   813  3d2e 4ce280             	jmp setint
   814                          
   815                          ex_rel:
   816  3d31 20303c             	jsr ex_add
   817                          @l:
   818  3d34 20b60f             	jsr peek
   819  3d37 a20000             	ldx #0				; mask
   820  3d3a a500               	lda d0
   821                          @o:
   822  3d3c 29ff00             	and #$00ff
   823  3d3f c93d00             	cmp #'='
   824  3d42 d006               	bne @lt
   825  3d44 8a                 	txa
   826  3d45 090100             	ora #1
   827  3d48 8014               	bra @n
   828                          @lt:
   829  3d4a c93c00             	cmp #'<'
   830  3d4d d006               	bne @gt
   831  3d4f 8a                 	txa
   832  3d50 090200             	ora #2
   833  3d53 8009               	bra @n
   834                          @gt:
   835  3d55 c93e00             	cmp #'>'
   836  3d58 d00f               	bne @e
   837  3d5a 8a                 	txa
   838  3d5b 090400             	ora #4
   839                          @n:
   840  3d5e aa                 	tax
   841  3d5f e634d002e636       	+INC32 a5
   842  3d65 a734               	lda [a5]
   843  3d67 80d3               	bra @o
   844                          @e:
   845  3d69 8a                 	txa
   846  3d6a f031               	beq @r
   847  3d6c c90700             	cmp #7				; <=> isn't an operator
   848  3d6f f02d               	beq @sn
   849  3d71 48                 	pha
   850  3d72 a08e00b738488888...	+PUSHVA
   851  3d7f 20303c             	jsr ex_add
   852  3d82 a09000689738c8c8...	+POPVB
   853  3d8f 68                 	pla
   854  3d90 18                 	clc
   855  3d91 691000             	adc #OP_REL
   856  3d94 8500               	sta d0
   857  3d96 6402               	stz d0+2
   858  3d98 20f83f             	jsr binop
   859  3d9b 8097               	bra @l
   860                          @r:
   861  3d9d 60                 	rts
   862                          @sn:
   863  3d9e a900004ce31c       	+ERROR E_SN
   864                          
   865                          ; unary minus binds less tightly than ^ (-2^2 is -4)
   866                          ex_neg:
   867  3da4 a2443c             	ldx #ex_pow
   868  3da7 8003               	bra xp_sign
   869                          powarg:					; the right side of ^ can have a sign (2^-1)
   870  3da9 a22c3e             	ldx #primary
   871                          	; fall into xp_sign
   872                          
   873                          ; signs, then the operand: X = the routine for the operand without a sign
   874                          xp_sign:
   875  3dac ca                 	dex
   876  3dad da                 	phx				; rts goes to it
   877                          @l:
   878  3dae 20b60f             	jsr peek
   879  3db1 a500               	lda d0
   880  3db3 29ff00             	and #$00ff
   881  3db6 c92b00             	cmp #'+'
   882  3db9 d008               	bne @m
   883  3dbb e634d002e636       	+INC32 a5
   884  3dc1 80eb               	bra @l
   885                          @m:
   886  3dc3 c92d00             	cmp #'-'
   887  3dc6 f001               	beq @n
   888  3dc8 60                 	rts				; to the routine
   889                          @n:
   890  3dc9 e634d002e636       	+INC32 a5
   891  3dcf a301               	lda 1,s
   892  3dd1 aa                 	tax
   893  3dd2 e8                 	inx
   894  3dd3 20ac3d             	jsr xp_sign
   895  3dd6 68                 	pla
   896                          	; fall into negva
   897                          
   898                          ; VA = -VA
   899                          negva:
   900  3dd7 a08000b738         	+LDD D_VA
   901  3ddc c90100             	cmp #T_INT
   902  3ddf d032               	bne @f
   903  3de1 18a5386980008520...	+LEAD D_VA, a0
   904  3df0 201575             	jsr toint
   905  3df3 38                 	sec
   906  3df4 a90000             	lda #0
   907  3df7 e504               	sbc d1
   908  3df9 8504               	sta d1
   909  3dfb a90000             	lda #0
   910  3dfe e506               	sbc d1+2
   911  3e00 8506               	sta d1+2
   912  3e02 a90000             	lda #0
   913  3e05 e500               	sbc d0
   914  3e07 8500               	sta d0
   915  3e09 a90000             	lda #0
   916  3e0c e502               	sbc d0+2
   917  3e0e 8502               	sta d0+2
   918  3e10 4ce280             	jmp setint
   919                          @f:
   920  3e13 c90200             	cmp #T_FLT
   921  3e16 d00e               	bne @tm
   922  3e18 a08d00             	ldy #D_VA+13			; the sign is the top bit of the last byte
   923  3e1b e220               	+A8
   924  3e1d b738               	lda [a6],y
   925  3e1f 4980               	eor #$80
   926  3e21 9738               	sta [a6],y
   927  3e23 c220               	+A16
   928  3e25 60                 	rts
   929                          @tm:
   930  3e26 a903004ce31c       	+ERROR E_TM
   931                          
   932                          primary:
   933  3e2c 3b                 	tsc
   934  3e2d c90020             	cmp #STKLIMIT
   935  3e30 9029               	bcc @st
   936  3e32 20b60f             	jsr peek
   937  3e35 a500               	lda d0
   938  3e37 29ff00             	and #$00ff
   939  3e3a 202136             	jsr xp_digit
   940  3e3d 9028               	bcc @num
   941  3e3f c92e00             	cmp #'.'
   942  3e42 f023               	beq @num
   943  3e44 c92600             	cmp #'&'
   944  3e47 f01e               	beq @num
   945  3e49 c92200             	cmp #34
   946  3e4c f031               	beq @str
   947  3e4e c92800             	cmp #'('
   948  3e51 f067               	beq @par
   949  3e53 201436             	jsr xp_alpha
   950  3e56 9073               	bcc @var
   951  3e58 4cff3e             	jmp xp_ptok
   952                          @st:
   953  3e5b a90e004ce31c       	+ERROR E_ST
   954                          @sn:
   955  3e61 a900004ce31c       	+ERROR E_SN
   956                          @num:
   957  3e67 a5348520a5368522   	+MOV32 a5, a0
   958  3e6f 201879             	jsr parsenum
   959  3e72 a500               	lda d0
   960  3e74 30eb               	bmi @sn				; D0 = -1: not a number
   961  3e76 a5208534a5228536   	+MOV32 a0, a5
   962  3e7e 60                 	rts
   963                          @str:
   964  3e7f e634d002e636       	+INC32 a5
   965  3e85 a5348500a5368502   	+MOV32 a5, d0			; the pointer
   966  3e8d a00000             	ldy #0
   967                          @sl:
   968  3e90 b734               	lda [a5],y
   969  3e92 29ff00             	and #$00ff
   970  3e95 f00c               	beq @se
   971  3e97 c8                 	iny
   972  3e98 c92200             	cmp #34
   973  3e9b d0f3               	bne @sl
   974  3e9d 88                 	dey				; the closing quote isn't part of it
   975  3e9e 8404               	sty d1
   976  3ea0 c8                 	iny
   977  3ea1 8002               	bra @sz
   978                          @se:
   979  3ea3 8404               	sty d1
   980                          @sz:
   981  3ea5 6406               	stz d1+2
   982  3ea7 98                 	tya
   983  3ea8 18                 	clc
   984  3ea9 6534               	adc a5
   985  3eab 8534               	sta a5
   986  3ead a536               	lda a5+2
   987  3eaf 690000             	adc #0
   988  3eb2 8536               	sta a5+2
   989  3eb4 a90300             	lda #T_STR
   990  3eb7 4c733f             	jmp xp_setv
   991                          @par:
   992  3eba e634d002e636       	+INC32 a5
   993  3ec0 20153c             	jsr eval
   994  3ec3 a92900             	lda #')'
   995  3ec6 8500               	sta d0
   996  3ec8 4cc70f             	jmp expect
   997                          @var:
   998  3ecb 209035             	jsr getname
   999  3ece a734               	lda [a5]
  1000  3ed0 29ff00             	and #$00ff
  1001  3ed3 c92800             	cmp #'('
  1002  3ed6 d00a               	bne @scalar
  1003  3ed8 6414               	stz d5
  1004  3eda 6416               	stz d5+2
  1005  3edc 209439             	jsr arrayref
  1006  3edf 4cab3b             	jmp loadvar
  1007                          @scalar:
  1008  3ee2 206d36             	jsr findvar
  1009  3ee5 f006               	beq @zero
  1010  3ee7 201b37             	jsr vardata
  1011  3eea 4cab3b             	jmp loadvar
  1012                          @zero:
  1013  3eed 18a53869b0008524...	+LEAD D_VZERO, a1		; a variable that doesn't exist yet reads as 0 or ""
  1014  3efc 4cab3b             	jmp loadvar
  1015                          
  1016                          ; primary: a token (a function, CALL, LOMEM, HIMEM, FN, a two byte token)
  1017                          xp_ptok:
  1018  3eff c9cd00             	cmp #TK_FIRSTFN
  1019  3f02 9013               	bcc @kw
  1020  3f04 c9f900             	cmp #TK_LASTFN+1
  1021  3f07 b03a               	bcs @ext
  1022  3f09 e634d002e636       	+INC32 a5
  1023  3f0f e9cc00             	sbc #TK_FIRSTFN-1		; carry is clear
  1024  3f12 0a                 	asl
  1025  3f13 aa                 	tax
  1026  3f14 7ca03f             	jmp (fntab,x)
  1027                          @kw:
  1028  3f17 e634d002e636       	+INC32 a5
  1029  3f1d c9a400             	cmp #TK_CALL
  1030  3f20 d003               	bne @k1
  1031  3f22 4c1289             	jmp fn_call
  1032                          @k1:
  1033  3f25 c9ad00             	cmp #TK_LOMEM
  1034  3f28 d003               	bne @k2
  1035  3f2a 4cf288             	jmp fn_lomem
  1036                          @k2:
  1037  3f2d c9ae00             	cmp #TK_HIMEM
  1038  3f30 d003               	bne @k3
  1039  3f32 4cfd88             	jmp fn_himem
  1040                          @k3:
  1041  3f35 c9cc00             	cmp #TK_FN
  1042  3f38 d003               	bne @sn
  1043  3f3a 4c0b53             	jmp fn_user
  1044                          @sn:
  1045  3f3d a900004ce31c       	+ERROR E_SN
  1046                          ; a two byte token in an expression
  1047                          @ext:
  1048  3f43 c9ff00             	cmp #TK_EXT
  1049  3f46 d0f5               	bne @sn
  1050  3f48 e634d002e636       	+INC32 a5
  1051  3f4e a734               	lda [a5]
  1052  3f50 29ff00             	and #$00ff
  1053  3f53 e634d002e636       	+INC32 a5
  1054  3f59 c91300             	cmp #TX_TEXTWIDTH
  1055  3f5c d003               	bne @x1
  1056  3f5e 4ce573             	jmp fn_textwidth
  1057                          @x1:
  1058  3f61 c90200             	cmp #TX_FIRSTFN
  1059  3f64 90d7               	bcc @sn
  1060  3f66 c90c00             	cmp #TX_LASTFN+1
  1061  3f69 b0d2               	bcs @sn
  1062  3f6b e90100             	sbc #TX_FIRSTFN-1		; carry is clear
  1063  3f6e 0a                 	asl
  1064  3f6f aa                 	tax
  1065  3f70 7c8c3f             	jmp (fntab2,x)
  1066                          
  1067                          
  1068                          ; VA = type A, data D0:D1 (8 bytes)
  1069                          xp_setv:
  1070  3f73 a08000             	ldy #D_VA
  1071  3f76 9738               	sta [a6],y
  1072  3f78 a20000             	ldx #0
  1073  3f7b a08400             	ldy #D_VA+4
  1074                          @l:
  1075  3f7e b500               	lda d0,x
  1076  3f80 9738               	sta [a6],y
  1077  3f82 c8                 	iny
  1078  3f83 c8                 	iny
  1079  3f84 e8                 	inx
  1080  3f85 e8                 	inx
  1081  3f86 e00800             	cpx #8
  1082  3f89 d0f3               	bne @l
  1083  3f8b 60                 	rts
  1084                          
  1085                          fntab2:
  1086  3f8c e386558663866a86...	!word fn_time,fn_tyear,fn_tmonth,fn_tdom,fn_tdow,fn_thour,fn_tminute,fn_tsecond
  1087  3f9c 5c868d86           	!word fn_tms,fn_tepoch
  1088                          
  1089                          fntab:
  1090  3fa0 f28137828a829482...	!word fn_sgn,fn_int,fn_fix,fn_abs,fn_sqr,fn_rnd,fn_log,fn_log
  1091  3fb0 d782e282ea82f282...	!word fn_log10,fn_exp,fn_sin,fn_cos,fn_tan,fn_atn,fn_asn,fn_acs
  1092  3fc0 1483d087b388cb88...	!word fn_pi,fn_root,fn_peek,fn_fre,fn_len,fn_asc,fn_val,fn_chr
  1093  3fd0 fc89988aa78ad38a...	!word fn_str,fn_left,fn_right,fn_mid,fn_hex,fn_dec,fn_instr
  1094  3fde c28d328e448e498e...	!word fn_string,fn_space,fn_ucase,fn_lcase,fn_inkey,fn_pos,fn_cint,fn_err,fn_erl,fn_rndbyte,fn_irnd
  1095  3ff4 73971d98           	!word fn_eof,fn_lof
  1096                          
  1097                          ; ---------------------------------------------------------------- operators
  1098                          
  1099                          ; VA = VB op VA, D0 = the operator (D7 = it too, as on the 68000). The operator stays on
  1100                          ; the stack (3,s in xp_bop) so no callee has to keep D7
  1101                          binop:
  1102  3ff8 a500               	lda d0
  1103  3ffa 851c               	sta d7
  1104  3ffc 641e               	stz d7+2
  1105  3ffe 48                 	pha
  1106  3fff 200440             	jsr xp_bop
  1107  4002 68                 	pla
  1108  4003 60                 	rts
  1109                          
  1110                          xp_bop:
  1111  4004 a08000b738         	+LDD D_VA
  1112  4009 aa                 	tax
  1113  400a a09000b738         	+LDD D_VB
  1114  400f c90300             	cmp #T_STR
  1115  4012 d003               	bne @ns
  1116  4014 4c4e41             	jmp @str
  1117                          @ns:
  1118  4017 e00300             	cpx #T_STR
  1119  401a d003               	bne @nt
  1120  401c 4c6e41             	jmp @tm
  1121                          @nt:
  1122  401f 8544               	sta t1				; VB's type
  1123  4021 8640               	stx t0				; VA's
  1124  4023 a303               	lda 3,s
  1125  4025 c91000             	cmp #OP_REL
  1126  4028 b00e               	bcs @mixed
  1127  402a aa                 	tax
  1128  402b bd8741             	lda xp_cls-1,x
  1129  402e 29ff00             	and #$00ff
  1130  4031 f005               	beq @mixed
  1131  4033 4a                 	lsr
  1132  4034 b06d               	bcs @float
  1133  4036 800e               	bra @int
  1134                          @mixed:
  1135  4038 a540               	lda t0				; + - * and comparisons: integers if both are
  1136  403a c90100             	cmp #T_INT
  1137  403d d064               	bne @float
  1138  403f a544               	lda t1
  1139  4041 c90100             	cmp #T_INT
  1140  4044 d05d               	bne @float
  1141                          @int:
  1142  4046 18a5386990008520...	+LEAD D_VB, a0
  1143  4055 201575             	jsr toint
  1144  4058 d402d400           	+PUSH32 d0
  1145  405c d406d404           	+PUSH32 d1
  1146  4060 18a5386980008520...	+LEAD D_VA, a0
  1147  406f 201575             	jsr toint
  1148  4072 a5008508a502850a   	+MOV32 d0, d2
  1149  407a a504850ca506850e   	+MOV32 d1, d3
  1150  4082 688504688506       	+POP32 d1
  1151  4088 688500688502       	+POP32 d0
  1152                          	; D0:D1 = left, D2:D3 = right
  1153  408e a303               	lda 3,s
  1154  4090 c91000             	cmp #OP_REL
  1155  4093 b008               	bcs @icmp
  1156  4095 0a                 	asl
  1157  4096 aa                 	tax
  1158  4097 fc9741             	jsr (xp_it-2,x)
  1159  409a 4ce280             	jmp setint
  1160                          @icmp:
  1161  409d 20b075             	jsr cmp64
  1162  40a0 829300             	brl @relres
  1163                          @float:
  1164  40a3 18a5386990008520...	+LEAD D_VB, a0
  1165  40b2 206d75             	jsr toflt
  1166  40b5 18a5386980008520...	+LEAD D_VA, a0
  1167  40c4 206d75             	jsr toflt
  1168  40c7 a09400             	ldy #D_VB+4
  1169  40ca a20000             	ldx #0
  1170  40cd 207441             	jsr xp_tofp
  1171  40d0 a08400             	ldy #D_VA+4
  1172  40d3 a21000             	ldx #FPARG-FPACC
  1173  40d6 207441             	jsr xp_tofp
  1174  40d9 a303               	lda 3,s
  1175  40db c91000             	cmp #OP_REL
  1176  40de b043               	bcs @fcmp
  1177  40e0 aa                 	tax
  1178  40e1 bd9141             	lda xp_ft-1,x
  1179  40e4 29ff00             	and #$00ff
  1180  40e7 aa                 	tax
  1181  40e8 e220               	+A8
  1182  40ea a920               	lda #X
  1183  40ec 9f00fc1b           	sta IO,x
  1184  40f0 c220               	+A16
  1185  40f2 a303               	lda 3,s
  1186  40f4 c90400             	cmp #OP_DIV
  1187  40f7 d009               	bne @fk
  1188  40f9 afbffc1b           	lda FPCOND
  1189  40fd 298000             	and #$0080
  1190  4100 d066               	bne @dz
  1191                          @fk:
  1192  4102 20b774             	jsr fcheck
  1193  4105 a20000             	ldx #0
  1194  4108 a08400             	ldy #D_VA+4
  1195                          @fc:
  1196  410b bfe0fc1b           	lda FPACC,x
  1197  410f 9738               	sta [a6],y
  1198  4111 c8                 	iny
  1199  4112 c8                 	iny
  1200  4113 e8                 	inx
  1201  4114 e8                 	inx
  1202  4115 e00a00             	cpx #10
  1203  4118 d0f1               	bne @fc
  1204  411a a90200             	lda #T_FLT
  1205  411d a080009738         	+STD D_VA
  1206  4122 60                 	rts
  1207                          @fcmp:
  1208  4123 e220               	+A8
  1209  4125 a920               	lda #X
  1210  4127 8f4ffc1b           	sta FP_CMP
  1211  412b c220               	+A16
  1212  412d afbffc1b           	lda FPCOND
  1213  4131 29ff00             	and #$00ff
  1214  4134 8510               	sta d4
  1215                          @relres:
  1216                          	; D4 = what was found (1 equal, 2 less, 4 greater); the operator wants op-OP_REL
  1217  4136 a303               	lda 3,s
  1218  4138 38                 	sec
  1219  4139 e91000             	sbc #OP_REL
  1220  413c 2510               	and d4
  1221  413e f003               	beq @z
  1222  4140 a9ffff             	lda #$ffff
  1223                          @z:
  1224  4143 8500               	sta d0
  1225  4145 8502               	sta d0+2
  1226  4147 8504               	sta d1
  1227  4149 8506               	sta d1+2
  1228  414b 4ce280             	jmp setint
  1229                          @str:
  1230  414e e00300             	cpx #T_STR
  1231  4151 d01b               	bne @tm
  1232  4153 a303               	lda 3,s
  1233  4155 c90100             	cmp #OP_ADD
  1234  4158 d003               	bne @s1
  1235  415a 4c4a7c             	jmp concat
  1236                          @s1:
  1237  415d c91000             	cmp #OP_REL
  1238  4160 900c               	bcc @tm
  1239  4162 20e675             	jsr strcmp
  1240  4165 82ceff             	brl @relres
  1241                          @dz:
  1242  4168 a905004ce31c       	+ERROR E_DZ
  1243                          @tm:
  1244  416e a903004ce31c       	+ERROR E_TM
  1245                          
  1246                          ; 10 bytes from D_xx(A6) (Y) to FPACC+X (X = 0 or 16 for FPARG)
  1247                          xp_tofp:
  1248  4174 b738               	lda [a6],y
  1249  4176 9fe0fc1b           	sta FPACC,x
  1250  417a c8                 	iny
  1251  417b c8                 	iny
  1252  417c e8                 	inx
  1253  417d e8                 	inx
  1254  417e 8a                 	txa
  1255  417f 290f00             	and #$000f
  1256  4182 c90a00             	cmp #10
  1257  4185 d0ed               	bne xp_tofp
  1258  4187 60                 	rts
  1259                          
  1260                          ; how each operator 1-10 is done: 0 integers if both are, 1 float, 2 integers
  1261                          xp_cls:
  1262  4188 0000000102020102...	!byte 0,0,0,1,2,2,1,2,2,2
  1263                          
  1264                          ; the FP command for + - * / and ^ (the low byte of its address)
  1265                          xp_ft:
  1266  4192 4445424300004e     	!byte <FP_ADD,<FP_SUB,<FP_MUL,<FP_DIV,0,0,<FP_POW
  1267                          
  1268                          ; integer operations: D0:D1 = D0:D1 op D2:D3
  1269                          xp_it:
  1270  4199 ad41c74185760000...	!word xp_iadd,xp_isub,mul64,0,divs64,xp_imod,0,xp_iand,xp_ior,xp_ixor
  1271                          
  1272                          xp_iadd:
  1273  41ad 18                 	clc
  1274  41ae a504               	lda d1
  1275  41b0 650c               	adc d3
  1276  41b2 8504               	sta d1
  1277  41b4 a506               	lda d1+2
  1278  41b6 650e               	adc d3+2
  1279  41b8 8506               	sta d1+2
  1280  41ba a500               	lda d0
  1281  41bc 6508               	adc d2
  1282  41be 8500               	sta d0
  1283  41c0 a502               	lda d0+2
  1284  41c2 650a               	adc d2+2
  1285  41c4 8502               	sta d0+2
  1286  41c6 60                 	rts
  1287                          xp_isub:
  1288  41c7 38                 	sec
  1289  41c8 a504               	lda d1
  1290  41ca e50c               	sbc d3
  1291  41cc 8504               	sta d1
  1292  41ce a506               	lda d1+2
  1293  41d0 e50e               	sbc d3+2
  1294  41d2 8506               	sta d1+2
  1295  41d4 a500               	lda d0
  1296  41d6 e508               	sbc d2
  1297  41d8 8500               	sta d0
  1298  41da a502               	lda d0+2
  1299  41dc e50a               	sbc d2+2
  1300  41de 8502               	sta d0+2
  1301  41e0 60                 	rts
  1302                          xp_imod:
  1303  41e1 200977             	jsr divs64
  1304  41e4 a5088500a50a8502   	+MOV32 d2, d0
  1305  41ec a50c8504a50e8506   	+MOV32 d3, d1
  1306  41f4 60                 	rts
  1307                          xp_iand:
  1308  41f5 a20600             	ldx #6
  1309                          @l:
  1310  41f8 b500               	lda d0,x
  1311  41fa 3508               	and d2,x
  1312  41fc 9500               	sta d0,x
  1313  41fe ca                 	dex
  1314  41ff ca                 	dex
  1315  4200 10f6               	bpl @l
  1316  4202 60                 	rts
  1317                          xp_ior:
  1318  4203 a20600             	ldx #6
  1319                          @l:
  1320  4206 b500               	lda d0,x
  1321  4208 1508               	ora d2,x
  1322  420a 9500               	sta d0,x
  1323  420c ca                 	dex
  1324  420d ca                 	dex
  1325  420e 10f6               	bpl @l
  1326  4210 60                 	rts
  1327                          xp_ixor:
  1328  4211 a20600             	ldx #6
  1329                          @l:
  1330  4214 b500               	lda d0,x
  1331  4216 5508               	eor d2,x
  1332  4218 9500               	sta d0,x
  1333  421a ca                 	dex
  1334  421b ca                 	dex
  1335  421c 10f6               	bpl @l
  1336  421e 60                 	rts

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
    65  421f a504               	lda d1
    66  4221 48                 	pha
    67  4222 a500               	lda d0
    68  4224 48                 	pha
    69  4225 a90000             	lda #0
    70  4228 a0e001             	ldy #D_GCNT
    71  422b 9738               	sta [a6],y
    72  422d a92800             	lda #'('
    73  4230 207242             	jsr gf_skip
    74  4233 48                 	pha				; S+1 parentheses?, S+3 fewest, S+5 most
    75                          @l:
    76  4234 208c42             	jsr gf_int32
    77  4237 a0e001             	ldy #D_GCNT
    78  423a b738               	lda [a6],y
    79  423c c305               	cmp 5,s
    80  423e b02c               	bcs @sn				; too many
    81  4240 1a                 	inc
    82  4241 9738               	sta [a6],y
    83  4243 3a                 	dec
    84  4244 0a                 	asl
    85  4245 0a                 	asl
    86  4246 69c001             	adc #D_GARG
    87  4249 a8                 	tay
    88  424a 20a442             	jsr gf_std1
    89  424d a92c00             	lda #','
    90  4250 207242             	jsr gf_skip
    91  4253 d0df               	bne @l
    92  4255 68                 	pla
    93  4256 f008               	beq @c
    94  4258 a92900850020c70f   	+EXPECT ')'
    95                          @c:
    96  4260 a0e001             	ldy #D_GCNT
    97  4263 b738               	lda [a6],y
    98  4265 c301               	cmp 1,s
    99  4267 fa                 	plx
   100  4268 fa                 	plx
   101  4269 9001               	bcc @sn
   102  426b 60                 	rts
   103                          @sn:
   104  426c a900004ce31c       	+ERROR E_SN
   105                          
   106                          ; A = a character: if it's next (after spaces), take it and return A = 1 (Z clear),
   107                          ; otherwise A = 0 (Z set)
   108                          gf_skip:
   109  4272 48                 	pha
   110  4273 20b60f             	jsr peek
   111  4276 68                 	pla
   112  4277 4500               	eor d0
   113  4279 29ff00             	and #$00ff
   114  427c d00a               	bne @n
   115  427e e634d002e636       	+INC32 a5
   116  4284 a90100             	lda #1
   117  4287 60                 	rts
   118                          @n:
   119  4288 a90000             	lda #0
   120  428b 60                 	rts
   121                          
   122                          ; a whole number that fits in 32 bits (signed) -> D1
   123                          gf_int32:
   124  428c 204b80             	jsr evalint
   125  428f a506               	lda d1+2
   126  4291 0a                 	asl
   127  4292 a90000             	lda #0
   128  4295 9001               	bcc @p
   129  4297 3a                 	dec
   130                          @p:
   131  4298 c500               	cmp d0
   132  429a d005               	bne @fc
   133  429c c502               	cmp d0+2
   134  429e d001               	bne @fc
   135  42a0 60                 	rts
   136                          @fc:
   137  42a1 4c6581             	jmp fcerr
   138                          
   139                          ; the long at D_xx(A6) (Y = xx) = D1
   140                          gf_std1:
   141  42a4 a504               	lda d1
   142  42a6 9738               	sta [a6],y
   143  42a8 c8                 	iny
   144  42a9 c8                 	iny
   145  42aa a506               	lda d1+2
   146  42ac 9738               	sta [a6],y
   147  42ae 60                 	rts
   148                          
   149                          ; gargs with D0 = A, D1 = X
   150                          gf_ga:
   151  42af 8500               	sta d0
   152  42b1 8604               	stx d1
   153  42b3 4c1f42             	jmp gargs
   154                          
   155                          ; one argument -> D0
   156                          gf_arg1:
   157  42b6 a90100             	lda #1
   158  42b9 aa                 	tax
   159  42ba 20af42             	jsr gf_ga
   160  42bd a0c001b7388500c8...	+LDD32 D_GARG,d0
   161  42ca 60                 	rts
   162                          
   163                          ; the video mode = A
   164                          gf_setmode:
   165  42cb e220               	+A8
   166  42cd 8f20fc1b           	sta IO_VIDMODE
   167  42d1 c220               	+A16
   168  42d3 60                 	rts
   169                          
   170                          ; after an error or Ctrl-Z in a graphics mode, go back to text so the message shows
   171                          textback:
   172  42d4 af20fc1b           	lda IO_VIDMODE
   173  42d8 29ff00             	and #$00ff
   174  42db c90800             	cmp #8
   175  42de b009               	bcs @r
   176  42e0 a90900             	lda #9
   177  42e3 20cb42             	jsr gf_setmode
   178  42e6 4cc824             	jmp st_cls
   179                          @r:
   180  42e9 60                 	rts
   181                          
   182                          ; GR(mode): 0, 1, 2 (16 colors) or 4, 5, 6 (4096 colors). Clears the screen
   183                          st_gr:
   184  42ea 20b642             	jsr gf_arg1
   185  42ed a502               	lda d0+2
   186  42ef d012               	bne @fc
   187  42f1 a500               	lda d0
   188  42f3 c90700             	cmp #7
   189  42f6 b00b               	bcs @fc
   190  42f8 c90300             	cmp #3
   191  42fb f006               	beq @fc
   192  42fd 20cb42             	jsr gf_setmode
   193  4300 4c8c43             	jmp st_grcls
   194                          @fc:
   195  4303 4c6581             	jmp fcerr
   196                          
   197                          ; TEXT(mode): 8 (40 columns) or 9 (80 columns). Clears the screen
   198                          st_text:
   199  4306 20b642             	jsr gf_arg1
   200  4309 a502               	lda d0+2
   201  430b d012               	bne @fc
   202  430d a500               	lda d0
   203  430f c90800             	cmp #8
   204  4312 f005               	beq @ok
   205  4314 c90900             	cmp #9
   206  4317 d006               	bne @fc
   207                          @ok:
   208  4319 20cb42             	jsr gf_setmode
   209  431c 4cc824             	jmp st_cls
   210                          @fc:
   211  431f 4c6581             	jmp fcerr
   212                          
   213                          ; the size of the graphics mode now in use -> D_GW, D_GH, D_GROW, D_GDEEP. Not a
   214                          ; graphics mode: Illegal function call
   215                          gsetup:
   216  4322 af20fc1b           	lda IO_VIDMODE
   217  4326 29ff00             	and #$00ff
   218  4329 c90700             	cmp #7
   219  432c b023               	bcs @fc
   220  432e c90300             	cmp #3
   221  4331 f01e               	beq @fc
   222  4333 0a                 	asl
   223  4334 0a                 	asl
   224  4335 0a                 	asl
   225  4336 aa                 	tax
   226  4337 a0e401             	ldy #D_GW
   227                          @l:
   228  433a bd5443             	lda gf_modes,x
   229  433d c0ea01             	cpy #D_GDEEP
   230  4340 f008               	beq @b
   231  4342 9738               	sta [a6],y
   232  4344 e8                 	inx
   233  4345 e8                 	inx
   234  4346 c8                 	iny
   235  4347 c8                 	iny
   236  4348 80f0               	bra @l
   237                          @b:
   238  434a e220               	+A8
   239  434c 9738               	sta [a6],y
   240  434e c220               	+A16
   241  4350 60                 	rts
   242                          @fc:
   243  4351 4c6581             	jmp fcerr
   244                          gf_modes:
   245  4354 780044003c000000...	!word 120,68,60,0, 240,136,120,0, 480,272,240,0, 0,0,0,0
   246  4374 78004400f0000100...	!word 120,68,240,1, 240,136,480,1, 480,272,960,1
   247                          
   248                          ; GRCLS: clear the graphics screen to black
   249                          st_grcls:
   250  438c 202243             	jsr gsetup
   251  438f a0e601             	ldy #D_GH
   252  4392 b738               	lda [a6],y
   253  4394 8560               	sta rt_x
   254  4396 a0e801             	ldy #D_GROW
   255  4399 b738               	lda [a6],y
   256  439b 8564               	sta rt_y
   257  439d 200800             	jsr rt_mulu16
   258  43a0 a5688540a56a8542   	+MOV32 rt_r,t0
   259  43a8 46426640           	+LSR32 t0			; words
   260  43ac a900008520a91800...	+LDI32 VIDSTART,a0
   261  43b6 a00000             	ldy #0
   262                          @c:
   263  43b9 a90000             	lda #0
   264  43bc 9720               	sta [a0],y
   265  43be c8                 	iny
   266  43bf c8                 	iny
   267  43c0 d002               	bne @n
   268  43c2 e622               	inc a0+2
   269                          @n:
   270  43c4 a540d002c642c640   	+DEC32 t0
   271  43cc a5400542           	+TST32 t0
   272  43d0 d0e7               	bne @c
   273  43d2 60                 	rts
   274                          
   275                          ; GRCOLOR(color): the color for drawing when none is given
   276                          st_grcolor:
   277  43d3 20b642             	jsr gf_arg1
   278  43d6 a502               	lda d0+2
   279  43d8 d008               	bne @fc
   280  43da a500               	lda d0
   281  43dc a0e201             	ldy #D_GRCOLOR
   282  43df 9738               	sta [a6],y
   283  43e1 60                 	rts
   284                          @fc:
   285  43e2 4c6581             	jmp fcerr
   286                          
   287                          ; D7 = the color to draw with: argument D0 if there are more than D0 arguments, otherwise
   288                          ; GRCOLOR. 16 color modes: 0-15 (GRCOLOR uses its low 4 bits), put in both nibbles.
   289                          ; 4096 color modes: 16 bits (not swapped here: see the top)
   290                          gcolor:
   291  43e5 a500               	lda d0
   292  43e7 a0e001             	ldy #D_GCNT
   293  43ea d738               	cmp [a6],y
   294  43ec b025               	bcs @def
   295  43ee 0a                 	asl
   296  43ef 0a                 	asl
   297  43f0 69c001             	adc #D_GARG
   298  43f3 a8                 	tay
   299  43f4 b738               	lda [a6],y
   300  43f6 851c               	sta d7
   301  43f8 c8                 	iny
   302  43f9 c8                 	iny
   303  43fa b738               	lda [a6],y
   304  43fc 851e               	sta d7+2
   305  43fe d036               	bne @fc
   306  4400 a0ea01b73829ff00   	+LDDB D_GDEEP
   307  4408 d02b               	bne @r
   308  440a a51c               	lda d7
   309  440c c91000             	cmp #16
   310  440f b025               	bcs @fc
   311  4411 801a               	bra @nib
   312                          @def:
   313  4413 641e               	stz d7+2
   314  4415 a0e201             	ldy #D_GRCOLOR
   315  4418 b738               	lda [a6],y
   316  441a 851c               	sta d7
   317  441c a0ea01b73829ff00   	+LDDB D_GDEEP
   318  4424 d00f               	bne @r
   319  4426 a51c               	lda d7
   320  4428 290f00             	and #15
   321  442b 851c               	sta d7
   322                          @nib:
   323  442d 0a                 	asl
   324  442e 0a                 	asl
   325  442f 0a                 	asl
   326  4430 0a                 	asl
   327  4431 051c               	ora d7
   328  4433 851c               	sta d7
   329                          @r:
   330  4435 60                 	rts
   331                          @fc:
   332  4436 4c6581             	jmp fcerr
   333                          
   334                          ; coordinates in D_GARG must be within -32768..32767
   335                          gcoords:
   336  4439 a0e001             	ldy #D_GCNT
   337  443c b738               	lda [a6],y
   338  443e aa                 	tax
   339  443f a0c001             	ldy #D_GARG
   340                          @l:
   341  4442 b738               	lda [a6],y
   342  4444 0a                 	asl
   343  4445 a90000             	lda #0
   344  4448 9001               	bcc @p
   345  444a 3a                 	dec
   346                          @p:
   347  444b c8                 	iny
   348  444c c8                 	iny
   349  444d d738               	cmp [a6],y
   350  444f d006               	bne @fc
   351  4451 c8                 	iny
   352  4452 c8                 	iny
   353  4453 ca                 	dex
   354  4454 d0ec               	bne @l
   355  4456 60                 	rts
   356                          @fc:
   357  4457 4c6581             	jmp fcerr
   358                          
   359                          ; plot (D2, D3) in color D7 (off the screen: nothing). keeps everything but D0/D1/A0
   360                          pset:
   361  445a a50a               	lda d2+2			; whole coordinates: anything off the screen (however
   362  445c d053               	bne @r				; far) is left out, never wrapped around onto it
   363  445e a50e               	lda d3+2
   364  4460 d04f               	bne @r
   365  4462 a0e401             	ldy #D_GW
   366  4465 a508               	lda d2
   367  4467 d738               	cmp [a6],y
   368  4469 b046               	bcs @r
   369  446b a0e601             	ldy #D_GH
   370  446e a50c               	lda d3
   371  4470 d738               	cmp [a6],y
   372  4472 b03d               	bcs @r
   373  4474 8560               	sta rt_x
   374  4476 a0e801             	ldy #D_GROW
   375  4479 b738               	lda [a6],y
   376  447b 8564               	sta rt_y
   377  447d 200800             	jsr rt_mulu16
   378  4480 a568               	lda rt_r
   379  4482 8520               	sta a0
   380  4484 a56a               	lda rt_r+2
   381  4486 18                 	clc
   382  4487 691800             	adc #VIDSTART >> 16
   383  448a 8522               	sta a0+2
   384  448c a0ea01b73829ff00   	+LDDB D_GDEEP
   385  4494 f01c               	beq @n
   386  4496 a06607b73829ff00   	+LDDB D_GRAD
   387  449e f007               	beq @p
   388  44a0 20e24e             	jsr gradpix			; -> D0, the pixel
   389  44a3 a500               	lda d0
   390  44a5 8002               	bra @s
   391                          @p:
   392  44a7 a51c               	lda d7
   393                          @s:
   394  44a9 48                 	pha
   395  44aa a508               	lda d2
   396  44ac 0a                 	asl
   397  44ad a8                 	tay
   398  44ae 68                 	pla
   399  44af 9720               	sta [a0],y
   400                          @r:
   401  44b1 60                 	rts
   402                          @n:
   403  44b2 a508               	lda d2
   404  44b4 4a                 	lsr
   405  44b5 a8                 	tay				; carry: the odd pixel
   406  44b6 e220               	+A8
   407  44b8 a9f0               	lda #$f0			; the even pixel is the high nibble
   408  44ba 9002               	bcc @e
   409  44bc a90f               	lda #$0f
   410                          @e:
   411  44be 8582               	sta gf_m
   412  44c0 b720               	lda [a0],y
   413  44c2 451c               	eor d7
   414  44c4 2582               	and gf_m
   415  44c6 5720               	eor [a0],y
   416  44c8 9720               	sta [a0],y
   417  44ca c220               	+A16
   418  44cc 60                 	rts
   419                          
   420                          ; the long at X (d2 or d3) at least 0 and the one at X+8 (d4 or d5) at most the word at
   421                          ; D_xx(A6) - 1 (Y = xx: D_GW or D_GH)
   422                          gf_clip:
   423  44cd b502               	lda 2,x
   424  44cf 1004               	bpl @a
   425  44d1 7400               	stz 0,x
   426  44d3 7402               	stz 2,x
   427                          @a:
   428  44d5 b738               	lda [a6],y
   429  44d7 3a                 	dec
   430  44d8 8540               	sta t0
   431  44da d508               	cmp 8,x
   432  44dc a90000             	lda #0
   433  44df f50a               	sbc 10,x
   434  44e1 5003               	bvc @v
   435  44e3 490080             	eor #$8000
   436                          @v:
   437  44e6 1006               	bpl @r
   438  44e8 a540               	lda t0
   439  44ea 9508               	sta 8,x
   440  44ec 740a               	stz 10,x
   441                          @r:
   442  44ee 60                 	rts
   443                          
   444                          ; a horizontal line from D2 to D4 on row D3 (D2 <= D4). keeps D2-D7
   445                          hline:
   446  44ef a50e               	lda d3+2			; (unsigned: a row above the screen is huge)
   447  44f1 d040               	bne @r
   448  44f3 a0e601             	ldy #D_GH
   449  44f6 a50c               	lda d3
   450  44f8 d738               	cmp [a6],y
   451  44fa b037               	bcs @r
   452  44fc d40ad408           	+PUSH32 d2
   453  4500 d412d410           	+PUSH32 d4
   454  4504 a20800             	ldx #d2
   455  4507 a0e401             	ldy #D_GW
   456  450a 20cd44             	jsr gf_clip
   457                          @b:
   458  450d a510c508a512e50a...	+gf_slt d4,d2
   459  451a 300b               	bmi @e
   460  451c 205a44             	jsr pset
   461  451f e608d002e60a       	+INC32 d2
   462  4525 80e6               	bra @b
   463                          @e:
   464  4527 688510688512       	+POP32 d4
   465  452d 68850868850a       	+POP32 d2
   466                          @r:
   467  4533 60                 	rts
   468                          
   469                          ; carry set if the longs at X and X+8 are both negative, or both at least the word at
   470                          ; D_xx(A6) (Y = xx)
   471                          gf_off:
   472  4534 b738               	lda [a6],y
   473  4536 8580               	sta gf_k
   474  4538 b502               	lda 2,x
   475  453a 350a               	and 10,x
   476  453c 3016               	bmi @y
   477  453e 204945             	jsr @ge
   478  4541 9014               	bcc @r
   479  4543 8a                 	txa
   480  4544 18                 	clc
   481  4545 690800             	adc #8
   482  4548 aa                 	tax
   483                          @ge:
   484  4549 b502               	lda 2,x
   485  454b 3009               	bmi @n
   486  454d d005               	bne @y
   487  454f b500               	lda 0,x
   488  4551 c580               	cmp gf_k
   489  4553 60                 	rts
   490                          @y:
   491  4554 38                 	sec
   492  4555 60                 	rts
   493                          @n:
   494  4556 18                 	clc
   495                          @r:
   496  4557 60                 	rts
   497                          
   498                          ; D0 = the middle of the longs at X and X+8, worked out without overflowing
   499                          gf_mid:
   500  4558 b502               	lda 2,x
   501  455a c90080             	cmp #$8000
   502  455d 6a                 	ror
   503  455e 8502               	sta d0+2
   504  4560 b500               	lda 0,x
   505  4562 6a                 	ror
   506  4563 8500               	sta d0
   507  4565 b50a               	lda 10,x
   508  4567 c90080             	cmp #$8000
   509  456a 6a                 	ror
   510  456b 8542               	sta t0+2
   511  456d b508               	lda 8,x
   512  456f 6a                 	ror
   513  4570 8540               	sta t0
   514  4572 b500               	lda 0,x
   515  4574 3508               	and 8,x
   516  4576 290100             	and #1
   517  4579 18                 	clc
   518  457a 6540               	adc t0
   519  457c 8540               	sta t0
   520  457e 9002               	bcc @n
   521  4580 e642               	inc t0+2
   522                          @n:
   523  4582 18a50065408500a5...	+ADD32 t0,d0
   524  458f 60                 	rts
   525                          
   526                          ; Z set if the longs at X and X+8 are equal
   527                          gf_eq:
   528  4590 b500               	lda 0,x
   529  4592 d508               	cmp 8,x
   530  4594 d004               	bne @r
   531  4596 b502               	lda 2,x
   532  4598 d50a               	cmp 10,x
   533                          @r:
   534  459a 60                 	rts
   535                          
   536                          ; a line from (D2, D3) to (D4, D5) in color D7 (Bresenham)
   537                          dline:
   538                          	; wholly to one side of the screen: nothing to draw
   539  459b a20800             	ldx #d2
   540  459e a0e401             	ldy #D_GW
   541  45a1 203445             	jsr gf_off
   542  45a4 b075               	bcs @r
   543  45a6 a20c00             	ldx #d3
   544  45a9 a0e601             	ldy #D_GH
   545  45ac 203445             	jsr gf_off
   546  45af b06a               	bcs @r
   547                          	; short enough to step along (every end within +-16384)?
   548  45b1 a20800             	ldx #d2
   549                          @k:
   550  45b4 b500               	lda 0,x
   551  45b6 18                 	clc
   552  45b7 690040             	adc #16384
   553  45ba a8                 	tay
   554  45bb b502               	lda 2,x
   555  45bd 690000             	adc #0
   556  45c0 d00f               	bne @split
   557  45c2 98                 	tya
   558  45c3 300c               	bmi @split
   559  45c5 e8                 	inx
   560  45c6 e8                 	inx
   561  45c7 e8                 	inx
   562  45c8 e8                 	inx
   563  45c9 e01800             	cpx #d5+4
   564  45cc d0e6               	bne @k
   565  45ce 4c3e46             	jmp dline_raw
   566                          @split:
   567                          	; in two at the middle (worked out without overflowing)
   568  45d1 d416d414           	+PUSH32 d5
   569  45d5 d412d410           	+PUSH32 d4
   570  45d9 a20c00             	ldx #d3
   571  45dc 205845             	jsr gf_mid
   572  45df a5008514a5028516   	+MOV32 d0,d5			; the middle y
   573  45e7 d402d400           	+PUSH32 d0
   574  45eb a20800             	ldx #d2
   575  45ee 205845             	jsr gf_mid
   576  45f1 a5008510a5028512   	+MOV32 d0,d4			; the middle x
   577  45f9 d402d400           	+PUSH32 d0
   578  45fd 209b45             	jsr dline			; (x0, y0) to the middle
   579  4600 68850868850a       	+POP32 d2
   580  4606 68850c68850e       	+POP32 d3
   581  460c 688510688512       	+POP32 d4
   582  4612 688514688516       	+POP32 d5
   583  4618 4c9b45             	jmp dline			; the middle to (x1, y1)
   584                          @r:
   585  461b 60                 	rts
   586                          
   587                          ; the long at X = its absolute value, the long at X+8 = 1 or -1 (its sign)
   588                          gf_abss:
   589  461c a90100             	lda #1
   590  461f 9508               	sta 8,x
   591  4621 740a               	stz 10,x
   592  4623 b502               	lda 2,x
   593  4625 1016               	bpl @r
   594  4627 a9ffff             	lda #$ffff
   595  462a 9508               	sta 8,x
   596  462c 950a               	sta 10,x
   597  462e 38                 	sec
   598  462f a90000             	lda #0
   599  4632 f500               	sbc 0,x
   600  4634 9500               	sta 0,x
   601  4636 a90000             	lda #0
   602  4639 f502               	sbc 2,x
   603  463b 9502               	sta 2,x
   604                          @r:
   605  463d 60                 	rts
   606                          
   607                          ; a line from (D2, D3) to (D4, D5), every end within +-16384 (Bresenham)
   608                          dline_raw:
   609  463e 38                 	sec
   610  463f a510               	lda d4
   611  4641 e508               	sbc d2
   612  4643 8524               	sta a1
   613  4645 a512               	lda d4+2
   614  4647 e50a               	sbc d2+2
   615  4649 8526               	sta a1+2
   616  464b a22400             	ldx #a1
   617  464e 201c46             	jsr gf_abss			; a1 = dx, a3 = sx
   618  4651 38                 	sec
   619  4652 a514               	lda d5
   620  4654 e50c               	sbc d3
   621  4656 8528               	sta a2
   622  4658 a516               	lda d5+2
   623  465a e50e               	sbc d3+2
   624  465c 852a               	sta a2+2
   625  465e a22800             	ldx #a2
   626  4661 201c46             	jsr gf_abss			; a4 = sy
   627  4664 38a90000e5288528...	+NEG32 a2			; -dy
   628  4673 a5248518a526851a   	+MOV32 a1,d6
   629  467b 18a51865288518a5...	+ADD32 a2,d6			; err
   630                          @l:
   631  4688 205a44             	jsr pset
   632  468b a20800             	ldx #d2
   633  468e 209045             	jsr gf_eq
   634  4691 d008               	bne @s
   635  4693 a20c00             	ldx #d3
   636  4696 209045             	jsr gf_eq
   637  4699 f05e               	beq @r
   638                          @s:
   639  469b a518               	lda d6
   640  469d 0a                 	asl
   641  469e 8500               	sta d0
   642  46a0 a51a               	lda d6+2
   643  46a2 2a                 	rol
   644  46a3 8502               	sta d0+2			; e2
   645  46a5 a500c528a502e52a...	+gf_slt d0,a2
   646  46b2 301a               	bmi @n1
   647  46b4 18a51865288518a5...	+ADD32 a2,d6
   648  46c1 18a508652c8508a5...	+ADD32 a3,d2
   649                          @n1:
   650  46ce a524c500a526e502...	+gf_slt a1,d0
   651  46db 30ab               	bmi @l
   652  46dd 18a51865248518a5...	+ADD32 a1,d6
   653  46ea 18a50c6530850ca5...	+ADD32 a4,d3
   654  46f7 808f               	bra @l
   655                          @r:
   656  46f9 60                 	rts
   657                          
   658                          ; d2-d5 = the first four arguments
   659                          gf_ldargs:
   660  46fa a20000             	ldx #0
   661  46fd a0c001             	ldy #D_GARG
   662                          @l:
   663  4700 b738               	lda [a6],y
   664  4702 9508               	sta d2,x
   665  4704 c8                 	iny
   666  4705 c8                 	iny
   667  4706 e8                 	inx
   668  4707 e8                 	inx
   669  4708 e01000             	cpx #16
   670  470b d0f3               	bne @l
   671  470d 60                 	rts
   672                          
   673                          ; PLOT(x, y [, color])
   674                          st_plot:
   675  470e a90200             	lda #2
   676  4711 a20300             	ldx #3
   677  4714 202647             	jsr gf_gac
   678  4717 4c5a44             	jmp pset
   679                          
   680                          ; LINE(x1, y1, x2, y2 [, color])
   681                          st_gline:
   682  471a 202047             	jsr gfour
   683  471d 4c9b45             	jmp dline
   684                          
   685                          ; the four corners and the color of LINE, RECTANGLE and CIRCLE -> D2-D5, D7
   686                          gfour:
   687  4720 a90400             	lda #4
   688  4723 a20500             	ldx #5
   689                          ; A to X arguments, the last one the color: gsetup, D7 = the color, D2-D5 = the arguments
   690                          gf_gac:
   691  4726 48                 	pha
   692  4727 20af42             	jsr gf_ga
   693  472a 202243             	jsr gsetup
   694  472d 68                 	pla
   695  472e 8500               	sta d0
   696  4730 20e543             	jsr gcolor
   697  4733 4cfa46             	jmp gf_ldargs
   698                          
   699                          ; put the corners in order: D2 <= D4, D3 <= D5
   700                          gorder:
   701  4736 a20800             	ldx #d2
   702  4739 203f47             	jsr gf_ord
   703  473c a20c00             	ldx #d3
   704                          ; swap the longs at X and X+8 if the one at X+8 is less (signed)
   705                          gf_ord:
   706  473f b508               	lda 8,x
   707  4741 d500               	cmp 0,x
   708  4743 b50a               	lda 10,x
   709  4745 f502               	sbc 2,x
   710  4747 5003               	bvc @v
   711  4749 490080             	eor #$8000
   712                          @v:
   713  474c 3001               	bmi gf_swap
   714  474e 60                 	rts
   715                          ; swap the longs at X and X+8
   716                          gf_swap:
   717  474f b500               	lda 0,x
   718  4751 b408               	ldy 8,x
   719  4753 9508               	sta 8,x
   720  4755 9400               	sty 0,x
   721  4757 b502               	lda 2,x
   722  4759 b40a               	ldy 10,x
   723  475b 950a               	sta 10,x
   724  475d 9402               	sty 2,x
   725  475f 60                 	rts
   726                          
   727                          ; RECTANGLE(x1, y1, x2, y2 [, color])
   728                          st_rect:
   729  4760 202047             	jsr gfour
   730  4763 203647             	jsr gorder
   731  4766 20ef44             	jsr hline			; top
   732  4769 a20c00             	ldx #d3
   733  476c 204f47             	jsr gf_swap
   734  476f 20ef44             	jsr hline			; bottom
   735  4772 a20c00             	ldx #d3
   736  4775 204f47             	jsr gf_swap
   737  4778 d416d414           	+PUSH32 d5
   738  477c d412d410           	+PUSH32 d4
   739  4780 d40ed40c           	+PUSH32 d3
   740  4784 d40ad408           	+PUSH32 d2
   741  4788 a5088510a50a8512   	+MOV32 d2,d4
   742  4790 209b45             	jsr dline			; left
   743  4793 68850868850a       	+POP32 d2
   744  4799 68850c68850e       	+POP32 d3
   745  479f 688510688512       	+POP32 d4
   746  47a5 688514688516       	+POP32 d5
   747  47ab a5108508a512850a   	+MOV32 d4,d2
   748  47b3 4c9b45             	jmp dline			; right
   749                          
   750                          ; FILLRECTANGLE(x1, y1, x2, y2 [, color])
   751                          st_fillrect:
   752  47b6 202047             	jsr gfour
   753                          fillrect_core:
   754  47b9 203647             	jsr gorder
   755  47bc a20c00             	ldx #d3				; only the rows on the screen
   756  47bf a0e601             	ldy #D_GH
   757  47c2 20cd44             	jsr gf_clip
   758                          @l:
   759  47c5 a514c50ca516e50e...	+gf_slt d5,d3
   760  47d2 300b               	bmi @r
   761  47d4 20ef44             	jsr hline
   762  47d7 e60cd002e60e       	+INC32 d3
   763  47dd 80e6               	bra @l
   764                          @r:
   765  47df 60                 	rts
   766                          
   767                          ; CIRCLE(x1, y1, x2, y2 [, color]): the circle (or ellipse) that fits in the rectangle
   768                          st_circle:
   769  47e0 6418               	stz d6
   770  47e2 641a               	stz d6+2
   771  47e4 8007               	bra ellipse
   772                          ; FILLCIRCLE(x1, y1, x2, y2 [, color])
   773                          st_fillcircle:
   774  47e6 a90100             	lda #1
   775  47e9 8518               	sta d6
   776  47eb 641a               	stz d6+2
   777                          
   778                          ; Alois Zingl's ellipse in a rectangle. D6 = 1 to fill. The rectangle can be at most 512
   779                          ; pixels wide and high (to keep the arithmetic in 32 bits)
   780                          ellipse:
   781  47ed d41ad418           	+PUSH32 d6
   782  47f1 202047             	jsr gfour
   783  47f4 68851868851a       	+POP32 d6
   784                          ellipse_core:
   785  47fa 203647             	jsr gorder
   786  47fd a518               	lda d6
   787  47ff 85d8               	sta gf_efill
   788  4801 38                 	sec
   789  4802 a510               	lda d4
   790  4804 e508               	sbc d2
   791  4806 85c0               	sta gf_ea			; a
   792  4808 a512               	lda d4+2
   793  480a e50a               	sbc d2+2
   794  480c d01f               	bne @big
   795  480e a5c0               	lda gf_ea
   796  4810 c90102             	cmp #513
   797  4813 b018               	bcs @big
   798  4815 38                 	sec
   799  4816 a514               	lda d5
   800  4818 e50c               	sbc d3
   801  481a 85c4               	sta gf_eb			; b
   802  481c a516               	lda d5+2
   803  481e e50e               	sbc d3+2
   804  4820 d00b               	bne @big
   805  4822 64c2               	stz gf_ea+2
   806  4824 64c6               	stz gf_eb+2
   807  4826 a5c4               	lda gf_eb
   808  4828 c90102             	cmp #513
   809  482b 9003               	bcc @ok
   810                          @big:
   811  482d 4c636f             	jmp bigellipse			; more than 512 across: row by row instead
   812                          @ok:
   813  4830 290100             	and #1
   814  4833 8518               	sta d6				; b1 = b & 1
   815  4835 641a               	stz d6+2
   816                          	; dx = 4*(1-a)*b*b
   817  4837 a5c4               	lda gf_eb
   818  4839 8560               	sta rt_x
   819  483b 8564               	sta rt_y
   820  483d 200800             	jsr rt_mulu16			; b*b
   821  4840 a56885c8a56a85ca   	+MOV32 rt_r,gf_eb1
   822  4848 a5688560a56a8562   	+MOV32 rt_r,rt_x
   823  4850 a5c0               	lda gf_ea
   824  4852 38                 	sec
   825  4853 e90100             	sbc #1
   826  4856 8564               	sta rt_y
   827  4858 a90000             	lda #0
   828  485b e90000             	sbc #0
   829  485e 8566               	sta rt_y+2			; a-1
   830  4860 20f600             	jsr rt_mulu32			; (the low 32 bits)
   831  4863 a56885cca56a85ce   	+MOV32 rt_r,gf_edx
   832  486b 06cc26ce           	+LSL32 gf_edx
   833  486f 06cc26ce           	+LSL32 gf_edx
   834  4873 38a90000e5cc85cc...	+NEG32 gf_edx
   835                          	; dy = 4*(b1+1)*a*a
   836  4882 a5c0               	lda gf_ea
   837  4884 8560               	sta rt_x
   838  4886 8564               	sta rt_y
   839  4888 200800             	jsr rt_mulu16			; a*a
   840  488b a56885dca56a85de   	+MOV32 rt_r,gf_eaa
   841  4893 a56885d0a56a85d2   	+MOV32 rt_r,gf_edy
   842  489b 06d026d2           	+LSL32 gf_edy
   843  489f 06d026d2           	+LSL32 gf_edy
   844  48a3 a518               	lda d6
   845  48a5 f004               	beq @d1
   846  48a7 06d026d2           	+LSL32 gf_edy
   847                          @d1:
   848                          	; err = dx + dy + b1*a*a
   849  48ab a5cc85d4a5ce85d6   	+MOV32 gf_edx,gf_eerr
   850  48b3 18a5d465d085d4a5...	+ADD32 gf_edy,gf_eerr
   851  48c0 a518               	lda d6
   852  48c2 f00d               	beq @e1
   853  48c4 18a5d465dc85d4a5...	+ADD32 gf_eaa,gf_eerr
   854                          @e1:
   855                          	; y0 += (b+1)/2, y1 = y0 - b1
   856  48d1 a5c4               	lda gf_eb
   857  48d3 1a                 	inc
   858  48d4 4a                 	lsr
   859  48d5 18                 	clc
   860  48d6 650c               	adc d3
   861  48d8 850c               	sta d3
   862  48da a50e               	lda d3+2
   863  48dc 690000             	adc #0
   864  48df 850e               	sta d3+2
   865  48e1 38                 	sec
   866  48e2 a50c               	lda d3
   867  48e4 e518               	sbc d6
   868  48e6 8514               	sta d5
   869  48e8 a50e               	lda d3+2
   870  48ea e90000             	sbc #0
   871  48ed 8516               	sta d5+2
   872                          	; a = 8*a*a, b1 = 8*b*b
   873  48ef a5dc85c0a5de85c2   	+MOV32 gf_eaa,gf_ea
   874  48f7 a20300             	ldx #3
   875                          @sh:
   876  48fa 06c026c2           	+LSL32 gf_ea
   877  48fe 06c826ca           	+LSL32 gf_eb1
   878  4902 ca                 	dex
   879  4903 d0f5               	bne @sh
   880  4905 a20e00             	ldx #14
   881                          @c:
   882  4908 b508               	lda d2,x
   883  490a 95b0               	sta gf_ex0,x
   884  490c ca                 	dex
   885  490d ca                 	dex
   886  490e 10f8               	bpl @c
   887                          @loop:
   888  4910 20104a             	jsr gf_eld			; d2 = x0, d3 = y0, d4 = x1
   889  4913 201c4a             	jsr gf_row
   890  4916 a5bc850ca5be850e   	+MOV32 gf_ey1,d3
   891  491e 201c4a             	jsr gf_row
   892  4921 a5d4               	lda gf_eerr
   893  4923 0a                 	asl
   894  4924 8500               	sta d0
   895  4926 a5d6               	lda gf_eerr+2
   896  4928 2a                 	rol
   897  4929 8502               	sta d0+2			; e2
   898  492b a5d0c500a5d2e502...	+gf_slt gf_edy,d0
   899  4938 3028               	bmi @nx
   900  493a e6b4d002e6b6       	+INC32 gf_ey0			; y step
   901  4940 a5bcd002c6bec6bc   	+DEC32 gf_ey1
   902  4948 18a5d065c085d0a5...	+ADD32 gf_ea,gf_edy
   903  4955 18a5d465d085d4a5...	+ADD32 gf_edy,gf_eerr
   904                          @nx:
   905  4962 a500c5cca502e5ce...	+gf_slt d0,gf_edx
   906  496f 1019               	bpl @xs
   907  4971 a5d4               	lda gf_eerr
   908  4973 0a                 	asl
   909  4974 8504               	sta d1
   910  4976 a5d6               	lda gf_eerr+2
   911  4978 2a                 	rol
   912  4979 8506               	sta d1+2
   913  497b a5d0c504a5d2e506...	+gf_slt gf_edy,d1
   914  4988 1028               	bpl @ny
   915                          @xs:
   916  498a e6b0d002e6b2       	+INC32 gf_ex0			; x step
   917  4990 a5b8d002c6bac6b8   	+DEC32 gf_ex1
   918  4998 18a5cc65c885cca5...	+ADD32 gf_eb1,gf_edx
   919  49a5 18a5d465cc85d4a5...	+ADD32 gf_edx,gf_eerr
   920                          @ny:
   921  49b2 a5b8c5b0a5bae5b2...	+gf_slt gf_ex1,gf_ex0
   922  49bf 3003               	bmi @tip
   923  49c1 4c1049             	jmp @loop
   924                          	; flat ellipses: finish the tips
   925                          @tip:
   926  49c4 38                 	sec
   927  49c5 a5b4               	lda gf_ey0
   928  49c7 e5bc               	sbc gf_ey1
   929  49c9 8500               	sta d0
   930  49cb a5b6               	lda gf_ey0+2
   931  49cd e5be               	sbc gf_ey1+2
   932  49cf 8502               	sta d0+2
   933  49d1 a500c5c4a502e5c6...	+gf_slt d0,gf_eb
   934  49de 102f               	bpl @done
   935  49e0 20104a             	jsr gf_eld
   936  49e3 a508d002c60ac608   	+DEC32 d2
   937  49eb e610d002e612       	+INC32 d4
   938  49f1 201c4a             	jsr gf_row
   939  49f4 e6b4d002e6b6       	+INC32 gf_ey0
   940  49fa a5bc850ca5be850e   	+MOV32 gf_ey1,d3
   941  4a02 201c4a             	jsr gf_row
   942  4a05 a5bcd002c6bec6bc   	+DEC32 gf_ey1
   943  4a0d 80b5               	bra @tip
   944                          @done:
   945  4a0f 60                 	rts
   946                          
   947                          ; d2-d5 = the ellipse's x0, y0, x1, y1
   948                          gf_eld:
   949  4a10 a20e00             	ldx #14
   950                          @l:
   951  4a13 b5b0               	lda gf_ex0,x
   952  4a15 9508               	sta d2,x
   953  4a17 ca                 	dex
   954  4a18 ca                 	dex
   955  4a19 10f8               	bpl @l
   956  4a1b 60                 	rts
   957                          
   958                          ; row D3: the points D2 and D4, or everything between them
   959                          gf_row:
   960  4a1c a5d8               	lda gf_efill
   961  4a1e f003               	beq @p
   962  4a20 4cef44             	jmp hline
   963                          @p:
   964  4a23 205a44             	jsr pset
   965  4a26 a20800             	ldx #d2
   966  4a29 204f47             	jsr gf_swap
   967  4a2c 205a44             	jsr pset
   968  4a2f a20800             	ldx #d2
   969  4a32 4c4f47             	jmp gf_swap
   970                          
   971                          ; ---------------------------------------------------------------- FP unit helpers
   972                          
   973                          ; FARG = A (a positive integer)
   974                          gf_argn:
   975  4a35 8504               	sta d1
   976  4a37 6406               	stz d1+2
   977  4a39 20444a             	jsr gf_wri
   978  4a3c a96000             	lda #XA
   979  4a3f a24700             	ldx #FP_ILOAD-IO
   980  4a42 8021               	bra gf_fa
   981                          ; FPINT = D1, sign extended
   982                          gf_wri:
   983  4a44 a504               	lda d1
   984  4a46 8fd8fc1b           	sta FPINT
   985  4a4a a506               	lda d1+2
   986  4a4c 8fdafc1b           	sta FPINT+2
   987  4a50 c90080             	cmp #$8000
   988  4a53 a90000             	lda #0
   989  4a56 9001               	bcc @p
   990  4a58 3a                 	dec
   991                          @p:
   992  4a59 8fdcfc1b           	sta FPINT+4
   993  4a5d 8fdefc1b           	sta FPINT+6
   994  4a61 60                 	rts
   995                          
   996                          ; FP command: X = the soft switch (FP_xxx - IO), the command X (gf_fx) or A (gf_fa)
   997                          gf_fx:
   998  4a62 a92000             	lda #X
   999                          gf_fa:
  1000  4a65 e220               	+A8
  1001  4a67 9f00fc1b           	sta IO,x
  1002  4a6b c220               	+A16
  1003  4a6d 60                 	rts
  1004                          
  1005                          ; FARG (A = xx) = the float at D_xx(A6)
  1006                          gf_argD:
  1007  4a6e 20a24a             	jsr gf_ptr
  1008  4a71 a91000             	lda #FPARG-FPACC
  1009  4a74 8006               	bra gf_get
  1010                          ; FACC = the float at D_xx(A6) (A = xx)
  1011                          gf_accD:
  1012  4a76 20a24a             	jsr gf_ptr
  1013  4a79 a90000             	lda #0
  1014                          ; FACC (A = 0) or FARG (A = 16) = the float at (gf_p)
  1015                          gf_get:
  1016  4a7c 8580               	sta gf_k
  1017  4a7e a00800             	ldy #8
  1018                          @l:
  1019  4a81 98                 	tya
  1020  4a82 0580               	ora gf_k
  1021  4a84 aa                 	tax
  1022  4a85 b798               	lda [gf_p],y
  1023  4a87 9fe0fc1b           	sta FPACC,x
  1024  4a8b 88                 	dey
  1025  4a8c 88                 	dey
  1026  4a8d 10f2               	bpl @l
  1027  4a8f 60                 	rts
  1028                          
  1029                          ; the float at D_xx(A6) (A = xx) = FACC
  1030                          gf_stD:
  1031  4a90 20a24a             	jsr gf_ptr
  1032  4a93 a00800             	ldy #8
  1033                          @l:
  1034  4a96 bb                 	tyx
  1035  4a97 bfe0fc1b           	lda FPACC,x
  1036  4a9b 9798               	sta [gf_p],y
  1037  4a9d 88                 	dey
  1038  4a9e 88                 	dey
  1039  4a9f 10f5               	bpl @l
  1040  4aa1 60                 	rts
  1041                          
  1042                          ; gf_p = the address of D_xx(A6) (A = xx)
  1043                          gf_ptr:
  1044  4aa2 18                 	clc
  1045  4aa3 6538               	adc a6
  1046  4aa5 8598               	sta gf_p
  1047  4aa7 a53a               	lda a6+2
  1048  4aa9 690000             	adc #0
  1049  4aac 859a               	sta gf_p+2
  1050  4aae 60                 	rts
  1051                          
  1052                          ; FARG = FACC
  1053                          gf_a2r:
  1054  4aaf a20800             	ldx #8
  1055                          @l:
  1056  4ab2 bfe0fc1b           	lda FPACC,x
  1057  4ab6 9ff0fc1b           	sta FPARG,x
  1058  4aba ca                 	dex
  1059  4abb ca                 	dex
  1060  4abc 10f4               	bpl @l
  1061  4abe 60                 	rts
  1062                          
  1063                          ; Z clear if FACC is negative
  1064                          gf_neg:
  1065  4abf a25300             	ldx #FP_CLASS-IO
  1066  4ac2 20624a             	jsr gf_fx
  1067  4ac5 afbffc1b           	lda FPCOND
  1068  4ac9 290200             	and #2
  1069  4acc 60                 	rts
  1070                          
  1071                          ; ---------------------------------------------------------------- gradients
  1072                          
  1073                          ; DITHER(0 or 1): gradients dithered (1, the start) or in plain bands (0)
  1074                          st_dither:
  1075  4acd 20b642             	jsr gf_arg1
  1076  4ad0 a502               	lda d0+2
  1077  4ad2 d012               	bne @fc
  1078  4ad4 a500               	lda d0
  1079  4ad6 c90200             	cmp #2
  1080  4ad9 b00b               	bcs @fc
  1081  4adb 3a                 	dec				; 0: $ff, no dither
  1082  4adc a08207e2209738c2...	+STDB D_NODITHER
  1083  4ae5 60                 	rts
  1084                          @fc:
  1085  4ae6 4c6581             	jmp fcerr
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
  1096  4ae9 6418               	stz d6
  1097  4aeb 641a               	stz d6+2
  1098  4aed 8007               	bra grad
  1099                          st_gradcircle:
  1100  4aef a90100             	lda #1
  1101  4af2 8518               	sta d6
  1102  4af4 641a               	stz d6+2
  1103                          grad:
  1104  4af6 a518               	lda d6
  1105  4af8 48                 	pha
  1106  4af9 a92800             	lda #'('
  1107  4afc 207242             	jsr gf_skip
  1108  4aff 48                 	pha				; parentheses?
  1109  4b00 a90000             	lda #0
  1110  4b03 48                 	pha				; the argument
  1111                          @al:
  1112  4b04 208c42             	jsr gf_int32
  1113  4b07 a301               	lda 1,s
  1114  4b09 c90400             	cmp #4
  1115  4b0c 900d               	bcc @st				; a coordinate
  1116  4b0e a506               	lda d1+2			; a color: 12 bits, $RGB
  1117  4b10 d076               	bne @fc
  1118  4b12 a504               	lda d1
  1119  4b14 c90010             	cmp #$1000
  1120  4b17 b06f               	bcs @fc
  1121  4b19 a301               	lda 1,s
  1122                          @st:
  1123  4b1b 0a                 	asl
  1124  4b1c 0a                 	asl
  1125  4b1d 69c001             	adc #D_GARG
  1126  4b20 a8                 	tay
  1127  4b21 20a442             	jsr gf_std1
  1128  4b24 a92c00850020c70f   	+EXPECT ','
  1129  4b2c 68                 	pla
  1130  4b2d 1a                 	inc
  1131  4b2e 48                 	pha
  1132  4b2f c90600             	cmp #6
  1133  4b32 90d0               	bcc @al
  1134  4b34 68                 	pla
  1135                          	; the angle: 0-360
  1136  4b35 202980             	jsr evalnum
  1137  4b38 18a5386980008520...	+LEAD D_VA,a0
  1138  4b47 206d75             	jsr toflt
  1139  4b4a a98400             	lda #D_VA+4
  1140  4b4d 20764a             	jsr gf_accD
  1141  4b50 20bf4a             	jsr gf_neg
  1142  4b53 d033               	bne @fc				; negative
  1143  4b55 a96801             	lda #360
  1144  4b58 20354a             	jsr gf_argn
  1145  4b5b a24f00             	ldx #FP_CMP-IO
  1146  4b5e 20624a             	jsr gf_fx
  1147  4b61 afbffc1b           	lda FPCOND
  1148  4b65 290400             	and #4
  1149  4b68 d01e               	bne @fc				; over 360
  1150  4b6a 68                 	pla
  1151  4b6b f008               	beq @np
  1152  4b6d a92900850020c70f   	+EXPECT ')'
  1153                          @np:
  1154  4b75 202243             	jsr gsetup			; (not a graphics mode: Illegal function call)
  1155  4b78 68                 	pla
  1156  4b79 8518               	sta d6
  1157  4b7b 641a               	stz d6+2
  1158  4b7d a0ea01b73829ff00   	+LDDB D_GDEEP
  1159  4b85 d004               	bne @go
  1160  4b87 60                 	rts				; modes 0-2: nothing to do
  1161                          @fc:
  1162  4b88 4c6581             	jmp fcerr
  1163                          @go:
  1164                          	; the direction: the start color at bearing a (0 = up, clockwise) means values grow
  1165                          	; toward the opposite side, along (-sin a, cos a) on the screen (y goes down). In
  1166                          	; fixed point, 4096 = 1
  1167  4b8b a98400             	lda #D_VA+4
  1168  4b8e 20764a             	jsr gf_accD
  1169  4b91 a97000             	lda #XA+16			; FARG = pi
  1170  4b94 a24000             	ldx #FP_INIT-IO
  1171  4b97 20654a             	jsr gf_fa
  1172  4b9a a24200             	ldx #FP_MUL-IO
  1173  4b9d 20624a             	jsr gf_fx
  1174  4ba0 a9b400             	lda #180
  1175  4ba3 20354a             	jsr gf_argn
  1176  4ba6 a24300             	ldx #FP_DIV-IO
  1177  4ba9 20624a             	jsr gf_fx			; radians
  1178  4bac a9a400             	lda #D_VC+4
  1179  4baf 20904a             	jsr gf_stD
  1180  4bb2 a24a00             	ldx #FP_SIN-IO
  1181  4bb5 20624a             	jsr gf_fx
  1182  4bb8 20744d             	jsr @fix
  1183  4bbb a90000             	lda #0
  1184  4bbe 38                 	sec
  1185  4bbf e504               	sbc d1
  1186  4bc1 a06807             	ldy #D_GDX
  1187  4bc4 9738               	sta [a6],y
  1188  4bc6 a9a400             	lda #D_VC+4
  1189  4bc9 20764a             	jsr gf_accD
  1190  4bcc a24b00             	ldx #FP_COS-IO
  1191  4bcf 20624a             	jsr gf_fx
  1192  4bd2 20744d             	jsr @fix
  1193  4bd5 a504               	lda d1
  1194  4bd7 a06a07             	ldy #D_GDY
  1195  4bda 9738               	sta [a6],y
  1196                          	; the colors: $RGB, each channel 0-15 made 0-255 (so the blend can be dithered)
  1197  4bdc a0d001             	ldy #D_GARG+16
  1198  4bdf b738               	lda [a6],y
  1199  4be1 8592               	sta gf_c0			; start
  1200  4be3 a0d401             	ldy #D_GARG+20
  1201  4be6 b738               	lda [a6],y
  1202  4be8 8594               	sta gf_c1			; end
  1203  4bea a20000             	ldx #0				; red, then green, then blue
  1204                          @cl:
  1205  4bed a592               	lda gf_c0
  1206  4bef 209c4d             	jsr @n17
  1207  4bf2 8580               	sta gf_k
  1208  4bf4 8a                 	txa
  1209  4bf5 18                 	clc
  1210  4bf6 697807             	adc #D_GC1
  1211  4bf9 a8                 	tay
  1212  4bfa a580               	lda gf_k
  1213  4bfc e220               	+A8
  1214  4bfe 9738               	sta [a6],y
  1215  4c00 c220               	+A16
  1216  4c02 a594               	lda gf_c1
  1217  4c04 209c4d             	jsr @n17
  1218  4c07 38                 	sec
  1219  4c08 e580               	sbc gf_k
  1220  4c0a 48                 	pha
  1221  4c0b 8a                 	txa
  1222  4c0c 0a                 	asl
  1223  4c0d 697c07             	adc #D_GDR
  1224  4c10 a8                 	tay
  1225  4c11 68                 	pla
  1226  4c12 9738               	sta [a6],y
  1227  4c14 a00400             	ldy #4
  1228                          @c4:
  1229  4c17 0692               	asl gf_c0
  1230  4c19 0694               	asl gf_c1
  1231  4c1b 88                 	dey
  1232  4c1c d0f9               	bne @c4
  1233  4c1e e8                 	inx
  1234  4c1f e00300             	cpx #3
  1235  4c22 d0c9               	bne @cl
  1236                          	; the corners, in order
  1237  4c24 20fa46             	jsr gf_ldargs
  1238  4c27 203647             	jsr gorder
  1239                          	; x and y parts of the value at the corners, 64 bits each: x0*dx x1*dx y0*dy y1*dy
  1240  4c2a a20800             	ldx #d2
  1241  4c2d a06807             	ldy #D_GDX
  1242  4c30 20e94d             	jsr gf_m64
  1243  4c33 a2b000             	ldx #gf_p0
  1244  4c36 20544e             	jsr gf_stq
  1245  4c39 a21000             	ldx #d4
  1246  4c3c a06807             	ldy #D_GDX
  1247  4c3f 20e94d             	jsr gf_m64
  1248  4c42 a2b800             	ldx #gf_p1
  1249  4c45 20544e             	jsr gf_stq
  1250  4c48 a20c00             	ldx #d3
  1251  4c4b a06a07             	ldy #D_GDY
  1252  4c4e 20e94d             	jsr gf_m64
  1253  4c51 a2c000             	ldx #gf_p2
  1254  4c54 20544e             	jsr gf_stq
  1255  4c57 a21400             	ldx #d5
  1256  4c5a a06a07             	ldy #D_GDY
  1257  4c5d 20e94d             	jsr gf_m64
  1258  4c60 a2c800             	ldx #gf_p3
  1259  4c63 20544e             	jsr gf_stq
  1260  4c66 a518               	lda d6
  1261  4c68 d016               	bne @ell
  1262                          	; a rectangle: the smallest and largest of the corners' sums
  1263  4c6a 6496               	stz gf_mf
  1264  4c6c 20a94d             	jsr @mm
  1265  4c6f a2d000             	ldx #gf_mn
  1266  4c72 20544e             	jsr gf_stq			; the min
  1267  4c75 a90080             	lda #$8000
  1268  4c78 8596               	sta gf_mf
  1269  4c7a 20a94d             	jsr @mm				; the max
  1270  4c7d 829400             	brl @range
  1271                          @ell:
  1272                          	; an ellipse: the middle +- sqrt(A^2 + B^2), A and B half the x and y spans
  1273  4c80 a2b800             	ldx #gf_p1
  1274  4c83 20434e             	jsr gf_ldq
  1275  4c86 a2b000             	ldx #gf_p0
  1276  4c89 207f4e             	jsr gf_subq
  1277  4c8c 20b04e             	jsr gf_asrq			; A
  1278  4c8f 20cd4d             	jsr @sq
  1279  4c92 a9a400             	lda #D_VC+4
  1280  4c95 20904a             	jsr gf_stD
  1281  4c98 a2c800             	ldx #gf_p3
  1282  4c9b 20434e             	jsr gf_ldq
  1283  4c9e a2c000             	ldx #gf_p2
  1284  4ca1 207f4e             	jsr gf_subq
  1285  4ca4 20b04e             	jsr gf_asrq			; B
  1286  4ca7 20cd4d             	jsr @sq
  1287  4caa a9a400             	lda #D_VC+4
  1288  4cad 206e4a             	jsr gf_argD
  1289  4cb0 a24400             	ldx #FP_ADD-IO
  1290  4cb3 20624a             	jsr gf_fx
  1291  4cb6 a92100             	lda #X+1			; sqrt
  1292  4cb9 a25200             	ldx #FP_FUNC-IO
  1293  4cbc 20654a             	jsr gf_fa
  1294  4cbf a92700             	lda #X+7			; rounded
  1295  4cc2 a25200             	ldx #FP_FUNC-IO
  1296  4cc5 20654a             	jsr gf_fa
  1297  4cc8 a25400             	ldx #FP_ISAVEC-IO
  1298  4ccb 20624a             	jsr gf_fx
  1299  4cce a20600             	ldx #6
  1300                          @fq:
  1301  4cd1 bfd8fc1b           	lda FPINT,x
  1302  4cd5 95a8               	sta gf_t,x			; e
  1303  4cd7 ca                 	dex
  1304  4cd8 ca                 	dex
  1305  4cd9 10f6               	bpl @fq
  1306  4cdb a2b000             	ldx #gf_p0			; the middle: the sum of all four, halved
  1307  4cde 20434e             	jsr gf_ldq
  1308  4ce1 a2b800             	ldx #gf_p1
  1309  4ce4 20654e             	jsr gf_addq
  1310  4ce7 a2c000             	ldx #gf_p2
  1311  4cea 20654e             	jsr gf_addq
  1312  4ced a2c800             	ldx #gf_p3
  1313  4cf0 20654e             	jsr gf_addq
  1314  4cf3 20b04e             	jsr gf_asrq
  1315  4cf6 a2d800             	ldx #gf_mx
  1316  4cf9 20544e             	jsr gf_stq
  1317  4cfc a2a800             	ldx #gf_t
  1318  4cff 207f4e             	jsr gf_subq			; middle - e
  1319  4d02 a2d000             	ldx #gf_mn
  1320  4d05 20544e             	jsr gf_stq
  1321  4d08 a2d800             	ldx #gf_mx
  1322  4d0b 20434e             	jsr gf_ldq
  1323  4d0e a2a800             	ldx #gf_t
  1324  4d11 20654e             	jsr gf_addq			; middle + e
  1325                          @range:
  1326                          	; Q = the max: the range is max - min
  1327  4d14 a2d000             	ldx #gf_mn
  1328  4d17 207f4e             	jsr gf_subq
  1329  4d1a a08c07             	ldy #D_GRANGE
  1330  4d1d a2a000             	ldx #gf_q
  1331  4d20 20be4e             	jsr gf_xput
  1332  4d23 a08407             	ldy #D_GMIN
  1333  4d26 a2d000             	ldx #gf_mn
  1334  4d29 20be4e             	jsr gf_xput
  1335  4d2c 6480               	stz gf_k			; the shift that brings it under 65536
  1336                          @sh:
  1337  4d2e a5a2               	lda gf_q+2
  1338  4d30 05a4               	ora gf_q+4
  1339  4d32 05a6               	ora gf_q+6
  1340  4d34 f00c               	beq @sd
  1341  4d36 46a6               	lsr gf_q+6
  1342  4d38 66a4               	ror gf_q+4
  1343  4d3a 66a2               	ror gf_q+2
  1344  4d3c 66a0               	ror gf_q
  1345  4d3e e680               	inc gf_k
  1346  4d40 80ec               	bra @sh
  1347                          @sd:
  1348  4d42 a580               	lda gf_k
  1349  4d44 a07407             	ldy #D_GSHIFT
  1350  4d47 9738               	sta [a6],y
  1351  4d49 a5a0               	lda gf_q
  1352  4d4b a07607             	ldy #D_GRNG16
  1353  4d4e 9738               	sta [a6],y
  1354  4d50 a9ff00             	lda #$ff
  1355  4d53 a06607e2209738c2...	+STDB D_GRAD
  1356  4d5c a518               	lda d6
  1357  4d5e d005               	bne @c
  1358  4d60 20b947             	jsr fillrect_core
  1359  4d63 8003               	bra @done
  1360                          @c:
  1361  4d65 20fa47             	jsr ellipse_core		; (D6 = 1: filled)
  1362                          @done:
  1363  4d68 a06607e220a90097...	+CLRDB D_GRAD
  1364  4d73 60                 	rts
  1365                          ; FACC * 4096, rounded -> D1
  1366                          @fix:
  1367  4d74 a90010             	lda #4096
  1368  4d77 20354a             	jsr gf_argn
  1369  4d7a a24200             	ldx #FP_MUL-IO
  1370  4d7d 20624a             	jsr gf_fx
  1371  4d80 a92700             	lda #X+7
  1372  4d83 a25200             	ldx #FP_FUNC-IO
  1373  4d86 20654a             	jsr gf_fa
  1374  4d89 a25400             	ldx #FP_ISAVEC-IO
  1375  4d8c 20624a             	jsr gf_fx
  1376  4d8f afd8fc1b           	lda FPINT
  1377  4d93 8504               	sta d1
  1378  4d95 afdafc1b           	lda FPINT+2
  1379  4d99 8506               	sta d1+2
  1380  4d9b 60                 	rts
  1381                          ; the channel in bits 8-11 of A, 0-15, made 0-255
  1382                          @n17:
  1383  4d9c eb                 	xba
  1384  4d9d 290f00             	and #15
  1385  4da0 8584               	sta gf_sg
  1386  4da2 0a                 	asl
  1387  4da3 0a                 	asl
  1388  4da4 0a                 	asl
  1389  4da5 0a                 	asl
  1390  4da6 0584               	ora gf_sg
  1391  4da8 60                 	rts
  1392                          ; Q = the min (gf_mf = 0) or max ($8000) of x0*dx and x1*dx, plus that of y0*dy and y1*dy
  1393                          @mm:
  1394  4da9 a2b000             	ldx #gf_p0
  1395  4dac 20434e             	jsr gf_ldq
  1396  4daf a2b800             	ldx #gf_p1
  1397  4db2 203b4e             	jsr gf_mmq
  1398  4db5 a2a800             	ldx #gf_t
  1399  4db8 20544e             	jsr gf_stq
  1400  4dbb a2c000             	ldx #gf_p2
  1401  4dbe 20434e             	jsr gf_ldq
  1402  4dc1 a2c800             	ldx #gf_p3
  1403  4dc4 203b4e             	jsr gf_mmq
  1404  4dc7 a2a800             	ldx #gf_t
  1405  4dca 4c654e             	jmp gf_addq
  1406                          ; Q (a 64 bit integer) squared, as a float in FACC
  1407                          @sq:
  1408  4dcd a20600             	ldx #6
  1409                          @sl:
  1410  4dd0 b5a0               	lda gf_q,x
  1411  4dd2 9fd8fc1b           	sta FPINT,x
  1412  4dd6 ca                 	dex
  1413  4dd7 ca                 	dex
  1414  4dd8 10f6               	bpl @sl
  1415  4dda a24700             	ldx #FP_ILOAD-IO
  1416  4ddd 20624a             	jsr gf_fx
  1417  4de0 20af4a             	jsr gf_a2r
  1418  4de3 a24200             	ldx #FP_MUL-IO
  1419  4de6 4c624a             	jmp gf_fx
  1420                          
  1421                          ; Q (gf_q, 64 bits) = the long at X (32 bits, signed) * the word at D_yy(A6) (Y = yy,
  1422                          ; signed)
  1423                          gf_m64:
  1424  4de9 6484               	stz gf_sg
  1425  4deb b500               	lda 0,x
  1426  4ded 8560               	sta rt_x
  1427  4def b502               	lda 2,x
  1428  4df1 8562               	sta rt_x+2
  1429  4df3 1011               	bpl @a
  1430  4df5 38a90000e5608560...	+NEG32 rt_x
  1431  4e04 e684               	inc gf_sg
  1432                          @a:
  1433  4e06 6466               	stz rt_y+2
  1434  4e08 b738               	lda [a6],y
  1435  4e0a 1006               	bpl @b
  1436  4e0c 49ffff             	eor #$ffff
  1437  4e0f 1a                 	inc
  1438  4e10 e684               	inc gf_sg
  1439                          @b:
  1440  4e12 8564               	sta rt_y
  1441  4e14 20f600             	jsr rt_mulu32
  1442  4e17 a20600             	ldx #6
  1443                          @c:
  1444  4e1a b568               	lda rt_r,x
  1445  4e1c 95a0               	sta gf_q,x
  1446  4e1e ca                 	dex
  1447  4e1f ca                 	dex
  1448  4e20 10f8               	bpl @c
  1449  4e22 a584               	lda gf_sg
  1450  4e24 4a                 	lsr
  1451  4e25 9013               	bcc @r
  1452  4e27 a20000             	ldx #0				; Q = -Q
  1453  4e2a 38                 	sec
  1454                          @n:
  1455  4e2b a90000             	lda #0
  1456  4e2e f5a0               	sbc gf_q,x
  1457  4e30 95a0               	sta gf_q,x
  1458  4e32 e8                 	inx
  1459  4e33 e8                 	inx
  1460  4e34 8a                 	txa
  1461  4e35 290800             	and #8
  1462  4e38 f0f1               	beq @n
  1463                          @r:
  1464  4e3a 60                 	rts
  1465                          
  1466                          ; Q = the smaller (gf_mf = 0) or the larger (gf_mf = $8000) of Q and the 64 bits at X
  1467                          ; (signed)
  1468                          gf_mmq:
  1469  4e3b 20994e             	jsr gf_cmpq
  1470  4e3e 4596               	eor gf_mf
  1471  4e40 1001               	bpl gf_ldq
  1472  4e42 60                 	rts
  1473                          ; Q = the 64 bits at X (direct page)
  1474                          gf_ldq:
  1475  4e43 b500               	lda 0,x
  1476  4e45 85a0               	sta gf_q
  1477  4e47 b502               	lda 2,x
  1478  4e49 85a2               	sta gf_q+2
  1479  4e4b b504               	lda 4,x
  1480  4e4d 85a4               	sta gf_q+4
  1481  4e4f b506               	lda 6,x
  1482  4e51 85a6               	sta gf_q+6
  1483  4e53 60                 	rts
  1484                          ; the 64 bits at X = Q
  1485                          gf_stq:
  1486  4e54 a5a0               	lda gf_q
  1487  4e56 9500               	sta 0,x
  1488  4e58 a5a2               	lda gf_q+2
  1489  4e5a 9502               	sta 2,x
  1490  4e5c a5a4               	lda gf_q+4
  1491  4e5e 9504               	sta 4,x
  1492  4e60 a5a6               	lda gf_q+6
  1493  4e62 9506               	sta 6,x
  1494  4e64 60                 	rts
  1495                          ; Q = Q + the 64 bits at X
  1496                          gf_addq:
  1497  4e65 18                 	clc
  1498  4e66 a5a0               	lda gf_q
  1499  4e68 7500               	adc 0,x
  1500  4e6a 85a0               	sta gf_q
  1501  4e6c a5a2               	lda gf_q+2
  1502  4e6e 7502               	adc 2,x
  1503  4e70 85a2               	sta gf_q+2
  1504  4e72 a5a4               	lda gf_q+4
  1505  4e74 7504               	adc 4,x
  1506  4e76 85a4               	sta gf_q+4
  1507  4e78 a5a6               	lda gf_q+6
  1508  4e7a 7506               	adc 6,x
  1509  4e7c 85a6               	sta gf_q+6
  1510  4e7e 60                 	rts
  1511                          ; Q = Q - the 64 bits at X
  1512                          gf_subq:
  1513  4e7f 38                 	sec
  1514  4e80 a5a0               	lda gf_q
  1515  4e82 f500               	sbc 0,x
  1516  4e84 85a0               	sta gf_q
  1517  4e86 a5a2               	lda gf_q+2
  1518  4e88 f502               	sbc 2,x
  1519  4e8a 85a2               	sta gf_q+2
  1520  4e8c a5a4               	lda gf_q+4
  1521  4e8e f504               	sbc 4,x
  1522  4e90 85a4               	sta gf_q+4
  1523  4e92 a5a6               	lda gf_q+6
  1524  4e94 f506               	sbc 6,x
  1525  4e96 85a6               	sta gf_q+6
  1526  4e98 60                 	rts
  1527                          ; N set (and bit 15 of A) if Q < the 64 bits at X (signed)
  1528                          gf_cmpq:
  1529  4e99 38                 	sec
  1530  4e9a a5a0               	lda gf_q
  1531  4e9c f500               	sbc 0,x
  1532  4e9e a5a2               	lda gf_q+2
  1533  4ea0 f502               	sbc 2,x
  1534  4ea2 a5a4               	lda gf_q+4
  1535  4ea4 f504               	sbc 4,x
  1536  4ea6 a5a6               	lda gf_q+6
  1537  4ea8 f506               	sbc 6,x
  1538  4eaa 5003               	bvc @v
  1539  4eac 490080             	eor #$8000
  1540                          @v:
  1541  4eaf 60                 	rts
  1542                          ; Q = Q / 2 (signed)
  1543                          gf_asrq:
  1544  4eb0 a5a6               	lda gf_q+6
  1545  4eb2 c90080             	cmp #$8000
  1546  4eb5 66a6               	ror gf_q+6
  1547  4eb7 66a4               	ror gf_q+4
  1548  4eb9 66a2               	ror gf_q+2
  1549  4ebb 66a0               	ror gf_q
  1550  4ebd 60                 	rts
  1551                          ; the 64 bits at D_yy(A6) (Y = yy) = the 64 bits at X (direct page)
  1552                          gf_xput:
  1553  4ebe a90400             	lda #4
  1554  4ec1 8584               	sta gf_sg
  1555                          @l:
  1556  4ec3 b500               	lda 0,x
  1557  4ec5 9738               	sta [a6],y
  1558  4ec7 e8                 	inx
  1559  4ec8 e8                 	inx
  1560  4ec9 c8                 	iny
  1561  4eca c8                 	iny
  1562  4ecb c684               	dec gf_sg
  1563  4ecd d0f4               	bne @l
  1564  4ecf 60                 	rts
  1565                          ; the 64 bits at X (direct page) = the 64 bits at D_yy(A6) (Y = yy)
  1566                          gf_xget:
  1567  4ed0 a90400             	lda #4
  1568  4ed3 8584               	sta gf_sg
  1569                          @l:
  1570  4ed5 b738               	lda [a6],y
  1571  4ed7 9500               	sta 0,x
  1572  4ed9 e8                 	inx
  1573  4eda e8                 	inx
  1574  4edb c8                 	iny
  1575  4edc c8                 	iny
  1576  4edd c684               	dec gf_sg
  1577  4edf d0f4               	bne @l
  1578  4ee1 60                 	rts
  1579                          
  1580                          ; the gradient's color at (D2, D3) -> D0 (a 4096 color pixel, not swapped: see the top).
  1581                          ; keeps everything else
  1582                          gradpix:
  1583  4ee2 a508               	lda d2
  1584  4ee4 8560               	sta rt_x
  1585  4ee6 a06807             	ldy #D_GDX
  1586  4ee9 b738               	lda [a6],y
  1587  4eeb 8564               	sta rt_y
  1588  4eed 203100             	jsr rt_muls16
  1589  4ef0 a56885a0a56a85a2   	+MOV32 rt_r,gf_q
  1590  4ef8 a50c               	lda d3
  1591  4efa 8560               	sta rt_x
  1592  4efc a06a07             	ldy #D_GDY
  1593  4eff b738               	lda [a6],y
  1594  4f01 8564               	sta rt_y
  1595  4f03 203100             	jsr rt_muls16
  1596  4f06 18a5a0656885a0a5...	+ADD32 rt_r,gf_q		; the value here (64 bits)
  1597  4f13 a5a2               	lda gf_q+2
  1598  4f15 c90080             	cmp #$8000
  1599  4f18 a90000             	lda #0
  1600  4f1b 9001               	bcc @x
  1601  4f1d 3a                 	dec
  1602                          @x:
  1603  4f1e 85a4               	sta gf_q+4
  1604  4f20 85a6               	sta gf_q+6
  1605  4f22 a20000             	ldx #0				; how far along from the start
  1606  4f25 a08407             	ldy #D_GMIN
  1607  4f28 38                 	sec
  1608                          @s:
  1609  4f29 b5a0               	lda gf_q,x
  1610  4f2b f738               	sbc [a6],y
  1611  4f2d 95a0               	sta gf_q,x
  1612  4f2f c8                 	iny
  1613  4f30 c8                 	iny
  1614  4f31 e8                 	inx
  1615  4f32 e8                 	inx
  1616  4f33 8a                 	txa
  1617  4f34 290800             	and #8
  1618  4f37 f0f0               	beq @s
  1619  4f39 a5a6               	lda gf_q+6
  1620  4f3b 1008               	bpl @p
  1621  4f3d 64a0               	stz gf_q
  1622  4f3f 64a2               	stz gf_q+2
  1623  4f41 64a4               	stz gf_q+4
  1624  4f43 64a6               	stz gf_q+6
  1625                          @p:
  1626  4f45 a20000             	ldx #0				; no further than the end
  1627  4f48 a08c07             	ldy #D_GRANGE
  1628  4f4b 38                 	sec
  1629                          @c:
  1630  4f4c b738               	lda [a6],y
  1631  4f4e f5a0               	sbc gf_q,x
  1632  4f50 c8                 	iny
  1633  4f51 c8                 	iny
  1634  4f52 e8                 	inx
  1635  4f53 e8                 	inx
  1636  4f54 8a                 	txa
  1637  4f55 290800             	and #8
  1638  4f58 f0f2               	beq @c
  1639  4f5a b009               	bcs @q
  1640  4f5c a08c07             	ldy #D_GRANGE
  1641  4f5f a2a000             	ldx #gf_q
  1642  4f62 20d04e             	jsr gf_xget
  1643                          @q:
  1644  4f65 6486               	stz gf_f			; the fraction, 0-256
  1645  4f67 a07607             	ldy #D_GRNG16
  1646  4f6a b738               	lda [a6],y
  1647  4f6c f033               	beq @f
  1648  4f6e 8564               	sta rt_y
  1649  4f70 a07407             	ldy #D_GSHIFT			; shift right: then it's under 65536
  1650  4f73 b738               	lda [a6],y
  1651  4f75 aa                 	tax
  1652                          @sl:
  1653  4f76 ca                 	dex
  1654  4f77 300a               	bmi @sd
  1655  4f79 46a6               	lsr gf_q+6
  1656  4f7b 66a4               	ror gf_q+4
  1657  4f7d 66a2               	ror gf_q+2
  1658  4f7f 66a0               	ror gf_q
  1659  4f81 80f3               	bra @sl
  1660                          @sd:
  1661  4f83 a5a0               	lda gf_q			; (that, 16 bits) << 8 / the range
  1662  4f85 eb                 	xba
  1663  4f86 aa                 	tax
  1664  4f87 2900ff             	and #$ff00
  1665  4f8a 8560               	sta rt_x
  1666  4f8c 8a                 	txa
  1667  4f8d 29ff00             	and #$00ff
  1668  4f90 8562               	sta rt_x+2
  1669  4f92 206300             	jsr rt_divu16
  1670  4f95 a568               	lda rt_r
  1671  4f97 c90101             	cmp #257
  1672  4f9a 9003               	bcc @fs
  1673  4f9c a90001             	lda #256
  1674                          @fs:
  1675  4f9f 8586               	sta gf_f
  1676                          @f:
  1677                          	; the dither for this pixel
  1678  4fa1 a50c               	lda d3
  1679  4fa3 290300             	and #3
  1680  4fa6 0a                 	asl
  1681  4fa7 0a                 	asl
  1682  4fa8 8580               	sta gf_k
  1683  4faa a508               	lda d2
  1684  4fac 290300             	and #3
  1685  4faf 0580               	ora gf_k
  1686  4fb1 aa                 	tax
  1687  4fb2 a90800             	lda #8				; no dither: round to the nearest level
  1688  4fb5 8588               	sta gf_dt
  1689  4fb7 a08207b73829ff00   	+LDDB D_NODITHER
  1690  4fbf d008               	bne @nd
  1691  4fc1 bd1850             	lda gf_bayer,x
  1692  4fc4 29ff00             	and #$00ff
  1693  4fc7 8588               	sta gf_dt
  1694                          @nd:
  1695                          	; each channel: start + (end - start) * f / 256, then 8 bits -> 4
  1696  4fc9 6400               	stz d0				; the pixel
  1697  4fcb 6402               	stz d0+2
  1698  4fcd a20000             	ldx #0
  1699                          @ch:
  1700  4fd0 da                 	phx
  1701  4fd1 8a                 	txa
  1702  4fd2 0a                 	asl
  1703  4fd3 697c07             	adc #D_GDR
  1704  4fd6 a8                 	tay
  1705  4fd7 b738               	lda [a6],y
  1706  4fd9 8560               	sta rt_x
  1707  4fdb a586               	lda gf_f
  1708  4fdd 8564               	sta rt_y
  1709  4fdf 203100             	jsr rt_muls16
  1710  4fe2 a569               	lda rt_r+1			; (asr 8, the low word)
  1711  4fe4 8580               	sta gf_k
  1712  4fe6 a301               	lda 1,s
  1713  4fe8 18                 	clc
  1714  4fe9 697807             	adc #D_GC1
  1715  4fec a8                 	tay
  1716  4fed b738               	lda [a6],y
  1717  4fef 29ff00             	and #$00ff
  1718  4ff2 18                 	clc
  1719  4ff3 6580               	adc gf_k
  1720  4ff5 18                 	clc
  1721  4ff6 6588               	adc gf_dt			; dither
  1722  4ff8 4a                 	lsr
  1723  4ff9 4a                 	lsr
  1724  4ffa 4a                 	lsr
  1725  4ffb 4a                 	lsr
  1726  4ffc c91000             	cmp #16
  1727  4fff 9003               	bcc @cc
  1728  5001 a90f00             	lda #15
  1729                          @cc:
  1730  5004 8580               	sta gf_k
  1731  5006 a500               	lda d0
  1732  5008 0a                 	asl
  1733  5009 0a                 	asl
  1734  500a 0a                 	asl
  1735  500b 0a                 	asl
  1736  500c 0580               	ora gf_k
  1737  500e 8500               	sta d0
  1738  5010 fa                 	plx
  1739  5011 e8                 	inx
  1740  5012 e00300             	cpx #3
  1741  5015 d0b9               	bne @ch
  1742  5017 60                 	rts
  1743                          gf_bayer:
  1744  5018 0008020a0c040e06...	!byte 0,8,2,10, 12,4,14,6, 3,11,1,9, 15,7,13,5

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
    37  5028 a02800b7388520c8...	+LDD32 D_CURLIN,a0
    38  5035 a00200             	ldy #LNUM
    39  5038 b720               	lda [a0],y
    40  503a c8                 	iny
    41  503b c8                 	iny
    42  503c 3720               	and [a0],y
    43  503e 1a                 	inc				; DIRECT ($ffffffff)?
    44  503f d006               	bne +
    45  5041 a918004ce31c       	+ERROR E_ID
    46  5047 203657             +	jsr df_peek
    47  504a a2cc00             	ldx #TK_FN
    48  504d c9cc00             	cmp #TK_FN
    49  5050 f00e               	beq @ok
    50  5052 a2c000             	ldx #TK_PROC
    51  5055 c9c000             	cmp #TK_PROC
    52  5058 f006               	beq @ok
    53                          @sn:
    54  505a a900004ce31c       	+ERROR E_SN
    55                          @ok:
    56  5060 8618               	stx d6
    57  5062 641a               	stz d6+2
    58  5064 e634d002e636       	+INC32 a5
    59  506a d418               	pei (d6)
    60  506c 209035             	jsr getname
    61  506f 68                 	pla
    62  5070 8518               	sta d6
    63  5072 641a               	stz d6+2
    64  5074 c9c000             	cmp #TK_PROC
    65  5077 d007               	bne @k
    66  5079 a90500             	lda #K_PROC
    67  507c 851c               	sta d7
    68  507e 641e               	stz d7+2
    69                          @k:
    70  5080 a51c               	lda d7
    71  5082 094000             	ora #$40
    72  5085 851c               	sta d7
    73  5087 d418               	pei (d6)
    74  5089 206d36             	jsr findvar
    75  508c a5200522           	+TST32 a0
    76  5090 f005               	beq @new
    77  5092 201b37             	jsr vardata
    78  5095 800d               	bra @set
    79                          @new:
    80  5097 a908008518a90000...	+LDI32 8,d6
    81  50a1 205837             	jsr newvar
    82                          @set:
    83  50a4 68                 	pla
    84  50a5 8518               	sta d6
    85  50a7 641a               	stz d6+2
    86  50a9 a534               	lda a5				; the parameters, then = expression or the body
    87  50ab 8724               	sta [a1]
    88  50ad a00200             	ldy #2
    89  50b0 a536               	lda a5+2
    90  50b2 9724               	sta [a1],y
    91  50b4 a02800             	ldy #D_CURLIN
    92  50b7 b738               	lda [a6],y
    93  50b9 aa                 	tax
    94  50ba c8                 	iny
    95  50bb c8                 	iny
    96  50bc b738               	lda [a6],y
    97  50be a00600             	ldy #6
    98  50c1 9724               	sta [a1],y
    99  50c3 88                 	dey
   100  50c4 88                 	dey
   101  50c5 8a                 	txa
   102  50c6 9724               	sta [a1],y
   103                          	; past the parameters
   104  50c8 203657             	jsr df_peek
   105  50cb c92800             	cmp #'('
   106  50ce d014               	bne @np
   107                          @pp:
   108  50d0 a73429ff00         	+GETC a5
   109  50d5 aa                 	tax
   110  50d6 e634d002e636       	+INC32 a5
   111  50dc 8a                 	txa
   112  50dd f028               	beq @sn1
   113  50df c92900             	cmp #')'
   114  50e2 d0ec               	bne @pp
   115                          @np:
   116  50e4 203657             	jsr df_peek
   117  50e7 c93d00             	cmp #'='
   118  50ea d021               	bne @multi
   119  50ec a518               	lda d6
   120  50ee c9c000             	cmp #TK_PROC
   121  50f1 f014               	beq @sn1
   122  50f3 a5348520a5368522   	+MOV32 a5,a0			; one line: nothing to run here
   123  50fb 202710             	jsr skipstmt
   124  50fe a5208534a5228536   	+MOV32 a0,a5
   125  5106 60                 	rts
   126                          @sn1:
   127  5107 a900004ce31c       	+ERROR E_SN
   128                          @multi:
   129                          	; running into a multi-line definition: go past its END FN / END PROC
   130  510d a5348520a5368522   	+MOV32 a5,a0
   131  5115 a02800b7388524c8...	+LDD32 D_CURLIN,a1
   132  5122 64146416           	+CLR32 d5			; block IF depth
   133  5126 202710             	jsr skipstmt
   134                          @l:
   135  5129 207910             	jsr nextstmt
   136  512c a500               	lda d0
   137  512e 3077               	bmi @df
   138  5130 203f57             	jsr df_pk0
   139  5133 c98a00             	cmp #TK_IF
   140  5136 f04a               	beq @if
   141  5138 c9a300             	cmp #TK_ENDIF
   142  513b f057               	beq @endif
   143  513d c98000             	cmp #TK_END
   144  5140 d060               	bne @n
   145  5142 a5140516           	+TST32 d5
   146  5146 d05a               	bne @n
   147  5148 a00100             	ldy #1
   148                          @e:
   149  514b b720               	lda [a0],y
   150  514d 29ff00             	and #$00ff
   151  5150 c8                 	iny
   152  5151 c92000             	cmp #' '
   153  5154 f0f5               	beq @e
   154  5156 c518               	cmp d6
   155  5158 d048               	bne @n
   156  515a 98                 	tya				; found: carry on after it
   157  515b 18                 	clc
   158  515c 6520               	adc a0
   159  515e 8534               	sta a5
   160  5160 a522               	lda a0+2
   161  5162 690000             	adc #0
   162  5165 8536               	sta a5+2
   163  5167 a02800a5249738c8...	+STD32 a1,D_CURLIN
   164  5174 a05800e220a90097...	+CLRDB D_SLIF
   165  517f 4c531b             	jmp after_stmt
   166                          @if:
   167  5182 20df28             	jsr isblockif
   168  5185 a500               	lda d0
   169  5187 d006               	bne @ie
   170  5189 e614d002e616       	+INC32 d5
   171                          @ie:
   172  518f 206910             	jsr skipeol
   173  5192 8095               	bra @l
   174                          @endif:
   175  5194 a5140516           	+TST32 d5
   176  5198 f008               	beq @n
   177  519a a514d002c616c614   	+DEC32 d5
   178                          @n:
   179  51a2 202710             	jsr skipstmt
   180  51a5 8082               	bra @l
   181                          @df:
   182  51a7 a91b004ce31c       	+ERROR E_DF
   183                          
   184                          ; the definition of FN/PROC D_NAME of kind D7 ($40 set) -> A1 = its data (pointer to the
   185                          ; parameters, line). If it hasn't been DEFined yet, it's looked for in the program
   186                          udef:
   187  51ad 206d36             	jsr findvar
   188  51b0 a5200522           	+TST32 a0
   189  51b4 f003               	beq +
   190  51b6 4c1b37             	jmp vardata
   191  51b9 d41ad418           +	+PUSH32 d6
   192  51bd d41ed41c           	+PUSH32 d7
   193  51c1 a9cc00             	lda #TK_FN
   194  51c4 a61c               	ldx d7
   195  51c6 e04500             	cpx #$40+K_PROC
   196  51c9 d003               	bne +
   197  51cb a9c000             	lda #TK_PROC
   198  51ce 8518               +	sta d6
   199  51d0 641a               	stz d6+2
   200  51d2 18a5386900408524...	+LEAD D_SIZE,a1
   201                          @l:
   202  51e1 a724               	lda [a1]
   203  51e3 d012               	bne +
   204  51e5 68851c68851e       	+POP32 d7
   205  51eb 68851868851a       	+POP32 d6
   206  51f1 a915004ce31c       	+ERROR E_UF
   207  51f7 18                 +	clc
   208  51f8 a524               	lda a1
   209  51fa 690600             	adc #LH
   210  51fd 8520               	sta a0
   211  51ff a526               	lda a1+2
   212  5201 690000             	adc #0
   213  5204 8522               	sta a0+2
   214  5206 203f57             	jsr df_pk0
   215  5209 c9b800             	cmp #TK_DEF
   216  520c d018               	bne @nx
   217  520e e620d002e622       	+INC32 a0
   218  5214 203f57             	jsr df_pk0
   219  5217 c518               	cmp d6
   220  5219 d00b               	bne @nx
   221  521b e620d002e622       	+INC32 a0
   222  5221 203f57             	jsr df_pk0
   223  5224 800e               	bra @nm
   224                          @nx:
   225  5226 a724               	lda [a1]
   226  5228 18                 	clc
   227  5229 6524               	adc a1
   228  522b 8524               	sta a1
   229  522d 9002               	bcc +
   230  522f e626               	inc a1+2
   231  5231 4ce151             +	jmp @l
   232                          @nm:
   233                          	; the same name? (a3 = a0 - D_NAME, so [a3],y and [a6],y go side by side)
   234  5234 38                 	sec
   235  5235 a520               	lda a0
   236  5237 e96000             	sbc #D_NAME
   237  523a 852c               	sta a3
   238  523c a522               	lda a0+2
   239  523e e90000             	sbc #0
   240  5241 852e               	sta a3+2
   241  5243 a05e00b738         	+LDD D_NAMELEN
   242  5248 18                 	clc
   243  5249 696000             	adc #D_NAME
   244  524c 858e               	sta df_t
   245  524e a06000             	ldy #D_NAME
   246                          @c:
   247  5251 b72c               	lda [a3],y
   248  5253 5738               	eor [a6],y
   249  5255 29ff00             	and #$00ff
   250  5258 d0cc               	bne @nx
   251  525a c8                 	iny
   252  525b c48e               	cpy df_t
   253  525d d0f2               	bne @c
   254  525f 98                 	tya
   255  5260 18                 	clc
   256  5261 652c               	adc a3
   257  5263 8520               	sta a0
   258  5265 a52e               	lda a3+2
   259  5267 690000             	adc #0
   260  526a 8522               	sta a0+2
   261  526c a72029ff00         	+GETC a0			; the name has to end here
   262  5271 8500               	sta d0
   263  5273 20e20f             	jsr isalpha
   264  5276 90ae               	bcc @nx
   265  5278 a72029ff00         	+GETC a0
   266  527d 8500               	sta d0
   267  527f 20fc0f             	jsr isdigit
   268  5282 90a2               	bcc @nx
   269                          	; and have the same type
   270  5284 a72029ff00         	+GETC a0
   271  5289 a20400             	ldx #K_STR
   272  528c c92400             	cmp #'$'
   273  528f f015               	beq @s3
   274  5291 a20100             	ldx #K_INT
   275  5294 c92500             	cmp #'%'
   276  5297 f00d               	beq @s3
   277  5299 a20200             	ldx #K_LONG
   278  529c c92600             	cmp #'&'
   279  529f f005               	beq @s3
   280  52a1 a20300             	ldx #K_FLT
   281  52a4 8006               	bra @s4
   282                          @s3:
   283  52a6 e620d002e622       	+INC32 a0			; past the suffix
   284                          @s4:
   285  52ac a518               	lda d6
   286  52ae c9c000             	cmp #TK_PROC
   287  52b1 d008               	bne @s5
   288  52b3 e00300             	cpx #K_FLT			; a PROC name has no suffix
   289  52b6 d00b               	bne @nx2
   290  52b8 a20500             	ldx #K_PROC
   291                          @s5:
   292  52bb 8a                 	txa
   293  52bc 094000             	ora #$40
   294  52bf c51c               	cmp d7
   295  52c1 f003               	beq +
   296                          @nx2:
   297  52c3 4c2652             	jmp @nx
   298                          +	; found: remember it
   299  52c6 d422d420           	+PUSH32 a0
   300  52ca d426d424           	+PUSH32 a1
   301  52ce a908008518a90000...	+LDI32 8,d6
   302  52d8 205837             	jsr newvar
   303  52db 68852868852a       	+POP32 a2
   304  52e1 688520688522       	+POP32 a0
   305  52e7 a520               	lda a0
   306  52e9 8724               	sta [a1]
   307  52eb a00200             	ldy #2
   308  52ee a522               	lda a0+2
   309  52f0 9724               	sta [a1],y
   310  52f2 c8                 	iny
   311  52f3 c8                 	iny
   312  52f4 a528               	lda a2
   313  52f6 9724               	sta [a1],y
   314  52f8 c8                 	iny
   315  52f9 c8                 	iny
   316  52fa a52a               	lda a2+2
   317  52fc 9724               	sta [a1],y
   318  52fe 68851c68851e       	+POP32 d7
   319  5304 68851868851a       	+POP32 d6
   320  530a 60                 	rts
   321                          
   322                          ; FNname[(arg, ...)]: a user function
   323                          fn_user:
   324  530b 209035             	jsr getname
   325  530e a51c               	lda d7
   326  5310 094000             	ora #$40
   327  5313 851c               	sta d7
   328  5315 a90100             	lda #1
   329  5318 801a               	bra df_uc
   330                          
   331                          ; PROCname[(arg, ...)]: run a procedure
   332                          st_proc:
   333  531a 209035             	jsr getname
   334  531d a51c               	lda d7
   335  531f c90300             	cmp #K_FLT			; no suffix
   336  5322 f006               	beq +
   337  5324 a900004ce31c       	+ERROR E_SN
   338  532a a94500             +	lda #$40+K_PROC
   339  532d 851c               	sta d7
   340  532f 641e               	stz d7+2
   341  5331 a90200             	lda #2
   342                          df_uc:
   343  5334 8514               	sta d5
   344  5336 6416               	stz d5+2
   345                          	; fall into ucall
   346                          
   347                          ; call FN/PROC D_NAME (kind D7, $40 set; D5 = 1 FN, 2 PROC), A5 at its arguments
   348                          ucall:
   349  5338 d414               	pei (d5)
   350  533a 20ad51             	jsr udef			; -> A1
   351  533d 68                 	pla
   352  533e 8514               	sta d5
   353  5340 3b                 	tsc				; the frame
   354  5341 38                 	sec
   355  5342 e98802             	sbc #FN_XSIZE
   356  5345 1b                 	tcs
   357  5346 206d56             	jsr df_setfp
   358  5349 a0d001             	ldy #FN_TYPE
   359  534c a514               	lda d5
   360  534e 9780               	sta [df_fp],y
   361  5350 a00400             	ldy #FN_CNT
   362  5353 a90000             	lda #0
   363  5356 9780               	sta [df_fp],y
   364  5358 a51c               	lda d7
   365  535a 293f00             	and #$3f
   366  535d a00600             	ldy #FN_KIND
   367  5360 9780               	sta [df_fp],y
   368  5362 a23400             	ldx #a5
   369  5365 a00800             	ldy #FN_CALLER
   370  5368 209756             	jsr df_putl
   371  536b a00400             	ldy #4
   372  536e b724               	lda [a1],y
   373  5370 8540               	sta t0
   374  5372 c8                 	iny
   375  5373 c8                 	iny
   376  5374 b724               	lda [a1],y
   377  5376 8542               	sta t0+2
   378  5378 a24000             	ldx #t0
   379  537b a0d401             	ldy #FN_LINE
   380  537e 209756             	jsr df_putl
   381  5381 a724               	lda [a1]			; the definition
   382  5383 8534               	sta a5
   383  5385 a00200             	ldy #2
   384  5388 b724               	lda [a1],y
   385  538a 8536               	sta a5+2
   386                          	; the parameter names
   387  538c 203657             	jsr df_peek
   388  538f c92800             	cmp #'('
   389  5392 d064               	bne @np
   390  5394 e634d002e636       	+INC32 a5
   391                          @pl:
   392  539a 207b56             	jsr df_cnt
   393  539d c90800             	cmp #FN_MAX
   394  53a0 b078               	bcs @sn
   395  53a2 209035             	jsr getname
   396  53a5 206d56             	jsr df_setfp
   397  53a8 207b56             	jsr df_cnt
   398  53ab 208156             	jsr df_ent			; A0 = the entry
   399  53ae a05e00b738         	+LDD D_NAMELEN
   400  53b3 eb                 	xba				; kind.b, namelen.b
   401  53b4 051c               	ora d7
   402  53b6 a00400             	ldy #4
   403  53b9 9720               	sta [a0],y
   404  53bb a05e00b738         	+LDD D_NAMELEN			; the name (padded to even: the pad is before the data)
   405  53c0 18                 	clc
   406  53c1 696000             	adc #D_NAME
   407  53c4 858e               	sta df_t
   408  53c6 18                 	clc
   409  53c7 a520               	lda a0
   410  53c9 69a6ff             	adc #6-D_NAME
   411  53cc 852c               	sta a3
   412  53ce 642e               	stz a3+2
   413  53d0 a06000             	ldy #D_NAME
   414  53d3 b738               -	lda [a6],y
   415  53d5 972c               	sta [a3],y
   416  53d7 c8                 	iny
   417  53d8 c8                 	iny
   418  53d9 c48e               	cpy df_t
   419  53db 90f6               	bcc -
   420  53dd 207b56             	jsr df_cnt
   421  53e0 1a                 	inc
   422  53e1 9780               	sta [df_fp],y
   423  53e3 203657             	jsr df_peek
   424  53e6 aa                 	tax
   425  53e7 e634d002e636       	+INC32 a5
   426  53ed 8a                 	txa
   427  53ee c92c00             	cmp #','
   428  53f1 f0a7               	beq @pl
   429  53f3 c92900             	cmp #')'
   430  53f6 d022               	bne @sn
   431                          @np:
   432  53f8 a0d201             	ldy #FN_MULTI
   433  53fb a90000             	lda #0
   434  53fe 9780               	sta [df_fp],y
   435  5400 203657             	jsr df_peek
   436  5403 c93d00             	cmp #'='
   437  5406 d01e               	bne @mul
   438  5408 a0d001             	ldy #FN_TYPE
   439  540b b780               	lda [df_fp],y
   440  540d c90200             	cmp #2
   441  5410 f008               	beq @sn
   442  5412 e634d002e636       	+INC32 a5
   443  5418 8014               	bra @ex
   444                          @sn:
   445  541a a900004ce31c       	+ERROR E_SN
   446                          @tm:
   447  5420 a903004ce31c       	+ERROR E_TM
   448                          @mul:
   449  5426 a90100             	lda #1				; the body starts after the DEF statement
   450  5429 a0d201             	ldy #FN_MULTI
   451  542c 9780               	sta [df_fp],y
   452                          @ex:
   453  542e a23400             	ldx #a5
   454  5431 a00c00             	ldy #FN_EXPR
   455  5434 209756             	jsr df_putl
   456                          	; the arguments, worked out where the function is used
   457  5437 a23400             	ldx #a5
   458  543a a00800             	ldy #FN_CALLER
   459  543d 20a256             	jsr df_getl
   460  5440 207b56             	jsr df_cnt
   461  5443 d003               	bne +
   462  5445 4ccd54             	jmp @go
   463  5448 a92800850020c70f   +	+EXPECT '('
   464  5450 a90000             	lda #0
   465                          @al:
   466  5453 48                 	pha				; the argument's number
   467  5454 20153c             	jsr eval
   468  5457 206856             	jsr df_setfp2
   469  545a a301               	lda 1,s
   470  545c 208156             	jsr df_ent			; A0 = the parameter
   471  545f a00400             	ldy #4
   472  5462 b720               	lda [a0],y
   473  5464 29ff00             	and #$00ff
   474  5467 851c               	sta d7
   475  5469 641e               	stz d7+2
   476  546b 201b37             	jsr vardata			; A1 = the parameter's data
   477  546e a90000             	lda #0				; (a fresh parameter: nothing to free)
   478  5471 a00600             	ldy #6
   479  5474 9724               -	sta [a1],y
   480  5476 88                 	dey
   481  5477 88                 	dey
   482  5478 10fa               	bpl -
   483  547a a51c               	lda d7
   484  547c c90400             	cmp #K_STR
   485  547f d029               	bne @an
   486  5481 a08000b738         	+LDD D_VA
   487  5486 c90300             	cmp #T_STR
   488  5489 d095               	bne @tm
   489  548b 38                 	sec				; strings are passed as they are
   490  548c a524               	lda a1
   491  548e e98400             	sbc #D_VA+4
   492  5491 852c               	sta a3
   493  5493 a526               	lda a1+2
   494  5495 e90000             	sbc #0
   495  5498 852e               	sta a3+2
   496  549a a08400             	ldy #D_VA+4
   497  549d b738               -	lda [a6],y
   498  549f 972c               	sta [a3],y
   499  54a1 c8                 	iny
   500  54a2 c8                 	iny
   501  54a3 c08c00             	cpy #D_VA+12
   502  54a6 d0f5               	bne -
   503  54a8 8003               	bra @ad
   504                          @an:
   505  54aa 20183b             	jsr assign
   506                          @ad:
   507  54ad 206856             	jsr df_setfp2
   508  54b0 68                 	pla
   509  54b1 1a                 	inc
   510  54b2 a00400             	ldy #FN_CNT
   511  54b5 d780               	cmp [df_fp],y
   512  54b7 f00c               	beq @ae
   513  54b9 48                 	pha
   514  54ba a92c00850020c70f   	+EXPECT ','
   515  54c2 68                 	pla
   516  54c3 808e               	bra @al
   517                          @ae:
   518  54c5 a92900850020c70f   	+EXPECT ')'
   519                          @go:
   520  54cd 206d56             	jsr df_setfp
   521  54d0 a01407b7388540c8...	+LDD32 D_FNFRAME,t0
   522  54dd a24000             	ldx #t0
   523  54e0 a00000             	ldy #FN_PREV
   524  54e3 209756             	jsr df_putl
   525  54e6 a01407a5809738c8...	+STD32 df_fp,D_FNFRAME
   526  54f3 a23400             	ldx #a5
   527  54f6 a00800             	ldy #FN_CALLER
   528  54f9 209756             	jsr df_putl
   529  54fc a0d201             	ldy #FN_MULTI
   530  54ff b780               	lda [df_fp],y
   531  5501 d01c               	bne @body
   532                          	; one line: the expression
   533  5503 a23400             	ldx #a5
   534  5506 a00c00             	ldy #FN_EXPR
   535  5509 20a256             	jsr df_getl
   536  550c 20153c             	jsr eval
   537  550f 203657             	jsr df_peek			; the definition has to end there
   538  5512 f008               	beq +
   539  5514 c93a00             	cmp #':'
   540  5517 f003               	beq +
   541  5519 82fefe             	brl @sn
   542  551c 82a700             +	brl @end
   543                          @body:
   544                          	; run the body like a program, until RETURN value or END PROC
   545  551f a90000             	lda #0
   546  5522 20e756             	jsr df_xfer			; save the caller's state
   547  5525 204c26             	jsr pushframe
   548  5528 a90500             	lda #F_CALL
   549  552b a00000             	ldy #FR_TYPE
   550  552e 9720               	sta [a0],y
   551  5530 206d56             	jsr df_setfp
   552  5533 a06007a5809738c8...	+STD32 df_fp,D_CALLFR
   553  5540 a22000             	ldx #D_TMPPTR			; the caller's temporaries stay put
   554  5543 a05807             	ldy #D_TMPBASE
   555  5546 20ad56             	jsr df_dd
   556  5549 a21c00             	ldx #D_STRTOP			; and so do the strings it can see
   557  554c a05c07             	ldy #D_GCFLOOR
   558  554f 20ad56             	jsr df_dd
   559  5552 a24000             	ldx #t0
   560  5555 a0d401             	ldy #FN_LINE
   561  5558 20a256             	jsr df_getl
   562  555b a02800a5409738c8...	+STD32 t0,D_CURLIN
   563  5568 a23400             	ldx #a5
   564  556b a00c00             	ldy #FN_EXPR
   565  556e 20a256             	jsr df_getl
   566  5571 a05800e220a90097...	+CLRDB D_SLIF
   567  557c 205856             	jsr @run			; comes back at RETURN value / END PROC
   568  557f 206d56             	jsr df_setfp
   569  5582 a90100             	lda #1
   570  5585 20e756             	jsr df_xfer			; and put it back
   571                          	; string parameters given new values in the body own heap blocks: let them go
   572  5588 a00400             	ldy #FN_CNT
   573  558b b780               	lda [df_fp],y
   574  558d 850c               	sta d3
   575  558f 18                 	clc
   576  5590 a580               	lda df_fp
   577  5592 691000             	adc #FN_ENT
   578  5595 8520               	sta a0
   579  5597 6422               	stz a0+2
   580                          @fp:
   581  5599 c60c               	dec d3
   582  559b 3029               	bmi @end
   583  559d a00400             	ldy #4
   584  55a0 b720               	lda [a0],y
   585  55a2 29ff00             	and #$00ff
   586  55a5 c90400             	cmp #K_STR
   587  55a8 d012               	bne @fx
   588  55aa d40c               	pei (d3)
   589  55ac d420               	pei (a0)
   590  55ae 201b37             	jsr vardata
   591  55b1 201c7e             	jsr freestr
   592  55b4 68                 	pla
   593  55b5 8520               	sta a0
   594  55b7 6422               	stz a0+2
   595  55b9 68                 	pla
   596  55ba 850c               	sta d3
   597                          @fx:
   598  55bc 18                 	clc
   599  55bd a520               	lda a0
   600  55bf 693800             	adc #FN_ESIZE
   601  55c2 8520               	sta a0
   602  55c4 80d3               	bra @fp
   603                          @end:
   604  55c6 206d56             	jsr df_setfp
   605  55c9 a24000             	ldx #t0
   606  55cc a00000             	ldy #FN_PREV
   607  55cf 20a256             	jsr df_getl
   608  55d2 a01407a5409738c8...	+STD32 t0,D_FNFRAME
   609  55df a23400             	ldx #a5
   610  55e2 a00800             	ldy #FN_CALLER
   611  55e5 20a256             	jsr df_getl
   612  55e8 a00600             	ldy #FN_KIND
   613  55eb b780               	lda [df_fp],y
   614  55ed 851c               	sta d7
   615  55ef 641e               	stz d7+2
   616  55f1 a0d001             	ldy #FN_TYPE
   617  55f4 b780               	lda [df_fp],y
   618  55f6 8514               	sta d5
   619  55f8 6416               	stz d5+2
   620  55fa 3b                 	tsc				; drop the frame
   621  55fb 18                 	clc
   622  55fc 698802             	adc #FN_XSIZE
   623  55ff 1b                 	tcs
   624  5600 a514               	lda d5
   625  5602 c90200             	cmp #2
   626  5605 f04a               	beq @rts			; a PROC gives nothing back
   627                          	; the result as the function's type
   628  5607 a08000b738         	+LDD D_VA
   629  560c a61c               	ldx d7
   630  560e e00400             	cpx #K_STR
   631  5611 d006               	bne @rn
   632  5613 c90300             	cmp #T_STR
   633  5616 d03a               	bne @tm2
   634  5618 60                 	rts
   635                          @rn:
   636  5619 c90300             	cmp #T_STR
   637  561c f034               	beq @tm2
   638  561e 18a5386980008520...	+LEAD D_VA,a0
   639  562d a51c               	lda d7
   640  562f c90300             	cmp #K_FLT
   641  5632 d003               	bne +
   642  5634 4c6d75             	jmp toflt
   643  5637 d41c               +	pei (d7)
   644  5639 201575             	jsr toint
   645  563c 68                 	pla
   646  563d c90100             	cmp #K_INT
   647  5640 d00f               	bne @rts
   648  5642 a90000             	lda #0				; 32 bits
   649  5645 a606               	ldx d1+2
   650  5647 1001               	bpl +
   651  5649 3a                 	dec
   652  564a 8500               +	sta d0
   653  564c 8502               	sta d0+2
   654  564e 4ce280             	jmp setint
   655                          @rts:
   656  5651 60                 	rts
   657                          @tm2:
   658  5652 a903004ce31c       	+ERROR E_TM
   659                          @run:
   660  5658 3b                 	tsc				; each statement in the body starts from here
   661  5659 a05407             	ldy #D_STMTSP
   662  565c 9738               	sta [a6],y
   663  565e c8                 	iny
   664  565f c8                 	iny
   665  5660 a90000             	lda #0
   666  5663 9738               	sta [a6],y
   667  5665 4c1f1a             	jmp newstmt
   668                          
   669                          ; df_fp = the frame of the call being set up: called from ucall with nothing else on the
   670                          ; stack (df_setfp), or with one word on it (df_setfp2)
   671                          df_setfp2:
   672  5668 a90500             	lda #5
   673  566b 8003               	bra +
   674                          df_setfp:
   675  566d a90300             	lda #3
   676  5670 8580               +	sta df_fp
   677  5672 3b                 	tsc
   678  5673 18                 	clc
   679  5674 6580               	adc df_fp
   680  5676 8580               	sta df_fp
   681  5678 6482               	stz df_fp+2
   682  567a 60                 	rts
   683                          
   684                          ; A = FN_CNT of the frame at df_fp (Z set if 0; Y = FN_CNT)
   685                          df_cnt:
   686  567b a00400             	ldy #FN_CNT
   687  567e b780               	lda [df_fp],y
   688  5680 60                 	rts
   689                          
   690                          ; A = a parameter's number -> A0 = its entry in the frame at df_fp
   691                          df_ent:
   692  5681 0a                 	asl
   693  5682 0a                 	asl
   694  5683 0a                 	asl
   695  5684 858e               	sta df_t			; * 8
   696  5686 0a                 	asl
   697  5687 0a                 	asl
   698  5688 0a                 	asl				; * 64
   699  5689 38                 	sec
   700  568a e58e               	sbc df_t			; * 56
   701  568c 18                 	clc
   702  568d 691000             	adc #FN_ENT
   703  5690 6580               	adc df_fp
   704  5692 8520               	sta a0
   705  5694 6422               	stz a0+2
   706  5696 60                 	rts
   707                          
   708                          ; the long at frame offset Y = the direct page long at X / the other way round
   709                          df_putl:
   710  5697 b500               	lda 0,x
   711  5699 9780               	sta [df_fp],y
   712  569b c8                 	iny
   713  569c c8                 	iny
   714  569d b502               	lda 2,x
   715  569f 9780               	sta [df_fp],y
   716  56a1 60                 	rts
   717                          df_getl:
   718  56a2 b780               	lda [df_fp],y
   719  56a4 9500               	sta 0,x
   720  56a6 c8                 	iny
   721  56a7 c8                 	iny
   722  56a8 b780               	lda [df_fp],y
   723  56aa 9502               	sta 2,x
   724  56ac 60                 	rts
   725                          
   726                          ; the long at D_x(A6) (X = x) to D_y(A6) (Y = y)
   727                          df_dd:
   728  56ad 848e               	sty df_t
   729  56af 9b                 	txy
   730  56b0 b738               	lda [a6],y
   731  56b2 aa                 	tax
   732  56b3 c8                 	iny
   733  56b4 c8                 	iny
   734  56b5 b738               	lda [a6],y
   735  56b7 a48e               	ldy df_t
   736  56b9 c8                 	iny
   737  56ba c8                 	iny
   738  56bb 9738               	sta [a6],y
   739  56bd 88                 	dey
   740  56be 88                 	dey
   741  56bf 8a                 	txa
   742  56c0 9738               	sta [a6],y
   743  56c2 60                 	rts
   744                          
   745                          ; what a multi-line call saves: D_xxx offset, frame offset, bytes
   746                          df_xtab:
   747  56c3 2800d8010800       	!word D_CURLIN, FN_SCURL, 8	; D_CURLIN, D_STMT
   748  56c9 5407e0011000       	!word D_STMTSP, FN_SSP, 16	; D_STMTSP, D_TMPBASE, D_GCFLOOR, D_CALLFR
   749  56cf 5800f0010100       	!word D_SLIF, FN_SSLIF, 1
   750  56d5 4800f4013800       	!word 72, FN_SAVE1, 56
   751  56db c0002c023000       	!word D_SWVAL, FN_SAVE2, 48
   752  56e1 18075c022c00       	!word D_UFMT, FN_SAVE3, 44
   753                          df_xend:
   754                          
   755                          ; A = 0: copy the caller's state (df_xtab) into the frame at df_fp; A <> 0: put it back
   756                          df_xfer:
   757  56e7 858c               	sta df_dir
   758  56e9 a20000             	ldx #0
   759                          @e:
   760  56ec 18                 	clc
   761  56ed a538               	lda a6
   762  56ef 7dc356             	adc df_xtab,x
   763  56f2 8584               	sta df_src
   764  56f4 a53a               	lda a6+2
   765  56f6 690000             	adc #0
   766  56f9 8586               	sta df_src+2
   767  56fb 18                 	clc
   768  56fc a580               	lda df_fp
   769  56fe 7dc556             	adc df_xtab+2,x
   770  5701 8588               	sta df_dst
   771  5703 648a               	stz df_dst+2
   772  5705 a58c               	lda df_dir
   773  5707 f010               	beq @c
   774  5709 a584               	lda df_src			; the other way round
   775  570b a488               	ldy df_dst
   776  570d 8588               	sta df_dst
   777  570f 8484               	sty df_src
   778  5711 a586               	lda df_src+2
   779  5713 a48a               	ldy df_dst+2
   780  5715 858a               	sta df_dst+2
   781  5717 8486               	sty df_src+2
   782                          @c:
   783  5719 bcc756             	ldy df_xtab+4,x
   784  571c e220               	+A8
   785  571e 88                 -	dey
   786  571f b784               	lda [df_src],y
   787  5721 9788               	sta [df_dst],y
   788  5723 c00000             	cpy #0
   789  5726 d0f6               	bne -
   790  5728 c220               	+A16
   791  572a 8a                 	txa
   792  572b 18                 	clc
   793  572c 690600             	adc #6
   794  572f aa                 	tax
   795  5730 e02400             	cpx #df_xend-df_xtab
   796  5733 d0b7               	bne @e
   797  5735 60                 	rts
   798                          
   799                          ; peek, with A = the character (high byte 0, Z set if it's 0)
   800                          df_peek:
   801  5736 20b60f             	jsr peek
   802  5739 a500               	lda d0
   803  573b 29ff00             	and #$00ff
   804  573e 60                 	rts
   805                          
   806                          ; peeka0, the same way
   807                          df_pk0:
   808  573f 20b610             	jsr peeka0
   809  5742 a500               	lda d0
   810  5744 29ff00             	and #$00ff
   811  5747 60                 	rts
   812                          
   813                          ; ---------------------------------------------------------------- SWAP, MID$ =
   814                          
   815                          ; SWAP var, var (the same type)
   816                          st_swap:
   817  5748 207d39             	jsr target
   818  574b d426d424           	+PUSH32 a1
   819  574f d41c               	pei (d7)
   820  5751 a92c00850020c70f   	+EXPECT ','
   821  5759 207d39             	jsr target
   822  575c 68                 	pla
   823  575d 8518               	sta d6
   824  575f 68852868852a       	+POP32 a2
   825  5765 a518               	lda d6
   826  5767 c51c               	cmp d7
   827  5769 d07c               	bne @tm
   828  576b a61c               	ldx d7
   829  576d bd3b37             	lda ksize,x
   830  5770 29ff00             	and #$00ff
   831  5773 aa                 	tax
   832  5774 a00000             	ldy #0
   833                          @s:
   834  5777 b724               	lda [a1],y
   835  5779 48                 	pha
   836  577a b728               	lda [a2],y
   837  577c 9724               	sta [a1],y
   838  577e 68                 	pla
   839  577f 9728               	sta [a2],y
   840  5781 c8                 	iny
   841  5782 c8                 	iny
   842  5783 ca                 	dex
   843  5784 ca                 	dex
   844  5785 d0f0               	bne @s
   845  5787 a51c               	lda d7
   846  5789 c90400             	cmp #K_STR
   847  578c d058               	bne @r
   848                          	; the heap blocks know who owns them
   849  578e a5248520a5268522   	+MOV32 a1,a0
   850  5796 a528852ca52a852e   	+MOV32 a2,a3
   851  579e 20b157             	jsr @own
   852  57a1 a5288520a52a8522   	+MOV32 a2,a0
   853  57a9 a524852ca526852e   	+MOV32 a1,a3
   854                          @own:					; A0 now holds what A3 had
   855  57b1 a720               	lda [a0]
   856  57b3 8530               	sta a4
   857  57b5 a00200             	ldy #2
   858  57b8 b720               	lda [a0],y
   859  57ba 8532               	sta a4+2
   860  57bc 0530               	ora a4
   861  57be f026               	beq @r
   862  57c0 38a530e908008530...	+SUBI32 8,a4
   863  57cf a730               	lda [a4]
   864  57d1 c52c               	cmp a3
   865  57d3 d011               	bne @r
   866  57d5 a00200             	ldy #2
   867  57d8 b730               	lda [a4],y
   868  57da c52e               	cmp a3+2
   869  57dc d008               	bne @r
   870  57de a520               	lda a0
   871  57e0 8730               	sta [a4]
   872  57e2 a522               	lda a0+2
   873  57e4 9730               	sta [a4],y
   874                          @r:
   875  57e6 60                 	rts
   876                          @tm:
   877  57e7 a903004ce31c       	+ERROR E_TM
   878                          
   879                          ; evalint, which has to fit in 32 bits (D0 = 0) -> D1
   880                          df_eint:
   881  57ed 204b80             	jsr evalint
   882  57f0 a5000502           	+TST32 d0
   883  57f4 d001               	bne df_fc
   884  57f6 60                 	rts
   885                          df_fc:
   886  57f7 a906004ce31c       	+ERROR E_FC
   887                          
   888                          ; MID$(var$, start [, n]) = string: replace characters (the length doesn't change)
   889                          st_midset:
   890  57fd a92800850020c70f   	+EXPECT '('
   891  5805 207d39             	jsr target
   892  5808 a51c               	lda d7
   893  580a c90400             	cmp #K_STR
   894  580d f006               	beq +
   895  580f a903004ce31c       	+ERROR E_TM
   896  5815 d426d424           +	+PUSH32 a1
   897  5819 a92c00850020c70f   	+EXPECT ','
   898  5821 20ed57             	jsr df_eint
   899  5824 a5040506           	+TST32 d1
   900  5828 f0cd               	beq df_fc
   901  582a d406d404           	+PUSH32 d1
   902  582e a9ffff8504a90000...	+LDI32 65535,d1
   903  5838 203657             	jsr df_peek
   904  583b c92c00             	cmp #','
   905  583e d009               	bne @nn
   906  5840 e634d002e636       	+INC32 a5
   907  5846 20ed57             	jsr df_eint
   908                          @nn:
   909  5849 d406d404           	+PUSH32 d1
   910  584d a92900850020c70f   	+EXPECT ')'
   911  5855 a93d00850020c70f   	+EXPECT '='
   912  585d 203a80             	jsr evalstr
   913  5860 68850868850a       	+POP32 d2			; n
   914  5866 688504688506       	+POP32 d1			; start
   915  586c 688524688526       	+POP32 a1			; the variable
   916  5872 a00400             	ldy #4				; its length
   917  5875 b724               	lda [a1],y
   918  5877 850c               	sta d3
   919  5879 c8                 	iny
   920  587a c8                 	iny
   921  587b b724               	lda [a1],y
   922  587d 850e               	sta d3+2
   923  587f a50ec506d004a50c...	+CMP32 d1,d3
   924  5889 b003               	bcs +
   925  588b 4cf757             	jmp df_fc
   926  588e 38a50ce504850ca5...+	+SUB32 d1,d3
   927  589b e60cd002e60e       	+INC32 d3			; room from start to the end
   928  58a1 a08800b7388500c8...	+LDD32 D_VA+8,d0
   929  58ae a502c50ad004a500...	+CMP32 d2,d0
   930  58b8 9008               	bcc +
   931  58ba a5088500a50a8502   	+MOV32 d2,d0
   932  58c2 a502c50ed004a500...+	+CMP32 d3,d0
   933  58cc 9008               	bcc +
   934  58ce a50c8500a50e8502   	+MOV32 d3,d0
   935  58d6 a724               +	lda [a1]
   936  58d8 18                 	clc
   937  58d9 6504               	adc d1
   938  58db aa                 	tax
   939  58dc a00200             	ldy #2
   940  58df b724               	lda [a1],y
   941  58e1 6506               	adc d1+2
   942  58e3 8526               	sta a1+2
   943  58e5 8624               	stx a1
   944  58e7 a524d002c626c624   	+DEC32 a1
   945  58ef a08400b7388520c8...	+LDD32 D_VA+4,a0
   946  58fc 4cff58             	jmp movebytes
   947                          
   948                          ; copy D0 bytes from A0 to A1, the right way round if they overlap
   949                          movebytes:
   950  58ff a5000502           	+TST32 d0
   951  5903 f06d               	beq @r
   952  5905 a526c522d004a524...	+CMP32 a0,a1
   953  590f b003               	bcs +
   954  5911 4cd77b             	jmp copyb
   955  5914 f05c               +	beq @r
   956  5916 18a52065008520a5...	+ADD32 d0,a0
   957  5923 18a52465008524a5...	+ADD32 d0,a1
   958                          @c:					; backwards, up to 32K at a time
   959  5930 a500               	lda d0
   960  5932 a602               	ldx d0+2
   961  5934 f003               	beq +
   962  5936 a90080             	lda #$8000
   963  5939 8590               +	sta df_n
   964  593b 38                 	sec
   965  593c a520               	lda a0
   966  593e e590               	sbc df_n
   967  5940 8520               	sta a0
   968  5942 b002               	bcs +
   969  5944 c622               	dec a0+2
   970  5946 38                 +	sec
   971  5947 a524               	lda a1
   972  5949 e590               	sbc df_n
   973  594b 8524               	sta a1
   974  594d b002               	bcs +
   975  594f c626               	dec a1+2
   976  5951 38                 +	sec
   977  5952 a500               	lda d0
   978  5954 e590               	sbc df_n
   979  5956 8500               	sta d0
   980  5958 b002               	bcs +
   981  595a c602               	dec d0+2
   982  595c a490               +	ldy df_n
   983  595e e220               	+A8
   984  5960 88                 -	dey
   985  5961 b720               	lda [a0],y
   986  5963 9724               	sta [a1],y
   987  5965 c00000             	cpy #0
   988  5968 d0f6               	bne -
   989  596a c220               	+A16
   990  596c a5000502           	+TST32 d0
   991  5970 d0be               	bne @c
   992                          @r:
   993  5972 60                 	rts
   994                          
   995                          ; ELSEIF reached by running: the end of a THEN part, go past ENDIF
   996                          st_elseif:
   997  5973 a90100             	lda #1
   998  5976 8518               	sta d6
   999  5978 641a               	stz d6+2
  1000  597a 4c5028             	jmp skipblock
  1001                          
  1002                          ; ---------------------------------------------------------------- ON ERROR, RESUME, ERROR
  1003                          
  1004                          ; ON ERROR GOTO line (0 = off)
  1005                          st_onerror:
  1006  597d e634d002e636       	+INC32 a5
  1007  5983 203657             	jsr df_peek
  1008  5986 c98800             	cmp #TK_GOTO
  1009  5989 d04a               	bne @sn
  1010  598b e634d002e636       	+INC32 a5
  1011  5991 20fd05             	jsr jumpline
  1012  5994 a5000502           	+TST32 d0
  1013  5998 f01a               	beq @off
  1014  599a a00807a5009738c8...	+STD32 d0,D_ONERR
  1015  59a7 a9ff00             	lda #$ff
  1016  59aa a02e07e2209738c2...	+STDB D_ONERRF
  1017  59b3 60                 	rts
  1018                          @off:
  1019  59b4 a02e07e220a90097...	+CLRDB D_ONERRF
  1020  59bf a02f07b73829ff00   	+LDDB D_INERR
  1021  59c7 f00b               	beq @r
  1022                          	; inside the handler: stop with the error after all
  1023  59c9 20db59             	jsr df_rsm
  1024  59cc a02c07b738         	+LDD D_ERRCODE
  1025  59d1 4ce31c             	jmp error
  1026                          @r:
  1027  59d4 60                 	rts
  1028                          @sn:
  1029  59d5 a900004ce31c       	+ERROR E_SN
  1030                          
  1031                          ; leave the handler: back in the line of the error -> A0 = its statement
  1032                          df_rsm:
  1033  59db a02f07e220a90097...	+CLRDB D_INERR
  1034  59e6 a20c07             	ldx #D_ERRLIN
  1035  59e9 a02800             	ldy #D_CURLIN
  1036  59ec 20ad56             	jsr df_dd
  1037  59ef a01007b7388520c8...	+LDD32 D_ERRSTMT,a0
  1038  59fc 60                 	rts
  1039                          
  1040                          ; RESUME [0 | NEXT | line]
  1041                          st_resume:
  1042  59fd a02f07b73829ff00   	+LDDB D_INERR
  1043  5a05 f04c               	beq @rw
  1044  5a07 203657             	jsr df_peek
  1045  5a0a f026               	beq @same
  1046  5a0c c93a00             	cmp #':'
  1047  5a0f f021               	beq @same
  1048  5a11 c9a200             	cmp #TK_ELSE
  1049  5a14 f01c               	beq @same
  1050  5a16 c98200             	cmp #TK_NEXT
  1051  5a19 f01c               	beq @next
  1052  5a1b 20fd05             	jsr jumpline
  1053  5a1e a5000502           	+TST32 d0
  1054  5a22 f00e               	beq @same
  1055  5a24 a02f07e220a90097...	+CLRDB D_INERR
  1056  5a2f 4cce1c             	jmp goline
  1057                          @same:
  1058  5a32 20db59             	jsr df_rsm
  1059  5a35 8006               	bra @go
  1060                          @next:
  1061  5a37 20db59             	jsr df_rsm
  1062  5a3a 202710             	jsr skipstmt
  1063                          @go:
  1064  5a3d a5208534a5228536   	+MOV32 a0,a5
  1065  5a45 a05800e220a90097...	+CLRDB D_SLIF
  1066  5a50 4c1f1a             	jmp newstmt
  1067                          @rw:
  1068  5a53 a916004ce31c       	+ERROR E_RW
  1069                          
  1070                          ; ERROR n: cause error n (1-255)
  1071                          st_error:
  1072  5a59 20ed57             	jsr df_eint
  1073  5a5c a506               	lda d1+2
  1074  5a5e d030               	bne @fc
  1075  5a60 a504               	lda d1
  1076  5a62 f02c               	beq @fc
  1077  5a64 c90001             	cmp #256
  1078  5a67 b027               	bcs @fc
  1079  5a69 a20000             	ldx #0
  1080                          @l:
  1081  5a6c bd6a21             	lda gwnum,x
  1082  5a6f 29ff00             	and #$00ff
  1083  5a72 c504               	cmp d1
  1084  5a74 f016               	beq @e
  1085  5a76 e8                 	inx
  1086  5a77 e02d00             	cpx #E_LAST+1
  1087  5a7a 90f0               	bcc @l
  1088  5a7c a02407a5049738c8...	+STD32 d1,D_ERRNUM
  1089  5a89 a21700             	ldx #E_UP
  1090                          @e:
  1091  5a8c 8a                 	txa
  1092  5a8d 4ce31c             	jmp error
  1093                          @fc:
  1094  5a90 4cf757             	jmp df_fc
  1095                          
  1096                          fn_err:
  1097  5a93 a02407             	ldy #D_ERRNUM
  1098  5a96 8003               	bra +
  1099                          fn_erl:
  1100  5a98 a02807             	ldy #D_ERRLINE
  1101  5a9b b738               +	lda [a6],y
  1102  5a9d 8504               	sta d1
  1103  5a9f c8                 	iny
  1104  5aa0 c8                 	iny
  1105  5aa1 b738               	lda [a6],y
  1106  5aa3 8506               	sta d1+2
  1107  5aa5 64006402           	+CLR32 d0
  1108  5aa9 4ce280             	jmp setint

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
    24  5aac e634d002e636       	+INC32 a5
    25  5ab2 a0f807b73829ff00   	+LDDB D_FOUT			; (as evalp)
    26  5aba 48                 	pha
    27  5abb a0f807e220a90097...	+CLRDB D_FOUT
    28  5ac6 203a80             	jsr evalstr
    29  5ac9 68                 	pla
    30  5aca a0f807e2209738c2...	+STDB D_FOUT
    31  5ad3 a08400b7388540c8...	+LDD32 D_VA+4, t0
    32  5ae0 a01807a5409738c8...	+STD32 t0, D_UFMT
    33  5aed a08800b7388540c8...	+LDD32 D_VA+8, t0
    34  5afa a01c07a5409738c8...	+STD32 t0, D_UFLEN
    35  5b07 a5400542           	+TST32 t0
    36  5b0b d006               	bne +
    37  5b0d a906004ce31c       	+ERROR E_FC
    38  5b13 a02007a900009738...+	+CLRD32 D_UPOS
    39  5b1f a03007e220a90097...	+CLRDB D_UNL
    40  5b2a 20cb5b             	jsr us_peek
    41  5b2d c93b00             	cmp #';'
    42  5b30 f00b               	beq @s
    43  5b32 c92c00             	cmp #','
    44  5b35 f006               	beq @s
    45  5b37 a900004ce31c       	+ERROR E_SN
    46                          @s:
    47  5b3d e634d002e636       	+INC32 a5
    48                          @item:
    49  5b43 20cb5b             	jsr us_peek
    50  5b46 f06a               	beq @fin
    51  5b48 c93a00             	cmp #':'
    52  5b4b f065               	beq @fin
    53  5b4d c9a200             	cmp #TK_ELSE
    54  5b50 f060               	beq @fin
    55  5b52 a90100             	lda #1				; print up to the next field, going round if need be
    56  5b55 8500               	sta d0
    57  5b57 20dd5b             	jsr ufield
    58  5b5a 20a42f             	jsr evalp
    59  5b5d a03107b73829ff00   	+LDDB D_UTYPE
    60  5b65 c90100             	cmp #1
    61  5b68 f00f               	beq @num
    62  5b6a a08000b738         	+LDD D_VA
    63  5b6f c90300             	cmp #T_STR
    64  5b72 d051               	bne @tm
    65  5b74 20405e             	jsr ustr
    66  5b77 800d               	bra @sep
    67                          @num:
    68  5b79 a08000b738         	+LDD D_VA
    69  5b7e c90300             	cmp #T_STR
    70  5b81 f042               	beq @tm
    71  5b83 20be5e             	jsr unum
    72                          @sep:
    73  5b86 a03007e220a90097...	+CLRDB D_UNL
    74  5b91 20cb5b             	jsr us_peek
    75  5b94 c93b00             	cmp #';'
    76  5b97 f005               	beq @more
    77  5b99 c92c00             	cmp #','
    78  5b9c d014               	bne @fin
    79                          @more:
    80  5b9e e634d002e636       	+INC32 a5
    81  5ba4 a9ff00             	lda #$ff
    82  5ba7 a03007e2209738c2...	+STDB D_UNL
    83  5bb0 8091               	bra @item
    84                          @fin:
    85  5bb2 6400               	stz d0				; the text after the last field
    86  5bb4 20dd5b             	jsr ufield
    87  5bb7 a03007b73829ff00   	+LDDB D_UNL
    88  5bbf d003               	bne @r
    89  5bc1 20fc0d             	jsr crlf
    90                          @r:
    91  5bc4 60                 	rts
    92                          @tm:
    93  5bc5 a903004ce31c       	+ERROR E_TM
    94                          
    95                          ; peek, then A = the character (high byte 0), Z set at the end of the line
    96                          us_peek:
    97  5bcb 20b60f             	jsr peek
    98  5bce a500               	lda d0
    99  5bd0 29ff00             	and #$00ff
   100  5bd3 60                 	rts
   101                          
   102                          ; D_UPOS = D_UPOS + 1 -> A (the format is at most 65535 bytes: the high word stays 0)
   103                          us_incpos:
   104  5bd4 a02007             	ldy #D_UPOS
   105  5bd7 b738               	lda [a6],y
   106  5bd9 1a                 	inc
   107  5bda 9738               	sta [a6],y
   108  5bdc 60                 	rts
   109                          
   110                          ; print the format's text from D_UPOS up to the next field and read that field into D_U...
   111                          ; D0 = 1: go round to the start at the end (there must be a field somewhere); 0: stop at
   112                          ; the end
   113                          ufield:
   114  5bdd a500               	lda d0
   115  5bdf 8510               	sta d4
   116  5be1 6414               	stz d5				; went round already
   117  5be3 a01807b7388528c8...	+LDD32 D_UFMT, a2
   118                          @l:
   119  5bf0 a02007b738         	+LDD D_UPOS
   120  5bf5 850c               	sta d3
   121  5bf7 a01c07             	ldy #D_UFLEN
   122  5bfa d738               	cmp [a6],y
   123  5bfc 9018               	bcc @c
   124  5bfe a510               	lda d4
   125  5c00 f052               	beq @none
   126  5c02 a514               	lda d5
   127  5c04 d05a               	bne @fc
   128  5c06 e614               	inc d5
   129  5c08 a02007a900009738...	+CLRD32 D_UPOS
   130  5c14 80da               	bra @l
   131                          @c:
   132  5c16 18                 	clc				; A0 = the format + D_UPOS
   133  5c17 a528               	lda a2
   134  5c19 650c               	adc d3
   135  5c1b 8520               	sta a0
   136  5c1d a52a               	lda a2+2
   137  5c1f 690000             	adc #0
   138  5c22 8522               	sta a0+2
   139  5c24 207c5c             	jsr ustart			; a field here?
   140  5c27 a03107b73829ff00   	+LDDB D_UTYPE
   141  5c2f d02e               	bne @r
   142  5c31 a72029ff00         	+GETC a0
   143  5c36 c95f00             	cmp #'_'			; _ prints the next character as it is
   144  5c39 d00f               	bne @p
   145  5c3b 20d45b             	jsr us_incpos
   146  5c3e a01c07             	ldy #D_UFLEN
   147  5c41 d738               	cmp [a6],y
   148  5c43 b0ab               	bcs @l
   149  5c45 a00100             	ldy #1
   150  5c48 b720               	lda [a0],y
   151                          @p:
   152  5c4a 8500               	sta d0
   153  5c4c 205f0d             	jsr putc
   154  5c4f 20d45b             	jsr us_incpos
   155  5c52 809c               	bra @l
   156                          @none:
   157  5c54 a03107e220a90097...	+CLRDB D_UTYPE
   158                          @r:
   159  5c5f 60                 	rts
   160                          @fc:
   161  5c60 a906004ce31c       	+ERROR E_FC
   162                          
   163                          ; D_UTYPE = A, D_UPOS = D_UPOS + Y
   164                          us_settype:
   165  5c66 8482               	sty us_tmp
   166  5c68 a03107e2209738c2...	+STDB D_UTYPE
   167  5c71 a02007             	ldy #D_UPOS
   168  5c74 b738               	lda [a6],y
   169  5c76 18                 	clc
   170  5c77 6582               	adc us_tmp
   171  5c79 9738               	sta [a6],y
   172  5c7b 60                 	rts
   173                          
   174                          ; is there a field at A0 (position D_UPOS)? sets D_UTYPE (0 = no) and moves D_UPOS past it
   175                          ; (Y below is the 68000's A3 - A0, us_rem is A1 - A0)
   176                          ustart:
   177  5c7c a03107e220a90097...	+CLRDB D_UTYPE
   178  5c87 a01c07             	ldy #D_UFLEN
   179  5c8a b738               	lda [a6],y
   180  5c8c a02007             	ldy #D_UPOS
   181  5c8f 38                 	sec
   182  5c90 f738               	sbc [a6],y
   183  5c92 8580               	sta us_rem
   184  5c94 a72029ff00         	+GETC a0
   185  5c99 c92100             	cmp #'!'
   186  5c9c d005               	bne @bs
   187  5c9e a90200             	lda #2
   188  5ca1 8008               	bra @one
   189                          @bs:
   190  5ca3 c92600             	cmp #'&'
   191  5ca6 d008               	bne @bk
   192  5ca8 a90400             	lda #4
   193                          @one:
   194  5cab a00100             	ldy #1
   195  5cae 80b6               	bra us_settype
   196                          @bk:
   197  5cb0 c95c00             	cmp #92				; backslash
   198  5cb3 d023               	bne @n
   199  5cb5 a00100             	ldy #1
   200                          @bl:
   201  5cb8 20e35d             	jsr us_chr
   202  5cbb b01a               	bcs @no				; no closing \: just text
   203  5cbd c92000             	cmp #' '
   204  5cc0 d003               	bne @be
   205  5cc2 c8                 	iny
   206  5cc3 80f3               	bra @bl
   207                          @be:
   208  5cc5 c95c00             	cmp #92
   209  5cc8 d00d               	bne @no
   210  5cca c8                 	iny
   211  5ccb 98                 	tya
   212  5ccc a040079738         	+STD D_UWID
   213  5cd1 a8                 	tay
   214  5cd2 a90300             	lda #3
   215  5cd5 808f               	bra us_settype
   216                          @no:
   217  5cd7 60                 	rts
   218                          @n:
   219                          	; a number field? + # . $$ ** **$
   220  5cd8 a20c00             	ldx #12
   221  5cdb 7484               -	stz us_f,x			; UBEF UDIG UDEC UPT UCOMMA UPLUS UTRAIL USTAR UDOLLAR UEXP
   222  5cdd ca                 	dex
   223  5cde ca                 	dex
   224  5cdf 10fa               	bpl -
   225  5ce1 a00000             	ldy #0
   226  5ce4 c92b00             	cmp #'+'
   227  5ce7 d00e               	bne @st
   228                          	; + only starts a field if # or . (then #) or $$ or ** follows
   229  5ce9 c8                 	iny
   230  5cea 20f75d             	jsr us_numahead
   231  5ced b0e8               	bcs @no
   232  5cef a28c00             	ldx #us_plus
   233  5cf2 20ed5d             	jsr us_setff
   234  5cf5 e684               	inc us_bef
   235                          @st:
   236  5cf7 20305e             	jsr us_is2star
   237  5cfa d018               	bne @dl
   238  5cfc a28e00             	ldx #us_star
   239  5cff 20ed5d             	jsr us_setff
   240  5d02 e684               	inc us_bef
   241  5d04 e684               	inc us_bef
   242  5d06 c8                 	iny
   243  5d07 c8                 	iny
   244  5d08 20e35d             	jsr us_chr
   245  5d0b b02c               	bcs @digs
   246  5d0d c92400             	cmp #'$'
   247  5d10 d027               	bne @digs
   248  5d12 8015               	bra @dol1
   249                          @dl:
   250  5d14 20e35d             	jsr us_chr
   251  5d17 c92400             	cmp #'$'
   252  5d1a d018               	bne @digs0
   253  5d1c c8                 	iny
   254  5d1d 20e35d             	jsr us_chr
   255  5d20 b0b5               	bcs @no
   256  5d22 c92400             	cmp #'$'
   257  5d25 d0b0               	bne @no
   258  5d27 e684               	inc us_bef
   259                          @dol1:
   260  5d29 a28f00             	ldx #us_dollar
   261  5d2c 20ed5d             	jsr us_setff
   262  5d2f e684               	inc us_bef
   263  5d31 c8                 	iny
   264  5d32 8005               	bra @digs
   265                          @digs0:
   266                          	; it has to start with # or .#
   267  5d34 20f75d             	jsr us_numahead
   268  5d37 b09e               	bcs @no
   269                          @digs:
   270  5d39 20e35d             	jsr us_chr
   271  5d3c 9003               	bcc +
   272  5d3e 828700             	brl @end
   273  5d41 c92300             +	cmp #'#'
   274  5d44 d007               	bne @cm
   275  5d46 e684               	inc us_bef
   276  5d48 e686               	inc us_dig
   277  5d4a c8                 	iny
   278  5d4b 80ec               	bra @digs
   279                          @cm:
   280  5d4d c92c00             	cmp #','
   281  5d50 d00f               	bne @pt
   282  5d52 a584               	lda us_bef			; a comma only counts inside the digits
   283  5d54 f072               	beq @end
   284  5d56 a28b00             	ldx #us_comma
   285  5d59 20ed5d             	jsr us_setff
   286  5d5c e684               	inc us_bef
   287  5d5e c8                 	iny
   288  5d5f 80d8               	bra @digs
   289                          @pt:
   290  5d61 c92e00             	cmp #'.'
   291  5d64 d016               	bne @ex
   292  5d66 a28a00             	ldx #us_pt
   293  5d69 20ed5d             	jsr us_setff
   294  5d6c c8                 	iny
   295                          @dd:
   296  5d6d 20e35d             	jsr us_chr
   297  5d70 b056               	bcs @end
   298  5d72 c92300             	cmp #'#'
   299  5d75 d005               	bne @ex
   300  5d77 e688               	inc us_dec
   301  5d79 c8                 	iny
   302  5d7a 80f1               	bra @dd
   303                          @ex:
   304                          	; ^^^^
   305  5d7c 98                 	tya
   306  5d7d 18                 	clc
   307  5d7e 690400             	adc #4
   308  5d81 c580               	cmp us_rem
   309  5d83 f002               	beq +
   310  5d85 b01c               	bcs @tr
   311  5d87 bb                 +	tyx
   312  5d88 b720               	lda [a0],y
   313  5d8a c95e5e             	cmp #'^'+'^'*256
   314  5d8d d013               	bne @tr0
   315  5d8f c8                 	iny
   316  5d90 c8                 	iny
   317  5d91 b720               	lda [a0],y
   318  5d93 c95e5e             	cmp #'^'+'^'*256
   319  5d96 d00a               	bne @tr0
   320  5d98 a29000             	ldx #us_exp
   321  5d9b 20ed5d             	jsr us_setff
   322  5d9e c8                 	iny
   323  5d9f c8                 	iny
   324  5da0 8001               	bra @tr
   325                          @tr0:
   326  5da2 9b                 	txy
   327                          @tr:
   328  5da3 20e35d             	jsr us_chr
   329  5da6 b020               	bcs @end
   330  5da8 c92d00             	cmp #'-'
   331  5dab d005               	bne @tp
   332  5dad a90100             	lda #1
   333  5db0 800f               	bra @tset
   334                          @tp:
   335  5db2 c92b00             	cmp #'+'
   336  5db5 d011               	bne @end
   337  5db7 a58c               	lda us_plus
   338  5db9 29ff00             	and #$00ff
   339  5dbc d00a               	bne @end
   340  5dbe a90200             	lda #2
   341                          @tset:
   342  5dc1 a28d00             	ldx #us_trail
   343  5dc4 20f05d             	jsr us_setb
   344  5dc7 c8                 	iny
   345                          @end:
   346  5dc8 a20000             	ldx #0				; the field's description to D_UBEF..D_UEXP
   347  5dcb 5a                 	phy
   348  5dcc a03207             	ldy #D_UBEF
   349  5dcf b584               -	lda us_f,x
   350  5dd1 9738               	sta [a6],y
   351  5dd3 e8                 	inx
   352  5dd4 e8                 	inx
   353  5dd5 c8                 	iny
   354  5dd6 c8                 	iny
   355  5dd7 e00e00             	cpx #14
   356  5dda d0f3               	bne -
   357  5ddc 7a                 	ply
   358  5ddd a90100             	lda #1
   359  5de0 4c665c             	jmp us_settype
   360                          
   361                          ; the format byte at A0+Y -> A (carry clear), or carry set at the end of the format
   362                          us_chr:
   363  5de3 c480               	cpy us_rem
   364  5de5 b005               	bcs +
   365  5de7 b720               	lda [a0],y
   366  5de9 29ff00             	and #$00ff
   367  5dec 60                 +	rts
   368                          
   369                          ; the byte at direct page X = $ff (us_setff) or A (us_setb)
   370                          us_setff:
   371  5ded a9ff00             	lda #$ff
   372                          us_setb:
   373  5df0 e220               	+A8
   374  5df2 9500               	sta 0,x
   375  5df4 c220               	+A16
   376  5df6 60                 	rts
   377                          
   378                          ; does a number field start at A0+Y? (# or .# or $$ or **) carry clear if so. keeps Y
   379                          us_numahead:
   380  5df7 5a                 	phy
   381  5df8 20e35d             	jsr us_chr
   382  5dfb b02d               	bcs @nah
   383  5dfd c92300             	cmp #'#'
   384  5e00 f02b               	beq @yes
   385  5e02 c92e00             	cmp #'.'
   386  5e05 d00d               	bne @na2
   387  5e07 c8                 	iny
   388  5e08 20e35d             	jsr us_chr
   389  5e0b b01d               	bcs @nah
   390  5e0d c92300             	cmp #'#'
   391  5e10 f01b               	beq @yes
   392  5e12 8016               	bra @nah
   393                          @na2:
   394  5e14 c92400             	cmp #'$'
   395  5e17 f005               	beq @na3
   396  5e19 c92a00             	cmp #'*'
   397  5e1c d00c               	bne @nah
   398                          @na3:
   399  5e1e 8582               	sta us_tmp
   400  5e20 c8                 	iny
   401  5e21 20e35d             	jsr us_chr
   402  5e24 b004               	bcs @nah
   403  5e26 c582               	cmp us_tmp
   404  5e28 f003               	beq @yes
   405                          @nah:
   406  5e2a 7a                 	ply
   407  5e2b 38                 	sec
   408  5e2c 60                 	rts
   409                          @yes:
   410  5e2d 7a                 	ply
   411  5e2e 18                 	clc
   412  5e2f 60                 	rts
   413                          
   414                          ; ** at A0+Y? Z set if so. keeps Y
   415                          us_is2star:
   416  5e30 98                 	tya
   417  5e31 1a                 	inc
   418  5e32 c580               	cmp us_rem
   419  5e34 b006               	bcs +
   420  5e36 b720               	lda [a0],y
   421  5e38 c92a2a             	cmp #'*'+'*'*256
   422  5e3b 60                 	rts
   423  5e3c a90100             +	lda #1
   424  5e3f 60                 	rts
   425                          
   426                          ; print the string VA in the field just read
   427                          ustr:
   428  5e40 a08400b7388520c8...	+LDD32 D_VA+4, a0
   429  5e4d a08800b7388504c8...	+LDD32 D_VA+8, d1
   430  5e5a a03107b73829ff00   	+LDDB D_UTYPE
   431  5e62 c90400             	cmp #4
   432  5e65 d003               	bne +
   433  5e67 4c930e             	jmp putn			; & all of it
   434  5e6a a20100             +	ldx #1				; ! one character
   435  5e6d c90200             	cmp #2
   436  5e70 f006               	beq @w
   437  5e72 a04007b738         	+LDD D_UWID
   438  5e77 aa                 	tax
   439                          @w:
   440  5e78 8608               	stx d2
   441  5e7a 640a               	stz d2+2
   442  5e7c a50ac506d004a508...	+CMP32 d1, d2			; D1 <= D2: all of it
   443  5e86 b008               	bcs @p
   444  5e88 a5088504a50a8506   	+MOV32 d2, d1
   445                          @p:
   446  5e90 38a508e5048508a5...	+SUB32 d1, d2			; padding
   447  5e9d d408               	pei (d2)
   448  5e9f 20930e             	jsr putn
   449  5ea2 68                 	pla
   450  5ea3 8508               	sta d2
   451                          @sp:
   452  5ea5 a508               	lda d2
   453  5ea7 f007               	beq @r
   454  5ea9 20010e             	jsr space
   455  5eac c608               	dec d2
   456  5eae 80f5               	bra @sp
   457                          @r:
   458  5eb0 60                 	rts
   459                          
   460                          ; A (low byte) to (A1)+, for unum. keeps X and Y
   461                          us_out:
   462  5eb1 e220               	+A8
   463  5eb3 8724               	sta [a1]
   464  5eb5 c220               	+A16
   465  5eb7 e624d002e626       	+INC32 a1
   466  5ebd 60                 	rts
   467                          
   468                          ; print the number VA in the field just read
   469                          unum:
   470  5ebe 18a5386980008520...	+LEAD D_VA, a0
   471  5ecd 206d75             	jsr toflt
   472  5ed0 a20000             	ldx #0				; the float to FPACC (both little endian)
   473  5ed3 a08400             	ldy #D_VA+4
   474  5ed6 b738               -	lda [a6],y
   475  5ed8 9fe0fc1b           	sta FPACC,x
   476  5edc c8                 	iny
   477  5edd c8                 	iny
   478  5ede e8                 	inx
   479  5edf e8                 	inx
   480  5ee0 e00a00             	cpx #10
   481  5ee3 d0f1               	bne -
   482  5ee5 e220               	+A8
   483  5ee7 a920               	lda #X
   484  5ee9 8f53fc1b           	sta FP_CLASS
   485  5eed c220               	+A16
   486  5eef afbffc1b           	lda FPCOND
   487  5ef3 290200             	and #2
   488  5ef6 851c               	sta d7				; D7 = negative
   489  5ef8 641e               	stz d7+2
   490  5efa e220               	+A8
   491  5efc a922               	lda #X+2			; |x|
   492  5efe 8f52fc1b           	sta FP_FUNC
   493  5f02 c220               	+A16
   494  5f04 a03e07b73829ff00   	+LDDB D_UEXP
   495  5f0c aa                 	tax
   496  5f0d a03607b738         	+LDD D_UDEC
   497  5f12 c91400             	cmp #20
   498  5f15 9003               	bcc +
   499  5f17 a91300             	lda #19
   500  5f1a 092000             +	ora #X
   501  5f1d e220               	+A8
   502  5f1f e00000             	cpx #0
   503  5f22 d006               	bne @e
   504  5f24 8f55fc1b           	sta FP_TOAF
   505  5f28 8004               	bra @t
   506                          @e:
   507  5f2a 8f56fc1b           	sta FP_TOAE
   508                          @t:
   509  5f2e afbffc1b           	lda FPCOND
   510  5f32 c220               	+A16
   511  5f34 292000             	and #$20
   512  5f37 f003               	beq +
   513  5f39 824f01             	brl @over
   514                          +	; the digits before the point (or the mantissa's one digit), then the rest
   515  5f3c a20000             	ldx #0				; integer digits
   516  5f3f a04001             	ldy #D_SCRATCH
   517  5f42 e220               	+A8
   518                          @i:
   519  5f44 bfc0fc1b           	lda FPASCII,x
   520  5f48 f00e               	beq @ie
   521  5f4a c92e               	cmp #'.'
   522  5f4c f00a               	beq @ie
   523  5f4e c945               	cmp #'E'
   524  5f50 f006               	beq @ie
   525  5f52 9738               	sta [a6],y
   526  5f54 e8                 	inx
   527  5f55 c8                 	iny
   528  5f56 80ec               	bra @i
   529                          @ie:
   530  5f58 c220               	+A16
   531  5f5a 860c               	stx d3
   532  5f5c 8a                 	txa				; A4 = the rest: .digits and/or E+nn
   533  5f5d 18                 	clc
   534  5f5e 69c0fc             	adc #FPASCII & $ffff
   535  5f61 8530               	sta a4
   536  5f63 a91b00             	lda #FPASCII >> 16
   537  5f66 8532               	sta a4+2
   538                          	; "0" with no # before the point prints nothing there
   539  5f68 e00100             	cpx #1
   540  5f6b d016               	bne @bl
   541  5f6d a04001b73829ff00   	+LDDB D_SCRATCH
   542  5f75 c93000             	cmp #'0'
   543  5f78 d009               	bne @bl
   544  5f7a a03407b738         	+LDD D_UDIG
   545  5f7f d002               	bne @bl
   546  5f81 640c               	stz d3
   547                          @bl:
   548                          	; build the left part at D_NUMBUF: sign, $, digits with commas
   549  5f83 18a5386900018524...	+LEAD D_NUMBUF, a1
   550  5f92 a03a07b73829ff00   	+LDDB D_UPLUS
   551  5f9a f00f               	beq @ns
   552  5f9c a92b00             	lda #'+'
   553  5f9f a61c               	ldx d7
   554  5fa1 f003               	beq @ps
   555  5fa3 a92d00             	lda #'-'
   556                          @ps:
   557  5fa6 20b15e             	jsr us_out
   558  5fa9 8014               	bra @dol
   559                          @ns:
   560  5fab a03b07b73829ff00   	+LDDB D_UTRAIL
   561  5fb3 d00a               	bne @dol
   562  5fb5 a51c               	lda d7
   563  5fb7 f006               	beq @dol
   564  5fb9 a92d00             	lda #'-'
   565  5fbc 20b15e             	jsr us_out
   566                          @dol:
   567  5fbf a03d07b73829ff00   	+LDDB D_UDOLLAR
   568  5fc7 f006               	beq @dg
   569  5fc9 a92400             	lda #'$'
   570  5fcc 20b15e             	jsr us_out
   571                          @dg:
   572  5fcf a03907b73829ff00   	+LDDB D_UCOMMA
   573  5fd7 8544               	sta t1
   574  5fd9 a50c               	lda d3
   575  5fdb 8510               	sta d4				; digits left
   576  5fdd a04001             	ldy #D_SCRATCH
   577  5fe0 8020               	bra @de
   578                          @dl:
   579  5fe2 b738               	lda [a6],y
   580  5fe4 c8                 	iny
   581  5fe5 20b15e             	jsr us_out
   582  5fe8 c610               	dec d4
   583  5fea f016               	beq @de
   584  5fec a544               	lda t1
   585  5fee f012               	beq @de
   586  5ff0 a510               	lda d4				; a comma when the digits left are a multiple of 3
   587  5ff2 38                 	sec
   588  5ff3 e90300             -	sbc #3
   589  5ff6 f004               	beq +
   590  5ff8 b0f9               	bcs -
   591  5ffa 8006               	bra @de
   592  5ffc a92c00             +	lda #','
   593  5fff 20b15e             	jsr us_out
   594                          @de:
   595  6002 a510               	lda d4
   596  6004 d0dc               	bne @dl
   597                          	; pad to the width
   598  6006 a524               	lda a1
   599  6008 38                 	sec
   600  6009 e538               	sbc a6
   601  600b 38                 	sec
   602  600c e90001             	sbc #D_NUMBUF
   603  600f 8540               	sta t0				; length
   604  6011 a90000             	lda #0
   605  6014 20b15e             	jsr us_out
   606  6017 a03207b738         	+LDD D_UBEF
   607  601c 38                 	sec
   608  601d e540               	sbc t0
   609  601f b00b               	bcs @pad
   610  6021 a92500             	lda #'%'			; too wide: % and all of it
   611  6024 8500               	sta d0
   612  6026 205f0d             	jsr putc
   613  6029 a90000             	lda #0
   614                          @pad:
   615  602c 8508               	sta d2
   616  602e a22000             	ldx #' '
   617  6031 a03c07b73829ff00   	+LDDB D_USTAR
   618  6039 f003               	beq +
   619  603b a22a00             	ldx #'*'
   620  603e 8600               +	stx d0
   621                          @pl:
   622  6040 a508               	lda d2
   623  6042 f007               	beq @pp
   624  6044 205f0d             	jsr putc
   625  6047 c608               	dec d2
   626  6049 80f5               	bra @pl
   627                          @pp:
   628  604b 18a5386900018520...	+LEAD D_NUMBUF, a0
   629  605a 20480e             	jsr puts
   630                          	; the point, the decimals and the exponent
   631  605d a5308520a5328522   	+MOV32 a4, a0
   632  6065 20480e             	jsr puts
   633                          	; a trailing sign
   634  6068 a03b07b73829ff00   	+LDDB D_UTRAIL
   635  6070 f018               	beq @r
   636  6072 aa                 	tax
   637  6073 a92d00             	lda #'-'
   638  6076 a41c               	ldy d7
   639  6078 d00b               	bne @tc
   640  607a a92000             	lda #' '
   641  607d e00200             	cpx #2
   642  6080 d003               	bne @tc
   643  6082 a92b00             	lda #'+'
   644                          @tc:
   645  6085 8500               	sta d0
   646  6087 4c5f0d             	jmp putc
   647                          @r:
   648  608a 60                 	rts
   649                          @over:
   650  608b a92500             	lda #'%'			; doesn't fit at all
   651  608e 8500               	sta d0
   652  6090 205f0d             	jsr putc
   653  6093 202d78             	jsr numtext
   654  6096 4c480e             	jmp puts
   655                          
   656                          ; ---------------------------------------------------------------- RENUM
   657                          
   658                          ; RENUM [new [, from [, step]]]: renumber the lines from line "from" on (default: all),
   659                          ; starting at new (default 10), step apart (default 10), and change the line numbers in
   660                          ; GOTO, GOSUB, THEN, ELSE, ON ... GOTO/GOSUB, RESTORE, RUN and RESUME to match
   661                          st_renum:
   662  6099 a90000             	lda #0				; D_RNEW, D_RFROM, D_RSTEP
   663  609c a04407             	ldy #D_RNEW
   664  609f 9738               -	sta [a6],y
   665  60a1 c8                 	iny
   666  60a2 c8                 	iny
   667  60a3 c05007             	cpy #D_RNEW+12
   668  60a6 d0f7               	bne -
   669  60a8 a90a00             	lda #10
   670  60ab a04407             	ldy #D_RNEW
   671  60ae 9738               	sta [a6],y
   672  60b0 a04c07             	ldy #D_RSTEP
   673  60b3 9738               	sta [a6],y
   674  60b5 a94407             	lda #D_RNEW
   675  60b8 8508               	sta d2
   676  60ba 200462             	jsr us_optnum
   677  60bd d02d               	bne @go
   678  60bf e634d002e636       	+INC32 a5
   679  60c5 a94807             	lda #D_RFROM
   680  60c8 8508               	sta d2
   681  60ca 200462             	jsr us_optnum
   682  60cd d01d               	bne @go
   683  60cf e634d002e636       	+INC32 a5
   684  60d5 208405             	jsr linenum
   685  60d8 a5000502           	+TST32 d0
   686  60dc d006               	bne +
   687  60de a906004ce31c       	+ERROR E_FC
   688  60e4 a94c07             +	lda #D_RSTEP
   689  60e7 8508               	sta d2
   690  60e9 201e62             	jsr us_stnum
   691                          @go:
   692                          	; the line before "from" has to stay below the new numbers, and the last new number
   693                          	; has to fit
   694  60ec 64106412           	+CLR32 d4			; lines being renumbered
   695  60f0 a9ffff             	lda #$ffff			; the line before "from" (none)
   696  60f3 8514               	sta d5
   697  60f5 8516               	sta d5+2
   698  60f7 202b62             	jsr us_first
   699                          @c:
   700  60fa f020               	beq @ce
   701  60fc 204a62             	jsr us_cmpfrom
   702  60ff b010               	bcs @in
   703  6101 a00200             	ldy #LNUM
   704  6104 b720               	lda [a0],y
   705  6106 8514               	sta d5
   706  6108 a00400             	ldy #LNUM+2
   707  610b b720               	lda [a0],y
   708  610d 8516               	sta d5+2
   709  610f 8006               	bra @cn
   710                          @in:
   711  6111 e610d002e612       	+INC32 d4
   712                          @cn:
   713  6117 203c62             	jsr us_next
   714  611a 80de               	bra @c
   715                          @ce:
   716  611c a5100512           	+TST32 d4
   717  6120 d003               	bne +
   718  6122 82cd00             	brl @done
   719  6125 a514               +	lda d5
   720  6127 2516               	and d5+2
   721  6129 c9ffff             	cmp #$ffff
   722  612c f019               	beq @lo
   723  612e a04407b7388540c8...	+LDD32 D_RNEW, t0
   724  613b a516c542d004a514...	+CMP32 t0, d5
   725  6145 b062               	bcs @fc
   726                          @lo:
   727  6147 a5108500a5128502   	+MOV32 d4, d0
   728  614f a500d002c602c600   	+DEC32 d0
   729  6157 a04c07b7388504c8...	+LDD32 D_RSTEP, d1
   730  6164 205e76             	jsr umul32
   731  6167 a5000502           	+TST32 d0
   732  616b d03c               	bne @fc
   733  616d a04407b7388540c8...	+LDD32 D_RNEW, t0
   734  617a 18a50465408504a5...	+ADD32 t0, d1
   735  6187 b020               	bcs @fc
   736  6189 a504               	lda d1
   737  618b 2506               	and d1+2
   738  618d c9ffff             	cmp #$ffff			; DIRECT
   739  6190 f017               	beq @fc
   740                          	; pass 1: the references (the line numbers aren't changed yet)
   741  6192 202b62             	jsr us_first
   742                          @p1:
   743  6195 f018               	beq @p2
   744  6197 d422d420           	+PUSH32 a0
   745  619b 20fe62             	jsr rnline
   746  619e 688520688522       	+POP32 a0
   747  61a4 203c62             	jsr us_next
   748  61a7 80ec               	bra @p1
   749                          @fc:
   750  61a9 a906004ce31c       	+ERROR E_FC
   751                          @p2:
   752                          	; pass 2: the line numbers
   753  61af a04407b7388504c8...	+LDD32 D_RNEW, d1
   754  61bc 202b62             	jsr us_first
   755                          @q:
   756  61bf f031               	beq @done
   757  61c1 204a62             	jsr us_cmpfrom
   758  61c4 9027               	bcc @qn
   759  61c6 a00200             	ldy #LNUM
   760  61c9 a504               	lda d1
   761  61cb 9720               	sta [a0],y
   762  61cd c8                 	iny
   763  61ce c8                 	iny
   764  61cf a506               	lda d1+2
   765  61d1 9720               	sta [a0],y
   766  61d3 a04c07b7388540c8...	+LDD32 D_RSTEP, t0
   767  61e0 18a50465408504a5...	+ADD32 t0, d1
   768                          @qn:
   769  61ed 203c62             	jsr us_next
   770  61f0 80cd               	bra @q
   771                          @done:
   772  61f2 20db0c             	jsr clear_all
   773  61f5 a04000a900009738...	+CLRD32 D_CONTPTR
   774  6201 4c6004             	jmp ready
   775                          
   776                          ; an optional line number at A5 to the long at D2(A6), then Z set if a comma follows
   777                          us_optnum:
   778  6204 20cb5b             	jsr us_peek
   779  6207 20fc0f             	jsr isdigit
   780  620a b009               	bcs +
   781  620c 208405             	jsr linenum
   782  620f 201e62             	jsr us_stnum
   783  6212 20b60f             	jsr peek
   784  6215 a500               +	lda d0
   785  6217 29ff00             	and #$00ff
   786  621a c92c00             	cmp #','
   787  621d 60                 	rts
   788                          
   789                          ; the long at D2(A6) = D0
   790                          us_stnum:
   791  621e a408               	ldy d2
   792  6220 a500               	lda d0
   793  6222 9738               	sta [a6],y
   794  6224 c8                 	iny
   795  6225 c8                 	iny
   796  6226 a502               	lda d0+2
   797  6228 9738               	sta [a6],y
   798  622a 60                 	rts
   799                          
   800                          ; A0 = the first program line, then as us_next
   801                          us_first:
   802  622b 18a5386900408520...	+LEAD D_SIZE, a0
   803  623a 800b               	bra +
   804                          ; A0 = the next line; A = its length word, Z set at the end of the program
   805                          us_next:
   806  623c 18                 	clc
   807  623d a720               	lda [a0]
   808  623f 6520               	adc a0
   809  6241 8520               	sta a0
   810  6243 9002               	bcc +
   811  6245 e622               	inc a0+2
   812  6247 a720               +	lda [a0]
   813  6249 60                 	rts
   814                          
   815                          ; compare line A0's number with D_RFROM: carry set if LNUM(A0) >= D_RFROM. keeps X
   816                          us_cmpfrom:
   817  624a a00400             	ldy #LNUM+2
   818  624d b720               	lda [a0],y
   819  624f a04a07             	ldy #D_RFROM+2
   820  6252 d738               	cmp [a6],y
   821  6254 d00a               	bne +
   822  6256 a00200             	ldy #LNUM
   823  6259 b720               	lda [a0],y
   824  625b a04807             	ldy #D_RFROM
   825  625e d738               	cmp [a6],y
   826  6260 60                 +	rts
   827                          
   828                          ; the new number for old line D0 -> D1, carry set if there's no such line
   829                          rnmap:
   830  6261 d40ad408           	+PUSH32 d2
   831  6265 d422d420           	+PUSH32 a0
   832  6269 6408640a           	+CLR32 d2			; index among the renumbered lines
   833  626d 202b62             	jsr us_first
   834                          @l:
   835  6270 f064               	beq @no
   836  6272 a00200             	ldy #LNUM
   837  6275 b720               	lda [a0],y
   838  6277 c500               	cmp d0
   839  6279 d04b               	bne @n
   840  627b a00400             	ldy #LNUM+2
   841  627e b720               	lda [a0],y
   842  6280 c502               	cmp d0+2
   843  6282 d042               	bne @n
   844  6284 a5008504a5028506   	+MOV32 d0, d1			; found; it keeps its number if it's before "from"
   845  628c 204a62             	jsr us_cmpfrom
   846  628f 9032               	bcc @yes
   847  6291 a5088500a50a8502   	+MOV32 d2, d0
   848  6299 a04c07b7388504c8...	+LDD32 D_RSTEP, d1
   849  62a6 205276             	jsr mul32lo
   850  62a9 a04407b7388504c8...	+LDD32 D_RNEW, d1
   851  62b6 18a50465008504a5...	+ADD32 d0, d1
   852                          @yes:
   853  62c3 18                 	clc
   854  62c4 8011               	bra +
   855                          @n:
   856  62c6 204a62             	jsr us_cmpfrom
   857  62c9 9006               	bcc @nx
   858  62cb e608d002e60a       	+INC32 d2
   859                          @nx:
   860  62d1 203c62             	jsr us_next
   861  62d4 809a               	bra @l
   862                          @no:
   863  62d6 38                 	sec
   864  62d7 688520688522       +	+POP32 a0			; (POP32 keeps the carry)
   865  62dd 68850868850a       	+POP32 d2
   866  62e3 60                 	rts
   867                          
   868                          ; (A2)+ -> (A3)+ and A, Z set if it's 0
   869                          us_mv:
   870  62e4 a728               	lda [a2]
   871  62e6 29ff00             	and #$00ff
   872  62e9 e628d002e62a       	+INC32 a2
   873                          ; A (low byte) -> (A3)+. keeps A and gives Z for it
   874                          us_st3:
   875  62ef aa                 	tax
   876  62f0 e220               	+A8
   877  62f2 872c               	sta [a3]
   878  62f4 c220               	+A16
   879  62f6 e62cd002e62e       	+INC32 a3
   880  62fc 8a                 	txa
   881  62fd 60                 	rts
   882                          
   883                          ; rewrite the references in line A0 (into D_CRUNCH, then back into the line)
   884                          rnline:
   885  62fe a5208530a5228532   	+MOV32 a0, a4			; the line
   886  6306 18                 	clc				; from
   887  6307 a520               	lda a0
   888  6309 690600             	adc #LH
   889  630c 8528               	sta a2
   890  630e a522               	lda a0+2
   891  6310 690000             	adc #0
   892  6313 852a               	sta a2+2
   893  6315 18a538690003852c...	+LEAD D_CRUNCH, a3		; to
   894                          @l:
   895  6324 20e462             	jsr us_mv
   896  6327 d003               	bne +
   897  6329 82f701             	brl @end
   898  632c c92200             +	cmp #34
   899  632f f05a               	beq @str
   900  6331 c98e00             	cmp #TK_REM
   901  6334 f064               	beq @raw
   902  6336 c9ac00             	cmp #TK_APOS
   903  6339 f05f               	beq @raw
   904  633b c98300             	cmp #TK_DATA
   905  633e f065               	beq @data
   906  6340 c98800             	cmp #TK_GOTO
   907  6343 f023               	beq @list
   908  6345 c98c00             	cmp #TK_GOSUB
   909  6348 f01e               	beq @list
   910  634a c9c100             	cmp #TK_THEN
   911  634d f014               	beq @one
   912  634f c9a200             	cmp #TK_ELSE
   913  6352 f00f               	beq @one
   914  6354 c98b00             	cmp #TK_RESTORE
   915  6357 f00a               	beq @one
   916  6359 c98900             	cmp #TK_RUN
   917  635c f005               	beq @one
   918  635e c9bb00             	cmp #TK_RESUME
   919  6361 d0c1               	bne @l
   920                          @one:
   921  6363 20ca63             	jsr @num
   922  6366 80bc               	bra @l
   923                          @list:
   924  6368 20ca63             	jsr @num
   925  636b b0b7               	bcs @l
   926                          @ll:
   927  636d a728               	lda [a2]			; , another number (ON ... GOTO)
   928  636f 29ff00             	and #$00ff
   929  6372 c92000             	cmp #' '
   930  6375 d005               	bne @lc
   931  6377 20e462             	jsr us_mv
   932  637a 80f1               	bra @ll
   933                          @lc:
   934  637c c92c00             	cmp #','
   935  637f d0a3               	bne @l
   936  6381 20e462             	jsr us_mv
   937  6384 20ca63             	jsr @num
   938  6387 90e4               	bcc @ll
   939  6389 8099               	bra @l
   940                          @str:
   941  638b 20e462             	jsr us_mv
   942  638e d003               	bne +
   943  6390 829001             	brl @end
   944  6393 c92200             +	cmp #34
   945  6396 d0f3               	bne @str
   946  6398 808a               	bra @l
   947                          @raw:
   948  639a 20e462             	jsr us_mv
   949  639d d0fb               	bne @raw
   950  639f 828101             	brl @end
   951                          @tol:
   952  63a2 827fff             	brl @l
   953                          @data:
   954  63a5 6404               	stz d1
   955                          @dl:
   956  63a7 a728               	lda [a2]
   957  63a9 29ff00             	and #$00ff
   958  63ac f0f4               	beq @tol
   959  63ae c92200             	cmp #34
   960  63b1 d009               	bne @dq
   961  63b3 aa                 	tax
   962  63b4 a504               	lda d1
   963  63b6 490100             	eor #1
   964  63b9 8504               	sta d1
   965  63bb 8a                 	txa
   966                          @dq:
   967  63bc a604               	ldx d1
   968  63be d005               	bne @dc
   969  63c0 c93a00             	cmp #':'
   970  63c3 f0dd               	beq @tol
   971                          @dc:
   972  63c5 20e462             	jsr us_mv
   973  63c8 80dd               	bra @dl
   974                          ; spaces, then a line number to change. carry set if there was no number
   975                          @num:
   976  63ca a728               	lda [a2]
   977  63cc 29ff00             	and #$00ff
   978  63cf c92000             	cmp #' '
   979  63d2 d005               	bne @nd
   980  63d4 20e462             	jsr us_mv
   981  63d7 80f1               	bra @num
   982                          @nd:
   983  63d9 8500               	sta d0
   984  63db 20fc0f             	jsr isdigit
   985  63de 9001               	bcc +
   986  63e0 60                 	rts				; carry set: no number
   987                          +	; read it (an overflowing number is left alone)
   988  63e1 a5288524a52a8526   	+MOV32 a2, a1
   989  63e9 64006402           	+CLR32 d0
   990                          @nr:
   991  63ed a728               	lda [a2]
   992  63ef 29ff00             	and #$00ff
   993  63f2 38                 	sec
   994  63f3 e93000             	sbc #'0'
   995  63f6 9055               	bcc @ne
   996  63f8 c90a00             	cmp #10
   997  63fb b050               	bcs @ne
   998  63fd 8504               	sta d1
   999  63ff e628d002e62a       	+INC32 a2
  1000  6405 a502c99919d005a5...	+CMPI32 429496730, d0
  1001  6411 b031               	bcs @nbig
  1002  6413 a5008540a5028542   	+MOV32 d0, t0			; D0 = D0 * 10 + the digit
  1003  641b 06002602           	+LSL32 d0
  1004  641f 06002602           	+LSL32 d0
  1005  6423 18a50065408500a5...	+ADD32 t0, d0
  1006  6430 06002602           	+LSL32 d0
  1007  6434 18                 	clc
  1008  6435 a500               	lda d0
  1009  6437 6504               	adc d1
  1010  6439 8500               	sta d0
  1011  643b a502               	lda d0+2
  1012  643d 690000             	adc #0
  1013  6440 8502               	sta d0+2
  1014  6442 90a9               	bcc @nr
  1015                          @nbig:
  1016  6444 a9ffff             	lda #$ffff
  1017  6447 8500               	sta d0
  1018  6449 8502               	sta d0+2
  1019  644b 80a0               	bra @nr
  1020                          @ne:
  1021  644d a5008514a5028516   	+MOV32 d0, d5
  1022  6455 206162             	jsr rnmap
  1023  6458 b039               	bcs @nf
  1024                          	; write the new number
  1025  645a 64006402           	+CLR32 d0
  1026  645e d42ad428           	+PUSH32 a2
  1027  6462 d42ed42c           	+PUSH32 a3
  1028  6466 d432d430           	+PUSH32 a4
  1029  646a 20b177             	jsr itoa
  1030  646d 688530688532       	+POP32 a4
  1031  6473 68852c68852e       	+POP32 a3
  1032  6479 68852868852a       	+POP32 a2
  1033                          @nw:
  1034  647f a72029ff00         	+GETC a0
  1035  6484 f00b               	beq @nok
  1036  6486 20ef62             	jsr us_st3
  1037  6489 e620d002e622       	+INC32 a0
  1038  648f 80ee               	bra @nw
  1039                          @nok:
  1040  6491 18                 	clc
  1041  6492 60                 	rts
  1042                          @nf:
  1043                          	; no such line: leave it, and say so
  1044  6493 d426d424           	+PUSH32 a1
  1045  6497 d42ad428           	+PUSH32 a2
  1046  649b d42ed42c           	+PUSH32 a3
  1047  649f d432d430           	+PUSH32 a4
  1048  64a3 20190e             	jsr pstr
  1049  64a6 556e646566696e65...	!tx "Undefined line ",0
  1050  64b6 64006402           	+CLR32 d0
  1051  64ba a5148504a5168506   	+MOV32 d5, d1
  1052  64c2 20f20e             	jsr pint
  1053  64c5 20190e             	jsr pstr
  1054  64c8 20696e2000         	!tx " in ",0
  1055  64cd a301               	lda 1,s				; A4 again (pint can change it)
  1056  64cf 8530               	sta a4
  1057  64d1 a303               	lda 3,s
  1058  64d3 8532               	sta a4+2
  1059  64d5 64006402           	+CLR32 d0
  1060  64d9 a00200             	ldy #LNUM
  1061  64dc b730               	lda [a4],y
  1062  64de 8504               	sta d1
  1063  64e0 a00400             	ldy #LNUM+2
  1064  64e3 b730               	lda [a4],y
  1065  64e5 8506               	sta d1+2
  1066  64e7 20f20e             	jsr pint
  1067  64ea 20fc0d             	jsr crlf
  1068  64ed 688530688532       	+POP32 a4
  1069  64f3 68852c68852e       	+POP32 a3
  1070  64f9 68852868852a       	+POP32 a2
  1071  64ff 688524688526       	+POP32 a1
  1072                          @nc:
  1073  6505 a526c52ad004a524...	+CMP32 a2, a1
  1074  650f b010               	bcs @nok2
  1075  6511 a72429ff00         	+GETC a1
  1076  6516 20ef62             	jsr us_st3
  1077  6519 e624d002e626       	+INC32 a1
  1078  651f 80e4               	bra @nc
  1079                          @nok2:
  1080  6521 18                 	clc
  1081  6522 60                 	rts
  1082                          @end:
  1083                          	; put it back in the line, which may be longer or shorter now
  1084  6523 a52c               	lda a3
  1085  6525 38                 	sec
  1086  6526 e538               	sbc a6
  1087  6528 38                 	sec
  1088  6529 e90003             	sbc #D_CRUNCH
  1089  652c 8518               	sta d6				; the text with its zero
  1090  652e 641a               	stz d6+2
  1091  6530 c9f501             	cmp #MAXLINE+1
  1092  6533 9006               	bcc +
  1093  6535 a914004ce31c       	+ERROR E_LL
  1094  653b 18                 +	clc
  1095  653c 690700             	adc #LH+1
  1096  653f 29feff             	and #$fffe
  1097  6542 8514               	sta d5				; the new size
  1098  6544 6416               	stz d5+2
  1099  6546 a730               	lda [a4]
  1100  6548 8510               	sta d4				; the old size
  1101  654a 6412               	stz d4+2
  1102  654c a514               	lda d5
  1103  654e 38                 	sec
  1104  654f e510               	sbc d4
  1105  6551 8504               	sta d1				; how much longer
  1106  6553 a90000             	lda #0
  1107  6556 e90000             	sbc #0
  1108  6559 8506               	sta d1+2
  1109  655b a504               	lda d1
  1110  655d d003               	bne +
  1111  655f 824701             	brl @copy
  1112  6562 d406d404           +	+PUSH32 d1
  1113  6566 d416d414           	+PUSH32 d5
  1114  656a d41ad418           	+PUSH32 d6
  1115  656e d432d430           	+PUSH32 a4
  1116  6572 a506               	lda d1+2
  1117  6574 1003               	bpl +
  1118  6576 829b00             	brl @shrink
  1119  6579 a01000b7388524c8...+	+LDD32 D_PRGEND, a1
  1120  6586 18a52465048524a5...	+ADD32 d1, a1
  1121  6593 18a5246902048524...	+ADDI32 2+1024, a1
  1122  65a2 a00c00b7388540c8...	+LDD32 D_MEMTOP, t0
  1123  65af a526c542d004a524...	+CMP32 t0, a1
  1124  65b9 9006               	bcc +
  1125  65bb a901004ce31c       	+ERROR E_OM
  1126  65c1 a5308520a5328522   +	+MOV32 a4, a0			; the rest of the program moves up
  1127  65c9 18a52065108520a5...	+ADD32 d4, a0
  1128  65d6 a01000b7388524c8...	+LDD32 D_PRGEND, a1
  1129  65e3 18a5246902008524...	+ADDI32 2, a1
  1130  65f2 a5048514a5068516   	+MOV32 d1, d5
  1131  65fa a5248504a5268506   	+MOV32 a1, d1
  1132  6602 38a504e5208504a5...	+SUB32 a0, d1
  1133  660f 20830c             	jsr moveup
  1134  6612 8056               	bra @moved
  1135                          @shrink:
  1136  6614 a5308524a5328526   	+MOV32 a4, a1			; the rest of the program moves down
  1137  661c 18a52465108524a5...	+ADD32 d4, a1
  1138  6629 a5308528a532852a   	+MOV32 a4, a2
  1139  6631 18a52865148528a5...	+ADD32 d5, a2
  1140  663e a01000b7388504c8...	+LDD32 D_PRGEND, d1
  1141  664b 18a5046902008504...	+ADDI32 2, d1
  1142  665a 38a504e5248504a5...	+SUB32 a1, d1
  1143  6667 205b0c             	jsr movedown
  1144                          @moved:
  1145  666a 688530688532       	+POP32 a4
  1146  6670 68851868851a       	+POP32 d6
  1147  6676 688514688516       	+POP32 d5
  1148  667c 688504688506       	+POP32 d1
  1149  6682 a01000b7388540c8...	+LDD32 D_PRGEND, t0
  1150  668f 18a54065048540a5...	+ADD32 d1, t0
  1151  669c a01000a5409738c8...	+STD32 t0, D_PRGEND
  1152                          @copy:
  1153  66a9 a514               	lda d5
  1154  66ab 8730               	sta [a4]
  1155  66ad 18a53869fa028540...	+LEAD D_CRUNCH-LH, t0		; D_CRUNCH to LH(A4), D6 bytes
  1156  66bc a518               	lda d6
  1157  66be 18                 	clc
  1158  66bf 690600             	adc #LH
  1159  66c2 8544               	sta t1
  1160  66c4 a00600             	ldy #LH
  1161  66c7 e220               	+A8
  1162  66c9 b740               -	lda [t0],y
  1163  66cb 9730               	sta [a4],y
  1164  66cd c8                 	iny
  1165  66ce c444               	cpy t1
  1166  66d0 d0f7               	bne -
  1167  66d2 a518               	lda d6				; LH + an odd length: there's a padding byte
  1168  66d4 4a                 	lsr
  1169  66d5 9004               	bcc +
  1170  66d7 a900               	lda #0
  1171  66d9 9730               	sta [a4],y
  1172  66db c220               +	+A16
  1173  66dd 60                 	rts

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
    12  66de 20f066             	jsr pk_inblk
    13  66e1 a542c91700d005a5...	+CMPI32 BASTOP+1,t0		; ends above BASTOP (the file buffers)?
    14  66ed b04a               	bcs pk_fc
    15  66ef 60                 	rts
    16                          
    17                          ; [A1, A1+D4) at or above DEF_LOMEM and not in the block (else Illegal function call).
    18                          ; t0 = A1+D4 afterwards. keeps everything else
    19                          pk_inblk:
    20  66f0 a526c90100d005a5...	+CMPI32 DEF_LOMEM,a1
    21  66fc 903b               	bcc pk_fc
    22  66fe 18                 	clc
    23  66ff a524               	lda a1
    24  6701 6510               	adc d4
    25  6703 8540               	sta t0
    26  6705 a526               	lda a1+2
    27  6707 6512               	adc d4+2
    28  6709 8542               	sta t0+2
    29  670b a00800b7388544c8...	+LDD32 D_HIMEM,t1
    30  6718 e644d002e646       	+INC32 t1			; the block is [LOMEM, HIMEM+1)
    31  671e a526c546d004a524...	+CMP32 t1,a1
    32  6728 b00e               	bcs @ok				; starts above it
    33  672a a542c53ad004a540...	+CMP32 a6,t0
    34  6734 f002               	beq @ok
    35  6736 b001               	bcs pk_fc			; ends inside or above its start
    36                          @ok:
    37  6738 60                 	rts
    38                          pk_fc:
    39  6739 a906004ce31c       	+ERROR E_FC
    40                          
    41                          ; A0 = A0 + the word at (A0): the next line
    42                          pk_nxt:
    43  673f a720               	lda [a0]
    44  6741 18                 	clc
    45  6742 6520               	adc a0
    46  6744 8520               	sta a0
    47  6746 9002               	bcc @r
    48  6748 e622               	inc a0+2
    49                          @r:
    50  674a 60                 	rts
    51                          
    52                          ; MLIST address: the program listing (as LIST shows it, each line ending with a line
    53                          ; feed) at address, then a zero byte. Says how long that is, the zero included
    54                          st_mlist:
    55  674b 206080             	jsr evaladdr
    56  674e a5048524a5068526   	+MOV32 d1,a1
    57  6756 208167             	jsr mltlen
    58  6759 20de66             	jsr memrange
    59  675c d412d410           	+PUSH32 d4
    60  6760 d426d424           	+PUSH32 a1
    61  6764 20a567             	jsr mlistto
    62  6767 20190e             	jsr pstr
    63  676a 4c69737465642000   	!tx "Listed ",0
    64  6772 688514688516       	+POP32 d5
    65  6778 688510688512       	+POP32 d4
    66  677e 4ced67             	jmp pk_tail
    67                          
    68                          ; the length of the program's listing as MLIST makes it (every line with its line feed,
    69                          ; then a zero) -> D4. Keeps A1
    70                          mltlen:
    71  6781 a90100             	lda #1
    72  6784 8510               	sta d4
    73  6786 6412               	stz d4+2
    74  6788 202868             	jsr pk_first
    75                          @n:
    76  678b a720               	lda [a0]
    77  678d f015               	beq @ne
    78  678f 203f18             	jsr linelen
    79  6792 38                 	sec				; + 1
    80  6793 a510               	lda d4
    81  6795 6500               	adc d0
    82  6797 8510               	sta d4
    83  6799 a512               	lda d4+2
    84  679b 6502               	adc d0+2
    85  679d 8512               	sta d4+2
    86  679f 203f67             	jsr pk_nxt
    87  67a2 80e7               	bra @n
    88                          @ne:
    89  67a4 60                 	rts
    90                          
    91                          ; list the program at A1, as LIST shows it, each line ending with a line feed, then a
    92                          ; zero (the room was checked: mltlen). Keeps D4
    93                          mlistto:
    94  67a5 d412d410           	+PUSH32 d4
    95  67a9 a0d007a5249738c8...	+STD32 a1,D_OUTPTR		; putc writes there now
    96  67b6 202868             	jsr pk_first
    97                          @l:
    98  67b9 a720               	lda [a0]
    99  67bb f008               	beq @e
   100  67bd 201019             	jsr listline
   101  67c0 203f67             	jsr pk_nxt
   102  67c3 80f4               	bra @l
   103                          @e:
   104  67c5 a0d007b7388520c8...	+LDD32 D_OUTPTR,a0
   105  67d2 e220               	+A8
   106  67d4 a900               	lda #0
   107  67d6 8720               	sta [a0]
   108  67d8 c220               	+A16
   109  67da a0d007a900009738...	+CLRD32 D_OUTPTR		; back on the screen
   110  67e6 688510688512       	+POP32 d4
   111  67ec 60                 	rts
   112                          
   113                          ; print D4 as pdechex does, then " bytes at $" and D5 in 6 hex digits, a new line
   114                          pk_tail:
   115  67ed d416d414           	+PUSH32 d5
   116  67f1 a5108504a5128506   	+MOV32 d4,d1
   117  67f9 20286b             	jsr pdechex
   118  67fc 20190e             	jsr pstr
   119  67ff 2062797465732061...	!tx " bytes at $",0
   120  680b 688504688506       	+POP32 d1
   121  6811 a90600             	lda #6
   122  6814 201a68             	jsr pk_hex
   123  6817 4cfc0d             	jmp crlf
   124                          
   125                          ; print D1 in hex, at least A digits
   126                          pk_hex:
   127  681a 8508               	sta d2
   128  681c 640a               	stz d2+2
   129  681e 64006402           	+CLR32 d0
   130  6822 20588b             	jsr hextext
   131  6825 4c480e             	jmp puts
   132                          
   133                          ; A0 = the first line (D_SIZE(A6))
   134                          pk_first:
   135  6828 a90040             	lda #D_SIZE
   136  682b a22000             	ldx #a0
   137                          	; fall into pk_lea
   138                          
   139                          ; the pseudo register at X = A6 + A
   140                          pk_lea:
   141  682e 18                 	clc
   142  682f 6538               	adc a6
   143  6831 9500               	sta 0,x
   144  6833 a53a               	lda a6+2
   145  6835 690000             	adc #0
   146  6838 9502               	sta 2,x
   147  683a 60                 	rts
   148                          
   149                          ; INGEST address: the text at address, up to a zero byte, is merged into the program a
   150                          ; line at a time, as if it had been typed: a numbered line goes in (replacing one with
   151                          ; that number), a number on its own deletes that line. Blank lines are skipped; lines
   152                          ; end with a line feed, a carriage return, or both. The variables are cleared afterwards
   153                          st_ingest:
   154  683b 206080             	jsr evaladdr
   155  683e a5048528a506852a   	+MOV32 d1,a2
   156  6846 a5048520a5068522   	+MOV32 d1,a0			; find the end
   157                          @z:
   158  684e a522c92000d005a5...	+CMPI32 X1CEND,a0
   159  685a 9003               	bcc @z1
   160  685c 4c3967             	jmp pk_fc			; no zero before the end of memory
   161                          @z1:
   162  685f a720               	lda [a0]
   163  6861 e620d002e622       	+INC32 a0
   164  6867 29ff00             	and #$00ff
   165  686a d0e2               	bne @z
   166  686c a5208510a5228512   	+MOV32 a0,d4
   167  6874 38a510e5288510a5...	+SUB32 a2,d4			; its length (with the zero)
   168  6881 a5288524a52a8526   	+MOV32 a2,a1
   169  6889 20f066             	jsr pk_inblk			; it mustn't be where the program goes (or in low memory)
   170  688c a0d407a5289738c8...	+STD32 a2,D_INGP
   171  6899 a0d807a900009738...	+CLRD32 D_INGN
   172  68a5 a0dc07a900009738...	+CLRD32 D_INGL
   173                          @line:
   174  68b1 a0dc07             	ldy #D_INGL
   175  68b4 208f6a             	jsr pk_incd
   176  68b7 a0d407b7388528c8...	+LDD32 D_INGP,a2
   177  68c4 201969             	jsr ingline			; -> A2 at the line's end
   178                          @eol:
   179  68c7 a728               	lda [a2]			; past the line end: CR, LF or CR LF
   180  68c9 29ff00             	and #$00ff
   181  68cc f02b               	beq @done
   182  68ce e628d002e62a       	+INC32 a2
   183  68d4 c90d00             	cmp #13
   184  68d7 d010               	bne @nx
   185  68d9 a728               	lda [a2]
   186  68db 29ff00             	and #$00ff
   187  68de c90a00             	cmp #10
   188  68e1 d006               	bne @nx
   189  68e3 e628d002e62a       	+INC32 a2
   190                          @nx:
   191  68e9 a0d407a5289738c8...	+STD32 a2,D_INGP
   192  68f6 4cb168             	jmp @line
   193                          @done:
   194  68f9 209e6a             	jsr pk_clr
   195  68fc 20190e             	jsr pstr
   196  68ff 496e676573746564...	!tx "Ingested ",0
   197  6909 a0d807b7388504c8...	+LDD32 D_INGN,d1
   198  6916 4cae6a             	jmp pk_lines
   199                          
   200                          ; one line of text at A2 (ending with a zero, a CR or a LF) into the program, as if it
   201                          ; had been typed: a numbered line goes in (replacing one with that number), a number on
   202                          ; its own deletes that line, a blank line is skipped (INGEST, LOADTEXT). -> A2 at the
   203                          ; line's end. The variables are cleared (clear_all). A line without a number: a message
   204                          ; ("Line D_INGL of the text ...") and Syntax error; one too long: Line too long. Changes
   205                          ; A5 and every pseudo register but A6
   206                          ingline:
   207                          @sp:
   208  6919 a728               	lda [a2]			; leading spaces and tabs
   209  691b 29ff00             	and #$00ff
   210  691e c92000             	cmp #' '
   211  6921 f005               	beq @sk
   212  6923 c90900             	cmp #9
   213  6926 d008               	bne @se
   214                          @sk:
   215  6928 e628d002e62a       	+INC32 a2
   216  692e 80e9               	bra @sp
   217                          @se:
   218  6930 c90000             	cmp #0
   219  6933 d001               	bne @s1
   220  6935 60                 	rts
   221                          @s1:
   222  6936 c90d00             	cmp #13
   223  6939 f005               	beq @e1				; a blank line
   224  693b c90a00             	cmp #10
   225  693e d001               	bne @s2
   226                          @e1:
   227  6940 60                 	rts
   228                          @s2:
   229                          	; the line, up to its end, into a temporary copy (tabs made spaces)
   230  6941 a00000             	ldy #0
   231                          @ll:
   232  6944 b728               	lda [a2],y
   233  6946 29ff00             	and #$00ff
   234  6949 f013               	beq @le
   235  694b c90d00             	cmp #13
   236  694e f00e               	beq @le
   237  6950 c90a00             	cmp #10
   238  6953 f009               	beq @le
   239  6955 c8                 	iny
   240  6956 d0ec               	bne @ll				; (65536 or more: too long)
   241                          @ls:
   242  6958 a914004ce31c       	+ERROR E_LL
   243                          @le:
   244  695e c0ffff             	cpy #$ffff
   245  6961 f0f5               	beq @ls				; (with the zero, more than 65535)
   246  6963 840c               	sty d3
   247  6965 640e               	stz d3+2
   248  6967 c8                 	iny
   249  6968 8400               	sty d0
   250  696a 6402               	stz d0+2
   251  696c d42ad428           	+PUSH32 a2
   252  6970 d40ed40c           	+PUSH32 d3
   253  6974 20977b             	jsr talloc			; -> A0
   254  6977 68850c68850e       	+POP32 d3
   255  697d 68852868852a       	+POP32 a2
   256  6983 a5208534a5228536   	+MOV32 a0,a5
   257  698b a00000             	ldy #0
   258  698e e220               	+A8
   259                          @cl:
   260  6990 c40c               	cpy d3
   261  6992 f00d               	beq @ce
   262  6994 b728               	lda [a2],y
   263  6996 c909               	cmp #9
   264  6998 d002               	bne @cs
   265  699a a920               	lda #' '
   266                          @cs:
   267  699c 9720               	sta [a0],y
   268  699e c8                 	iny
   269  699f 80ef               	bra @cl
   270                          @ce:
   271  69a1 a900               	lda #0
   272  69a3 9720               	sta [a0],y
   273  69a5 c220               	+A16
   274  69a7 18a528650c8528a5...	+ADD32 d3,a2
   275  69b4 a0d407a5289738c8...	+STD32 a2,D_INGP		; (at the end of this line)
   276  69c1 a73429ff00         	+GETC a5
   277  69c6 8500               	sta d0
   278  69c8 6402               	stz d0+2
   279  69ca 20fc0f             	jsr isdigit
   280  69cd 9003               	bcc @dg
   281  69cf 4c366a             	jmp @nonum
   282                          @dg:
   283                          	; the same as a line typed in
   284  69d2 208405             	jsr linenum
   285  69d5 a500851ca502851e   	+MOV32 d0,d7
   286  69dd 20a30f             	jsr skipsp
   287  69e0 a90003             	lda #D_CRUNCH
   288  69e3 a22400             	ldx #a1
   289  69e6 202e68             	jsr pk_lea
   290  69e9 201d11             	jsr crunch
   291  69ec a5248518a526851a   	+MOV32 a1,d6
   292  69f4 a90003             	lda #D_CRUNCH
   293  69f7 a22000             	ldx #a0
   294  69fa 202e68             	jsr pk_lea
   295  69fd 38a518e5208518a5...	+SUB32 a0,d6
   296  6a0a a51ac90000d005a5...	+CMPI32 1,d6
   297  6a16 d004               	bne @ins
   298  6a18 6418641a           	+CLR32 d6			; just a number: delete that line
   299                          @ins:
   300  6a1c 20400b             	jsr edit_line
   301  6a1f 20db0c             	jsr clear_all
   302  6a22 a0d807             	ldy #D_INGN
   303  6a25 208f6a             	jsr pk_incd
   304  6a28 a0d407b7388528c8...	+LDD32 D_INGP,a2
   305  6a35 60                 	rts
   306                          @nonum:
   307  6a36 209e6a             	jsr pk_clr
   308  6a39 20190e             	jsr pstr
   309  6a3c 4c696e652000       	!tx "Line ",0
   310  6a42 64006402           	+CLR32 d0
   311  6a46 a0dc07b7388504c8...	+LDD32 D_INGL,d1
   312  6a53 20f20e             	jsr pint
   313  6a56 20190e             	jsr pstr
   314  6a59 206f662074686520...	!tx " of the text has no line number: ",0
   315  6a7b a5348520a5368522   	+MOV32 a5,a0
   316  6a83 20480e             	jsr puts
   317  6a86 20fc0d             	jsr crlf
   318  6a89 a900004ce31c       	+ERROR E_SN
   319                          
   320                          ; the long at D_x(A6) (Y = x) plus one
   321                          pk_incd:
   322  6a8f b738               	lda [a6],y
   323  6a91 1a                 	inc
   324  6a92 9738               	sta [a6],y
   325  6a94 d007               	bne @r
   326  6a96 c8                 	iny
   327  6a97 c8                 	iny
   328  6a98 b738               	lda [a6],y
   329  6a9a 1a                 	inc
   330  6a9b 9738               	sta [a6],y
   331                          @r:
   332  6a9d 60                 	rts
   333                          
   334                          ; the program has changed: clear the variables, can't CONTinue
   335                          pk_clr:
   336  6a9e 20db0c             	jsr clear_all
   337  6aa1 a04000a900009738...	+CLRD32 D_CONTPTR
   338  6aad 60                 	rts
   339                          
   340                          ; print D1 (unsigned), then " lines", a new line, and back to Ready
   341                          pk_lines:
   342  6aae 64006402           	+CLR32 d0
   343  6ab2 20f20e             	jsr pint
   344  6ab5 20190e             	jsr pstr
   345  6ab8 206c696e65730d00   	!tx " lines",13,0
   346  6ac0 4c6004             	jmp ready			; (the program has changed: anything running stops)
   347                          
   348                          ; ---------------------------------------------------------------- PACK, UNPACK
   349                          
   350                          ; a big endian long at A0 (any address) -> D0, A0 after it
   351                          getlong:
   352  6ac3 a00200             	ldy #2
   353  6ac6 b720               	lda [a0],y
   354  6ac8 eb                 	xba
   355  6ac9 8500               	sta d0
   356  6acb a720               	lda [a0]
   357  6acd eb                 	xba
   358  6ace 8502               	sta d0+2
   359  6ad0 18a5206904008520...	+ADDI32 4,a0
   360  6adf 60                 	rts
   361                          ; D0 as a big endian long at A1 (any address), A1 after it. keeps D0
   362                          putlong:
   363  6ae0 a502               	lda d0+2
   364  6ae2 eb                 	xba
   365  6ae3 8724               	sta [a1]
   366  6ae5 a00200             	ldy #2
   367  6ae8 a500               	lda d0
   368  6aea eb                 	xba
   369  6aeb 9724               	sta [a1],y
   370  6aed 18a5246904008524...	+ADDI32 4,a1
   371  6afc 60                 	rts
   372                          
   373                          ; the sum of D1 bytes at A0 -> D0 (a byte sum: the same whichever way round the words
   374                          ; and longs are). changes A0, D1
   375                          cksum:
   376  6afd 64006402           	+CLR32 d0
   377  6b01 a00000             	ldy #0
   378                          @l:
   379  6b04 a5040506           	+TST32 d1
   380  6b08 f01d               	beq @r
   381  6b0a b720               	lda [a0],y
   382  6b0c 29ff00             	and #$00ff
   383  6b0f 18                 	clc
   384  6b10 6500               	adc d0
   385  6b12 8500               	sta d0
   386  6b14 9002               	bcc @n
   387  6b16 e602               	inc d0+2
   388                          @n:
   389  6b18 c8                 	iny
   390  6b19 d002               	bne @d
   391  6b1b e622               	inc a0+2			; on to the next 64K
   392                          @d:
   393  6b1d a504d002c606c604   	+DEC32 d1
   394  6b25 80dd               	bra @l
   395                          @r:
   396  6b27 60                 	rts
   397                          
   398                          ; print D1 as decimal, then " ($hex)"
   399                          pdechex:
   400  6b28 d406d404           	+PUSH32 d1
   401  6b2c 64006402           	+CLR32 d0
   402  6b30 20f20e             	jsr pint
   403  6b33 20190e             	jsr pstr
   404  6b36 20282400           	!tx " ($",0
   405  6b3a 688504688506       	+POP32 d1
   406  6b40 a90100             	lda #1
   407  6b43 201a68             	jsr pk_hex
   408  6b46 a92900             	lda #')'
   409  6b49 8500               	sta d0
   410  6b4b 4c5f0d             	jmp putc
   411                          
   412                          ; one line header from A0 to A1 with its words and long the other way round (A0 = A1
   413                          ; is fine): little endian <-> big endian. -> X = the length word as it was at A0, A =
   414                          ; that word swapped
   415                          pk_swl:
   416  6b4e a00400             	ldy #4
   417  6b51 b720               	lda [a0],y
   418  6b53 eb                 	xba
   419  6b54 48                 	pha
   420  6b55 a00200             	ldy #2
   421  6b58 b720               	lda [a0],y
   422  6b5a eb                 	xba
   423  6b5b a00400             	ldy #4
   424  6b5e 9724               	sta [a1],y			; (the high and low words change places too)
   425  6b60 68                 	pla
   426  6b61 a00200             	ldy #2
   427  6b64 9724               	sta [a1],y
   428  6b66 a720               	lda [a0]
   429  6b68 aa                 	tax
   430  6b69 eb                 	xba
   431  6b6a 8724               	sta [a1]
   432  6b6c 60                 	rts
   433                          
   434                          ; the line headers from A0 to A1 (the text is already there), up to the zero word.
   435                          ; Carry set: A0 is little endian (PACK); clear: A0 is big endian (UNPACK). A0 ends at
   436                          ; the zero word
   437                          pk_conv:
   438  6b6d 08                 	php
   439                          @l:
   440  6b6e a720               	lda [a0]
   441  6b70 f01e               	beq @d
   442  6b72 204e6b             	jsr pk_swl
   443  6b75 28                 	plp
   444  6b76 08                 	php
   445  6b77 9001               	bcc @a
   446  6b79 8a                 	txa
   447                          @a:
   448  6b7a 48                 	pha
   449  6b7b 18                 	clc
   450  6b7c 6520               	adc a0
   451  6b7e 8520               	sta a0
   452  6b80 9002               	bcc @b
   453  6b82 e622               	inc a0+2
   454                          @b:
   455  6b84 68                 	pla
   456  6b85 18                 	clc
   457  6b86 6524               	adc a1
   458  6b88 8524               	sta a1
   459  6b8a 90e2               	bcc @l
   460  6b8c e626               	inc a1+2
   461  6b8e 80de               	bra @l
   462                          @d:
   463  6b90 28                 	plp
   464  6b91 60                 	rts
   465                          
   466                          ; PACK address: the program, packed (see PACKVER) at address
   467                          st_pack:
   468  6b92 206080             	jsr evaladdr
   469  6b95 a5048524a5068526   	+MOV32 d1,a1			; where
   470  6b9d 20c66b             	jsr pklen
   471                          	; it has to be in RAM, not in the stack's low memory, not in BASIC's own block
   472  6ba0 20de66             	jsr memrange
   473  6ba3 d426d424           	+PUSH32 a1
   474  6ba7 20076c             	jsr packto
   475  6baa 688514688516       	+POP32 d5
   476  6bb0 20190e             	jsr pstr
   477  6bb3 5061636b65642000   	!tx "Packed ",0
   478  6bbb 4ced67             	jmp pk_tail
   479                          pk_sig:
   480  6bbe 494d4c4250524f47   	!tx "IMLBPROG"
   481                          
   482                          ; D3.L = the program's lines' length (with the zero word), D4.L = the length of a pack of
   483                          ; them. Keeps the rest
   484                          pklen:
   485  6bc6 a01000b738850cc8...	+LDD32 D_PRGEND,d3
   486  6bd3 18a50c6902c0850c...	+ADDI32 2-D_SIZE,d3
   487  6be2 38a50ce538850ca5...	+SUB32 a6,d3
   488  6bef a50c8510a50e8512   	+MOV32 d3,d4
   489  6bf7 18a5106914008510...	+ADDI32 PK_HDR,d4
   490  6c06 60                 	rts
   491                          
   492                          ; pack the program (D3 from pklen) at A1: the header, then the lines, their headers big
   493                          ; endian as the 68000 has them. Keeps D3-D7/A2-A6
   494                          packto:
   495  6c07 d426d424           	+PUSH32 a1
   496  6c0b a00600             	ldy #6
   497                          @s:
   498  6c0e b9be6b             	lda pk_sig,y
   499  6c11 9724               	sta [a1],y
   500  6c13 88                 	dey
   501  6c14 88                 	dey
   502  6c15 10f7               	bpl @s
   503  6c17 18a5246908008524...	+ADDI32 8,a1
   504  6c26 a901008500a90000...	+LDI32 PACKVER,d0
   505  6c30 20e06a             	jsr putlong
   506  6c33 a50c8500a50e8502   	+MOV32 d3,d0
   507  6c3b 20e06a             	jsr putlong
   508  6c3e 202868             	jsr pk_first
   509  6c41 a50c8504a50e8506   	+MOV32 d3,d1
   510  6c49 20fd6a             	jsr cksum
   511  6c4c 20e06a             	jsr putlong
   512  6c4f 202868             	jsr pk_first			; the lines
   513  6c52 a50c8500a50e8502   	+MOV32 d3,d0
   514  6c5a 20d77b             	jsr copyb
   515                          	; their headers big endian, as the 68000 has them
   516  6c5d a301               	lda 1,s
   517  6c5f 8524               	sta a1
   518  6c61 a303               	lda 3,s
   519  6c63 8526               	sta a1+2
   520  6c65 18a5246914008524...	+ADDI32 PK_HDR,a1
   521  6c74 202868             	jsr pk_first
   522  6c77 38                 	sec
   523  6c78 206d6b             	jsr pk_conv
   524  6c7b 68                 	pla
   525  6c7c 68                 	pla
   526  6c7d 60                 	rts
   527                          
   528                          ; UNPACK address: replace the program with the one packed at address (the variables
   529                          ; are cleared). Everything is checked before the program is touched
   530                          st_unpack:
   531  6c7e 206080             	jsr evaladdr
   532  6c81 a5048528a506852a   	+MOV32 d1,a2			; the pack
   533  6c89 a90000851ca92000...	+LDI32 X1CEND,d7		; (it can be anywhere in memory)
   534  6c93 20ae6c             	jsr unpackfrom
   535  6c96 20190e             	jsr pstr
   536  6c99 556e7061636b6564...	!tx "Unpacked ",0
   537  6ca3 a5148504a5168506   	+MOV32 d5,d1
   538  6cab 4cae6a             	jmp pk_lines
   539                          
   540                          ; replace the program with the pack at A2, which can't go past D7 (the variables are
   541                          ; cleared, the files closed) -> D5.L = the lines. Everything is checked before the program
   542                          ; is touched: Not a packed program, Packed by another BASIC version, Out of memory
   543                          unpackfrom:
   544  6cae a5288500a52a8502   	+MOV32 a2,d0
   545  6cb6 18a5006914008500...	+ADDI32 PK_HDR,d0
   546  6cc5 a502c51ed004a500...	+CMP32 d7,d0
   547  6ccf f002               	beq +
   548  6cd1 b03c               	bcs @np
   549                          +
   550  6cd3 a00600             	ldy #6
   551                          @s:
   552  6cd6 b728               	lda [a2],y
   553  6cd8 d9be6b             	cmp pk_sig,y
   554  6cdb d032               	bne @np
   555  6cdd 88                 	dey
   556  6cde 88                 	dey
   557  6cdf 10f5               	bpl @s
   558  6ce1 a5288520a52a8522   	+MOV32 a2,a0
   559  6ce9 18a5206908008520...	+ADDI32 8,a0
   560  6cf8 20c36a             	jsr getlong
   561  6cfb a502c90000d005a5...	+CMPI32 PACKVER,d0
   562  6d07 f012               	beq @v
   563  6d09 a91f004ce31c       	+ERROR E_PV
   564                          @np:
   565  6d0f a91e004ce31c       	+ERROR E_NP
   566                          @om:
   567  6d15 a901004ce31c       	+ERROR E_OM
   568                          @v:
   569  6d1b 20c36a             	jsr getlong
   570  6d1e a500850ca502850e   	+MOV32 d0,d3			; the lines' length
   571  6d26 20c36a             	jsr getlong
   572  6d29 a5008510a5028512   	+MOV32 d0,d4			; their checksum
   573                          	; a sensible length that fits (with room to spare) in this block
   574  6d31 a50ec90000d005a5...	+CMPI32 2,d3			; (2: an empty program, just the zero word)
   575  6d3d 90d0               	bcc @np
   576  6d3f a50c               	lda d3
   577  6d41 4a                 	lsr
   578  6d42 b0cb               	bcs @np
   579  6d44 a5288500a52a8502   	+MOV32 a2,d0
   580  6d4c 18a5006914008500...	+ADDI32 PK_HDR,d0
   581  6d5b 18a500650c8500a5...	+ADD32 d3,d0
   582  6d68 a502c51ed004a500...	+CMP32 d7,d0
   583  6d72 f002               	beq +
   584  6d74 b099               	bcs @np
   585                          +
   586  6d76 a90044             	lda #D_SIZE+1024
   587  6d79 a22000             	ldx #a0
   588  6d7c 202e68             	jsr pk_lea
   589  6d7f 18a520650c8520a5...	+ADD32 d3,a0
   590  6d8c a00c00b7388540c8...	+LDD32 D_MEMTOP,t0
   591  6d99 a522c542d004a520...	+CMP32 t0,a0
   592  6da3 9003               	bcc @o1
   593  6da5 4c156d             	jmp @om
   594                          @o1:
   595  6da8 20d86e             	jsr pk_pkl			; A0 = the pack's lines
   596  6dab a50c8504a50e8506   	+MOV32 d3,d1
   597  6db3 20fd6a             	jsr cksum
   598  6db6 a502c512d004a500...	+CMP32 d4,d0
   599  6dc0 f003               	beq @c1
   600  6dc2 4c0f6d             	jmp @np
   601                          @c1:
   602                          	; the lines: each one's length is even and big enough, the numbers go up, the
   603                          	; text ends with a zero, and the zero word comes right at the end
   604  6dc5 20d86e             	jsr pk_pkl			; this line
   605  6dc8 a520852ca522852e   	+MOV32 a0,a3
   606  6dd0 18a52c650c852ca5...	+ADD32 d3,a3
   607  6ddd 38a52ce90200852c...	+SUBI32 2,a3			; where the zero word has to be
   608  6dec 64146416           	+CLR32 d5			; lines
   609  6df0 6418641a           	+CLR32 d6			; the next number has to be at least this
   610                          @ln:
   611  6df4 a720               	lda [a0]			; the length (big endian)
   612  6df6 eb                 	xba
   613  6df7 8500               	sta d0
   614  6df9 6402               	stz d0+2
   615  6dfb a500               	lda d0				; (xba sets Z from 8 bits only)
   616  6dfd d003               	bne @nz
   617  6dff 4c8b6e             	jmp @end
   618                          @nz:
   619  6e02 4a                 	lsr
   620  6e03 b072               	bcs @np2
   621  6e05 a500               	lda d0
   622  6e07 c90700             	cmp #LH+1
   623  6e0a 906b               	bcc @np2
   624  6e0c a5208524a5228526   	+MOV32 a0,a1
   625  6e14 18a52465008524a5...	+ADD32 d0,a1			; the next line
   626  6e21 a526c52ed004a524...	+CMP32 a3,a1
   627  6e2b f002               	beq @in
   628  6e2d b048               	bcs @np2
   629                          @in:
   630  6e2f a00200             	ldy #2				; the number (big endian)
   631  6e32 b720               	lda [a0],y
   632  6e34 eb                 	xba
   633  6e35 8506               	sta d1+2
   634  6e37 a00400             	ldy #4
   635  6e3a b720               	lda [a0],y
   636  6e3c eb                 	xba
   637  6e3d 8504               	sta d1
   638  6e3f a506c9ffffd005a5...	+CMPI32 DIRECT,d1
   639  6e4b b02a               	bcs @np2
   640  6e4d a506c51ad004a504...	+CMP32 d6,d1
   641  6e57 901e               	bcc @np2
   642  6e59 a5048518a506851a   	+MOV32 d1,d6
   643  6e61 e618d002e61a       	+INC32 d6
   644  6e67 a400               	ldy d0				; the text's zero (or the padding after it)
   645  6e69 88                 	dey
   646  6e6a 88                 	dey
   647  6e6b b720               	lda [a0],y
   648  6e6d 8900ff             	bit #$ff00
   649  6e70 f008               	beq @zok
   650  6e72 89ff00             	bit #$00ff
   651  6e75 f003               	beq @zok
   652                          @np2:
   653  6e77 4c0f6d             	jmp @np
   654                          @zok:
   655  6e7a e614d002e616       	+INC32 d5
   656  6e80 a5248520a5268522   	+MOV32 a1,a0
   657  6e88 4cf46d             	jmp @ln
   658                          @end:
   659  6e8b a522c52ed004a520...	+CMP32 a3,a0
   660  6e95 d0e0               	bne @np2
   661                          	; all good: in it goes
   662  6e97 d416d414           	+PUSH32 d5
   663  6e9b 20d86e             	jsr pk_pkl
   664  6e9e a90040             	lda #D_SIZE
   665  6ea1 a22400             	ldx #a1
   666  6ea4 202e68             	jsr pk_lea
   667  6ea7 a50c8500a50e8502   	+MOV32 d3,d0
   668  6eaf 20ff58             	jsr movebytes
   669  6eb2 202868             	jsr pk_first			; the headers little endian
   670  6eb5 a5208524a5228526   	+MOV32 a0,a1
   671  6ebd 18                 	clc
   672  6ebe 206d6b             	jsr pk_conv
   673  6ec1 a01000a5209738c8...	+STD32 a0,D_PRGEND		; (the zero word)
   674  6ece 209e6a             	jsr pk_clr
   675  6ed1 688514688516       	+POP32 d5
   676  6ed7 60                 	rts
   677                          
   678                          ; A0 = the pack's lines (A2 + PK_HDR)
   679                          pk_pkl:
   680  6ed8 a5288520a52a8522   	+MOV32 a2,a0
   681  6ee0 18a5206914008520...	+ADDI32 PK_HDR,a0
   682  6eef 60                 	rts
   683                          
   684                          ; ---------------------------------------------------------------- big ellipses
   685                          
   686                          ; FACC (or FARG) = ((the long at X) op (the long at Y)) / 2, op: carry clear +, set -;
   687                          ; then stored at D_xxx(A6), A = xxx
   688                          pk_eh:
   689  6ef0 48                 	pha
   690  6ef1 08                 	php
   691  6ef2 5a                 	phy
   692  6ef3 20176f             	jsr pk_ldx
   693  6ef6 200272             	jsr bf_ldi
   694  6ef9 fa                 	plx
   695  6efa 20176f             	jsr pk_ldx
   696  6efd 200772             	jsr bf_argi
   697  6f00 a20400             	ldx #FP_ADD-FP_INIT
   698  6f03 28                 	plp
   699  6f04 9001               	bcc @a
   700  6f06 e8                 	inx				; FP_SUB
   701                          @a:
   702  6f07 205772             	jsr pk_fx
   703  6f0a 204b72             	jsr bf_half
   704  6f0d 68                 	pla
   705  6f0e a22c00             	ldx #a3
   706  6f11 202e68             	jsr pk_lea
   707  6f14 4c3372             	jmp bf_st
   708                          
   709                          ; D1 = the pseudo register at X
   710                          pk_ldx:
   711  6f17 b500               	lda 0,x
   712  6f19 8504               	sta d1
   713  6f1b b502               	lda 2,x
   714  6f1d 8506               	sta d1+2
   715  6f1f 60                 	rts
   716                          
   717                          ; A1-A4 = the four D_E.. addresses from pk_etab+Y (Y = 0 rows, 8 columns)
   718                          pk_ld4:
   719  6f20 a22400             	ldx #a1
   720                          @l:
   721  6f23 b9356f             	lda pk_etab,y
   722  6f26 202e68             	jsr pk_lea
   723  6f29 c8                 	iny
   724  6f2a c8                 	iny
   725  6f2b e8                 	inx
   726  6f2c e8                 	inx
   727  6f2d e8                 	inx
   728  6f2e e8                 	inx
   729  6f2f e03400             	cpx #a1+16
   730  6f32 d0ef               	bne @l
   731  6f34 60                 	rts
   732                          pk_etab:
   733  6f35 a007b8079407ac07   	!word D_ECY, D_EB, D_ECX, D_EA	; rows
   734  6f3d 9407ac07a007b807   	!word D_ECX, D_EA, D_ECY, D_EB	; columns
   735                          
   736                          ; is the loop over: the pseudo register at X (not negative) >= A (the screen size), or
   737                          ; greater than D0 (signed)? carry set if so
   738                          pk_lim:
   739  6f45 8540               	sta t0
   740  6f47 b502               	lda 2,x
   741  6f49 d016               	bne @y
   742  6f4b b500               	lda 0,x
   743  6f4d c540               	cmp t0
   744  6f4f b010               	bcs @y
   745  6f51 38                 	sec
   746  6f52 a500               	lda d0
   747  6f54 f500               	sbc 0,x
   748  6f56 a502               	lda d0+2
   749  6f58 f502               	sbc 2,x
   750  6f5a 5003               	bvc @v
   751  6f5c 490080             	eor #$8000
   752                          @v:
   753  6f5f 0a                 	asl				; carry = the sign of D0 - it
   754  6f60 60                 	rts
   755                          @y:
   756  6f61 38                 	sec
   757  6f62 60                 	rts
   758                          
   759                          ; an ellipse in the rectangle D2-D5 (in order) more than 512 pixels across: worked out a
   760                          ; row (and, for the outline, a column) at a time on the screen, with floats. D6 = fill
   761                          ; (stack, after the pushes: D2 at 1,s, D3 5, D4 9, D5 13, D6 17, D7 21)
   762                          bigellipse:
   763  6f63 a50ac512d004a508...	+CMP32 d4,d2
   764  6f6d d003               	bne @w
   765  6f6f 4c9b45             	jmp dline			; no width: a line (D4 = D2 already)
   766                          @w:
   767  6f72 a50ec516d004a50c...	+CMP32 d5,d3
   768  6f7c d003               	bne @h
   769  6f7e 4cef44             	jmp hline			; no height
   770                          @h:
   771  6f81 d41ed41c           	+PUSH32 d7
   772  6f85 d41ad418           	+PUSH32 d6
   773  6f89 d416d414           	+PUSH32 d5
   774  6f8d d412d410           	+PUSH32 d4
   775  6f91 d40ed40c           	+PUSH32 d3
   776  6f95 d40ad408           	+PUSH32 d2
   777                          	; the middle and the half sizes
   778  6f99 a20800             	ldx #d2
   779  6f9c a01000             	ldy #d4
   780  6f9f a99407             	lda #D_ECX
   781  6fa2 18                 	clc
   782  6fa3 20f06e             	jsr pk_eh
   783  6fa6 a21000             	ldx #d4
   784  6fa9 a00800             	ldy #d2
   785  6fac a9ac07             	lda #D_EA
   786  6faf 38                 	sec
   787  6fb0 20f06e             	jsr pk_eh
   788  6fb3 a20c00             	ldx #d3
   789  6fb6 a01400             	ldy #d5
   790  6fb9 a9a007             	lda #D_ECY
   791  6fbc 18                 	clc
   792  6fbd 20f06e             	jsr pk_eh
   793  6fc0 a21400             	ldx #d5
   794  6fc3 a00c00             	ldy #d3
   795  6fc6 a9b807             	lda #D_EB
   796  6fc9 38                 	sec
   797  6fca 20f06e             	jsr pk_eh
   798                          	; the rows on the screen: x = middle +- a * sqrt(1 - ((y - middle) / b)^2)
   799  6fcd a305               	lda 5,s
   800  6fcf 850c               	sta d3
   801  6fd1 a307               	lda 7,s
   802  6fd3 850e               	sta d3+2
   803  6fd5 1004               	bpl @rl
   804  6fd7 640c640e           	+CLR32 d3
   805                          @rl:
   806  6fdb a30d               	lda 13,s
   807  6fdd 8500               	sta d0
   808  6fdf a30f               	lda 15,s
   809  6fe1 8502               	sta d0+2
   810  6fe3 a0e601b738         	+LDD D_GH
   811  6fe8 a20c00             	ldx #d3
   812  6feb 20456f             	jsr pk_lim
   813  6fee b044               	bcs @rd
   814  6ff0 a50c8504a50e8506   	+MOV32 d3,d1
   815  6ff8 a00000             	ldy #0
   816  6ffb 20206f             	jsr pk_ld4
   817  6ffe 20cd70             	jsr bf_span			; -> D2, D4 (or N set: no span)
   818  7001 3029               	bmi @rn
   819  7003 a315               	lda 21,s			; the color
   820  7005 851c               	sta d7
   821  7007 a317               	lda 23,s
   822  7009 851e               	sta d7+2
   823  700b a311               	lda 17,s			; fill?
   824  700d 0313               	ora 19,s
   825  700f d018               	bne @rf
   826  7011 205a44             	jsr pset
   827  7014 a508               	lda d2				; exg d2,d4
   828  7016 a610               	ldx d4
   829  7018 8510               	sta d4
   830  701a 8608               	stx d2
   831  701c a50a               	lda d2+2
   832  701e a612               	ldx d4+2
   833  7020 8512               	sta d4+2
   834  7022 860a               	stx d2+2
   835  7024 205a44             	jsr pset
   836  7027 8003               	bra @rn
   837                          @rf:
   838  7029 20ef44             	jsr hline
   839                          @rn:
   840  702c e60cd002e60e       	+INC32 d3
   841  7032 80a7               	bra @rl
   842                          @rd:
   843  7034 a311               	lda 17,s
   844  7036 0313               	ora 19,s
   845  7038 d06e               	bne @done
   846                          	; the outline needs the columns too (where it's steep, rows leave gaps)
   847  703a a301               	lda 1,s
   848  703c 8508               	sta d2
   849  703e a303               	lda 3,s
   850  7040 850a               	sta d2+2
   851  7042 1004               	bpl @cl
   852  7044 6408640a           	+CLR32 d2
   853                          @cl:
   854  7048 a309               	lda 9,s
   855  704a 8500               	sta d0
   856  704c a30b               	lda 11,s
   857  704e 8502               	sta d0+2
   858  7050 a0e401b738         	+LDD D_GW
   859  7055 a20800             	ldx #d2
   860  7058 20456f             	jsr pk_lim
   861  705b b04b               	bcs @done
   862  705d a5088504a50a8506   	+MOV32 d2,d1
   863  7065 d40ad408           	+PUSH32 d2
   864  7069 a00800             	ldy #8
   865  706c 20206f             	jsr pk_ld4
   866  706f 20cd70             	jsr bf_span			; -> D2, D4: the top and bottom
   867  7072 3026               	bmi @cn
   868  7074 a508850ca50a850e   	+MOV32 d2,d3
   869  707c a301               	lda 1,s
   870  707e 8508               	sta d2
   871  7080 a303               	lda 3,s
   872  7082 850a               	sta d2+2
   873  7084 a319               	lda 25,s
   874  7086 851c               	sta d7
   875  7088 a31b               	lda 27,s
   876  708a 851e               	sta d7+2
   877  708c 205a44             	jsr pset
   878  708f a510850ca512850e   	+MOV32 d4,d3
   879  7097 205a44             	jsr pset
   880                          @cn:
   881  709a 68850868850a       	+POP32 d2
   882  70a0 e608d002e60a       	+INC32 d2
   883  70a6 80a0               	bra @cl
   884                          @done:
   885  70a8 68850868850a       	+POP32 d2
   886  70ae 68850c68850e       	+POP32 d3
   887  70b4 688510688512       	+POP32 d4
   888  70ba 688514688516       	+POP32 d5
   889  70c0 68851868851a       	+POP32 d6
   890  70c6 68851c68851e       	+POP32 d7
   891  70cc 60                 	rts
   892                          
   893                          ; for row (or column) D1 of an ellipse with middle (A1) and half size (A2) that way,
   894                          ; and middle (A3) and half size (A4) the other way: the two ends of the span across it
   895                          ; -> D2, D4 (clamped to -1..32767). N set (D0 = -1) if it doesn't reach that row. keeps
   896                          ; D3, D5-D7, A1-A4
   897                          bf_span:
   898  70cd d42ed42c           	+PUSH32 a3			; the other middle
   899  70d1 200272             	jsr bf_ldi			; ((D1 - middle) / half) ^ 2
   900  70d4 a5248520a5268522   	+MOV32 a1,a0
   901  70dc 201b72             	jsr bf_arg
   902  70df a20500             	ldx #FP_SUB-FP_INIT
   903  70e2 205772             	jsr pk_fx
   904  70e5 a5288520a52a8522   	+MOV32 a2,a0
   905  70ed 201b72             	jsr bf_arg
   906  70f0 a20300             	ldx #FP_DIV-FP_INIT
   907  70f3 205772             	jsr pk_fx
   908  70f6 a9e0fc8520a91b00...	+LDI32 FPACC,a0
   909  7100 201b72             	jsr bf_arg
   910  7103 a20200             	ldx #FP_MUL-FP_INIT
   911  7106 205772             	jsr pk_fx
   912  7109 20e371             	jsr pk_stet
   913  710c a92100             	lda #X+1			; 1 - that
   914  710f a20000             	ldx #0
   915  7112 205a72             	jsr pk_fv
   916  7115 20ee71             	jsr pk_aret
   917  7118 a20500             	ldx #FP_SUB-FP_INIT
   918  711b 205772             	jsr pk_fx
   919  711e a21300             	ldx #FP_CLASS-FP_INIT
   920  7121 205772             	jsr pk_fx
   921  7124 e220               	+A8
   922  7126 afbffc1b           	lda FPCOND
   923  712a c220               	+A16
   924  712c 290200             	and #2
   925  712f d047               	bne @none			; negative: the ellipse doesn't reach this far
   926  7131 a92100             	lda #X+1			; sqrt * the other half: how far either side
   927  7134 a21200             	ldx #FP_FUNC-FP_INIT
   928  7137 205a72             	jsr pk_fv
   929  713a a5308520a5328522   	+MOV32 a4,a0
   930  7142 201b72             	jsr bf_arg
   931  7145 a20200             	ldx #FP_MUL-FP_INIT
   932  7148 205772             	jsr pk_fx
   933  714b 20e371             	jsr pk_stet
   934  714e a20500             	ldx #FP_SUB-FP_INIT		; other middle - that
   935  7151 208c71             	jsr pk_end
   936  7154 a5048508a506850a   	+MOV32 d1,d2
   937  715c a20400             	ldx #FP_ADD-FP_INIT		; other middle + that
   938  715f 208c71             	jsr pk_end
   939  7162 a5048510a5068512   	+MOV32 d1,d4
   940  716a 68852c68852e       	+POP32 a3
   941  7170 64006402           	+CLR32 d0
   942  7174 a90000             	lda #0
   943  7177 60                 	rts
   944                          @none:
   945  7178 68852c68852e       	+POP32 a3
   946  717e a9ffff8500a9ffff...	+LDI32 -1,d0
   947  7188 a9ffff             	lda #$ffff
   948  718b 60                 	rts
   949                          
   950                          ; (bf_span) FACC = the other middle (pushed by bf_span) op D_ET (X = op) -> D1
   951                          pk_end:
   952  718c da                 	phx
   953  718d a305               	lda 5,s
   954  718f 8520               	sta a0
   955  7191 a307               	lda 7,s
   956  7193 8522               	sta a0+2
   957  7195 a9e0fc852ca91b00...	+LDI32 FPACC,a3
   958  719f 204574             	jsr fcopy
   959  71a2 20ee71             	jsr pk_aret
   960  71a5 fa                 	plx
   961  71a6 205772             	jsr pk_fx
   962                          	; fall into bf_int
   963                          
   964                          ; FACC rounded -> D1, clamped to -1..32767 (off the screen either way)
   965                          bf_int:
   966  71a9 a92700             	lda #X+7
   967  71ac a21200             	ldx #FP_FUNC-FP_INIT
   968  71af 205a72             	jsr pk_fv
   969  71b2 a21400             	ldx #FP_ISAVEC-FP_INIT
   970  71b5 205772             	jsr pk_fx
   971  71b8 20de74             	jsr rdfpint
   972  71bb a502               	lda d0+2
   973  71bd 300e               	bmi @neg
   974  71bf 0500               	ora d0
   975  71c1 0506               	ora d1+2
   976  71c3 d013               	bne @big
   977  71c5 a504               	lda d1
   978  71c7 c90080             	cmp #32768
   979  71ca b00c               	bcs @big
   980  71cc 60                 	rts
   981                          @neg:
   982  71cd a9ffff8504a9ffff...	+LDI32 -1,d1
   983  71d7 60                 	rts
   984                          @big:
   985  71d8 a9ff7f8504a90000...	+LDI32 32767,d1
   986  71e2 60                 	rts
   987                          
   988                          ; D_ET(A6) = FACC; FARG = D_ET(A6)
   989                          pk_stet:
   990  71e3 a9c407             	lda #D_ET
   991  71e6 a22c00             	ldx #a3
   992  71e9 202e68             	jsr pk_lea
   993  71ec 8045               	bra bf_st
   994                          pk_aret:
   995  71ee a9c407             	lda #D_ET
   996  71f1 a22000             	ldx #a0
   997  71f4 202e68             	jsr pk_lea
   998  71f7 8022               	bra bf_arg
   999                          
  1000                          ; A = the sign of D1 as a word ($0000 or $ffff)
  1001                          pk_sgn:
  1002  71f9 a90000             	lda #0
  1003  71fc a606               	ldx d1+2
  1004  71fe 1001               	bpl @r
  1005  7200 3a                 	dec
  1006                          @r:
  1007  7201 60                 	rts
  1008                          
  1009                          ; D1 (32 bits, signed) -> FACC / FARG (D0 = its sign; keeps D1)
  1010                          bf_ldi:
  1011  7202 a92000             	lda #X
  1012  7205 8003               	bra pk_ild
  1013                          bf_argi:
  1014  7207 a96000             	lda #XA
  1015                          pk_ild:
  1016  720a 48                 	pha
  1017  720b 20f971             	jsr pk_sgn
  1018  720e 8500               	sta d0
  1019  7210 8502               	sta d0+2
  1020  7212 20c574             	jsr wrfpint
  1021  7215 68                 	pla
  1022  7216 a20700             	ldx #FP_ILOAD-FP_INIT
  1023  7219 803f               	bra pk_fv
  1024                          ; FARG = the float at A0
  1025                          bf_arg:
  1026  721b d42ed42c           	+PUSH32 a3
  1027  721f a9f0fc852ca91b00...	+LDI32 FPARG,a3
  1028  7229 204574             	jsr fcopy
  1029  722c 68852c68852e       	+POP32 a3
  1030  7232 60                 	rts
  1031                          ; the float at A3 = FACC
  1032                          bf_st:
  1033  7233 d422d420           	+PUSH32 a0
  1034  7237 a9e0fc8520a91b00...	+LDI32 FPACC,a0
  1035  7241 204574             	jsr fcopy
  1036  7244 688520688522       	+POP32 a0
  1037  724a 60                 	rts
  1038                          ; FACC = FACC / 2
  1039                          bf_half:
  1040  724b a96200             	lda #XA+2
  1041  724e a20000             	ldx #0
  1042  7251 205a72             	jsr pk_fv
  1043  7254 a20300             	ldx #FP_DIV-FP_INIT
  1044                          	; fall into pk_fx
  1045                          
  1046                          ; an FP command: A (8 bits) to FP_INIT+X; pk_fx sends X (FACC, 80 bit)
  1047                          pk_fx:
  1048  7257 a92000             	lda #X
  1049                          pk_fv:
  1050  725a e220               	+A8
  1051  725c 9f40fc1b           	sta FP_INIT,x
  1052  7260 c220               	+A16
  1053  7262 60                 	rts
  1054                          
  1055                          
  1056                          ; ---------------------------------------------------------------- DRAWTEXT, TEXTWIDTH
  1057                          
  1058                          ; A1 = the glyph in "font" of character A (not in the font: the box)
  1059                          pk_glyph:
  1060  7263 38                 	sec
  1061  7264 e92000             	sbc #32
  1062  7267 9005               	bcc @box
  1063  7269 c95f00             	cmp #95
  1064  726c 9003               	bcc @g
  1065                          @box:
  1066  726e a95f00             	lda #95
  1067                          @g:
  1068  7271 8524               	sta a1				; * 10
  1069  7273 0a                 	asl
  1070  7274 0a                 	asl
  1071  7275 6524               	adc a1
  1072  7277 0a                 	asl
  1073  7278 18                 	clc
  1074  7279 6900fa             	adc #font & $ffff
  1075  727c 8524               	sta a1
  1076  727e a91c00             	lda #(font >> 16) & $ffff
  1077  7281 690000             	adc #0
  1078  7284 8526               	sta a1+2
  1079  7286 60                 	rts
  1080                          
  1081                          ; a whole number (32 bits) to the long at D_xxx(A6), A = xxx
  1082                          pk_crd:
  1083  7287 48                 	pha
  1084  7288 204b80             	jsr evalint
  1085  728b 20f971             	jsr pk_sgn
  1086  728e c500               	cmp d0
  1087  7290 d010               	bne @fc
  1088  7292 c502               	cmp d0+2
  1089  7294 d00c               	bne @fc
  1090  7296 7a                 	ply
  1091  7297 a504               	lda d1
  1092  7299 9738               	sta [a6],y
  1093  729b c8                 	iny
  1094  729c c8                 	iny
  1095  729d a506               	lda d1+2
  1096  729f 9738               	sta [a6],y
  1097  72a1 60                 	rts
  1098                          @fc:
  1099  72a2 4c6581             	jmp fcerr
  1100                          
  1101                          ; D0 = the next character (peek): A = it, 8 bits
  1102                          pk_peek:
  1103  72a5 20b60f             	jsr peek
  1104  72a8 a500               	lda d0
  1105  72aa 29ff00             	and #$00ff
  1106  72ad 60                 	rts
  1107                          
  1108                          ; DRAWTEXT(x, y, text$ [, color]): text in BASIC's font (see "font" at the end), the top
  1109                          ; left corner of the first letter at (x, y), in GRCOLOR or the color given. Only the
  1110                          ; letters' pixels are drawn; anything off the screen is left out
  1111                          st_drawtext:
  1112  72ae f40000             	pea 0				; parentheses?
  1113  72b1 20a572             	jsr pk_peek
  1114  72b4 c92800             	cmp #'('
  1115  72b7 d00b               	bne @a
  1116  72b9 e634d002e636       	+INC32 a5
  1117  72bf a90100             	lda #1
  1118  72c2 8301               	sta 1,s
  1119                          @a:
  1120  72c4 a9c001             	lda #D_GARG
  1121  72c7 208772             	jsr pk_crd
  1122  72ca a92c00850020c70f   	+EXPECT ','
  1123  72d2 a9c401             	lda #D_GARG+4
  1124  72d5 208772             	jsr pk_crd
  1125  72d8 a92c00850020c70f   	+EXPECT ','
  1126  72e0 203a80             	jsr evalstr
  1127  72e3 a08600             	ldy #D_VA+6			; the text: pointer, then length (on top)
  1128  72e6 b738               	lda [a6],y
  1129  72e8 48                 	pha
  1130  72e9 a08400             	ldy #D_VA+4
  1131  72ec b738               	lda [a6],y
  1132  72ee 48                 	pha
  1133  72ef a08a00             	ldy #D_VA+10
  1134  72f2 b738               	lda [a6],y
  1135  72f4 48                 	pha
  1136  72f5 a08800             	ldy #D_VA+8
  1137  72f8 b738               	lda [a6],y
  1138  72fa 48                 	pha
  1139  72fb a90200             	lda #2
  1140  72fe a0e0019738         	+STD D_GCNT
  1141  7303 20a572             	jsr pk_peek
  1142  7306 c92c00             	cmp #','
  1143  7309 d014               	bne @nc
  1144  730b e634d002e636       	+INC32 a5
  1145  7311 a9c801             	lda #D_GARG+8
  1146  7314 208772             	jsr pk_crd
  1147  7317 a90300             	lda #3
  1148  731a a0e0019738         	+STD D_GCNT
  1149                          @nc:
  1150  731f a309               	lda 9,s
  1151  7321 f008               	beq @np
  1152  7323 a92900850020c70f   	+EXPECT ')'
  1153                          @np:
  1154  732b 202243             	jsr gsetup			; (not a graphics mode: Illegal function call)
  1155  732e a90200             	lda #2
  1156  7331 8500               	sta d0
  1157  7333 6402               	stz d0+2
  1158  7335 20e543             	jsr gcolor			; -> D7
  1159  7338 688510688512       	+POP32 d4			; characters
  1160  733e 68852868852a       	+POP32 a2
  1161  7344 68                 	pla
  1162  7345 a0c001b7388514c8...	+LDD32 D_GARG,d5		; x
  1163  7352 a0c401b7388518c8...	+LDD32 D_GARG+4,d6		; y
  1164                          @ch:
  1165  735f a5100512           	+TST32 d4
  1166  7363 f07f               	beq @r
  1167  7365 a510d002c612c610   	+DEC32 d4
  1168  736d a728               	lda [a2]
  1169  736f 29ff00             	and #$00ff
  1170  7372 e628d002e62a       	+INC32 a2
  1171  7378 206372             	jsr pk_glyph
  1172  737b a724               	lda [a1]			; its width
  1173  737d 29ff00             	and #$00ff
  1174  7380 48                 	pha
  1175  7381 e624d002e626       	+INC32 a1
  1176  7387 a518850ca51a850e   	+MOV32 d6,d3			; row by row
  1177  738f a90800             	lda #8
  1178  7392 8530               	sta a4
  1179                          @row:
  1180  7394 a724               	lda [a1]
  1181  7396 29ff00             	and #$00ff
  1182  7399 852c               	sta a3
  1183  739b e624d002e626       	+INC32 a1
  1184  73a1 a52c               	lda a3
  1185  73a3 f025               	beq @rn				; nothing on this row
  1186  73a5 a5148508a516850a   	+MOV32 d5,d2
  1187                          @col:
  1188  73ad a508               	lda d2
  1189  73af 38                 	sec
  1190  73b0 e514               	sbc d5
  1191  73b2 c301               	cmp 1,s
  1192  73b4 b014               	bcs @rn
  1193  73b6 062c               	asl a3				; bit 7 is the left pixel
  1194  73b8 a52c               	lda a3
  1195  73ba 890001             	bit #$0100
  1196  73bd f003               	beq @cn
  1197  73bf 205a44             	jsr pset
  1198                          @cn:
  1199  73c2 e608d002e60a       	+INC32 d2
  1200  73c8 80e3               	bra @col
  1201                          @rn:
  1202  73ca e60cd002e60e       	+INC32 d3
  1203  73d0 c630               	dec a4
  1204  73d2 10c0               	bpl @row
  1205  73d4 68                 	pla
  1206  73d5 38                 	sec				; on to the next letter, a pixel further
  1207  73d6 6514               	adc d5
  1208  73d8 8514               	sta d5
  1209  73da a516               	lda d5+2
  1210  73dc 690000             	adc #0
  1211  73df 8516               	sta d5+2
  1212  73e1 4c5f73             	jmp @ch
  1213                          @r:
  1214  73e4 60                 	rts
  1215                          
  1216                          ; TEXTWIDTH(text$): how many pixels wide DRAWTEXT draws it (the letters and the 1 pixel
  1217                          ; gaps between them; 0 for "")
  1218                          fn_textwidth:
  1219  73e5 20ce80             	jsr pstrarg
  1220  73e8 a08400b7388528c8...	+LDD32 D_VA+4,a2
  1221  73f5 a08800b7388510c8...	+LDD32 D_VA+8,d4
  1222  7402 64046406           	+CLR32 d1			; the width
  1223  7406 a5100512           	+TST32 d4
  1224  740a f032               	beq @r
  1225                          @l:
  1226  740c a728               	lda [a2]
  1227  740e 29ff00             	and #$00ff
  1228  7411 e628d002e62a       	+INC32 a2
  1229  7417 206372             	jsr pk_glyph
  1230  741a a724               	lda [a1]
  1231  741c 29ff00             	and #$00ff
  1232  741f 38                 	sec				; and the gap after it
  1233  7420 6504               	adc d1
  1234  7422 8504               	sta d1
  1235  7424 9002               	bcc @n
  1236  7426 e606               	inc d1+2
  1237                          @n:
  1238  7428 a510d002c612c610   	+DEC32 d4
  1239  7430 a5100512           	+TST32 d4
  1240  7434 d0d6               	bne @l
  1241  7436 a504d002c606c604   	+DEC32 d1			; (no gap after the last one)
  1242                          @r:
  1243  743e 64006402           	+CLR32 d0
  1244  7442 4ce280             	jmp setint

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
    29  7445 a00800             	ldy #8
    30  7448 b720               -	lda [a0],y
    31  744a 972c               	sta [a3],y
    32  744c 88                 	dey
    33  744d 88                 	dey
    34  744e 10f8               	bpl -
    35  7450 60                 	rts
    36                          
    37                          ; FPACC = the 10 bytes at D_VA+4 / at A0+4; and back. They keep the pseudo registers
    38                          nm_vain:
    39  7451 208574             	jsr nm_pva
    40                          nm_fin:
    41  7454 a00000             	ldy #0
    42  7457 bb                 -	tyx
    43  7458 b780               	lda [nm_p],y
    44  745a 9fe0fc1b           	sta FPACC,x
    45  745e c8                 	iny
    46  745f c8                 	iny
    47  7460 c00a00             	cpy #10
    48  7463 d0f2               	bne -
    49  7465 60                 	rts
    50                          nm_a0in:
    51  7466 209574             	jsr nm_pa0
    52  7469 80e9               	bra nm_fin
    53                          nm_vaout:
    54  746b 208574             	jsr nm_pva
    55  746e 8003               	bra nm_fout
    56                          nm_a0out:
    57  7470 209574             	jsr nm_pa0
    58                          nm_fout:
    59  7473 a00000             	ldy #0
    60  7476 bb                 -	tyx
    61  7477 bfe0fc1b           	lda FPACC,x
    62  747b 9780               	sta [nm_p],y
    63  747d c8                 	iny
    64  747e c8                 	iny
    65  747f c00a00             	cpy #10
    66  7482 d0f2               	bne -
    67  7484 60                 	rts
    68                          nm_pva:
    69  7485 18a5386984008580...	+LEAD D_VA+4,nm_p
    70  7494 60                 	rts
    71                          nm_pa0:
    72  7495 18                 	clc
    73  7496 a520               	lda a0
    74  7498 690400             	adc #4
    75  749b 8580               	sta nm_p
    76  749d a522               	lda a0+2
    77  749f 690000             	adc #0
    78  74a2 8582               	sta nm_p+2
    79  74a4 60                 	rts
    80                          
    81                          ; FP_CLASS on FACC -> A = FPCOND
    82                          nm_class:
    83  74a5 e220               	+A8
    84  74a7 a920               	lda #X
    85  74a9 8f53fc1b           	sta FP_CLASS
    86  74ad afbffc1b           	lda FPCOND
    87  74b1 c220               	+A16
    88  74b3 29ff00             	and #$00ff
    89  74b6 60                 	rts
    90                          
    91                          ; FACC after an operation: infinite -> Overflow, not a number -> Illegal function call
    92                          fcheck:
    93  74b7 20a574             	jsr nm_class
    94  74ba 892000             	bit #$20
    95  74bd d038               	bne nm_ov
    96  74bf 891000             	bit #$10
    97  74c2 d039               	bne nm_fc
    98  74c4 60                 	rts
    99                          
   100                          ; D0:D1 to FPINT (little endian). keeps all registers
   101                          wrfpint:
   102  74c5 a504               	lda d1
   103  74c7 8fd8fc1b           	sta FPINT
   104  74cb a506               	lda d1+2
   105  74cd 8fdafc1b           	sta FPINT+2
   106  74d1 a500               	lda d0
   107  74d3 8fdcfc1b           	sta FPINT+4
   108  74d7 a502               	lda d0+2
   109  74d9 8fdefc1b           	sta FPINT+6
   110  74dd 60                 	rts
   111                          
   112                          ; FPINT -> D0:D1
   113                          rdfpint:
   114  74de afd8fc1b           	lda FPINT
   115  74e2 8504               	sta d1
   116  74e4 afdafc1b           	lda FPINT+2
   117  74e8 8506               	sta d1+2
   118  74ea afdcfc1b           	lda FPINT+4
   119  74ee 8500               	sta d0
   120  74f0 afdefc1b           	lda FPINT+6
   121  74f4 8502               	sta d0+2
   122  74f6 60                 	rts
   123                          
   124                          nm_ov:
   125  74f7 a904004ce31c       	+ERROR E_OV
   126                          nm_fc:
   127  74fd a906004ce31c       	+ERROR E_FC
   128                          nm_tm:
   129  7503 a903004ce31c       	+ERROR E_TM
   130                          nm_om:
   131  7509 a901004ce31c       	+ERROR E_OM
   132                          nm_ls:
   133  750f a90c004ce31c       	+ERROR E_LS
   134                          
   135                          ; the value at A0 to an integer (floats are rounded), in place -> D0:D1. keeps A0-A2
   136                          toint:
   137  7515 a720               	lda [a0]
   138  7517 c90100             	cmp #T_INT
   139  751a d014               	bne @f
   140  751c a00400             	ldy #4				; D0:D1 = the 8 bytes at A0+4 (high long first)
   141  751f a20000             	ldx #0
   142  7522 b720               -	lda [a0],y
   143  7524 9500               	sta d0,x
   144  7526 c8                 	iny
   145  7527 c8                 	iny
   146  7528 e8                 	inx
   147  7529 e8                 	inx
   148  752a e00800             	cpx #8
   149  752d d0f3               	bne -
   150  752f 60                 	rts
   151                          @f:
   152  7530 c90200             	cmp #T_FLT
   153  7533 d0ce               	bne nm_tm
   154  7535 206674             	jsr nm_a0in
   155  7538 e220               	+A8
   156  753a a927               	lda #X+7			; round
   157  753c 8f52fc1b           	sta FP_FUNC
   158  7540 a920               	lda #X
   159  7542 8f54fc1b           	sta FP_ISAVEC
   160  7546 afbffc1b           	lda FPCOND
   161  754a c220               	+A16
   162  754c 292000             	and #$20
   163  754f d0a6               	bne nm_ov
   164  7551 20de74             	jsr rdfpint
   165  7554 a90100             	lda #T_INT
   166  7557 8720               	sta [a0]
   167  7559 a00400             	ldy #4
   168  755c a20000             	ldx #0
   169  755f b500               -	lda d0,x
   170  7561 9720               	sta [a0],y
   171  7563 c8                 	iny
   172  7564 c8                 	iny
   173  7565 e8                 	inx
   174  7566 e8                 	inx
   175  7567 e00800             	cpx #8
   176  756a d0f3               	bne -
   177  756c 60                 	rts
   178                          
   179                          ; the value at A0 to a float, in place. keeps A0-A2 (and all the others)
   180                          toflt:
   181  756d a720               	lda [a0]
   182  756f c90200             	cmp #T_FLT
   183  7572 f03b               	beq @r
   184  7574 c90100             	cmp #T_INT
   185  7577 d08a               	bne nm_tm
   186  7579 a00800             	ldy #8				; FPINT = the low long, then the high long
   187  757c b720               	lda [a0],y
   188  757e 8fd8fc1b           	sta FPINT
   189  7582 a00a00             	ldy #10
   190  7585 b720               	lda [a0],y
   191  7587 8fdafc1b           	sta FPINT+2
   192  758b a00400             	ldy #4
   193  758e b720               	lda [a0],y
   194  7590 8fdcfc1b           	sta FPINT+4
   195  7594 a00600             	ldy #6
   196  7597 b720               	lda [a0],y
   197  7599 8fdefc1b           	sta FPINT+6
   198  759d e220               	+A8
   199  759f a920               	lda #X
   200  75a1 8f47fc1b           	sta FP_ILOAD
   201  75a5 c220               	+A16
   202  75a7 a90200             	lda #T_FLT
   203  75aa 8720               	sta [a0]
   204  75ac 207074             	jsr nm_a0out
   205                          @r:
   206  75af 60                 	rts
   207                          
   208                          ; compare D0:D1 with D2:D3 (signed) -> D4 = 1 equal, 2 less, 4 greater
   209                          cmp64:
   210  75b0 a50a               	lda d2+2
   211  75b2 490080             	eor #$8000
   212  75b5 8598               	sta nm_s
   213  75b7 a502               	lda d0+2
   214  75b9 490080             	eor #$8000
   215  75bc c598               	cmp nm_s
   216  75be d012               	bne @ne
   217  75c0 a500               	lda d0
   218  75c2 c508               	cmp d2
   219  75c4 d00c               	bne @ne
   220  75c6 a506               	lda d1+2
   221  75c8 c50e               	cmp d3+2
   222  75ca d006               	bne @ne
   223  75cc a504               	lda d1
   224  75ce c50c               	cmp d3
   225  75d0 f00c               	beq nm_eq
   226                          @ne:
   227  75d2 9005               	bcc nm_lt
   228                          nm_gt:
   229  75d4 a90400             	lda #4
   230  75d7 8008               	bra nm_d4
   231                          nm_lt:
   232  75d9 a90200             	lda #2
   233  75dc 8003               	bra nm_d4
   234                          nm_eq:
   235  75de a90100             	lda #1
   236                          nm_d4:
   237  75e1 8510               	sta d4
   238  75e3 6412               	stz d4+2
   239  75e5 60                 	rts
   240                          
   241                          ; compare the strings VB and VA -> D4 = 1 equal, 2 less, 4 greater
   242                          strcmp:
   243  75e6 a09400b7388520c8...	+LDD32 D_VB+4,a0
   244  75f3 a09800b7388500c8...	+LDD32 D_VB+8,d0
   245  7600 a08400b7388524c8...	+LDD32 D_VA+4,a1
   246  760d a08800b7388504c8...	+LDD32 D_VA+8,d1
   247  761a a502c506d004a500...	+CMP32 d1,d0			; the shorter length (strings are at most 65535 long)
   248  7624 a600               	ldx d0
   249  7626 9002               	bcc @m
   250  7628 a604               	ldx d1
   251                          @m:
   252  762a a00000             	ldy #0
   253  762d e00000             	cpx #0
   254  7630 f010               	beq @len
   255                          @l:
   256  7632 e220               	+A8
   257  7634 b720               	lda [a0],y
   258  7636 d724               	cmp [a1],y
   259  7638 c220               	+A16
   260  763a 909d               	bcc nm_lt
   261  763c d096               	bne nm_gt
   262  763e c8                 	iny
   263  763f ca                 	dex
   264  7640 d0f0               	bne @l
   265                          @len:
   266  7642 a502c506d004a500...	+CMP32 d1,d0
   267  764c 908b               	bcc nm_lt
   268  764e d084               	bne nm_gt
   269  7650 808c               	bra nm_eq
   270                          
   271                          ; D0 = D0 * D1, the low 32 bits. keeps D1-D7
   272                          mul32lo:
   273  7652 207276             	jsr nm_mu
   274  7655 a5688500a56a8502   	+MOV32 rt_r,d0
   275  765d 60                 	rts
   276                          
   277                          ; D0:D1 = D0 * D1 (unsigned 32 x 32 -> 64). keeps D2-D7
   278                          umul32:
   279  765e 207276             	jsr nm_mu
   280  7661 a5688504a56a8506   	+MOV32 rt_r,d1
   281  7669 a56c8500a56e8502   	+MOV32 rt_r+4,d0
   282  7671 60                 	rts
   283                          
   284                          nm_mu:
   285  7672 a5008560a5028562   	+MOV32 d0,rt_x
   286  767a a5048564a5068566   	+MOV32 d1,rt_y
   287  7682 4cf600             	jmp rt_mulu32
   288                          
   289                          ; D0:D1 = D0:D1 * D2:D3 (the low 64 bits). keeps D2-D7
   290                          mul64:
   291  7685 a5048560a5068562   	+MOV32 d1,rt_x			; alo*blo, 64 bits
   292  768d a50c8564a50e8566   	+MOV32 d3,rt_y
   293  7695 20f600             	jsr rt_mulu32
   294  7698 a20600             	ldx #6
   295  769b b568               -	lda rt_r,x
   296  769d 9588               	sta nm_w,x
   297  769f ca                 	dex
   298  76a0 ca                 	dex
   299  76a1 10f8               	bpl -
   300  76a3 a5008560a5028562   	+MOV32 d0,rt_x			; + ahi*blo << 32
   301  76ab a50c8564a50e8566   	+MOV32 d3,rt_y
   302  76b3 20da76             	jsr nm_mad
   303  76b6 a5048560a5068562   	+MOV32 d1,rt_x			; + alo*bhi << 32
   304  76be a5088564a50a8566   	+MOV32 d2,rt_y
   305  76c6 20da76             	jsr nm_mad
   306  76c9 a5888504a58a8506   	+MOV32 nm_w,d1
   307  76d1 a58c8500a58e8502   	+MOV32 nm_w+4,d0
   308  76d9 60                 	rts
   309                          
   310                          nm_mad:
   311  76da 20f600             	jsr rt_mulu32
   312  76dd 18                 	clc
   313  76de a58c               	lda nm_w+4
   314  76e0 6568               	adc rt_r
   315  76e2 858c               	sta nm_w+4
   316  76e4 a58e               	lda nm_w+6
   317  76e6 656a               	adc rt_r+2
   318  76e8 858e               	sta nm_w+6
   319  76ea 60                 	rts
   320                          
   321                          ; the 64 bit number at direct page X (high long), X+4 (low long) = -itself
   322                          nm_neg64:
   323  76eb 38                 	sec
   324  76ec a90000             	lda #0
   325  76ef f504               	sbc 4,x
   326  76f1 9504               	sta 4,x
   327  76f3 a90000             	lda #0
   328  76f6 f506               	sbc 6,x
   329  76f8 9506               	sta 6,x
   330  76fa a90000             	lda #0
   331  76fd f500               	sbc 0,x
   332  76ff 9500               	sta 0,x
   333  7701 a90000             	lda #0
   334  7704 f502               	sbc 2,x
   335  7706 9502               	sta 2,x
   336  7708 60                 	rts
   337                          
   338                          ; D0:D1 / D2:D3 (signed, rounding toward zero) -> D0:D1 quotient, D2:D3 remainder (with
   339                          ; the sign of the dividend). keeps D4-D7
   340                          divs64:
   341  7709 a508               	lda d2
   342  770b 050a               	ora d2+2
   343  770d 050c               	ora d3
   344  770f 050e               	ora d3+2
   345  7711 d006               	bne @go
   346  7713 a905004ce31c       	+ERROR E_DZ
   347                          @go:
   348  7719 6498               	stz nm_s
   349  771b a502               	lda d0+2
   350  771d 100b               	bpl @p1
   351  771f a20000             	ldx #d0
   352  7722 20eb76             	jsr nm_neg64
   353  7725 a90300             	lda #3
   354  7728 8598               	sta nm_s
   355                          @p1:
   356  772a a50a               	lda d2+2
   357  772c 100d               	bpl @p2
   358  772e a20800             	ldx #d2
   359  7731 20eb76             	jsr nm_neg64
   360  7734 a598               	lda nm_s
   361  7736 490100             	eor #1
   362  7739 8598               	sta nm_s
   363                          @p2:
   364  773b 6488               	stz nm_w			; the remainder (little endian)
   365  773d 648a               	stz nm_w+2
   366  773f 648c               	stz nm_w+4
   367  7741 648e               	stz nm_w+6
   368  7743 a24000             	ldx #64
   369                          @l:
   370  7746 0604               	asl d1
   371  7748 2606               	rol d1+2
   372  774a 2600               	rol d0
   373  774c 2602               	rol d0+2
   374  774e 2688               	rol nm_w
   375  7750 268a               	rol nm_w+2
   376  7752 268c               	rol nm_w+4
   377  7754 268e               	rol nm_w+6
   378  7756 a58e               	lda nm_w+6
   379  7758 c50a               	cmp d2+2
   380  775a d010               	bne @c
   381  775c a58c               	lda nm_w+4
   382  775e c508               	cmp d2
   383  7760 d00a               	bne @c
   384  7762 a58a               	lda nm_w+2
   385  7764 c50e               	cmp d3+2
   386  7766 d004               	bne @c
   387  7768 a588               	lda nm_w
   388  776a c50c               	cmp d3
   389                          @c:
   390  776c 901b               	bcc @nx
   391  776e 38                 	sec
   392  776f a588               	lda nm_w
   393  7771 e50c               	sbc d3
   394  7773 8588               	sta nm_w
   395  7775 a58a               	lda nm_w+2
   396  7777 e50e               	sbc d3+2
   397  7779 858a               	sta nm_w+2
   398  777b a58c               	lda nm_w+4
   399  777d e508               	sbc d2
   400  777f 858c               	sta nm_w+4
   401  7781 a58e               	lda nm_w+6
   402  7783 e50a               	sbc d2+2
   403  7785 858e               	sta nm_w+6
   404  7787 e604               	inc d1				; a quotient bit (bit 0 is clear after the shift)
   405                          @nx:
   406  7789 ca                 	dex
   407  778a d0ba               	bne @l
   408  778c a588850ca58a850e   	+MOV32 nm_w,d3
   409  7794 a58c8508a58e850a   	+MOV32 nm_w+4,d2
   410  779c 4698               	lsr nm_s
   411  779e 9006               	bcc @q
   412  77a0 a20000             	ldx #d0
   413  77a3 20eb76             	jsr nm_neg64
   414                          @q:
   415  77a6 4698               	lsr nm_s
   416  77a8 9006               	bcc @r
   417  77aa a20800             	ldx #d2
   418  77ad 20eb76             	jsr nm_neg64
   419                          @r:
   420  77b0 60                 	rts
   421                          
   422                          ; D0:D1 as signed decimal text -> A0 (zero terminated, in D_NUMBUF). keeps D0-D7/A1-A6
   423                          itoa:
   424  77b1 a5008588a502858a   	+MOV32 d0,nm_w			; nm_w = |D0:D1| (high long first)
   425  77b9 a504858ca506858e   	+MOV32 d1,nm_w+4
   426  77c1 6498               	stz nm_s
   427  77c3 a502               	lda d0+2
   428  77c5 1008               	bpl @p
   429  77c7 e698               	inc nm_s
   430  77c9 a28800             	ldx #nm_w
   431  77cc 20eb76             	jsr nm_neg64
   432                          @p:
   433  77cf a02801             	ldy #D_NUMBUF+40
   434  77d2 a90000             	lda #0
   435                          @l:
   436  77d5 e220               	+A8
   437  77d7 9738               	sta [a6],y
   438  77d9 c220               	+A16
   439  77db a90000             	lda #0				; nm_w = nm_w / 10, A = the remainder
   440  77de a24000             	ldx #64
   441                          @d:
   442  77e1 068c               	asl nm_w+4
   443  77e3 268e               	rol nm_w+6
   444  77e5 2688               	rol nm_w
   445  77e7 268a               	rol nm_w+2
   446  77e9 2a                 	rol
   447  77ea c90a00             	cmp #10
   448  77ed 9005               	bcc @n
   449  77ef e90a00             	sbc #10
   450  77f2 e68c               	inc nm_w+4
   451                          @n:
   452  77f4 ca                 	dex
   453  77f5 d0ea               	bne @d
   454  77f7 093000             	ora #'0'
   455  77fa 88                 	dey
   456  77fb a688               	ldx nm_w
   457  77fd d0d6               	bne @l
   458  77ff a68a               	ldx nm_w+2
   459  7801 d0d2               	bne @l
   460  7803 a68c               	ldx nm_w+4
   461  7805 d0ce               	bne @l
   462  7807 a68e               	ldx nm_w+6
   463  7809 d0ca               	bne @l
   464  780b e220               	+A8
   465  780d 9738               	sta [a6],y
   466  780f c220               	+A16
   467  7811 a598               	lda nm_s
   468  7813 f00a               	beq nm_a0y
   469  7815 88                 	dey
   470  7816 a92d00             	lda #'-'
   471  7819 e220               	+A8
   472  781b 9738               	sta [a6],y
   473  781d c220               	+A16
   474                          ; A0 = A6 + Y
   475                          nm_a0y:
   476  781f 98                 	tya
   477  7820 18                 	clc
   478  7821 6538               	adc a6
   479  7823 8520               	sta a0
   480  7825 a53a               	lda a6+2
   481  7827 690000             	adc #0
   482  782a 8522               	sta a0+2
   483  782c 60                 	rts
   484                          
   485                          ; VA (a number) as text -> A0 (zero terminated), no spaces added
   486                          numtext:
   487  782d a08000b738         	+LDD D_VA
   488  7832 c90100             	cmp #T_INT
   489  7835 d01d               	bne @f
   490  7837 a08400b7388500c8...	+LDD32 D_VA+4,d0
   491  7844 a08800b7388504c8...	+LDD32 D_VA+8,d1
   492  7851 4cb177             	jmp itoa
   493                          @f:
   494  7854 205174             	jsr nm_vain
   495  7857 e220               	+A8
   496  7859 a932               	lda #X+18			; 18 significant digits
   497  785b 8f51fc1b           	sta FP_TOA
   498  785f a20000             	ldx #0
   499  7862 a00001             	ldy #D_NUMBUF
   500  7865 bfc0fc1b           -	lda FPASCII,x
   501  7869 9738               	sta [a6],y
   502  786b f00b               	beq @z
   503  786d e8                 	inx
   504  786e c8                 	iny
   505  786f e02000             	cpx #32
   506  7872 d0f1               	bne -
   507  7874 a900               	lda #0
   508  7876 9738               	sta [a6],y
   509                          @z:
   510  7878 c220               	+A16
   511  787a a00001             	ldy #D_NUMBUF
   512  787d 201f78             	jsr nm_a0y
   513  7880 a720               	lda [a0]			; -0 is 0
   514  7882 c92d30             	cmp #'-'+'0'*256
   515  7885 d010               	bne @r
   516  7887 a00200             	ldy #2
   517  788a b720               	lda [a0],y
   518  788c 29ff00             	and #$00ff
   519  788f d006               	bne @r
   520  7891 e620d002e622       	+INC32 a0
   521                          @r:
   522  7897 60                 	rts
   523                          
   524                          ; is the character in A (low byte) a hex digit? -> carry clear and A = its value if so
   525                          nm_hexa:
   526  7898 29ff00             	and #$00ff
   527  789b c96100             	cmp #'a'
   528  789e 9003               	bcc @u
   529  78a0 e92000             	sbc #$20
   530                          @u:
   531  78a3 38                 	sec
   532  78a4 e93000             	sbc #'0'
   533  78a7 9014               	bcc @no
   534  78a9 c90a00             	cmp #10
   535  78ac 900d               	bcc @ok
   536  78ae e90700             	sbc #7
   537  78b1 c90a00             	cmp #10
   538  78b4 9007               	bcc @no
   539  78b6 c91000             	cmp #16
   540  78b9 b001               	bcs @r
   541                          @ok:
   542  78bb 18                 	clc
   543                          @r:
   544  78bc 60                 	rts
   545                          @no:
   546  78bd 38                 	sec
   547  78be 60                 	rts
   548                          
   549                          ; is the character in A a digit? carry clear if so. keeps A
   550                          nm_dig:
   551  78bf c93000             	cmp #'0'
   552  78c2 9004               	bcc @no
   553  78c4 c93a00             	cmp #'9'+1
   554  78c7 60                 	rts
   555                          @no:
   556  78c8 38                 	sec
   557  78c9 60                 	rts
   558                          
   559                          ; is D0.B a hex digit? -> D0 = its value, carry clear if so
   560                          hexval:
   561  78ca a500               	lda d0
   562  78cc 209878             	jsr nm_hexa
   563  78cf b002               	bcs @r
   564  78d1 8500               	sta d0
   565                          @r:
   566  78d3 60                 	rts
   567                          
   568                          ; D0:D1 = D0:D1 << 1
   569                          nm_x2:
   570  78d4 0604               	asl d1
   571  78d6 2606               	rol d1+2
   572  78d8 2600               	rol d0
   573  78da 2602               	rol d0+2
   574  78dc 60                 	rts
   575                          
   576                          ; hex digits at A0 -> D0:D1, D2 = how many. Overflow if more than 16
   577                          hexnum:
   578  78dd 64006402           	+CLR32 d0
   579  78e1 64046406           	+CLR32 d1
   580  78e5 6408640a           	+CLR32 d2
   581                          @l:
   582  78e9 a720               	lda [a0]
   583  78eb 209878             	jsr nm_hexa
   584  78ee b024               	bcs @e
   585  78f0 850c               	sta d3
   586  78f2 640e               	stz d3+2
   587  78f4 e620d002e622       	+INC32 a0
   588  78fa e608               	inc d2
   589  78fc a508               	lda d2
   590  78fe c91100             	cmp #17
   591  7901 b012               	bcs @ov
   592  7903 a20400             	ldx #4
   593  7906 20d478             -	jsr nm_x2
   594  7909 ca                 	dex
   595  790a d0fa               	bne -
   596  790c a504               	lda d1
   597  790e 050c               	ora d3
   598  7910 8504               	sta d1
   599  7912 80d5               	bra @l
   600                          @e:
   601  7914 60                 	rts
   602                          @ov:
   603  7915 4cf774             	jmp nm_ov
   604                          
   605                          ; a number at A0 -> VA, A0 after it. N set (D0 = -1) if there isn't one. Forms: 123 (an
   606                          ; integer), 1.5 or 1E10 (a float), &HFF or 0FFh (hex, 64 bits)
   607                          parsenum:
   608  7918 a720               	lda [a0]
   609  791a 29ff00             	and #$00ff
   610  791d c92600             	cmp #'&'
   611  7920 d02b               	bne @h
   612  7922 a00100             	ldy #1
   613  7925 b720               	lda [a0],y
   614  7927 29ff00             	and #$00ff
   615  792a c94800             	cmp #'H'
   616  792d f005               	beq @amp
   617  792f c96800             	cmp #'h'
   618  7932 d016               	bne @fl
   619                          @amp:
   620  7934 18a5206902008520...	+ADDI32 2,a0
   621  7943 20dd78             	jsr hexnum
   622  7946 a508               	lda d2
   623  7948 d02d               	bne @int
   624                          @fl:
   625  794a 828001             	brl @fail
   626                          @h:
   627  794d a00000             	ldy #0				; hex with an h at the end? (it has to start with a digit)
   628                          @hl:
   629  7950 b720               	lda [a0],y
   630  7952 209878             	jsr nm_hexa
   631  7955 b003               	bcs @he
   632  7957 c8                 	iny
   633  7958 80f6               	bra @hl
   634                          @he:
   635  795a c00000             	cpy #0
   636  795d f023               	beq @dec
   637  795f b720               	lda [a0],y
   638  7961 29ff00             	and #$00ff
   639  7964 c94800             	cmp #'H'
   640  7967 f005               	beq @hx
   641  7969 c96800             	cmp #'h'
   642  796c d014               	bne @dec
   643                          @hx:
   644  796e 20dd78             	jsr hexnum
   645  7971 e620d002e622       	+INC32 a0			; the h
   646                          @int:
   647  7977 20e280             	jsr setint
   648  797a a90000             	lda #0
   649  797d 8500               	sta d0
   650  797f 8502               	sta d0+2
   651  7981 60                 	rts
   652                          @dec:
   653  7982 a00000             	ldy #0				; Y: length so far
   654  7985 a20000             	ldx #0				; digits
   655  7988 649a               	stz nm_f			; float?
   656                          @d1:
   657  798a b720               	lda [a0],y
   658  798c 29ff00             	and #$00ff
   659  798f 20bf78             	jsr nm_dig
   660  7992 b004               	bcs @pt
   661  7994 c8                 	iny
   662  7995 e8                 	inx
   663  7996 80f2               	bra @d1
   664                          @pt:
   665  7998 c92e00             	cmp #'.'
   666  799b d011               	bne @ex
   667  799d e69a               	inc nm_f
   668  799f c8                 	iny
   669                          @d2:
   670  79a0 b720               	lda [a0],y
   671  79a2 29ff00             	and #$00ff
   672  79a5 20bf78             	jsr nm_dig
   673  79a8 b004               	bcs @ex
   674  79aa c8                 	iny
   675  79ab e8                 	inx
   676  79ac 80f2               	bra @d2
   677                          @ex:
   678  79ae 869c               	stx nm_n
   679  79b0 8a                 	txa
   680  79b1 f03b               	beq @chk			; no digits: fails below
   681  79b3 b720               	lda [a0],y
   682  79b5 29ff00             	and #$00ff
   683  79b8 c94500             	cmp #'E'
   684  79bb f005               	beq @e1
   685  79bd c96500             	cmp #'e'
   686  79c0 d02c               	bne @chk
   687                          @e1:
   688  79c2 bb                 	tyx				; in case it isn't an exponent
   689  79c3 c8                 	iny
   690  79c4 b720               	lda [a0],y
   691  79c6 29ff00             	and #$00ff
   692  79c9 c92b00             	cmp #'+'
   693  79cc f005               	beq @e2
   694  79ce c92d00             	cmp #'-'
   695  79d1 d001               	bne @e3
   696                          @e2:
   697  79d3 c8                 	iny
   698                          @e3:
   699  79d4 b720               	lda [a0],y
   700  79d6 29ff00             	and #$00ff
   701  79d9 20bf78             	jsr nm_dig
   702  79dc 9003               	bcc @e4
   703  79de 9b                 	txy				; not an exponent after all
   704  79df 800d               	bra @chk
   705                          @e4:
   706  79e1 e69a               	inc nm_f
   707                          @e5:
   708  79e3 c8                 	iny
   709  79e4 b720               	lda [a0],y
   710  79e6 29ff00             	and #$00ff
   711  79e9 20bf78             	jsr nm_dig
   712  79ec 90f5               	bcc @e5
   713                          @chk:
   714  79ee 849e               	sty nm_len			; nm_st = the start, A0 after the number
   715  79f0 a52085a0a52285a2   	+MOV32 a0,nm_st
   716  79f8 98                 	tya
   717  79f9 18                 	clc
   718  79fa 6520               	adc a0
   719  79fc 8520               	sta a0
   720  79fe a522               	lda a0+2
   721  7a00 690000             	adc #0
   722  7a03 8522               	sta a0+2
   723  7a05 a59c               	lda nm_n
   724  7a07 d003               	bne @nz
   725  7a09 4ccd7a             	jmp @fail
   726                          @nz:
   727  7a0c a59a               	lda nm_f
   728  7a0e d075               	bne @flt
   729  7a10 a59c               	lda nm_n
   730  7a12 c91400             	cmp #20
   731  7a15 b06e               	bcs @flt
   732                          	; an integer of up to 19 digits (too big for 64 bits signed: a float)
   733  7a17 64006402           	+CLR32 d0
   734  7a1b 64046406           	+CLR32 d1
   735  7a1f a00000             	ldy #0
   736                          @il:
   737  7a22 c49e               	cpy nm_len
   738  7a24 f058               	beq @ichk
   739  7a26 20d478             	jsr nm_x2			; *2
   740  7a29 a5008590a5028592   	+MOV32 d0,nm_t
   741  7a31 a5048594a5068596   	+MOV32 d1,nm_t+4
   742  7a39 20d478             	jsr nm_x2			; *8
   743  7a3c 20d478             	jsr nm_x2
   744  7a3f b7a0               	lda [nm_st],y			; + the digit
   745  7a41 29ff00             	and #$00ff
   746  7a44 38                 	sec
   747  7a45 e93000             	sbc #'0'
   748  7a48 18                 	clc
   749  7a49 6504               	adc d1
   750  7a4b 8504               	sta d1
   751  7a4d a506               	lda d1+2
   752  7a4f 690000             	adc #0
   753  7a52 8506               	sta d1+2
   754  7a54 a500               	lda d0
   755  7a56 690000             	adc #0
   756  7a59 8500               	sta d0
   757  7a5b a502               	lda d0+2
   758  7a5d 690000             	adc #0
   759  7a60 8502               	sta d0+2
   760  7a62 18                 	clc				; + *2
   761  7a63 a504               	lda d1
   762  7a65 6594               	adc nm_t+4
   763  7a67 8504               	sta d1
   764  7a69 a506               	lda d1+2
   765  7a6b 6596               	adc nm_t+6
   766  7a6d 8506               	sta d1+2
   767  7a6f a500               	lda d0
   768  7a71 6590               	adc nm_t
   769  7a73 8500               	sta d0
   770  7a75 a502               	lda d0+2
   771  7a77 6592               	adc nm_t+2
   772  7a79 8502               	sta d0+2
   773  7a7b c8                 	iny
   774  7a7c 80a4               	bra @il
   775                          @ichk:
   776  7a7e a502               	lda d0+2
   777  7a80 3003               	bmi @flt
   778  7a82 4c7779             	jmp @int
   779                          @flt:
   780                          	; the driver reads it
   781  7a85 a59e               	lda nm_len
   782  7a87 c92000             	cmp #32
   783  7a8a b041               	bcs @fail
   784  7a8c a00000             	ldy #0
   785  7a8f e220               	+A8
   786  7a91 c49e               -	cpy nm_len
   787  7a93 f00a               	beq +
   788  7a95 b7a0               	lda [nm_st],y
   789  7a97 bb                 	tyx
   790  7a98 9fc0fc1b           	sta FPASCII,x
   791  7a9c c8                 	iny
   792  7a9d 80f2               	bra -
   793  7a9f bb                 +	tyx
   794  7aa0 a900               	lda #0
   795  7aa2 9fc0fc1b           	sta FPASCII,x
   796  7aa6 a920               	lda #X
   797  7aa8 8f50fc1b           	sta FP_FROMA
   798  7aac afbffc1b           	lda FPCOND
   799  7ab0 c220               	+A16
   800  7ab2 294000             	and #$40
   801  7ab5 d016               	bne @fail
   802  7ab7 20b774             	jsr fcheck
   803  7aba 206b74             	jsr nm_vaout
   804  7abd a90200             	lda #T_FLT
   805  7ac0 a080009738         	+STD D_VA
   806  7ac5 a90000             	lda #0
   807  7ac8 8500               	sta d0
   808  7aca 8502               	sta d0+2
   809  7acc 60                 	rts
   810                          @fail:
   811  7acd a9ffff             	lda #$ffff
   812  7ad0 8500               	sta d0
   813  7ad2 8502               	sta d0+2
   814  7ad4 60                 	rts
   815                          
   816                          ; text at A0, length D0, to a number in VA. D0 = 0 if it was all a number (spaces around
   817                          ; it are fine), 1 if a number had other text after it, -1 if there was no number (VA = 0)
   818                          strnum:
   819  7ad5 a502               	lda d0+2
   820  7ad7 d007               	bne @63
   821  7ad9 a500               	lda d0
   822  7adb c94000             	cmp #64
   823  7ade 9003               	bcc @c
   824                          @63:
   825  7ae0 a93f00             	lda #63
   826                          @c:
   827  7ae3 aa                 	tax
   828  7ae4 18a5386940018524...	+LEAD D_SCRATCH,a1
   829  7af3 a00000             	ldy #0
   830  7af6 e220               	+A8
   831  7af8 e00000             	cpx #0
   832  7afb f008               	beq @z
   833  7afd b720               -	lda [a0],y
   834  7aff 9724               	sta [a1],y
   835  7b01 c8                 	iny
   836  7b02 ca                 	dex
   837  7b03 d0f8               	bne -
   838                          @z:
   839  7b05 a900               	lda #0
   840  7b07 9724               	sta [a1],y
   841  7b09 c220               	+A16
   842  7b0b a5248520a5268522   	+MOV32 a1,a0
   843  7b13 20b610             	jsr peeka0
   844  7b16 641c641e           	+CLR32 d7			; negative
   845  7b1a a500               	lda d0
   846  7b1c 29ff00             	and #$00ff
   847  7b1f c92d00             	cmp #'-'
   848  7b22 d004               	bne @pl
   849  7b24 e61c               	inc d7
   850  7b26 8005               	bra @sg
   851                          @pl:
   852  7b28 c92b00             	cmp #'+'
   853  7b2b d006               	bne @n
   854                          @sg:
   855  7b2d e620d002e622       	+INC32 a0
   856                          @n:
   857  7b33 a720               	lda [a0]
   858  7b35 29ff00             	and #$00ff
   859  7b38 c92e00             	cmp #'.'
   860  7b3b f00a               	beq @p
   861  7b3d c92600             	cmp #'&'
   862  7b40 f005               	beq @p
   863  7b42 20bf78             	jsr nm_dig
   864  7b45 b02a               	bcs @none
   865                          @p:
   866  7b47 201879             	jsr parsenum			; (keeps D7)
   867  7b4a a502               	lda d0+2
   868  7b4c 3023               	bmi @none
   869  7b4e a51c               	lda d7
   870  7b50 f00d               	beq @e
   871  7b52 d422d420           	+PUSH32 a0
   872  7b56 20d73d             	jsr negva
   873  7b59 688520688522       	+POP32 a0
   874                          @e:
   875  7b5f 20b610             	jsr peeka0
   876  7b62 a500               	lda d0
   877  7b64 29ff00             	and #$00ff
   878  7b67 f003               	beq @s
   879  7b69 a90100             	lda #1
   880                          @s:
   881  7b6c 6402               	stz d0+2
   882  7b6e 8500               	sta d0
   883  7b70 60                 	rts
   884                          @none:
   885  7b71 64006402           	+CLR32 d0
   886  7b75 64046406           	+CLR32 d1
   887  7b79 20e280             	jsr setint
   888  7b7c a9ffff             	lda #$ffff
   889  7b7f 8500               	sta d0
   890  7b81 8502               	sta d0+2
   891  7b83 60                 	rts
   892                          
   893                          ; ---------------------------------------------------------------- strings
   894                          
   895                          ; D1 = (D0 + 1) and -2
   896                          nm_even:
   897  7b84 18                 	clc
   898  7b85 a500               	lda d0
   899  7b87 690100             	adc #1
   900  7b8a 29feff             	and #$fffe
   901  7b8d 8504               	sta d1
   902  7b8f a502               	lda d0+2
   903  7b91 690000             	adc #0
   904  7b94 8506               	sta d1+2
   905  7b96 60                 	rts
   906                          
   907                          ; room for D0 bytes of temporary string -> A0. keeps D0
   908                          talloc:
   909  7b97 20847b             	jsr nm_even
   910  7b9a a02000b7388520c8...	+LDD32 D_TMPPTR,a0
   911  7ba7 38a520e5048520a5...	+SUB32 d1,a0
   912  7bb4 a01e00             	ldy #D_STRTOP+2
   913  7bb7 a522               	lda a0+2
   914  7bb9 d738               	cmp [a6],y
   915  7bbb d007               	bne @c
   916  7bbd a01c00             	ldy #D_STRTOP
   917  7bc0 a520               	lda a0
   918  7bc2 d738               	cmp [a6],y
   919                          @c:
   920  7bc4 b003               	bcs @ok
   921  7bc6 4c0975             	jmp nm_om
   922                          @ok:
   923  7bc9 a02000a5209738c8...	+STD32 a0,D_TMPPTR
   924  7bd6 60                 	rts
   925                          
   926                          ; copy D0 bytes from A0 to A1 (A0 and A1 end after them, D0 = 0)
   927                          copyb:
   928  7bd7 a500               	lda d0
   929  7bd9 0502               	ora d0+2
   930  7bdb f03f               	beq @r
   931  7bdd a00000             	ldy #0
   932  7be0 a600               	ldx d0				; X: the count mod 65536, D0+2: the 64K rounds left
   933  7be2 d002               	bne @l
   934  7be4 c602               	dec d0+2
   935                          @l:
   936  7be6 e220               	+A8
   937  7be8 b720               	lda [a0],y
   938  7bea 9724               	sta [a1],y
   939  7bec c220               	+A16
   940  7bee c8                 	iny
   941  7bef d004               	bne @n
   942  7bf1 e622               	inc a0+2
   943  7bf3 e626               	inc a1+2
   944                          @n:
   945  7bf5 ca                 	dex
   946  7bf6 d0ee               	bne @l
   947  7bf8 a502               	lda d0+2
   948  7bfa f004               	beq @d
   949  7bfc c602               	dec d0+2
   950  7bfe 80e6               	bra @l
   951                          @d:
   952  7c00 6400               	stz d0
   953  7c02 98                 	tya
   954  7c03 18                 	clc
   955  7c04 6520               	adc a0
   956  7c06 8520               	sta a0
   957  7c08 a522               	lda a0+2
   958  7c0a 690000             	adc #0
   959  7c0d 8522               	sta a0+2
   960  7c0f 98                 	tya
   961  7c10 18                 	clc
   962  7c11 6524               	adc a1
   963  7c13 8524               	sta a1
   964  7c15 a526               	lda a1+2
   965  7c17 690000             	adc #0
   966  7c1a 8526               	sta a1+2
   967                          @r:
   968  7c1c 60                 	rts
   969                          
   970                          ; VA = a new temporary string of D0 bytes -> A0 = where to put them. keeps D0
   971                          mkstr:
   972  7c1d a502               	lda d0+2
   973  7c1f d026               	bne nm_lsj
   974  7c21 20977b             	jsr talloc
   975                          nm_setstr:
   976  7c24 a90300             	lda #T_STR
   977  7c27 a080009738         	+STD D_VA
   978  7c2c a08400a5209738c8...	+STD32 a0,D_VA+4
   979  7c39 a08800a5009738c8...	+STD32 d0,D_VA+8
   980  7c46 60                 	rts
   981                          nm_lsj:
   982  7c47 4c0f75             	jmp nm_ls
   983                          
   984                          ; VA = VB + VA (strings)
   985                          concat:
   986  7c4a a09800b7388500c8...	+LDD32 D_VB+8,d0
   987  7c57 a08800             	ldy #D_VA+8
   988  7c5a 18                 	clc
   989  7c5b a500               	lda d0
   990  7c5d 7738               	adc [a6],y
   991  7c5f 8500               	sta d0
   992  7c61 c8                 	iny
   993  7c62 c8                 	iny
   994  7c63 a502               	lda d0+2
   995  7c65 7738               	adc [a6],y
   996  7c67 8502               	sta d0+2
   997  7c69 d0dc               	bne nm_lsj
   998  7c6b 20977b             	jsr talloc
   999  7c6e a5208524a5228526   	+MOV32 a0,a1
  1000  7c76 d422d420           	+PUSH32 a0
  1001  7c7a d402d400           	+PUSH32 d0
  1002  7c7e a09400b7388520c8...	+LDD32 D_VB+4,a0
  1003  7c8b a09800b7388500c8...	+LDD32 D_VB+8,d0
  1004  7c98 20d77b             	jsr copyb
  1005  7c9b a08400b7388520c8...	+LDD32 D_VA+4,a0
  1006  7ca8 a08800b7388500c8...	+LDD32 D_VA+8,d0
  1007  7cb5 20d77b             	jsr copyb
  1008  7cb8 688500688502       	+POP32 d0
  1009  7cbe 688520688522       	+POP32 a0
  1010  7cc4 825dff             	brl nm_setstr
  1011                          
  1012                          ; nm_sz = the size of a heap block holding as many characters as the long at direct
  1013                          ; page X (BLKSIZE: ((n + 1) and -2) + 8)
  1014                          nm_bsz:
  1015  7cc7 18                 	clc
  1016  7cc8 b500               	lda 0,x
  1017  7cca 690900             	adc #9
  1018  7ccd 29feff             	and #$fffe
  1019  7cd0 85ac               	sta nm_sz
  1020  7cd2 b502               	lda 2,x
  1021  7cd4 690000             	adc #0
  1022  7cd7 85ae               	sta nm_sz+2
  1023  7cd9 60                 	rts
  1024                          
  1025                          ; D1 = BLKSIZE(D0)
  1026                          nm_blksz:
  1027  7cda a20000             	ldx #d0
  1028  7cdd 20c77c             	jsr nm_bsz
  1029  7ce0 a5ac8504a5ae8506   	+MOV32 nm_sz,d1
  1030  7ce8 60                 	rts
  1031                          
  1032                          ; A0 = STRTOP, A2 = A0 + D1: carry set if A2 <= TMPPTR (it fits)
  1033                          nm_fit:
  1034  7ce9 a01c00b7388520c8...	+LDD32 D_STRTOP,a0
  1035  7cf6 18                 	clc
  1036  7cf7 a520               	lda a0
  1037  7cf9 6504               	adc d1
  1038  7cfb 8528               	sta a2
  1039  7cfd a522               	lda a0+2
  1040  7cff 6506               	adc d1+2
  1041  7d01 852a               	sta a2+2
  1042  7d03 a02200             	ldy #D_TMPPTR+2
  1043  7d06 b738               	lda [a6],y
  1044  7d08 c52a               	cmp a2+2
  1045  7d0a d007               	bne @r
  1046  7d0c a02000             	ldy #D_TMPPTR
  1047  7d0f b738               	lda [a6],y
  1048  7d11 c528               	cmp a2
  1049                          @r:
  1050  7d13 60                 	rts
  1051                          
  1052                          ; store the string VA in the descriptor at A1 (a string variable)
  1053                          strassign:
  1054  7d14 a08800b7388500c8...	+LDD32 D_VA+8,d0
  1055  7d21 a500               	lda d0
  1056  7d23 0502               	ora d0+2
  1057  7d25 d018               	bne @ne
  1058  7d27 201c7e             	jsr freestr			; empty
  1059  7d2a a90000             	lda #0
  1060  7d2d 8724               	sta [a1]
  1061  7d2f a00200             	ldy #2
  1062  7d32 9724               	sta [a1],y
  1063  7d34 a00400             	ldy #4
  1064  7d37 9724               	sta [a1],y
  1065  7d39 a00600             	ldy #6
  1066  7d3c 9724               	sta [a1],y
  1067  7d3e 60                 	rts
  1068                          @ne:
  1069  7d3f 20da7c             	jsr nm_blksz
  1070  7d42 20e97c             	jsr nm_fit
  1071  7d45 b045               	bcs @ok
  1072  7d47 d402d400           	+PUSH32 d0
  1073  7d4b d406d404           	+PUSH32 d1
  1074  7d4f d426d424           	+PUSH32 a1
  1075  7d53 18a5386984008540...	+LEAD D_VA+4,t0			; the source can move too
  1076  7d62 a04400a5409738c8...	+STD32 t0,D_GCROOT
  1077  7d6f 20b67e             	jsr gc
  1078  7d72 688524688526       	+POP32 a1
  1079  7d78 688504688506       	+POP32 d1
  1080  7d7e 688500688502       	+POP32 d0
  1081  7d84 20e97c             	jsr nm_fit
  1082  7d87 b003               	bcs @ok
  1083  7d89 4c0975             	jmp nm_om
  1084                          @ok:
  1085  7d8c a01c00a5289738c8...	+STD32 a2,D_STRTOP
  1086  7d99 a524               	lda a1				; owner
  1087  7d9b 8720               	sta [a0]
  1088  7d9d a00200             	ldy #2
  1089  7da0 a526               	lda a1+2
  1090  7da2 9720               	sta [a0],y
  1091  7da4 a00400             	ldy #4				; length
  1092  7da7 a500               	lda d0
  1093  7da9 9720               	sta [a0],y
  1094  7dab a00600             	ldy #6
  1095  7dae a502               	lda d0+2
  1096  7db0 9720               	sta [a0],y
  1097  7db2 18a5206908008520...	+ADDI32 8,a0
  1098  7dc1 a520852ca522852e   	+MOV32 a0,a3			; the characters
  1099  7dc9 d402d400           	+PUSH32 d0
  1100  7dcd d426d424           	+PUSH32 a1
  1101  7dd1 d42ed42c           	+PUSH32 a3
  1102  7dd5 a5208524a5228526   	+MOV32 a0,a1
  1103  7ddd a08400b7388520c8...	+LDD32 D_VA+4,a0
  1104  7dea 20d77b             	jsr copyb
  1105  7ded 68852c68852e       	+POP32 a3
  1106  7df3 688524688526       	+POP32 a1
  1107  7df9 688500688502       	+POP32 d0
  1108  7dff 201c7e             	jsr freestr
  1109  7e02 a52c               	lda a3
  1110  7e04 8724               	sta [a1]
  1111  7e06 a00200             	ldy #2
  1112  7e09 a52e               	lda a3+2
  1113  7e0b 9724               	sta [a1],y
  1114  7e0d a00400             	ldy #4
  1115  7e10 a500               	lda d0
  1116  7e12 9724               	sta [a1],y
  1117  7e14 a00600             	ldy #6
  1118  7e17 a502               	lda d0+2
  1119  7e19 9724               	sta [a1],y
  1120                          nm_rts:
  1121  7e1b 60                 	rts
  1122                          
  1123                          ; the descriptor at A1 lets go of its heap block. keeps D0/A1/A3
  1124                          freestr:
  1125  7e1c a724               	lda [a1]
  1126  7e1e 8508               	sta d2
  1127  7e20 a00200             	ldy #2
  1128  7e23 b724               	lda [a1],y
  1129  7e25 850a               	sta d2+2
  1130  7e27 0508               	ora d2
  1131  7e29 f0f0               	beq nm_rts
  1132  7e2b a508               	lda d2				; only a heap block can be let go of (a parameter can
  1133  7e2d 4a                 	lsr				; point at program text or a temporary string)
  1134  7e2e b0eb               	bcs nm_rts
  1135  7e30 a01800b7388540c8...	+LDD32 D_STRBOT,t0
  1136  7e3d a50ac542d004a508...	+CMP32 t0,d2
  1137  7e47 906c               	bcc @r
  1138  7e49 a01c00b7388540c8...	+LDD32 D_STRTOP,t0
  1139  7e56 a50ac542d004a508...	+CMP32 t0,d2
  1140  7e60 b053               	bcs @r
  1141  7e62 38                 	sec
  1142  7e63 a508               	lda d2
  1143  7e65 e90800             	sbc #8
  1144  7e68 8528               	sta a2
  1145  7e6a a50a               	lda d2+2
  1146  7e6c e90000             	sbc #0
  1147  7e6f 852a               	sta a2+2
  1148  7e71 a728               	lda [a2]			; the block's owner must be A1
  1149  7e73 c524               	cmp a1
  1150  7e75 d03e               	bne @r
  1151  7e77 a00200             	ldy #2
  1152  7e7a b728               	lda [a2],y
  1153  7e7c c526               	cmp a1+2
  1154  7e7e d035               	bne @r
  1155  7e80 a90000             	lda #0
  1156  7e83 8728               	sta [a2]
  1157  7e85 9728               	sta [a2],y
  1158  7e87 a00400             	ldy #4				; its length
  1159  7e8a b728               	lda [a2],y
  1160  7e8c 8540               	sta t0
  1161  7e8e a00600             	ldy #6
  1162  7e91 b728               	lda [a2],y
  1163  7e93 8542               	sta t0+2
  1164  7e95 a24000             	ldx #t0
  1165  7e98 20c77c             	jsr nm_bsz
  1166  7e9b a5ac8504a5ae8506   	+MOV32 nm_sz,d1
  1167  7ea3 a02400             	ldy #D_GARBAGE
  1168  7ea6 18                 	clc
  1169  7ea7 b738               	lda [a6],y
  1170  7ea9 6504               	adc d1
  1171  7eab 9738               	sta [a6],y
  1172  7ead c8                 	iny
  1173  7eae c8                 	iny
  1174  7eaf b738               	lda [a6],y
  1175  7eb1 6506               	adc d1+2
  1176  7eb3 9738               	sta [a6],y
  1177                          @r:
  1178  7eb5 60                 	rts
  1179                          
  1180                          ; garbage collection: slide the live strings in the heap down over the dead ones. A live
  1181                          ; block's owner still points at it. D_GCROOT, if set, is one more string pointer to update.
  1182                          ; keeps all the pseudo registers
  1183                          gc:
  1184  7eb6 a05c07b7388580c8...	+LDD32 D_GCFLOOR,nm_p		; in an FN/PROC call: only what the call made
  1185  7ec3 a5800582           	+TST32 nm_p
  1186  7ec7 d00d               	bne @fl
  1187  7ec9 a01800b7388580c8...	+LDD32 D_STRBOT,nm_p
  1188                          @fl:
  1189  7ed6 a5808584a5828586   	+MOV32 nm_p,nm_q		; nm_p: from, nm_q: to
  1190  7ede a01c00b73885a4c8...	+LDD32 D_STRTOP,nm_top
  1191  7eeb a04400b73885b4c8...	+LDD32 D_GCROOT,nm_root
  1192                          @l:
  1193  7ef8 a582c5a6d004a580...	+CMP32 nm_top,nm_p
  1194  7f02 9042               	bcc @go
  1195  7f04 a01c00a5849738c8...	+STD32 nm_q,D_STRTOP
  1196  7f11 a02400a900009738...	+CLRD32 D_GARBAGE
  1197  7f1d a04400a900009738...	+CLRD32 D_GCROOT
  1198  7f29 60                 	rts
  1199                          @same:
  1200  7f2a 18a58465ac8584a5...	+ADD32 nm_sz,nm_q
  1201                          @dead:
  1202  7f37 18a58065ac8580a5...	+ADD32 nm_sz,nm_p
  1203  7f44 80b2               	bra @l
  1204                          @go:
  1205  7f46 a00400             	ldy #4				; the length
  1206  7f49 b780               	lda [nm_p],y
  1207  7f4b 85a8               	sta nm_bl
  1208  7f4d c8                 	iny
  1209  7f4e c8                 	iny
  1210  7f4f b780               	lda [nm_p],y
  1211  7f51 85aa               	sta nm_bl+2
  1212  7f53 a2a800             	ldx #nm_bl
  1213  7f56 20c77c             	jsr nm_bsz
  1214  7f59 a780               	lda [nm_p]			; owner
  1215  7f5b 85b0               	sta nm_own
  1216  7f5d a00200             	ldy #2
  1217  7f60 b780               	lda [nm_p],y
  1218  7f62 85b2               	sta nm_own+2
  1219  7f64 05b0               	ora nm_own
  1220  7f66 f0cf               	beq @dead
  1221  7f68 18                 	clc				; nm_e = from + 8
  1222  7f69 a580               	lda nm_p
  1223  7f6b 690800             	adc #8
  1224  7f6e 85bc               	sta nm_e
  1225  7f70 a582               	lda nm_p+2
  1226  7f72 690000             	adc #0
  1227  7f75 85be               	sta nm_e+2
  1228  7f77 a7b0               	lda [nm_own]
  1229  7f79 c5bc               	cmp nm_e
  1230  7f7b d0ba               	bne @dead
  1231  7f7d b7b0               	lda [nm_own],y
  1232  7f7f c5be               	cmp nm_e+2
  1233  7f81 d0b4               	bne @dead
  1234  7f83 18                 	clc				; the owner points at the new place
  1235  7f84 a584               	lda nm_q
  1236  7f86 690800             	adc #8
  1237  7f89 87b0               	sta [nm_own]
  1238  7f8b a586               	lda nm_q+2
  1239  7f8d 690000             	adc #0
  1240  7f90 97b0               	sta [nm_own],y
  1241  7f92 a5b4               	lda nm_root
  1242  7f94 05b6               	ora nm_root+2
  1243  7f96 f04c               	beq @mv
  1244  7f98 a7b4               	lda [nm_root]			; root pointer
  1245  7f9a 85b8               	sta nm_r
  1246  7f9c b7b4               	lda [nm_root],y
  1247  7f9e 85ba               	sta nm_r+2
  1248  7fa0 a5bac5bed004a5b8...	+CMP32 nm_e,nm_r
  1249  7faa 9038               	bcc @mv
  1250  7fac 18a5bc65a885bca5...	+ADD32 nm_bl,nm_e
  1251  7fb9 a5bac5bed004a5b8...	+CMP32 nm_e,nm_r
  1252  7fc3 f002               	beq @rt
  1253  7fc5 b01d               	bcs @mv
  1254                          @rt:
  1255  7fc7 18                 	clc
  1256  7fc8 a5b8               	lda nm_r
  1257  7fca 6584               	adc nm_q
  1258  7fcc 85b8               	sta nm_r
  1259  7fce a5ba               	lda nm_r+2
  1260  7fd0 6586               	adc nm_q+2
  1261  7fd2 85ba               	sta nm_r+2
  1262  7fd4 38                 	sec
  1263  7fd5 a5b8               	lda nm_r
  1264  7fd7 e580               	sbc nm_p
  1265  7fd9 87b4               	sta [nm_root]
  1266  7fdb a00200             	ldy #2
  1267  7fde a5ba               	lda nm_r+2
  1268  7fe0 e582               	sbc nm_p+2
  1269  7fe2 97b4               	sta [nm_root],y
  1270                          @mv:
  1271  7fe4 a586c582d004a584...	+CMP32 nm_p,nm_q
  1272  7fee d003               	bne @cp
  1273  7ff0 4c2a7f             	jmp @same
  1274                          @cp:
  1275  7ff3 a5ae               	lda nm_sz+2			; X = words to move
  1276  7ff5 4a                 	lsr
  1277  7ff6 a5ac               	lda nm_sz
  1278  7ff8 6a                 	ror
  1279  7ff9 aa                 	tax
  1280  7ffa a00000             	ldy #0
  1281                          @c:
  1282  7ffd b780               	lda [nm_p],y
  1283  7fff 9784               	sta [nm_q],y
  1284  8001 c8                 	iny
  1285  8002 c8                 	iny
  1286  8003 d004               	bne @cn
  1287  8005 e682               	inc nm_p+2
  1288  8007 e686               	inc nm_q+2
  1289                          @cn:
  1290  8009 ca                 	dex
  1291  800a d0f1               	bne @c
  1292  800c 98                 	tya
  1293  800d 18                 	clc
  1294  800e 6580               	adc nm_p
  1295  8010 8580               	sta nm_p
  1296  8012 a582               	lda nm_p+2
  1297  8014 690000             	adc #0
  1298  8017 8582               	sta nm_p+2
  1299  8019 98                 	tya
  1300  801a 18                 	clc
  1301  801b 6584               	adc nm_q
  1302  801d 8584               	sta nm_q
  1303  801f a586               	lda nm_q+2
  1304  8021 690000             	adc #0
  1305  8024 8586               	sta nm_q+2
  1306  8026 82cffe             	brl @l
  1307                          
  1308                          ; ---------------------------------------------------------------- evaluation helpers
  1309                          
  1310                          evalnum:
  1311  8029 20153c             	jsr eval
  1312  802c a08000b738         	+LDD D_VA
  1313  8031 c90300             	cmp #T_STR
  1314  8034 f001               	beq @tm
  1315  8036 60                 	rts
  1316                          @tm:
  1317  8037 4c0375             	jmp nm_tm
  1318                          
  1319                          evalstr:
  1320  803a 20153c             	jsr eval
  1321  803d a08000b738         	+LDD D_VA
  1322  8042 c90300             	cmp #T_STR
  1323  8045 d001               	bne @tm
  1324  8047 60                 	rts
  1325                          @tm:
  1326  8048 4c0375             	jmp nm_tm
  1327                          
  1328                          ; -> D0:D1
  1329                          evalint:
  1330  804b 202980             	jsr evalnum
  1331  804e 18a5386980008520...	+LEAD D_VA,a0
  1332  805d 4c1575             	jmp toint
  1333                          
  1334                          ; a 24 bit address -> D1
  1335                          evaladdr:
  1336  8060 204b80             	jsr evalint
  1337  8063 a506               	lda d1+2
  1338  8065 c90001             	cmp #$0100
  1339  8068 800c               	bra nm_chk
  1340                          
  1341                          ; 0-255 -> D1
  1342                          evalbyte:
  1343  806a 204b80             	jsr evalint
  1344  806d a506               	lda d1+2
  1345  806f d00e               	bne nm_fcj
  1346  8071 a504               	lda d1
  1347  8073 c90001             	cmp #256
  1348                          nm_chk:					; carry clear and D0 = 0, or Illegal function call
  1349  8076 b007               	bcs nm_fcj
  1350  8078 a500               	lda d0
  1351  807a 0502               	ora d0+2
  1352  807c d001               	bne nm_fcj
  1353  807e 60                 	rts
  1354                          nm_fcj:
  1355  807f 4cfd74             	jmp nm_fc
  1356                          
  1357                          ; a condition -> D0 = 0 if false (Z set if so)
  1358                          evaltruth:
  1359  8082 202980             	jsr evalnum
  1360  8085 a08000b738         	+LDD D_VA
  1361  808a c90100             	cmp #T_INT
  1362  808d d021               	bne @f
  1363  808f a08400b7388500c8...	+LDD32 D_VA+4,d0
  1364  809c a08800             	ldy #D_VA+8
  1365  809f b738               	lda [a6],y
  1366  80a1 0500               	ora d0
  1367  80a3 8500               	sta d0
  1368  80a5 c8                 	iny
  1369  80a6 c8                 	iny
  1370  80a7 b738               	lda [a6],y
  1371  80a9 0502               	ora d0+2
  1372  80ab 8502               	sta d0+2
  1373  80ad 0500               	ora d0
  1374  80af 60                 	rts
  1375                          @f:
  1376  80b0 205174             	jsr nm_vain
  1377  80b3 20a574             	jsr nm_class
  1378  80b6 290100             	and #1
  1379  80b9 490100             	eor #1
  1380  80bc 6402               	stz d0+2
  1381  80be 8500               	sta d0
  1382  80c0 60                 	rts
  1383                          
  1384                          ; ( number ) -> VA
  1385                          pnum:
  1386  80c1 a92800850020c70f   	+EXPECT '('
  1387  80c9 202980             	jsr evalnum
  1388  80cc 800b               	bra nm_close
  1389                          
  1390                          ; ( string ) -> VA
  1391                          pstrarg:
  1392  80ce a92800850020c70f   	+EXPECT '('
  1393  80d6 203a80             	jsr evalstr
  1394                          nm_close:
  1395  80d9 a92900850020c70f   	+EXPECT ')'
  1396  80e1 60                 	rts
  1397                          
  1398                          ; VA = the integer D0:D1
  1399                          setint:
  1400  80e2 a90100             	lda #T_INT
  1401  80e5 a080009738         	+STD D_VA
  1402  80ea a08400             	ldy #D_VA+4
  1403  80ed a20000             	ldx #0
  1404  80f0 b500               -	lda d0,x
  1405  80f2 9738               	sta [a6],y
  1406  80f4 c8                 	iny
  1407  80f5 c8                 	iny
  1408  80f6 e8                 	inx
  1409  80f7 e8                 	inx
  1410  80f8 e00800             	cpx #8
  1411  80fb d0f3               	bne -
  1412  80fd 60                 	rts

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
    16  80fe 20c180             	jsr pnum
    17  8101 206b81             	jsr fu_vaflt
    18  8104 a08400             	ldy #D_VA+4
    19                          ; the float at D_Y(A6) -> FACC (fu_yarg: -> FARG). changes A, X, Y, t0
    20                          fu_yacc:
    21  8107 a20000             	ldx #0
    22                          fu_yfp:
    23  810a a90500             	lda #5
    24  810d 8540               	sta t0
    25  810f b738               -	lda [a6],y
    26  8111 9fe0fc1b           	sta FPACC,x
    27  8115 c8                 	iny
    28  8116 c8                 	iny
    29  8117 e8                 	inx
    30  8118 e8                 	inx
    31  8119 c640               	dec t0
    32  811b d0f2               	bne -
    33  811d 60                 	rts
    34                          fu_yarg:
    35  811e a21000             	ldx #FPARG-FPACC
    36  8121 80e7               	bra fu_yfp
    37                          
    38                          ; FACC -> the float at D_Y(A6). changes A, X, Y
    39                          fu_accy:
    40  8123 a20000             	ldx #0
    41  8126 bfe0fc1b           -	lda FPACC,x
    42  812a 9738               	sta [a6],y
    43  812c c8                 	iny
    44  812d c8                 	iny
    45  812e e8                 	inx
    46  812f e8                 	inx
    47  8130 e00a00             	cpx #10
    48  8133 d0f1               	bne -
    49  8135 60                 	rts
    50                          
    51                          ; FP command: write A (8 bits) to the switch at IO+X -> A = FPCOND (16 bits, Z if 0)
    52                          fu_class:
    53  8136 a92000             	lda #X
    54  8139 a25300             	ldx #FP_CLASS-IO
    55                          fu_fp:
    56  813c e220               	+A8
    57  813e 9f00fc1b           	sta IO,x
    58  8142 c220               	+A16
    59  8144 afbffc1b           	lda FPCOND
    60  8148 29ff00             	and #$00ff
    61  814b 60                 	rts
    62                          
    63                          fu_positive:
    64  814c 203681             	jsr fu_class
    65  814f 290300             	and #3
    66  8152 d011               	bne fcerr
    67  8154 60                 	rts
    68                          
    69                          ; A = the byte limit check: D0:D1 must be 0-255 (fu_u8) or 0-65535 (fu_u16)
    70                          fu_u8:
    71  8155 a504               	lda d1
    72  8157 c90001             	cmp #256
    73  815a b009               	bcs fcerr
    74                          fu_u16:
    75  815c a500               	lda d0
    76  815e 0502               	ora d0+2
    77  8160 0506               	ora d1+2
    78  8162 d001               	bne fcerr
    79  8164 60                 	rts
    80                          
    81                          fcerr:
    82  8165 a906004ce31c       	+ERROR E_FC
    83                          
    84                          ; VA to a float / an integer (-> D0:D1), in place
    85                          fu_vaflt:
    86  816b 18a5386980008520...	+LEAD D_VA,a0
    87  817a 4c6d75             	jmp toflt
    88                          fu_vaint:
    89  817d 18a5386980008520...	+LEAD D_VA,a0
    90  818c 4c1575             	jmp toint
    91                          
    92                          ; VA (a string) -> A0 = its text, D0 = its length
    93                          fu_vastr:
    94  818f a08400b7388520c8...	+LDD32 D_VA+4,a0
    95  819c a08800b7388500c8...	+LDD32 D_VA+8,d0
    96  81a9 60                 	rts
    97                          
    98                          ; Z set if the next character at A5 (after spaces) is A. fu_take also takes it
    99                          fu_isnext:
   100  81aa 48                 	pha
   101  81ab 20b60f             	jsr peek
   102  81ae 68                 	pla
   103  81af 4500               	eor d0
   104  81b1 29ff00             	and #$00ff
   105  81b4 60                 	rts
   106                          fu_take:
   107  81b5 20aa81             	jsr fu_isnext
   108  81b8 d009               	bne +
   109  81ba e634d002e636       	+INC32 a5
   110  81c0 a90000             	lda #0
   111  81c3 60                 +	rts
   112                          
   113                          ; VA = an integer: fu_setsx: A (signed 16 bits); fu_set32s: D1 (signed 32 bits);
   114                          ; fu_setb: A.b; fu_setw: A.w; fu_setd1: D1 (unsigned); fu_zero: 0
   115                          fu_setsx:
   116  81c4 8504               	sta d1
   117  81c6 0a                 	asl
   118  81c7 a90000             	lda #0
   119  81ca 9001               	bcc +
   120  81cc 3a                 	dec
   121  81cd 8506               +	sta d1+2
   122  81cf 801a               	bra fu_setd0a
   123                          fu_set32s:
   124  81d1 a506               	lda d1+2
   125  81d3 0a                 	asl
   126  81d4 a90000             	lda #0
   127  81d7 9012               	bcc fu_setd0a
   128  81d9 3a                 	dec
   129  81da 800f               	bra fu_setd0a
   130                          fu_zero:
   131  81dc a90000             	lda #0
   132  81df 8003               	bra fu_setw
   133                          fu_setb:
   134  81e1 29ff00             	and #$00ff
   135                          fu_setw:
   136  81e4 8504               	sta d1
   137  81e6 6406               	stz d1+2
   138                          fu_setd1:
   139  81e8 a90000             	lda #0
   140                          fu_setd0a:
   141  81eb 8500               	sta d0
   142  81ed 8502               	sta d0+2
   143  81ef 4ce280             	jmp setint
   144                          
   145                          fn_sgn:
   146  81f2 20c180             	jsr pnum
   147  81f5 a08000b738         	+LDD D_VA
   148  81fa c90100             	cmp #T_INT
   149  81fd d01a               	bne @f
   150  81ff a08600             	ldy #D_VA+6
   151  8202 b738               	lda [a6],y			; the top word
   152  8204 302c               	bmi @neg
   153  8206 a08400             	ldy #D_VA+4
   154  8209 1738               	ora [a6],y
   155  820b a08800             	ldy #D_VA+8
   156  820e 1738               	ora [a6],y
   157  8210 a08a00             	ldy #D_VA+10
   158  8213 1738               	ora [a6],y
   159  8215 f0ad               	beq fu_setsx
   160  8217 800f               	bra @one
   161                          @f:
   162  8219 a08400             	ldy #D_VA+4
   163  821c 200781             	jsr fu_yacc
   164  821f 203681             	jsr fu_class
   165  8222 4a                 	lsr
   166  8223 b008               	bcs @zero
   167  8225 4a                 	lsr
   168  8226 b00a               	bcs @neg
   169                          @one:
   170  8228 a90100             	lda #1
   171  822b 8097               	bra fu_setsx
   172                          @zero:
   173  822d a90000             	lda #0
   174  8230 8092               	bra fu_setsx
   175                          @neg:
   176  8232 a9ffff             	lda #$ffff
   177  8235 808d               	bra fu_setsx
   178                          
   179                          ; INT(number or string): the largest integer not above it. A string that isn't a number is 0
   180                          ; (fn_round: A = the FP_FUNC command instead of D6)
   181                          fn_int:
   182  8237 a92400             	lda #X+4			; floor
   183                          fn_round:
   184  823a 48                 	pha
   185  823b 20d488             	jsr pnum0
   186  823e a08000b738         	+LDD D_VA
   187  8243 c90300             	cmp #T_STR
   188  8246 d00f               	bne @n
   189  8248 208f81             	jsr fu_vastr
   190  824b 20d57a             	jsr strnum
   191  824e a5000502           	+TST32 d0
   192  8252 f003               	beq @n
   193  8254 68                 	pla
   194  8255 8085               	bra fu_zero
   195                          @n:
   196  8257 a08000b738         	+LDD D_VA
   197  825c c90100             	cmp #T_INT
   198  825f f021               	beq @r
   199  8261 a08400             	ldy #D_VA+4
   200  8264 200781             	jsr fu_yacc
   201  8267 68                 	pla
   202  8268 a25200             	ldx #FP_FUNC-IO
   203  826b 203c81             	jsr fu_fp
   204  826e a92000             	lda #X
   205  8271 a25400             	ldx #FP_ISAVEC-IO
   206  8274 203c81             	jsr fu_fp
   207  8277 292000             	and #$20
   208  827a d008               	bne @ov
   209  827c 20de74             	jsr rdfpint
   210  827f 4ce280             	jmp setint
   211                          @r:
   212  8282 68                 	pla
   213  8283 60                 	rts
   214                          @ov:
   215  8284 a904004ce31c       	+ERROR E_OV
   216                          
   217                          fn_fix:
   218  828a a92600             	lda #X+6			; toward zero
   219  828d 80ab               	bra fn_round
   220                          fn_cint:
   221  828f a92700             	lda #X+7			; nearest
   222  8292 80a6               	bra fn_round
   223                          
   224                          fn_abs:
   225  8294 20c180             	jsr pnum
   226  8297 a08000b738         	+LDD D_VA
   227  829c c90100             	cmp #T_INT
   228  829f d00a               	bne @f
   229  82a1 a08600             	ldy #D_VA+6
   230  82a4 b738               	lda [a6],y
   231  82a6 100d               	bpl @r
   232  82a8 4cd73d             	jmp negva
   233                          @f:
   234  82ab a08c00             	ldy #D_VA+12			; the sign and exponent word
   235  82ae b738               	lda [a6],y
   236  82b0 29ff7f             	and #$7fff
   237  82b3 9738               	sta [a6],y
   238                          @r:
   239  82b5 60                 	rts
   240                          
   241                          fn_sqr:
   242  82b6 20fe80             	jsr pflt
   243  82b9 203681             	jsr fu_class
   244  82bc 290200             	and #2
   245  82bf f003               	beq +
   246  82c1 4c6581             	jmp fcerr
   247  82c4 a92100             +	lda #X+1
   248  82c7 805f               	bra fu_fpfunc
   249                          
   250                          fn_log:
   251  82c9 20fe80             	jsr pflt
   252  82cc 204c81             	+POSITIVE
   253  82cf a92000             	lda #X
   254  82d2 a24600             	ldx #FP_LN-IO
   255  82d5 8054               	bra fu_fpres
   256                          
   257                          fn_log10:
   258  82d7 20fe80             	jsr pflt
   259  82da 204c81             	+POSITIVE
   260  82dd a92000             	lda #X+0
   261  82e0 8046               	bra fu_fpfunc
   262                          
   263                          fn_exp:
   264  82e2 a92000             	lda #X
   265  82e5 a24900             	ldx #FP_EXP-IO
   266  82e8 8035               	bra fu_pfx
   267                          fn_sin:
   268  82ea a92000             	lda #X
   269  82ed a24a00             	ldx #FP_SIN-IO
   270  82f0 802d               	bra fu_pfx
   271                          fn_cos:
   272  82f2 a92000             	lda #X
   273  82f5 a24b00             	ldx #FP_COS-IO
   274  82f8 8025               	bra fu_pfx
   275                          fn_tan:
   276  82fa a92000             	lda #X
   277  82fd a24c00             	ldx #FP_TAN-IO
   278  8300 801d               	bra fu_pfx
   279                          fn_atn:
   280  8302 a92000             	lda #X
   281  8305 a24d00             	ldx #FP_ATN-IO
   282  8308 8015               	bra fu_pfx
   283                          fn_asn:
   284  830a a92800             	lda #X+8
   285  830d 800d               	bra fu_pffunc
   286                          fn_acs:
   287  830f a92900             	lda #X+9
   288  8312 8008               	bra fu_pffunc
   289                          
   290                          fn_pi:
   291  8314 a93000             	lda #X+16
   292  8317 a24000             	ldx #FP_INIT-IO
   293  831a 800f               	bra fu_fpres
   294                          
   295                          ; ( number ) to FACC, then the FP command A at IO+X, then fresult (fu_pffunc: an FP_FUNC)
   296                          fu_pffunc:
   297  831c a25200             	ldx #FP_FUNC-IO
   298                          fu_pfx:
   299  831f 48                 	pha
   300  8320 da                 	phx
   301  8321 20fe80             	jsr pflt
   302  8324 fa                 	plx
   303  8325 68                 	pla
   304  8326 8003               	bra fu_fpres
   305                          fu_fpfunc:
   306  8328 a25200             	ldx #FP_FUNC-IO
   307                          fu_fpres:
   308  832b 203c81             	jsr fu_fp
   309                          ; FACC -> VA, after checking it
   310                          fresult:
   311  832e 20b774             	jsr fcheck
   312  8331 a08400             	ldy #D_VA+4
   313  8334 202381             	jsr fu_accy
   314  8337 a90200             	lda #T_FLT
   315  833a a080009738         	+STD D_VA
   316  833f 60                 	rts
   317                          
   318                          ; D0:D1 = 8 random bytes
   319                          fu_rnd8:
   320  8340 a20700             	ldx #7
   321  8343 e220               	+A8
   322  8345 8f21fc1b           -	sta IO_RANDBYTE			; makes a new random byte
   323  8349 af21fc1b           	lda IO_RANDBYTE
   324  834d 9500               	sta d0,x
   325  834f ca                 	dex
   326  8350 10f3               	bpl -
   327  8352 c220               	+A16
   328  8354 60                 	rts
   329                          
   330                          ; RND or RND(x): a random number from 0 up to (not including) 1
   331                          fn_rnd:
   332  8355 a92800             	lda #'('
   333  8358 20aa81             	jsr fu_isnext
   334  835b d003               	bne @g
   335  835d 20c180             	jsr pnum
   336                          @g:
   337  8360 204083             	jsr fu_rnd8
   338  8363 a502               	lda d0+2
   339  8365 29ff3f             	and #$3fff			; 62 bits
   340  8368 8502               	sta d0+2
   341  836a 20c574             	jsr wrfpint
   342  836d a92000             	lda #X
   343  8370 a24700             	ldx #FP_ILOAD-IO
   344  8373 203c81             	jsr fu_fp
   345  8376 a900008500a90040...	+LDI32 $40000000,d0		; 2^62
   346  8380 64046406           	+CLR32 d1
   347  8384 20c574             	jsr wrfpint
   348  8387 a96000             	lda #XA
   349  838a a24700             	ldx #FP_ILOAD-IO
   350  838d 203c81             	jsr fu_fp
   351  8390 a92000             	lda #X
   352  8393 a24300             	ldx #FP_DIV-IO
   353  8396 8093               	bra fu_fpres
   354                          
   355                          ; ---------------------------------------------------------------- time
   356                          
   357                          ; TIMEGET: read the clock. TIME$ and the TIME... variables all describe that moment
   358                          st_timeget:
   359  8398 e220               	+A8
   360  839a 8fb2fc1b           	sta IO_CLOCK_UPDATE
   361  839e c220               	+A16
   362  83a0 60                 	rts
   363                          
   364                          ; ---------------------------------------------------------------- SLEEP, BEEP
   365                          
   366                          ; SLEEP ms: wait ms milliseconds (0 to 2^32 - 1), by the clock; Ctrl-Z stops it. It waits
   367                          ; up to 30000 ms at a time (beepnow counts within a minute). t4 = the ms left (32 bits),
   368                          ; t5 = this time's, t2 = when it began
   369                          st_sleep:
   370  83a1 204b80             	jsr evalint
   371  83a4 a5000502           	+TST32 d0
   372  83a8 d04c               	bne @fc
   373  83aa a504               	lda d1
   374  83ac 8550               	sta t4
   375  83ae a506               	lda d1+2
   376  83b0 8552               	sta t4+2
   377                          @chunk:
   378  83b2 a550               	lda t4
   379  83b4 0552               	ora t4+2
   380  83b6 d001               	bne +
   381  83b8 60                 	rts
   382  83b9 a552               +	lda t4+2			; this time's: up to 30000
   383  83bb d007               	bne @big
   384  83bd a550               	lda t4
   385  83bf c93175             	cmp #30001
   386  83c2 9003               	bcc @small
   387                          @big:
   388  83c4 a93075             	lda #30000
   389                          @small:
   390  83c7 8554               	sta t5
   391  83c9 a550               	lda t4
   392  83cb 38                 	sec
   393  83cc e554               	sbc t5
   394  83ce 8550               	sta t4
   395  83d0 a552               	lda t4+2
   396  83d2 e90000             	sbc #0
   397  83d5 8552               	sta t4+2
   398  83d7 20a285             	jsr beepnow
   399  83da 8548               	sta t2
   400                          @w:
   401  83dc 209419             	jsr brkkey			; Ctrl-Z?
   402  83df f003               	beq @nb
   403  83e1 4c9721             	jmp do_break
   404                          @nb:
   405  83e4 20a285             	jsr beepnow
   406  83e7 38                 	sec
   407  83e8 e548               	sbc t2
   408  83ea b004               	bcs +
   409  83ec 18                 	clc
   410  83ed 6960ea             	adc #60000			; (past a minute)
   411  83f0 c554               +	cmp t5
   412  83f2 90e8               	bcc @w
   413  83f4 80bc               	bra @chunk
   414                          @fc:
   415  83f6 4cfd74             	jmp nm_fc
   416                          
   417                          
   418                          ; BEEP frequency, ms [, volume [, pan]]: a sine wave of 1-7000 Hz for 0-30000 ms, at a
   419                          ; volume of 0-65535 (default $B000) and a pan of -32768 (left) to 32767 (right; default
   420                          ; 0, the middle), on voice 31 (docs/audio.md), then silence. It waits (Ctrl-Z stops it). One cycle of the sine plays over and over:
   421                          ; the longest of the tables (64 samples ... 4) that the rate (frequency x samples, up to
   422                          ; 28000 a second) allows. t4 = the frequency, t5 = the time, t4+2 = the volume, t5+2 =
   423                          ; the pan, t6 = the table, t7 = its samples, t3 = the rate, t2 = when it started
   424                          st_beep:
   425  83f9 204b80             	jsr evalint
   426  83fc a5000502           	+TST32 d0
   427  8400 d02f               	bne @fc1
   428  8402 a506               	lda d1+2
   429  8404 d02b               	bne @fc1
   430  8406 a504               	lda d1
   431  8408 f027               	beq @fc1
   432  840a c9591b             	cmp #7001
   433  840d b022               	bcs @fc1
   434  840f 8550               	sta t4
   435  8411 a92c00850020c70f   	+EXPECT ','
   436  8419 204b80             	jsr evalint
   437  841c a5000502           	+TST32 d0
   438  8420 d00f               	bne @fc1
   439  8422 a506               	lda d1+2
   440  8424 d00b               	bne @fc1
   441  8426 a504               	lda d1
   442  8428 c93175             	cmp #30001
   443  842b b004               	bcs @fc1
   444  842d 8554               	sta t5
   445  842f 8003               	bra +
   446                          @fc1:
   447  8431 4cfd74             	jmp nm_fc
   448  8434 a900b0             +	lda #$b000			; (the volume and the pan, if they aren't given)
   449  8437 8552               	sta t4+2
   450  8439 6456               	stz t5+2
   451  843b 20b60f             	jsr peek
   452  843e c92c00             	cmp #','
   453  8441 d050               	bne @args
   454  8443 e634d002e636       	+INC32 a5
   455  8449 204b80             	jsr evalint			; the volume: 0-65535
   456  844c a5000502           	+TST32 d0
   457  8450 d0df               	bne @fc1
   458  8452 a506               	lda d1+2
   459  8454 d0db               	bne @fc1
   460  8456 a504               	lda d1
   461  8458 8552               	sta t4+2
   462  845a 20b60f             	jsr peek
   463  845d c92c00             	cmp #','
   464  8460 d031               	bne @args
   465  8462 e634d002e636       	+INC32 a5
   466  8468 204b80             	jsr evalint			; the pan: -32768 to 32767
   467  846b a500               	lda d0
   468  846d 2502               	and d0+2
   469  846f c9ffff             	cmp #$ffff
   470  8472 f010               	beq @neg
   471  8474 a5000502           	+TST32 d0
   472  8478 d0b7               	bne @fc1
   473  847a a506               	lda d1+2
   474  847c d0b3               	bne @fc1
   475  847e a504               	lda d1
   476  8480 3039               	bmi @fc				; (32768 and up)
   477  8482 800b               	bra @pan
   478                          @neg:
   479  8484 a506               	lda d1+2			; (negative: D0 is -1, D1 at least -32768)
   480  8486 c9ffff             	cmp #$ffff
   481  8489 d0a6               	bne @fc1
   482  848b a504               	lda d1
   483  848d 10a2               	bpl @fc1
   484                          @pan:
   485  848f a504               	lda d1
   486  8491 8556               	sta t5+2
   487                          @args:
   488  8493 a554               	lda t5
   489  8495 d001               	bne +
   490  8497 60                 	rts
   491  8498 a9cd85             +	lda #beepsine			; the table: 64 samples while they fit
   492  849b 8558               	sta t6
   493  849d a94000             	lda #64
   494  84a0 855c               	sta t7
   495  84a2 a20000             	ldx #0
   496                          @t:
   497  84a5 a550               	lda t4
   498  84a7 ddc385             	cmp beeplim,x
   499  84aa 9012               	bcc @ok
   500  84ac f010               	beq @ok
   501  84ae a558               	lda t6				; (the next table follows)
   502  84b0 18                 	clc
   503  84b1 655c               	adc t7
   504  84b3 8558               	sta t6
   505  84b5 465c               	lsr t7
   506  84b7 e8                 	inx
   507  84b8 e8                 	inx
   508  84b9 80ea               	bra @t
   509                          @fc:
   510  84bb 4cfd74             	jmp nm_fc
   511                          @ok:
   512  84be a550               	lda t4				; the rate: the frequency x the samples
   513  84c0 a65c               	ldx t7
   514                          @m:
   515  84c2 e00100             	cpx #1
   516  84c5 f008               	beq @g
   517  84c7 0a                 	asl
   518  84c8 48                 	pha
   519  84c9 8a                 	txa
   520  84ca 4a                 	lsr
   521  84cb aa                 	tax
   522  84cc 68                 	pla
   523  84cd 80f3               	bra @m
   524                          @g:
   525  84cf 854c               	sta t3
   526  84d1 af11fd1b           	lda IO_SND_ON			; the sound on, if it isn't (and then the mix / 1:
   527  84d5 298000             	and #$0080			; BEEP alone at its full level)
   528  84d8 d010               	bne +
   529  84da e220               	+A8
   530  84dc a980               	lda #$80
   531  84de 8f11fd1b           	sta IO_SND_ON
   532  84e2 a900               	lda #0
   533  84e4 8f28fd1b           	sta IO_SND_MIX
   534  84e8 c220               	+A16
   535  84ea a91d00             +	lda #(CB >> 16)			; start, end, loop start, loop end: the cycle
   536  84ed 8506               	sta d1+2
   537  84ef a558               	lda t6
   538  84f1 8504               	sta d1
   539  84f3 a20000             	ldx #0
   540  84f6 208385             	jsr beepreg
   541  84f9 a558               	lda t6
   542  84fb 18                 	clc
   543  84fc 655c               	adc t7
   544  84fe 3a                 	dec
   545  84ff 8504               	sta d1
   546  8501 a20100             	ldx #1
   547  8504 208385             	jsr beepreg
   548  8507 a558               	lda t6
   549  8509 8504               	sta d1
   550  850b a20200             	ldx #2
   551  850e 208385             	jsr beepreg
   552  8511 a558               	lda t6
   553  8513 18                 	clc
   554  8514 655c               	adc t7
   555  8516 3a                 	dec
   556  8517 8504               	sta d1
   557  8519 a20300             	ldx #3
   558  851c 208385             	jsr beepreg
   559  851f 6406               	stz d1+2			; the rate
   560  8521 a54c               	lda t3
   561  8523 8504               	sta d1
   562  8525 a20400             	ldx #4
   563  8528 208385             	jsr beepreg
   564  852b a552               	lda t4+2			; the volume, the pan, no filter
   565  852d 8504               	sta d1
   566  852f a20500             	ldx #5
   567  8532 208385             	jsr beepreg
   568  8535 a556               	lda t5+2
   569  8537 8504               	sta d1
   570  8539 a20600             	ldx #6
   571  853c 208385             	jsr beepreg
   572  853f 6404               	stz d1
   573  8541 a20700             	ldx #7
   574  8544 208385             	jsr beepreg
   575  8547 e220               	+A8
   576  8549 a91f               	lda #BEEPVOICE
   577  854b 8f07fd1b           	sta IO_SND_TRIGGER
   578  854f c220               	+A16
   579  8551 20a285             	jsr beepnow			; wait: t5 ms by the clock
   580  8554 8548               	sta t2
   581                          @w:
   582  8556 209419             	jsr brkkey			; Ctrl-Z?
   583  8559 f00d               	beq @nb
   584  855b e220               	+A8
   585  855d a91f               	lda #BEEPVOICE
   586  855f 8f09fd1b           	sta IO_SND_OFF
   587  8563 c220               	+A16
   588  8565 4c9721             	jmp do_break
   589                          @nb:
   590  8568 20a285             	jsr beepnow
   591  856b 38                 	sec
   592  856c e548               	sbc t2
   593  856e b004               	bcs +
   594  8570 18                 	clc
   595  8571 6960ea             	adc #60000			; (past a minute)
   596  8574 c554               +	cmp t5
   597  8576 90de               	bcc @w
   598  8578 e220               	+A8
   599  857a a91f               	lda #BEEPVOICE
   600  857c 8f09fd1b           	sta IO_SND_OFF
   601  8580 c220               	+A16
   602  8582 60                 	rts
   603                          
   604                          ; register X of BEEP's voice = d1 (24 bits)
   605                          beepreg:
   606  8583 a504               	lda d1
   607  8585 8f02fd1b           	sta IO_SND_REG
   608  8589 a506               	lda d1+2
   609  858b 29ff00             	and #$00ff
   610  858e 8f04fd1b           	sta IO_SND_REG+2
   611  8592 e220               	+A8
   612  8594 8a                 	txa
   613  8595 8f06fd1b           	sta IO_SND_REG_SELECT
   614  8599 a91f               	lda #BEEPVOICE
   615  859b 8f01fd1b           	sta IO_SND_REG_WRITE
   616  859f c220               	+A16
   617  85a1 60                 	rts
   618                          
   619                          ; A = the time within the minute, in ms
   620                          beepnow:
   621  85a2 e220               	+A8
   622  85a4 8fb2fc1b           	sta IO_CLOCK_UPDATE
   623  85a8 c220               	+A16
   624  85aa afacfc1b           	lda IO_CLOCK_SECOND
   625  85ae 29ff00             	and #$00ff
   626  85b1 aa                 	tax
   627  85b2 afa8fc1b           	lda IO_CLOCK_MS
   628  85b6 e00000             -	cpx #0
   629  85b9 f007               	beq +
   630  85bb 18                 	clc
   631  85bc 69e803             	adc #1000
   632  85bf ca                 	dex
   633  85c0 80f4               	bra -
   634  85c2 60                 +	rts
   635                          
   636                          ; the highest frequency each table can play (28000 / its samples)
   637                          beeplim:
   638  85c3 b5016b03d606ac0d...	!word 437,875,1750,3500,7000
   639                          ; one cycle of a sine wave (8 bit signed), as 64 samples, then 32, 16, 8 and 4
   640                          beepsine:
   641                          	; 64 samples
   642  85cd 000c1925313c4751...	!byte $00,$0c,$19,$25,$31,$3c,$47,$51,$5a,$62,$6a,$70,$75,$7a,$7d,$7e
   643  85dd 7f7e7d7a75706a62...	!byte $7f,$7e,$7d,$7a,$75,$70,$6a,$62,$5a,$51,$47,$3c,$31,$25,$19,$0c
   644  85ed 00f4e7dbcfc4b9af...	!byte $00,$f4,$e7,$db,$cf,$c4,$b9,$af,$a6,$9e,$96,$90,$8b,$86,$83,$82
   645  85fd 818283868b90969e...	!byte $81,$82,$83,$86,$8b,$90,$96,$9e,$a6,$af,$b9,$c4,$cf,$db,$e7,$f4
   646                          	; 32 samples
   647  860d 001931475a6a757d...	!byte $00,$19,$31,$47,$5a,$6a,$75,$7d,$7f,$7d,$75,$6a,$5a,$47,$31,$19
   648  861d 00e7cfb9a6968b83...	!byte $00,$e7,$cf,$b9,$a6,$96,$8b,$83,$81,$83,$8b,$96,$a6,$b9,$cf,$e7
   649                          	; 16 samples
   650  862d 00315a757f755a31...	!byte $00,$31,$5a,$75,$7f,$75,$5a,$31,$00,$cf,$a6,$8b,$81,$8b,$a6,$cf
   651                          	; 8 samples
   652  863d 005a7f5a00a681a6   	!byte $00,$5a,$7f,$5a,$00,$a6,$81,$a6
   653                          	; 4 samples
   654  8645 007f0081           	!byte $00,$7f,$00,$81
   655                          
   656                          ; a clock byte at A0 -> VA
   657                          tbyte:
   658  8649 a720               	lda [a0]
   659  864b 4ce181             	jmp fu_setb
   660                          ; a 16 bit little endian clock value at A0 -> D1
   661                          tword:
   662  864e a720               	lda [a0]
   663  8650 8504               	sta d1
   664  8652 6406               	stz d1+2
   665  8654 60                 	rts
   666                          
   667                          fn_tyear:
   668  8655 afaffc1b           	lda IO_CLOCK_YEAR
   669  8659 4ce481             	jmp fu_setw
   670                          fn_tms:
   671  865c afa8fc1b           	lda IO_CLOCK_MS
   672  8660 4ce481             	jmp fu_setw
   673                          fn_tmonth:
   674  8663 afadfc1b           	lda IO_CLOCK_MONTH
   675  8667 4ce181             	jmp fu_setb
   676                          fn_tdom:
   677  866a afaefc1b           	lda IO_CLOCK_DOM
   678  866e 4ce181             	jmp fu_setb
   679                          fn_tdow:
   680  8671 afb1fc1b           	lda IO_CLOCK_DOW
   681  8675 4ce181             	jmp fu_setb
   682                          fn_thour:
   683  8678 afaafc1b           	lda IO_CLOCK_HOUR
   684  867c 4ce181             	jmp fu_setb
   685                          fn_tminute:
   686  867f afabfc1b           	lda IO_CLOCK_MINUTE
   687  8683 4ce181             	jmp fu_setb
   688                          fn_tsecond:
   689  8686 afacfc1b           	lda IO_CLOCK_SECOND
   690  868a 4ce181             	jmp fu_setb
   691                          fn_tepoch:
   692  868d a20200             	ldx #2				; 8 bytes, little endian: low long -> D1, high -> D0
   693  8690 bfa0fc1b           -	lda IO_CLOCK_EPOCH,x
   694  8694 9504               	sta d1,x
   695  8696 bfa4fc1b           	lda IO_CLOCK_EPOCH+4,x
   696  869a 9500               	sta d0,x
   697  869c ca                 	dex
   698  869d ca                 	dex
   699  869e 10f0               	bpl -
   700  86a0 4ce280             	jmp setint
   701                          
   702                          ; D1.W as D2.W decimal digits (with leading zeros, more digits if it needs them) at A1
   703                          ; (A1 advances). keeps D0-D3/A0
   704                          tdec:
   705  86a3 a504               	lda d1
   706  86a5 8560               	sta rt_x
   707  86a7 a20000             	ldx #0				; digits (pushed on the stack, last first)
   708                          @l:
   709  86aa 6462               	stz rt_x+2
   710  86ac a90a00             	lda #10
   711  86af 8564               	sta rt_y
   712  86b1 da                 	phx
   713  86b2 206300             	jsr rt_divu16
   714  86b5 fa                 	plx
   715  86b6 a56a               	lda rt_r+2
   716  86b8 093000             	ora #'0'
   717  86bb 48                 	pha
   718  86bc e8                 	inx
   719  86bd a568               	lda rt_r
   720  86bf 8560               	sta rt_x
   721  86c1 d0e7               	bne @l
   722                          @z:
   723  86c3 e408               	cpx d2
   724  86c5 b007               	bcs @c
   725  86c7 a93000             	lda #'0'
   726  86ca 48                 	pha
   727  86cb e8                 	inx
   728  86cc 80f5               	bra @z
   729                          @c:
   730  86ce 68                 	pla
   731  86cf 20d686             	jsr fu_put1
   732  86d2 ca                 	dex
   733  86d3 d0f9               	bne @c
   734  86d5 60                 	rts
   735                          
   736                          ; the byte A at A1, A1 + 1
   737                          fu_put1:
   738  86d6 e220               	+A8
   739  86d8 8724               	sta [a1]
   740  86da c220               	+A16
   741  86dc e624d002e626       	+INC32 a1
   742  86e2 60                 	rts
   743                          
   744                          ; TIME$: the time in ISO 8601 form, YYYY-MM-DDTHH:MM:SS.mmm (local time)
   745                          fn_time:
   746  86e3 18a5386900018524...	+LEAD D_NUMBUF,a1
   747  86f2 a20000             	ldx #0
   748                          @l:
   749  86f5 da                 	phx
   750  86f6 bd5387             	lda fu_ttab+3,x			; added to it
   751  86f9 29ff00             	and #$00ff
   752  86fc 8504               	sta d1
   753  86fe bd5187             	lda fu_ttab+1,x			; digits
   754  8701 29ff00             	and #$00ff
   755  8704 8508               	sta d2
   756  8706 bd5087             	lda fu_ttab,x			; the clock field
   757  8709 29ff00             	and #$00ff
   758  870c aa                 	tax
   759  870d bf00fc1b           	lda IO,x
   760  8711 a408               	ldy d2
   761  8713 c00200             	cpy #2
   762  8716 d003               	bne @w
   763  8718 29ff00             	and #$00ff			; 2 digits: a byte
   764                          @w:
   765  871b 18                 	clc
   766  871c 6504               	adc d1
   767  871e 8504               	sta d1
   768  8720 20a386             	jsr tdec
   769  8723 fa                 	plx
   770  8724 bd5287             	lda fu_ttab+2,x			; what follows it
   771  8727 29ff00             	and #$00ff
   772  872a f009               	beq @e
   773  872c 20d686             	jsr fu_put1
   774  872f e8                 	inx
   775  8730 e8                 	inx
   776  8731 e8                 	inx
   777  8732 e8                 	inx
   778  8733 80c0               	bra @l
   779                          @e:
   780  8735 18a5386900018520...	+LEAD D_NUMBUF,a0
   781  8744 38                 	sec
   782  8745 a524               	lda a1
   783  8747 e520               	sbc a0
   784  8749 8500               	sta d0
   785  874b 6402               	stz d0+2
   786  874d 4cba8b             	jmp copystr
   787                          
   788                          fu_ttab:				; clock field, digits, what follows, added to it
   789  8750 af042d00           	!byte IO_CLOCK_YEAR-IO, 4, '-', 0
   790  8754 ad022d01           	!byte IO_CLOCK_MONTH-IO, 2, '-', 1
   791  8758 ae025400           	!byte IO_CLOCK_DOM-IO, 2, 'T', 0
   792  875c aa023a00           	!byte IO_CLOCK_HOUR-IO, 2, ':', 0
   793  8760 ab023a00           	!byte IO_CLOCK_MINUTE-IO, 2, ':', 0
   794  8764 ac022e00           	!byte IO_CLOCK_SECOND-IO, 2, '.', 0
   795  8768 a8030000           	!byte IO_CLOCK_MS-IO, 3, 0, 0
   796                          
   797                          ; RNDBYTE or RNDBYTE(): a random byte, 0-255
   798                          fn_rndbyte:
   799  876c a92800             	lda #'('
   800  876f 20b581             	jsr fu_take
   801  8772 d008               	bne @g
   802  8774 a92900850020c70f   	+EXPECT ')'
   803                          @g:
   804  877c e220               	+A8
   805  877e 8f21fc1b           	sta IO_RANDBYTE
   806  8782 af21fc1b           	lda IO_RANDBYTE
   807  8786 c220               	+A16
   808  8788 4ce181             	jmp fu_setb
   809                          
   810                          ; IRND(limit): a random integer from 0 to limit-1 (limit 1 or more, up to 64 bits)
   811                          fn_irnd:
   812  878b 20c180             	jsr pnum
   813  878e 207d81             	jsr fu_vaint
   814  8791 a502               	lda d0+2
   815  8793 3038               	bmi @fc
   816  8795 0500               	ora d0
   817  8797 0504               	ora d1
   818  8799 0506               	ora d1+2
   819  879b f030               	beq @fc
   820  879d a5008508a502850a   	+MOV32 d0,d2			; the limit
   821  87a5 a504850ca506850e   	+MOV32 d1,d3
   822  87ad 204083             	jsr fu_rnd8			; 64 random bits, top bit cleared (so it's positive)
   823  87b0 a502               	lda d0+2
   824  87b2 29ff7f             	and #$7fff
   825  87b5 8502               	sta d0+2
   826  87b7 200977             	jsr divs64			; the remainder
   827  87ba a5088500a50a8502   	+MOV32 d2,d0
   828  87c2 a50c8504a50e8506   	+MOV32 d3,d1
   829  87ca 4ce280             	jmp setint
   830                          @fc:
   831  87cd 4c6581             	jmp fcerr
   832                          
   833                          ; ROOT(x, n): the nth root of x (an odd root of a negative number is negative)
   834                          fn_root:
   835  87d0 a92800850020c70f   	+EXPECT '('
   836  87d8 202980             	jsr evalnum
   837  87db 206b81             	jsr fu_vaflt
   838  87de a08e00b738488888...	+PUSHVA
   839  87eb a92c00850020c70f   	+EXPECT ','
   840  87f3 202980             	jsr evalnum
   841  87f6 a92900850020c70f   	+EXPECT ')'
   842  87fe a09000689738c8c8...	+POPVB				; VB = x, VA = n
   843  880b 206b81             	jsr fu_vaflt
   844                          	; VC = 1/n
   845  880e a08400             	ldy #D_VA+4
   846  8811 201e81             	jsr fu_yarg
   847  8814 a96000             	lda #XA
   848  8817 a25300             	ldx #FP_CLASS-IO
   849  881a 203c81             	jsr fu_fp
   850  881d 4a                 	lsr
   851  881e 9003               	bcc +
   852  8820 4c6581             	jmp fcerr
   853                          +
   854  8823 a92100             	lda #X+1
   855  8826 a24000             	ldx #FP_INIT-IO
   856  8829 203c81             	jsr fu_fp
   857  882c a92000             	lda #X
   858  882f a24300             	ldx #FP_DIV-IO
   859  8832 203c81             	jsr fu_fp
   860  8835 a0a400             	ldy #D_VC+4
   861  8838 202381             	jsr fu_accy
   862  883b 641c               	stz d7				; negate the result?
   863  883d a09400             	ldy #D_VB+4
   864  8840 200781             	jsr fu_yacc
   865  8843 203681             	jsr fu_class
   866  8846 290200             	and #2
   867  8849 f049               	beq @pos
   868                          	; x < 0: n has to be an odd integer. FACC = n, FARG = n rounded
   869  884b a08400             	ldy #D_VA+4
   870  884e 200781             	jsr fu_yacc
   871  8851 a92700             	lda #X+7
   872  8854 a25200             	ldx #FP_FUNC-IO
   873  8857 203c81             	jsr fu_fp
   874  885a a20800             	ldx #8
   875  885d bfe0fc1b           -	lda FPACC,x
   876  8861 9ff0fc1b           	sta FPARG,x
   877  8865 ca                 	dex
   878  8866 ca                 	dex
   879  8867 10f4               	bpl -
   880  8869 a08400             	ldy #D_VA+4
   881  886c 200781             	jsr fu_yacc
   882  886f a92000             	lda #X
   883  8872 a24f00             	ldx #FP_CMP-IO
   884  8875 203c81             	jsr fu_fp
   885  8878 4a                 	lsr
   886  8879 9035               	bcc @fc				; not an integer
   887  887b 207d81             	jsr fu_vaint
   888  887e a504               	lda d1
   889  8880 4a                 	lsr
   890  8881 902d               	bcc @fc				; even
   891  8883 a09400             	ldy #D_VB+4
   892  8886 200781             	jsr fu_yacc
   893  8889 a92200             	lda #X+2			; |x|
   894  888c a25200             	ldx #FP_FUNC-IO
   895  888f 203c81             	jsr fu_fp
   896  8892 e61c               	inc d7
   897                          @pos:
   898  8894 a0a400             	ldy #D_VC+4
   899  8897 201e81             	jsr fu_yarg
   900  889a a92000             	lda #X
   901  889d a24e00             	ldx #FP_POW-IO
   902  88a0 203c81             	jsr fu_fp
   903  88a3 a51c               	lda d7
   904  88a5 d003               	bne +
   905  88a7 4c2e83             	jmp fresult
   906  88aa a92300             +	lda #X+3			; negate
   907  88ad 4c2883             	jmp fu_fpfunc
   908                          @fc:
   909  88b0 4c6581             	jmp fcerr
   910                          
   911                          fn_peek:
   912  88b3 a92800850020c70f   	+EXPECT '('
   913  88bb 206080             	jsr evaladdr
   914  88be a92900850020c70f   	+EXPECT ')'
   915  88c6 a704               	lda [d1]
   916  88c8 4ce181             	jmp fu_setb
   917                          
   918                          fn_fre:
   919  88cb 20d488             	jsr pnum0
   920  88ce 202a04             	jsr fre
   921  88d1 4ce280             	jmp setint
   922                          
   923                          ; ( anything ), ignored
   924                          pnum0:
   925  88d4 a92800850020c70f   	+EXPECT '('
   926  88dc 20153c             	jsr eval
   927  88df a92900850020c70f   	+EXPECT ')'
   928  88e7 60                 	rts
   929                          
   930                          fn_pos:
   931  88e8 20d488             	jsr pnum0
   932  88eb af14fc1b           	lda IO_CON_CURSORH		; 0 = the first column, like LOCATE
   933  88ef 4ce181             	jmp fu_setb
   934                          
   935                          fn_lomem:
   936  88f2 a5388504a53a8506   	+MOV32 a6,d1
   937  88fa 4ce881             	jmp fu_setd1
   938                          fn_himem:
   939  88fd a00800b7388504c8...	+LDD32 D_HIMEM,d1
   940  890a 4ce881             	jmp fu_setd1
   941                          
   942                          ; ---------------------------------------------------------------- CALL
   943                          
   944                          ; CALL address [, A [, X [, Y]]]    (a statement)
   945                          ; CALL(address [, A ...])           (a function: X:A when it returns, X the high word)
   946                          ; JSL to the address in native mode, A/X/Y 16 bits, D = 0, DB = its bank. It returns with RTL
   947                          docall:
   948  890d a90000             	lda #0
   949  8910 800b               	bra callcore
   950                          fn_call:
   951  8912 a92800850020c70f   	+EXPECT '('
   952  891a a90100             	lda #1
   953                          callcore:
   954  891d 48                 	pha				; the form
   955  891e 206080             	jsr evaladdr
   956  8921 d406d404           	+PUSH32 d1			; the address
   957  8925 f40000             	pea 0				; the count (in bytes)
   958  8928 f40000             	pea 0				; Y
   959  892b f40000             	pea 0				; X
   960  892e f40000             	pea 0				; A: the frame is S+1: A, X, Y, count, address, form
   961                          @l:
   962  8931 a92c00             	lda #','
   963  8934 20b581             	jsr fu_take
   964  8937 d020               	bne @e
   965  8939 204b80             	jsr evalint
   966  893c a307               	lda 7,s
   967  893e c90600             	cmp #6
   968  8941 9003               	bcc +
   969  8943 4c6581             	jmp fcerr			; more than three
   970  8946 3b                 +	tsc
   971  8947 18                 	clc
   972  8948 6307               	adc 7,s
   973  894a aa                 	tax
   974  894b a504               	lda d1
   975  894d 9f010000           	sta+3 1,x			; bank 0: the frame
   976  8951 a307               	lda 7,s
   977  8953 1a                 	inc
   978  8954 1a                 	inc
   979  8955 8307               	sta 7,s
   980  8957 80d8               	bra @l
   981                          @e:
   982  8959 a30d               	lda 13,s
   983  895b f008               	beq @go
   984  895d a92900850020c70f   	+EXPECT ')'
   985                          @go:
   986  8965 d436d434           	+PUSH32 a5			; (the frame is now at S+9)
   987  8969 d43ad438           	+PUSH32 a6
   988  896d 4b                 	phk				; the return address (S+12)
   989  896e f49089             	pea @ret-1
   990  8971 e220               	+A8
   991  8973 a316               	lda 22,s			; the bank of the routine, for the RTL (S+13)
   992  8975 48                 	pha
   993  8976 c220               	+A16
   994  8978 a315               	lda 21,s			; the address - 1 (S+15)
   995  897a 3a                 	dec
   996  897b 48                 	pha
   997  897c e220               	+A8
   998  897e a319               	lda 25,s			; DB = the routine's bank
   999  8980 48                 	pha
  1000  8981 ab                 	plb
  1001  8982 c220               	+A16
  1002  8984 a90000             	lda #0
  1003  8987 5b                 	tcd
  1004  8988 a313               	lda 19,s			; Y
  1005  898a a8                 	tay
  1006  898b a311               	lda 17,s			; X
  1007  898d aa                 	tax
  1008  898e a30f               	lda 15,s			; A
  1009  8990 6b                 	rtl				; "JSL" to the routine
  1010                          @ret:
  1011  8991 c238               	rep #$38			; back: 16 bits, binary
  1012  8993 4b                 	phk
  1013  8994 ab                 	plb
  1014  8995 48                 	pha
  1015  8996 a90002             	lda #BDP
  1016  8999 5b                 	tcd
  1017  899a 68                 	pla
  1018  899b 8504               	sta d1
  1019  899d 8606               	stx d1+2
  1020  899f 68853868853a       	+POP32 a6
  1021  89a5 688534688536       	+POP32 a5
  1022  89ab 3b                 	tsc
  1023  89ac 18                 	clc
  1024  89ad 690e00             	adc #14
  1025  89b0 1b                 	tcs
  1026  89b1 4cd181             	jmp fu_set32s
  1027                          
  1028                          ; ---------------------------------------------------------------- string functions
  1029                          
  1030                          fn_len:
  1031  89b4 20ce80             	jsr pstrarg
  1032  89b7 a08800b7388504c8...	+LDD32 D_VA+8,d1
  1033  89c4 4ce881             	jmp fu_setd1
  1034                          
  1035                          fn_asc:
  1036  89c7 20ce80             	jsr pstrarg
  1037  89ca a08800b738c8c817...	+TSTD32 D_VA+8
  1038  89d3 d003               	bne +
  1039  89d5 4c6581             	jmp fcerr
  1040  89d8 208f81             +	jsr fu_vastr
  1041  89db a720               	lda [a0]
  1042  89dd 4ce181             	jmp fu_setb
  1043                          
  1044                          ; VAL(string): the number at the start of it (0 if none)
  1045                          fn_val:
  1046  89e0 20ce80             	jsr pstrarg
  1047  89e3 208f81             	jsr fu_vastr
  1048  89e6 4cd57a             	jmp strnum
  1049                          
  1050                          fn_chr:
  1051  89e9 20c180             	jsr pnum
  1052  89ec 207d81             	jsr fu_vaint
  1053  89ef 205581             	jsr fu_u8
  1054  89f2 a504               	lda d1
  1055  89f4 8508               	sta d2
  1056  89f6 a90100             	lda #1
  1057  89f9 4c148e             	jmp fu_fill
  1058                          
  1059                          fn_str:
  1060  89fc 20c180             	jsr pnum
  1061  89ff 202d78             	jsr numtext
  1062  8a02 6408               	stz d2				; add a space?
  1063  8a04 a720               	lda [a0]
  1064  8a06 29ff00             	and #$00ff
  1065  8a09 c92d00             	cmp #'-'
  1066  8a0c f002               	beq +
  1067  8a0e e608               	inc d2
  1068  8a10 a00000             +	ldy #0
  1069  8a13 b720               -	lda [a0],y
  1070  8a15 29ff00             	and #$00ff
  1071  8a18 f003               	beq +
  1072  8a1a c8                 	iny
  1073  8a1b 80f6               	bra -
  1074  8a1d 98                 +	tya				; (the digits are copied without the 68000's extra zero)
  1075  8a1e 18                 	clc
  1076  8a1f 6508               	adc d2
  1077  8a21 8500               	sta d0
  1078  8a23 6402               	stz d0+2
  1079  8a25 a5208528a522852a   	+MOV32 a0,a2
  1080  8a2d 201d7c             	jsr mkstr
  1081  8a30 a5208524a5228526   	+MOV32 a0,a1
  1082  8a38 a508               	lda d2
  1083  8a3a f00e               	beq +
  1084  8a3c a92000             	lda #' '
  1085  8a3f 20d686             	jsr fu_put1
  1086  8a42 a500d002c602c600   	+DEC32 d0
  1087  8a4a a5288520a52a8522   +	+MOV32 a2,a0
  1088  8a52 4cd77b             	jmp copyb
  1089                          
  1090                          ; ( string , n ) -> VA = the string, D1 = n (0-65535)
  1091                          strn:
  1092  8a55 a92800850020c70f   	+EXPECT '('
  1093  8a5d 203a80             	jsr evalstr
  1094  8a60 a08e00b738488888...	+PUSHVA
  1095  8a6d a92c00850020c70f   	+EXPECT ','
  1096  8a75 204b80             	jsr evalint
  1097  8a78 205c81             	jsr fu_u16
  1098  8a7b d404               	pei (d1)
  1099  8a7d a92900850020c70f   	+EXPECT ')'
  1100  8a85 fa                 	plx
  1101  8a86 a08000             	ldy #D_VA			; the string back into VA (the 68000 also leaves it in VB)
  1102  8a89 68                 -	pla
  1103  8a8a 9738               	sta [a6],y
  1104  8a8c c8                 	iny
  1105  8a8d c8                 	iny
  1106  8a8e c09000             	cpy #D_VA+16
  1107  8a91 d0f6               	bne -
  1108  8a93 8604               	stx d1
  1109  8a95 6406               	stz d1+2
  1110  8a97 60                 	rts
  1111                          
  1112                          fn_left:
  1113  8a98 20558a             	jsr strn
  1114  8a9b a08800             	ldy #D_VA+8
  1115  8a9e a504               	lda d1
  1116  8aa0 d738               	cmp [a6],y
  1117  8aa2 b002               	bcs +
  1118  8aa4 9738               	sta [a6],y
  1119  8aa6 60                 +	rts
  1120                          
  1121                          fn_right:
  1122  8aa7 20558a             	jsr strn
  1123  8aaa a08800             	ldy #D_VA+8
  1124  8aad a504               	lda d1
  1125  8aaf d738               	cmp [a6],y
  1126  8ab1 b00d               	bcs +
  1127  8ab3 b738               	lda [a6],y
  1128  8ab5 38                 	sec
  1129  8ab6 e504               	sbc d1
  1130  8ab8 48                 	pha
  1131  8ab9 a504               	lda d1
  1132  8abb 9738               	sta [a6],y
  1133  8abd 68                 	pla
  1134  8abe 8001               	bra fu_vaadd
  1135  8ac0 60                 +	rts
  1136                          
  1137                          ; D_VA+4 (the string pointer) + A
  1138                          fu_vaadd:
  1139  8ac1 18                 	clc
  1140  8ac2 a08400             	ldy #D_VA+4
  1141  8ac5 7738               	adc [a6],y
  1142  8ac7 9738               	sta [a6],y
  1143  8ac9 c8                 	iny
  1144  8aca c8                 	iny
  1145  8acb b738               	lda [a6],y
  1146  8acd 690000             	adc #0
  1147  8ad0 9738               	sta [a6],y
  1148  8ad2 60                 	rts
  1149                          
  1150                          ; MID$(string, start [, length])
  1151                          fn_mid:
  1152  8ad3 a92800850020c70f   	+EXPECT '('
  1153  8adb 203a80             	jsr evalstr
  1154  8ade a08e00b738488888...	+PUSHVA
  1155  8aeb a92c00850020c70f   	+EXPECT ','
  1156  8af3 204b80             	jsr evalint
  1157  8af6 205c81             	jsr fu_u16
  1158  8af9 a504               	lda d1
  1159  8afb d003               	bne +
  1160  8afd 4c6581             	jmp fcerr
  1161  8b00 d404               +	pei (d1)			; start
  1162  8b02 a9ffff             	lda #65535			; the length if none is given
  1163  8b05 8504               	sta d1
  1164  8b07 a92c00             	lda #','
  1165  8b0a 20b581             	jsr fu_take
  1166  8b0d d006               	bne @nl
  1167  8b0f 204b80             	jsr evalint
  1168  8b12 205c81             	jsr fu_u16
  1169                          @nl:
  1170  8b15 d404               	pei (d1)
  1171  8b17 a92900850020c70f   	+EXPECT ')'
  1172  8b1f 68                 	pla
  1173  8b20 8514               	sta d5				; length
  1174  8b22 68                 	pla
  1175  8b23 8518               	sta d6				; start
  1176  8b25 a08000             	ldy #D_VA
  1177  8b28 68                 -	pla
  1178  8b29 9738               	sta [a6],y
  1179  8b2b c8                 	iny
  1180  8b2c c8                 	iny
  1181  8b2d c09000             	cpy #D_VA+16
  1182  8b30 d0f6               	bne -
  1183  8b32 a08800             	ldy #D_VA+8
  1184  8b35 a518               	lda d6
  1185  8b37 3a                 	dec
  1186  8b38 d738               	cmp [a6],y
  1187  8b3a 9006               	bcc @in
  1188  8b3c a90000             	lda #0				; past the end
  1189  8b3f 9738               	sta [a6],y
  1190  8b41 60                 	rts
  1191                          @in:
  1192  8b42 8504               	sta d1
  1193  8b44 20c18a             	jsr fu_vaadd
  1194  8b47 a08800             	ldy #D_VA+8
  1195  8b4a b738               	lda [a6],y
  1196  8b4c 38                 	sec
  1197  8b4d e504               	sbc d1				; what's left
  1198  8b4f c514               	cmp d5
  1199  8b51 9002               	bcc +
  1200  8b53 a514               	lda d5
  1201  8b55 9738               +	sta [a6],y
  1202  8b57 60                 	rts
  1203                          
  1204                          ; D0:D1 as hex digits (at least D2.W of them) -> A0 text, D0 length
  1205                          hextext:
  1206  8b58 a02801             	ldy #D_NUMBUF+40
  1207  8b5b a90000             	lda #0
  1208  8b5e e220               	+A8
  1209  8b60 9738               	sta [a6],y
  1210  8b62 c220               	+A16
  1211  8b64 640c               	stz d3				; digits
  1212                          @l:
  1213  8b66 88                 	dey
  1214  8b67 a504               	lda d1
  1215  8b69 290f00             	and #15
  1216  8b6c aa                 	tax
  1217  8b6d bdaa8b             	lda fu_hexdig,x
  1218  8b70 e220               	+A8
  1219  8b72 9738               	sta [a6],y
  1220  8b74 c220               	+A16
  1221  8b76 e60c               	inc d3
  1222  8b78 a20400             	ldx #4
  1223  8b7b 4602               -	lsr d0+2
  1224  8b7d 6600               	ror d0
  1225  8b7f 6606               	ror d1+2
  1226  8b81 6604               	ror d1
  1227  8b83 ca                 	dex
  1228  8b84 d0f5               	bne -
  1229  8b86 a50c               	lda d3
  1230  8b88 c508               	cmp d2
  1231  8b8a 90da               	bcc @l
  1232  8b8c a500               	lda d0
  1233  8b8e 0502               	ora d0+2
  1234  8b90 0504               	ora d1
  1235  8b92 0506               	ora d1+2
  1236  8b94 d0d0               	bne @l
  1237  8b96 98                 	tya
  1238  8b97 18                 	clc
  1239  8b98 6538               	adc a6
  1240  8b9a 8520               	sta a0
  1241  8b9c a53a               	lda a6+2
  1242  8b9e 690000             	adc #0
  1243  8ba1 8522               	sta a0+2
  1244  8ba3 a50c               	lda d3
  1245  8ba5 8500               	sta d0
  1246  8ba7 6402               	stz d0+2
  1247  8ba9 60                 	rts
  1248                          fu_hexdig:
  1249  8baa 3031323334353637...	!tx "0123456789ABCDEF"
  1250                          
  1251                          ; VA = a temporary copy of D0 bytes at A0
  1252                          copystr:
  1253  8bba a5208528a522852a   	+MOV32 a0,a2
  1254  8bc2 201d7c             	jsr mkstr
  1255  8bc5 a5208524a5228526   	+MOV32 a0,a1
  1256  8bcd a5288520a52a8522   	+MOV32 a2,a0
  1257  8bd5 4cd77b             	jmp copyb
  1258                          
  1259                          ; HEX$(n): hex digits without leading zeros. A negative number is shown as its 64 bit
  1260                          ; two's complement (HEX$(-1) = "FFFFFFFFFFFFFFFF")
  1261                          fn_hex:
  1262  8bd8 20c180             	jsr pnum
  1263  8bdb 207d81             	jsr fu_vaint
  1264  8bde a90100             	lda #1
  1265  8be1 8508               	sta d2
  1266  8be3 20588b             	jsr hextext
  1267  8be6 80d2               	bra copystr
  1268                          
  1269                          ; DEC(hex string): its value. A $, 0x or &H in front or an h after are allowed. Anything
  1270                          ; else that isn't hex gives 0
  1271                          fn_dec:
  1272  8be8 20ce80             	jsr pstrarg
  1273  8beb 208f81             	jsr fu_vastr
  1274  8bee a500               	lda d0				; (a string is 65535 bytes at most)
  1275  8bf0 c93f00             	cmp #63
  1276  8bf3 9003               	bcc +
  1277  8bf5 a93f00             	lda #63
  1278  8bf8 8540               +	sta t0
  1279  8bfa 18a5386940018524...	+LEAD D_SCRATCH,a1
  1280  8c09 a00000             	ldy #0
  1281  8c0c e220               	+A8
  1282  8c0e c440               -	cpy t0
  1283  8c10 f007               	beq +
  1284  8c12 b720               	lda [a0],y
  1285  8c14 9724               	sta [a1],y
  1286  8c16 c8                 	iny
  1287  8c17 80f5               	bra -
  1288  8c19 a900               +	lda #0
  1289  8c1b 9724               	sta [a1],y
  1290  8c1d c220               	+A16
  1291  8c1f a5248520a5268522   	+MOV32 a1,a0
  1292  8c27 20b610             	jsr peeka0
  1293  8c2a a500               	lda d0
  1294  8c2c 29ff00             	and #$00ff
  1295  8c2f c92400             	cmp #'$'
  1296  8c32 f02c               	beq @p1
  1297  8c34 c92600             	cmp #'&'
  1298  8c37 f014               	beq @amp
  1299  8c39 c93000             	cmp #'0'
  1300  8c3c d028               	bne @num
  1301  8c3e 20a68c             	jsr fu_dec1
  1302  8c41 c97800             	cmp #'x'
  1303  8c44 f014               	beq @p2
  1304  8c46 c95800             	cmp #'X'
  1305  8c49 f00f               	beq @p2
  1306  8c4b 8019               	bra @num
  1307                          @amp:
  1308  8c4d 20a68c             	jsr fu_dec1
  1309  8c50 c94800             	cmp #'H'
  1310  8c53 f005               	beq @p2
  1311  8c55 c96800             	cmp #'h'
  1312  8c58 d049               	bne @zero
  1313                          @p2:
  1314  8c5a e620d002e622       	+INC32 a0
  1315                          @p1:
  1316  8c60 e620d002e622       	+INC32 a0
  1317                          @num:
  1318  8c66 20dd78             	jsr hexnum
  1319  8c69 a508               	lda d2
  1320  8c6b f036               	beq @zero
  1321  8c6d a720               	lda [a0]
  1322  8c6f 29ff00             	and #$00ff
  1323  8c72 c96800             	cmp #'h'
  1324  8c75 f005               	beq @h
  1325  8c77 c94800             	cmp #'H'
  1326  8c7a d006               	bne @e
  1327                          @h:
  1328  8c7c e620d002e622       	+INC32 a0
  1329                          @e:
  1330  8c82 d402d400           	+PUSH32 d0
  1331  8c86 d406d404           	+PUSH32 d1
  1332  8c8a 20b610             	jsr peeka0
  1333  8c8d 688504688506       	+POP32 d1
  1334  8c93 688500688502       	+POP32 d0
  1335  8c99 a720               	lda [a0]
  1336  8c9b 29ff00             	and #$00ff
  1337  8c9e d003               	bne @zero
  1338  8ca0 4ce280             	jmp setint
  1339                          @zero:
  1340  8ca3 4cdc81             	jmp fu_zero
  1341                          ; A = the byte at 1(A0)
  1342                          fu_dec1:
  1343  8ca6 a00100             	ldy #1
  1344  8ca9 b720               	lda [a0],y
  1345  8cab 29ff00             	and #$00ff
  1346  8cae 60                 	rts
  1347                          
  1348                          ; INSTR([start,] string, find): where find is in string (1 = the first character), or 0
  1349                          fn_instr:
  1350  8caf a92800850020c70f   	+EXPECT '('
  1351  8cb7 f40000             	pea 0
  1352  8cba f40100             	pea 1				; start
  1353  8cbd 20153c             	jsr eval
  1354  8cc0 a08000b738         	+LDD D_VA
  1355  8cc5 c90300             	cmp #T_STR
  1356  8cc8 f026               	beq @s
  1357  8cca 207d81             	jsr fu_vaint
  1358  8ccd a500               	lda d0
  1359  8ccf 0502               	ora d0+2
  1360  8cd1 f003               	beq +
  1361  8cd3 4c6581             	jmp fcerr
  1362                          +
  1363  8cd6 a504               	lda d1
  1364  8cd8 0506               	ora d1+2
  1365  8cda d003               	bne +
  1366  8cdc 4c6581             	jmp fcerr
  1367                          +
  1368  8cdf 68                 	pla
  1369  8ce0 68                 	pla
  1370  8ce1 d406d404           	+PUSH32 d1
  1371  8ce5 a92c00850020c70f   	+EXPECT ','
  1372  8ced 203a80             	jsr evalstr
  1373                          @s:
  1374  8cf0 a08e00b738488888...	+PUSHVA
  1375  8cfd a92c00850020c70f   	+EXPECT ','
  1376  8d05 203a80             	jsr evalstr
  1377  8d08 a92900850020c70f   	+EXPECT ')'
  1378  8d10 a09000689738c8c8...	+POPVB
  1379  8d1d 688514688516       	+POP32 d5			; start
  1380  8d23 a09400b7388520c8...	+LDD32 D_VB+4,a0		; string
  1381  8d30 a09800b7388500c8...	+LDD32 D_VB+8,d0
  1382  8d3d a08400b7388524c8...	+LDD32 D_VA+4,a1		; find
  1383  8d4a a08800b7388504c8...	+LDD32 D_VA+8,d1
  1384  8d57 38                 	sec				; last place it could start (0 based)
  1385  8d58 a500               	lda d0
  1386  8d5a e504               	sbc d1
  1387  8d5c 8508               	sta d2
  1388  8d5e a502               	lda d0+2
  1389  8d60 e506               	sbc d1+2
  1390  8d62 850a               	sta d2+2
  1391  8d64 9056               	bcc @no
  1392  8d66 a514850ca516850e   	+MOV32 d5,d3
  1393  8d6e a50cd002c60ec60c   	+DEC32 d3			; place (0 based)
  1394                          @l:
  1395  8d76 a50ac50ed004a508...	+CMP32 d3,d2
  1396  8d80 903a               	bcc @no
  1397  8d82 18                 	clc
  1398  8d83 a520               	lda a0
  1399  8d85 650c               	adc d3
  1400  8d87 8528               	sta a2
  1401  8d89 a522               	lda a0+2
  1402  8d8b 650e               	adc d3+2
  1403  8d8d 852a               	sta a2+2
  1404  8d8f a00000             	ldy #0
  1405                          @c:
  1406  8d92 c404               	cpy d1
  1407  8d94 f00d               	beq @yes
  1408  8d96 e220               	+A8
  1409  8d98 b728               	lda [a2],y
  1410  8d9a d724               	cmp [a1],y
  1411  8d9c c220               	+A16
  1412  8d9e d014               	bne @n
  1413  8da0 c8                 	iny
  1414  8da1 80ef               	bra @c
  1415                          @yes:
  1416  8da3 a50c8504a50e8506   	+MOV32 d3,d1
  1417  8dab e604d002e606       	+INC32 d1
  1418  8db1 4ce881             	jmp fu_setd1
  1419                          @n:
  1420  8db4 e60cd002e60e       	+INC32 d3
  1421  8dba 80ba               	bra @l
  1422                          @no:
  1423  8dbc 4cdc81             	jmp fu_zero
  1424                          @fc:
  1425  8dbf 4c6581             	jmp fcerr
  1426                          
  1427                          ; STRING$(n, character code or string)
  1428                          fn_string:
  1429  8dc2 a92800850020c70f   	+EXPECT '('
  1430  8dca 204b80             	jsr evalint
  1431  8dcd 205c81             	jsr fu_u16
  1432  8dd0 d404               	pei (d1)
  1433  8dd2 a92c00850020c70f   	+EXPECT ','
  1434  8dda 20153c             	jsr eval
  1435  8ddd a92900850020c70f   	+EXPECT ')'
  1436  8de5 a08000b738         	+LDD D_VA
  1437  8dea c90300             	cmp #T_STR
  1438  8ded d01a               	bne @n
  1439  8def a08800b738c8c817...	+TSTD32 D_VA+8
  1440  8df8 d003               	bne +
  1441  8dfa 4c6581             	jmp fcerr
  1442  8dfd 208f81             +	jsr fu_vastr
  1443  8e00 a720               	lda [a0]
  1444  8e02 29ff00             	and #$00ff
  1445  8e05 8508               	sta d2
  1446  8e07 800a               	bra @m
  1447                          @n:
  1448  8e09 207d81             	jsr fu_vaint
  1449  8e0c 205581             	jsr fu_u8
  1450  8e0f a504               	lda d1
  1451  8e11 8508               	sta d2
  1452                          @m:
  1453  8e13 68                 	pla
  1454                          ; VA = A copies of the byte D2
  1455                          fu_fill:
  1456  8e14 8500               	sta d0
  1457  8e16 6402               	stz d0+2
  1458                          ; VA = D0 copies of the byte D2
  1459                          fillstr:
  1460  8e18 201d7c             	jsr mkstr
  1461  8e1b a5000502           	+TST32 d0
  1462  8e1f f010               	beq @r
  1463  8e21 a00000             	ldy #0
  1464  8e24 a508               	lda d2
  1465  8e26 e220               	+A8
  1466  8e28 9720               -	sta [a0],y
  1467  8e2a c8                 	iny
  1468  8e2b c400               	cpy d0
  1469  8e2d d0f9               	bne -
  1470  8e2f c220               	+A16
  1471                          @r:
  1472  8e31 60                 	rts
  1473                          
  1474                          fn_space:
  1475  8e32 20c180             	jsr pnum
  1476  8e35 207d81             	jsr fu_vaint
  1477  8e38 205c81             	jsr fu_u16
  1478  8e3b a92000             	lda #' '
  1479  8e3e 8508               	sta d2
  1480  8e40 a504               	lda d1
  1481  8e42 80d0               	bra fu_fill
  1482                          
  1483                          ; (casestr: D5 = 'a' to make capitals, 'A' for small letters)
  1484                          fn_ucase:
  1485  8e44 a96100             	lda #'a'
  1486  8e47 8003               	bra casestr
  1487                          fn_lcase:
  1488  8e49 a94100             	lda #'A'
  1489                          casestr:
  1490  8e4c 48                 	pha
  1491  8e4d 20ce80             	jsr pstrarg
  1492  8e50 68                 	pla
  1493  8e51 8514               	sta d5
  1494  8e53 208f81             	jsr fu_vastr
  1495  8e56 a5208528a522852a   	+MOV32 a0,a2
  1496  8e5e 201d7c             	jsr mkstr
  1497  8e61 a5000502           	+TST32 d0
  1498  8e65 f020               	beq @r
  1499  8e67 a00000             	ldy #0
  1500                          @l:
  1501  8e6a b728               	lda [a2],y
  1502  8e6c 29ff00             	and #$00ff
  1503  8e6f aa                 	tax
  1504  8e70 38                 	sec
  1505  8e71 e514               	sbc d5
  1506  8e73 c91a00             	cmp #26
  1507  8e76 8a                 	txa
  1508  8e77 b003               	bcs +
  1509  8e79 492000             	eor #$20
  1510  8e7c e220               +	+A8
  1511  8e7e 9720               	sta [a0],y
  1512  8e80 c220               	+A16
  1513  8e82 c8                 	iny
  1514  8e83 c400               	cpy d0
  1515  8e85 d0e3               	bne @l
  1516                          @r:
  1517  8e87 60                 	rts
  1518                          
  1519                          ; INKEY$: the key waiting, or "" if there's none
  1520                          fn_inkey:
  1521  8e88 64006402           	+CLR32 d0
  1522  8e8c e220               	+A8
  1523  8e8e af00fc1b           	lda IO_KEYQ_SIZE
  1524  8e92 c220               	+A16
  1525  8e94 29ff00             	and #$00ff
  1526  8e97 d003               	bne +
  1527  8e99 4c1d7c             	jmp mkstr
  1528  8e9c af01fc1b           +	lda IO_KEYQ_WAITING
  1529  8ea0 29ff00             	and #$00ff
  1530  8ea3 8508               	sta d2
  1531  8ea5 e220               	+A8
  1532  8ea7 8f02fc1b           	sta IO_KEYQ_DEQUEUE
  1533  8eab c220               	+A16
  1534  8ead a90100             	lda #1
  1535  8eb0 4c148e             	jmp fu_fill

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
    24  8eb3 50947395b5954d98...	!word st_open,st_close,st_write,st_kill,st_name,st_prefix,st_catalog,st_filer
    25  8ec3 ff982099           	!word st_mkdir,st_rmdir
    26                          
    27                          ; call the MLI: A = the call number, the table at FT -> D0 = the ProDOS error, Z set if
    28                          ; none (A = it too). Keeps the other pseudo registers
    29                          mli:
    30  8ec7 e220               	+A8
    31  8ec9 8ff40f00           	sta+3 FTRAMP+4
    32  8ecd c220               	+A16
    33  8ecf a92210             	lda #$1022			; JSL $001010
    34  8ed2 8ff00f00           	sta+3 FTRAMP
    35  8ed6 a91000             	lda #(MLI_ENTRY >> 8) & $ffff
    36  8ed9 8ff20f00           	sta+3 FTRAMP+2
    37  8edd a9000f             	lda #FT & $ffff
    38  8ee0 8ff50f00           	sta+3 FTRAMP+5
    39  8ee4 a9006b             	lda #$6b00 | (FT >> 16)		; the bank, RTL
    40  8ee7 8ff70f00           	sta+3 FTRAMP+7
    41  8eeb 22f00f00           	jsl FTRAMP
    42  8eef 29ff00             	and #$00ff
    43  8ef2 8500               	sta d0
    44  8ef4 6402               	stz d0+2
    45  8ef6 60                 	rts
    46                          
    47                          ; CLOSE with ref_num 0: every file the MLI has open (a cold start: files left open before
    48                          ; a reset). Keeps all but D0
    49                          mliclose0:
    50  8ef7 a90100             	lda #1				; +0 1, +1 ref_num 0
    51  8efa 8f000f00           	sta+3 FT
    52  8efe a9cc00             	lda #$cc
    53  8f01 80c4               	bra mli
    54                          
    55                          ; store A1 as a 3 byte little endian pointer at FT+X (a parameter table field). Keeps all
    56                          ; but A
    57                          put24:
    58  8f03 a524               	lda a1
    59  8f05 9f000f00           	sta+3 FT,x
    60  8f09 a525               	lda a1+1
    61  8f0b 9f010f00           	sta+3 FT+1,x
    62  8f0f 60                 	rts
    63                          
    64                          ; the ProDOS error D0.B as a BASIC error (doesn't return; ON ERROR can trap it)
    65                          ferr:
    66  8f10 a20000             	ldx #0
    67                          @l:
    68  8f13 bd328f             	lda fi_etab,x
    69  8f16 29ff00             	and #$00ff
    70  8f19 f011               	beq @io
    71  8f1b c500               	cmp d0
    72  8f1d f004               	beq @f
    73  8f1f e8                 	inx
    74  8f20 e8                 	inx
    75  8f21 80f0               	bra @l
    76                          @f:
    77  8f23 bd338f             	lda fi_etab+1,x
    78  8f26 29ff00             	and #$00ff
    79  8f29 4ce31c             	jmp error
    80                          @io:
    81  8f2c a924004ce31c       	+ERROR E_IO			; $27, $52 and anything else
    82                          fi_etab:
    83  8f32 4320462150234725...	!byte $43,E_BN,$46,E_FNF,$50,E_AO,$47,E_FE,$48,E_DK,$4c,E_IE,$40,E_NM,$4b,E_NM
    84  8f42 42294929282a452a...	!byte $42,E_TF,$49,E_TF,$28,E_DU,$45,E_DU,$2b,E_PD,$4e,E_PD,$44,E_PN,$4d,E_FC
    85  8f52 00                 	!byte 0
    86                          
    87                          ; Y = A + D3 (the file's byte in one of the D_F... arrays), A = that byte (Z set if 0)
    88                          fi_at:
    89  8f53 18                 	clc
    90  8f54 650c               	adc d3
    91  8f56 a8                 	tay
    92  8f57 b738               	lda [a6],y
    93  8f59 29ff00             	and #$00ff
    94  8f5c 60                 	rts
    95                          
    96                          ; the byte at D_x+D3 (fi_at's Y) = A
    97                          fi_st:
    98  8f5d e220               	+A8
    99  8f5f 9738               	sta [a6],y
   100  8f61 c220               	+A16
   101  8f63 60                 	rts
   102                          
   103                          ; A = the ref_num of file index D3 in the high byte, A in the low (+0 pcount, +1 ref_num)
   104                          fi_pref:
   105  8f64 48                 	pha
   106  8f65 a9e007             	lda #D_FREF
   107  8f68 20538f             	jsr fi_at
   108  8f6b eb                 	xba
   109  8f6c 0301               	ora 1,s
   110  8f6e 7a                 	ply
   111  8f6f 60                 	rts
   112                          
   113                          ; a file number D0:D1 (from evalint) -> D3.L = its index (0-7); Bad file number if it isn't
   114                          ; 1-8. Keeps all but D3
   115                          fnum:
   116  8f70 a500               	lda d0
   117  8f72 0502               	ora d0+2
   118  8f74 0506               	ora d1+2
   119  8f76 d00d               	bne fi_bn
   120  8f78 a504               	lda d1
   121  8f7a 3a                 	dec
   122  8f7b c90800             	cmp #8
   123  8f7e b005               	bcs fi_bn
   124  8f80 850c               	sta d3
   125  8f82 640e               	stz d3+2
   126  8f84 60                 	rts
   127                          fi_bn:
   128  8f85 a920004ce31c       	+ERROR E_BN
   129                          
   130                          ; [#]n at A5 -> D3 = the index of file n (not checked for being open)
   131                          fi_hashn:
   132  8f8b 20b60f             	jsr peek
   133  8f8e c92300             	cmp #'#'
   134  8f91 d006               	bne @n
   135  8f93 e634d002e636       	+INC32 a5
   136                          @n:
   137  8f99 204b80             	jsr evalint
   138  8f9c 80d2               	bra fnum
   139                          
   140                          ; [#]n at A5 -> D3 = the index of file n, which must be open (else Bad file number), and
   141                          ; D2.L = its mode (1 INPUT, 2 OUTPUT)
   142                          fileno:
   143  8f9e 208b8f             	jsr fi_hashn
   144                          	; fall into fmode
   145                          
   146                          ; file index D3 -> D2.L = its mode (1 INPUT, 2 OUTPUT); Bad file number if it isn't open.
   147                          ; Keeps all but D2
   148                          fmode:
   149  8fa1 a9e007             	lda #D_FREF
   150  8fa4 20538f             	jsr fi_at
   151  8fa7 f0dc               	beq fi_bn
   152  8fa9 a9e807             	lda #D_FMODE
   153  8fac 20538f             	jsr fi_at
   154  8faf 290300             	and #3
   155  8fb2 8508               	sta d2
   156  8fb4 640a               	stz d2+2
   157  8fb6 60                 	rts
   158                          
   159                          ; the "#n," of PRINT # and WRITE # at A5: D_FOUT = n (a file open for output, else Bad file
   160                          ; number / Bad file mode). No # there: D_FOUT = 0 (the screen)
   161                          pfile:
   162  8fb7 a0f807e220a90097...	+CLRDB D_FOUT
   163  8fc2 20b60f             	jsr peek
   164  8fc5 c92300             	cmp #'#'
   165  8fc8 d023               	bne @r
   166  8fca 209e8f             	jsr fileno
   167  8fcd a508               	lda d2
   168  8fcf c90200             	cmp #2
   169  8fd2 d01a               	bne fi_bm
   170  8fd4 a50c               	lda d3
   171  8fd6 1a                 	inc
   172  8fd7 a0f807e2209738c2...	+STDB D_FOUT
   173  8fe0 20bf90             	jsr stmtend			; a comma, or nothing (PRINT #1: a new line)
   174  8fe3 f008               	beq @r
   175  8fe5 a92c00850020c70f   	+EXPECT ','
   176                          @r:
   177  8fed 60                 	rts
   178                          fi_bm:
   179  8fee a922004ce31c       	+ERROR E_BM
   180                          
   181                          ; the column the output is at (D_FOUT's file, or the screen's cursor) -> D0.L. Keeps the rest
   182                          outcol:
   183  8ff4 a0f807b73829ff00   	+LDDB D_FOUT
   184  8ffc f009               	beq @s
   185  8ffe 18                 	clc
   186  8fff 69ef07             	adc #D_FCOL-1
   187  9002 a8                 	tay
   188  9003 b738               	lda [a6],y
   189  9005 8004               	bra @r
   190                          @s:
   191  9007 af14fc1b           	lda IO_CON_CURSORH
   192                          @r:
   193  900b 29ff00             	and #$00ff
   194  900e 8500               	sta d0
   195  9010 6402               	stz d0+2
   196  9012 60                 	rts
   197                          
   198                          ; is the word at X (code bank, upper case, zero terminated) next at A5 (after spaces), as a
   199                          ; whole word? If so A5 goes past it and Z is set, else Z is clear. For AS, OUTPUT and
   200                          ; APPEND, which aren't keywords. Keeps D1-D7/A0-A4
   201                          isword:
   202  9013 da                 	phx
   203  9014 20b60f             	jsr peek
   204  9017 fa                 	plx
   205  9018 a00000             	ldy #0
   206                          @l:
   207  901b bd0000             	lda+2 0,x
   208  901e 29ff00             	and #$00ff
   209  9021 f00f               	beq @e
   210  9023 8540               	sta t0
   211  9025 b734               	lda [a5],y
   212  9027 29ff00             	and #$00ff
   213  902a c540               	cmp t0
   214  902c d02b               	bne @no
   215  902e e8                 	inx
   216  902f c8                 	iny
   217  9030 80e9               	bra @l
   218                          @e:
   219  9032 b734               	lda [a5],y			; it mustn't go on as a longer name
   220  9034 29ff00             	and #$00ff
   221  9037 201b10             	jsr cr_islab
   222  903a 901d               	bcc @no
   223  903c c92400             	cmp #'$'
   224  903f f018               	beq @no
   225  9041 c92500             	cmp #'%'
   226  9044 f013               	beq @no
   227  9046 c92600             	cmp #'&'
   228  9049 f00e               	beq @no
   229  904b 98                 	tya
   230  904c 18                 	clc
   231  904d 6534               	adc a5
   232  904f 8534               	sta a5
   233  9051 9002               	bcc +
   234  9053 e636               	inc a5+2
   235  9055 a90000             +	lda #0
   236  9058 60                 	rts
   237                          @no:
   238  9059 a90100             	lda #1
   239  905c 60                 	rts
   240                          
   241                          w_as:
   242  905d 415300             	!tx "AS",0
   243                          w_output:
   244  9060 4f555450555400     	!tx "OUTPUT",0
   245                          w_append:
   246  9067 415050454e4400     	!tx "APPEND",0
   247                          
   248                          ; a string expression at A5 -> a counted path (up to 64 characters, else Bad file name) at
   249                          ; A1 (65 bytes). Keeps A1
   250                          getpath:
   251  906e d426d424           	+PUSH32 a1
   252  9072 203a80             	jsr evalstr
   253  9075 688524688526       	+POP32 a1
   254  907b a08800b7388500c8...	+LDD32 D_VA+8, d0
   255  9088 a502               	lda d0+2
   256  908a d02d               	bne @nm
   257  908c a500               	lda d0
   258  908e c94100             	cmp #65
   259  9091 b026               	bcs @nm
   260  9093 a08400b7388520c8...	+LDD32 D_VA+4, a0
   261  90a0 a600               	ldx d0
   262  90a2 a00000             	ldy #0
   263  90a5 e220               	+A8
   264  90a7 a500               	lda d0
   265  90a9 8724               	sta [a1]
   266  90ab 8a                 	txa
   267  90ac f008               	beq @r
   268                          @l:
   269  90ae b720               	lda [a0],y
   270  90b0 c8                 	iny
   271  90b1 9724               	sta [a1],y
   272  90b3 ca                 	dex
   273  90b4 d0f8               	bne @l
   274                          @r:
   275  90b6 c220               	+A16
   276  90b8 60                 	rts
   277                          @nm:
   278  90b9 a928004ce31c       	+ERROR E_NM
   279                          
   280                          ; at the end of a statement (nothing, : or ELSE)? Z set if so. D0 = A = the next character
   281                          stmtend:
   282  90bf 20b60f             	jsr peek
   283  90c2 f008               	beq @r
   284  90c4 c93a00             	cmp #':'
   285  90c7 f003               	beq @r
   286  90c9 c9a200             	cmp #TK_ELSE
   287                          @r:
   288  90cc 60                 	rts
   289                          
   290                          ; MLI call A with a 2 parameter table: +1 the ref_num of file index D3, +2 a 3 byte value
   291                          ; D1 -> D1.L = that value after the call (GET_MARK, SET_MARK, GET_EOF, SET_EOF), D0.B = the
   292                          ; ProDOS error, Z set if none. Keeps all but D0-D1
   293                          fcall2:
   294  90cd 48                 	pha
   295  90ce a90200             	lda #2
   296  90d1 20648f             	jsr fi_pref
   297  90d4 8f000f00           	sta+3 FT
   298  90d8 a504               	lda d1
   299  90da 8f020f00           	sta+3 FT+2
   300  90de a505               	lda d1+1
   301  90e0 8f030f00           	sta+3 FT+3
   302  90e4 68                 	pla
   303  90e5 20c78e             	jsr mli
   304  90e8 af020f00           	lda+3 FT+2
   305  90ec 8504               	sta d1
   306  90ee af040f00           	lda+3 FT+4
   307  90f2 29ff00             	and #$00ff
   308  90f5 8506               	sta d1+2
   309  90f7 a500               	lda d0
   310  90f9 60                 	rts
   311                          
   312                          ; CREATE the path at A1 (counted) with file type D1.B and storage type D2.B ($01 a file, $0D
   313                          ; a directory), access $C3, dated now -> D0.B = the ProDOS error, Z set if none. Keeps all
   314                          ; but D0
   315                          create:
   316  90fa a90700             	lda #7
   317  90fd 8f000f00           	sta+3 FT
   318  9101 a20100             	ldx #1
   319  9104 20038f             	jsr put24
   320  9107 a504               	lda d1
   321  9109 eb                 	xba
   322  910a 2900ff             	and #$ff00
   323  910d 09c300             	ora #$c3
   324  9110 8f040f00           	sta+3 FT+4			; +4 access, +5 file_type
   325  9114 a90000             	lda #0
   326  9117 8f060f00           	sta+3 FT+6			; aux_type
   327  911b 8f0a0f00           	sta+3 FT+10
   328  911f 8f0b0f00           	sta+3 FT+11			; the dates
   329  9123 a508               	lda d2
   330  9125 29ff00             	and #$00ff
   331  9128 8f080f00           	sta+3 FT+8			; storage_type, +9 0
   332  912c a9c000             	lda #$c0
   333  912f 4cc78e             	jmp mli
   334                          
   335                          ; close file index D3 (if it's open) -> D0.B = the ProDOS error, Z set if none. The number
   336                          ; is free afterwards even if the CLOSE failed. Keeps all but D0
   337                          closef:
   338  9132 6400               	stz d0
   339  9134 6402               	stz d0+2
   340  9136 a9e807             	lda #D_FMODE
   341  9139 20538f             	jsr fi_at
   342  913c a90000             	lda #0
   343  913f 205d8f             	jsr fi_st
   344  9142 a9e007             	lda #D_FREF
   345  9145 20538f             	jsr fi_at
   346  9148 f016               	beq @r
   347  914a 48                 	pha
   348  914b a90000             	lda #0
   349  914e 205d8f             	jsr fi_st
   350  9151 68                 	pla
   351  9152 eb                 	xba
   352  9153 090100             	ora #1
   353  9156 8f000f00           	sta+3 FT
   354  915a a9cc00             	lda #$cc
   355  915d 20c78e             	jsr mli
   356                          @r:
   357  9160 a500               	lda d0
   358  9162 60                 	rts
   359                          
   360                          ; close every file (RUN, NEW, CLEAR, END, LOMEM, editing the program); errors are ignored.
   361                          ; Keeps all registers
   362                          closeall:
   363  9163 d402d400           	+PUSH32 d0
   364  9167 d40ed40c           	+PUSH32 d3
   365  916b a0f807e220a90097...	+CLRDB D_FOUT
   366  9176 a90700             	lda #7
   367  9179 850c               	sta d3
   368  917b 640e               	stz d3+2
   369                          @l:
   370  917d 203291             	jsr closef
   371  9180 c60c               	dec d3
   372  9182 10f9               	bpl @l
   373  9184 68850c68850e       	+POP32 d3
   374  918a 688500688502       	+POP32 d0
   375  9190 60                 	rts
   376                          
   377                          ; write D2.L bytes at A0 to file index D3 (open for output), counting its column (a CR
   378                          ; makes it 0; it stops at 255). ProDOS errors are BASIC errors. Keeps all but D0
   379                          fwrite:
   380  9191 d40ad408           	+PUSH32 d2
   381  9195 d412d410           	+PUSH32 d4
   382  9199 d422d420           	+PUSH32 a0
   383                          @l:
   384  919d a508               	lda d2
   385  919f 050a               	ora d2+2
   386  91a1 f07c               	beq @x
   387  91a3 a50a               	lda d2+2			; at most 32K at a time
   388  91a5 d007               	bne @big
   389  91a7 a508               	lda d2
   390  91a9 c90180             	cmp #$8001
   391  91ac 9003               	bcc @c
   392                          @big:
   393  91ae a90080             	lda #$8000
   394                          @c:
   395  91b1 8510               	sta d4
   396  91b3 8f050f00           	sta+3 FT+5
   397  91b7 a90400             	lda #4
   398  91ba 20648f             	jsr fi_pref
   399  91bd 8f000f00           	sta+3 FT
   400  91c1 a520               	lda a0
   401  91c3 8f020f00           	sta+3 FT+2
   402  91c7 a521               	lda a0+1
   403  91c9 8f030f00           	sta+3 FT+3
   404  91cd a9cb00             	lda #$cb
   405  91d0 20c78e             	jsr mli
   406  91d3 f003               	beq @ok
   407  91d5 4c108f             	jmp ferr
   408                          @ok:
   409  91d8 a9f007             	lda #D_FCOL			; the column
   410  91db 20538f             	jsr fi_at
   411  91de 5a                 	phy
   412  91df 8540               	sta t0
   413  91e1 a00000             	ldy #0
   414                          @cl:
   415  91e4 b720               	lda [a0],y
   416  91e6 29ff00             	and #$00ff
   417  91e9 c90d00             	cmp #13
   418  91ec d004               	bne @cn
   419  91ee 6440               	stz t0
   420  91f0 8009               	bra @ce
   421                          @cn:
   422  91f2 a540               	lda t0
   423  91f4 c9ff00             	cmp #$ff
   424  91f7 f002               	beq @ce
   425  91f9 e640               	inc t0
   426                          @ce:
   427  91fb c8                 	iny
   428  91fc c410               	cpy d4
   429  91fe d0e4               	bne @cl
   430  9200 7a                 	ply
   431  9201 a540               	lda t0
   432  9203 205d8f             	jsr fi_st
   433  9206 18                 	clc
   434  9207 a520               	lda a0
   435  9209 6510               	adc d4
   436  920b 8520               	sta a0
   437  920d 9002               	bcc +
   438  920f e622               	inc a0+2
   439  9211 38                 +	sec
   440  9212 a508               	lda d2
   441  9214 e510               	sbc d4
   442  9216 8508               	sta d2
   443  9218 b083               	bcs @l
   444  921a c60a               	dec d2+2
   445  921c 827eff             	brl @l
   446                          @x:
   447  921f 688520688522       	+POP32 a0
   448  9225 688510688512       	+POP32 d4
   449  922b 68850868850a       	+POP32 d2
   450  9231 60                 	rts
   451                          
   452                          ; go back D0.L bytes in file index D3 (INPUT # read further than it used), and forget the
   453                          ; CR at the end of the last line (D_FMODE bit 7) -> D0.B = the ProDOS error, Z set if none.
   454                          ; Keeps all but D0-D1
   455                          fback:
   456  9232 d402d400           	+PUSH32 d0
   457  9236 a9cf00             	lda #$cf			; GET_MARK
   458  9239 20cd90             	jsr fcall2
   459  923c d018               	bne @r
   460  923e 38                 	sec
   461  923f a504               	lda d1
   462  9241 e301               	sbc 1,s
   463  9243 8504               	sta d1
   464  9245 a506               	lda d1+2
   465  9247 e303               	sbc 3,s
   466  9249 8506               	sta d1+2
   467  924b a9ce00             	lda #$ce			; SET_MARK
   468  924e 20cd90             	jsr fcall2
   469  9251 d003               	bne @r
   470  9253 205b92             	jsr fi_nocr
   471                          @r:
   472  9256 68                 	pla
   473  9257 68                 	pla
   474  9258 a500               	lda d0
   475  925a 60                 	rts
   476                          
   477                          ; clear D_FMODE bit 7 of file index D3
   478                          fi_nocr:
   479  925b a9e807             	lda #D_FMODE
   480  925e 20538f             	jsr fi_at
   481  9261 297f00             	and #$7f
   482  9264 4c5d8f             	jmp fi_st
   483                          
   484                          ; read the next line of file index D3 (open for INPUT: NEWLINE stops a READ at a CR) into a
   485                          ; temporary string -> A0 = the text (a zero after it), D1.L = its length, D2.L = how many
   486                          ; bytes ended it (1: a CR or a LF; 0: the end of the file). Carry set (D1 = 0) if the file
   487                          ; was already at its end. A LF right after a CR is skipped (D_FMODE bit 7 says the last line
   488                          ; ended with a CR); if a READ went past a LF, the mark goes back to just after it. Lines
   489                          ; can be up to 65535 characters (else String too long). Keeps D3-D7/A1-A4
   490                          ;   D4 the bytes in the buffer, D5 its size, D6 the bytes read, D7 the request, A4 the buffer
   491                          frdline:
   492  9267 d412d410           	+PUSH32 d4
   493  926b d416d414           	+PUSH32 d5
   494  926f d41ad418           	+PUSH32 d6
   495  9273 d41ed41c           	+PUSH32 d7
   496  9277 d426d424           	+PUSH32 a1
   497  927b d432d430           	+PUSH32 a4
   498  927f a90001             	lda #256
   499  9282 8514               	sta d5
   500  9284 6416               	stz d5+2
   501  9286 1a                 	inc
   502  9287 8500               	sta d0
   503  9289 6402               	stz d0+2
   504  928b 20977b             	jsr talloc
   505  928e a5208530a5228532   	+MOV32 a0, a4
   506  9296 6410               	stz d4
   507  9298 6412               	stz d4+2
   508  929a 641a               	stz d6+2
   509  929c 641e               	stz d7+2
   510                          @rd:
   511  929e a90400             	lda #4
   512  92a1 20648f             	jsr fi_pref
   513  92a4 8f000f00           	sta+3 FT
   514  92a8 18                 	clc
   515  92a9 a530               	lda a4
   516  92ab 6510               	adc d4
   517  92ad 8f020f00           	sta+3 FT+2
   518  92b1 a532               	lda a4+2
   519  92b3 690000             	adc #0
   520  92b6 e220               	+A8
   521  92b8 8f040f00           	sta+3 FT+4
   522  92bc c220               	+A16
   523  92be 38                 	sec
   524  92bf a514               	lda d5
   525  92c1 e510               	sbc d4
   526  92c3 851c               	sta d7				; the request
   527  92c5 8f050f00           	sta+3 FT+5
   528  92c9 a9ca00             	lda #$ca
   529  92cc 20c78e             	jsr mli
   530  92cf f01c               	beq @got
   531  92d1 c94c00             	cmp #$4c
   532  92d4 f003               	beq @eof
   533  92d6 4c108f             	jmp ferr
   534                          @eof:
   535  92d9 6408               	stz d2				; the end of the file
   536  92db 640a               	stz d2+2
   537  92dd a510               	lda d4
   538  92df f003               	beq +
   539  92e1 820c01             	brl @fin
   540  92e4 6404               +	stz d1				; nothing at all
   541  92e6 6406               	stz d1+2
   542  92e8 201494             	jsr fi_pop
   543  92eb 38                 	sec
   544  92ec 60                 	rts
   545                          @got:
   546  92ed af070f00           	lda+3 FT+7
   547  92f1 8518               	sta d6				; the bytes read
   548  92f3 a9e807             	lda #D_FMODE
   549  92f6 20538f             	jsr fi_at
   550  92f9 898000             	bit #$80
   551  92fc f037               	beq @nsk
   552  92fe 205b92             	jsr fi_nocr
   553  9301 a730               	lda [a4]
   554  9303 29ff00             	and #$00ff
   555  9306 c90a00             	cmp #10				; the LF of a CR LF: drop it
   556  9309 d02a               	bne @nsk
   557  930b c618               	dec d6
   558  930d c61c               	dec d7
   559  930f a5308524a5328526   	+MOV32 a4, a1
   560  9317 a5308520a5328522   	+MOV32 a4, a0
   561  931f e620d002e622       	+INC32 a0
   562  9325 a518               	lda d6
   563  9327 8500               	sta d0
   564  9329 6402               	stz d0+2
   565  932b 20d77b             	jsr copyb
   566  932e a518               	lda d6
   567  9330 d003               	bne @nsk
   568  9332 8269ff             	brl @rd
   569                          @nsk:
   570  9335 18                 	clc				; a LF in what was read?
   571  9336 a530               	lda a4
   572  9338 6510               	adc d4
   573  933a 8520               	sta a0
   574  933c a532               	lda a4+2
   575  933e 690000             	adc #0
   576  9341 8522               	sta a0+2
   577  9343 a00000             	ldy #0
   578                          @lf:
   579  9346 c418               	cpy d6
   580  9348 b029               	bcs @nolf
   581  934a b720               	lda [a0],y
   582  934c 29ff00             	and #$00ff
   583  934f c90a00             	cmp #10
   584  9352 f003               	beq @islf
   585  9354 c8                 	iny
   586  9355 80ef               	bra @lf
   587                          @islf:
   588  9357 98                 	tya				; the line ends there
   589  9358 18                 	clc
   590  9359 6510               	adc d4
   591  935b 8510               	sta d4
   592  935d 8440               	sty t0
   593  935f a518               	lda d6
   594  9361 38                 	sec
   595  9362 e540               	sbc t0
   596  9364 3a                 	dec				; the bytes read after the LF: go back
   597  9365 f02f               	beq @one
   598  9367 8500               	sta d0
   599  9369 6402               	stz d0+2
   600  936b 203292             	jsr fback
   601  936e f026               	beq @one
   602  9370 4c108f             	jmp ferr
   603                          @nolf:
   604  9373 a518               	lda d6
   605  9375 f075               	beq @short
   606  9377 a418               	ldy d6
   607  9379 88                 	dey
   608  937a b720               	lda [a0],y
   609  937c 29ff00             	and #$00ff
   610  937f c90d00             	cmp #13
   611  9382 d01b               	bne @nocr
   612  9384 98                 	tya				; a CR (the NEWLINE stop)
   613  9385 18                 	clc
   614  9386 6510               	adc d4
   615  9388 8510               	sta d4
   616  938a a9e807             	lda #D_FMODE
   617  938d 20538f             	jsr fi_at
   618  9390 098000             	ora #$80
   619  9393 205d8f             	jsr fi_st
   620                          @one:
   621  9396 a90100             	lda #1
   622  9399 8508               	sta d2
   623  939b 640a               	stz d2+2
   624  939d 8051               	bra @fin
   625                          @nocr:
   626  939f a510               	lda d4
   627  93a1 18                 	clc
   628  93a2 6518               	adc d6
   629  93a4 8510               	sta d4
   630  93a6 a518               	lda d6
   631  93a8 c51c               	cmp d7
   632  93aa 9040               	bcc @short			; less than asked for: the end of the file
   633  93ac a514               	lda d5				; the buffer is full: twice the size
   634  93ae c9ffff             	cmp #$ffff
   635  93b1 b05b               	bcs @ls
   636  93b3 0a                 	asl
   637  93b4 9003               	bcc +
   638  93b6 a9ffff             	lda #$ffff
   639  93b9 8514               +	sta d5
   640  93bb 8500               	sta d0
   641  93bd 6402               	stz d0+2
   642  93bf e600d002e602       	+INC32 d0
   643  93c5 20977b             	jsr talloc
   644  93c8 a5208524a5228526   	+MOV32 a0, a1
   645  93d0 a5308520a5328522   	+MOV32 a4, a0
   646  93d8 a5248530a5268532   	+MOV32 a1, a4
   647  93e0 a510               	lda d4
   648  93e2 8500               	sta d0
   649  93e4 6402               	stz d0+2
   650  93e6 20d77b             	jsr copyb
   651  93e9 82b2fe             	brl @rd
   652                          @short:
   653  93ec 6408               	stz d2
   654  93ee 640a               	stz d2+2
   655                          @fin:
   656  93f0 a410               	ldy d4
   657  93f2 a90000             	lda #0
   658  93f5 e220               	+A8
   659  93f7 9730               	sta [a4],y
   660  93f9 c220               	+A16
   661  93fb a5308520a5328522   	+MOV32 a4, a0
   662  9403 a510               	lda d4
   663  9405 8504               	sta d1
   664  9407 6406               	stz d1+2
   665  9409 201494             	jsr fi_pop
   666  940c 18                 	clc
   667  940d 60                 	rts
   668                          @ls:
   669  940e a90c004ce31c       	+ERROR E_LS
   670                          
   671                          ; frdline's end: pull what it kept (the return address is under them)
   672                          fi_pop:
   673  9414 fa                 	plx				; (this routine's return address)
   674  9415 688530688532       	+POP32 a4
   675  941b 688524688526       	+POP32 a1
   676  9421 68851c68851e       	+POP32 d7
   677  9427 68851868851a       	+POP32 d6
   678  942d 688514688516       	+POP32 d5
   679  9433 688510688512       	+POP32 d4
   680  9439 da                 	phx
   681  943a 60                 	rts
   682                          
   683                          ; S -> A1 (bank 0): the space a statement just took on the stack (tsc, sbc, tcs)
   684                          fi_sa1:
   685  943b 3b                 	tsc
   686  943c 1a                 	inc
   687  943d 1a                 	inc
   688  943e 1a                 	inc				; (above this call's return address)
   689  943f 8524               	sta a1
   690  9441 6426               	stz a1+2
   691  9443 60                 	rts
   692                          
   693                          fi_sn:
   694  9444 a900004ce31c       	+ERROR E_SN
   695                          fi_ao:
   696  944a a923004ce31c       	+ERROR E_AO
   697                          
   698                          ; OPEN path$ FOR INPUT|OUTPUT|APPEND AS [#]n
   699                          ;   INPUT: the file must be there. OUTPUT: made if it isn't (TXT), emptied if it is.
   700                          ;   APPEND: made if it isn't, written at its end
   701                          st_open:
   702  9450 3b                 	tsc				; 66 bytes: the path
   703  9451 38                 	sec
   704  9452 e94200             	sbc #66
   705  9455 1b                 	tcs
   706  9456 203b94             	jsr fi_sa1
   707  9459 206e90             	jsr getpath
   708  945c a98100850020c70f   	+EXPECT TK_FOR
   709  9464 a90100             	lda #1				; the mode: 1 INPUT, 2 OUTPUT, 3 APPEND
   710  9467 8510               	sta d4
   711  9469 6412               	stz d4+2
   712  946b 20b60f             	jsr peek
   713  946e c98400             	cmp #TK_INPUT
   714  9471 d008               	bne @o
   715  9473 e634d002e636       	+INC32 a5
   716  9479 8014               	bra @as
   717                          @o:
   718  947b e610               	inc d4
   719  947d a26090             	ldx #w_output
   720  9480 201390             	jsr isword
   721  9483 f00a               	beq @as
   722  9485 e610               	inc d4
   723  9487 a26790             	ldx #w_append
   724  948a 201390             	jsr isword
   725  948d d0b5               	bne fi_sn
   726                          @as:
   727  948f a25d90             	ldx #w_as
   728  9492 201390             	jsr isword
   729  9495 d0ad               	bne fi_sn
   730  9497 d410               	pei (d4)
   731  9499 208b8f             	jsr fi_hashn
   732  949c 68                 	pla
   733  949d 8510               	sta d4
   734  949f a9e007             	lda #D_FREF
   735  94a2 20538f             	jsr fi_at
   736  94a5 d0a3               	bne fi_ao
   737  94a7 203b94             	jsr fi_sa1
   738  94aa a510               	lda d4
   739  94ac c90100             	cmp #1
   740  94af f017               	beq @open
   741  94b1 a90400             	lda #$04			; OUTPUT, APPEND: make it if it isn't there (TXT)
   742  94b4 8504               	sta d1
   743  94b6 a90100             	lda #$01
   744  94b9 8508               	sta d2
   745  94bb 20fa90             	jsr create
   746  94be f008               	beq @open
   747  94c0 c94700             	cmp #$47			; (it's there already)
   748  94c3 f003               	beq @open
   749  94c5 4c108f             	jmp ferr
   750                          @open:
   751  94c8 a90300             	lda #3
   752  94cb 8f000f00           	sta+3 FT
   753  94cf a20100             	ldx #1
   754  94d2 20038f             	jsr put24			; +1 the path
   755  94d5 a90000             	lda #0
   756  94d8 8f030f00           	sta+3 FT+3
   757  94dc a50c               	lda d3				; +4 the I/O buffer
   758  94de 0a                 	asl
   759  94df 0a                 	asl
   760  94e0 698017             	adc #(MLI_FBUFS >> 8) & $ffff
   761  94e3 8f050f00           	sta+3 FT+5
   762  94e7 a9c800             	lda #$c8
   763  94ea 20c78e             	jsr mli
   764  94ed f003               	beq +
   765  94ef 4c108f             	jmp ferr
   766  94f2 af070f00           +	lda+3 FT+7			; +7 the ref_num
   767  94f6 29ff00             	and #$00ff
   768  94f9 8514               	sta d5
   769  94fb a9e007             	lda #D_FREF
   770  94fe 20538f             	jsr fi_at
   771  9501 a514               	lda d5
   772  9503 205d8f             	jsr fi_st
   773  9506 a9f007             	lda #D_FCOL
   774  9509 20538f             	jsr fi_at
   775  950c a90000             	lda #0
   776  950f 205d8f             	jsr fi_st
   777  9512 a9e807             	lda #D_FMODE
   778  9515 20538f             	jsr fi_at
   779  9518 a510               	lda d4
   780  951a c90100             	cmp #1
   781  951d f026               	beq @in
   782  951f a90200             	lda #2
   783  9522 205d8f             	jsr fi_st
   784  9525 6404               	stz d1
   785  9527 6406               	stz d1+2
   786  9529 a9d000             	lda #$d0			; OUTPUT: SET_EOF 0
   787  952c a610               	ldx d4
   788  952e e00200             	cpx #2
   789  9531 f00b               	beq @set
   790  9533 a9d100             	lda #$d1			; APPEND: GET_EOF, then SET_MARK there
   791  9536 20cd90             	jsr fcall2
   792  9539 d02d               	bne @cerr
   793  953b a9ce00             	lda #$ce
   794                          @set:
   795  953e 20cd90             	jsr fcall2
   796  9541 d025               	bne @cerr
   797  9543 801c               	bra @done
   798                          @in:
   799  9545 205d8f             	jsr fi_st			; INPUT: NEWLINE on, at a CR
   800  9548 a90300             	lda #3
   801  954b 20648f             	jsr fi_pref
   802  954e 8f000f00           	sta+3 FT
   803  9552 a9ff0d             	lda #$0dff
   804  9555 8f020f00           	sta+3 FT+2
   805  9559 a9c900             	lda #$c9
   806  955c 20c78e             	jsr mli
   807  955f d007               	bne @cerr
   808                          @done:
   809  9561 3b                 	tsc
   810  9562 18                 	clc
   811  9563 694200             	adc #66
   812  9566 1b                 	tcs
   813  9567 60                 	rts
   814                          @cerr:
   815  9568 d400               	pei (d0)			; close it again
   816  956a 203291             	jsr closef
   817  956d 68                 	pla
   818  956e 8500               	sta d0
   819  9570 4c108f             	jmp ferr
   820                          
   821                          ; CLOSE [[#]n [, [#]n ...]]: no numbers, every file. Closing a number that isn't open is
   822                          ; nothing
   823                          st_close:
   824  9573 20bf90             	jsr stmtend
   825  9576 f01b               	beq @all
   826                          @l:
   827  9578 208b8f             	jsr fi_hashn
   828  957b 203291             	jsr closef
   829  957e f003               	beq +
   830  9580 4c108f             	jmp ferr
   831  9583 20b60f             +	jsr peek
   832  9586 c92c00             	cmp #','
   833  9589 d029               	bne @r
   834  958b e634d002e636       	+INC32 a5
   835  9591 80e5               	bra @l
   836                          @all:
   837  9593 6410               	stz d4				; the first error
   838  9595 a90700             	lda #7
   839  9598 850c               	sta d3
   840  959a 640e               	stz d3+2
   841                          @a:
   842  959c 203291             	jsr closef
   843  959f f006               	beq @an
   844  95a1 a610               	ldx d4
   845  95a3 d002               	bne @an
   846  95a5 8510               	sta d4
   847                          @an:
   848  95a7 c60c               	dec d3
   849  95a9 10f1               	bpl @a
   850  95ab a510               	lda d4
   851  95ad f005               	beq @r
   852  95af 8500               	sta d0
   853  95b1 4c108f             	jmp ferr
   854                          @r:
   855  95b4 60                 	rts
   856                          
   857                          ; WRITE [#n,] items: strings in quotes, numbers without spaces, commas between them, then
   858                          ; a CR (to file n, or the screen)
   859                          st_write:
   860  95b5 20b78f             	jsr pfile
   861                          @l:
   862  95b8 20bf90             	jsr stmtend
   863  95bb f059               	beq @end
   864  95bd 20a42f             	jsr evalp
   865  95c0 a08000b738         	+LDD D_VA
   866  95c5 c90300             	cmp #T_STR
   867  95c8 d02b               	bne @num
   868  95ca a92200             	lda #'"'
   869  95cd 20040e             	jsr cr_putca
   870  95d0 a08400b7388520c8...	+LDD32 D_VA+4, a0
   871  95dd a08800b7388504c8...	+LDD32 D_VA+8, d1
   872  95ea 20930e             	jsr putn
   873  95ed a92200             	lda #'"'
   874  95f0 20040e             	jsr cr_putca
   875  95f3 8006               	bra @sep
   876                          @num:
   877  95f5 202d78             	jsr numtext
   878  95f8 20480e             	jsr puts
   879                          @sep:
   880  95fb 20b60f             	jsr peek
   881  95fe c92c00             	cmp #','
   882  9601 f005               	beq @c
   883  9603 c93b00             	cmp #';'
   884  9606 d00e               	bne @end
   885                          @c:
   886  9608 e634d002e636       	+INC32 a5
   887  960e a92c00             	lda #','
   888  9611 20040e             	jsr cr_putca
   889  9614 80a2               	bra @l
   890                          @end:
   891  9616 20fc0d             	jsr crlf
   892  9619 a0f807e220a90097...	+CLRDB D_FOUT
   893  9624 60                 	rts
   894                          
   895                          ; [#]n of INPUT #/LINE INPUT # -> D3: a file open for INPUT (else Bad file mode), then the
   896                          ; comma
   897                          fi_infile:
   898  9625 209e8f             	jsr fileno
   899  9628 a508               	lda d2
   900  962a c90100             	cmp #1
   901  962d f003               	beq +
   902  962f 4cee8f             	jmp fi_bm
   903  9632 a92c00850020c70f   +	+EXPECT ','
   904  963a 60                 	rts
   905                          
   906                          fi_ie:
   907  963b a927004ce31c       	+ERROR E_IE
   908                          
   909                          ; INPUT #n, var [, var ...]: fields as INPUT reads them (a quoted string, or text up to a
   910                          ; comma), from as many lines as it takes: a field that ends a line without a comma after
   911                          ; it makes the next one start on a new line, and empty lines are skipped there. An empty
   912                          ; field is "" or 0; one that isn't a number for a numeric variable is a Type mismatch.
   913                          ; What's left of the last line is read by the next INPUT # (the file goes back to it)
   914                          ;   on the stack: 1,s where it is in the line (0: no line yet), 5,s the line's end,
   915                          ;   9,s the bytes that ended it, 13,s the index
   916                          st_finput:
   917  9641 202596             	jsr fi_infile
   918  9644 d40e               	pei (d3+2)
   919  9646 d40c               	pei (d3)
   920  9648 a20600             	ldx #6
   921  964b f40000             -	pea 0
   922  964e ca                 	dex
   923  964f d0fa               	bne -
   924                          @var:
   925  9651 207d39             	jsr target			; -> A1, D7
   926  9654 a301               	lda 1,s
   927  9656 0303               	ora 3,s
   928  9658 f01d               	beq @rl
   929  965a 202b97             	jsr fi_posa0
   930  965d 20b610             	jsr peeka0
   931  9660 d04b               	bne @fld
   932  9662 202b97             	jsr fi_posa0			; the end of the line: after a comma, an empty field
   933  9665 a520d002c622c620   	+DEC32 a0
   934  966d a72029ff00         	+GETC a0
   935  9672 c92c00             	cmp #','
   936  9675 f036               	beq @fld
   937                          @rl:
   938  9677 a30d               	lda 13,s
   939  9679 850c               	sta d3
   940  967b a30f               	lda 15,s
   941  967d 850e               	sta d3+2
   942  967f 206792             	jsr frdline			; (keeps A1, D7)
   943  9682 b0b7               	bcs fi_ie
   944  9684 a520               	lda a0
   945  9686 8301               	sta 1,s
   946  9688 a522               	lda a0+2
   947  968a 8303               	sta 3,s
   948  968c 18a52065048520a5...	+ADD32 d1, a0
   949  9699 a520               	lda a0
   950  969b 8305               	sta 5,s
   951  969d a522               	lda a0+2
   952  969f 8307               	sta 7,s
   953  96a1 a508               	lda d2
   954  96a3 8309               	sta 9,s
   955  96a5 202b97             	jsr fi_posa0
   956  96a8 20b610             	jsr peeka0
   957  96ab f0ca               	beq @rl				; an empty line
   958                          @fld:
   959  96ad 202b97             	jsr fi_posa0
   960  96b0 207731             	jsr field			; -> A0, D1, A3 after it
   961  96b3 a52c               	lda a3
   962  96b5 8301               	sta 1,s
   963  96b7 a52e               	lda a3+2
   964  96b9 8303               	sta 3,s
   965  96bb a51c               	lda d7
   966  96bd c90400             	cmp #K_STR
   967  96c0 f00f               	beq @val
   968  96c2 a504               	lda d1
   969  96c4 0506               	ora d1+2
   970  96c6 d009               	bne @val
   971  96c8 6400               	stz d0				; an empty field: 0
   972  96ca 6402               	stz d0+2
   973  96cc 20e280             	jsr setint
   974  96cf 8005               	bra @set
   975                          @val:
   976  96d1 202231             	jsr io_val
   977  96d4 d04f               	bne @tm
   978                          @set:
   979  96d6 20183b             	jsr assign
   980  96d9 20b60f             	jsr peek
   981  96dc c92c00             	cmp #','
   982  96df d009               	bne @done
   983  96e1 e634d002e636       	+INC32 a5
   984  96e7 8267ff             	brl @var
   985                          @done:
   986  96ea a301               	lda 1,s				; anything left on the line? the file goes back to it
   987  96ec 0303               	ora 3,s
   988  96ee f02e               	beq @x
   989  96f0 202b97             	jsr fi_posa0
   990  96f3 20b610             	jsr peeka0
   991  96f6 f026               	beq @x
   992  96f8 38                 	sec
   993  96f9 a305               	lda 5,s
   994  96fb e301               	sbc 1,s
   995  96fd 8500               	sta d0
   996  96ff a307               	lda 7,s
   997  9701 e303               	sbc 3,s
   998  9703 8502               	sta d0+2
   999  9705 18                 	clc
  1000  9706 a500               	lda d0
  1001  9708 6309               	adc 9,s
  1002  970a 8500               	sta d0
  1003  970c 9002               	bcc +
  1004  970e e602               	inc d0+2
  1005  9710 a30d               +	lda 13,s
  1006  9712 850c               	sta d3
  1007  9714 640e               	stz d3+2
  1008  9716 203292             	jsr fback
  1009  9719 f003               	beq @x
  1010  971b 4c108f             	jmp ferr
  1011                          @x:
  1012  971e 3b                 	tsc
  1013  971f 18                 	clc
  1014  9720 691000             	adc #16
  1015  9723 1b                 	tcs
  1016  9724 60                 	rts
  1017                          @tm:
  1018  9725 a903004ce31c       	+ERROR E_TM
  1019                          
  1020                          ; A0 = st_finput's position in the line (3,s after this call's return address)
  1021                          fi_posa0:
  1022  972b a303               	lda 3,s
  1023  972d 8520               	sta a0
  1024  972f a305               	lda 5,s
  1025  9731 8522               	sta a0+2
  1026  9733 60                 	rts
  1027                          
  1028                          ; LINE INPUT #n, var$: the next line, as it is
  1029                          st_flinput:
  1030  9734 202596             	jsr fi_infile
  1031  9737 d40c               	pei (d3)
  1032  9739 207d39             	jsr target
  1033  973c 68                 	pla
  1034  973d 850c               	sta d3
  1035  973f 640e               	stz d3+2
  1036  9741 a51c               	lda d7
  1037  9743 c90400             	cmp #K_STR
  1038  9746 d00e               	bne @tm
  1039  9748 206792             	jsr frdline			; (keeps A1, D7)
  1040  974b 9003               	bcc +
  1041  974d 4c3b96             	jmp fi_ie
  1042                          +
  1043  9750 205231             	jsr io_vstr
  1044  9753 4c183b             	jmp assign
  1045                          @tm:
  1046  9756 a903004ce31c       	+ERROR E_TM
  1047                          
  1048                          ; ( [#]n ) -> D3 = the index of open file n, D2 = its mode
  1049                          fparen:
  1050  975c a92800850020c70f   	+EXPECT '('
  1051  9764 209e8f             	jsr fileno
  1052  9767 a92900850020c70f   	+EXPECT ')'
  1053  976f 60                 	rts
  1054                          
  1055                          fi_ferr:
  1056  9770 4c108f             	jmp ferr
  1057                          
  1058                          ; EOF(n): -1 if file n is at its end (nothing more to read), else 0
  1059                          fn_eof:
  1060  9773 205c97             	jsr fparen
  1061  9776 a9d100             	lda #$d1			; GET_EOF
  1062  9779 20cd90             	jsr fcall2
  1063  977c d0f2               	bne fi_ferr
  1064  977e a5048510a5068512   	+MOV32 d1, d4
  1065  9786 a9cf00             	lda #$cf			; GET_MARK
  1066  9789 20cd90             	jsr fcall2
  1067  978c d0e2               	bne fi_ferr
  1068  978e a506c512d004a504...	+CMP32 d4, d1
  1069  9798 b075               	bcs @yes
  1070  979a a9e807             	lda #D_FMODE			; one byte left after a line that ended with a CR: the
  1071  979d 20538f             	jsr fi_at			; end, if it's the LF of a CR LF
  1072  97a0 298000             	and #$80
  1073  97a3 f065               	beq @no
  1074  97a5 a5048514a5068516   	+MOV32 d1, d5
  1075  97ad e604d002e606       	+INC32 d1
  1076  97b3 a506c512d004a504...	+CMP32 d4, d1
  1077  97bd d04b               	bne @no
  1078  97bf a90400             	lda #4				; READ it (into FBYTE)
  1079  97c2 20648f             	jsr fi_pref
  1080  97c5 8f000f00           	sta+3 FT
  1081  97c9 a9e00f             	lda #FBYTE & $ffff
  1082  97cc 8f020f00           	sta+3 FT+2
  1083  97d0 a90000             	lda #FBYTE >> 16
  1084  97d3 8f040f00           	sta+3 FT+4
  1085  97d7 a90100             	lda #1
  1086  97da 8f050f00           	sta+3 FT+5
  1087  97de a9ca00             	lda #$ca
  1088  97e1 20c78e             	jsr mli
  1089  97e4 d08a               	bne fi_ferr
  1090  97e6 afe00f00           	lda+3 FBYTE
  1091  97ea 29ff00             	and #$00ff
  1092  97ed c90a00             	cmp #10
  1093  97f0 d005               	bne @back
  1094  97f2 205b92             	jsr fi_nocr
  1095  97f5 8018               	bra @yes
  1096                          @back:
  1097  97f7 a5148504a5168506   	+MOV32 d5, d1			; not a LF: back to it
  1098  97ff a9ce00             	lda #$ce
  1099  9802 20cd90             	jsr fcall2
  1100  9805 f003               	beq +
  1101  9807 4c108f             	jmp ferr
  1102                          +
  1103                          @no:
  1104  980a a90000             	lda #0
  1105  980d 8003               	bra @set
  1106                          @yes:
  1107  980f a9ffff             	lda #$ffff
  1108                          @set:
  1109  9812 8500               	sta d0
  1110  9814 8502               	sta d0+2
  1111  9816 8504               	sta d1
  1112  9818 8506               	sta d1+2
  1113  981a 4ce280             	jmp setint
  1114                          
  1115                          ; LOF(n): the length of file n in bytes
  1116                          fn_lof:
  1117  981d 205c97             	jsr fparen
  1118  9820 a9d100             	lda #$d1			; GET_EOF
  1119  9823 20cd90             	jsr fcall2
  1120  9826 f003               	beq +
  1121  9828 4c108f             	jmp ferr
  1122  982b 6400               +	stz d0
  1123  982d 6402               	stz d0+2
  1124  982f 4ce280             	jmp setint
  1125                          
  1126                          ; MLI call D4 with a path from A5 and a 1 parameter table: +1 the path (KILL, PREFIX)
  1127                          pathop:
  1128  9832 3b                 	tsc				; 66 bytes: the path
  1129  9833 38                 	sec
  1130  9834 e94200             	sbc #66
  1131  9837 1b                 	tcs
  1132  9838 203b94             	jsr fi_sa1
  1133  983b d410               	pei (d4)
  1134  983d 206e90             	jsr getpath
  1135  9840 68                 	pla
  1136  9841 8510               	sta d4
  1137  9843 209a98             	jsr fi_call1x
  1138                          	; fall into fi_drop
  1139                          
  1140                          ; a statement's end: drop the 66 bytes it took on the stack (reached with a branch)
  1141                          fi_drop:
  1142  9846 3b                 	tsc
  1143  9847 18                 	clc
  1144  9848 694200             	adc #66
  1145  984b 1b                 	tcs
  1146  984c 60                 	rts
  1147                          
  1148                          ; KILL path$: delete a file (or an empty directory)
  1149                          st_kill:
  1150  984d a9c100             	lda #$c1			; DESTROY
  1151  9850 8510               	sta d4
  1152  9852 80de               	bra pathop
  1153                          
  1154                          ; PREFIX [path$]: set the prefix (a full path, or partial: from the prefix). Alone: print it
  1155                          st_prefix:
  1156  9854 20bf90             	jsr stmtend
  1157  9857 f007               	beq @show
  1158  9859 a9c600             	lda #$c6			; SET_PREFIX
  1159  985c 8510               	sta d4
  1160  985e 80d2               	bra pathop
  1161                          @show:
  1162  9860 3b                 	tsc				; 66 bytes: the prefix
  1163  9861 38                 	sec
  1164  9862 e94200             	sbc #66
  1165  9865 1b                 	tcs
  1166  9866 203b94             	jsr fi_sa1
  1167  9869 a90000             	lda #0
  1168  986c e220               	+A8
  1169  986e 8724               	sta [a1]
  1170  9870 c220               	+A16
  1171  9872 a9c700             	lda #$c7			; GET_PREFIX
  1172  9875 8510               	sta d4
  1173  9877 209a98             	jsr fi_call1x
  1174  987a a724               	lda [a1]
  1175  987c 29ff00             	and #$00ff
  1176  987f 8504               	sta d1
  1177  9881 6406               	stz d1+2
  1178  9883 a5248520a5268522   	+MOV32 a1, a0
  1179  988b e620d002e622       	+INC32 a0
  1180  9891 20930e             	jsr putn
  1181  9894 20fc0d             	jsr crlf
  1182  9897 4c4698             	jmp fi_drop
  1183                          
  1184                          ; the 1 parameter table with A1, MLI call D4 (errors: ferr)
  1185                          fi_call1x:
  1186  989a a90100             	lda #1
  1187  989d 8f000f00           	sta+3 FT
  1188  98a1 a20100             	ldx #1
  1189  98a4 20038f             	jsr put24
  1190  98a7 a510               	lda d4
  1191  98a9 20c78e             	jsr mli
  1192  98ac f003               	beq +
  1193  98ae 4c108f             	jmp ferr
  1194  98b1 60                 +	rts
  1195                          
  1196                          ; NAME old$ AS new$: rename a file or directory (in the same directory)
  1197                          st_name:
  1198  98b2 3b                 	tsc				; 132 bytes: the old path, the new one (+66)
  1199  98b3 38                 	sec
  1200  98b4 e98400             	sbc #132
  1201  98b7 1b                 	tcs
  1202  98b8 203b94             	jsr fi_sa1
  1203  98bb 206e90             	jsr getpath
  1204  98be a25d90             	ldx #w_as
  1205  98c1 201390             	jsr isword
  1206  98c4 f003               	beq +
  1207  98c6 4c4494             	jmp fi_sn
  1208                          +
  1209  98c9 203b94             	jsr fi_sa1
  1210  98cc a524               	lda a1
  1211  98ce 18                 	clc
  1212  98cf 694200             	adc #66
  1213  98d2 8524               	sta a1
  1214  98d4 206e90             	jsr getpath
  1215  98d7 a90200             	lda #2
  1216  98da 8f000f00           	sta+3 FT
  1217  98de a20400             	ldx #4
  1218  98e1 20038f             	jsr put24			; +4 the new path
  1219  98e4 203b94             	jsr fi_sa1
  1220  98e7 a20100             	ldx #1
  1221  98ea 20038f             	jsr put24			; +1 the old one
  1222  98ed a9c200             	lda #$c2			; RENAME
  1223  98f0 20c78e             	jsr mli
  1224  98f3 f003               	beq +
  1225  98f5 4c108f             	jmp ferr
  1226  98f8 3b                 +	tsc
  1227  98f9 18                 	clc
  1228  98fa 698400             	adc #132
  1229  98fd 1b                 	tcs
  1230  98fe 60                 	rts
  1231                          
  1232                          ; MKDIR path$: make a directory
  1233                          st_mkdir:
  1234  98ff 3b                 	tsc				; 66 bytes: the path
  1235  9900 38                 	sec
  1236  9901 e94200             	sbc #66
  1237  9904 1b                 	tcs
  1238  9905 203b94             	jsr fi_sa1
  1239  9908 206e90             	jsr getpath
  1240  990b a90f00             	lda #$0f			; DIR
  1241  990e 8504               	sta d1
  1242  9910 a90d00             	lda #$0d
  1243  9913 8508               	sta d2
  1244  9915 20fa90             	jsr create
  1245  9918 d003               	bne +
  1246  991a 4c4698             	jmp fi_drop
  1247  991d 4c108f             +	jmp ferr
  1248                          
  1249                          ; RMDIR path$: delete an empty directory (Path not found if it isn't a directory)
  1250                          st_rmdir:
  1251  9920 3b                 	tsc				; 66 bytes: the path
  1252  9921 38                 	sec
  1253  9922 e94200             	sbc #66
  1254  9925 1b                 	tcs
  1255  9926 203b94             	jsr fi_sa1
  1256  9929 206e90             	jsr getpath
  1257  992c a90a00             	lda #$0a
  1258  992f 8f000f00           	sta+3 FT
  1259  9933 a20100             	ldx #1
  1260  9936 20038f             	jsr put24
  1261  9939 a9c400             	lda #$c4			; GET_FILE_INFO
  1262  993c 20c78e             	jsr mli
  1263  993f f003               	beq +
  1264  9941 4c108f             	jmp ferr
  1265  9944 af080f00           +	lda+3 FT+8			; the storage type
  1266  9948 29ff00             	and #$00ff
  1267  994b c90d00             	cmp #$0d
  1268  994e d00b               	bne @pn
  1269  9950 a9c100             	lda #$c1			; DESTROY
  1270  9953 8510               	sta d4
  1271  9955 209a98             	jsr fi_call1x
  1272  9958 4c4698             	jmp fi_drop
  1273                          @pn:
  1274  995b a92c004ce31c       	+ERROR E_PN
  1275                          
  1276                          ; CATALOG [path$]: as the filer's C command (the prefix's directory if no path)
  1277                          st_catalog:
  1278  9961 3b                 	tsc				; 66 bytes: the path
  1279  9962 38                 	sec
  1280  9963 e94200             	sbc #66
  1281  9966 1b                 	tcs
  1282  9967 6424               	stz a1
  1283  9969 6426               	stz a1+2
  1284  996b 20bf90             	jsr stmtend
  1285  996e f006               	beq @p
  1286  9970 203b94             	jsr fi_sa1
  1287  9973 206e90             	jsr getpath
  1288                          @p:
  1289  9976 200f0e             	jsr col0
  1290  9979 a524               	lda a1
  1291  997b a626               	ldx a1+2
  1292  997d 22201000           	jsl MLI_CATALOG
  1293  9981 29ff00             	and #$00ff
  1294  9984 8500               	sta d0
  1295  9986 6402               	stz d0+2
  1296  9988 d003               	bne +
  1297  998a 4c4698             	jmp fi_drop
  1298  998d 4c108f             +	jmp ferr
  1299                          
  1300                          ; FILER: the ROM filer's command line; back here when it quits
  1301                          st_filer:
  1302  9990 200f0e             	jsr col0
  1303  9993 22181000           	jsl MLI_FILER
  1304  9997 60                 	rts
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
  1315  9998 3b                 	tsc				; 132 bytes: SAVETEMP's path, then the path
  1316  9999 38                 	sec
  1317  999a e98400             	sbc #132
  1318  999d 1b                 	tcs
  1319  999e 203b94             	jsr fi_sa1
  1320  99a1 20589b             	jsr sv_a1p
  1321  99a4 206e90             	jsr getpath
  1322  99a7 203b94             	jsr fi_sa1			; a final / is allowed
  1323  99aa 20589b             	jsr sv_a1p
  1324  99ad a724               	lda [a1]
  1325  99af 29ff00             	and #$00ff
  1326  99b2 c90200             	cmp #2
  1327  99b5 9014               	bcc +
  1328  99b7 a8                 	tay
  1329  99b8 b724               	lda [a1],y
  1330  99ba 29ff00             	and #$00ff
  1331  99bd c92f00             	cmp #'/'
  1332  99c0 d009               	bne +
  1333  99c2 e220               	+A8
  1334  99c4 a724               	lda [a1]
  1335  99c6 3a                 	dec
  1336  99c7 8724               	sta [a1]
  1337  99c9 c220               	+A16
  1338  99cb 20c66b             +	jsr pklen			; D3 = the lines' length, D4 the pack's
  1339  99ce 208aa1             	jsr lsroom
  1340  99d1 a01c00b7388524c8...	+LDD32 D_STRTOP,a1		; the pack goes in the free memory
  1341  99de 20076c             	jsr packto
  1342  99e1 a9fc00851ca90000...	+LDI32 $fc,d7			; BAS
  1343                          	; fall into savecommon
  1344                          
  1345                          ; (SAVE, SAVETEXT, in their 132 byte frame: SAVETEMP's path, then the path) write the D4
  1346                          ; bytes at D_STRTOP as the file, type D7: through SAVETEMP in the same directory, which
  1347                          ; is then renamed to the name (a file there before is replaced; a directory: File
  1348                          ; already exists)
  1349                          savecommon:
  1350  99eb a90a00             	lda #$0a			; GET_FILE_INFO: not a directory
  1351  99ee 8f000f00           	sta+3 FT
  1352  99f2 203b94             	jsr fi_sa1
  1353  99f5 20589b             	jsr sv_a1p
  1354  99f8 a20100             	ldx #1
  1355  99fb 20038f             	jsr put24
  1356  99fe a9c400             	lda #$c4
  1357  9a01 20c78e             	jsr mli
  1358  9a04 f008               	beq @gi
  1359  9a06 c94600             	cmp #$46			; (not there is fine)
  1360  9a09 f01e               	beq @tp
  1361  9a0b 4c108f             	jmp ferr
  1362                          @gi:
  1363  9a0e af080f00           	lda+3 FT+8
  1364  9a12 29ff00             	and #$00ff
  1365  9a15 c90d00             	cmp #$0d
  1366  9a18 f005               	beq @fe
  1367  9a1a c90f00             	cmp #$0f
  1368  9a1d d00a               	bne @tp
  1369                          @fe:
  1370  9a1f a94700             	lda #$47			; a directory: File already exists
  1371  9a22 8500               	sta d0
  1372  9a24 6402               	stz d0+2
  1373  9a26 4c108f             	jmp ferr
  1374                          @tp:
  1375  9a29 203b94             	jsr fi_sa1			; SAVETEMP's path: the path's directory (up to its
  1376  9a2c a524               	lda a1				; last /), then the name
  1377  9a2e 18                 	clc
  1378  9a2f 694200             	adc #66
  1379  9a32 8520               	sta a0
  1380  9a34 6422               	stz a0+2
  1381  9a36 a720               	lda [a0]
  1382  9a38 29ff00             	and #$00ff
  1383  9a3b a8                 	tay
  1384                          @ld:
  1385  9a3c c00000             	cpy #0
  1386  9a3f f00d               	beq @ld2
  1387  9a41 b720               	lda [a0],y
  1388  9a43 29ff00             	and #$00ff
  1389  9a46 c92f00             	cmp #'/'
  1390  9a49 f003               	beq @ld2
  1391  9a4b 88                 	dey
  1392  9a4c 80ee               	bra @ld
  1393                          @ld2:
  1394  9a4e 8404               	sty d1
  1395  9a50 98                 	tya
  1396  9a51 18                 	clc
  1397  9a52 690800             	adc #8
  1398  9a55 c94100             	cmp #65
  1399  9a58 900a               	bcc +
  1400  9a5a a94000             	lda #$40			; too long: Bad file name
  1401  9a5d 8500               	sta d0
  1402  9a5f 6402               	stz d0+2
  1403  9a61 4c108f             	jmp ferr
  1404  9a64 8508               +	sta d2
  1405  9a66 a00000             	ldy #0
  1406                          @c0:
  1407  9a69 c404               	cpy d1
  1408  9a6b f00b               	beq @c1
  1409  9a6d c8                 	iny
  1410  9a6e e220               	+A8
  1411  9a70 b720               	lda [a0],y
  1412  9a72 9724               	sta [a1],y
  1413  9a74 c220               	+A16
  1414  9a76 80f1               	bra @c0
  1415                          @c1:
  1416  9a78 a20000             	ldx #0
  1417                          @c2:
  1418  9a7b e00800             	cpx #8
  1419  9a7e f00d               	beq @c3
  1420  9a80 c8                 	iny
  1421  9a81 e220               	+A8
  1422  9a83 bd619b             	lda savetemp,x
  1423  9a86 9724               	sta [a1],y
  1424  9a88 c220               	+A16
  1425  9a8a e8                 	inx
  1426  9a8b 80ee               	bra @c2
  1427                          @c3:
  1428  9a8d e220               	+A8
  1429  9a8f a508               	lda d2
  1430  9a91 8724               	sta [a1]
  1431  9a93 c220               	+A16
  1432  9a95 a90100             	lda #1				; DESTROY one left behind (not there is fine)
  1433  9a98 8f000f00           	sta+3 FT
  1434  9a9c a20100             	ldx #1
  1435  9a9f 20038f             	jsr put24
  1436  9aa2 a9c100             	lda #$c1
  1437  9aa5 20c78e             	jsr mli
  1438  9aa8 f008               	beq +
  1439  9aaa c94600             	cmp #$46
  1440  9aad f003               	beq +
  1441  9aaf 4c108f             	jmp ferr
  1442  9ab2 203b94             +	jsr fi_sa1
  1443  9ab5 a51c               	lda d7				; the file type
  1444  9ab7 8504               	sta d1
  1445  9ab9 6406               	stz d1+2
  1446  9abb a901008508a90000...	+LDI32 1,d2
  1447  9ac5 20fa90             	jsr create
  1448  9ac8 f003               	beq +
  1449  9aca 4c108f             	jmp ferr
  1450  9acd 203b94             +	jsr fi_sa1
  1451  9ad0 20c4a1             	jsr lsopen
  1452  9ad3 d060               	bne @fail
  1453  9ad5 a01c00b7388528c8...	+LDD32 D_STRTOP,a2
  1454  9ae2 a9cb01             	lda #$1cb			; WRITE (and CLOSE), errors back here
  1455  9ae5 20f8a1             	jsr lsxfer
  1456  9ae8 d04b               	bne @fail
  1457  9aea a90100             	lda #1				; DESTROY the old file (not there is fine)
  1458  9aed 8f000f00           	sta+3 FT
  1459  9af1 203b94             	jsr fi_sa1
  1460  9af4 20589b             	jsr sv_a1p
  1461  9af7 a20100             	ldx #1
  1462  9afa 20038f             	jsr put24
  1463  9afd a9c100             	lda #$c1
  1464  9b00 20c78e             	jsr mli
  1465  9b03 f005               	beq +
  1466  9b05 c94600             	cmp #$46
  1467  9b08 d02b               	bne @fail
  1468  9b0a a90200             +	lda #2				; RENAME SAVETEMP to the name (if that fails, the
  1469  9b0d 8f000f00           	sta+3 FT			; program is in SAVETEMP)
  1470  9b11 203b94             	jsr fi_sa1
  1471  9b14 a20100             	ldx #1
  1472  9b17 20038f             	jsr put24
  1473  9b1a 20589b             	jsr sv_a1p
  1474  9b1d a20400             	ldx #4
  1475  9b20 20038f             	jsr put24
  1476  9b23 a9c200             	lda #$c2
  1477  9b26 20c78e             	jsr mli
  1478  9b29 f003               	beq +
  1479  9b2b 4c108f             	jmp ferr
  1480  9b2e 3b                 +	tsc
  1481  9b2f 18                 	clc
  1482  9b30 698400             	adc #132
  1483  9b33 1b                 	tcs
  1484  9b34 60                 	rts
  1485                          @fail:
  1486  9b35 203b94             	jsr fi_sa1			; DESTROY SAVETEMP, then the error
  1487  9b38 d402d400           	+PUSH32 d0
  1488  9b3c a90100             	lda #1
  1489  9b3f 8f000f00           	sta+3 FT
  1490  9b43 a20100             	ldx #1
  1491  9b46 20038f             	jsr put24
  1492  9b49 a9c100             	lda #$c1
  1493  9b4c 20c78e             	jsr mli
  1494  9b4f 688500688502       	+POP32 d0
  1495  9b55 4c108f             	jmp ferr
  1496                          
  1497                          ; A1 += 66: from SAVETEMP's path to the path (st_save's stack frame)
  1498                          sv_a1p:
  1499  9b58 a524               	lda a1
  1500  9b5a 18                 	clc
  1501  9b5b 694200             	adc #66
  1502  9b5e 8524               	sta a1
  1503  9b60 60                 	rts
  1504                          savetemp:
  1505  9b61 5341564554454d50   	!tx "SAVETEMP"
  1506                          
  1507                          ; SAVETEXT path$: the program as a text file (TXT): as LIST shows it, each line ending
  1508                          ; with a return. Saved as SAVE does (through SAVETEMP)
  1509                          st_savetext:
  1510  9b69 3b                 	tsc				; (the same frame as SAVE's)
  1511  9b6a 38                 	sec
  1512  9b6b e98400             	sbc #132
  1513  9b6e 1b                 	tcs
  1514  9b6f 203b94             	jsr fi_sa1
  1515  9b72 20589b             	jsr sv_a1p
  1516  9b75 206e90             	jsr getpath
  1517  9b78 203b94             	jsr fi_sa1			; a final / is allowed
  1518  9b7b 20589b             	jsr sv_a1p
  1519  9b7e a724               	lda [a1]
  1520  9b80 29ff00             	and #$00ff
  1521  9b83 c90200             	cmp #2
  1522  9b86 9014               	bcc +
  1523  9b88 a8                 	tay
  1524  9b89 b724               	lda [a1],y
  1525  9b8b 29ff00             	and #$00ff
  1526  9b8e c92f00             	cmp #'/'
  1527  9b91 d009               	bne +
  1528  9b93 e220               	+A8
  1529  9b95 a724               	lda [a1]
  1530  9b97 3a                 	dec
  1531  9b98 8724               	sta [a1]
  1532  9b9a c220               	+A16
  1533  9b9c 208167             +	jsr mltlen			; D4 = the listing's length, with its zero
  1534  9b9f 208aa1             	jsr lsroom
  1535  9ba2 a01c00b7388524c8...	+LDD32 D_STRTOP,a1		; the listing goes in the free memory
  1536  9baf 20a567             	jsr mlistto
  1537  9bb2 a510d002c612c610   	+DEC32 d4			; (not the zero)
  1538  9bba a01c00b7388520c8...	+LDD32 D_STRTOP,a0		; line feeds become returns
  1539  9bc7 a5108540a5128542   	+MOV32 d4,t0
  1540  9bcf a5400542           -	+TST32 t0
  1541  9bd3 f022               	beq +
  1542  9bd5 a720               	lda [a0]
  1543  9bd7 29ff00             	and #$00ff
  1544  9bda c90a00             	cmp #10
  1545  9bdd d008               	bne ++
  1546  9bdf e220               	+A8
  1547  9be1 a90d               	lda #13
  1548  9be3 8720               	sta [a0]
  1549  9be5 c220               	+A16
  1550  9be7 e620d002e622       ++	+INC32 a0
  1551  9bed a540d002c642c640   	+DEC32 t0
  1552  9bf5 80d8               	bra -
  1553  9bf7 a90400851ca90000...+	+LDI32 $04,d7			; TXT
  1554  9c01 4ceb99             	jmp savecommon
  1555                          
  1556                          ; LOADTEXT path$: replace the program with a text file (TXT; SAVETEXT's, or any): it's
  1557                          ; taken in a line at a time as INGEST does (numbered lines go in, blank lines are skipped;
  1558                          ; lines end with a return, a line feed or both). The variables are cleared and the files
  1559                          ; closed; a running program stops. Lines can be up to LTMAX characters (else Line too
  1560                          ; long). A file that isn't TXT: Bad file mode
  1561                          st_loadtext:
  1562  9c04 3b                 	tsc				; 68 bytes: the path, then (67,s) the last line ended
  1563  9c05 38                 	sec				; with a return
  1564  9c06 e94400             	sbc #68
  1565  9c09 1b                 	tcs
  1566  9c0a 203b94             	jsr fi_sa1
  1567  9c0d 206e90             	jsr getpath
  1568  9c10 a90a00             	lda #$0a			; GET_FILE_INFO: is it a text file?
  1569  9c13 8f000f00           	sta+3 FT
  1570  9c17 a20100             	ldx #1
  1571  9c1a 20038f             	jsr put24
  1572  9c1d a9c400             	lda #$c4
  1573  9c20 20c78e             	jsr mli
  1574  9c23 f003               	beq +
  1575  9c25 4c108f             	jmp ferr
  1576  9c28 af050f00           +	lda+3 FT+5
  1577  9c2c 29ff00             	and #$00ff
  1578  9c2f c90400             	cmp #$04
  1579  9c32 d00c               	bne @bm
  1580  9c34 af080f00           	lda+3 FT+8
  1581  9c38 29ff00             	and #$00ff
  1582  9c3b c90d00             	cmp #$0d
  1583  9c3e 9006               	bcc +
  1584                          @bm:
  1585  9c40 a922004ce31c       	+ERROR E_BM
  1586  9c46 203b94             +	jsr fi_sa1
  1587  9c49 20c4a1             	jsr lsopen
  1588  9c4c f003               	beq +
  1589  9c4e 4c108f             	jmp ferr
  1590  9c51 a514               +	lda d5
  1591  9c53 a0f907e2209738c2...	+STDB D_LSREF			; (an error now closes it: lsabort)
  1592  9c5c a90300             	lda #3				; NEWLINE: a READ stops at $08-$0F (CR, LF ... tab)
  1593  9c5f 8f000f00           	sta+3 FT
  1594  9c63 e220               	+A8
  1595  9c65 a514               	lda d5
  1596  9c67 8f010f00           	sta+3 FT+1
  1597  9c6b a9f8               	lda #$f8
  1598  9c6d 8f020f00           	sta+3 FT+2
  1599  9c71 a908               	lda #$08
  1600  9c73 8f030f00           	sta+3 FT+3
  1601  9c77 c220               	+A16
  1602  9c79 a9c900             	lda #$c9
  1603  9c7c 20c78e             	jsr mli
  1604  9c7f f003               	beq +
  1605  9c81 4c108f             	jmp ferr
  1606  9c84 20bb0c             +	jsr do_new			; the old program goes
  1607  9c87 a0d807a900009738...	+CLRD32 D_INGN
  1608  9c93 a0dc07a900009738...	+CLRD32 D_INGL
  1609  9c9f a90000             	lda #0
  1610  9ca2 8343               	sta 67,s
  1611                          @line:
  1612  9ca4 640c               	stz d3				; a line into MLI_LTBUF: its length
  1613                          @rd:
  1614  9ca6 a9ff07             	lda #LTMAX
  1615  9ca9 38                 	sec
  1616  9caa e50c               	sbc d3
  1617  9cac d006               	bne +
  1618  9cae a914004ce31c       	+ERROR E_LL			; full, and no end yet
  1619  9cb4 8508               +	sta d2
  1620  9cb6 a90400             	lda #4				; READ (ingline changes D5: the ref is in D_LSREF)
  1621  9cb9 8f000f00           	sta+3 FT
  1622  9cbd a0f907b73829ff00   	+LDDB D_LSREF
  1623  9cc5 e220               	+A8
  1624  9cc7 8f010f00           	sta+3 FT+1
  1625  9ccb a917               	lda #MLI_LTBUF >> 16
  1626  9ccd 8f040f00           	sta+3 FT+4
  1627  9cd1 c220               	+A16
  1628  9cd3 a900a8             	lda #MLI_LTBUF & $ffff
  1629  9cd6 18                 	clc
  1630  9cd7 650c               	adc d3
  1631  9cd9 8f020f00           	sta+3 FT+2
  1632  9cdd a508               	lda d2
  1633  9cdf 8f050f00           	sta+3 FT+5
  1634  9ce3 a9ca00             	lda #$ca
  1635  9ce6 20c78e             	jsr mli
  1636  9ce9 f00e               	beq @got
  1637  9ceb c94c00             	cmp #$4c
  1638  9cee f003               	beq +
  1639  9cf0 4c108f             	jmp ferr
  1640  9cf3 a50c               +	lda d3
  1641  9cf5 f05f               	beq @eof			; the end, after a whole line
  1642  9cf7 8036               	bra @end			; the last line, without an end
  1643                          @got:
  1644  9cf9 af070f00           	lda+3 FT+7
  1645  9cfd 18                 	clc
  1646  9cfe 650c               	adc d3
  1647  9d00 850c               	sta d3
  1648  9d02 aa                 	tax
  1649  9d03 ca                 	dex
  1650  9d04 bf00a817           	lda+3 MLI_LTBUF,x		; what it stopped at
  1651  9d08 29ff00             	and #$00ff
  1652  9d0b c90d00             	cmp #13
  1653  9d0e f016               	beq @cr
  1654  9d10 c90a00             	cmp #10
  1655  9d13 d091               	bne @rd				; a tab or the like (or the end of the file): read on
  1656  9d15 c60c               	dec d3				; a line feed: right after a return it ends nothing
  1657  9d17 a343               	lda 67,s
  1658  9d19 f014               	beq @end
  1659  9d1b a90000             	lda #0
  1660  9d1e 8343               	sta 67,s
  1661  9d20 a50c               	lda d3
  1662  9d22 f080               	beq @line
  1663  9d24 8009               	bra @end
  1664                          @cr:
  1665  9d26 c60c               	dec d3
  1666  9d28 a90100             	lda #1
  1667  9d2b 8343               	sta 67,s
  1668  9d2d 8005               	bra @end1
  1669                          @end:
  1670  9d2f a90000             	lda #0
  1671  9d32 8343               	sta 67,s
  1672                          @end1:
  1673  9d34 a60c               	ldx d3
  1674  9d36 e220               	+A8
  1675  9d38 a900               	lda #0
  1676  9d3a 9f00a817           	sta+3 MLI_LTBUF,x
  1677  9d3e c220               	+A16
  1678  9d40 a0dc07             	ldy #D_INGL
  1679  9d43 208f6a             	jsr pk_incd
  1680  9d46 a900a88528a91700...	+LDI32 MLI_LTBUF,a2
  1681  9d50 201969             	jsr ingline
  1682  9d53 824eff             	brl @line
  1683                          @eof:
  1684  9d56 a0f907b73829ff00   	+LDDB D_LSREF
  1685  9d5e 8514               	sta d5
  1686  9d60 6416               	stz d5+2
  1687  9d62 a90000             	lda #0
  1688  9d65 a0f907e2209738c2...	+STDB D_LSREF
  1689  9d6e 209ca2             	jsr lsclose
  1690  9d71 f003               	beq +
  1691  9d73 4c108f             	jmp ferr
  1692  9d76 209e6a             +	jsr pk_clr
  1693  9d79 3b                 	tsc
  1694  9d7a 18                 	clc
  1695  9d7b 694400             	adc #68
  1696  9d7e 1b                 	tcs
  1697  9d7f 4c6004             	jmp ready
  1698                          
  1699                          ; EDIT: the program in the screen editor (docs/editor.md), as LIST shows it; when the
  1700                          ; editor ends, the text becomes the program, a line at a time as INGEST takes it (a line
  1701                          ; that has an error: the error is shown, and the next line goes on). The variables are
  1702                          ; cleared and the files closed; a running program stops. The text is in the free memory
  1703                          ; while it's edited (the editor can use all of it), and at the top of memory while it's
  1704                          ; taken in (MEMTOP is lowered below it, so the new program can't reach it)
  1705                          st_edit:
  1706  9d82 af281000           	lda+3 EDVEC			; is there an editor? (JML to "IMLEDITR" at +8)
  1707  9d86 29ff00             	and #$00ff
  1708  9d89 c95c00             	cmp #$5c
  1709  9d8c d068               	bne @du
  1710  9d8e af291000           	lda+3 EDVEC+1
  1711  9d92 8520               	sta a0
  1712  9d94 af2b1000           	lda+3 EDVEC+3
  1713  9d98 29ff00             	and #$00ff
  1714  9d9b 8522               	sta a0+2
  1715  9d9d a00800             	ldy #8
  1716  9da0 a20000             	ldx #0
  1717  9da3 e220               	+A8
  1718  9da5 b720               -	lda [a0],y
  1719  9da7 dd5b9f             	cmp edsig,x
  1720  9daa d048               	bne @du8
  1721  9dac c8                 	iny
  1722  9dad e8                 	inx
  1723  9dae e00800             	cpx #8
  1724  9db1 90f2               	bcc -
  1725  9db3 c220               	+A16
  1726  9db5 20db0c             	jsr clear_all
  1727  9db8 208167             	jsr mltlen			; D4 = the listing's length, with its zero
  1728  9dbb a01c00b7388524c8...	+LDD32 D_STRTOP,a1		; the free memory: the editor's buffer
  1729  9dc8 a00c00b7388514c8...	+LDD32 D_MEMTOP,d5
  1730  9dd5 38a514e5248514a5...	+SUB32 a1,d5			; its size
  1731  9de2 a516c512d004a514...	+CMP32 d4,d5
  1732  9dec b00e               	bcs +
  1733  9dee a901004ce31c       	+ERROR E_OM
  1734                          @du8:
  1735  9df4 c220               	+A16
  1736                          @du:
  1737  9df6 a92a004ce31c       	+ERROR E_DU
  1738  9dfc d426d424           +	+PUSH32 a1
  1739  9e00 20a567             	jsr mlistto
  1740  9e03 688520688522       	+POP32 a0
  1741  9e09 d422d420           	+PUSH32 a0
  1742  9e0d a720               -	lda [a0]			; line feeds become returns
  1743  9e0f 29ff00             	and #$00ff
  1744  9e12 f015               	beq +
  1745  9e14 c90a00             	cmp #10
  1746  9e17 d008               	bne ++
  1747  9e19 e220               	+A8
  1748  9e1b a90d               	lda #13
  1749  9e1d 8720               	sta [a0]
  1750  9e1f c220               	+A16
  1751  9e21 e620d002e622       ++	+INC32 a0
  1752  9e27 80e4               	bra -
  1753  9e29 68852868852a       +	+POP32 a2			; the table (at FT): the buffer, its size, the length
  1754  9e2f a528               	lda a2
  1755  9e31 8f000f00           	sta+3 FT
  1756  9e35 e220               	+A8
  1757  9e37 a52a               	lda a2+2
  1758  9e39 8f020f00           	sta+3 FT+2
  1759  9e3d c220               	+A16
  1760  9e3f a514               	lda d5
  1761  9e41 8f030f00           	sta+3 FT+3
  1762  9e45 e220               	+A8
  1763  9e47 a516               	lda d5+2
  1764  9e49 8f050f00           	sta+3 FT+5
  1765  9e4d c220               	+A16
  1766  9e4f d42ad428           	+PUSH32 a2
  1767  9e53 22281000           	jsl EDVEC
  1768  9e57 000f00             	!24 FT
  1769  9e5a af060f00           	lda+3 FT+6			; the length
  1770  9e5e 8510               	sta d4
  1771  9e60 af080f00           	lda+3 FT+8
  1772  9e64 29ff00             	and #$00ff
  1773  9e67 8512               	sta d4+2
  1774  9e69 68852868852a       	+POP32 a2			; the text
  1775  9e6f 20bb0c             	jsr do_new
  1776  9e72 a00c00b738852cc8...	+LDD32 D_MEMTOP,a3		; the text (and its zero) to the top of memory
  1777  9e7f 38a52ce510852ca5...	+SUB32 d4,a3
  1778  9e8c a52cd002c62ec62c   	+DEC32 a3
  1779  9e94 a52c               	lda a3
  1780  9e96 29feff             	and #$fffe
  1781  9e99 852c               	sta a3
  1782  9e9b a52c8524a52e8526   	+MOV32 a3,a1
  1783  9ea3 a5108504a5128506   	+MOV32 d4,d1
  1784  9eab e604d002e606       	+INC32 d1
  1785  9eb1 a526c52ad004a524...	+CMP32 a2,a1
  1786  9ebb f002               	beq @dn
  1787  9ebd b024               	bcs @up
  1788                          @dn:
  1789  9ebf e220               	+A8
  1790  9ec1 a728               	lda [a2]
  1791  9ec3 8724               	sta [a1]
  1792  9ec5 c220               	+A16
  1793  9ec7 e628d002e62a       	+INC32 a2
  1794  9ecd e624d002e626       	+INC32 a1
  1795  9ed3 a504d002c606c604   	+DEC32 d1
  1796  9edb a5040506           	+TST32 d1
  1797  9edf d0de               	bne @dn
  1798  9ee1 8040               	bra @moved
  1799                          @up:
  1800  9ee3 18a52865048528a5...	+ADD32 d1,a2
  1801  9ef0 18a52465048524a5...	+ADD32 d1,a1
  1802  9efd a528d002c62ac628   -	+DEC32 a2
  1803  9f05 a524d002c626c624   	+DEC32 a1
  1804  9f0d e220               	+A8
  1805  9f0f a728               	lda [a2]
  1806  9f11 8724               	sta [a1]
  1807  9f13 c220               	+A16
  1808  9f15 a504d002c606c604   	+DEC32 d1
  1809  9f1d a5040506           	+TST32 d1
  1810  9f21 d0da               	bne -
  1811                          @moved:
  1812  9f23 a0fa07a52c9738c8...	+STD32 a3,D_EDP
  1813  9f30 a00c00a52c9738c8...	+STD32 a3,D_MEMTOP		; (the variables and temporaries stay under it)
  1814  9f3d 20db0c             	jsr clear_all
  1815  9f40 a0d807a900009738...	+CLRD32 D_INGN
  1816  9f4c a0dc07a900009738...	+CLRD32 D_INGL
  1817  9f58 4c639f             	jmp edline
  1818                          edsig:
  1819  9f5b 494d4c4544495452   	!tx "IMLEDITR"
  1820                          
  1821                          ; take in the edited text's lines from D_EDP (an error comes back here, at ederr)
  1822                          edline:
  1823  9f63 a0fa07b7388528c8...	+LDD32 D_EDP,a2
  1824  9f70 a728               	lda [a2]
  1825  9f72 29ff00             	and #$00ff
  1826  9f75 f00e               	beq @done
  1827  9f77 a0dc07             	ldy #D_INGL
  1828  9f7a 208f6a             	jsr pk_incd
  1829  9f7d 201969             	jsr ingline			; -> A2 at the line's end
  1830  9f80 20c29f             	jsr edeol
  1831  9f83 80de               	bra edline
  1832                          @done:
  1833  9f85 a0fa07a900009738...	+CLRD32 D_EDP			; memory as it was
  1834  9f91 209a9f             	jsr edmemtop
  1835  9f94 209e6a             	jsr pk_clr
  1836  9f97 4c6004             	jmp ready
  1837                          
  1838                          ; D_MEMTOP from HIMEM again (HIMEM+1, even)
  1839                          edmemtop:
  1840  9f9a a00800b7388500c8...	+LDD32 D_HIMEM,d0
  1841  9fa7 e600d002e602       	+INC32 d0
  1842  9fad a500               	lda d0
  1843  9faf 29feff             	and #$fffe
  1844  9fb2 8500               	sta d0
  1845  9fb4 a00c00a5009738c8...	+STD32 d0,D_MEMTOP
  1846  9fc1 60                 	rts
  1847                          
  1848                          ; past the line's end at A2 (a return, a line feed, or both) -> D_EDP
  1849                          edeol:
  1850  9fc2 a728               	lda [a2]
  1851  9fc4 29ff00             	and #$00ff
  1852  9fc7 f01b               	beq @s
  1853  9fc9 e628d002e62a       	+INC32 a2
  1854  9fcf c90d00             	cmp #13
  1855  9fd2 d010               	bne @s
  1856  9fd4 a728               	lda [a2]
  1857  9fd6 29ff00             	and #$00ff
  1858  9fd9 c90a00             	cmp #10
  1859  9fdc d006               	bne @s
  1860  9fde e628d002e62a       	+INC32 a2
  1861                          @s:
  1862  9fe4 a0fa07a5289738c8...	+STD32 a2,D_EDP
  1863  9ff1 60                 	rts
  1864                          
  1865                          ; an error (A) in the line of the edited text at D_EDP: shown with the line's number in
  1866                          ; the text, and on to the next line
  1867                          ederr:
  1868  9ff2 851c               	sta d7
  1869  9ff4 204c05             	jsr toplevel
  1870  9ff7 200f0e             	jsr col0
  1871  9ffa a93f00             	lda #'?'
  1872  9ffd 208f19             	jsr tk_putc
  1873  a000 a51c               	lda d7
  1874  a002 a26c1e             	ldx #errmsgs
  1875  a005 208d13             	jsr tk_putn
  1876  a008 20190e             	jsr pstr
  1877  a00b 206572726f722069...	!tx " error in line ",0
  1878  a01b 64006402           	+CLR32 d0
  1879  a01f a0dc07b7388504c8...	+LDD32 D_INGL,d1
  1880  a02c 20f20e             	jsr pint
  1881  a02f 20190e             	jsr pstr
  1882  a032 206f662074686520...	!tx " of the text",0
  1883  a03f 20fc0d             	jsr crlf
  1884  a042 a0fa07b7388528c8...	+LDD32 D_EDP,a2			; the rest of the line
  1885  a04f a728               -	lda [a2]
  1886  a051 29ff00             	and #$00ff
  1887  a054 f012               	beq +
  1888  a056 c90d00             	cmp #13
  1889  a059 f00d               	beq +
  1890  a05b c90a00             	cmp #10
  1891  a05e f008               	beq +
  1892  a060 e628d002e62a       	+INC32 a2
  1893  a066 80e7               	bra -
  1894  a068 20c29f             +	jsr edeol
  1895  a06b 4c639f             	jmp edline
  1896                          
  1897                          ; an error stopped LOADTEXT while it had its file open: close it
  1898                          lsabort:
  1899  a06e a0f907b73829ff00   	+LDDB D_LSREF
  1900  a076 f013               	beq +
  1901  a078 8514               	sta d5
  1902  a07a 6416               	stz d5+2
  1903  a07c a90000             	lda #0
  1904  a07f a0f907e2209738c2...	+STDB D_LSREF
  1905  a088 209ca2             	jsr lsclose
  1906  a08b 60                 +	rts
  1907                          
  1908                          ; LOAD path$: replace the program with a BAS file SAVE made (as UNPACK: the variables are
  1909                          ; cleared and the files closed; a running program stops). A file of another type is a Bad
  1910                          ; file mode
  1911                          st_load:
  1912  a08c 3b                 	tsc				; 66 bytes: the path
  1913  a08d 38                 	sec
  1914  a08e e94200             	sbc #66
  1915  a091 1b                 	tcs
  1916  a092 203b94             	jsr fi_sa1
  1917  a095 206e90             	jsr getpath
  1918  a098 a90a00             	lda #$0a			; GET_FILE_INFO: is it a BAS file?
  1919  a09b 8f000f00           	sta+3 FT
  1920  a09f a20100             	ldx #1
  1921  a0a2 20038f             	jsr put24
  1922  a0a5 a9c400             	lda #$c4
  1923  a0a8 20c78e             	jsr mli
  1924  a0ab f003               	beq +
  1925  a0ad 4c108f             	jmp ferr
  1926  a0b0 af050f00           +	lda+3 FT+5
  1927  a0b4 29ff00             	and #$00ff
  1928  a0b7 c9fc00             	cmp #$fc
  1929  a0ba f006               	beq +
  1930  a0bc a922004ce31c       	+ERROR E_BM
  1931  a0c2 203b94             +	jsr fi_sa1
  1932  a0c5 20c4a1             	jsr lsopen
  1933  a0c8 f003               	beq +
  1934  a0ca 4c108f             	jmp ferr
  1935  a0cd a90200             +	lda #2				; GET_EOF: its length -> D4
  1936  a0d0 8f000f00           	sta+3 FT
  1937  a0d4 a514               	lda d5
  1938  a0d6 e220               	+A8
  1939  a0d8 8f010f00           	sta+3 FT+1
  1940  a0dc c220               	+A16
  1941  a0de a9d100             	lda #$d1
  1942  a0e1 20c78e             	jsr mli
  1943  a0e4 f003               	beq +
  1944  a0e6 828800             	brl @ce
  1945  a0e9 af020f00           +	lda+3 FT+2
  1946  a0ed 8510               	sta d4
  1947  a0ef af040f00           	lda+3 FT+4
  1948  a0f3 29ff00             	and #$00ff
  1949  a0f6 8512               	sta d4+2
  1950  a0f8 a02000b7388540c8...	+LDD32 D_TMPPTR,t0		; room for it in the free memory?
  1951  a105 a01c00b7388544c8...	+LDD32 D_STRTOP,t1
  1952  a112 38a540e5448540a5...	+SUB32 t1,t0
  1953  a11f a542c512d004a540...	+CMP32 d4,t0
  1954  a129 9056               	bcc @om
  1955  a12b a01c00b7388528c8...	+LDD32 D_STRTOP,a2
  1956  a138 a9ca00             	lda #$ca			; READ
  1957  a13b 20f8a1             	jsr lsxfer
  1958  a13e f003               	beq +
  1959  a140 4c108f             	jmp ferr
  1960  a143 a01c00b7388528c8...+	+LDD32 D_STRTOP,a2
  1961  a150 a528851ca52a851e   	+MOV32 a2,d7
  1962  a158 18a51c6510851ca5...	+ADD32 d4,d7			; (the pack can't go past what was read)
  1963  a165 3b                 	tsc
  1964  a166 18                 	clc
  1965  a167 694200             	adc #66
  1966  a16a 1b                 	tcs
  1967  a16b 20ae6c             	jsr unpackfrom
  1968  a16e 4c6004             	jmp ready
  1969                          @ce:
  1970  a171 d402d400           	+PUSH32 d0			; an error with the file open: close it first
  1971  a175 209ca2             	jsr lsclose
  1972  a178 688500688502       	+POP32 d0
  1973  a17e 4c108f             	jmp ferr
  1974                          @om:
  1975  a181 209ca2             	jsr lsclose
  1976  a184 a901004ce31c       	+ERROR E_OM
  1977                          
  1978                          ; is there room for D4.L bytes in the free memory (from D_STRTOP up to the temporary
  1979                          ; strings)? Out of memory if not
  1980                          lsroom:
  1981  a18a a02000b7388540c8...	+LDD32 D_TMPPTR,t0
  1982  a197 a01c00b7388544c8...	+LDD32 D_STRTOP,t1
  1983  a1a4 38a540e5448540a5...	+SUB32 t1,t0
  1984  a1b1 a542c512d004a540...	+CMP32 d4,t0
  1985  a1bb b006               	bcs +
  1986  a1bd a901004ce31c       	+ERROR E_OM
  1987  a1c3 60                 +	rts
  1988                          
  1989                          ; OPEN the counted path at A1 with the LOAD/SAVE I/O buffer -> D5 = the ref_num, D0 = the
  1990                          ; error (Z set if none)
  1991                          lsopen:
  1992  a1c4 a90300             	lda #3
  1993  a1c7 8f000f00           	sta+3 FT
  1994  a1cb a20100             	ldx #1
  1995  a1ce 20038f             	jsr put24
  1996  a1d1 a900a48524a91700...	+LDI32 MLI_LSBUF,a1
  1997  a1db a20400             	ldx #4
  1998  a1de 20038f             	jsr put24
  1999  a1e1 a9c800             	lda #$c8
  2000  a1e4 20c78e             	jsr mli
  2001  a1e7 d00e               	bne +
  2002  a1e9 af070f00           	lda+3 FT+7
  2003  a1ed 29ff00             	and #$00ff
  2004  a1f0 8514               	sta d5
  2005  a1f2 6416               	stz d5+2
  2006  a1f4 a90000             	lda #0
  2007  a1f7 60                 +	rts
  2008                          
  2009                          ; READ (A = $CA) or WRITE ($CB) D4.L bytes at A2 with ref_num D5, 32K at a time, then CLOSE
  2010                          ; -> D0 = the CLOSE's error, Z set if none. Another ProDOS error (or a READ that comes up
  2011                          ; short) closes the file and is a BASIC error, or with bit 8 of A set, comes back in D0 (Z
  2012                          ; clear). Keeps D4/D5/A2
  2013                          lsxfer:
  2014  a1f8 8518               	sta d6
  2015  a1fa d412d410           	+PUSH32 d4
  2016  a1fe a528852ca52a852e   	+MOV32 a2,a3
  2017                          @l:
  2018  a206 a5100512           	+TST32 d4
  2019  a20a d003               	bne +
  2020  a20c 828700             	brl @c
  2021  a20f a512               +	lda d4+2
  2022  a211 d007               	bne @big
  2023  a213 a510               	lda d4
  2024  a215 c90080             	cmp #$8000
  2025  a218 9003               	bcc @n
  2026                          @big:
  2027  a21a a90080             	lda #$8000
  2028                          @n:
  2029  a21d 8508               	sta d2				; this piece
  2030  a21f a90400             	lda #4
  2031  a222 8f000f00           	sta+3 FT
  2032  a226 a514               	lda d5
  2033  a228 e220               	+A8
  2034  a22a 8f010f00           	sta+3 FT+1
  2035  a22e c220               	+A16
  2036  a230 a52c8524a52e8526   	+MOV32 a3,a1
  2037  a238 a20200             	ldx #2
  2038  a23b 20038f             	jsr put24
  2039  a23e a508               	lda d2
  2040  a240 8f050f00           	sta+3 FT+5
  2041  a244 a518               	lda d6
  2042  a246 20c78e             	jsr mli
  2043  a249 d02b               	bne @e
  2044  a24b af070f00           	lda+3 FT+7
  2045  a24f f01e               	beq @eof
  2046  a251 8508               	sta d2
  2047  a253 18                 	clc
  2048  a254 652c               	adc a3
  2049  a256 852c               	sta a3
  2050  a258 a52e               	lda a3+2
  2051  a25a 690000             	adc #0
  2052  a25d 852e               	sta a3+2
  2053  a25f 38                 	sec
  2054  a260 a510               	lda d4
  2055  a262 e508               	sbc d2
  2056  a264 8510               	sta d4
  2057  a266 a512               	lda d4+2
  2058  a268 e90000             	sbc #0
  2059  a26b 8512               	sta d4+2
  2060  a26d 8097               	bra @l
  2061                          @eof:
  2062  a26f a94c00             	lda #$4c			; (shorter than it said)
  2063  a272 8500               	sta d0
  2064  a274 6402               	stz d0+2
  2065                          @e:
  2066  a276 d402d400           	+PUSH32 d0
  2067  a27a 209ca2             	jsr lsclose
  2068  a27d 688500688502       	+POP32 d0
  2069  a283 a518               	lda d6
  2070  a285 290001             	and #$0100
  2071  a288 d003               	bne +
  2072  a28a 4c108f             	jmp ferr
  2073  a28d 688510688512       +	+POP32 d4
  2074  a293 a500               	lda d0
  2075  a295 60                 	rts
  2076                          @c:
  2077  a296 688510688512       	+POP32 d4
  2078                          	; fall into lsclose
  2079                          
  2080                          ; CLOSE ref_num D5 -> D0 = the error, Z set if none
  2081                          lsclose:
  2082  a29c a90100             	lda #1
  2083  a29f 8f000f00           	sta+3 FT
  2084  a2a3 a514               	lda d5
  2085  a2a5 e220               	+A8
  2086  a2a7 8f010f00           	sta+3 FT+1
  2087  a2ab c220               	+A16
  2088  a2ad a9cc00             	lda #$cc
  2089  a2b0 4cc78e             	jmp mli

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
    11  a2b3 20d442             	jsr textback			; (in a graphics mode the text wouldn't show)
    12  a2b6 2072a5             	jsr pgstart
    13  a2b9 20b60f             	jsr peek
    14  a2bc f00f               	beq @manual
    15  a2be a500               	lda d0
    16  a2c0 29ff00             	and #$00ff
    17  a2c3 c93a00             	cmp #':'
    18  a2c6 f005               	beq @manual
    19  a2c8 c9a200             	cmp #TK_ELSE
    20  a2cb d00d               	bne @topic
    21                          @manual:
    22  a2cd a9bc5a8520a91c00...	+LDI32 manual, a0
    23  a2d7 4c7ba5             	jmp pager
    24                          @topic:
    25                          	; the topic: a keyword (a token) or a word
    26  a2da 18a5386980018524...	+LEAD D_WORD, a1
    27  a2e9 a500               	lda d0
    28  a2eb 29ff00             	and #$00ff
    29  a2ee c98000             	cmp #$80
    30  a2f1 9032               	bcc @word
    31  a2f3 e634d002e636       	+INC32 a5
    32  a2f9 c9ff00             	cmp #TK_EXT
    33  a2fc d012               	bne @tk
    34  a2fe a73429ff00         	+GETC a5
    35  a303 8500               	sta d0
    36  a305 e634d002e636       	+INC32 a5
    37  a30b 2052a5             	jsr kwname2
    38  a30e 8003               	bra @cp
    39                          @tk:
    40  a310 2047a5             	jsr kwname
    41                          @cp:
    42  a313 a00000             	ldy #0
    43  a316 e220               	+A8
    44                          @cpl:
    45  a318 b720               	lda [a0],y
    46  a31a 9724               	sta [a1],y
    47  a31c f003               	beq @cpe
    48  a31e c8                 	iny
    49  a31f 80f7               	bra @cpl
    50                          @cpe:
    51  a321 c220               	+A16
    52  a323 8062               	bra @find
    53                          @word:
    54  a325 a73429ff00         	+GETC a5
    55  a32a 8500               	sta d0
    56  a32c c92400             	cmp #'$'
    57  a32f f014               	beq @wc
    58  a331 c92500             	cmp #'%'
    59  a334 f00f               	beq @wc
    60  a336 c92600             	cmp #'&'
    61  a339 f00a               	beq @wc
    62  a33b 201610             	jsr islabel
    63  a33e b03f               	bcs @we
    64  a340 a500               	lda d0
    65  a342 29ff00             	and #$00ff
    66                          @wc:
    67  a345 c96100             	cmp #'a'
    68  a348 9008               	bcc @wu
    69  a34a c97b00             	cmp #'z'+1
    70  a34d b003               	bcs @wu
    71  a34f e91f00             	sbc #$20-1			; (carry clear)
    72                          @wu:
    73  a352 e220               	+A8
    74  a354 8724               	sta [a1]
    75  a356 c220               	+A16
    76  a358 e624d002e626       	+INC32 a1
    77  a35e e634d002e636       	+INC32 a5
    78  a364 18a53869a8018520...	+LEAD D_WORD+40, a0
    79  a373 a526c522d004a524...	+CMP32 a0, a1
    80  a37d 90a6               	bcc @word
    81                          @we:
    82  a37f e220               	+A8
    83  a381 a900               	lda #0
    84  a383 8724               	sta [a1]
    85  a385 c220               	+A16
    86                          @find:
    87  a387 a5348520a5368522   	+MOV32 a5, a0			; whatever else is on the statement (HELP FNX: FN)
    88  a38f 202710             	jsr skipstmt
    89  a392 a5208534a5228536   	+MOV32 a0, a5
    90  a39a 18a5386980018520...	+LEAD D_WORD, a0
    91  a3a9 a72029ff00         	+GETC a0
    92  a3ae f068               	beq @none
    93  a3b0 a90ca58524a91d00...	+LEAC hp_kws, a1
    94  a3ba 2034a5             	jsr strsame
    95  a3bd d003               	bne +
    96  a3bf 82b300             	brl @list
    97                          +
    98                          	; the help table: names, an empty name, the text
    99  a3c2 a9161c8528a91c00...	+LDI32 helptab, a2
   100                          @l:
   101  a3cc 2015a5             	jsr hp_a2b
   102  a3cf f047               	beq @none			; the end of the table
   103  a3d1 640c               	stz d3				; matched
   104                          @n:
   105  a3d3 2015a5             	jsr hp_a2b
   106  a3d6 f026               	beq @ne
   107  a3d8 18a5386980018520...	+LEAD D_WORD, a0
   108  a3e7 a5288524a52a8526   	+MOV32 a2, a1
   109  a3ef 2034a5             	jsr strsame
   110  a3f2 d005               	bne @ns
   111  a3f4 a90100             	lda #1
   112  a3f7 850c               	sta d3
   113                          @ns:
   114  a3f9 201ba5             	jsr hp_skip
   115  a3fc 80d5               	bra @n
   116                          @ne:
   117  a3fe e628d002e62a       	+INC32 a2			; the text
   118  a404 a50c               	lda d3
   119  a406 d005               	bne @show
   120  a408 201ba5             	jsr hp_skip
   121  a40b 80bf               	bra @l
   122                          @show:
   123  a40d a5288520a52a8522   	+MOV32 a2, a0
   124  a415 4c7ba5             	jmp pager
   125                          @none:
   126  a418 20190e             	jsr pstr
   127  a41b 4e6f2068656c7020...	!tx "No help for ",0
   128  a428 18a5386980018520...	+LEAD D_WORD, a0
   129  a437 20480e             	jsr puts
   130  a43a 20190e             	jsr pstr
   131  a43d 2e2048454c50204b...	!tx ". HELP KEYWORDS lists what there is, HELP the manual.",13,0
   132  a474 60                 	rts
   133                          @list:
   134                          	; HELP KEYWORDS: every name in the help table, in columns
   135  a475 20190e             	jsr pstr
   136  a478 48454c5020697320...	!tx "HELP is there for these (HELP name):",13,0
   137  a49e a9161c8528a91c00...	+LDI32 helptab, a2
   138  a4a8 6410               	stz d4				; column
   139  a4aa a24200             	ldx #66				; the last column a name can start in
   140  a4ad 2029a5             	jsr hp_vm9
   141  a4b0 f003               	beq +
   142  a4b2 a21a00             	ldx #26
   143  a4b5 861c               +	stx d7
   144                          @ll:
   145  a4b7 2015a5             	jsr hp_a2b
   146  a4ba f04d               	beq @le
   147                          @ln:
   148  a4bc 2015a5             	jsr hp_a2b
   149  a4bf f03d               	beq @lt
   150  a4c1 a5288520a52a8522   	+MOV32 a2, a0
   151  a4c9 a51c               	lda d7				; a new row?
   152  a4cb c510               	cmp d4
   153  a4cd b005               	bcs @lp
   154  a4cf 20fc0d             	jsr crlf
   155  a4d2 6410               	stz d4
   156                          @lp:
   157  a4d4 20480e             	jsr puts
   158                          @lsk:
   159  a4d7 e610               	inc d4
   160  a4d9 2015a5             	jsr hp_a2b
   161  a4dc 08                 	php
   162  a4dd e628d002e62a       	+INC32 a2
   163  a4e3 28                 	plp
   164  a4e4 d0f1               	bne @lsk
   165                          @lpad:
   166  a4e6 a510               	lda d4				; to the next 13 column stop
   167                          @lm:
   168  a4e8 c90d00             	cmp #13
   169  a4eb 9005               	bcc @lr
   170  a4ed e90d00             	sbc #13
   171  a4f0 80f6               	bra @lm
   172                          @lr:
   173  a4f2 c90000             	cmp #0
   174  a4f5 f0c5               	beq @ln
   175  a4f7 20010e             	jsr space
   176  a4fa e610               	inc d4
   177  a4fc 80e8               	bra @lpad
   178                          @lt:
   179  a4fe e628d002e62a       	+INC32 a2			; skip the text
   180  a504 201ba5             	jsr hp_skip
   181  a507 80ae               	bra @ll
   182                          @le:
   183  a509 4cfc0d             	jmp crlf
   184                          
   185                          hp_kws:
   186  a50c 4b4559574f524453...	!tx "KEYWORDS",0
   187                          
   188                          ; A = the byte at A2 (Z set if it's 0)
   189                          hp_a2b:
   190  a515 a728               	lda [a2]
   191  a517 29ff00             	and #$00ff
   192  a51a 60                 	rts
   193                          
   194                          ; move A2 past the zero that ends the string at A2
   195                          hp_skip:
   196  a51b a728               	lda [a2]
   197  a51d e628d002e62a       	+INC32 a2
   198  a523 29ff00             	and #$00ff
   199  a526 d0f3               	bne hp_skip
   200  a528 60                 	rts
   201                          
   202                          ; Z set if IO_VIDMODE is 9 (80 columns)
   203                          hp_vm9:
   204  a529 e220               	+A8
   205  a52b af20fc1b           	lda IO_VIDMODE
   206  a52f c909               	cmp #9
   207  a531 c220               	+A16
   208  a533 60                 	rts
   209                          
   210                          ; are the zero terminated strings at A0 and A1 the same? Z set if so. keeps A2
   211                          ; (A0 and A1 are kept too)
   212                          strsame:
   213  a534 a00000             	ldy #0
   214  a537 e220               	+A8
   215                          @l:
   216  a539 b720               	lda [a0],y
   217  a53b d724               	cmp [a1],y
   218  a53d d005               	bne @r
   219  a53f c8                 	iny
   220  a540 c900               	cmp #0
   221  a542 d0f5               	bne @l
   222                          @r:
   223  a544 c220               	+A16
   224  a546 60                 	rts
   225                          
   226                          ; the name of token D0 -> A0
   227                          kwname:
   228  a547 a500               	lda d0
   229  a549 297f00             	and #$7f
   230  a54c aa                 	tax
   231  a54d a09a14             	ldy #kwtab
   232  a550 800a               	bra hp_kwn
   233                          ; the name of two byte token D0 (the TX_ number) -> A0
   234                          kwname2:
   235  a552 a500               	lda d0
   236  a554 29ff00             	and #$ff
   237  a557 3a                 	dec
   238  a558 aa                 	tax
   239  a559 a0a513             	ldy #kwtab2
   240                          ; A0 = the address of string X (from 0) of the table at Y (in the code bank)
   241                          hp_kwn:
   242  a55c ca                 	dex
   243  a55d 300b               	bmi @d
   244                          @s:
   245  a55f b90000             	lda+2 0,y
   246  a562 c8                 	iny
   247  a563 29ff00             	and #$00ff
   248  a566 d0f7               	bne @s
   249  a568 80f2               	bra hp_kwn
   250                          @d:
   251  a56a 8420               	sty a0
   252  a56c a91d00             	lda #CB >> 16
   253  a56f 8522               	sta a0+2
   254  a571 60                 	rts
   255                          
   256                          ; the pager: start counting rows (D_PGROW) for a new piece of text
   257                          pgstart:
   258  a572 a90000             	lda #0
   259  a575 a064079738         	+STD D_PGROW
   260  a57a 60                 	rts
   261                          
   262                          ; print the text at A0 (lines end with 10, the text with 0), word wrapped to the screen
   263                          ; width (a long line's next lines keep its indent), stopping every screenful for a key:
   264                          ; space goes on, anything else stops
   265                          pager:
   266  a57b a5208528a522852a   	+MOV32 a0, a2
   267  a583 a24f00             	ldx #79				; the width we fill (one less than the screen's)
   268  a586 2029a5             	jsr hp_vm9
   269  a589 f003               	beq +
   270  a58b a22700             	ldx #39
   271  a58e 8614               +	stx d5
   272                          @line:
   273  a590 2015a5             	jsr hp_a2b
   274  a593 d001               	bne +
   275  a595 60                 	rts
   276                          +
   277                          	; the indent
   278  a596 6410               	stz d4
   279                          @in:
   280  a598 2015a5             	jsr hp_a2b
   281  a59b c92000             	cmp #' '
   282  a59e d00a               	bne @ie
   283  a5a0 e628d002e62a       	+INC32 a2
   284  a5a6 e610               	inc d4
   285  a5a8 80ee               	bra @in
   286                          @ie:
   287  a5aa a514               	lda d5
   288  a5ac 4a                 	lsr
   289  a5ad c510               	cmp d4				; at most half the width
   290  a5af b002               	bcs @is
   291  a5b1 8510               	sta d4
   292                          @is:
   293  a5b3 a510               	lda d4
   294  a5b5 850c               	sta d3				; column
   295  a5b7 204da6             	jsr @indent
   296                          @w:
   297                          	; spaces before the next word
   298  a5ba 6404               	stz d1
   299                          @sp:
   300  a5bc 2015a5             	jsr hp_a2b
   301  a5bf c92000             	cmp #' '
   302  a5c2 d00a               	bne @wl
   303  a5c4 e628d002e62a       	+INC32 a2
   304  a5ca e604               	inc d1
   305  a5cc 80ee               	bra @sp
   306                          @wl:
   307                          	; the word's length
   308  a5ce a00000             	ldy #0
   309                          @wlc:
   310  a5d1 b728               	lda [a2],y
   311  a5d3 29ff00             	and #$00ff
   312  a5d6 f00d               	beq @wle
   313  a5d8 c90a00             	cmp #10
   314  a5db f008               	beq @wle
   315  a5dd c92000             	cmp #' '
   316  a5e0 f003               	beq @wle
   317  a5e2 c8                 	iny
   318  a5e3 80ec               	bra @wlc
   319                          @wle:
   320  a5e5 8408               	sty d2
   321  a5e7 98                 	tya
   322  a5e8 f04c               	beq @eol			; the end of the line
   323  a5ea 18                 	clc
   324  a5eb 650c               	adc d3
   325  a5ed 6504               	adc d1
   326  a5ef c514               	cmp d5
   327  a5f1 f016               	beq @fit
   328  a5f3 9014               	bcc @fit
   329  a5f5 a50c               	lda d3				; doesn't fit: on the next line (unless it's the first word)
   330  a5f7 c510               	cmp d4
   331  a5f9 f00e               	beq @fit
   332  a5fb 205da6             	jsr @nl
   333  a5fe 304c               	bmi @stop
   334  a600 a510               	lda d4
   335  a602 850c               	sta d3
   336  a604 204da6             	jsr @indent
   337  a607 6404               	stz d1
   338                          @fit:
   339  a609 a50c               	lda d3
   340  a60b 18                 	clc
   341  a60c 6504               	adc d1
   342  a60e 850c               	sta d3
   343                          @fs:
   344  a610 a504               	lda d1
   345  a612 f007               	beq @fw
   346  a614 c604               	dec d1
   347  a616 20010e             	jsr space
   348  a619 80f5               	bra @fs
   349                          @fw:
   350  a61b a50c               	lda d3
   351  a61d 18                 	clc
   352  a61e 6508               	adc d2
   353  a620 850c               	sta d3
   354                          @fc:
   355  a622 2015a5             	jsr hp_a2b
   356  a625 8500               	sta d0
   357  a627 e628d002e62a       	+INC32 a2
   358  a62d 205f0d             	jsr putc
   359  a630 c608               	dec d2
   360  a632 d0ee               	bne @fc
   361  a634 8084               	bra @w
   362                          @eol:
   363  a636 2015a5             	jsr hp_a2b
   364  a639 c90a00             	cmp #10
   365  a63c d006               	bne @el
   366  a63e e628d002e62a       	+INC32 a2
   367                          @el:
   368  a644 205da6             	jsr @nl
   369  a647 3003               	bmi @stop
   370  a649 8244ff             	brl @line
   371                          @stop:
   372  a64c 60                 	rts
   373                          ; the indent: D4 spaces
   374                          @indent:
   375  a64d a510               	lda d4
   376  a64f 8500               	sta d0
   377                          @ii:
   378  a651 a500               	lda d0
   379  a653 f007               	beq @ir
   380  a655 c600               	dec d0
   381  a657 20010e             	jsr space
   382  a65a 80f5               	bra @ii
   383                          @ir:
   384  a65c 60                 	rts
   385                          ; a new line, and a pause when the screen is full. N set if the reader wants to stop
   386                          @nl:
   387  a65d 20fc0d             	jsr crlf
   388  a660 a90100             	lda #1
   389  a663 8500               	sta d0
   390  a665 6402               	stz d0+2
   391                          	; (falls into pgrows)
   392                          
   393                          ; D0 more rows have been printed: pause if that fills the screen. N set (D0 = -1) if
   394                          ; the reader wants to stop. keeps D1-D7/A0-A6
   395                          pgrows:
   396  a667 a06407b738         	+LDD D_PGROW
   397  a66c 18                 	clc
   398  a66d 6500               	adc d0
   399  a66f 9738               	sta [a6],y
   400  a671 a22100             	ldx #33				; rows before a pause
   401  a674 2029a5             	jsr hp_vm9
   402  a677 f003               	beq +
   403  a679 a21000             	ldx #16
   404  a67c a06407b738         +	+LDD D_PGROW			; (doesn't change X)
   405  a681 8600               	stx d0
   406  a683 c500               	cmp d0
   407  a685 9047               	bcc pg_ok
   408  a687 a90000             	lda #0
   409  a68a 9738               	sta [a6],y
   410                          ; "-- press space for more --": N set (D0 = -1) if a key other than space was pressed
   411                          pgpause:
   412  a68c d422d420           	+PUSH32 a0
   413  a690 a9dea68520a91d00...	+LEAC pg_more, a0
   414  a69a 20480e             	jsr puts
   415  a69d 20f80e             	jsr getkey
   416  a6a0 d400               	pei (d0)
   417  a6a2 a9dea68520a91d00...	+LEAC pg_more, a0		; rub the prompt out
   418                          @rub:
   419  a6ac a72029ff00         	+GETC a0
   420  a6b1 f00b               	beq @rd
   421  a6b3 20190e             	jsr pstr
   422  a6b6 08200800           	!tx 8," ",8,0
   423  a6ba e620               	inc a0
   424  a6bc 80ee               	bra @rub
   425                          @rd:
   426  a6be fa                 	plx
   427  a6bf 688520688522       	+POP32 a0
   428  a6c5 8a                 	txa
   429  a6c6 29ff00             	and #$00ff
   430  a6c9 c92000             	cmp #' '
   431  a6cc d008               	bne pg_no
   432                          pg_ok:
   433  a6ce 6400               	stz d0
   434  a6d0 6402               	stz d0+2
   435  a6d2 a90000             	lda #0
   436  a6d5 60                 	rts
   437                          pg_no:
   438  a6d6 a9ffff             	lda #$ffff
   439  a6d9 8500               	sta d0
   440  a6db 8502               	sta d0+2
   441  a6dd 60                 	rts
   442                          pg_more:
   443  a6de 2d2d207072657373...	!tx "-- press space for more --",0

; ******** Source: b816.a
    35                          	; HELP
    36                          
    37                          codeend
    38                          !if codeend > $10000 {
    39                          	!error "the code doesn't fit in bank $1D"
    40                          }
