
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
   450                          TK_EOF = $f7
   451                          TK_LOF = $f8
   452                          TK_SAVE = $f9	; statements after the functions (newstmt checks for them)
   453                          TK_LOAD = $fa
   454                          TK_SAVETEXT = $fb
   455                          TK_LOADTEXT = $fc
   456                          TK_EDIT = $fd
   457                          TK_BEEP = $fe
   458                          TK_LASTFN = $f8
   459                          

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
     1                          manual = $1c0000 + $5a74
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
    35  0192 20d98e             	jsr mliclose0			; (files left open before a reset)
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
    58  01df 207c9f             	jsr edmemtop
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
   805  091b 20fd36             	jsr vardata			; A1 = ndims.w, counts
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
   830  0977 203476             	jsr mul32lo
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
   851  09c6 bd1d37             	lda ksize,x
   852  09c9 29ff00             	and #$ff
   853  09cc 8504               	sta d1
   854  09ce 6406               	stz d1+2
   855  09d0 a5188500a51a8502   	+MOV32 d6, d0
   856  09d8 203476             	jsr mul32lo
   857  09db d402d400           	+PUSH32 d0			; (vardata changes D0)
   858  09df a51c8520a51e8522   	+MOV32 d7, a0
   859  09e7 20fd36             	jsr vardata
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
  1162  0cdb 204591             	jsr closeall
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
  1232  0db4 207391             	jsr fwrite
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
  1351  0eb2 207391             	jsr fwrite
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
  1371  0ef2 209377             	jsr itoa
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
   469  17e1 2054a5             	jsr pgstart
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
   495  1827 2049a6             	jsr pgrows			; a full screen: wait for space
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
   514  185e 209377             	jsr itoa			; the number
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
   742  1a97 20987e             	jsr gc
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
   767  1acf 20df57             	jsr st_midset
   768  1ad2 807f               	bra after_stmt
   769                          @nm:
   770  1ad4 c9f900             	cmp #TK_SAVE
   771  1ad7 d006               	bne @nl
   772  1ad9 207a99             	jsr st_save
   773  1adc 827400             	brl after_stmt
   774                          @nl:
   775  1adf c9fa00             	cmp #TK_LOAD
   776  1ae2 d006               	bne @nt
   777  1ae4 206ea0             	jsr st_load
   778  1ae7 826900             	brl after_stmt
   779                          @nt:
   780  1aea c9fb00             	cmp #TK_SAVETEXT
   781  1aed d006               	bne @nu
   782  1aef 204b9b             	jsr st_savetext
   783  1af2 825e00             	brl after_stmt
   784                          @nu:
   785  1af5 c9fc00             	cmp #TK_LOADTEXT
   786  1af8 d006               	bne @nk
   787  1afa 20e69b             	jsr st_loadtext
   788  1afd 825300             	brl after_stmt
   789                          @nk:
   790  1b00 c9fd00             	cmp #TK_EDIT
   791  1b03 d003               	bne @nb2
   792  1b05 4c649d             	jmp st_edit			; (it ends at ready)
   793                          @nb2:
   794  1b08 c9fe00             	cmp #TK_BEEP
   795  1b0b d006               	bne @ne
   796  1b0d 20db83             	jsr st_beep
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
   809  1b2a fc958e             	jsr (fsttab,x)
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
   860  1b94 20652e             	jsr st_let
   861  1b97 80ba               	bra after_stmt
   862                          
   863                          ; the two byte statements: TX_ number, routine
   864                          tk_xst:
   865  1b99 0c0095a20d00746b...	!word TX_HELP,st_help,TX_PACK,st_pack,TX_UNPACK,st_unpack
   866  1ba5 0f00cb4a1000d14a...	!word TX_GRADRECT,st_gradrect,TX_GRADCIRCLE,st_gradcircle,TX_DITHER,st_dither
   867  1bb1 1200907214002d67...	!word TX_DRAWTEXT,st_drawtext,TX_MLIST,st_mlist,TX_INGEST,st_ingest
   868  1bbd 01007a8320008383...	!word TX_TIMEGET,st_timeget,TX_SLEEP,st_sleep,0
   869                          
   870                          stmttab:
   871  1bc7 be232b2b6b2c8924...	!word st_end,st_for,st_next,st_data,st_input,st_dim,st_read,st_let
   872  1bd7 2d26f3256a276133...	!word st_goto,st_run,st_if,st_restore,st_gosub,st_return,st_rem,st_stop
   873  1be7 da26ce25852e2924...	!word st_on,st_poke,st_print,st_cont,st_list,st_clear,st_new,st_cls
   874  1bf7 04257625fe287b29...	!word st_locate,st_color,st_while,st_wend,st_repeat,st_until,st_switch,st_case
   875  1c07 032bfd281328fd28...	!word st_case,st_endsw,st_else,st_endif,st_call,st_monitor,st_monitor,st_delete
   876  1c17 ba24a124ae24fc31...	!word st_randomize,st_tron,st_troff,st_line,st_rem,st_lomem,st_himem
   877  1c25 cc42e8426e43f046...	!word st_gr,st_text,st_grcls,st_plot,st_grcolor,st_rect,st_circle,st_fillrect,st_fillcircle
   878  1c37 0a502a577b60df59...	!word st_def,st_swap,st_renum,st_resume,st_error,st_elseif,st_labels,st_arrays,st_proc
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
   894  1c77 204591             	jsr closeall			; the program ended: as END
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
   938  1ce8 2050a0             	jsr lsabort			; (LOADTEXT's file, if it was reading one)
   939  1ceb a0fa07b738c8c817...	+TSTD32 D_EDP
   940  1cf4 f004               	beq +
   941  1cf6 68                 	pla
   942  1cf7 4cd49f             	jmp ederr			; EDIT taking in its text: on to the next line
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
  1002  1ddf 20b642             	jsr textback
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
  1063  2197 20b642             	jsr textback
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
   238  23d7 204591             	jsr closeall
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
   318  24c4 4cf73b             	jmp eval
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
   342  24ef 4c0142             	jmp gargs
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
   431  25ce 204280             	jsr evaladdr
   432  25d1 d406d404           	+PUSH32 d1
   433  25d5 a92c00850020c70f   	+EXPECT ','
   434  25dd 204c80             	jsr evalbyte
   435  25e0 688520688522       	+POP32 a0
   436  25e6 e220               	+A8
   437  25e8 a504               	lda d1
   438  25ea 8720               	sta [a0]
   439  25ec c220               	+A16
   440  25ee 60                 	rts
   441                          
   442                          ; CALL address [, D0 [, D1 ...]]
   443                          st_call:
   444  25ef 20ef88             	jsr docall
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
   506  26ae 20f73b             	jsr eval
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
   530  26e0 d003               	bne @ne
   531  26e2 4c5f59             	jmp st_onerror
   532                          @ne:
   533  26e5 202d80             	jsr evalint
   534  26e8 a504851ca506851e   	+MOV32 d1, d7			; the choice (only the low long matters if the high is 0)
   535  26f0 a5000502           	+TST32 d0
   536  26f4 f004               	beq @k
   537  26f6 641c641e           	+CLR32 d7			; way out of range: nothing chosen
   538                          @k:
   539  26fa 20ff21             	jsr fl_peek
   540  26fd 8518               	sta d6
   541  26ff c98800             	cmp #TK_GOTO
   542  2702 f00b               	beq @ok
   543  2704 c98c00             	cmp #TK_GOSUB
   544  2707 f006               	beq @ok
   545  2709 a900004ce31c       	+ERROR E_SN
   546                          @ok:
   547  270f e634d002e636       	+INC32 a5
   548  2715 64146416           	+CLR32 d5			; the line chosen, if any
   549  2719 6410               	stz d4				; found one
   550                          @l:
   551  271b 20fd05             	jsr jumpline
   552  271e a51cd002c61ec61c   	+DEC32 d7
   553  2726 a51c051e           	+TST32 d7
   554  272a d00a               	bne @n
   555  272c a5008514a5028516   	+MOV32 d0, d5
   556  2734 e610               	inc d4
   557                          @n:
   558  2736 20ff21             	jsr fl_peek
   559  2739 c92c00             	cmp #','
   560  273c d008               	bne @e
   561  273e e634d002e636       	+INC32 a5
   562  2744 80d5               	bra @l
   563                          @e:
   564  2746 a510               	lda d4
   565  2748 f01f               	beq @r
   566  274a a518               	lda d6
   567  274c c98c00             	cmp #TK_GOSUB
   568  274f d00d               	bne @g
   569  2751 d416d414           	+PUSH32 d5
   570  2755 204626             	jsr gosubframe
   571  2758 688514688516       	+POP32 d5
   572                          @g:
   573  275e a5148500a5168502   	+MOV32 d5, d0
   574  2766 4cce1c             	jmp goline
   575                          @r:
   576  2769 60                 	rts
   577                          
   578                          ; ---------------------------------------------------------------- IF, ELSE, ENDIF
   579                          
   580                          ; IF cond THEN stmts [ELSE stmts]      on one line
   581                          ; IF cond THEN line [ELSE line]
   582                          ; IF cond GOTO line [ELSE ...]
   583                          ; IF cond THEN                         with nothing after THEN: a block, up to ENDIF,
   584                          ;   ... [ELSE ...] ENDIF               with an optional ELSE on a line of its own
   585                          st_if:
   586  276a 206480             	jsr evaltruth
   587  276d a500               	lda d0
   588  276f 0502               	ora d0+2
   589  2771 851c               	sta d7				; not 0 if true
   590  2773 20ff21             	jsr fl_peek
   591  2776 c98800             	cmp #TK_GOTO
   592  2779 f038               	beq @goto
   593  277b c9c100             	cmp #TK_THEN
   594  277e f006               	beq @then
   595  2780 a900004ce31c       	+ERROR E_SN
   596                          @then:
   597  2786 e634d002e636       	+INC32 a5
   598  278c 20ff21             	jsr fl_peek
   599  278f f032               	beq @block
   600  2791 c98e00             	cmp #TK_REM
   601  2794 f02d               	beq @block
   602  2796 c9ac00             	cmp #TK_APOS
   603  2799 f028               	beq @block
   604  279b a51c               	lda d7
   605  279d f03d               	beq @false
   606  279f 200a10             	jsr isjump
   607  27a2 9019               	bcc @jl
   608  27a4 a9ff00             	lda #$ff			; THEN statements
   609  27a7 a05800e2209738c2...	+STDB D_SLIF
   610  27b0 4c1f1a             	jmp newstmt
   611                          @goto:
   612  27b3 e634d002e636       	+INC32 a5
   613  27b9 a51c               	lda d7
   614  27bb f01f               	beq @false
   615                          @jl:
   616  27bd 20fd05             	jsr jumpline
   617  27c0 4cce1c             	jmp goline
   618                          @block:
   619  27c3 a51c               	lda d7
   620  27c5 f00e               	beq @bfalse
   621  27c7 a5348520a5368522   	+MOV32 a5, a0			; true: on to the next line
   622  27cf 206910             	jsr skipeol
   623  27d2 4c9424             	jmp fl_seta5
   624                          @bfalse:
   625  27d5 6418               	stz d6				; find ELSE or ENDIF
   626  27d7 641a               	stz d6+2
   627  27d9 4c3228             	jmp skipblock
   628                          @false:
   629                          	; find this IF's ELSE on the same line (IFs nested on the line have their own ELSEs)
   630  27dc a5348520a5368522   	+MOV32 a5, a0
   631  27e4 6404               	stz d1
   632                          @fl:
   633  27e6 201422             	jsr fl_tok
   634  27e9 b025               	bcs @none
   635  27eb c98a00             	cmp #TK_IF
   636  27ee d004               	bne @fe
   637  27f0 e604               	inc d1
   638  27f2 80f2               	bra @fl
   639                          @fe:
   640  27f4 c9a200             	cmp #TK_ELSE
   641  27f7 d0ed               	bne @fl
   642  27f9 c604               	dec d1
   643  27fb 10e9               	bpl @fl
   644  27fd a5208534a5228536   	+MOV32 a0, a5			; after the ELSE
   645  2805 20ff21             	jsr fl_peek
   646  2808 200a10             	jsr isjump
   647  280b 90b0               	bcc @jl
   648  280d 4c1f1a             	jmp newstmt
   649                          @none:
   650  2810 4c491c             	jmp nextline
   651                          
   652                          ; ELSE reached by running: the end of a THEN part
   653                          st_else:
   654  2813 a05800b73829ff00   	+LDDB D_SLIF
   655  281b f00e               	beq @block
   656  281d a05800e220a90097...	+CLRDB D_SLIF
   657  2828 4c491c             	jmp nextline
   658                          @block:
   659  282b a90100             	lda #1				; find ENDIF
   660  282e 8518               	sta d6
   661  2830 641a               	stz d6+2
   662                          	; fall into skipblock
   663                          
   664                          ; skip the rest of an IF block from A5: D6 = 0 to stop after ELSE or ENDIF, 1 for ENDIF only
   665                          skipblock:
   666  2832 205423             	jsr fl_scan0
   667                          @l:
   668  2835 207023             	jsr fl_nextpk
   669  2838 b078               	bcs @if
   670  283a c98a00             	cmp #TK_IF
   671  283d f04d               	beq @nif
   672  283f c9a300             	cmp #TK_ENDIF
   673  2842 f054               	beq @end
   674  2844 c9a200             	cmp #TK_ELSE
   675  2847 f05d               	beq @else
   676  2849 c9bd00             	cmp #TK_ELSEIF
   677  284c f005               	beq @elseif
   678                          @sk:
   679  284e 202710             	jsr skipstmt
   680  2851 80e2               	bra @l
   681                          @elseif:
   682  2853 a514               	lda d5
   683  2855 0518               	ora d6
   684  2857 d045               	bne @sk1
   685                          	; test it: true runs this part, false keeps looking
   686  2859 20b828             	jsr fl_past1
   687  285c 206480             	jsr evaltruth
   688  285f a500               	lda d0
   689  2861 0502               	ora d0+2
   690  2863 851c               	sta d7
   691  2865 20ff21             	jsr fl_peek
   692  2868 c9c100             	cmp #TK_THEN
   693  286b d006               	bne @et
   694  286d e634d002e636       	+INC32 a5
   695                          @et:
   696  2873 a05800e220a90097...	+CLRDB D_SLIF
   697  287e a51c               	lda d7
   698  2880 f003               	beq @ef
   699  2882 4c1f1a             	jmp newstmt
   700                          @ef:
   701  2885 6418               	stz d6
   702  2887 205423             	jsr fl_scan0			; (A0 = A5, A1 = the line, D5 = 0, skipstmt)
   703  288a 80a9               	bra @l
   704                          @nif:
   705  288c 20c128             	jsr isblockif
   706  288f d002               	bne @nb
   707  2891 e614               	inc d5
   708                          @nb:
   709  2893 206910             	jsr skipeol
   710  2896 809d               	bra @l
   711                          @end:
   712  2898 c614               	dec d5
   713  289a 1002               	bpl @sk1
   714  289c 800e               	bra @fd				; found: carry on after ENDIF
   715                          @sk1:
   716  289e e620d002e622       	+INC32 a0
   717  28a4 80a8               	bra @sk
   718                          @else:
   719  28a6 a514               	lda d5
   720  28a8 0518               	ora d6
   721  28aa d0f2               	bne @sk1
   722                          @fd:
   723  28ac 20b828             	jsr fl_past1
   724  28af 4c1f1a             	jmp newstmt
   725                          @if:
   726  28b2 a912004ce31c       	+ERROR E_IF
   727                          
   728                          ; A5 = A0 + 1, D_CURLIN = A1, not in a one line IF
   729                          fl_past1:
   730  28b8 e620d002e622       	+INC32 a0
   731  28be 4c8d23             	jmp fl_go
   732                          
   733                          ; is the IF at A0 the start of a block (nothing after its THEN)? Z set if so. keeps A0
   734                          isblockif:
   735  28c1 a5208528a522852a   	+MOV32 a0, a2
   736                          @l:
   737  28c9 201422             	jsr fl_tok
   738  28cc b019               	bcs @no
   739  28ce c9c100             	cmp #TK_THEN
   740  28d1 d0f6               	bne @l
   741                          @s:
   742  28d3 200822             	jsr fl_getb
   743  28d6 f014               	beq @yes
   744  28d8 c92000             	cmp #' '
   745  28db f0f6               	beq @s
   746  28dd c98e00             	cmp #TK_REM
   747  28e0 f00a               	beq @yes
   748  28e2 c9ac00             	cmp #TK_APOS
   749  28e5 f005               	beq @yes
   750                          @no:
   751  28e7 a20100             	ldx #1
   752  28ea 8003               	bra @r
   753                          @yes:
   754  28ec a20000             	ldx #0
   755                          @r:
   756  28ef a5288520a52a8522   	+MOV32 a2, a0
   757  28f7 6402               	stz d0+2
   758  28f9 8600               	stx d0
   759  28fb 8a                 	txa
   760  28fc 60                 	rts
   761                          
   762                          st_endif:
   763                          st_endsw:
   764  28fd 60                 	rts
   765                          
   766                          ; ---------------------------------------------------------------- WHILE, REPEAT
   767                          
   768                          st_while:
   769  28fe 206480             	jsr evaltruth
   770  2901 a500               	lda d0
   771  2903 0502               	ora d0+2
   772  2905 f01f               	beq @skip
   773                          	; true: push a frame that comes back to this WHILE, unless it's already there
   774  2907 205629             	jsr fl_topwh
   775  290a f019               	beq @r
   776  290c a90300             	lda #F_WHILE
   777  290f 200a23             	jsr fl_pushf
   778  2912 a02c00b7388540c8...	+LDD32 D_STMT, t0
   779  291f a00c00             	ldy #FR_TEXT
   780  2922 4c4322             	jmp fl_st0
   781                          @r:
   782  2925 60                 	rts
   783                          @skip:
   784                          	; false: drop this WHILE's frame if it's on top, then go past the matching WEND
   785  2926 205629             	jsr fl_topwh
   786  2929 d003               	bne @s
   787  292b 20ca22             	jsr fl_pop
   788                          @s:
   789  292e 205423             	jsr fl_scan0
   790                          @l:
   791  2931 207023             	jsr fl_nextpk
   792  2934 b01a               	bcs @wh
   793  2936 c99a00             	cmp #TK_WHILE
   794  2939 d004               	bne @w
   795  293b e614               	inc d5
   796  293d 800c               	bra @n
   797                          @w:
   798  293f c99b00             	cmp #TK_WEND
   799  2942 d007               	bne @n
   800  2944 c614               	dec d5
   801  2946 1003               	bpl @n
   802  2948 4c8123             	jmp fl_past
   803                          @n:
   804  294b 202710             	jsr skipstmt
   805  294e 80e1               	bra @l
   806                          @wh:
   807  2950 a911004ce31c       	+ERROR E_WH
   808                          
   809                          ; Z set if the frame on top of the control stack (A0) is this WHILE's (FR_TEXT = D_STMT)
   810                          fl_topwh:
   811  2956 20a422             	jsr fl_toptype
   812  2959 c90300             	cmp #F_WHILE
   813  295c d01c               	bne @r
   814  295e a02c00b7388540c8...	+LDD32 D_STMT, t0
   815  296b a00c00             	ldy #FR_TEXT
   816  296e b720               	lda [a0],y
   817  2970 c540               	cmp t0
   818  2972 d006               	bne @r
   819  2974 c8                 	iny
   820  2975 c8                 	iny
   821  2976 b720               	lda [a0],y
   822  2978 c542               	cmp t0+2
   823                          @r:
   824  297a 60                 	rts
   825                          
   826                          ; WEND: back to the WHILE, which tests again
   827                          st_wend:
   828  297b 20a422             	jsr fl_toptype
   829  297e c90300             	cmp #F_WHILE
   830  2981 d006               	bne @ww
   831  2983 20db22             	jsr fl_resume
   832  2986 4c1f1a             	jmp newstmt
   833                          @ww:
   834  2989 a90f004ce31c       	+ERROR E_WW
   835                          
   836                          st_repeat:
   837  298f a90400             	lda #F_REPEAT
   838  2992 4c0a23             	jmp fl_pushf
   839                          
   840                          st_until:
   841  2995 20a422             	jsr fl_toptype
   842  2998 c90400             	cmp #F_REPEAT
   843  299b d01f               	bne @ur
   844  299d 206480             	jsr evaltruth
   845  29a0 a03000b7388520c8...	+LDD32 D_CSP, a0
   846  29ad a500               	lda d0
   847  29af 0502               	ora d0+2
   848  29b1 f003               	beq @again
   849  29b3 4cca22             	jmp fl_pop
   850                          @again:
   851  29b6 20db22             	jsr fl_resume
   852  29b9 4c1f1a             	jmp newstmt
   853                          @ur:
   854  29bc a910004ce31c       	+ERROR E_UR
   855                          
   856                          ; ---------------------------------------------------------------- SWITCH
   857                          
   858                          ; SWITCH expr
   859                          ; CASE value [, value ...]     (statements for the case; the next CASE/DEFAULT ends them)
   860                          ; DEFAULT                      (statements when no CASE matches)
   861                          ; ENDSWITCH
   862                          st_switch:
   863  29c2 20f73b             	jsr eval
   864  29c5 a28000             	ldx #D_VA
   865  29c8 a0c000             	ldy #D_SWVAL
   866  29cb 205b22             	jsr fl_cpv
   867  29ce a05000a900009738...	+CLRD32 D_SWDEFP
   868  29da 205423             	jsr fl_scan0
   869                          @l:
   870  29dd 207023             	jsr fl_nextpk
   871  29e0 9006               	bcc @c
   872  29e2 a913004ce31c       	+ERROR E_SW
   873                          @c:
   874  29e8 c99e00             	cmp #TK_SWITCH
   875  29eb f018               	beq @nest
   876  29ed c9a100             	cmp #TK_ENDSWITCH
   877  29f0 f017               	beq @endsw
   878  29f2 a614               	ldx d5
   879  29f4 d00a               	bne @n
   880  29f6 c9a000             	cmp #TK_DEFAULT
   881  29f9 f04c               	beq @def
   882  29fb c99f00             	cmp #TK_CASE
   883  29fe f07c               	beq @case
   884                          @n:
   885  2a00 202710             	jsr skipstmt
   886  2a03 80d8               	bra @l
   887                          @nest:
   888  2a05 e614               	inc d5
   889  2a07 80f7               	bra @n
   890                          @endsw:
   891  2a09 c614               	dec d5
   892  2a0b 1032               	bpl @n1
   893                          	; no CASE matched
   894  2a0d a05000b7388540c8...	+LDD32 D_SWDEFP, t0
   895  2a1a 0540               	ora t0
   896  2a1c f01b               	beq @past
   897  2a1e a5408520a5428522   	+MOV32 t0, a0
   898  2a26 a05400b7388524c8...	+LDD32 D_SWDEFL, a1
   899  2a33 208d23             	jsr fl_go
   900  2a36 4c1f1a             	jmp newstmt
   901                          @past:
   902  2a39 20b828             	jsr fl_past1
   903  2a3c 4c1f1a             	jmp newstmt
   904                          @n1:
   905  2a3f e620d002e622       	+INC32 a0
   906  2a45 80b9               	bra @n
   907                          @def:
   908  2a47 a05000b738c8c817...	+TSTD32 D_SWDEFP
   909  2a50 d0ed               	bne @n1
   910  2a52 a5208540a5228542   	+MOV32 a0, t0
   911  2a5a e640d002e642       	+INC32 t0
   912  2a60 a05000a5409738c8...	+STD32 t0, D_SWDEFP
   913  2a6d a05400a5249738c8...	+STD32 a1, D_SWDEFL
   914  2a7a 80c3               	bra @n1
   915                          @case:
   916  2a7c a5208534a5228536   	+MOV32 a0, a5
   917  2a84 e634d002e636       	+INC32 a5
   918  2a8a a02800a5249738c8...	+STD32 a1, D_CURLIN		; for errors in the values
   919                          @cl:
   920  2a97 20f73b             	jsr eval
   921  2a9a a2c000             	ldx #D_SWVAL
   922  2a9d a09000             	ldy #D_VB
   923  2aa0 205b22             	jsr fl_cpv
   924  2aa3 a91100             	lda #OP_EQ
   925  2aa6 8500               	sta d0
   926  2aa8 6402               	stz d0+2
   927  2aaa 20da3f             	jsr binop
   928  2aad a08800b738c8c817...	+TSTD32 D_VA+8
   929  2ab6 d02a               	bne @match
   930  2ab8 20ff21             	jsr fl_peek
   931  2abb c92c00             	cmp #','
   932  2abe d008               	bne @cn
   933  2ac0 e634d002e636       	+INC32 a5
   934  2ac6 80cf               	bra @cl
   935                          @cn:
   936  2ac8 a5348520a5368522   	+MOV32 a5, a0
   937  2ad0 a02800b7388524c8...	+LDD32 D_CURLIN, a1
   938  2add 6414               	stz d5
   939  2adf 821eff             	brl @n
   940                          @match:
   941  2ae2 a5348520a5368522   	+MOV32 a5, a0
   942  2aea 202710             	jsr skipstmt			; past the rest of the values
   943  2aed a5208534a5228536   	+MOV32 a0, a5
   944  2af5 a05800e220a90097...	+CLRDB D_SLIF
   945  2b00 4c1f1a             	jmp newstmt
   946                          
   947                          ; CASE or DEFAULT reached by running: the end of a case. Go past ENDSWITCH
   948                          st_case:
   949  2b03 205423             	jsr fl_scan0
   950                          @l:
   951  2b06 207023             	jsr fl_nextpk
   952  2b09 b01a               	bcs @sw
   953  2b0b c99e00             	cmp #TK_SWITCH
   954  2b0e d004               	bne @e
   955  2b10 e614               	inc d5
   956  2b12 800c               	bra @n
   957                          @e:
   958  2b14 c9a100             	cmp #TK_ENDSWITCH
   959  2b17 d007               	bne @n
   960  2b19 c614               	dec d5
   961  2b1b 1003               	bpl @n
   962  2b1d 4c8123             	jmp fl_past
   963                          @n:
   964  2b20 202710             	jsr skipstmt
   965  2b23 80e1               	bra @l
   966                          @sw:
   967  2b25 a913004ce31c       	+ERROR E_SW
   968                          
   969                          ; ---------------------------------------------------------------- FOR, NEXT
   970                          
   971                          st_for:
   972  2b2b 207235             	jsr getname
   973  2b2e a73429ff00         	+GETC a5
   974  2b33 c92800             	cmp #'('
   975  2b36 f04e               	beq @sn
   976  2b38 a51c               	lda d7
   977  2b3a c90400             	cmp #K_STR
   978  2b3d d006               	bne @nt
   979  2b3f a903004ce31c       	+ERROR E_TM
   980                          @nt:
   981  2b45 202237             	jsr scalar			; -> A1
   982  2b48 a04800a5249738c8...	+STD32 a1, D_FORVAR
   983  2b55 a51c               	lda d7
   984  2b57 a05c009738         	+STD D_FORKIND
   985  2b5c a93d00850020c70f   	+EXPECT '='
   986  2b64 200b80             	jsr evalnum
   987  2b67 a04800b7388524c8...	+LDD32 D_FORVAR, a1
   988  2b74 a05c00b738         	+LDD D_FORKIND
   989  2b79 851c               	sta d7
   990  2b7b 20fa3a             	jsr assign
   991  2b7e 20ff21             	jsr fl_peek
   992  2b81 c9c200             	cmp #TK_TO
   993  2b84 f006               	beq @to
   994                          @sn:
   995  2b86 a900004ce31c       	+ERROR E_SN
   996                          @to:
   997  2b8c e634d002e636       	+INC32 a5
   998  2b92 200b80             	jsr evalnum
   999  2b95 204c2c             	jsr forconv
  1000  2b98 a28000             	ldx #D_VA
  1001  2b9b a0d000             	ldy #D_FORLIM
  1002  2b9e 205b22             	jsr fl_cpv
  1003  2ba1 20ff21             	jsr fl_peek
  1004  2ba4 c9c300             	cmp #TK_STEP
  1005  2ba7 d00b               	bne @one
  1006  2ba9 e634d002e636       	+INC32 a5
  1007  2baf 200b80             	jsr evalnum
  1008  2bb2 8028               	bra @st
  1009                          @one:
  1010  2bb4 a90100             	lda #T_INT
  1011  2bb7 a080009738         	+STD D_VA
  1012  2bbc a08400a900009738...	+CLRD32 D_VA+4
  1013  2bc8 a08800a900009738...	+CLRD32 D_VA+8
  1014  2bd4 a90100             	lda #1
  1015  2bd7 a088009738         	+STD D_VA+8
  1016                          @st:
  1017  2bdc 204c2c             	jsr forconv
  1018  2bdf a28000             	ldx #D_VA
  1019  2be2 a0e000             	ldy #D_FORSTEP
  1020  2be5 205b22             	jsr fl_cpv
  1021                          	; a FOR for the same variable that's still on the stack goes, with everything above it
  1022  2be8 208722             	jsr fl_csp
  1023  2beb a04800b738851cc8...	+LDD32 D_FORVAR, d7
  1024                          @fl:
  1025  2bf8 20a722             	jsr fl_type
  1026  2bfb f019               	beq @push
  1027  2bfd c90500             	cmp #F_CALL
  1028  2c00 f014               	beq @push
  1029  2c02 c90100             	cmp #F_FOR
  1030  2c05 d00a               	bne @fn
  1031  2c07 204423             	jsr fl_isvar
  1032  2c0a d005               	bne @fn
  1033  2c0c 20ca22             	jsr fl_pop
  1034  2c0f 8005               	bra @push
  1035                          @fn:
  1036  2c11 20ba22             	jsr fl_skip
  1037  2c14 80e2               	bra @fl
  1038                          @push:
  1039  2c16 a90100             	lda #F_FOR
  1040  2c19 200a23             	jsr fl_pushf
  1041  2c1c a05c00b738         	+LDD D_FORKIND
  1042  2c21 a00200             	ldy #FR_KIND
  1043  2c24 9720               	sta [a0],y
  1044  2c26 a04800b7388540c8...	+LDD32 D_FORVAR, t0
  1045  2c33 a00400             	ldy #FR_VAR
  1046  2c36 204322             	jsr fl_st0
  1047  2c39 38                 	sec				; limit and step (they're next to each other)
  1048  2c3a a520               	lda a0
  1049  2c3c e538               	sbc a6
  1050  2c3e 18                 	clc
  1051  2c3f 691000             	adc #FR_LIMIT
  1052  2c42 a8                 	tay
  1053  2c43 a2d000             	ldx #D_FORLIM
  1054  2c46 a91000             	lda #16
  1055  2c49 4c5e22             	jmp fl_cpn
  1056                          
  1057                          ; the FOR limit or step in VA to the type of the loop variable
  1058                          forconv:
  1059  2c4c 18a5386980008520...	+LEAD D_VA, a0
  1060  2c5b a05c00b738         	+LDD D_FORKIND
  1061  2c60 c90300             	cmp #K_FLT
  1062  2c63 d003               	bne @i
  1063  2c65 4c4f75             	jmp toflt
  1064                          @i:
  1065  2c68 4cf774             	jmp toint
  1066                          
  1067                          st_next:
  1068  2c6b 641c641e           	+CLR32 d7			; variable address, 0 = any
  1069  2c6f 20ff21             	jsr fl_peek
  1070  2c72 20e20f             	jsr isalpha
  1071  2c75 b017               	bcs @find
  1072  2c77 207235             	jsr getname
  1073  2c7a 204f36             	jsr findvar
  1074  2c7d a5200522           	+TST32 a0
  1075  2c81 f034               	beq @nf
  1076  2c83 20fd36             	jsr vardata
  1077  2c86 a524851ca526851e   	+MOV32 a1, d7
  1078                          @find:
  1079  2c8e 208722             	jsr fl_csp
  1080                          @l:
  1081  2c91 20a722             	jsr fl_type
  1082  2c94 f021               	beq @nf
  1083  2c96 c90100             	cmp #F_FOR
  1084  2c99 d00b               	bne @skip
  1085  2c9b a51c051e           	+TST32 d7
  1086  2c9f f01c               	beq @found
  1087  2ca1 204423             	jsr fl_isvar
  1088  2ca4 f017               	beq @found
  1089                          @skip:
  1090  2ca6 a720               	lda [a0]
  1091  2ca8 c90200             	cmp #F_GOSUB
  1092  2cab f00a               	beq @nf
  1093  2cad c90500             	cmp #F_CALL
  1094  2cb0 f005               	beq @nf
  1095  2cb2 20ba22             	jsr fl_skip
  1096  2cb5 80da               	bra @l
  1097                          @nf:
  1098  2cb7 a907004ce31c       	+ERROR E_NF
  1099                          @found:
  1100  2cbd a03000a5209738c8...	+STD32 a0, D_CSP
  1101  2cca a5208528a522852a   	+MOV32 a0, a2			; the frame
  1102  2cd2 a00400             	ldy #FR_VAR
  1103  2cd5 a22400             	ldx #a1
  1104  2cd8 204e22             	jsr fl_ldl
  1105  2cdb a00200             	ldy #FR_KIND
  1106  2cde b728               	lda [a2],y
  1107  2ce0 c90300             	cmp #K_FLT
  1108  2ce3 d003               	bne @int
  1109  2ce5 4c702d             	jmp @flt
  1110                          @int:
  1111                          	; integer: var += step, compare with the limit
  1112  2ce8 c90100             	cmp #K_INT
  1113  2ceb d010               	bne @long
  1114  2ced a724               	lda [a1]
  1115  2cef 8504               	sta d1
  1116  2cf1 a00200             	ldy #2
  1117  2cf4 b724               	lda [a1],y
  1118  2cf6 8506               	sta d1+2
  1119  2cf8 203e2e             	jsr fl_sx
  1120  2cfb 800f               	bra @ia
  1121                          @long:
  1122  2cfd a00000             	ldy #0
  1123  2d00 a20000             	ldx #d0
  1124  2d03 204b2e             	jsr fl_lda1
  1125  2d06 a20400             	ldx #d1
  1126  2d09 204b2e             	jsr fl_lda1
  1127                          @ia:
  1128  2d0c 18                 	clc
  1129  2d0d a02800             	ldy #FR_STEP+8
  1130  2d10 a504               	lda d1
  1131  2d12 7728               	adc [a2],y
  1132  2d14 8504               	sta d1
  1133  2d16 c8                 	iny
  1134  2d17 c8                 	iny
  1135  2d18 a506               	lda d1+2
  1136  2d1a 7728               	adc [a2],y
  1137  2d1c 8506               	sta d1+2
  1138  2d1e a02400             	ldy #FR_STEP+4
  1139  2d21 a500               	lda d0
  1140  2d23 7728               	adc [a2],y
  1141  2d25 8500               	sta d0
  1142  2d27 c8                 	iny
  1143  2d28 c8                 	iny
  1144  2d29 a502               	lda d0+2
  1145  2d2b 7728               	adc [a2],y
  1146  2d2d 8502               	sta d0+2
  1147  2d2f a00200             	ldy #FR_KIND
  1148  2d32 b728               	lda [a2],y
  1149  2d34 c90100             	cmp #K_INT
  1150  2d37 d010               	bne @sl
  1151  2d39 a504               	lda d1
  1152  2d3b 8724               	sta [a1]
  1153  2d3d a00200             	ldy #2
  1154  2d40 a506               	lda d1+2
  1155  2d42 9724               	sta [a1],y
  1156  2d44 203e2e             	jsr fl_sx			; compare the 32 bit value, sign extended
  1157  2d47 800f               	bra @ic
  1158                          @sl:
  1159  2d49 a00000             	ldy #0
  1160  2d4c a20000             	ldx #d0
  1161  2d4f 20582e             	jsr fl_sta1
  1162  2d52 a20400             	ldx #d1
  1163  2d55 20582e             	jsr fl_sta1
  1164                          @ic:
  1165  2d58 a01400             	ldy #FR_LIMIT+4
  1166  2d5b a20800             	ldx #d2
  1167  2d5e 204e22             	jsr fl_ldl
  1168  2d61 a20c00             	ldx #d3
  1169  2d64 204e22             	jsr fl_ldl
  1170  2d67 209275             	jsr cmp64			; D4 = 1 equal, 2 less, 4 greater (var vs limit)
  1171  2d6a a02600             	ldy #FR_STEP+6			; the sign of the step
  1172  2d6d 829700             	brl @test
  1173                          @flt:
  1174  2d70 a5248520a5268522   	+MOV32 a1, a0
  1175  2d78 a9e0fc852ca91b00...	+LDI32 FPACC, a3
  1176  2d82 202774             	jsr fcopy
  1177  2d85 a5288520a52a8522   	+MOV32 a2, a0
  1178  2d8d 18a5206924008520...	+ADDI32 FR_STEP+4, a0
  1179  2d9c a9f0fc852ca91b00...	+LDI32 FPARG, a3
  1180  2da6 202774             	jsr fcopy
  1181  2da9 e220               	+A8
  1182  2dab a920               	lda #X
  1183  2dad 8f44fc1b           	sta FP_ADD
  1184  2db1 c220               	+A16
  1185  2db3 209974             	jsr fcheck
  1186  2db6 a9e0fc8520a91b00...	+LDI32 FPACC, a0
  1187  2dc0 a524852ca526852e   	+MOV32 a1, a3
  1188  2dc8 202774             	jsr fcopy
  1189  2dcb a5288520a52a8522   	+MOV32 a2, a0
  1190  2dd3 18a5206914008520...	+ADDI32 FR_LIMIT+4, a0
  1191  2de2 a9f0fc852ca91b00...	+LDI32 FPARG, a3
  1192  2dec 202774             	jsr fcopy
  1193  2def e220               	+A8
  1194  2df1 a920               	lda #X
  1195  2df3 8f4ffc1b           	sta FP_CMP
  1196  2df7 afbffc1b           	lda FPCOND
  1197  2dfb c220               	+A16
  1198  2dfd 29ff00             	and #$00ff
  1199  2e00 8510               	sta d4
  1200  2e02 6412               	stz d4+2
  1201  2e04 a02c00             	ldy #FR_STEP+12			; the sign of the step (the byte at +13)
  1202                          @test:
  1203  2e07 b728               	lda [a2],y
  1204  2e09 3007               	bmi @neg
  1205  2e0b a510               	lda d4
  1206  2e0d 290300             	and #3				; step >= 0: go on while var <= limit
  1207  2e10 8005               	bra @t
  1208                          @neg:
  1209  2e12 a510               	lda d4
  1210  2e14 290500             	and #5				; step < 0: go on while var >= limit
  1211                          @t:
  1212  2e17 aa                 	tax
  1213  2e18 a5288520a52a8522   	+MOV32 a2, a0
  1214  2e20 8a                 	txa
  1215  2e21 f006               	beq @done
  1216  2e23 20db22             	jsr fl_resume
  1217  2e26 4c1f1a             	jmp newstmt
  1218                          @done:
  1219  2e29 20ca22             	jsr fl_pop
  1220  2e2c 20ff21             	jsr fl_peek
  1221  2e2f c92c00             	cmp #','
  1222  2e32 d009               	bne @r
  1223  2e34 e634d002e636       	+INC32 a5
  1224  2e3a 4c6b2c             	jmp st_next
  1225                          @r:
  1226  2e3d 60                 	rts
  1227                          
  1228                          ; D0 = the sign of D1, extended
  1229                          fl_sx:
  1230  2e3e a20000             	ldx #0
  1231  2e41 a506               	lda d1+2
  1232  2e43 1001               	bpl @p
  1233  2e45 ca                 	dex
  1234                          @p:
  1235  2e46 8600               	stx d0
  1236  2e48 8602               	stx d0+2
  1237  2e4a 60                 	rts
  1238                          
  1239                          ; the long at [A1],Y to the pseudo register at X (fl_lda1), or back (fl_sta1). Y + 4
  1240                          fl_lda1:
  1241  2e4b b724               	lda [a1],y
  1242  2e4d 9500               	sta 0,x
  1243  2e4f c8                 	iny
  1244  2e50 c8                 	iny
  1245  2e51 b724               	lda [a1],y
  1246  2e53 9502               	sta 2,x
  1247  2e55 c8                 	iny
  1248  2e56 c8                 	iny
  1249  2e57 60                 	rts
  1250                          fl_sta1:
  1251  2e58 b500               	lda 0,x
  1252  2e5a 9724               	sta [a1],y
  1253  2e5c c8                 	iny
  1254  2e5d c8                 	iny
  1255  2e5e b502               	lda 2,x
  1256  2e60 9724               	sta [a1],y
  1257  2e62 c8                 	iny
  1258  2e63 c8                 	iny
  1259  2e64 60                 	rts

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
    11  2e65 205f39             	jsr target			; -> A1, D7
    12  2e68 d426d424           	+PUSH32 a1
    13  2e6c d41c               	pei (d7)
    14  2e6e a93d00850020c70f   	+EXPECT '='
    15  2e76 20f73b             	jsr eval
    16  2e79 68                 	pla
    17  2e7a 851c               	sta d7
    18  2e7c 688524688526       	+POP32 a1
    19  2e82 4cfa3a             	jmp assign
    20                          
    21                          ; PRINT [#n,] items: to file n if there's a #n (D_FOUT, for putc), else to the screen
    22                          st_print:
    23  2e85 20998f             	jsr pfile
    24  2e88 20ec2f             	jsr io_peek
    25  2e8b c9cb00             	cmp #TK_USING
    26  2e8e d005               	bne @p
    27  2e90 208e5a             	jsr st_using
    28  2e93 800f               	bra @r
    29                          @p:
    30  2e95 641c               	stz d7				; 1: the last item was ; or , (no new line)
    31  2e97 641e               	stz d7+2
    32  2e99 8015               	bra @l
    33                          @end:
    34  2e9b a51c051e           	+TST32 d7
    35  2e9f d003               	bne @r
    36  2ea1 20fc0d             	jsr crlf
    37                          @r:
    38  2ea4 a0f807e220a90097...	+CLRDB D_FOUT			; output back on the screen
    39  2eaf 60                 	rts
    40                          @l:
    41  2eb0 20ec2f             	jsr io_peek
    42  2eb3 f0e6               	beq @end
    43  2eb5 c93a00             	cmp #':'
    44  2eb8 f0e1               	beq @end
    45  2eba c9a200             	cmp #TK_ELSE
    46  2ebd f0dc               	beq @end
    47  2ebf a20100             	ldx #1
    48  2ec2 861c               	stx d7
    49  2ec4 641e               	stz d7+2
    50  2ec6 c93b00             	cmp #';'
    51  2ec9 d008               	bne @c
    52  2ecb e634d002e636       	+INC32 a5
    53  2ed1 80dd               	bra @l
    54                          @c:
    55  2ed3 c92c00             	cmp #','
    56  2ed6 d04a               	bne @t
    57  2ed8 e634d002e636       	+INC32 a5
    58  2ede a0f807b73829ff00   	+LDDB D_FOUT
    59  2ee6 d019               	bne @fz
    60                          @z:
    61  2ee8 20010e             	jsr space			; to the next 14 column zone
    62  2eeb af14fc1b           	lda IO_CON_CURSORH
    63  2eef 29ff00             	and #$00ff
    64                          @m:
    65  2ef2 c90e00             	cmp #14
    66  2ef5 9005               	bcc @mz
    67  2ef7 e90e00             	sbc #14
    68  2efa 80f6               	bra @m
    69                          @mz:
    70  2efc aa                 	tax
    71  2efd d0e9               	bne @z
    72  2eff 80af               	bra @l
    73                          @fz:
    74  2f01 20d68f             	jsr outcol			; a file: 14 - column MOD 14 spaces
    75  2f04 a500               	lda d0
    76                          @fm:
    77  2f06 c90e00             	cmp #14
    78  2f09 9005               	bcc @fmz
    79  2f0b e90e00             	sbc #14
    80  2f0e 80f6               	bra @fm
    81                          @fmz:
    82  2f10 49ffff             	eor #$ffff
    83  2f13 38                 	sec
    84  2f14 690e00             	adc #14
    85  2f17 8504               	sta d1
    86                          @fzl:
    87  2f19 20010e             	jsr space
    88  2f1c c604               	dec d1
    89  2f1e d0f9               	bne @fzl
    90  2f20 808e               	bra @l
    91                          @t:
    92  2f22 c9c900             	cmp #TK_TAB
    93  2f25 d017               	bne @s
    94  2f27 e634d002e636       	+INC32 a5
    95  2f2d 207e2f             	jsr parenbytep			; TAB(0) is the first column
    96                          @tl:
    97  2f30 20d68f             	jsr outcol
    98  2f33 a500               	lda d0
    99  2f35 c504               	cmp d1
   100  2f37 b021               	bcs @gl
   101  2f39 20010e             	jsr space
   102  2f3c 80f2               	bra @tl
   103                          @s:
   104  2f3e c9ca00             	cmp #TK_SPC
   105  2f41 d01a               	bne @e
   106  2f43 e634d002e636       	+INC32 a5
   107  2f49 207e2f             	jsr parenbytep
   108                          @sl:
   109  2f4c a504               	lda d1
   110  2f4e 29ff00             	and #$00ff
   111  2f51 f007               	beq @gl
   112  2f53 20010e             	jsr space
   113  2f56 c604               	dec d1
   114  2f58 80f2               	bra @sl
   115                          @gl:
   116  2f5a 8253ff             	brl @l
   117                          @e:
   118  2f5d 20862f             	jsr evalp
   119  2f60 20af2f             	jsr printva
   120  2f63 641c               	stz d7
   121  2f65 641e               	stz d7+2
   122  2f67 8246ff             	brl @l
   123                          
   124                          ; ( byte expression ) -> D1
   125                          parenbyte:
   126  2f6a a92800850020c70f   	+EXPECT '('
   127  2f72 204c80             	jsr evalbyte
   128  2f75 a92900850020c70f   	+EXPECT ')'
   129  2f7d 60                 	rts
   130                          
   131                          ; parenbyte while printing to a file: as evalp
   132                          parenbytep:
   133  2f7e 20972f             	jsr io_fsave
   134  2f81 206a2f             	jsr parenbyte
   135  2f84 8006               	bra io_frest
   136                          
   137                          ; eval while printing (PRINT, WRITE): the expression could call a function that prints
   138                          ; (to the screen or another file), so D_FOUT is 0 while it runs and put back after it
   139                          evalp:
   140  2f86 20972f             	jsr io_fsave
   141  2f89 20f73b             	jsr eval
   142                          	; fall into io_frest
   143                          
   144                          ; (branch here) D_FOUT = what io_fsave kept on the stack, then return
   145                          io_frest:
   146  2f8c 68                 	pla
   147  2f8d a0f807e2209738c2...	+STDB D_FOUT
   148  2f96 60                 	rts
   149                          
   150                          ; D_FOUT on the stack (under the return address: the caller pulls it with io_frest), then 0
   151                          io_fsave:
   152  2f97 a0f807b73829ff00   	+LDDB D_FOUT
   153  2f9f aa                 	tax
   154  2fa0 68                 	pla
   155  2fa1 da                 	phx
   156  2fa2 48                 	pha
   157  2fa3 a0f807e220a90097...	+CLRDB D_FOUT
   158  2fae 60                 	rts
   159                          
   160                          ; print VA: strings as they are, numbers with a space (or -) in front and a space after
   161                          printva:
   162  2faf a08000b738         	+LDD D_VA
   163  2fb4 c90300             	cmp #T_STR
   164  2fb7 d01d               	bne @n
   165  2fb9 a08400b7388520c8...	+LDD32 D_VA+4, a0
   166  2fc6 a08800b7388504c8...	+LDD32 D_VA+8, d1
   167  2fd3 4c930e             	jmp putn
   168                          @n:
   169  2fd6 200f78             	jsr numtext			; -> A0
   170  2fd9 a720               	lda [a0]
   171  2fdb 29ff00             	and #$00ff
   172  2fde c92d00             	cmp #'-'
   173  2fe1 f003               	beq @p
   174  2fe3 20010e             	jsr space
   175                          @p:
   176  2fe6 20480e             	jsr puts
   177  2fe9 4c010e             	jmp space
   178                          
   179                          ; peek, -> A = the character (high byte 0), Z set at the end of the line
   180                          io_peek:
   181  2fec 20b60f             	jsr peek
   182  2fef a500               	lda d0
   183  2ff1 29ff00             	and #$00ff
   184  2ff4 60                 	rts
   185                          
   186                          ; peeka0 (skip spaces at A0) for the text at A3: A0 = A3 first
   187                          io_pka3:
   188  2ff5 a52c8520a52e8522   	+MOV32 a3, a0
   189                          ; skip spaces at A0 -> A = the next byte (high byte 0), Z set if it's 0. keeps all but A0
   190                          io_pka0:
   191  2ffd a720               	lda [a0]
   192  2fff 29ff00             	and #$00ff
   193  3002 c92000             	cmp #' '
   194  3005 d008               	bne @r
   195  3007 e620d002e622       	+INC32 a0
   196  300d 80ee               	bra io_pka0
   197                          @r:
   198  300f 29ff00             	and #$00ff			; Z
   199  3012 60                 	rts
   200                          
   201                          ; ---------------------------------------------------------------- INPUT, LINE INPUT
   202                          
   203                          ; an optional "prompt" followed by ; or , : print it. carry set if it ended with a comma
   204                          io_prompt:
   205  3013 20ec2f             	jsr io_peek
   206  3016 c92200             	cmp #'"'
   207  3019 d01e               	bne @n
   208  301b 20f73b             	jsr eval			; the prompt
   209  301e 20af2f             	jsr printva
   210  3021 20ec2f             	jsr io_peek
   211  3024 c92c00             	cmp #','
   212  3027 d008               	bne @s
   213  3029 e634d002e636       	+INC32 a5
   214  302f 38                 	sec
   215  3030 60                 	rts
   216                          @s:
   217  3031 a93b00850020c70f   	+EXPECT ';'
   218                          @n:
   219  3039 18                 	clc
   220  303a 60                 	rts
   221                          
   222                          ; Ctrl-Z in INPUT / LINE INPUT
   223                          io_brk:
   224  303b a02c00b7388534c8...	+LDD32 D_STMT, a5
   225  3048 4c9721             	jmp do_break
   226                          
   227                          st_input:
   228  304b 20ec2f             	jsr io_peek
   229  304e c92300             	cmp #'#'
   230  3051 d003               	bne @nf
   231  3053 4c2396             	jmp st_finput
   232                          @nf:
   233  3056 a04c00a5349738c8...	+STD32 a5, D_INSAVE
   234                          @again:
   235  3063 201330             	jsr io_prompt
   236  3066 b006               	bcs @read
   237  3068 20190e             	jsr pstr
   238  306b 3f2000             	!tx "? ",0
   239                          @read:
   240  306e d436d434           	+PUSH32 a5
   241  3072 20150f             	jsr inputline
   242  3075 a500               	lda d0
   243  3077 30c2               	bmi io_brk
   244  3079 688534688536       	+POP32 a5
   245  307f a520852ca522852e   	+MOV32 a0, a3			; the typed line
   246                          @var:
   247  3087 d42ed42c           	+PUSH32 a3
   248  308b 205f39             	jsr target			; -> A1, D7
   249  308e 68852c68852e       	+POP32 a3
   250  3094 a52c8520a52e8522   	+MOV32 a3, a0
   251  309c 205931             	jsr field			; -> A0 = text, D1 = length, A3 after the field (keeps A1, D7)
   252  309f 200431             	jsr io_val
   253  30a2 d03b               	bne @redo
   254  30a4 d42ed42c           	+PUSH32 a3
   255  30a8 20fa3a             	jsr assign
   256  30ab 68852c68852e       	+POP32 a3
   257  30b1 20ec2f             	jsr io_peek
   258  30b4 c92c00             	cmp #','
   259  30b7 d00d               	bne @done
   260  30b9 e634d002e636       	+INC32 a5
   261  30bf 20f52f             	jsr io_pka3
   262  30c2 f01b               	beq @redo			; not enough typed
   263  30c4 80c1               	bra @var
   264                          @done:
   265  30c6 20f52f             	jsr io_pka3
   266  30c9 f013               	beq @r
   267  30cb 20190e             	jsr pstr
   268  30ce 3f45787472612069...	!tx "?Extra ignored",13,0
   269                          @r:
   270  30de 60                 	rts
   271                          @redo:
   272  30df 20190e             	jsr pstr
   273  30e2 3f5265646f206672...	!tx "?Redo from start",13,0
   274  30f4 a04c00b7388534c8...	+LDD32 D_INSAVE, a5
   275  3101 825fff             	brl @again
   276                          
   277                          ; the text at A0 (length D1) into VA for a variable of kind D7: a string as it is, or a
   278                          ; number (strnum). Z set if fine, clear if the text isn't a number. keeps A1, A3, D7
   279                          io_val:
   280  3104 a51c               	lda d7
   281  3106 c90400             	cmp #K_STR
   282  3109 f029               	beq io_vstr
   283  310b a5048500a5068502   	+MOV32 d1, d0
   284  3113 d426d424           	+PUSH32 a1
   285  3117 d42ed42c           	+PUSH32 a3
   286  311b d41c               	pei (d7)
   287  311d 20b77a             	jsr strnum
   288  3120 68                 	pla
   289  3121 851c               	sta d7
   290  3123 68852c68852e       	+POP32 a3
   291  3129 688524688526       	+POP32 a1
   292  312f a5000502           	+TST32 d0
   293  3133 60                 	rts
   294                          ; VA = the string at A0, length D1. Z set
   295                          io_vstr:
   296  3134 a08400             	ldy #D_VA+4
   297  3137 a520               	lda a0
   298  3139 9738               	sta [a6],y
   299  313b c8                 	iny
   300  313c c8                 	iny
   301  313d a522               	lda a0+2
   302  313f 9738               	sta [a6],y
   303  3141 c8                 	iny
   304  3142 c8                 	iny
   305  3143 a504               	lda d1
   306  3145 9738               	sta [a6],y
   307  3147 c8                 	iny
   308  3148 c8                 	iny
   309  3149 a506               	lda d1+2
   310  314b 9738               	sta [a6],y
   311  314d a90300             	lda #T_STR
   312  3150 a080009738         	+STD D_VA
   313  3155 a90000             	lda #0
   314  3158 60                 	rts
   315                          
   316                          ; the next field of an INPUT line at A0: a quoted string, or text up to a comma (spaces
   317                          ; around it removed). -> A0 = start, D1 = length, A3 = after it (and after its comma)
   318                          field:
   319  3159 20fd2f             	jsr io_pka0
   320  315c c92200             	cmp #'"'
   321  315f d00e               	bne @u
   322  3161 e620d002e622       	+INC32 a0
   323  3167 209631             	jsr io_scanq
   324  316a 20fd2f             	jsr io_pka0
   325  316d 8006               	bra @comma
   326                          @u:
   327  316f a92c00             	lda #','
   328  3172 20c531             	jsr io_scanu
   329                          @comma:
   330  3175 a720               	lda [a0]
   331  3177 29ff00             	and #$00ff
   332  317a c92c00             	cmp #','
   333  317d d006               	bne @r
   334  317f e620d002e622       	+INC32 a0
   335                          @r:
   336  3185 a520852ca522852e   	+MOV32 a0, a3
   337  318d a5288520a52a8522   	+MOV32 a2, a0
   338  3195 60                 	rts
   339                          
   340                          ; A0 just after an opening quote: A2 = A0, D1 = the length up to the closing quote (or the
   341                          ; end of the line), A0 after the closing quote (or at the zero)
   342                          io_scanq:
   343  3196 a5208528a522852a   	+MOV32 a0, a2
   344  319e a00000             	ldy #0
   345                          @l:
   346  31a1 b728               	lda [a2],y
   347  31a3 29ff00             	and #$00ff
   348  31a6 f00a               	beq @e
   349  31a8 c8                 	iny
   350  31a9 c92200             	cmp #'"'
   351  31ac d0f3               	bne @l
   352  31ae 98                 	tya
   353  31af 3a                 	dec
   354  31b0 8001               	bra @s
   355                          @e:
   356  31b2 98                 	tya
   357                          @s:
   358  31b3 8504               	sta d1
   359  31b5 6406               	stz d1+2
   360                          ; A0 = A2 + Y
   361                          io_a0y:
   362  31b7 98                 	tya
   363  31b8 18                 	clc
   364  31b9 6528               	adc a2
   365  31bb 8520               	sta a0
   366  31bd a52a               	lda a2+2
   367  31bf 690000             	adc #0
   368  31c2 8522               	sta a0+2
   369  31c4 60                 	rts
   370                          
   371                          ; text at A0 up to a zero, a comma or the character A: A2 = A0, A0 at the end, D1 = the
   372                          ; length without the spaces at the end
   373                          io_scanu:
   374  31c5 8580               	sta io_stop
   375  31c7 a5208528a522852a   	+MOV32 a0, a2
   376  31cf a00000             	ldy #0
   377                          @l:
   378  31d2 b728               	lda [a2],y
   379  31d4 29ff00             	and #$00ff
   380  31d7 f00c               	beq @e
   381  31d9 c92c00             	cmp #','
   382  31dc f007               	beq @e
   383  31de c580               	cmp io_stop
   384  31e0 f003               	beq @e
   385  31e2 c8                 	iny
   386  31e3 80ed               	bra @l
   387                          @e:
   388  31e5 20b731             	jsr io_a0y
   389                          @t:
   390  31e8 98                 	tya				; trim spaces off the end
   391  31e9 f00c               	beq @z
   392  31eb 88                 	dey
   393  31ec b728               	lda [a2],y
   394  31ee 29ff00             	and #$00ff
   395  31f1 c92000             	cmp #' '
   396  31f4 f0f2               	beq @t
   397  31f6 c8                 	iny
   398                          @z:
   399  31f7 8404               	sty d1
   400  31f9 6406               	stz d1+2
   401  31fb 60                 	rts
   402                          
   403                          ; LINE INPUT ["prompt";] string variable: the whole line
   404                          st_line:
   405  31fc 20ec2f             	jsr io_peek
   406  31ff c98400             	cmp #TK_INPUT
   407  3202 f003               	beq @i
   408  3204 4cfc46             	jmp st_gline
   409                          @i:
   410  3207 e634d002e636       	+INC32 a5
   411  320d 20ec2f             	jsr io_peek
   412  3210 c92300             	cmp #'#'
   413  3213 d003               	bne @nf
   414  3215 4c1697             	jmp st_flinput
   415                          @nf:
   416  3218 201330             	jsr io_prompt
   417  321b 205f39             	jsr target
   418  321e a51c               	lda d7
   419  3220 c90400             	cmp #K_STR
   420  3223 d03c               	bne @tm
   421  3225 d426d424           	+PUSH32 a1
   422  3229 d436d434           	+PUSH32 a5
   423  322d 20150f             	jsr inputline
   424  3230 a500               	lda d0
   425  3232 1003               	bpl @ok
   426  3234 4c3b30             	jmp io_brk
   427                          @ok:
   428  3237 688534688536       	+POP32 a5
   429  323d 688524688526       	+POP32 a1
   430  3243 a00000             	ldy #0
   431                          @len:
   432  3246 b720               	lda [a0],y
   433  3248 29ff00             	and #$00ff
   434  324b f003               	beq @le
   435  324d c8                 	iny
   436  324e 80f6               	bra @len
   437                          @le:
   438  3250 8404               	sty d1
   439  3252 6406               	stz d1+2
   440  3254 203431             	jsr io_vstr
   441  3257 a90400             	lda #K_STR
   442  325a 851c               	sta d7
   443  325c 641e               	stz d7+2
   444  325e 4cfa3a             	jmp assign
   445                          @tm:
   446  3261 a903004ce31c       	+ERROR E_TM
   447                          
   448                          ; ---------------------------------------------------------------- READ, DATA, RESTORE
   449                          
   450                          st_read:
   451                          @l:
   452  3267 205f39             	jsr target			; -> A1, D7
   453  326a d426d424           	+PUSH32 a1
   454  326e d41c               	pei (d7)
   455  3270 20b532             	jsr dataitem			; -> A0, D1
   456  3273 68                 	pla
   457  3274 851c               	sta d7
   458  3276 688524688526       	+POP32 a1
   459  327c 200431             	jsr io_val
   460  327f d014               	bne @sn
   461  3281 20fa3a             	jsr assign
   462  3284 20ec2f             	jsr io_peek
   463  3287 c92c00             	cmp #','
   464  328a d008               	bne @r
   465  328c e634d002e636       	+INC32 a5
   466  3292 80d3               	bra @l
   467                          @r:
   468  3294 60                 	rts
   469                          @sn:
   470  3295 a03400b7388540c8...	+LDD32 D_DATLIN, t0		; the error is in the DATA line
   471  32a2 a02800a5409738c8...	+STD32 t0, D_CURLIN
   472  32af a900004ce31c       	+ERROR E_SN
   473                          
   474                          ; the next DATA item -> A0 = text, D1 = length
   475                          dataitem:
   476  32b5 a03800b7388520c8...	+LDD32 D_DATPTR, a0
   477  32c2 a03400b7388524c8...	+LDD32 D_DATLIN, a1
   478  32cf a05a00b73829ff00   	+LDDB D_DATIN
   479  32d7 f015               	beq @search
   480  32d9 c90100             	cmp #1
   481  32dc f035               	beq @item
   482  32de 20fd2f             	jsr io_pka0			; after an item: a comma, or the end of the statement
   483  32e1 c92c00             	cmp #','
   484  32e4 d008               	bne @search
   485  32e6 e620d002e622       	+INC32 a0
   486  32ec 8025               	bra @item
   487                          @search:
   488  32ee a724               	lda [a1]			; no program at all
   489  32f0 f069               	beq @od
   490                          @sl:
   491  32f2 20fd2f             	jsr io_pka0
   492  32f5 f00d               	beq @next
   493  32f7 c93a00             	cmp #':'
   494  32fa f008               	beq @next
   495  32fc c98300             	cmp #TK_DATA
   496  32ff f00c               	beq @found
   497  3301 202710             	jsr skipstmt
   498                          @next:
   499  3304 207910             	jsr nextstmt
   500  3307 a500               	lda d0
   501  3309 3050               	bmi @od
   502  330b 80e5               	bra @sl
   503                          @found:
   504  330d e620d002e622       	+INC32 a0
   505                          @item:
   506  3313 20fd2f             	jsr io_pka0
   507  3316 c92200             	cmp #'"'
   508  3319 d00b               	bne @u
   509  331b e620d002e622       	+INC32 a0
   510  3321 209631             	jsr io_scanq
   511  3324 8006               	bra @save
   512                          @u:
   513  3326 a93a00             	lda #':'
   514  3329 20c531             	jsr io_scanu
   515                          @save:
   516  332c a03800a5209738c8...	+STD32 a0, D_DATPTR
   517  3339 a03400a5249738c8...	+STD32 a1, D_DATLIN
   518  3346 a90200             	lda #2
   519  3349 a05a00e2209738c2...	+STDB D_DATIN
   520  3352 a5288520a52a8522   	+MOV32 a2, a0
   521  335a 60                 	rts
   522                          @od:
   523  335b a909004ce31c       	+ERROR E_OD
   524                          
   525                          ; RESTORE [line]
   526                          st_restore:
   527  3361 20b60f             	jsr peek
   528  3364 200a10             	jsr isjump
   529  3367 b00f               	bcs @top
   530  3369 20fd05             	jsr jumpline
   531  336c 200d0b             	jsr findline
   532  336f a5040506           	+TST32 d1
   533  3373 f015               	beq @us
   534  3375 4c380d             	jmp restore_at
   535                          @top:
   536  3378 18a5386900408520...	+LEAD D_SIZE, a0
   537  3387 4c380d             	jmp restore_at
   538                          @us:
   539  338a a902004ce31c       	+ERROR E_US
   540                          
   541                          ; ---------------------------------------------------------------- DIM
   542                          
   543                          ; the SUBBLK bytes on the stack (as the caller sees them at S+1) are at A2 (bank 0)
   544                          st_dim:
   545  3390 207235             	jsr getname
   546  3393 a734               	lda [a5]
   547  3395 29ff00             	and #$00ff
   548  3398 c92800             	cmp #'('
   549  339b d054               	bne @sn
   550  339d 3b                 	tsc
   551  339e 38                 	sec
   552  339f e94800             	sbc #SUBBLK
   553  33a2 1b                 	tcs
   554  33a3 207c38             	jsr subscripts			; -> D6 = number of dimensions, the largest indexes at S+1
   555  33a6 20fd33             	jsr io_sub
   556  33a9 a618               	ldx d6
   557  33ab a00000             	ldy #0
   558                          @c:
   559  33ae 18                 	clc				; counts are one more than the largest index
   560  33af b728               	lda [a2],y
   561  33b1 690100             	adc #1
   562  33b4 9728               	sta [a2],y
   563  33b6 c8                 	iny
   564  33b7 c8                 	iny
   565  33b8 b728               	lda [a2],y
   566  33ba 690000             	adc #0
   567  33bd 9728               	sta [a2],y
   568  33bf c8                 	iny
   569  33c0 c8                 	iny
   570  33c1 ca                 	dex
   571  33c2 d0ea               	bne @c
   572  33c4 a51c               	lda d7
   573  33c6 098000             	ora #$80
   574  33c9 851c               	sta d7
   575  33cb 204f36             	jsr findvar
   576  33ce a5200522           	+TST32 a0
   577  33d2 d023               	bne @dd
   578  33d4 20fd33             	jsr io_sub
   579  33d7 203b3a             	jsr makearray
   580  33da 3b                 	tsc
   581  33db 18                 	clc
   582  33dc 694800             	adc #SUBBLK
   583  33df 1b                 	tcs
   584  33e0 20ec2f             	jsr io_peek
   585  33e3 c92c00             	cmp #','
   586  33e6 d008               	bne @r
   587  33e8 e634d002e636       	+INC32 a5
   588  33ee 80a0               	bra st_dim
   589                          @r:
   590  33f0 60                 	rts
   591                          @sn:
   592  33f1 a900004ce31c       	+ERROR E_SN
   593                          @dd:
   594  33f7 a90b004ce31c       	+ERROR E_DD
   595                          
   596                          ; A2 = the caller's S+1 (S+3 here)
   597                          io_sub:
   598  33fd 3b                 	tsc
   599  33fe 1a                 	inc
   600  33ff 1a                 	inc
   601  3400 1a                 	inc
   602  3401 8528               	sta a2
   603  3403 642a               	stz a2+2
   604  3405 60                 	rts
   605                          
   606                          ; ---------------------------------------------------------------- LOMEM, HIMEM
   607                          
   608                          ; HIMEM address: the last byte the variables can use. Clears the variables
   609                          st_himem:
   610  3406 204280             	jsr evaladdr
   611  3409 a5048500a5068502   	+MOV32 d1, d0
   612  3411 a502c91700d005a5...	+CMPI32 BASTOP, d0		; (below the file buffers)
   613  341d b052               	bcs io_fc
   614  341f a01000b7388508c8...	+LDD32 D_PRGEND, d2
   615  342c 18a5086900048508...	+ADDI32 1024, d2
   616  343b a502c50ad004a500...	+CMP32 d2, d0
   617  3445 902a               	bcc io_fc
   618  3447 a00800a5009738c8...	+STD32 d0, D_HIMEM
   619  3454 e600d002e602       	+INC32 d0
   620  345a a500               	lda d0
   621  345c 29feff             	and #$fffe
   622  345f 8500               	sta d0
   623  3461 a00c00a5009738c8...	+STD32 d0, D_MEMTOP
   624  346e 4cdb0c             	jmp clear_all
   625                          io_fc:
   626  3471 a906004ce31c       	+ERROR E_FC
   627                          
   628                          ; LOMEM address: use the BASIC buffer there, or start a new empty one there
   629                          st_lomem:
   630  3477 204280             	jsr evaladdr
   631  347a a5048500a5068502   	+MOV32 d1, d0
   632  3482 a500               	lda d0
   633  3484 4a                 	lsr
   634  3485 b0ea               	bcs io_fc
   635  3487 a502c90100d005a5...	+CMPI32 DEF_LOMEM, d0
   636  3493 90dc               	bcc io_fc
   637  3495 204591             	jsr closeall			; (the files belong to this block)
   638  3498 d43ad438           	+PUSH32 a6
   639  349c a5008538a502853a   	+MOV32 d0, a6
   640  34a4 207e02             	jsr checkblock
   641  34a7 f07a               	beq @use
   642                          	; nothing there: a new buffer, up to the same HIMEM (or the default HIMEM if the
   643                          	; current one is below the new buffer)
   644  34a9 a301               	lda 1,s
   645  34ab 8520               	sta a0
   646  34ad a303               	lda 3,s
   647  34af 8522               	sta a0+2
   648  34b1 a00800             	ldy #D_HIMEM
   649  34b4 b720               	lda [a0],y
   650  34b6 8500               	sta d0
   651  34b8 c8                 	iny
   652  34b9 c8                 	iny
   653  34ba b720               	lda [a0],y
   654  34bc 8502               	sta d0+2
   655  34be a502c91700d005a5...	+CMPI32 BASTOP, d0
   656  34ca 900a               	bcc @hb
   657  34cc a9ffff8500a91600...	+LDI32 DEF_HIMEM, d0
   658                          @hb:
   659  34d6 a5388504a53a8506   	+MOV32 a6, d1
   660  34de 18a5046900448504...	+ADDI32 D_SIZE+1024, d1
   661  34ed a502c506d004a500...	+CMP32 d1, d0
   662  34f7 b01f               	bcs @hm
   663  34f9 a9ffff8500a91600...	+LDI32 DEF_HIMEM, d0
   664  3503 a502c506d004a500...	+CMP32 d1, d0
   665  350d b009               	bcs @hm
   666  350f 68853868853a       	+POP32 a6
   667  3515 8259ff             	brl io_fc
   668                          @hm:
   669  3518 207a03             	jsr setup
   670  351b 20bb0c             	jsr do_new
   671  351e 68                 	pla
   672  351f 68                 	pla
   673  3520 4c6004             	jmp ready
   674                          @use:
   675  3523 68                 	pla
   676  3524 68                 	pla
   677  3525 a538               	lda a6
   678  3527 8f001000           	sta+3 BPTR
   679  352b a53a               	lda a6+2
   680  352d 8f021000           	sta+3 BPTR+2
   681  3531 206a03             	jsr nofiles			; (closed with the old block: none of its files are open)
   682  3534 a05207e220a90097...	+CLRDB D_LBLOK
   683  353f 20d902             	jsr checkprog
   684  3542 f003               	beq @ok
   685  3544 20db0c             	jsr clear_all
   686                          @ok:
   687  3547 a04000a900009738...	+CLRD32 D_CONTPTR
   688  3553 18a5386900288520...	+LEAD D_CSTTOP, a0
   689  3562 a03000a5209738c8...	+STD32 a0, D_CSP
   690  356f 4c6004             	jmp ready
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
    13  3572 20b60f             	jsr peek
    14  3575 a500               	lda d0
    15  3577 29ff00             	and #$00ff
    16  357a 20f635             	jsr xp_alpha
    17  357d b071               	bcs @sn
    18  357f a06000             	ldy #D_NAME
    19                          @l:
    20  3582 a734               	lda [a5]
    21  3584 29ff00             	and #$00ff
    22  3587 20f635             	jsr xp_alpha
    23  358a 9005               	bcc @c
    24  358c 200336             	jsr xp_digit
    25  358f b01c               	bcs @sfx
    26                          @c:
    27  3591 c96100             	cmp #'a'			; (crunch made it upper case already, apart from DATA/INPUT text)
    28  3594 9003               	bcc @u
    29  3596 e92000             	sbc #$20
    30                          @u:
    31  3599 e634d002e636       	+INC32 a5
    32  359f c08000             	cpy #D_NAME+32
    33  35a2 b04c               	bcs @sn
    34  35a4 e220               	+A8
    35  35a6 9738               	sta [a6],y
    36  35a8 c220               	+A16
    37  35aa c8                 	iny
    38  35ab 80d5               	bra @l
    39                          @sfx:
    40  35ad aa                 	tax				; the character after the name
    41  35ae 98                 	tya
    42  35af 38                 	sec
    43  35b0 e96000             	sbc #D_NAME
    44  35b3 a05e009738         	+STD D_NAMELEN
    45  35b8 8a                 	txa
    46  35b9 a20300             	ldx #K_FLT
    47  35bc c92400             	cmp #'$'
    48  35bf d005               	bne @i
    49  35c1 a20400             	ldx #K_STR
    50  35c4 801f               	bra @t
    51                          @i:
    52  35c6 c92500             	cmp #'%'
    53  35c9 d005               	bne @lg
    54  35cb a20100             	ldx #K_INT
    55  35ce 8015               	bra @t
    56                          @lg:
    57  35d0 c92600             	cmp #'&'
    58  35d3 d016               	bne @r
    59  35d5 a00100             	ldy #1
    60  35d8 b734               	lda [a5],y
    61  35da 29ff00             	and #$00ff
    62  35dd c94800             	cmp #'H'			; &H after a name starts a number, not a suffix
    63  35e0 f009               	beq @r
    64  35e2 a20200             	ldx #K_LONG
    65                          @t:
    66  35e5 e634d002e636       	+INC32 a5
    67                          @r:
    68  35eb 861c               	stx d7
    69  35ed 641e               	stz d7+2
    70  35ef 60                 	rts
    71                          @sn:
    72  35f0 a900004ce31c       	+ERROR E_SN
    73                          
    74                          ; A = a character (high byte 0): carry clear if it's a letter. keeps A, X and Y
    75                          xp_alpha:
    76  35f6 48                 	pha
    77  35f7 29dfff             	and #$ffdf
    78  35fa 38                 	sec
    79  35fb e94100             	sbc #'A'
    80  35fe c91a00             	cmp #26
    81  3601 68                 	pla
    82  3602 60                 	rts
    83                          
    84                          ; A = a character (high byte 0): carry clear if it's a digit. keeps A, X and Y
    85                          xp_digit:
    86  3603 48                 	pha
    87  3604 38                 	sec
    88  3605 e93000             	sbc #'0'
    89  3608 c90a00             	cmp #10
    90  360b 68                 	pla
    91  360c 60                 	rts
    92                          
    93                          ; xp_key = D7.b | D_NAMELEN.b << 8, t0 = A6+D_NAME-6 (so [t0],y lines up with [entry],y)
    94                          ; -> X = the name length
    95                          xp_mkkey:
    96  360d a05e00b738         	+LDD D_NAMELEN
    97  3612 aa                 	tax
    98  3613 eb                 	xba
    99  3614 8580               	sta xp_key
   100  3616 a51c               	lda d7
   101  3618 29ff00             	and #$00ff
   102  361b 0580               	ora xp_key
   103  361d 8580               	sta xp_key
   104  361f 18a538695a008540...	+LEAD D_NAME-6, t0
   105  362e 60                 	rts
   106                          
   107                          ; the entry at A0: Z set if it's D7/D_NAME (xp_mkkey made the key)
   108                          xp_match:
   109  362f a00400             	ldy #4
   110  3632 b720               	lda [a0],y
   111  3634 c580               	cmp xp_key
   112  3636 d016               	bne @r
   113  3638 eb                 	xba
   114  3639 29ff00             	and #$00ff
   115  363c aa                 	tax
   116  363d a00600             	ldy #6
   117  3640 e220               	+A8
   118                          @c:
   119  3642 b720               	lda [a0],y
   120  3644 d740               	cmp [t0],y
   121  3646 d004               	bne @x
   122  3648 c8                 	iny
   123  3649 ca                 	dex
   124  364a d0f6               	bne @c
   125                          @x:
   126  364c c220               	+A16
   127                          @r:
   128  364e 60                 	rts
   129                          
   130                          ; find the variable D_NAME of kind D7 (bit 7 = array) -> A0 entry, or 0 (Z set if 0).
   131                          ; keeps D7
   132                          findvar:
   133  364f 200d36             	jsr xp_mkkey
   134  3652 a01407b738c8c817...	+TSTD32 D_FNFRAME
   135  365b f059               	beq @vars
   136  365d a51c               	lda d7
   137  365f 29ff00             	and #$00ff
   138  3662 c94000             	cmp #$40
   139  3665 b04f               	bcs @vars
   140  3667 a01407b7388528c8...	+LDD32 D_FNFRAME, a2
   141                          @fr:
   142  3674 a00400             	ldy #FN_CNT
   143  3677 b728               	lda [a2],y
   144  3679 8582               	sta xp_cnt
   145  367b 18                 	clc
   146  367c a528               	lda a2
   147  367e 691000             	adc #FN_ENT
   148  3681 8520               	sta a0
   149  3683 a52a               	lda a2+2
   150  3685 690000             	adc #0
   151  3688 8522               	sta a0+2
   152                          @fl:
   153  368a a582               	lda xp_cnt
   154  368c f018               	beq @fn
   155  368e c682               	dec xp_cnt
   156  3690 202f36             	jsr xp_match
   157  3693 f063               	beq @ok				; a parameter: A0 is laid out like a variable
   158  3695 18a5206938008520...	+ADDI32 FN_ESIZE, a0
   159  36a4 80e4               	bra @fl
   160                          @fn:
   161  36a6 a00200             	ldy #FN_PREV+2			; the next call out
   162  36a9 b728               	lda [a2],y
   163  36ab aa                 	tax
   164  36ac a728               	lda [a2]
   165  36ae 8528               	sta a2
   166  36b0 862a               	stx a2+2
   167  36b2 052a               	ora a2+2
   168  36b4 d0be               	bne @fr
   169                          @vars:
   170  36b6 a01400b7388520c8...	+LDD32 D_VARBOT, a0
   171  36c3 a00c00b7388528c8...	+LDD32 D_MEMTOP, a2
   172                          @l:
   173  36d0 a522c52ad004a520...	+CMP32 a2, a0
   174  36da b018               	bcs @nf
   175  36dc 202f36             	jsr xp_match
   176  36df f017               	beq @ok
   177  36e1 18                 	clc
   178  36e2 a520               	lda a0
   179  36e4 6720               	adc [a0]
   180  36e6 aa                 	tax
   181  36e7 a00200             	ldy #2
   182  36ea a522               	lda a0+2
   183  36ec 7720               	adc [a0],y
   184  36ee 8522               	sta a0+2
   185  36f0 8620               	stx a0
   186  36f2 80dc               	bra @l
   187                          @nf:
   188  36f4 64206422           	+CLR32 a0
   189                          @ok:
   190  36f8 a5200522           	+TST32 a0
   191  36fc 60                 	rts
   192                          
   193                          ; A0 = a variable entry -> A1 = its data (D0 = the name length rounded up to even)
   194                          vardata:
   195  36fd a00500             	ldy #5
   196  3700 b720               	lda [a0],y
   197  3702 29ff00             	and #$00ff
   198  3705 1a                 	inc
   199  3706 29feff             	and #$fffe
   200  3709 8500               	sta d0
   201  370b 6402               	stz d0+2
   202  370d 18                 	clc
   203  370e 690600             	adc #6
   204  3711 6520               	adc a0				; (no carry out of the add above)
   205  3713 8524               	sta a1
   206  3715 a522               	lda a0+2
   207  3717 690000             	adc #0
   208  371a 8526               	sta a1+2
   209  371c 60                 	rts
   210                          
   211                          ; sizes of the kinds
   212                          ksize:
   213  371d 0004080a08         	!byte 0,4,8,10,8
   214                          
   215                          ; the scalar D_NAME of kind D7: find it or make it -> A1 data. keeps D7
   216                          scalar:
   217  3722 204f36             	jsr findvar
   218  3725 f003               	beq @new
   219  3727 4cfd36             	jmp vardata
   220                          @new:
   221  372a a51c               	lda d7
   222  372c 29ff00             	and #$00ff
   223  372f aa                 	tax
   224  3730 bd1d37             	lda ksize,x
   225  3733 29ff00             	and #$00ff
   226  3736 8518               	sta d6
   227  3738 641a               	stz d6+2
   228                          	; fall into newvar
   229                          
   230                          ; make a variable D_NAME of kind D7 with D6 bytes of data (even) -> A0 entry, A1 data
   231                          ; (zeroed). Only done when no temporary strings are in use. keeps D7
   232                          newvar:
   233  373a a05e00b738         	+LDD D_NAMELEN
   234  373f 1a                 	inc
   235  3740 29feff             	and #$fffe
   236  3743 18                 	clc
   237  3744 690600             	adc #6
   238  3747 8500               	sta d0
   239  3749 6402               	stz d0+2
   240  374b 18a50065188500a5...	+ADD32 d6, d0			; entry size
   241  3758 203c38             	jsr @room
   242  375b 9037               	bcc @ok
   243  375d a02400b738c8c817...	+TSTD32 D_GARBAGE
   244  3766 f026               	beq @om
   245  3768 d402d400           	+PUSH32 d0
   246  376c d41ad418           	+PUSH32 d6
   247  3770 d41ed41c           	+PUSH32 d7
   248  3774 20987e             	jsr gc
   249  3777 68851c68851e       	+POP32 d7
   250  377d 68851868851a       	+POP32 d6
   251  3783 688500688502       	+POP32 d0
   252  3789 203c38             	jsr @room
   253  378c 9006               	bcc @ok
   254                          @om:
   255  378e a901004ce31c       	+ERROR E_OM
   256                          @ok:
   257                          	; the new entry goes below any temporary strings still in use (an FN body making a
   258                          	; variable while the caller is half way through an expression); its size then covers
   259                          	; them too, so the table can still be walked
   260  3794 a02000b7388520c8...	+LDD32 D_TMPPTR, a0
   261  37a1 38a520e5008520a5...	+SUB32 d0, a0
   262  37ae a01400b7388504c8...	+LDD32 D_VARBOT, d1
   263  37bb 38a504e5208504a5...	+SUB32 a0, d1
   264  37c8 a01400a5209738c8...	+STD32 a0, D_VARBOT
   265  37d5 a02000a5209738c8...	+STD32 a0, D_TMPPTR
   266  37e2 a504               	lda d1
   267  37e4 8720               	sta [a0]
   268  37e6 a00200             	ldy #2
   269  37e9 a506               	lda d1+2
   270  37eb 9720               	sta [a0],y
   271  37ed 200d36             	jsr xp_mkkey			; -> X = the name length
   272  37f0 a00400             	ldy #4
   273  37f3 a580               	lda xp_key
   274  37f5 9720               	sta [a0],y			; kind, name length
   275  37f7 a00600             	ldy #6
   276  37fa e220               	+A8
   277                          @n:
   278  37fc b740               	lda [t0],y
   279  37fe 9720               	sta [a0],y
   280  3800 c8                 	iny
   281  3801 ca                 	dex
   282  3802 d0f8               	bne @n
   283  3804 c220               	+A16
   284  3806 20fd36             	jsr vardata
   285  3809 a5248540a5268542   	+MOV32 a1, t0
   286  3811 a5188544a51a8546   	+MOV32 d6, t1			; bytes to clear
   287  3819 a00000             	ldy #0
   288                          @z:
   289  381c a90000             	lda #0
   290  381f a646               	ldx t1+2
   291  3821 f00c               	beq @lo
   292                          @zk:					; 64K at a time
   293  3823 9740               	sta [t0],y
   294  3825 c8                 	iny
   295  3826 c8                 	iny
   296  3827 d0fa               	bne @zk
   297  3829 e642               	inc t0+2
   298  382b c646               	dec t1+2
   299  382d 80ed               	bra @z
   300                          @lo:
   301  382f a644               	ldx t1
   302  3831 f008               	beq @r
   303                          @zl:
   304  3833 9740               	sta [t0],y
   305  3835 c8                 	iny
   306  3836 c8                 	iny
   307  3837 ca                 	dex
   308  3838 ca                 	dex
   309  3839 d0f8               	bne @zl
   310                          @r:
   311  383b 60                 	rts
   312                          @room:					; carry set if D0 bytes don't fit below the variables
   313  383c a02000b7388504c8...	+LDD32 D_TMPPTR, d1
   314  3849 a01c00             	ldy #D_STRTOP
   315  384c 38                 	sec
   316  384d a504               	lda d1
   317  384f f738               	sbc [a6],y
   318  3851 8504               	sta d1
   319  3853 c8                 	iny
   320  3854 c8                 	iny
   321  3855 a506               	lda d1+2
   322  3857 f738               	sbc [a6],y
   323  3859 8506               	sta d1+2
   324  385b 38a504e900018504...	+SUBI32 256, d1
   325  386a 900e               	bcc @no
   326  386c a506c502d004a504...	+CMP32 d0, d1
   327  3876 9002               	bcc @no
   328  3878 18                 	clc
   329  3879 60                 	rts
   330                          @no:
   331  387a 38                 	sec
   332  387b 60                 	rts
   333                          
   334                          ; subscripts in parentheses at A5, for the array D_NAME of kind D7. The caller makes
   335                          ; SUBBLK bytes on the stack: the values go there (up to 8, longs, at S+1 for the caller).
   336                          ; D6 = how many. Keeps the name and D7 (expressions in the subscripts can use other
   337                          ; variables). Block: +0 the values, +32 name length, +34 kind, +36 name, +68 count
   338                          SUBBLK		= 72
   339                          subscripts:
   340  387c a05e00b738         	+LDD D_NAMELEN
   341  3881 8323               	sta 3+32,s
   342  3883 a51c               	lda d7
   343  3885 8325               	sta 3+34,s
   344  3887 202a39             	jsr xp_blk
   345  388a a02400             	ldy #36
   346                          @sv:
   347  388d b744               	lda [t1],y
   348  388f 9740               	sta [t0],y
   349  3891 c8                 	iny
   350  3892 c8                 	iny
   351  3893 c04400             	cpy #68
   352  3896 d0f5               	bne @sv
   353  3898 a90000             	lda #0
   354  389b 8347               	sta 3+68,s
   355  389d e634d002e636       	+INC32 a5			; the (
   356                          @l:
   357  38a3 20f73b             	jsr eval
   358  38a6 18a5386980008520...	+LEAD D_VA, a0
   359  38b5 20f774             	jsr toint
   360  38b8 a5000502           	+TST32 d0
   361  38bc d00e               	bne @bs
   362  38be a506               	lda d1+2
   363  38c0 c90001             	cmp #$0100
   364  38c3 b007               	bcs @bs
   365  38c5 a347               	lda 3+68,s
   366  38c7 c90800             	cmp #8
   367  38ca 9006               	bcc @k
   368                          @bs:
   369  38cc a90a004ce31c       	+ERROR E_BS
   370                          @k:
   371  38d2 202a39             	jsr xp_blk
   372  38d5 a347               	lda 3+68,s
   373  38d7 0a                 	asl
   374  38d8 0a                 	asl
   375  38d9 a8                 	tay
   376  38da a504               	lda d1
   377  38dc 9740               	sta [t0],y
   378  38de c8                 	iny
   379  38df c8                 	iny
   380  38e0 a506               	lda d1+2
   381  38e2 9740               	sta [t0],y
   382  38e4 a347               	lda 3+68,s
   383  38e6 1a                 	inc
   384  38e7 8347               	sta 3+68,s
   385  38e9 20b60f             	jsr peek
   386  38ec e634d002e636       	+INC32 a5
   387  38f2 a500               	lda d0
   388  38f4 29ff00             	and #$00ff
   389  38f7 c92c00             	cmp #','
   390  38fa f0a7               	beq @l
   391  38fc c92900             	cmp #')'
   392  38ff d023               	bne @sn
   393  3901 a323               	lda 3+32,s
   394  3903 a05e009738         	+STD D_NAMELEN
   395  3908 a325               	lda 3+34,s
   396  390a 851c               	sta d7
   397  390c 202a39             	jsr xp_blk
   398  390f a02400             	ldy #36
   399                          @rs:
   400  3912 b740               	lda [t0],y
   401  3914 9744               	sta [t1],y
   402  3916 c8                 	iny
   403  3917 c8                 	iny
   404  3918 c04400             	cpy #68
   405  391b d0f5               	bne @rs
   406  391d a347               	lda 3+68,s
   407  391f 8518               	sta d6
   408  3921 641a               	stz d6+2
   409  3923 60                 	rts
   410                          @sn:
   411  3924 a900004ce31c       	+ERROR E_SN
   412                          
   413                          ; (called by subscripts only) t0 = subscripts' block on the stack, t1 = A6+D_NAME-36
   414                          xp_blk:
   415  392a 3b                 	tsc
   416  392b 18                 	clc
   417  392c 690500             	adc #5
   418  392f 8540               	sta t0
   419  3931 6442               	stz t0+2
   420  3933 18a538693c008544...	+LEAD D_NAME-36, t1
   421  3942 60                 	rts
   422                          
   423                          ; D0 = D0 * D1 (the low 32 bits). keeps the other registers
   424                          xp_mullo:
   425  3943 a5008560a5028562   	+MOV32 d0, rt_x
   426  394b a5048564a5068566   	+MOV32 d1, rt_y
   427  3953 20f600             	jsr rt_mulu32
   428  3956 a5688500a56a8502   	+MOV32 rt_r, d0
   429  395e 60                 	rts
   430                          
   431                          ; an assignment target at A5 (variable or array element) -> A1 data, D7 kind
   432                          target:
   433  395f 207235             	jsr getname
   434  3962 a734               	lda [a5]
   435  3964 29ff00             	and #$00ff
   436  3967 c92800             	cmp #'('
   437  396a f003               	beq @a
   438  396c 4c2237             	jmp scalar
   439                          @a:
   440  396f a90100             	lda #1				; make the array if it isn't there
   441  3972 8514               	sta d5
   442  3974 6416               	stz d5+2
   443                          	; fall into arrayref
   444                          
   445                          ; an array element: D_NAME, kind D7, A5 at the (. The array has to have been made with
   446                          ; DIM (D5 isn't used any more)
   447                          ; -> A1 element, D7 kind
   448                          arrayref:
   449  3976 a514               	lda d5
   450  3978 48                 	pha
   451  3979 3b                 	tsc
   452  397a 38                 	sec
   453  397b e94800             	sbc #SUBBLK
   454  397e 1b                 	tcs
   455  397f 207c38             	jsr subscripts
   456  3982 a349               	lda SUBBLK+1,s
   457  3984 8514               	sta d5
   458  3986 a51c               	lda d7
   459  3988 098000             	ora #$80
   460  398b 851c               	sta d7
   461  398d 204f36             	jsr findvar
   462  3990 d006               	bne @have
   463  3992 a91a004ce31c       	+ERROR E_AN			; no DIM for it
   464                          @have:
   465  3998 20fd36             	jsr vardata			; A1 = ndims.w, counts
   466  399b a724               	lda [a1]
   467  399d c518               	cmp d6
   468  399f f006               	beq @nd
   469                          @bs:
   470  39a1 a90a004ce31c       	+ERROR E_BS
   471                          @nd:
   472  39a7 18a5246902008524...	+ADDI32 2, a1
   473                          	; offset = ((i0 * c1 + i1) * c2 + i2) ...
   474  39b6 64006402           	+CLR32 d0
   475  39ba 3b                 	tsc
   476  39bb 1a                 	inc
   477  39bc 8548               	sta t2				; the indexes
   478  39be 644a               	stz t2+2
   479  39c0 644c               	stz t3
   480                          @o:
   481  39c2 a724               	lda [a1]			; count
   482  39c4 8504               	sta d1
   483  39c6 a00200             	ldy #2
   484  39c9 b724               	lda [a1],y
   485  39cb 8506               	sta d1+2
   486  39cd 18a5246904008524...	+ADDI32 4, a1
   487  39dc a44c               	ldy t3				; index
   488  39de b748               	lda [t2],y
   489  39e0 8508               	sta d2
   490  39e2 c8                 	iny
   491  39e3 c8                 	iny
   492  39e4 b748               	lda [t2],y
   493  39e6 850a               	sta d2+2
   494  39e8 a50ac506d004a508...	+CMP32 d1, d2
   495  39f2 b0ad               	bcs @bs
   496  39f4 204339             	jsr xp_mullo
   497  39f7 18a50065088500a5...	+ADD32 d2, d0
   498  3a04 a54c               	lda t3
   499  3a06 18                 	clc
   500  3a07 690400             	adc #4
   501  3a0a 854c               	sta t3
   502  3a0c 4a                 	lsr
   503  3a0d 4a                 	lsr
   504  3a0e c518               	cmp d6
   505  3a10 d0b0               	bne @o
   506  3a12 a51c               	lda d7
   507  3a14 297f00             	and #$007f
   508  3a17 851c               	sta d7
   509  3a19 aa                 	tax
   510  3a1a bd1d37             	lda ksize,x
   511  3a1d 29ff00             	and #$00ff
   512  3a20 8504               	sta d1
   513  3a22 6406               	stz d1+2
   514  3a24 204339             	jsr xp_mullo
   515  3a27 18a52465008524a5...	+ADD32 d0, a1
   516  3a34 3b                 	tsc
   517  3a35 18                 	clc
   518  3a36 694a00             	adc #SUBBLK+2
   519  3a39 1b                 	tcs
   520  3a3a 60                 	rts
   521                          
   522                          ; make array D_NAME of kind D7 (bit 7 set or not) with D6 dimensions, counts at A2
   523                          makearray:
   524  3a3b a51c               	lda d7
   525  3a3d 098000             	ora #$80
   526  3a40 851c               	sta d7
   527  3a42 a90100             	lda #1				; elements
   528  3a45 8510               	sta d4
   529  3a47 6412               	stz d4+2
   530  3a49 644c               	stz t3
   531                          @t:
   532  3a4b a44c               	ldy t3
   533  3a4d b728               	lda [a2],y
   534  3a4f 8564               	sta rt_y
   535  3a51 c8                 	iny
   536  3a52 c8                 	iny
   537  3a53 b728               	lda [a2],y
   538  3a55 8566               	sta rt_y+2
   539  3a57 0564               	ora rt_y
   540  3a59 f018               	beq @fc
   541  3a5b a5108560a5128562   	+MOV32 d4, rt_x
   542  3a63 20f600             	jsr rt_mulu32
   543  3a66 a56c               	lda rt_r+4
   544  3a68 056e               	ora rt_r+6
   545  3a6a d007               	bne @fc
   546  3a6c a56a               	lda rt_r+2
   547  3a6e c90001             	cmp #$0100
   548  3a71 9006               	bcc @k
   549                          @fc:
   550  3a73 a906004ce31c       	+ERROR E_FC
   551                          @k:
   552  3a79 a5688510a56a8512   	+MOV32 rt_r, d4
   553  3a81 a54c               	lda t3
   554  3a83 18                 	clc
   555  3a84 690400             	adc #4
   556  3a87 854c               	sta t3
   557  3a89 4a                 	lsr
   558  3a8a 4a                 	lsr
   559  3a8b c518               	cmp d6
   560  3a8d d0bc               	bne @t
   561  3a8f a51c               	lda d7
   562  3a91 297f00             	and #$007f
   563  3a94 aa                 	tax
   564  3a95 bd1d37             	lda ksize,x
   565  3a98 29ff00             	and #$00ff
   566  3a9b 8504               	sta d1
   567  3a9d 6406               	stz d1+2
   568  3a9f a5108500a5128502   	+MOV32 d4, d0
   569  3aa7 204339             	jsr xp_mullo			; bytes of elements
   570  3aaa d41ad418           	+PUSH32 d6
   571  3aae d42ad428           	+PUSH32 a2
   572  3ab2 a518               	lda d6
   573  3ab4 0a                 	asl
   574  3ab5 0a                 	asl
   575  3ab6 1a                 	inc
   576  3ab7 1a                 	inc
   577  3ab8 18                 	clc
   578  3ab9 6500               	adc d0
   579  3abb 8518               	sta d6				; data size
   580  3abd a502               	lda d0+2
   581  3abf 690000             	adc #0
   582  3ac2 851a               	sta d6+2
   583  3ac4 203a37             	jsr newvar
   584  3ac7 68852868852a       	+POP32 a2
   585  3acd 68851868851a       	+POP32 d6
   586  3ad3 a518               	lda d6
   587  3ad5 8724               	sta [a1]
   588  3ad7 18a5246902008524...	+ADDI32 2, a1
   589  3ae6 a518               	lda d6
   590  3ae8 0a                 	asl
   591  3ae9 0a                 	asl
   592  3aea 854c               	sta t3
   593  3aec a00000             	ldy #0
   594                          @c:
   595  3aef b728               	lda [a2],y
   596  3af1 9724               	sta [a1],y
   597  3af3 c8                 	iny
   598  3af4 c8                 	iny
   599  3af5 c44c               	cpy t3
   600  3af7 d0f6               	bne @c
   601  3af9 60                 	rts
   602                          
   603                          ; store VA in the variable at A1 of kind D7
   604                          assign:
   605  3afa a51c               	lda d7
   606  3afc c90400             	cmp #K_STR
   607  3aff f079               	beq @str
   608  3b01 a08000b738         	+LDD D_VA
   609  3b06 c90300             	cmp #T_STR
   610  3b09 f07c               	beq @tm
   611  3b0b 18a5386980008520...	+LEAD D_VA, a0
   612  3b1a a51c               	lda d7
   613  3b1c c90300             	cmp #K_FLT
   614  3b1f f03a               	beq @flt
   615  3b21 d426d424           	+PUSH32 a1
   616  3b25 d41ed41c           	+PUSH32 d7
   617  3b29 20f774             	jsr toint
   618  3b2c 68851c68851e       	+POP32 d7
   619  3b32 688524688526       	+POP32 a1
   620  3b38 a00000             	ldy #0
   621  3b3b a51c               	lda d7
   622  3b3d c90100             	cmp #K_INT
   623  3b40 f00e               	beq @i32
   624  3b42 a500               	lda d0
   625  3b44 8724               	sta [a1]
   626  3b46 a00200             	ldy #2
   627  3b49 a502               	lda d0+2
   628  3b4b 9724               	sta [a1],y
   629  3b4d a00400             	ldy #4
   630                          @i32:
   631  3b50 a504               	lda d1
   632  3b52 9724               	sta [a1],y
   633  3b54 c8                 	iny
   634  3b55 c8                 	iny
   635  3b56 a506               	lda d1+2
   636  3b58 9724               	sta [a1],y
   637  3b5a 60                 	rts
   638                          @flt:
   639  3b5b d426d424           	+PUSH32 a1
   640  3b5f 204f75             	jsr toflt
   641  3b62 68852c68852e       	+POP32 a3
   642  3b68 18a5386984008520...	+LEAD D_VA+4, a0
   643  3b77 4c2774             	jmp fcopy
   644                          @str:
   645  3b7a a08000b738         	+LDD D_VA
   646  3b7f c90300             	cmp #T_STR
   647  3b82 d003               	bne @tm
   648  3b84 4cf67c             	jmp strassign
   649                          @tm:
   650  3b87 a903004ce31c       	+ERROR E_TM
   651                          
   652                          ; load the variable at A1 of kind D7 into VA
   653                          loadvar:
   654  3b8d 18a5386980008520...	+LEAD D_VA, a0
   655  3b9c a51c               	lda d7
   656  3b9e c90100             	cmp #K_INT
   657  3ba1 f039               	beq @i32
   658  3ba3 a20800             	ldx #8
   659  3ba6 a00100             	ldy #T_INT
   660  3ba9 c90400             	cmp #K_STR
   661  3bac d003               	bne @nf
   662  3bae a00300             	ldy #T_STR
   663                          @nf:
   664  3bb1 c90300             	cmp #K_FLT
   665  3bb4 d006               	bne @cp
   666  3bb6 a00200             	ldy #T_FLT
   667  3bb9 a20a00             	ldx #10
   668                          @cp:
   669  3bbc 98                 	tya
   670  3bbd 8720               	sta [a0]			; the type
   671  3bbf 18a5386984008540...	+LEAD D_VA+4, t0
   672  3bce a00000             	ldy #0
   673                          @l:
   674  3bd1 b724               	lda [a1],y
   675  3bd3 9740               	sta [t0],y
   676  3bd5 c8                 	iny
   677  3bd6 c8                 	iny
   678  3bd7 ca                 	dex
   679  3bd8 ca                 	dex
   680  3bd9 d0f6               	bne @l
   681  3bdb 60                 	rts
   682                          @i32:
   683  3bdc a724               	lda [a1]
   684  3bde 8504               	sta d1
   685  3be0 a00200             	ldy #2
   686  3be3 b724               	lda [a1],y
   687  3be5 8506               	sta d1+2
   688  3be7 a20000             	ldx #0
   689  3bea c90080             	cmp #$8000
   690  3bed 9001               	bcc @p
   691  3bef ca                 	dex
   692                          @p:
   693  3bf0 8600               	stx d0
   694  3bf2 8602               	stx d0+2
   695  3bf4 4cc480             	jmp setint
   696                          
   697                          ; ---------------------------------------------------------------- expressions
   698                          
   699                          ; evaluate the expression at A5 into VA
   700                          eval:
   701  3bf7 3b                 	tsc
   702  3bf8 c90020             	cmp #STKLIMIT
   703  3bfb b006               	bcs ex_xor
   704  3bfd a90e004ce31c       	+ERROR E_ST
   705                          
   706                          ex_xor:
   707  3c03 a20000             	ldx #xp_dxor-xp_d
   708  3c06 8021               	bra xp_level
   709                          ex_or:
   710  3c08 a20800             	ldx #xp_dor-xp_d
   711  3c0b 801c               	bra xp_level
   712                          ex_and:
   713  3c0d a21000             	ldx #xp_dand-xp_d
   714  3c10 8017               	bra xp_level
   715                          ex_add:
   716  3c12 a21800             	ldx #xp_dadd-xp_d
   717  3c15 8012               	bra xp_level
   718                          ex_mod:
   719  3c17 a22000             	ldx #xp_dmod-xp_d
   720  3c1a 800d               	bra xp_level
   721                          ex_idiv:
   722  3c1c a22800             	ldx #xp_didiv-xp_d
   723  3c1f 8008               	bra xp_level
   724                          ex_mul:
   725  3c21 a23000             	ldx #xp_dmul-xp_d
   726  3c24 8003               	bra xp_level
   727                          ex_pow:
   728  3c26 a23800             	ldx #xp_dpow-xp_d
   729                          	; fall into xp_level
   730                          
   731                          ; a level of binary operators: X = its descriptor in xp_d. left operand, then while one of
   732                          ; the level's operators follows: push VA, the right operand, VA = VB op VA
   733                          xp_level:
   734  3c29 da                 	phx
   735  3c2a fc8c3c             	jsr (xp_d,x)
   736                          @l:
   737  3c2d 20b60f             	jsr peek
   738  3c30 a301               	lda 1,s
   739  3c32 aa                 	tax
   740  3c33 a500               	lda d0
   741  3c35 29ff00             	and #$00ff
   742  3c38 8540               	sta t0
   743  3c3a bd903c             	lda xp_d+4,x
   744  3c3d 29ff00             	and #$00ff
   745  3c40 c540               	cmp t0
   746  3c42 f00f               	beq @o1
   747  3c44 bd923c             	lda xp_d+6,x
   748  3c47 29ff00             	and #$00ff
   749  3c4a c540               	cmp t0
   750  3c4c d03c               	bne @r
   751  3c4e bd933c             	lda xp_d+7,x
   752  3c51 8003               	bra @o
   753                          @o1:
   754  3c53 bd913c             	lda xp_d+5,x
   755                          @o:
   756  3c56 29ff00             	and #$00ff
   757  3c59 48                 	pha				; the operator
   758  3c5a e634d002e636       	+INC32 a5
   759  3c60 a08e00b738488888...	+PUSHVA
   760  3c6d a313               	lda 16+2+1,s			; the level (under VA and the operator)
   761  3c6f aa                 	tax
   762  3c70 fc8e3c             	jsr (xp_d+2,x)
   763  3c73 a09000689738c8c8...	+POPVB
   764  3c80 68                 	pla
   765  3c81 8500               	sta d0
   766  3c83 6402               	stz d0+2
   767  3c85 20da3f             	jsr binop
   768  3c88 80a3               	bra @l
   769                          @r:
   770  3c8a fa                 	plx
   771  3c8b 60                 	rts
   772                          
   773                          ; the levels: left operand, right operand, then two operator characters with their
   774                          ; OP_ codes (the same one twice when the level has one operator)
   775                          xp_d:
   776                          xp_dxor:
   777  3c8c 083c083c           	!word ex_or, ex_or
   778  3c90 c60ac60a           	!byte TK_XOR, OP_XOR, TK_XOR, OP_XOR
   779                          xp_dor:
   780  3c94 0d3c0d3c           	!word ex_and, ex_and
   781  3c98 c509c509           	!byte TK_OR, OP_OR, TK_OR, OP_OR
   782                          xp_dand:
   783  3c9c cc3ccc3c           	!word ex_not, ex_not
   784  3ca0 c408c408           	!byte TK_AND, OP_AND, TK_AND, OP_AND
   785                          xp_dadd:
   786  3ca4 173c173c           	!word ex_mod, ex_mod
   787  3ca8 2b012d02           	!byte '+', OP_ADD, '-', OP_SUB
   788                          xp_dmod:
   789  3cac 1c3c1c3c           	!word ex_idiv, ex_idiv
   790  3cb0 c806c806           	!byte TK_MOD, OP_MOD, TK_MOD, OP_MOD
   791                          xp_didiv:
   792  3cb4 213c213c           	!word ex_mul, ex_mul
   793  3cb8 5c055c05           	!byte 92, OP_IDIV, 92, OP_IDIV	; backslash
   794                          xp_dmul:
   795  3cbc 863d863d           	!word ex_neg, ex_neg
   796  3cc0 2a032f04           	!byte '*', OP_MUL, '/', OP_DIV
   797                          xp_dpow:
   798  3cc4 0e3e8b3d           	!word primary, powarg		; the right side of ^ can have a sign (2^-1)
   799  3cc8 5e075e07           	!byte '^', OP_POW, '^', OP_POW
   800                          
   801                          ex_not:
   802  3ccc 20b60f             	jsr peek
   803  3ccf a500               	lda d0
   804  3cd1 29ff00             	and #$00ff
   805  3cd4 c9c700             	cmp #TK_NOT
   806  3cd7 d03a               	bne ex_rel
   807  3cd9 e634d002e636       	+INC32 a5
   808  3cdf 20cc3c             	jsr ex_not
   809  3ce2 18a5386980008520...	+LEAD D_VA, a0
   810  3cf1 20f774             	jsr toint
   811  3cf4 a50049ffff8500a5...	+NOT32 d0
   812  3d02 a50449ffff8504a5...	+NOT32 d1
   813  3d10 4cc480             	jmp setint
   814                          
   815                          ex_rel:
   816  3d13 20123c             	jsr ex_add
   817                          @l:
   818  3d16 20b60f             	jsr peek
   819  3d19 a20000             	ldx #0				; mask
   820  3d1c a500               	lda d0
   821                          @o:
   822  3d1e 29ff00             	and #$00ff
   823  3d21 c93d00             	cmp #'='
   824  3d24 d006               	bne @lt
   825  3d26 8a                 	txa
   826  3d27 090100             	ora #1
   827  3d2a 8014               	bra @n
   828                          @lt:
   829  3d2c c93c00             	cmp #'<'
   830  3d2f d006               	bne @gt
   831  3d31 8a                 	txa
   832  3d32 090200             	ora #2
   833  3d35 8009               	bra @n
   834                          @gt:
   835  3d37 c93e00             	cmp #'>'
   836  3d3a d00f               	bne @e
   837  3d3c 8a                 	txa
   838  3d3d 090400             	ora #4
   839                          @n:
   840  3d40 aa                 	tax
   841  3d41 e634d002e636       	+INC32 a5
   842  3d47 a734               	lda [a5]
   843  3d49 80d3               	bra @o
   844                          @e:
   845  3d4b 8a                 	txa
   846  3d4c f031               	beq @r
   847  3d4e c90700             	cmp #7				; <=> isn't an operator
   848  3d51 f02d               	beq @sn
   849  3d53 48                 	pha
   850  3d54 a08e00b738488888...	+PUSHVA
   851  3d61 20123c             	jsr ex_add
   852  3d64 a09000689738c8c8...	+POPVB
   853  3d71 68                 	pla
   854  3d72 18                 	clc
   855  3d73 691000             	adc #OP_REL
   856  3d76 8500               	sta d0
   857  3d78 6402               	stz d0+2
   858  3d7a 20da3f             	jsr binop
   859  3d7d 8097               	bra @l
   860                          @r:
   861  3d7f 60                 	rts
   862                          @sn:
   863  3d80 a900004ce31c       	+ERROR E_SN
   864                          
   865                          ; unary minus binds less tightly than ^ (-2^2 is -4)
   866                          ex_neg:
   867  3d86 a2263c             	ldx #ex_pow
   868  3d89 8003               	bra xp_sign
   869                          powarg:					; the right side of ^ can have a sign (2^-1)
   870  3d8b a20e3e             	ldx #primary
   871                          	; fall into xp_sign
   872                          
   873                          ; signs, then the operand: X = the routine for the operand without a sign
   874                          xp_sign:
   875  3d8e ca                 	dex
   876  3d8f da                 	phx				; rts goes to it
   877                          @l:
   878  3d90 20b60f             	jsr peek
   879  3d93 a500               	lda d0
   880  3d95 29ff00             	and #$00ff
   881  3d98 c92b00             	cmp #'+'
   882  3d9b d008               	bne @m
   883  3d9d e634d002e636       	+INC32 a5
   884  3da3 80eb               	bra @l
   885                          @m:
   886  3da5 c92d00             	cmp #'-'
   887  3da8 f001               	beq @n
   888  3daa 60                 	rts				; to the routine
   889                          @n:
   890  3dab e634d002e636       	+INC32 a5
   891  3db1 a301               	lda 1,s
   892  3db3 aa                 	tax
   893  3db4 e8                 	inx
   894  3db5 208e3d             	jsr xp_sign
   895  3db8 68                 	pla
   896                          	; fall into negva
   897                          
   898                          ; VA = -VA
   899                          negva:
   900  3db9 a08000b738         	+LDD D_VA
   901  3dbe c90100             	cmp #T_INT
   902  3dc1 d032               	bne @f
   903  3dc3 18a5386980008520...	+LEAD D_VA, a0
   904  3dd2 20f774             	jsr toint
   905  3dd5 38                 	sec
   906  3dd6 a90000             	lda #0
   907  3dd9 e504               	sbc d1
   908  3ddb 8504               	sta d1
   909  3ddd a90000             	lda #0
   910  3de0 e506               	sbc d1+2
   911  3de2 8506               	sta d1+2
   912  3de4 a90000             	lda #0
   913  3de7 e500               	sbc d0
   914  3de9 8500               	sta d0
   915  3deb a90000             	lda #0
   916  3dee e502               	sbc d0+2
   917  3df0 8502               	sta d0+2
   918  3df2 4cc480             	jmp setint
   919                          @f:
   920  3df5 c90200             	cmp #T_FLT
   921  3df8 d00e               	bne @tm
   922  3dfa a08d00             	ldy #D_VA+13			; the sign is the top bit of the last byte
   923  3dfd e220               	+A8
   924  3dff b738               	lda [a6],y
   925  3e01 4980               	eor #$80
   926  3e03 9738               	sta [a6],y
   927  3e05 c220               	+A16
   928  3e07 60                 	rts
   929                          @tm:
   930  3e08 a903004ce31c       	+ERROR E_TM
   931                          
   932                          primary:
   933  3e0e 3b                 	tsc
   934  3e0f c90020             	cmp #STKLIMIT
   935  3e12 9029               	bcc @st
   936  3e14 20b60f             	jsr peek
   937  3e17 a500               	lda d0
   938  3e19 29ff00             	and #$00ff
   939  3e1c 200336             	jsr xp_digit
   940  3e1f 9028               	bcc @num
   941  3e21 c92e00             	cmp #'.'
   942  3e24 f023               	beq @num
   943  3e26 c92600             	cmp #'&'
   944  3e29 f01e               	beq @num
   945  3e2b c92200             	cmp #34
   946  3e2e f031               	beq @str
   947  3e30 c92800             	cmp #'('
   948  3e33 f067               	beq @par
   949  3e35 20f635             	jsr xp_alpha
   950  3e38 9073               	bcc @var
   951  3e3a 4ce13e             	jmp xp_ptok
   952                          @st:
   953  3e3d a90e004ce31c       	+ERROR E_ST
   954                          @sn:
   955  3e43 a900004ce31c       	+ERROR E_SN
   956                          @num:
   957  3e49 a5348520a5368522   	+MOV32 a5, a0
   958  3e51 20fa78             	jsr parsenum
   959  3e54 a500               	lda d0
   960  3e56 30eb               	bmi @sn				; D0 = -1: not a number
   961  3e58 a5208534a5228536   	+MOV32 a0, a5
   962  3e60 60                 	rts
   963                          @str:
   964  3e61 e634d002e636       	+INC32 a5
   965  3e67 a5348500a5368502   	+MOV32 a5, d0			; the pointer
   966  3e6f a00000             	ldy #0
   967                          @sl:
   968  3e72 b734               	lda [a5],y
   969  3e74 29ff00             	and #$00ff
   970  3e77 f00c               	beq @se
   971  3e79 c8                 	iny
   972  3e7a c92200             	cmp #34
   973  3e7d d0f3               	bne @sl
   974  3e7f 88                 	dey				; the closing quote isn't part of it
   975  3e80 8404               	sty d1
   976  3e82 c8                 	iny
   977  3e83 8002               	bra @sz
   978                          @se:
   979  3e85 8404               	sty d1
   980                          @sz:
   981  3e87 6406               	stz d1+2
   982  3e89 98                 	tya
   983  3e8a 18                 	clc
   984  3e8b 6534               	adc a5
   985  3e8d 8534               	sta a5
   986  3e8f a536               	lda a5+2
   987  3e91 690000             	adc #0
   988  3e94 8536               	sta a5+2
   989  3e96 a90300             	lda #T_STR
   990  3e99 4c553f             	jmp xp_setv
   991                          @par:
   992  3e9c e634d002e636       	+INC32 a5
   993  3ea2 20f73b             	jsr eval
   994  3ea5 a92900             	lda #')'
   995  3ea8 8500               	sta d0
   996  3eaa 4cc70f             	jmp expect
   997                          @var:
   998  3ead 207235             	jsr getname
   999  3eb0 a734               	lda [a5]
  1000  3eb2 29ff00             	and #$00ff
  1001  3eb5 c92800             	cmp #'('
  1002  3eb8 d00a               	bne @scalar
  1003  3eba 6414               	stz d5
  1004  3ebc 6416               	stz d5+2
  1005  3ebe 207639             	jsr arrayref
  1006  3ec1 4c8d3b             	jmp loadvar
  1007                          @scalar:
  1008  3ec4 204f36             	jsr findvar
  1009  3ec7 f006               	beq @zero
  1010  3ec9 20fd36             	jsr vardata
  1011  3ecc 4c8d3b             	jmp loadvar
  1012                          @zero:
  1013  3ecf 18a53869b0008524...	+LEAD D_VZERO, a1		; a variable that doesn't exist yet reads as 0 or ""
  1014  3ede 4c8d3b             	jmp loadvar
  1015                          
  1016                          ; primary: a token (a function, CALL, LOMEM, HIMEM, FN, a two byte token)
  1017                          xp_ptok:
  1018  3ee1 c9cd00             	cmp #TK_FIRSTFN
  1019  3ee4 9013               	bcc @kw
  1020  3ee6 c9f900             	cmp #TK_LASTFN+1
  1021  3ee9 b03a               	bcs @ext
  1022  3eeb e634d002e636       	+INC32 a5
  1023  3ef1 e9cc00             	sbc #TK_FIRSTFN-1		; carry is clear
  1024  3ef4 0a                 	asl
  1025  3ef5 aa                 	tax
  1026  3ef6 7c823f             	jmp (fntab,x)
  1027                          @kw:
  1028  3ef9 e634d002e636       	+INC32 a5
  1029  3eff c9a400             	cmp #TK_CALL
  1030  3f02 d003               	bne @k1
  1031  3f04 4cf488             	jmp fn_call
  1032                          @k1:
  1033  3f07 c9ad00             	cmp #TK_LOMEM
  1034  3f0a d003               	bne @k2
  1035  3f0c 4cd488             	jmp fn_lomem
  1036                          @k2:
  1037  3f0f c9ae00             	cmp #TK_HIMEM
  1038  3f12 d003               	bne @k3
  1039  3f14 4cdf88             	jmp fn_himem
  1040                          @k3:
  1041  3f17 c9cc00             	cmp #TK_FN
  1042  3f1a d003               	bne @sn
  1043  3f1c 4ced52             	jmp fn_user
  1044                          @sn:
  1045  3f1f a900004ce31c       	+ERROR E_SN
  1046                          ; a two byte token in an expression
  1047                          @ext:
  1048  3f25 c9ff00             	cmp #TK_EXT
  1049  3f28 d0f5               	bne @sn
  1050  3f2a e634d002e636       	+INC32 a5
  1051  3f30 a734               	lda [a5]
  1052  3f32 29ff00             	and #$00ff
  1053  3f35 e634d002e636       	+INC32 a5
  1054  3f3b c91300             	cmp #TX_TEXTWIDTH
  1055  3f3e d003               	bne @x1
  1056  3f40 4cc773             	jmp fn_textwidth
  1057                          @x1:
  1058  3f43 c90200             	cmp #TX_FIRSTFN
  1059  3f46 90d7               	bcc @sn
  1060  3f48 c90c00             	cmp #TX_LASTFN+1
  1061  3f4b b0d2               	bcs @sn
  1062  3f4d e90100             	sbc #TX_FIRSTFN-1		; carry is clear
  1063  3f50 0a                 	asl
  1064  3f51 aa                 	tax
  1065  3f52 7c6e3f             	jmp (fntab2,x)
  1066                          
  1067                          
  1068                          ; VA = type A, data D0:D1 (8 bytes)
  1069                          xp_setv:
  1070  3f55 a08000             	ldy #D_VA
  1071  3f58 9738               	sta [a6],y
  1072  3f5a a20000             	ldx #0
  1073  3f5d a08400             	ldy #D_VA+4
  1074                          @l:
  1075  3f60 b500               	lda d0,x
  1076  3f62 9738               	sta [a6],y
  1077  3f64 c8                 	iny
  1078  3f65 c8                 	iny
  1079  3f66 e8                 	inx
  1080  3f67 e8                 	inx
  1081  3f68 e00800             	cpx #8
  1082  3f6b d0f3               	bne @l
  1083  3f6d 60                 	rts
  1084                          
  1085                          fntab2:
  1086  3f6e c586378645864c86...	!word fn_time,fn_tyear,fn_tmonth,fn_tdom,fn_tdow,fn_thour,fn_tminute,fn_tsecond
  1087  3f7e 3e866f86           	!word fn_tms,fn_tepoch
  1088                          
  1089                          fntab:
  1090  3f82 d48119826c827682...	!word fn_sgn,fn_int,fn_fix,fn_abs,fn_sqr,fn_rnd,fn_log,fn_log
  1091  3f92 b982c482cc82d482...	!word fn_log10,fn_exp,fn_sin,fn_cos,fn_tan,fn_atn,fn_asn,fn_acs
  1092  3fa2 f682b2879588ad88...	!word fn_pi,fn_root,fn_peek,fn_fre,fn_len,fn_asc,fn_val,fn_chr
  1093  3fb2 de897a8a898ab58a...	!word fn_str,fn_left,fn_right,fn_mid,fn_hex,fn_dec,fn_instr
  1094  3fc0 a48d148e268e2b8e...	!word fn_string,fn_space,fn_ucase,fn_lcase,fn_inkey,fn_pos,fn_cint,fn_err,fn_erl,fn_rndbyte,fn_irnd
  1095  3fd6 5597ff97           	!word fn_eof,fn_lof
  1096                          
  1097                          ; ---------------------------------------------------------------- operators
  1098                          
  1099                          ; VA = VB op VA, D0 = the operator (D7 = it too, as on the 68000). The operator stays on
  1100                          ; the stack (3,s in xp_bop) so no callee has to keep D7
  1101                          binop:
  1102  3fda a500               	lda d0
  1103  3fdc 851c               	sta d7
  1104  3fde 641e               	stz d7+2
  1105  3fe0 48                 	pha
  1106  3fe1 20e63f             	jsr xp_bop
  1107  3fe4 68                 	pla
  1108  3fe5 60                 	rts
  1109                          
  1110                          xp_bop:
  1111  3fe6 a08000b738         	+LDD D_VA
  1112  3feb aa                 	tax
  1113  3fec a09000b738         	+LDD D_VB
  1114  3ff1 c90300             	cmp #T_STR
  1115  3ff4 d003               	bne @ns
  1116  3ff6 4c3041             	jmp @str
  1117                          @ns:
  1118  3ff9 e00300             	cpx #T_STR
  1119  3ffc d003               	bne @nt
  1120  3ffe 4c5041             	jmp @tm
  1121                          @nt:
  1122  4001 8544               	sta t1				; VB's type
  1123  4003 8640               	stx t0				; VA's
  1124  4005 a303               	lda 3,s
  1125  4007 c91000             	cmp #OP_REL
  1126  400a b00e               	bcs @mixed
  1127  400c aa                 	tax
  1128  400d bd6941             	lda xp_cls-1,x
  1129  4010 29ff00             	and #$00ff
  1130  4013 f005               	beq @mixed
  1131  4015 4a                 	lsr
  1132  4016 b06d               	bcs @float
  1133  4018 800e               	bra @int
  1134                          @mixed:
  1135  401a a540               	lda t0				; + - * and comparisons: integers if both are
  1136  401c c90100             	cmp #T_INT
  1137  401f d064               	bne @float
  1138  4021 a544               	lda t1
  1139  4023 c90100             	cmp #T_INT
  1140  4026 d05d               	bne @float
  1141                          @int:
  1142  4028 18a5386990008520...	+LEAD D_VB, a0
  1143  4037 20f774             	jsr toint
  1144  403a d402d400           	+PUSH32 d0
  1145  403e d406d404           	+PUSH32 d1
  1146  4042 18a5386980008520...	+LEAD D_VA, a0
  1147  4051 20f774             	jsr toint
  1148  4054 a5008508a502850a   	+MOV32 d0, d2
  1149  405c a504850ca506850e   	+MOV32 d1, d3
  1150  4064 688504688506       	+POP32 d1
  1151  406a 688500688502       	+POP32 d0
  1152                          	; D0:D1 = left, D2:D3 = right
  1153  4070 a303               	lda 3,s
  1154  4072 c91000             	cmp #OP_REL
  1155  4075 b008               	bcs @icmp
  1156  4077 0a                 	asl
  1157  4078 aa                 	tax
  1158  4079 fc7941             	jsr (xp_it-2,x)
  1159  407c 4cc480             	jmp setint
  1160                          @icmp:
  1161  407f 209275             	jsr cmp64
  1162  4082 829300             	brl @relres
  1163                          @float:
  1164  4085 18a5386990008520...	+LEAD D_VB, a0
  1165  4094 204f75             	jsr toflt
  1166  4097 18a5386980008520...	+LEAD D_VA, a0
  1167  40a6 204f75             	jsr toflt
  1168  40a9 a09400             	ldy #D_VB+4
  1169  40ac a20000             	ldx #0
  1170  40af 205641             	jsr xp_tofp
  1171  40b2 a08400             	ldy #D_VA+4
  1172  40b5 a21000             	ldx #FPARG-FPACC
  1173  40b8 205641             	jsr xp_tofp
  1174  40bb a303               	lda 3,s
  1175  40bd c91000             	cmp #OP_REL
  1176  40c0 b043               	bcs @fcmp
  1177  40c2 aa                 	tax
  1178  40c3 bd7341             	lda xp_ft-1,x
  1179  40c6 29ff00             	and #$00ff
  1180  40c9 aa                 	tax
  1181  40ca e220               	+A8
  1182  40cc a920               	lda #X
  1183  40ce 9f00fc1b           	sta IO,x
  1184  40d2 c220               	+A16
  1185  40d4 a303               	lda 3,s
  1186  40d6 c90400             	cmp #OP_DIV
  1187  40d9 d009               	bne @fk
  1188  40db afbffc1b           	lda FPCOND
  1189  40df 298000             	and #$0080
  1190  40e2 d066               	bne @dz
  1191                          @fk:
  1192  40e4 209974             	jsr fcheck
  1193  40e7 a20000             	ldx #0
  1194  40ea a08400             	ldy #D_VA+4
  1195                          @fc:
  1196  40ed bfe0fc1b           	lda FPACC,x
  1197  40f1 9738               	sta [a6],y
  1198  40f3 c8                 	iny
  1199  40f4 c8                 	iny
  1200  40f5 e8                 	inx
  1201  40f6 e8                 	inx
  1202  40f7 e00a00             	cpx #10
  1203  40fa d0f1               	bne @fc
  1204  40fc a90200             	lda #T_FLT
  1205  40ff a080009738         	+STD D_VA
  1206  4104 60                 	rts
  1207                          @fcmp:
  1208  4105 e220               	+A8
  1209  4107 a920               	lda #X
  1210  4109 8f4ffc1b           	sta FP_CMP
  1211  410d c220               	+A16
  1212  410f afbffc1b           	lda FPCOND
  1213  4113 29ff00             	and #$00ff
  1214  4116 8510               	sta d4
  1215                          @relres:
  1216                          	; D4 = what was found (1 equal, 2 less, 4 greater); the operator wants op-OP_REL
  1217  4118 a303               	lda 3,s
  1218  411a 38                 	sec
  1219  411b e91000             	sbc #OP_REL
  1220  411e 2510               	and d4
  1221  4120 f003               	beq @z
  1222  4122 a9ffff             	lda #$ffff
  1223                          @z:
  1224  4125 8500               	sta d0
  1225  4127 8502               	sta d0+2
  1226  4129 8504               	sta d1
  1227  412b 8506               	sta d1+2
  1228  412d 4cc480             	jmp setint
  1229                          @str:
  1230  4130 e00300             	cpx #T_STR
  1231  4133 d01b               	bne @tm
  1232  4135 a303               	lda 3,s
  1233  4137 c90100             	cmp #OP_ADD
  1234  413a d003               	bne @s1
  1235  413c 4c2c7c             	jmp concat
  1236                          @s1:
  1237  413f c91000             	cmp #OP_REL
  1238  4142 900c               	bcc @tm
  1239  4144 20c875             	jsr strcmp
  1240  4147 82ceff             	brl @relres
  1241                          @dz:
  1242  414a a905004ce31c       	+ERROR E_DZ
  1243                          @tm:
  1244  4150 a903004ce31c       	+ERROR E_TM
  1245                          
  1246                          ; 10 bytes from D_xx(A6) (Y) to FPACC+X (X = 0 or 16 for FPARG)
  1247                          xp_tofp:
  1248  4156 b738               	lda [a6],y
  1249  4158 9fe0fc1b           	sta FPACC,x
  1250  415c c8                 	iny
  1251  415d c8                 	iny
  1252  415e e8                 	inx
  1253  415f e8                 	inx
  1254  4160 8a                 	txa
  1255  4161 290f00             	and #$000f
  1256  4164 c90a00             	cmp #10
  1257  4167 d0ed               	bne xp_tofp
  1258  4169 60                 	rts
  1259                          
  1260                          ; how each operator 1-10 is done: 0 integers if both are, 1 float, 2 integers
  1261                          xp_cls:
  1262  416a 0000000102020102...	!byte 0,0,0,1,2,2,1,2,2,2
  1263                          
  1264                          ; the FP command for + - * / and ^ (the low byte of its address)
  1265                          xp_ft:
  1266  4174 4445424300004e     	!byte <FP_ADD,<FP_SUB,<FP_MUL,<FP_DIV,0,0,<FP_POW
  1267                          
  1268                          ; integer operations: D0:D1 = D0:D1 op D2:D3
  1269                          xp_it:
  1270  417b 8f41a94167760000...	!word xp_iadd,xp_isub,mul64,0,divs64,xp_imod,0,xp_iand,xp_ior,xp_ixor
  1271                          
  1272                          xp_iadd:
  1273  418f 18                 	clc
  1274  4190 a504               	lda d1
  1275  4192 650c               	adc d3
  1276  4194 8504               	sta d1
  1277  4196 a506               	lda d1+2
  1278  4198 650e               	adc d3+2
  1279  419a 8506               	sta d1+2
  1280  419c a500               	lda d0
  1281  419e 6508               	adc d2
  1282  41a0 8500               	sta d0
  1283  41a2 a502               	lda d0+2
  1284  41a4 650a               	adc d2+2
  1285  41a6 8502               	sta d0+2
  1286  41a8 60                 	rts
  1287                          xp_isub:
  1288  41a9 38                 	sec
  1289  41aa a504               	lda d1
  1290  41ac e50c               	sbc d3
  1291  41ae 8504               	sta d1
  1292  41b0 a506               	lda d1+2
  1293  41b2 e50e               	sbc d3+2
  1294  41b4 8506               	sta d1+2
  1295  41b6 a500               	lda d0
  1296  41b8 e508               	sbc d2
  1297  41ba 8500               	sta d0
  1298  41bc a502               	lda d0+2
  1299  41be e50a               	sbc d2+2
  1300  41c0 8502               	sta d0+2
  1301  41c2 60                 	rts
  1302                          xp_imod:
  1303  41c3 20eb76             	jsr divs64
  1304  41c6 a5088500a50a8502   	+MOV32 d2, d0
  1305  41ce a50c8504a50e8506   	+MOV32 d3, d1
  1306  41d6 60                 	rts
  1307                          xp_iand:
  1308  41d7 a20600             	ldx #6
  1309                          @l:
  1310  41da b500               	lda d0,x
  1311  41dc 3508               	and d2,x
  1312  41de 9500               	sta d0,x
  1313  41e0 ca                 	dex
  1314  41e1 ca                 	dex
  1315  41e2 10f6               	bpl @l
  1316  41e4 60                 	rts
  1317                          xp_ior:
  1318  41e5 a20600             	ldx #6
  1319                          @l:
  1320  41e8 b500               	lda d0,x
  1321  41ea 1508               	ora d2,x
  1322  41ec 9500               	sta d0,x
  1323  41ee ca                 	dex
  1324  41ef ca                 	dex
  1325  41f0 10f6               	bpl @l
  1326  41f2 60                 	rts
  1327                          xp_ixor:
  1328  41f3 a20600             	ldx #6
  1329                          @l:
  1330  41f6 b500               	lda d0,x
  1331  41f8 5508               	eor d2,x
  1332  41fa 9500               	sta d0,x
  1333  41fc ca                 	dex
  1334  41fd ca                 	dex
  1335  41fe 10f6               	bpl @l
  1336  4200 60                 	rts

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
    65  4201 a504               	lda d1
    66  4203 48                 	pha
    67  4204 a500               	lda d0
    68  4206 48                 	pha
    69  4207 a90000             	lda #0
    70  420a a0e001             	ldy #D_GCNT
    71  420d 9738               	sta [a6],y
    72  420f a92800             	lda #'('
    73  4212 205442             	jsr gf_skip
    74  4215 48                 	pha				; S+1 parentheses?, S+3 fewest, S+5 most
    75                          @l:
    76  4216 206e42             	jsr gf_int32
    77  4219 a0e001             	ldy #D_GCNT
    78  421c b738               	lda [a6],y
    79  421e c305               	cmp 5,s
    80  4220 b02c               	bcs @sn				; too many
    81  4222 1a                 	inc
    82  4223 9738               	sta [a6],y
    83  4225 3a                 	dec
    84  4226 0a                 	asl
    85  4227 0a                 	asl
    86  4228 69c001             	adc #D_GARG
    87  422b a8                 	tay
    88  422c 208642             	jsr gf_std1
    89  422f a92c00             	lda #','
    90  4232 205442             	jsr gf_skip
    91  4235 d0df               	bne @l
    92  4237 68                 	pla
    93  4238 f008               	beq @c
    94  423a a92900850020c70f   	+EXPECT ')'
    95                          @c:
    96  4242 a0e001             	ldy #D_GCNT
    97  4245 b738               	lda [a6],y
    98  4247 c301               	cmp 1,s
    99  4249 fa                 	plx
   100  424a fa                 	plx
   101  424b 9001               	bcc @sn
   102  424d 60                 	rts
   103                          @sn:
   104  424e a900004ce31c       	+ERROR E_SN
   105                          
   106                          ; A = a character: if it's next (after spaces), take it and return A = 1 (Z clear),
   107                          ; otherwise A = 0 (Z set)
   108                          gf_skip:
   109  4254 48                 	pha
   110  4255 20b60f             	jsr peek
   111  4258 68                 	pla
   112  4259 4500               	eor d0
   113  425b 29ff00             	and #$00ff
   114  425e d00a               	bne @n
   115  4260 e634d002e636       	+INC32 a5
   116  4266 a90100             	lda #1
   117  4269 60                 	rts
   118                          @n:
   119  426a a90000             	lda #0
   120  426d 60                 	rts
   121                          
   122                          ; a whole number that fits in 32 bits (signed) -> D1
   123                          gf_int32:
   124  426e 202d80             	jsr evalint
   125  4271 a506               	lda d1+2
   126  4273 0a                 	asl
   127  4274 a90000             	lda #0
   128  4277 9001               	bcc @p
   129  4279 3a                 	dec
   130                          @p:
   131  427a c500               	cmp d0
   132  427c d005               	bne @fc
   133  427e c502               	cmp d0+2
   134  4280 d001               	bne @fc
   135  4282 60                 	rts
   136                          @fc:
   137  4283 4c4781             	jmp fcerr
   138                          
   139                          ; the long at D_xx(A6) (Y = xx) = D1
   140                          gf_std1:
   141  4286 a504               	lda d1
   142  4288 9738               	sta [a6],y
   143  428a c8                 	iny
   144  428b c8                 	iny
   145  428c a506               	lda d1+2
   146  428e 9738               	sta [a6],y
   147  4290 60                 	rts
   148                          
   149                          ; gargs with D0 = A, D1 = X
   150                          gf_ga:
   151  4291 8500               	sta d0
   152  4293 8604               	stx d1
   153  4295 4c0142             	jmp gargs
   154                          
   155                          ; one argument -> D0
   156                          gf_arg1:
   157  4298 a90100             	lda #1
   158  429b aa                 	tax
   159  429c 209142             	jsr gf_ga
   160  429f a0c001b7388500c8...	+LDD32 D_GARG,d0
   161  42ac 60                 	rts
   162                          
   163                          ; the video mode = A
   164                          gf_setmode:
   165  42ad e220               	+A8
   166  42af 8f20fc1b           	sta IO_VIDMODE
   167  42b3 c220               	+A16
   168  42b5 60                 	rts
   169                          
   170                          ; after an error or Ctrl-Z in a graphics mode, go back to text so the message shows
   171                          textback:
   172  42b6 af20fc1b           	lda IO_VIDMODE
   173  42ba 29ff00             	and #$00ff
   174  42bd c90800             	cmp #8
   175  42c0 b009               	bcs @r
   176  42c2 a90900             	lda #9
   177  42c5 20ad42             	jsr gf_setmode
   178  42c8 4cc824             	jmp st_cls
   179                          @r:
   180  42cb 60                 	rts
   181                          
   182                          ; GR(mode): 0, 1, 2 (16 colors) or 4, 5, 6 (4096 colors). Clears the screen
   183                          st_gr:
   184  42cc 209842             	jsr gf_arg1
   185  42cf a502               	lda d0+2
   186  42d1 d012               	bne @fc
   187  42d3 a500               	lda d0
   188  42d5 c90700             	cmp #7
   189  42d8 b00b               	bcs @fc
   190  42da c90300             	cmp #3
   191  42dd f006               	beq @fc
   192  42df 20ad42             	jsr gf_setmode
   193  42e2 4c6e43             	jmp st_grcls
   194                          @fc:
   195  42e5 4c4781             	jmp fcerr
   196                          
   197                          ; TEXT(mode): 8 (40 columns) or 9 (80 columns). Clears the screen
   198                          st_text:
   199  42e8 209842             	jsr gf_arg1
   200  42eb a502               	lda d0+2
   201  42ed d012               	bne @fc
   202  42ef a500               	lda d0
   203  42f1 c90800             	cmp #8
   204  42f4 f005               	beq @ok
   205  42f6 c90900             	cmp #9
   206  42f9 d006               	bne @fc
   207                          @ok:
   208  42fb 20ad42             	jsr gf_setmode
   209  42fe 4cc824             	jmp st_cls
   210                          @fc:
   211  4301 4c4781             	jmp fcerr
   212                          
   213                          ; the size of the graphics mode now in use -> D_GW, D_GH, D_GROW, D_GDEEP. Not a
   214                          ; graphics mode: Illegal function call
   215                          gsetup:
   216  4304 af20fc1b           	lda IO_VIDMODE
   217  4308 29ff00             	and #$00ff
   218  430b c90700             	cmp #7
   219  430e b023               	bcs @fc
   220  4310 c90300             	cmp #3
   221  4313 f01e               	beq @fc
   222  4315 0a                 	asl
   223  4316 0a                 	asl
   224  4317 0a                 	asl
   225  4318 aa                 	tax
   226  4319 a0e401             	ldy #D_GW
   227                          @l:
   228  431c bd3643             	lda gf_modes,x
   229  431f c0ea01             	cpy #D_GDEEP
   230  4322 f008               	beq @b
   231  4324 9738               	sta [a6],y
   232  4326 e8                 	inx
   233  4327 e8                 	inx
   234  4328 c8                 	iny
   235  4329 c8                 	iny
   236  432a 80f0               	bra @l
   237                          @b:
   238  432c e220               	+A8
   239  432e 9738               	sta [a6],y
   240  4330 c220               	+A16
   241  4332 60                 	rts
   242                          @fc:
   243  4333 4c4781             	jmp fcerr
   244                          gf_modes:
   245  4336 780044003c000000...	!word 120,68,60,0, 240,136,120,0, 480,272,240,0, 0,0,0,0
   246  4356 78004400f0000100...	!word 120,68,240,1, 240,136,480,1, 480,272,960,1
   247                          
   248                          ; GRCLS: clear the graphics screen to black
   249                          st_grcls:
   250  436e 200443             	jsr gsetup
   251  4371 a0e601             	ldy #D_GH
   252  4374 b738               	lda [a6],y
   253  4376 8560               	sta rt_x
   254  4378 a0e801             	ldy #D_GROW
   255  437b b738               	lda [a6],y
   256  437d 8564               	sta rt_y
   257  437f 200800             	jsr rt_mulu16
   258  4382 a5688540a56a8542   	+MOV32 rt_r,t0
   259  438a 46426640           	+LSR32 t0			; words
   260  438e a900008520a91800...	+LDI32 VIDSTART,a0
   261  4398 a00000             	ldy #0
   262                          @c:
   263  439b a90000             	lda #0
   264  439e 9720               	sta [a0],y
   265  43a0 c8                 	iny
   266  43a1 c8                 	iny
   267  43a2 d002               	bne @n
   268  43a4 e622               	inc a0+2
   269                          @n:
   270  43a6 a540d002c642c640   	+DEC32 t0
   271  43ae a5400542           	+TST32 t0
   272  43b2 d0e7               	bne @c
   273  43b4 60                 	rts
   274                          
   275                          ; GRCOLOR(color): the color for drawing when none is given
   276                          st_grcolor:
   277  43b5 209842             	jsr gf_arg1
   278  43b8 a502               	lda d0+2
   279  43ba d008               	bne @fc
   280  43bc a500               	lda d0
   281  43be a0e201             	ldy #D_GRCOLOR
   282  43c1 9738               	sta [a6],y
   283  43c3 60                 	rts
   284                          @fc:
   285  43c4 4c4781             	jmp fcerr
   286                          
   287                          ; D7 = the color to draw with: argument D0 if there are more than D0 arguments, otherwise
   288                          ; GRCOLOR. 16 color modes: 0-15 (GRCOLOR uses its low 4 bits), put in both nibbles.
   289                          ; 4096 color modes: 16 bits (not swapped here: see the top)
   290                          gcolor:
   291  43c7 a500               	lda d0
   292  43c9 a0e001             	ldy #D_GCNT
   293  43cc d738               	cmp [a6],y
   294  43ce b025               	bcs @def
   295  43d0 0a                 	asl
   296  43d1 0a                 	asl
   297  43d2 69c001             	adc #D_GARG
   298  43d5 a8                 	tay
   299  43d6 b738               	lda [a6],y
   300  43d8 851c               	sta d7
   301  43da c8                 	iny
   302  43db c8                 	iny
   303  43dc b738               	lda [a6],y
   304  43de 851e               	sta d7+2
   305  43e0 d036               	bne @fc
   306  43e2 a0ea01b73829ff00   	+LDDB D_GDEEP
   307  43ea d02b               	bne @r
   308  43ec a51c               	lda d7
   309  43ee c91000             	cmp #16
   310  43f1 b025               	bcs @fc
   311  43f3 801a               	bra @nib
   312                          @def:
   313  43f5 641e               	stz d7+2
   314  43f7 a0e201             	ldy #D_GRCOLOR
   315  43fa b738               	lda [a6],y
   316  43fc 851c               	sta d7
   317  43fe a0ea01b73829ff00   	+LDDB D_GDEEP
   318  4406 d00f               	bne @r
   319  4408 a51c               	lda d7
   320  440a 290f00             	and #15
   321  440d 851c               	sta d7
   322                          @nib:
   323  440f 0a                 	asl
   324  4410 0a                 	asl
   325  4411 0a                 	asl
   326  4412 0a                 	asl
   327  4413 051c               	ora d7
   328  4415 851c               	sta d7
   329                          @r:
   330  4417 60                 	rts
   331                          @fc:
   332  4418 4c4781             	jmp fcerr
   333                          
   334                          ; coordinates in D_GARG must be within -32768..32767
   335                          gcoords:
   336  441b a0e001             	ldy #D_GCNT
   337  441e b738               	lda [a6],y
   338  4420 aa                 	tax
   339  4421 a0c001             	ldy #D_GARG
   340                          @l:
   341  4424 b738               	lda [a6],y
   342  4426 0a                 	asl
   343  4427 a90000             	lda #0
   344  442a 9001               	bcc @p
   345  442c 3a                 	dec
   346                          @p:
   347  442d c8                 	iny
   348  442e c8                 	iny
   349  442f d738               	cmp [a6],y
   350  4431 d006               	bne @fc
   351  4433 c8                 	iny
   352  4434 c8                 	iny
   353  4435 ca                 	dex
   354  4436 d0ec               	bne @l
   355  4438 60                 	rts
   356                          @fc:
   357  4439 4c4781             	jmp fcerr
   358                          
   359                          ; plot (D2, D3) in color D7 (off the screen: nothing). keeps everything but D0/D1/A0
   360                          pset:
   361  443c a50a               	lda d2+2			; whole coordinates: anything off the screen (however
   362  443e d053               	bne @r				; far) is left out, never wrapped around onto it
   363  4440 a50e               	lda d3+2
   364  4442 d04f               	bne @r
   365  4444 a0e401             	ldy #D_GW
   366  4447 a508               	lda d2
   367  4449 d738               	cmp [a6],y
   368  444b b046               	bcs @r
   369  444d a0e601             	ldy #D_GH
   370  4450 a50c               	lda d3
   371  4452 d738               	cmp [a6],y
   372  4454 b03d               	bcs @r
   373  4456 8560               	sta rt_x
   374  4458 a0e801             	ldy #D_GROW
   375  445b b738               	lda [a6],y
   376  445d 8564               	sta rt_y
   377  445f 200800             	jsr rt_mulu16
   378  4462 a568               	lda rt_r
   379  4464 8520               	sta a0
   380  4466 a56a               	lda rt_r+2
   381  4468 18                 	clc
   382  4469 691800             	adc #VIDSTART >> 16
   383  446c 8522               	sta a0+2
   384  446e a0ea01b73829ff00   	+LDDB D_GDEEP
   385  4476 f01c               	beq @n
   386  4478 a06607b73829ff00   	+LDDB D_GRAD
   387  4480 f007               	beq @p
   388  4482 20c44e             	jsr gradpix			; -> D0, the pixel
   389  4485 a500               	lda d0
   390  4487 8002               	bra @s
   391                          @p:
   392  4489 a51c               	lda d7
   393                          @s:
   394  448b 48                 	pha
   395  448c a508               	lda d2
   396  448e 0a                 	asl
   397  448f a8                 	tay
   398  4490 68                 	pla
   399  4491 9720               	sta [a0],y
   400                          @r:
   401  4493 60                 	rts
   402                          @n:
   403  4494 a508               	lda d2
   404  4496 4a                 	lsr
   405  4497 a8                 	tay				; carry: the odd pixel
   406  4498 e220               	+A8
   407  449a a9f0               	lda #$f0			; the even pixel is the high nibble
   408  449c 9002               	bcc @e
   409  449e a90f               	lda #$0f
   410                          @e:
   411  44a0 8582               	sta gf_m
   412  44a2 b720               	lda [a0],y
   413  44a4 451c               	eor d7
   414  44a6 2582               	and gf_m
   415  44a8 5720               	eor [a0],y
   416  44aa 9720               	sta [a0],y
   417  44ac c220               	+A16
   418  44ae 60                 	rts
   419                          
   420                          ; the long at X (d2 or d3) at least 0 and the one at X+8 (d4 or d5) at most the word at
   421                          ; D_xx(A6) - 1 (Y = xx: D_GW or D_GH)
   422                          gf_clip:
   423  44af b502               	lda 2,x
   424  44b1 1004               	bpl @a
   425  44b3 7400               	stz 0,x
   426  44b5 7402               	stz 2,x
   427                          @a:
   428  44b7 b738               	lda [a6],y
   429  44b9 3a                 	dec
   430  44ba 8540               	sta t0
   431  44bc d508               	cmp 8,x
   432  44be a90000             	lda #0
   433  44c1 f50a               	sbc 10,x
   434  44c3 5003               	bvc @v
   435  44c5 490080             	eor #$8000
   436                          @v:
   437  44c8 1006               	bpl @r
   438  44ca a540               	lda t0
   439  44cc 9508               	sta 8,x
   440  44ce 740a               	stz 10,x
   441                          @r:
   442  44d0 60                 	rts
   443                          
   444                          ; a horizontal line from D2 to D4 on row D3 (D2 <= D4). keeps D2-D7
   445                          hline:
   446  44d1 a50e               	lda d3+2			; (unsigned: a row above the screen is huge)
   447  44d3 d040               	bne @r
   448  44d5 a0e601             	ldy #D_GH
   449  44d8 a50c               	lda d3
   450  44da d738               	cmp [a6],y
   451  44dc b037               	bcs @r
   452  44de d40ad408           	+PUSH32 d2
   453  44e2 d412d410           	+PUSH32 d4
   454  44e6 a20800             	ldx #d2
   455  44e9 a0e401             	ldy #D_GW
   456  44ec 20af44             	jsr gf_clip
   457                          @b:
   458  44ef a510c508a512e50a...	+gf_slt d4,d2
   459  44fc 300b               	bmi @e
   460  44fe 203c44             	jsr pset
   461  4501 e608d002e60a       	+INC32 d2
   462  4507 80e6               	bra @b
   463                          @e:
   464  4509 688510688512       	+POP32 d4
   465  450f 68850868850a       	+POP32 d2
   466                          @r:
   467  4515 60                 	rts
   468                          
   469                          ; carry set if the longs at X and X+8 are both negative, or both at least the word at
   470                          ; D_xx(A6) (Y = xx)
   471                          gf_off:
   472  4516 b738               	lda [a6],y
   473  4518 8580               	sta gf_k
   474  451a b502               	lda 2,x
   475  451c 350a               	and 10,x
   476  451e 3016               	bmi @y
   477  4520 202b45             	jsr @ge
   478  4523 9014               	bcc @r
   479  4525 8a                 	txa
   480  4526 18                 	clc
   481  4527 690800             	adc #8
   482  452a aa                 	tax
   483                          @ge:
   484  452b b502               	lda 2,x
   485  452d 3009               	bmi @n
   486  452f d005               	bne @y
   487  4531 b500               	lda 0,x
   488  4533 c580               	cmp gf_k
   489  4535 60                 	rts
   490                          @y:
   491  4536 38                 	sec
   492  4537 60                 	rts
   493                          @n:
   494  4538 18                 	clc
   495                          @r:
   496  4539 60                 	rts
   497                          
   498                          ; D0 = the middle of the longs at X and X+8, worked out without overflowing
   499                          gf_mid:
   500  453a b502               	lda 2,x
   501  453c c90080             	cmp #$8000
   502  453f 6a                 	ror
   503  4540 8502               	sta d0+2
   504  4542 b500               	lda 0,x
   505  4544 6a                 	ror
   506  4545 8500               	sta d0
   507  4547 b50a               	lda 10,x
   508  4549 c90080             	cmp #$8000
   509  454c 6a                 	ror
   510  454d 8542               	sta t0+2
   511  454f b508               	lda 8,x
   512  4551 6a                 	ror
   513  4552 8540               	sta t0
   514  4554 b500               	lda 0,x
   515  4556 3508               	and 8,x
   516  4558 290100             	and #1
   517  455b 18                 	clc
   518  455c 6540               	adc t0
   519  455e 8540               	sta t0
   520  4560 9002               	bcc @n
   521  4562 e642               	inc t0+2
   522                          @n:
   523  4564 18a50065408500a5...	+ADD32 t0,d0
   524  4571 60                 	rts
   525                          
   526                          ; Z set if the longs at X and X+8 are equal
   527                          gf_eq:
   528  4572 b500               	lda 0,x
   529  4574 d508               	cmp 8,x
   530  4576 d004               	bne @r
   531  4578 b502               	lda 2,x
   532  457a d50a               	cmp 10,x
   533                          @r:
   534  457c 60                 	rts
   535                          
   536                          ; a line from (D2, D3) to (D4, D5) in color D7 (Bresenham)
   537                          dline:
   538                          	; wholly to one side of the screen: nothing to draw
   539  457d a20800             	ldx #d2
   540  4580 a0e401             	ldy #D_GW
   541  4583 201645             	jsr gf_off
   542  4586 b075               	bcs @r
   543  4588 a20c00             	ldx #d3
   544  458b a0e601             	ldy #D_GH
   545  458e 201645             	jsr gf_off
   546  4591 b06a               	bcs @r
   547                          	; short enough to step along (every end within +-16384)?
   548  4593 a20800             	ldx #d2
   549                          @k:
   550  4596 b500               	lda 0,x
   551  4598 18                 	clc
   552  4599 690040             	adc #16384
   553  459c a8                 	tay
   554  459d b502               	lda 2,x
   555  459f 690000             	adc #0
   556  45a2 d00f               	bne @split
   557  45a4 98                 	tya
   558  45a5 300c               	bmi @split
   559  45a7 e8                 	inx
   560  45a8 e8                 	inx
   561  45a9 e8                 	inx
   562  45aa e8                 	inx
   563  45ab e01800             	cpx #d5+4
   564  45ae d0e6               	bne @k
   565  45b0 4c2046             	jmp dline_raw
   566                          @split:
   567                          	; in two at the middle (worked out without overflowing)
   568  45b3 d416d414           	+PUSH32 d5
   569  45b7 d412d410           	+PUSH32 d4
   570  45bb a20c00             	ldx #d3
   571  45be 203a45             	jsr gf_mid
   572  45c1 a5008514a5028516   	+MOV32 d0,d5			; the middle y
   573  45c9 d402d400           	+PUSH32 d0
   574  45cd a20800             	ldx #d2
   575  45d0 203a45             	jsr gf_mid
   576  45d3 a5008510a5028512   	+MOV32 d0,d4			; the middle x
   577  45db d402d400           	+PUSH32 d0
   578  45df 207d45             	jsr dline			; (x0, y0) to the middle
   579  45e2 68850868850a       	+POP32 d2
   580  45e8 68850c68850e       	+POP32 d3
   581  45ee 688510688512       	+POP32 d4
   582  45f4 688514688516       	+POP32 d5
   583  45fa 4c7d45             	jmp dline			; the middle to (x1, y1)
   584                          @r:
   585  45fd 60                 	rts
   586                          
   587                          ; the long at X = its absolute value, the long at X+8 = 1 or -1 (its sign)
   588                          gf_abss:
   589  45fe a90100             	lda #1
   590  4601 9508               	sta 8,x
   591  4603 740a               	stz 10,x
   592  4605 b502               	lda 2,x
   593  4607 1016               	bpl @r
   594  4609 a9ffff             	lda #$ffff
   595  460c 9508               	sta 8,x
   596  460e 950a               	sta 10,x
   597  4610 38                 	sec
   598  4611 a90000             	lda #0
   599  4614 f500               	sbc 0,x
   600  4616 9500               	sta 0,x
   601  4618 a90000             	lda #0
   602  461b f502               	sbc 2,x
   603  461d 9502               	sta 2,x
   604                          @r:
   605  461f 60                 	rts
   606                          
   607                          ; a line from (D2, D3) to (D4, D5), every end within +-16384 (Bresenham)
   608                          dline_raw:
   609  4620 38                 	sec
   610  4621 a510               	lda d4
   611  4623 e508               	sbc d2
   612  4625 8524               	sta a1
   613  4627 a512               	lda d4+2
   614  4629 e50a               	sbc d2+2
   615  462b 8526               	sta a1+2
   616  462d a22400             	ldx #a1
   617  4630 20fe45             	jsr gf_abss			; a1 = dx, a3 = sx
   618  4633 38                 	sec
   619  4634 a514               	lda d5
   620  4636 e50c               	sbc d3
   621  4638 8528               	sta a2
   622  463a a516               	lda d5+2
   623  463c e50e               	sbc d3+2
   624  463e 852a               	sta a2+2
   625  4640 a22800             	ldx #a2
   626  4643 20fe45             	jsr gf_abss			; a4 = sy
   627  4646 38a90000e5288528...	+NEG32 a2			; -dy
   628  4655 a5248518a526851a   	+MOV32 a1,d6
   629  465d 18a51865288518a5...	+ADD32 a2,d6			; err
   630                          @l:
   631  466a 203c44             	jsr pset
   632  466d a20800             	ldx #d2
   633  4670 207245             	jsr gf_eq
   634  4673 d008               	bne @s
   635  4675 a20c00             	ldx #d3
   636  4678 207245             	jsr gf_eq
   637  467b f05e               	beq @r
   638                          @s:
   639  467d a518               	lda d6
   640  467f 0a                 	asl
   641  4680 8500               	sta d0
   642  4682 a51a               	lda d6+2
   643  4684 2a                 	rol
   644  4685 8502               	sta d0+2			; e2
   645  4687 a500c528a502e52a...	+gf_slt d0,a2
   646  4694 301a               	bmi @n1
   647  4696 18a51865288518a5...	+ADD32 a2,d6
   648  46a3 18a508652c8508a5...	+ADD32 a3,d2
   649                          @n1:
   650  46b0 a524c500a526e502...	+gf_slt a1,d0
   651  46bd 30ab               	bmi @l
   652  46bf 18a51865248518a5...	+ADD32 a1,d6
   653  46cc 18a50c6530850ca5...	+ADD32 a4,d3
   654  46d9 808f               	bra @l
   655                          @r:
   656  46db 60                 	rts
   657                          
   658                          ; d2-d5 = the first four arguments
   659                          gf_ldargs:
   660  46dc a20000             	ldx #0
   661  46df a0c001             	ldy #D_GARG
   662                          @l:
   663  46e2 b738               	lda [a6],y
   664  46e4 9508               	sta d2,x
   665  46e6 c8                 	iny
   666  46e7 c8                 	iny
   667  46e8 e8                 	inx
   668  46e9 e8                 	inx
   669  46ea e01000             	cpx #16
   670  46ed d0f3               	bne @l
   671  46ef 60                 	rts
   672                          
   673                          ; PLOT(x, y [, color])
   674                          st_plot:
   675  46f0 a90200             	lda #2
   676  46f3 a20300             	ldx #3
   677  46f6 200847             	jsr gf_gac
   678  46f9 4c3c44             	jmp pset
   679                          
   680                          ; LINE(x1, y1, x2, y2 [, color])
   681                          st_gline:
   682  46fc 200247             	jsr gfour
   683  46ff 4c7d45             	jmp dline
   684                          
   685                          ; the four corners and the color of LINE, RECTANGLE and CIRCLE -> D2-D5, D7
   686                          gfour:
   687  4702 a90400             	lda #4
   688  4705 a20500             	ldx #5
   689                          ; A to X arguments, the last one the color: gsetup, D7 = the color, D2-D5 = the arguments
   690                          gf_gac:
   691  4708 48                 	pha
   692  4709 209142             	jsr gf_ga
   693  470c 200443             	jsr gsetup
   694  470f 68                 	pla
   695  4710 8500               	sta d0
   696  4712 20c743             	jsr gcolor
   697  4715 4cdc46             	jmp gf_ldargs
   698                          
   699                          ; put the corners in order: D2 <= D4, D3 <= D5
   700                          gorder:
   701  4718 a20800             	ldx #d2
   702  471b 202147             	jsr gf_ord
   703  471e a20c00             	ldx #d3
   704                          ; swap the longs at X and X+8 if the one at X+8 is less (signed)
   705                          gf_ord:
   706  4721 b508               	lda 8,x
   707  4723 d500               	cmp 0,x
   708  4725 b50a               	lda 10,x
   709  4727 f502               	sbc 2,x
   710  4729 5003               	bvc @v
   711  472b 490080             	eor #$8000
   712                          @v:
   713  472e 3001               	bmi gf_swap
   714  4730 60                 	rts
   715                          ; swap the longs at X and X+8
   716                          gf_swap:
   717  4731 b500               	lda 0,x
   718  4733 b408               	ldy 8,x
   719  4735 9508               	sta 8,x
   720  4737 9400               	sty 0,x
   721  4739 b502               	lda 2,x
   722  473b b40a               	ldy 10,x
   723  473d 950a               	sta 10,x
   724  473f 9402               	sty 2,x
   725  4741 60                 	rts
   726                          
   727                          ; RECTANGLE(x1, y1, x2, y2 [, color])
   728                          st_rect:
   729  4742 200247             	jsr gfour
   730  4745 201847             	jsr gorder
   731  4748 20d144             	jsr hline			; top
   732  474b a20c00             	ldx #d3
   733  474e 203147             	jsr gf_swap
   734  4751 20d144             	jsr hline			; bottom
   735  4754 a20c00             	ldx #d3
   736  4757 203147             	jsr gf_swap
   737  475a d416d414           	+PUSH32 d5
   738  475e d412d410           	+PUSH32 d4
   739  4762 d40ed40c           	+PUSH32 d3
   740  4766 d40ad408           	+PUSH32 d2
   741  476a a5088510a50a8512   	+MOV32 d2,d4
   742  4772 207d45             	jsr dline			; left
   743  4775 68850868850a       	+POP32 d2
   744  477b 68850c68850e       	+POP32 d3
   745  4781 688510688512       	+POP32 d4
   746  4787 688514688516       	+POP32 d5
   747  478d a5108508a512850a   	+MOV32 d4,d2
   748  4795 4c7d45             	jmp dline			; right
   749                          
   750                          ; FILLRECTANGLE(x1, y1, x2, y2 [, color])
   751                          st_fillrect:
   752  4798 200247             	jsr gfour
   753                          fillrect_core:
   754  479b 201847             	jsr gorder
   755  479e a20c00             	ldx #d3				; only the rows on the screen
   756  47a1 a0e601             	ldy #D_GH
   757  47a4 20af44             	jsr gf_clip
   758                          @l:
   759  47a7 a514c50ca516e50e...	+gf_slt d5,d3
   760  47b4 300b               	bmi @r
   761  47b6 20d144             	jsr hline
   762  47b9 e60cd002e60e       	+INC32 d3
   763  47bf 80e6               	bra @l
   764                          @r:
   765  47c1 60                 	rts
   766                          
   767                          ; CIRCLE(x1, y1, x2, y2 [, color]): the circle (or ellipse) that fits in the rectangle
   768                          st_circle:
   769  47c2 6418               	stz d6
   770  47c4 641a               	stz d6+2
   771  47c6 8007               	bra ellipse
   772                          ; FILLCIRCLE(x1, y1, x2, y2 [, color])
   773                          st_fillcircle:
   774  47c8 a90100             	lda #1
   775  47cb 8518               	sta d6
   776  47cd 641a               	stz d6+2
   777                          
   778                          ; Alois Zingl's ellipse in a rectangle. D6 = 1 to fill. The rectangle can be at most 512
   779                          ; pixels wide and high (to keep the arithmetic in 32 bits)
   780                          ellipse:
   781  47cf d41ad418           	+PUSH32 d6
   782  47d3 200247             	jsr gfour
   783  47d6 68851868851a       	+POP32 d6
   784                          ellipse_core:
   785  47dc 201847             	jsr gorder
   786  47df a518               	lda d6
   787  47e1 85d8               	sta gf_efill
   788  47e3 38                 	sec
   789  47e4 a510               	lda d4
   790  47e6 e508               	sbc d2
   791  47e8 85c0               	sta gf_ea			; a
   792  47ea a512               	lda d4+2
   793  47ec e50a               	sbc d2+2
   794  47ee d01f               	bne @big
   795  47f0 a5c0               	lda gf_ea
   796  47f2 c90102             	cmp #513
   797  47f5 b018               	bcs @big
   798  47f7 38                 	sec
   799  47f8 a514               	lda d5
   800  47fa e50c               	sbc d3
   801  47fc 85c4               	sta gf_eb			; b
   802  47fe a516               	lda d5+2
   803  4800 e50e               	sbc d3+2
   804  4802 d00b               	bne @big
   805  4804 64c2               	stz gf_ea+2
   806  4806 64c6               	stz gf_eb+2
   807  4808 a5c4               	lda gf_eb
   808  480a c90102             	cmp #513
   809  480d 9003               	bcc @ok
   810                          @big:
   811  480f 4c456f             	jmp bigellipse			; more than 512 across: row by row instead
   812                          @ok:
   813  4812 290100             	and #1
   814  4815 8518               	sta d6				; b1 = b & 1
   815  4817 641a               	stz d6+2
   816                          	; dx = 4*(1-a)*b*b
   817  4819 a5c4               	lda gf_eb
   818  481b 8560               	sta rt_x
   819  481d 8564               	sta rt_y
   820  481f 200800             	jsr rt_mulu16			; b*b
   821  4822 a56885c8a56a85ca   	+MOV32 rt_r,gf_eb1
   822  482a a5688560a56a8562   	+MOV32 rt_r,rt_x
   823  4832 a5c0               	lda gf_ea
   824  4834 38                 	sec
   825  4835 e90100             	sbc #1
   826  4838 8564               	sta rt_y
   827  483a a90000             	lda #0
   828  483d e90000             	sbc #0
   829  4840 8566               	sta rt_y+2			; a-1
   830  4842 20f600             	jsr rt_mulu32			; (the low 32 bits)
   831  4845 a56885cca56a85ce   	+MOV32 rt_r,gf_edx
   832  484d 06cc26ce           	+LSL32 gf_edx
   833  4851 06cc26ce           	+LSL32 gf_edx
   834  4855 38a90000e5cc85cc...	+NEG32 gf_edx
   835                          	; dy = 4*(b1+1)*a*a
   836  4864 a5c0               	lda gf_ea
   837  4866 8560               	sta rt_x
   838  4868 8564               	sta rt_y
   839  486a 200800             	jsr rt_mulu16			; a*a
   840  486d a56885dca56a85de   	+MOV32 rt_r,gf_eaa
   841  4875 a56885d0a56a85d2   	+MOV32 rt_r,gf_edy
   842  487d 06d026d2           	+LSL32 gf_edy
   843  4881 06d026d2           	+LSL32 gf_edy
   844  4885 a518               	lda d6
   845  4887 f004               	beq @d1
   846  4889 06d026d2           	+LSL32 gf_edy
   847                          @d1:
   848                          	; err = dx + dy + b1*a*a
   849  488d a5cc85d4a5ce85d6   	+MOV32 gf_edx,gf_eerr
   850  4895 18a5d465d085d4a5...	+ADD32 gf_edy,gf_eerr
   851  48a2 a518               	lda d6
   852  48a4 f00d               	beq @e1
   853  48a6 18a5d465dc85d4a5...	+ADD32 gf_eaa,gf_eerr
   854                          @e1:
   855                          	; y0 += (b+1)/2, y1 = y0 - b1
   856  48b3 a5c4               	lda gf_eb
   857  48b5 1a                 	inc
   858  48b6 4a                 	lsr
   859  48b7 18                 	clc
   860  48b8 650c               	adc d3
   861  48ba 850c               	sta d3
   862  48bc a50e               	lda d3+2
   863  48be 690000             	adc #0
   864  48c1 850e               	sta d3+2
   865  48c3 38                 	sec
   866  48c4 a50c               	lda d3
   867  48c6 e518               	sbc d6
   868  48c8 8514               	sta d5
   869  48ca a50e               	lda d3+2
   870  48cc e90000             	sbc #0
   871  48cf 8516               	sta d5+2
   872                          	; a = 8*a*a, b1 = 8*b*b
   873  48d1 a5dc85c0a5de85c2   	+MOV32 gf_eaa,gf_ea
   874  48d9 a20300             	ldx #3
   875                          @sh:
   876  48dc 06c026c2           	+LSL32 gf_ea
   877  48e0 06c826ca           	+LSL32 gf_eb1
   878  48e4 ca                 	dex
   879  48e5 d0f5               	bne @sh
   880  48e7 a20e00             	ldx #14
   881                          @c:
   882  48ea b508               	lda d2,x
   883  48ec 95b0               	sta gf_ex0,x
   884  48ee ca                 	dex
   885  48ef ca                 	dex
   886  48f0 10f8               	bpl @c
   887                          @loop:
   888  48f2 20f249             	jsr gf_eld			; d2 = x0, d3 = y0, d4 = x1
   889  48f5 20fe49             	jsr gf_row
   890  48f8 a5bc850ca5be850e   	+MOV32 gf_ey1,d3
   891  4900 20fe49             	jsr gf_row
   892  4903 a5d4               	lda gf_eerr
   893  4905 0a                 	asl
   894  4906 8500               	sta d0
   895  4908 a5d6               	lda gf_eerr+2
   896  490a 2a                 	rol
   897  490b 8502               	sta d0+2			; e2
   898  490d a5d0c500a5d2e502...	+gf_slt gf_edy,d0
   899  491a 3028               	bmi @nx
   900  491c e6b4d002e6b6       	+INC32 gf_ey0			; y step
   901  4922 a5bcd002c6bec6bc   	+DEC32 gf_ey1
   902  492a 18a5d065c085d0a5...	+ADD32 gf_ea,gf_edy
   903  4937 18a5d465d085d4a5...	+ADD32 gf_edy,gf_eerr
   904                          @nx:
   905  4944 a500c5cca502e5ce...	+gf_slt d0,gf_edx
   906  4951 1019               	bpl @xs
   907  4953 a5d4               	lda gf_eerr
   908  4955 0a                 	asl
   909  4956 8504               	sta d1
   910  4958 a5d6               	lda gf_eerr+2
   911  495a 2a                 	rol
   912  495b 8506               	sta d1+2
   913  495d a5d0c504a5d2e506...	+gf_slt gf_edy,d1
   914  496a 1028               	bpl @ny
   915                          @xs:
   916  496c e6b0d002e6b2       	+INC32 gf_ex0			; x step
   917  4972 a5b8d002c6bac6b8   	+DEC32 gf_ex1
   918  497a 18a5cc65c885cca5...	+ADD32 gf_eb1,gf_edx
   919  4987 18a5d465cc85d4a5...	+ADD32 gf_edx,gf_eerr
   920                          @ny:
   921  4994 a5b8c5b0a5bae5b2...	+gf_slt gf_ex1,gf_ex0
   922  49a1 3003               	bmi @tip
   923  49a3 4cf248             	jmp @loop
   924                          	; flat ellipses: finish the tips
   925                          @tip:
   926  49a6 38                 	sec
   927  49a7 a5b4               	lda gf_ey0
   928  49a9 e5bc               	sbc gf_ey1
   929  49ab 8500               	sta d0
   930  49ad a5b6               	lda gf_ey0+2
   931  49af e5be               	sbc gf_ey1+2
   932  49b1 8502               	sta d0+2
   933  49b3 a500c5c4a502e5c6...	+gf_slt d0,gf_eb
   934  49c0 102f               	bpl @done
   935  49c2 20f249             	jsr gf_eld
   936  49c5 a508d002c60ac608   	+DEC32 d2
   937  49cd e610d002e612       	+INC32 d4
   938  49d3 20fe49             	jsr gf_row
   939  49d6 e6b4d002e6b6       	+INC32 gf_ey0
   940  49dc a5bc850ca5be850e   	+MOV32 gf_ey1,d3
   941  49e4 20fe49             	jsr gf_row
   942  49e7 a5bcd002c6bec6bc   	+DEC32 gf_ey1
   943  49ef 80b5               	bra @tip
   944                          @done:
   945  49f1 60                 	rts
   946                          
   947                          ; d2-d5 = the ellipse's x0, y0, x1, y1
   948                          gf_eld:
   949  49f2 a20e00             	ldx #14
   950                          @l:
   951  49f5 b5b0               	lda gf_ex0,x
   952  49f7 9508               	sta d2,x
   953  49f9 ca                 	dex
   954  49fa ca                 	dex
   955  49fb 10f8               	bpl @l
   956  49fd 60                 	rts
   957                          
   958                          ; row D3: the points D2 and D4, or everything between them
   959                          gf_row:
   960  49fe a5d8               	lda gf_efill
   961  4a00 f003               	beq @p
   962  4a02 4cd144             	jmp hline
   963                          @p:
   964  4a05 203c44             	jsr pset
   965  4a08 a20800             	ldx #d2
   966  4a0b 203147             	jsr gf_swap
   967  4a0e 203c44             	jsr pset
   968  4a11 a20800             	ldx #d2
   969  4a14 4c3147             	jmp gf_swap
   970                          
   971                          ; ---------------------------------------------------------------- FP unit helpers
   972                          
   973                          ; FARG = A (a positive integer)
   974                          gf_argn:
   975  4a17 8504               	sta d1
   976  4a19 6406               	stz d1+2
   977  4a1b 20264a             	jsr gf_wri
   978  4a1e a96000             	lda #XA
   979  4a21 a24700             	ldx #FP_ILOAD-IO
   980  4a24 8021               	bra gf_fa
   981                          ; FPINT = D1, sign extended
   982                          gf_wri:
   983  4a26 a504               	lda d1
   984  4a28 8fd8fc1b           	sta FPINT
   985  4a2c a506               	lda d1+2
   986  4a2e 8fdafc1b           	sta FPINT+2
   987  4a32 c90080             	cmp #$8000
   988  4a35 a90000             	lda #0
   989  4a38 9001               	bcc @p
   990  4a3a 3a                 	dec
   991                          @p:
   992  4a3b 8fdcfc1b           	sta FPINT+4
   993  4a3f 8fdefc1b           	sta FPINT+6
   994  4a43 60                 	rts
   995                          
   996                          ; FP command: X = the soft switch (FP_xxx - IO), the command X (gf_fx) or A (gf_fa)
   997                          gf_fx:
   998  4a44 a92000             	lda #X
   999                          gf_fa:
  1000  4a47 e220               	+A8
  1001  4a49 9f00fc1b           	sta IO,x
  1002  4a4d c220               	+A16
  1003  4a4f 60                 	rts
  1004                          
  1005                          ; FARG (A = xx) = the float at D_xx(A6)
  1006                          gf_argD:
  1007  4a50 20844a             	jsr gf_ptr
  1008  4a53 a91000             	lda #FPARG-FPACC
  1009  4a56 8006               	bra gf_get
  1010                          ; FACC = the float at D_xx(A6) (A = xx)
  1011                          gf_accD:
  1012  4a58 20844a             	jsr gf_ptr
  1013  4a5b a90000             	lda #0
  1014                          ; FACC (A = 0) or FARG (A = 16) = the float at (gf_p)
  1015                          gf_get:
  1016  4a5e 8580               	sta gf_k
  1017  4a60 a00800             	ldy #8
  1018                          @l:
  1019  4a63 98                 	tya
  1020  4a64 0580               	ora gf_k
  1021  4a66 aa                 	tax
  1022  4a67 b798               	lda [gf_p],y
  1023  4a69 9fe0fc1b           	sta FPACC,x
  1024  4a6d 88                 	dey
  1025  4a6e 88                 	dey
  1026  4a6f 10f2               	bpl @l
  1027  4a71 60                 	rts
  1028                          
  1029                          ; the float at D_xx(A6) (A = xx) = FACC
  1030                          gf_stD:
  1031  4a72 20844a             	jsr gf_ptr
  1032  4a75 a00800             	ldy #8
  1033                          @l:
  1034  4a78 bb                 	tyx
  1035  4a79 bfe0fc1b           	lda FPACC,x
  1036  4a7d 9798               	sta [gf_p],y
  1037  4a7f 88                 	dey
  1038  4a80 88                 	dey
  1039  4a81 10f5               	bpl @l
  1040  4a83 60                 	rts
  1041                          
  1042                          ; gf_p = the address of D_xx(A6) (A = xx)
  1043                          gf_ptr:
  1044  4a84 18                 	clc
  1045  4a85 6538               	adc a6
  1046  4a87 8598               	sta gf_p
  1047  4a89 a53a               	lda a6+2
  1048  4a8b 690000             	adc #0
  1049  4a8e 859a               	sta gf_p+2
  1050  4a90 60                 	rts
  1051                          
  1052                          ; FARG = FACC
  1053                          gf_a2r:
  1054  4a91 a20800             	ldx #8
  1055                          @l:
  1056  4a94 bfe0fc1b           	lda FPACC,x
  1057  4a98 9ff0fc1b           	sta FPARG,x
  1058  4a9c ca                 	dex
  1059  4a9d ca                 	dex
  1060  4a9e 10f4               	bpl @l
  1061  4aa0 60                 	rts
  1062                          
  1063                          ; Z clear if FACC is negative
  1064                          gf_neg:
  1065  4aa1 a25300             	ldx #FP_CLASS-IO
  1066  4aa4 20444a             	jsr gf_fx
  1067  4aa7 afbffc1b           	lda FPCOND
  1068  4aab 290200             	and #2
  1069  4aae 60                 	rts
  1070                          
  1071                          ; ---------------------------------------------------------------- gradients
  1072                          
  1073                          ; DITHER(0 or 1): gradients dithered (1, the start) or in plain bands (0)
  1074                          st_dither:
  1075  4aaf 209842             	jsr gf_arg1
  1076  4ab2 a502               	lda d0+2
  1077  4ab4 d012               	bne @fc
  1078  4ab6 a500               	lda d0
  1079  4ab8 c90200             	cmp #2
  1080  4abb b00b               	bcs @fc
  1081  4abd 3a                 	dec				; 0: $ff, no dither
  1082  4abe a08207e2209738c2...	+STDB D_NODITHER
  1083  4ac7 60                 	rts
  1084                          @fc:
  1085  4ac8 4c4781             	jmp fcerr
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
  1096  4acb 6418               	stz d6
  1097  4acd 641a               	stz d6+2
  1098  4acf 8007               	bra grad
  1099                          st_gradcircle:
  1100  4ad1 a90100             	lda #1
  1101  4ad4 8518               	sta d6
  1102  4ad6 641a               	stz d6+2
  1103                          grad:
  1104  4ad8 a518               	lda d6
  1105  4ada 48                 	pha
  1106  4adb a92800             	lda #'('
  1107  4ade 205442             	jsr gf_skip
  1108  4ae1 48                 	pha				; parentheses?
  1109  4ae2 a90000             	lda #0
  1110  4ae5 48                 	pha				; the argument
  1111                          @al:
  1112  4ae6 206e42             	jsr gf_int32
  1113  4ae9 a301               	lda 1,s
  1114  4aeb c90400             	cmp #4
  1115  4aee 900d               	bcc @st				; a coordinate
  1116  4af0 a506               	lda d1+2			; a color: 12 bits, $RGB
  1117  4af2 d076               	bne @fc
  1118  4af4 a504               	lda d1
  1119  4af6 c90010             	cmp #$1000
  1120  4af9 b06f               	bcs @fc
  1121  4afb a301               	lda 1,s
  1122                          @st:
  1123  4afd 0a                 	asl
  1124  4afe 0a                 	asl
  1125  4aff 69c001             	adc #D_GARG
  1126  4b02 a8                 	tay
  1127  4b03 208642             	jsr gf_std1
  1128  4b06 a92c00850020c70f   	+EXPECT ','
  1129  4b0e 68                 	pla
  1130  4b0f 1a                 	inc
  1131  4b10 48                 	pha
  1132  4b11 c90600             	cmp #6
  1133  4b14 90d0               	bcc @al
  1134  4b16 68                 	pla
  1135                          	; the angle: 0-360
  1136  4b17 200b80             	jsr evalnum
  1137  4b1a 18a5386980008520...	+LEAD D_VA,a0
  1138  4b29 204f75             	jsr toflt
  1139  4b2c a98400             	lda #D_VA+4
  1140  4b2f 20584a             	jsr gf_accD
  1141  4b32 20a14a             	jsr gf_neg
  1142  4b35 d033               	bne @fc				; negative
  1143  4b37 a96801             	lda #360
  1144  4b3a 20174a             	jsr gf_argn
  1145  4b3d a24f00             	ldx #FP_CMP-IO
  1146  4b40 20444a             	jsr gf_fx
  1147  4b43 afbffc1b           	lda FPCOND
  1148  4b47 290400             	and #4
  1149  4b4a d01e               	bne @fc				; over 360
  1150  4b4c 68                 	pla
  1151  4b4d f008               	beq @np
  1152  4b4f a92900850020c70f   	+EXPECT ')'
  1153                          @np:
  1154  4b57 200443             	jsr gsetup			; (not a graphics mode: Illegal function call)
  1155  4b5a 68                 	pla
  1156  4b5b 8518               	sta d6
  1157  4b5d 641a               	stz d6+2
  1158  4b5f a0ea01b73829ff00   	+LDDB D_GDEEP
  1159  4b67 d004               	bne @go
  1160  4b69 60                 	rts				; modes 0-2: nothing to do
  1161                          @fc:
  1162  4b6a 4c4781             	jmp fcerr
  1163                          @go:
  1164                          	; the direction: the start color at bearing a (0 = up, clockwise) means values grow
  1165                          	; toward the opposite side, along (-sin a, cos a) on the screen (y goes down). In
  1166                          	; fixed point, 4096 = 1
  1167  4b6d a98400             	lda #D_VA+4
  1168  4b70 20584a             	jsr gf_accD
  1169  4b73 a97000             	lda #XA+16			; FARG = pi
  1170  4b76 a24000             	ldx #FP_INIT-IO
  1171  4b79 20474a             	jsr gf_fa
  1172  4b7c a24200             	ldx #FP_MUL-IO
  1173  4b7f 20444a             	jsr gf_fx
  1174  4b82 a9b400             	lda #180
  1175  4b85 20174a             	jsr gf_argn
  1176  4b88 a24300             	ldx #FP_DIV-IO
  1177  4b8b 20444a             	jsr gf_fx			; radians
  1178  4b8e a9a400             	lda #D_VC+4
  1179  4b91 20724a             	jsr gf_stD
  1180  4b94 a24a00             	ldx #FP_SIN-IO
  1181  4b97 20444a             	jsr gf_fx
  1182  4b9a 20564d             	jsr @fix
  1183  4b9d a90000             	lda #0
  1184  4ba0 38                 	sec
  1185  4ba1 e504               	sbc d1
  1186  4ba3 a06807             	ldy #D_GDX
  1187  4ba6 9738               	sta [a6],y
  1188  4ba8 a9a400             	lda #D_VC+4
  1189  4bab 20584a             	jsr gf_accD
  1190  4bae a24b00             	ldx #FP_COS-IO
  1191  4bb1 20444a             	jsr gf_fx
  1192  4bb4 20564d             	jsr @fix
  1193  4bb7 a504               	lda d1
  1194  4bb9 a06a07             	ldy #D_GDY
  1195  4bbc 9738               	sta [a6],y
  1196                          	; the colors: $RGB, each channel 0-15 made 0-255 (so the blend can be dithered)
  1197  4bbe a0d001             	ldy #D_GARG+16
  1198  4bc1 b738               	lda [a6],y
  1199  4bc3 8592               	sta gf_c0			; start
  1200  4bc5 a0d401             	ldy #D_GARG+20
  1201  4bc8 b738               	lda [a6],y
  1202  4bca 8594               	sta gf_c1			; end
  1203  4bcc a20000             	ldx #0				; red, then green, then blue
  1204                          @cl:
  1205  4bcf a592               	lda gf_c0
  1206  4bd1 207e4d             	jsr @n17
  1207  4bd4 8580               	sta gf_k
  1208  4bd6 8a                 	txa
  1209  4bd7 18                 	clc
  1210  4bd8 697807             	adc #D_GC1
  1211  4bdb a8                 	tay
  1212  4bdc a580               	lda gf_k
  1213  4bde e220               	+A8
  1214  4be0 9738               	sta [a6],y
  1215  4be2 c220               	+A16
  1216  4be4 a594               	lda gf_c1
  1217  4be6 207e4d             	jsr @n17
  1218  4be9 38                 	sec
  1219  4bea e580               	sbc gf_k
  1220  4bec 48                 	pha
  1221  4bed 8a                 	txa
  1222  4bee 0a                 	asl
  1223  4bef 697c07             	adc #D_GDR
  1224  4bf2 a8                 	tay
  1225  4bf3 68                 	pla
  1226  4bf4 9738               	sta [a6],y
  1227  4bf6 a00400             	ldy #4
  1228                          @c4:
  1229  4bf9 0692               	asl gf_c0
  1230  4bfb 0694               	asl gf_c1
  1231  4bfd 88                 	dey
  1232  4bfe d0f9               	bne @c4
  1233  4c00 e8                 	inx
  1234  4c01 e00300             	cpx #3
  1235  4c04 d0c9               	bne @cl
  1236                          	; the corners, in order
  1237  4c06 20dc46             	jsr gf_ldargs
  1238  4c09 201847             	jsr gorder
  1239                          	; x and y parts of the value at the corners, 64 bits each: x0*dx x1*dx y0*dy y1*dy
  1240  4c0c a20800             	ldx #d2
  1241  4c0f a06807             	ldy #D_GDX
  1242  4c12 20cb4d             	jsr gf_m64
  1243  4c15 a2b000             	ldx #gf_p0
  1244  4c18 20364e             	jsr gf_stq
  1245  4c1b a21000             	ldx #d4
  1246  4c1e a06807             	ldy #D_GDX
  1247  4c21 20cb4d             	jsr gf_m64
  1248  4c24 a2b800             	ldx #gf_p1
  1249  4c27 20364e             	jsr gf_stq
  1250  4c2a a20c00             	ldx #d3
  1251  4c2d a06a07             	ldy #D_GDY
  1252  4c30 20cb4d             	jsr gf_m64
  1253  4c33 a2c000             	ldx #gf_p2
  1254  4c36 20364e             	jsr gf_stq
  1255  4c39 a21400             	ldx #d5
  1256  4c3c a06a07             	ldy #D_GDY
  1257  4c3f 20cb4d             	jsr gf_m64
  1258  4c42 a2c800             	ldx #gf_p3
  1259  4c45 20364e             	jsr gf_stq
  1260  4c48 a518               	lda d6
  1261  4c4a d016               	bne @ell
  1262                          	; a rectangle: the smallest and largest of the corners' sums
  1263  4c4c 6496               	stz gf_mf
  1264  4c4e 208b4d             	jsr @mm
  1265  4c51 a2d000             	ldx #gf_mn
  1266  4c54 20364e             	jsr gf_stq			; the min
  1267  4c57 a90080             	lda #$8000
  1268  4c5a 8596               	sta gf_mf
  1269  4c5c 208b4d             	jsr @mm				; the max
  1270  4c5f 829400             	brl @range
  1271                          @ell:
  1272                          	; an ellipse: the middle +- sqrt(A^2 + B^2), A and B half the x and y spans
  1273  4c62 a2b800             	ldx #gf_p1
  1274  4c65 20254e             	jsr gf_ldq
  1275  4c68 a2b000             	ldx #gf_p0
  1276  4c6b 20614e             	jsr gf_subq
  1277  4c6e 20924e             	jsr gf_asrq			; A
  1278  4c71 20af4d             	jsr @sq
  1279  4c74 a9a400             	lda #D_VC+4
  1280  4c77 20724a             	jsr gf_stD
  1281  4c7a a2c800             	ldx #gf_p3
  1282  4c7d 20254e             	jsr gf_ldq
  1283  4c80 a2c000             	ldx #gf_p2
  1284  4c83 20614e             	jsr gf_subq
  1285  4c86 20924e             	jsr gf_asrq			; B
  1286  4c89 20af4d             	jsr @sq
  1287  4c8c a9a400             	lda #D_VC+4
  1288  4c8f 20504a             	jsr gf_argD
  1289  4c92 a24400             	ldx #FP_ADD-IO
  1290  4c95 20444a             	jsr gf_fx
  1291  4c98 a92100             	lda #X+1			; sqrt
  1292  4c9b a25200             	ldx #FP_FUNC-IO
  1293  4c9e 20474a             	jsr gf_fa
  1294  4ca1 a92700             	lda #X+7			; rounded
  1295  4ca4 a25200             	ldx #FP_FUNC-IO
  1296  4ca7 20474a             	jsr gf_fa
  1297  4caa a25400             	ldx #FP_ISAVEC-IO
  1298  4cad 20444a             	jsr gf_fx
  1299  4cb0 a20600             	ldx #6
  1300                          @fq:
  1301  4cb3 bfd8fc1b           	lda FPINT,x
  1302  4cb7 95a8               	sta gf_t,x			; e
  1303  4cb9 ca                 	dex
  1304  4cba ca                 	dex
  1305  4cbb 10f6               	bpl @fq
  1306  4cbd a2b000             	ldx #gf_p0			; the middle: the sum of all four, halved
  1307  4cc0 20254e             	jsr gf_ldq
  1308  4cc3 a2b800             	ldx #gf_p1
  1309  4cc6 20474e             	jsr gf_addq
  1310  4cc9 a2c000             	ldx #gf_p2
  1311  4ccc 20474e             	jsr gf_addq
  1312  4ccf a2c800             	ldx #gf_p3
  1313  4cd2 20474e             	jsr gf_addq
  1314  4cd5 20924e             	jsr gf_asrq
  1315  4cd8 a2d800             	ldx #gf_mx
  1316  4cdb 20364e             	jsr gf_stq
  1317  4cde a2a800             	ldx #gf_t
  1318  4ce1 20614e             	jsr gf_subq			; middle - e
  1319  4ce4 a2d000             	ldx #gf_mn
  1320  4ce7 20364e             	jsr gf_stq
  1321  4cea a2d800             	ldx #gf_mx
  1322  4ced 20254e             	jsr gf_ldq
  1323  4cf0 a2a800             	ldx #gf_t
  1324  4cf3 20474e             	jsr gf_addq			; middle + e
  1325                          @range:
  1326                          	; Q = the max: the range is max - min
  1327  4cf6 a2d000             	ldx #gf_mn
  1328  4cf9 20614e             	jsr gf_subq
  1329  4cfc a08c07             	ldy #D_GRANGE
  1330  4cff a2a000             	ldx #gf_q
  1331  4d02 20a04e             	jsr gf_xput
  1332  4d05 a08407             	ldy #D_GMIN
  1333  4d08 a2d000             	ldx #gf_mn
  1334  4d0b 20a04e             	jsr gf_xput
  1335  4d0e 6480               	stz gf_k			; the shift that brings it under 65536
  1336                          @sh:
  1337  4d10 a5a2               	lda gf_q+2
  1338  4d12 05a4               	ora gf_q+4
  1339  4d14 05a6               	ora gf_q+6
  1340  4d16 f00c               	beq @sd
  1341  4d18 46a6               	lsr gf_q+6
  1342  4d1a 66a4               	ror gf_q+4
  1343  4d1c 66a2               	ror gf_q+2
  1344  4d1e 66a0               	ror gf_q
  1345  4d20 e680               	inc gf_k
  1346  4d22 80ec               	bra @sh
  1347                          @sd:
  1348  4d24 a580               	lda gf_k
  1349  4d26 a07407             	ldy #D_GSHIFT
  1350  4d29 9738               	sta [a6],y
  1351  4d2b a5a0               	lda gf_q
  1352  4d2d a07607             	ldy #D_GRNG16
  1353  4d30 9738               	sta [a6],y
  1354  4d32 a9ff00             	lda #$ff
  1355  4d35 a06607e2209738c2...	+STDB D_GRAD
  1356  4d3e a518               	lda d6
  1357  4d40 d005               	bne @c
  1358  4d42 209b47             	jsr fillrect_core
  1359  4d45 8003               	bra @done
  1360                          @c:
  1361  4d47 20dc47             	jsr ellipse_core		; (D6 = 1: filled)
  1362                          @done:
  1363  4d4a a06607e220a90097...	+CLRDB D_GRAD
  1364  4d55 60                 	rts
  1365                          ; FACC * 4096, rounded -> D1
  1366                          @fix:
  1367  4d56 a90010             	lda #4096
  1368  4d59 20174a             	jsr gf_argn
  1369  4d5c a24200             	ldx #FP_MUL-IO
  1370  4d5f 20444a             	jsr gf_fx
  1371  4d62 a92700             	lda #X+7
  1372  4d65 a25200             	ldx #FP_FUNC-IO
  1373  4d68 20474a             	jsr gf_fa
  1374  4d6b a25400             	ldx #FP_ISAVEC-IO
  1375  4d6e 20444a             	jsr gf_fx
  1376  4d71 afd8fc1b           	lda FPINT
  1377  4d75 8504               	sta d1
  1378  4d77 afdafc1b           	lda FPINT+2
  1379  4d7b 8506               	sta d1+2
  1380  4d7d 60                 	rts
  1381                          ; the channel in bits 8-11 of A, 0-15, made 0-255
  1382                          @n17:
  1383  4d7e eb                 	xba
  1384  4d7f 290f00             	and #15
  1385  4d82 8584               	sta gf_sg
  1386  4d84 0a                 	asl
  1387  4d85 0a                 	asl
  1388  4d86 0a                 	asl
  1389  4d87 0a                 	asl
  1390  4d88 0584               	ora gf_sg
  1391  4d8a 60                 	rts
  1392                          ; Q = the min (gf_mf = 0) or max ($8000) of x0*dx and x1*dx, plus that of y0*dy and y1*dy
  1393                          @mm:
  1394  4d8b a2b000             	ldx #gf_p0
  1395  4d8e 20254e             	jsr gf_ldq
  1396  4d91 a2b800             	ldx #gf_p1
  1397  4d94 201d4e             	jsr gf_mmq
  1398  4d97 a2a800             	ldx #gf_t
  1399  4d9a 20364e             	jsr gf_stq
  1400  4d9d a2c000             	ldx #gf_p2
  1401  4da0 20254e             	jsr gf_ldq
  1402  4da3 a2c800             	ldx #gf_p3
  1403  4da6 201d4e             	jsr gf_mmq
  1404  4da9 a2a800             	ldx #gf_t
  1405  4dac 4c474e             	jmp gf_addq
  1406                          ; Q (a 64 bit integer) squared, as a float in FACC
  1407                          @sq:
  1408  4daf a20600             	ldx #6
  1409                          @sl:
  1410  4db2 b5a0               	lda gf_q,x
  1411  4db4 9fd8fc1b           	sta FPINT,x
  1412  4db8 ca                 	dex
  1413  4db9 ca                 	dex
  1414  4dba 10f6               	bpl @sl
  1415  4dbc a24700             	ldx #FP_ILOAD-IO
  1416  4dbf 20444a             	jsr gf_fx
  1417  4dc2 20914a             	jsr gf_a2r
  1418  4dc5 a24200             	ldx #FP_MUL-IO
  1419  4dc8 4c444a             	jmp gf_fx
  1420                          
  1421                          ; Q (gf_q, 64 bits) = the long at X (32 bits, signed) * the word at D_yy(A6) (Y = yy,
  1422                          ; signed)
  1423                          gf_m64:
  1424  4dcb 6484               	stz gf_sg
  1425  4dcd b500               	lda 0,x
  1426  4dcf 8560               	sta rt_x
  1427  4dd1 b502               	lda 2,x
  1428  4dd3 8562               	sta rt_x+2
  1429  4dd5 1011               	bpl @a
  1430  4dd7 38a90000e5608560...	+NEG32 rt_x
  1431  4de6 e684               	inc gf_sg
  1432                          @a:
  1433  4de8 6466               	stz rt_y+2
  1434  4dea b738               	lda [a6],y
  1435  4dec 1006               	bpl @b
  1436  4dee 49ffff             	eor #$ffff
  1437  4df1 1a                 	inc
  1438  4df2 e684               	inc gf_sg
  1439                          @b:
  1440  4df4 8564               	sta rt_y
  1441  4df6 20f600             	jsr rt_mulu32
  1442  4df9 a20600             	ldx #6
  1443                          @c:
  1444  4dfc b568               	lda rt_r,x
  1445  4dfe 95a0               	sta gf_q,x
  1446  4e00 ca                 	dex
  1447  4e01 ca                 	dex
  1448  4e02 10f8               	bpl @c
  1449  4e04 a584               	lda gf_sg
  1450  4e06 4a                 	lsr
  1451  4e07 9013               	bcc @r
  1452  4e09 a20000             	ldx #0				; Q = -Q
  1453  4e0c 38                 	sec
  1454                          @n:
  1455  4e0d a90000             	lda #0
  1456  4e10 f5a0               	sbc gf_q,x
  1457  4e12 95a0               	sta gf_q,x
  1458  4e14 e8                 	inx
  1459  4e15 e8                 	inx
  1460  4e16 8a                 	txa
  1461  4e17 290800             	and #8
  1462  4e1a f0f1               	beq @n
  1463                          @r:
  1464  4e1c 60                 	rts
  1465                          
  1466                          ; Q = the smaller (gf_mf = 0) or the larger (gf_mf = $8000) of Q and the 64 bits at X
  1467                          ; (signed)
  1468                          gf_mmq:
  1469  4e1d 207b4e             	jsr gf_cmpq
  1470  4e20 4596               	eor gf_mf
  1471  4e22 1001               	bpl gf_ldq
  1472  4e24 60                 	rts
  1473                          ; Q = the 64 bits at X (direct page)
  1474                          gf_ldq:
  1475  4e25 b500               	lda 0,x
  1476  4e27 85a0               	sta gf_q
  1477  4e29 b502               	lda 2,x
  1478  4e2b 85a2               	sta gf_q+2
  1479  4e2d b504               	lda 4,x
  1480  4e2f 85a4               	sta gf_q+4
  1481  4e31 b506               	lda 6,x
  1482  4e33 85a6               	sta gf_q+6
  1483  4e35 60                 	rts
  1484                          ; the 64 bits at X = Q
  1485                          gf_stq:
  1486  4e36 a5a0               	lda gf_q
  1487  4e38 9500               	sta 0,x
  1488  4e3a a5a2               	lda gf_q+2
  1489  4e3c 9502               	sta 2,x
  1490  4e3e a5a4               	lda gf_q+4
  1491  4e40 9504               	sta 4,x
  1492  4e42 a5a6               	lda gf_q+6
  1493  4e44 9506               	sta 6,x
  1494  4e46 60                 	rts
  1495                          ; Q = Q + the 64 bits at X
  1496                          gf_addq:
  1497  4e47 18                 	clc
  1498  4e48 a5a0               	lda gf_q
  1499  4e4a 7500               	adc 0,x
  1500  4e4c 85a0               	sta gf_q
  1501  4e4e a5a2               	lda gf_q+2
  1502  4e50 7502               	adc 2,x
  1503  4e52 85a2               	sta gf_q+2
  1504  4e54 a5a4               	lda gf_q+4
  1505  4e56 7504               	adc 4,x
  1506  4e58 85a4               	sta gf_q+4
  1507  4e5a a5a6               	lda gf_q+6
  1508  4e5c 7506               	adc 6,x
  1509  4e5e 85a6               	sta gf_q+6
  1510  4e60 60                 	rts
  1511                          ; Q = Q - the 64 bits at X
  1512                          gf_subq:
  1513  4e61 38                 	sec
  1514  4e62 a5a0               	lda gf_q
  1515  4e64 f500               	sbc 0,x
  1516  4e66 85a0               	sta gf_q
  1517  4e68 a5a2               	lda gf_q+2
  1518  4e6a f502               	sbc 2,x
  1519  4e6c 85a2               	sta gf_q+2
  1520  4e6e a5a4               	lda gf_q+4
  1521  4e70 f504               	sbc 4,x
  1522  4e72 85a4               	sta gf_q+4
  1523  4e74 a5a6               	lda gf_q+6
  1524  4e76 f506               	sbc 6,x
  1525  4e78 85a6               	sta gf_q+6
  1526  4e7a 60                 	rts
  1527                          ; N set (and bit 15 of A) if Q < the 64 bits at X (signed)
  1528                          gf_cmpq:
  1529  4e7b 38                 	sec
  1530  4e7c a5a0               	lda gf_q
  1531  4e7e f500               	sbc 0,x
  1532  4e80 a5a2               	lda gf_q+2
  1533  4e82 f502               	sbc 2,x
  1534  4e84 a5a4               	lda gf_q+4
  1535  4e86 f504               	sbc 4,x
  1536  4e88 a5a6               	lda gf_q+6
  1537  4e8a f506               	sbc 6,x
  1538  4e8c 5003               	bvc @v
  1539  4e8e 490080             	eor #$8000
  1540                          @v:
  1541  4e91 60                 	rts
  1542                          ; Q = Q / 2 (signed)
  1543                          gf_asrq:
  1544  4e92 a5a6               	lda gf_q+6
  1545  4e94 c90080             	cmp #$8000
  1546  4e97 66a6               	ror gf_q+6
  1547  4e99 66a4               	ror gf_q+4
  1548  4e9b 66a2               	ror gf_q+2
  1549  4e9d 66a0               	ror gf_q
  1550  4e9f 60                 	rts
  1551                          ; the 64 bits at D_yy(A6) (Y = yy) = the 64 bits at X (direct page)
  1552                          gf_xput:
  1553  4ea0 a90400             	lda #4
  1554  4ea3 8584               	sta gf_sg
  1555                          @l:
  1556  4ea5 b500               	lda 0,x
  1557  4ea7 9738               	sta [a6],y
  1558  4ea9 e8                 	inx
  1559  4eaa e8                 	inx
  1560  4eab c8                 	iny
  1561  4eac c8                 	iny
  1562  4ead c684               	dec gf_sg
  1563  4eaf d0f4               	bne @l
  1564  4eb1 60                 	rts
  1565                          ; the 64 bits at X (direct page) = the 64 bits at D_yy(A6) (Y = yy)
  1566                          gf_xget:
  1567  4eb2 a90400             	lda #4
  1568  4eb5 8584               	sta gf_sg
  1569                          @l:
  1570  4eb7 b738               	lda [a6],y
  1571  4eb9 9500               	sta 0,x
  1572  4ebb e8                 	inx
  1573  4ebc e8                 	inx
  1574  4ebd c8                 	iny
  1575  4ebe c8                 	iny
  1576  4ebf c684               	dec gf_sg
  1577  4ec1 d0f4               	bne @l
  1578  4ec3 60                 	rts
  1579                          
  1580                          ; the gradient's color at (D2, D3) -> D0 (a 4096 color pixel, not swapped: see the top).
  1581                          ; keeps everything else
  1582                          gradpix:
  1583  4ec4 a508               	lda d2
  1584  4ec6 8560               	sta rt_x
  1585  4ec8 a06807             	ldy #D_GDX
  1586  4ecb b738               	lda [a6],y
  1587  4ecd 8564               	sta rt_y
  1588  4ecf 203100             	jsr rt_muls16
  1589  4ed2 a56885a0a56a85a2   	+MOV32 rt_r,gf_q
  1590  4eda a50c               	lda d3
  1591  4edc 8560               	sta rt_x
  1592  4ede a06a07             	ldy #D_GDY
  1593  4ee1 b738               	lda [a6],y
  1594  4ee3 8564               	sta rt_y
  1595  4ee5 203100             	jsr rt_muls16
  1596  4ee8 18a5a0656885a0a5...	+ADD32 rt_r,gf_q		; the value here (64 bits)
  1597  4ef5 a5a2               	lda gf_q+2
  1598  4ef7 c90080             	cmp #$8000
  1599  4efa a90000             	lda #0
  1600  4efd 9001               	bcc @x
  1601  4eff 3a                 	dec
  1602                          @x:
  1603  4f00 85a4               	sta gf_q+4
  1604  4f02 85a6               	sta gf_q+6
  1605  4f04 a20000             	ldx #0				; how far along from the start
  1606  4f07 a08407             	ldy #D_GMIN
  1607  4f0a 38                 	sec
  1608                          @s:
  1609  4f0b b5a0               	lda gf_q,x
  1610  4f0d f738               	sbc [a6],y
  1611  4f0f 95a0               	sta gf_q,x
  1612  4f11 c8                 	iny
  1613  4f12 c8                 	iny
  1614  4f13 e8                 	inx
  1615  4f14 e8                 	inx
  1616  4f15 8a                 	txa
  1617  4f16 290800             	and #8
  1618  4f19 f0f0               	beq @s
  1619  4f1b a5a6               	lda gf_q+6
  1620  4f1d 1008               	bpl @p
  1621  4f1f 64a0               	stz gf_q
  1622  4f21 64a2               	stz gf_q+2
  1623  4f23 64a4               	stz gf_q+4
  1624  4f25 64a6               	stz gf_q+6
  1625                          @p:
  1626  4f27 a20000             	ldx #0				; no further than the end
  1627  4f2a a08c07             	ldy #D_GRANGE
  1628  4f2d 38                 	sec
  1629                          @c:
  1630  4f2e b738               	lda [a6],y
  1631  4f30 f5a0               	sbc gf_q,x
  1632  4f32 c8                 	iny
  1633  4f33 c8                 	iny
  1634  4f34 e8                 	inx
  1635  4f35 e8                 	inx
  1636  4f36 8a                 	txa
  1637  4f37 290800             	and #8
  1638  4f3a f0f2               	beq @c
  1639  4f3c b009               	bcs @q
  1640  4f3e a08c07             	ldy #D_GRANGE
  1641  4f41 a2a000             	ldx #gf_q
  1642  4f44 20b24e             	jsr gf_xget
  1643                          @q:
  1644  4f47 6486               	stz gf_f			; the fraction, 0-256
  1645  4f49 a07607             	ldy #D_GRNG16
  1646  4f4c b738               	lda [a6],y
  1647  4f4e f033               	beq @f
  1648  4f50 8564               	sta rt_y
  1649  4f52 a07407             	ldy #D_GSHIFT			; shift right: then it's under 65536
  1650  4f55 b738               	lda [a6],y
  1651  4f57 aa                 	tax
  1652                          @sl:
  1653  4f58 ca                 	dex
  1654  4f59 300a               	bmi @sd
  1655  4f5b 46a6               	lsr gf_q+6
  1656  4f5d 66a4               	ror gf_q+4
  1657  4f5f 66a2               	ror gf_q+2
  1658  4f61 66a0               	ror gf_q
  1659  4f63 80f3               	bra @sl
  1660                          @sd:
  1661  4f65 a5a0               	lda gf_q			; (that, 16 bits) << 8 / the range
  1662  4f67 eb                 	xba
  1663  4f68 aa                 	tax
  1664  4f69 2900ff             	and #$ff00
  1665  4f6c 8560               	sta rt_x
  1666  4f6e 8a                 	txa
  1667  4f6f 29ff00             	and #$00ff
  1668  4f72 8562               	sta rt_x+2
  1669  4f74 206300             	jsr rt_divu16
  1670  4f77 a568               	lda rt_r
  1671  4f79 c90101             	cmp #257
  1672  4f7c 9003               	bcc @fs
  1673  4f7e a90001             	lda #256
  1674                          @fs:
  1675  4f81 8586               	sta gf_f
  1676                          @f:
  1677                          	; the dither for this pixel
  1678  4f83 a50c               	lda d3
  1679  4f85 290300             	and #3
  1680  4f88 0a                 	asl
  1681  4f89 0a                 	asl
  1682  4f8a 8580               	sta gf_k
  1683  4f8c a508               	lda d2
  1684  4f8e 290300             	and #3
  1685  4f91 0580               	ora gf_k
  1686  4f93 aa                 	tax
  1687  4f94 a90800             	lda #8				; no dither: round to the nearest level
  1688  4f97 8588               	sta gf_dt
  1689  4f99 a08207b73829ff00   	+LDDB D_NODITHER
  1690  4fa1 d008               	bne @nd
  1691  4fa3 bdfa4f             	lda gf_bayer,x
  1692  4fa6 29ff00             	and #$00ff
  1693  4fa9 8588               	sta gf_dt
  1694                          @nd:
  1695                          	; each channel: start + (end - start) * f / 256, then 8 bits -> 4
  1696  4fab 6400               	stz d0				; the pixel
  1697  4fad 6402               	stz d0+2
  1698  4faf a20000             	ldx #0
  1699                          @ch:
  1700  4fb2 da                 	phx
  1701  4fb3 8a                 	txa
  1702  4fb4 0a                 	asl
  1703  4fb5 697c07             	adc #D_GDR
  1704  4fb8 a8                 	tay
  1705  4fb9 b738               	lda [a6],y
  1706  4fbb 8560               	sta rt_x
  1707  4fbd a586               	lda gf_f
  1708  4fbf 8564               	sta rt_y
  1709  4fc1 203100             	jsr rt_muls16
  1710  4fc4 a569               	lda rt_r+1			; (asr 8, the low word)
  1711  4fc6 8580               	sta gf_k
  1712  4fc8 a301               	lda 1,s
  1713  4fca 18                 	clc
  1714  4fcb 697807             	adc #D_GC1
  1715  4fce a8                 	tay
  1716  4fcf b738               	lda [a6],y
  1717  4fd1 29ff00             	and #$00ff
  1718  4fd4 18                 	clc
  1719  4fd5 6580               	adc gf_k
  1720  4fd7 18                 	clc
  1721  4fd8 6588               	adc gf_dt			; dither
  1722  4fda 4a                 	lsr
  1723  4fdb 4a                 	lsr
  1724  4fdc 4a                 	lsr
  1725  4fdd 4a                 	lsr
  1726  4fde c91000             	cmp #16
  1727  4fe1 9003               	bcc @cc
  1728  4fe3 a90f00             	lda #15
  1729                          @cc:
  1730  4fe6 8580               	sta gf_k
  1731  4fe8 a500               	lda d0
  1732  4fea 0a                 	asl
  1733  4feb 0a                 	asl
  1734  4fec 0a                 	asl
  1735  4fed 0a                 	asl
  1736  4fee 0580               	ora gf_k
  1737  4ff0 8500               	sta d0
  1738  4ff2 fa                 	plx
  1739  4ff3 e8                 	inx
  1740  4ff4 e00300             	cpx #3
  1741  4ff7 d0b9               	bne @ch
  1742  4ff9 60                 	rts
  1743                          gf_bayer:
  1744  4ffa 0008020a0c040e06...	!byte 0,8,2,10, 12,4,14,6, 3,11,1,9, 15,7,13,5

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
    37  500a a02800b7388520c8...	+LDD32 D_CURLIN,a0
    38  5017 a00200             	ldy #LNUM
    39  501a b720               	lda [a0],y
    40  501c c8                 	iny
    41  501d c8                 	iny
    42  501e 3720               	and [a0],y
    43  5020 1a                 	inc				; DIRECT ($ffffffff)?
    44  5021 d006               	bne +
    45  5023 a918004ce31c       	+ERROR E_ID
    46  5029 201857             +	jsr df_peek
    47  502c a2cc00             	ldx #TK_FN
    48  502f c9cc00             	cmp #TK_FN
    49  5032 f00e               	beq @ok
    50  5034 a2c000             	ldx #TK_PROC
    51  5037 c9c000             	cmp #TK_PROC
    52  503a f006               	beq @ok
    53                          @sn:
    54  503c a900004ce31c       	+ERROR E_SN
    55                          @ok:
    56  5042 8618               	stx d6
    57  5044 641a               	stz d6+2
    58  5046 e634d002e636       	+INC32 a5
    59  504c d418               	pei (d6)
    60  504e 207235             	jsr getname
    61  5051 68                 	pla
    62  5052 8518               	sta d6
    63  5054 641a               	stz d6+2
    64  5056 c9c000             	cmp #TK_PROC
    65  5059 d007               	bne @k
    66  505b a90500             	lda #K_PROC
    67  505e 851c               	sta d7
    68  5060 641e               	stz d7+2
    69                          @k:
    70  5062 a51c               	lda d7
    71  5064 094000             	ora #$40
    72  5067 851c               	sta d7
    73  5069 d418               	pei (d6)
    74  506b 204f36             	jsr findvar
    75  506e a5200522           	+TST32 a0
    76  5072 f005               	beq @new
    77  5074 20fd36             	jsr vardata
    78  5077 800d               	bra @set
    79                          @new:
    80  5079 a908008518a90000...	+LDI32 8,d6
    81  5083 203a37             	jsr newvar
    82                          @set:
    83  5086 68                 	pla
    84  5087 8518               	sta d6
    85  5089 641a               	stz d6+2
    86  508b a534               	lda a5				; the parameters, then = expression or the body
    87  508d 8724               	sta [a1]
    88  508f a00200             	ldy #2
    89  5092 a536               	lda a5+2
    90  5094 9724               	sta [a1],y
    91  5096 a02800             	ldy #D_CURLIN
    92  5099 b738               	lda [a6],y
    93  509b aa                 	tax
    94  509c c8                 	iny
    95  509d c8                 	iny
    96  509e b738               	lda [a6],y
    97  50a0 a00600             	ldy #6
    98  50a3 9724               	sta [a1],y
    99  50a5 88                 	dey
   100  50a6 88                 	dey
   101  50a7 8a                 	txa
   102  50a8 9724               	sta [a1],y
   103                          	; past the parameters
   104  50aa 201857             	jsr df_peek
   105  50ad c92800             	cmp #'('
   106  50b0 d014               	bne @np
   107                          @pp:
   108  50b2 a73429ff00         	+GETC a5
   109  50b7 aa                 	tax
   110  50b8 e634d002e636       	+INC32 a5
   111  50be 8a                 	txa
   112  50bf f028               	beq @sn1
   113  50c1 c92900             	cmp #')'
   114  50c4 d0ec               	bne @pp
   115                          @np:
   116  50c6 201857             	jsr df_peek
   117  50c9 c93d00             	cmp #'='
   118  50cc d021               	bne @multi
   119  50ce a518               	lda d6
   120  50d0 c9c000             	cmp #TK_PROC
   121  50d3 f014               	beq @sn1
   122  50d5 a5348520a5368522   	+MOV32 a5,a0			; one line: nothing to run here
   123  50dd 202710             	jsr skipstmt
   124  50e0 a5208534a5228536   	+MOV32 a0,a5
   125  50e8 60                 	rts
   126                          @sn1:
   127  50e9 a900004ce31c       	+ERROR E_SN
   128                          @multi:
   129                          	; running into a multi-line definition: go past its END FN / END PROC
   130  50ef a5348520a5368522   	+MOV32 a5,a0
   131  50f7 a02800b7388524c8...	+LDD32 D_CURLIN,a1
   132  5104 64146416           	+CLR32 d5			; block IF depth
   133  5108 202710             	jsr skipstmt
   134                          @l:
   135  510b 207910             	jsr nextstmt
   136  510e a500               	lda d0
   137  5110 3077               	bmi @df
   138  5112 202157             	jsr df_pk0
   139  5115 c98a00             	cmp #TK_IF
   140  5118 f04a               	beq @if
   141  511a c9a300             	cmp #TK_ENDIF
   142  511d f057               	beq @endif
   143  511f c98000             	cmp #TK_END
   144  5122 d060               	bne @n
   145  5124 a5140516           	+TST32 d5
   146  5128 d05a               	bne @n
   147  512a a00100             	ldy #1
   148                          @e:
   149  512d b720               	lda [a0],y
   150  512f 29ff00             	and #$00ff
   151  5132 c8                 	iny
   152  5133 c92000             	cmp #' '
   153  5136 f0f5               	beq @e
   154  5138 c518               	cmp d6
   155  513a d048               	bne @n
   156  513c 98                 	tya				; found: carry on after it
   157  513d 18                 	clc
   158  513e 6520               	adc a0
   159  5140 8534               	sta a5
   160  5142 a522               	lda a0+2
   161  5144 690000             	adc #0
   162  5147 8536               	sta a5+2
   163  5149 a02800a5249738c8...	+STD32 a1,D_CURLIN
   164  5156 a05800e220a90097...	+CLRDB D_SLIF
   165  5161 4c531b             	jmp after_stmt
   166                          @if:
   167  5164 20c128             	jsr isblockif
   168  5167 a500               	lda d0
   169  5169 d006               	bne @ie
   170  516b e614d002e616       	+INC32 d5
   171                          @ie:
   172  5171 206910             	jsr skipeol
   173  5174 8095               	bra @l
   174                          @endif:
   175  5176 a5140516           	+TST32 d5
   176  517a f008               	beq @n
   177  517c a514d002c616c614   	+DEC32 d5
   178                          @n:
   179  5184 202710             	jsr skipstmt
   180  5187 8082               	bra @l
   181                          @df:
   182  5189 a91b004ce31c       	+ERROR E_DF
   183                          
   184                          ; the definition of FN/PROC D_NAME of kind D7 ($40 set) -> A1 = its data (pointer to the
   185                          ; parameters, line). If it hasn't been DEFined yet, it's looked for in the program
   186                          udef:
   187  518f 204f36             	jsr findvar
   188  5192 a5200522           	+TST32 a0
   189  5196 f003               	beq +
   190  5198 4cfd36             	jmp vardata
   191  519b d41ad418           +	+PUSH32 d6
   192  519f d41ed41c           	+PUSH32 d7
   193  51a3 a9cc00             	lda #TK_FN
   194  51a6 a61c               	ldx d7
   195  51a8 e04500             	cpx #$40+K_PROC
   196  51ab d003               	bne +
   197  51ad a9c000             	lda #TK_PROC
   198  51b0 8518               +	sta d6
   199  51b2 641a               	stz d6+2
   200  51b4 18a5386900408524...	+LEAD D_SIZE,a1
   201                          @l:
   202  51c3 a724               	lda [a1]
   203  51c5 d012               	bne +
   204  51c7 68851c68851e       	+POP32 d7
   205  51cd 68851868851a       	+POP32 d6
   206  51d3 a915004ce31c       	+ERROR E_UF
   207  51d9 18                 +	clc
   208  51da a524               	lda a1
   209  51dc 690600             	adc #LH
   210  51df 8520               	sta a0
   211  51e1 a526               	lda a1+2
   212  51e3 690000             	adc #0
   213  51e6 8522               	sta a0+2
   214  51e8 202157             	jsr df_pk0
   215  51eb c9b800             	cmp #TK_DEF
   216  51ee d018               	bne @nx
   217  51f0 e620d002e622       	+INC32 a0
   218  51f6 202157             	jsr df_pk0
   219  51f9 c518               	cmp d6
   220  51fb d00b               	bne @nx
   221  51fd e620d002e622       	+INC32 a0
   222  5203 202157             	jsr df_pk0
   223  5206 800e               	bra @nm
   224                          @nx:
   225  5208 a724               	lda [a1]
   226  520a 18                 	clc
   227  520b 6524               	adc a1
   228  520d 8524               	sta a1
   229  520f 9002               	bcc +
   230  5211 e626               	inc a1+2
   231  5213 4cc351             +	jmp @l
   232                          @nm:
   233                          	; the same name? (a3 = a0 - D_NAME, so [a3],y and [a6],y go side by side)
   234  5216 38                 	sec
   235  5217 a520               	lda a0
   236  5219 e96000             	sbc #D_NAME
   237  521c 852c               	sta a3
   238  521e a522               	lda a0+2
   239  5220 e90000             	sbc #0
   240  5223 852e               	sta a3+2
   241  5225 a05e00b738         	+LDD D_NAMELEN
   242  522a 18                 	clc
   243  522b 696000             	adc #D_NAME
   244  522e 858e               	sta df_t
   245  5230 a06000             	ldy #D_NAME
   246                          @c:
   247  5233 b72c               	lda [a3],y
   248  5235 5738               	eor [a6],y
   249  5237 29ff00             	and #$00ff
   250  523a d0cc               	bne @nx
   251  523c c8                 	iny
   252  523d c48e               	cpy df_t
   253  523f d0f2               	bne @c
   254  5241 98                 	tya
   255  5242 18                 	clc
   256  5243 652c               	adc a3
   257  5245 8520               	sta a0
   258  5247 a52e               	lda a3+2
   259  5249 690000             	adc #0
   260  524c 8522               	sta a0+2
   261  524e a72029ff00         	+GETC a0			; the name has to end here
   262  5253 8500               	sta d0
   263  5255 20e20f             	jsr isalpha
   264  5258 90ae               	bcc @nx
   265  525a a72029ff00         	+GETC a0
   266  525f 8500               	sta d0
   267  5261 20fc0f             	jsr isdigit
   268  5264 90a2               	bcc @nx
   269                          	; and have the same type
   270  5266 a72029ff00         	+GETC a0
   271  526b a20400             	ldx #K_STR
   272  526e c92400             	cmp #'$'
   273  5271 f015               	beq @s3
   274  5273 a20100             	ldx #K_INT
   275  5276 c92500             	cmp #'%'
   276  5279 f00d               	beq @s3
   277  527b a20200             	ldx #K_LONG
   278  527e c92600             	cmp #'&'
   279  5281 f005               	beq @s3
   280  5283 a20300             	ldx #K_FLT
   281  5286 8006               	bra @s4
   282                          @s3:
   283  5288 e620d002e622       	+INC32 a0			; past the suffix
   284                          @s4:
   285  528e a518               	lda d6
   286  5290 c9c000             	cmp #TK_PROC
   287  5293 d008               	bne @s5
   288  5295 e00300             	cpx #K_FLT			; a PROC name has no suffix
   289  5298 d00b               	bne @nx2
   290  529a a20500             	ldx #K_PROC
   291                          @s5:
   292  529d 8a                 	txa
   293  529e 094000             	ora #$40
   294  52a1 c51c               	cmp d7
   295  52a3 f003               	beq +
   296                          @nx2:
   297  52a5 4c0852             	jmp @nx
   298                          +	; found: remember it
   299  52a8 d422d420           	+PUSH32 a0
   300  52ac d426d424           	+PUSH32 a1
   301  52b0 a908008518a90000...	+LDI32 8,d6
   302  52ba 203a37             	jsr newvar
   303  52bd 68852868852a       	+POP32 a2
   304  52c3 688520688522       	+POP32 a0
   305  52c9 a520               	lda a0
   306  52cb 8724               	sta [a1]
   307  52cd a00200             	ldy #2
   308  52d0 a522               	lda a0+2
   309  52d2 9724               	sta [a1],y
   310  52d4 c8                 	iny
   311  52d5 c8                 	iny
   312  52d6 a528               	lda a2
   313  52d8 9724               	sta [a1],y
   314  52da c8                 	iny
   315  52db c8                 	iny
   316  52dc a52a               	lda a2+2
   317  52de 9724               	sta [a1],y
   318  52e0 68851c68851e       	+POP32 d7
   319  52e6 68851868851a       	+POP32 d6
   320  52ec 60                 	rts
   321                          
   322                          ; FNname[(arg, ...)]: a user function
   323                          fn_user:
   324  52ed 207235             	jsr getname
   325  52f0 a51c               	lda d7
   326  52f2 094000             	ora #$40
   327  52f5 851c               	sta d7
   328  52f7 a90100             	lda #1
   329  52fa 801a               	bra df_uc
   330                          
   331                          ; PROCname[(arg, ...)]: run a procedure
   332                          st_proc:
   333  52fc 207235             	jsr getname
   334  52ff a51c               	lda d7
   335  5301 c90300             	cmp #K_FLT			; no suffix
   336  5304 f006               	beq +
   337  5306 a900004ce31c       	+ERROR E_SN
   338  530c a94500             +	lda #$40+K_PROC
   339  530f 851c               	sta d7
   340  5311 641e               	stz d7+2
   341  5313 a90200             	lda #2
   342                          df_uc:
   343  5316 8514               	sta d5
   344  5318 6416               	stz d5+2
   345                          	; fall into ucall
   346                          
   347                          ; call FN/PROC D_NAME (kind D7, $40 set; D5 = 1 FN, 2 PROC), A5 at its arguments
   348                          ucall:
   349  531a d414               	pei (d5)
   350  531c 208f51             	jsr udef			; -> A1
   351  531f 68                 	pla
   352  5320 8514               	sta d5
   353  5322 3b                 	tsc				; the frame
   354  5323 38                 	sec
   355  5324 e98802             	sbc #FN_XSIZE
   356  5327 1b                 	tcs
   357  5328 204f56             	jsr df_setfp
   358  532b a0d001             	ldy #FN_TYPE
   359  532e a514               	lda d5
   360  5330 9780               	sta [df_fp],y
   361  5332 a00400             	ldy #FN_CNT
   362  5335 a90000             	lda #0
   363  5338 9780               	sta [df_fp],y
   364  533a a51c               	lda d7
   365  533c 293f00             	and #$3f
   366  533f a00600             	ldy #FN_KIND
   367  5342 9780               	sta [df_fp],y
   368  5344 a23400             	ldx #a5
   369  5347 a00800             	ldy #FN_CALLER
   370  534a 207956             	jsr df_putl
   371  534d a00400             	ldy #4
   372  5350 b724               	lda [a1],y
   373  5352 8540               	sta t0
   374  5354 c8                 	iny
   375  5355 c8                 	iny
   376  5356 b724               	lda [a1],y
   377  5358 8542               	sta t0+2
   378  535a a24000             	ldx #t0
   379  535d a0d401             	ldy #FN_LINE
   380  5360 207956             	jsr df_putl
   381  5363 a724               	lda [a1]			; the definition
   382  5365 8534               	sta a5
   383  5367 a00200             	ldy #2
   384  536a b724               	lda [a1],y
   385  536c 8536               	sta a5+2
   386                          	; the parameter names
   387  536e 201857             	jsr df_peek
   388  5371 c92800             	cmp #'('
   389  5374 d064               	bne @np
   390  5376 e634d002e636       	+INC32 a5
   391                          @pl:
   392  537c 205d56             	jsr df_cnt
   393  537f c90800             	cmp #FN_MAX
   394  5382 b078               	bcs @sn
   395  5384 207235             	jsr getname
   396  5387 204f56             	jsr df_setfp
   397  538a 205d56             	jsr df_cnt
   398  538d 206356             	jsr df_ent			; A0 = the entry
   399  5390 a05e00b738         	+LDD D_NAMELEN
   400  5395 eb                 	xba				; kind.b, namelen.b
   401  5396 051c               	ora d7
   402  5398 a00400             	ldy #4
   403  539b 9720               	sta [a0],y
   404  539d a05e00b738         	+LDD D_NAMELEN			; the name (padded to even: the pad is before the data)
   405  53a2 18                 	clc
   406  53a3 696000             	adc #D_NAME
   407  53a6 858e               	sta df_t
   408  53a8 18                 	clc
   409  53a9 a520               	lda a0
   410  53ab 69a6ff             	adc #6-D_NAME
   411  53ae 852c               	sta a3
   412  53b0 642e               	stz a3+2
   413  53b2 a06000             	ldy #D_NAME
   414  53b5 b738               -	lda [a6],y
   415  53b7 972c               	sta [a3],y
   416  53b9 c8                 	iny
   417  53ba c8                 	iny
   418  53bb c48e               	cpy df_t
   419  53bd 90f6               	bcc -
   420  53bf 205d56             	jsr df_cnt
   421  53c2 1a                 	inc
   422  53c3 9780               	sta [df_fp],y
   423  53c5 201857             	jsr df_peek
   424  53c8 aa                 	tax
   425  53c9 e634d002e636       	+INC32 a5
   426  53cf 8a                 	txa
   427  53d0 c92c00             	cmp #','
   428  53d3 f0a7               	beq @pl
   429  53d5 c92900             	cmp #')'
   430  53d8 d022               	bne @sn
   431                          @np:
   432  53da a0d201             	ldy #FN_MULTI
   433  53dd a90000             	lda #0
   434  53e0 9780               	sta [df_fp],y
   435  53e2 201857             	jsr df_peek
   436  53e5 c93d00             	cmp #'='
   437  53e8 d01e               	bne @mul
   438  53ea a0d001             	ldy #FN_TYPE
   439  53ed b780               	lda [df_fp],y
   440  53ef c90200             	cmp #2
   441  53f2 f008               	beq @sn
   442  53f4 e634d002e636       	+INC32 a5
   443  53fa 8014               	bra @ex
   444                          @sn:
   445  53fc a900004ce31c       	+ERROR E_SN
   446                          @tm:
   447  5402 a903004ce31c       	+ERROR E_TM
   448                          @mul:
   449  5408 a90100             	lda #1				; the body starts after the DEF statement
   450  540b a0d201             	ldy #FN_MULTI
   451  540e 9780               	sta [df_fp],y
   452                          @ex:
   453  5410 a23400             	ldx #a5
   454  5413 a00c00             	ldy #FN_EXPR
   455  5416 207956             	jsr df_putl
   456                          	; the arguments, worked out where the function is used
   457  5419 a23400             	ldx #a5
   458  541c a00800             	ldy #FN_CALLER
   459  541f 208456             	jsr df_getl
   460  5422 205d56             	jsr df_cnt
   461  5425 d003               	bne +
   462  5427 4caf54             	jmp @go
   463  542a a92800850020c70f   +	+EXPECT '('
   464  5432 a90000             	lda #0
   465                          @al:
   466  5435 48                 	pha				; the argument's number
   467  5436 20f73b             	jsr eval
   468  5439 204a56             	jsr df_setfp2
   469  543c a301               	lda 1,s
   470  543e 206356             	jsr df_ent			; A0 = the parameter
   471  5441 a00400             	ldy #4
   472  5444 b720               	lda [a0],y
   473  5446 29ff00             	and #$00ff
   474  5449 851c               	sta d7
   475  544b 641e               	stz d7+2
   476  544d 20fd36             	jsr vardata			; A1 = the parameter's data
   477  5450 a90000             	lda #0				; (a fresh parameter: nothing to free)
   478  5453 a00600             	ldy #6
   479  5456 9724               -	sta [a1],y
   480  5458 88                 	dey
   481  5459 88                 	dey
   482  545a 10fa               	bpl -
   483  545c a51c               	lda d7
   484  545e c90400             	cmp #K_STR
   485  5461 d029               	bne @an
   486  5463 a08000b738         	+LDD D_VA
   487  5468 c90300             	cmp #T_STR
   488  546b d095               	bne @tm
   489  546d 38                 	sec				; strings are passed as they are
   490  546e a524               	lda a1
   491  5470 e98400             	sbc #D_VA+4
   492  5473 852c               	sta a3
   493  5475 a526               	lda a1+2
   494  5477 e90000             	sbc #0
   495  547a 852e               	sta a3+2
   496  547c a08400             	ldy #D_VA+4
   497  547f b738               -	lda [a6],y
   498  5481 972c               	sta [a3],y
   499  5483 c8                 	iny
   500  5484 c8                 	iny
   501  5485 c08c00             	cpy #D_VA+12
   502  5488 d0f5               	bne -
   503  548a 8003               	bra @ad
   504                          @an:
   505  548c 20fa3a             	jsr assign
   506                          @ad:
   507  548f 204a56             	jsr df_setfp2
   508  5492 68                 	pla
   509  5493 1a                 	inc
   510  5494 a00400             	ldy #FN_CNT
   511  5497 d780               	cmp [df_fp],y
   512  5499 f00c               	beq @ae
   513  549b 48                 	pha
   514  549c a92c00850020c70f   	+EXPECT ','
   515  54a4 68                 	pla
   516  54a5 808e               	bra @al
   517                          @ae:
   518  54a7 a92900850020c70f   	+EXPECT ')'
   519                          @go:
   520  54af 204f56             	jsr df_setfp
   521  54b2 a01407b7388540c8...	+LDD32 D_FNFRAME,t0
   522  54bf a24000             	ldx #t0
   523  54c2 a00000             	ldy #FN_PREV
   524  54c5 207956             	jsr df_putl
   525  54c8 a01407a5809738c8...	+STD32 df_fp,D_FNFRAME
   526  54d5 a23400             	ldx #a5
   527  54d8 a00800             	ldy #FN_CALLER
   528  54db 207956             	jsr df_putl
   529  54de a0d201             	ldy #FN_MULTI
   530  54e1 b780               	lda [df_fp],y
   531  54e3 d01c               	bne @body
   532                          	; one line: the expression
   533  54e5 a23400             	ldx #a5
   534  54e8 a00c00             	ldy #FN_EXPR
   535  54eb 208456             	jsr df_getl
   536  54ee 20f73b             	jsr eval
   537  54f1 201857             	jsr df_peek			; the definition has to end there
   538  54f4 f008               	beq +
   539  54f6 c93a00             	cmp #':'
   540  54f9 f003               	beq +
   541  54fb 82fefe             	brl @sn
   542  54fe 82a700             +	brl @end
   543                          @body:
   544                          	; run the body like a program, until RETURN value or END PROC
   545  5501 a90000             	lda #0
   546  5504 20c956             	jsr df_xfer			; save the caller's state
   547  5507 204c26             	jsr pushframe
   548  550a a90500             	lda #F_CALL
   549  550d a00000             	ldy #FR_TYPE
   550  5510 9720               	sta [a0],y
   551  5512 204f56             	jsr df_setfp
   552  5515 a06007a5809738c8...	+STD32 df_fp,D_CALLFR
   553  5522 a22000             	ldx #D_TMPPTR			; the caller's temporaries stay put
   554  5525 a05807             	ldy #D_TMPBASE
   555  5528 208f56             	jsr df_dd
   556  552b a21c00             	ldx #D_STRTOP			; and so do the strings it can see
   557  552e a05c07             	ldy #D_GCFLOOR
   558  5531 208f56             	jsr df_dd
   559  5534 a24000             	ldx #t0
   560  5537 a0d401             	ldy #FN_LINE
   561  553a 208456             	jsr df_getl
   562  553d a02800a5409738c8...	+STD32 t0,D_CURLIN
   563  554a a23400             	ldx #a5
   564  554d a00c00             	ldy #FN_EXPR
   565  5550 208456             	jsr df_getl
   566  5553 a05800e220a90097...	+CLRDB D_SLIF
   567  555e 203a56             	jsr @run			; comes back at RETURN value / END PROC
   568  5561 204f56             	jsr df_setfp
   569  5564 a90100             	lda #1
   570  5567 20c956             	jsr df_xfer			; and put it back
   571                          	; string parameters given new values in the body own heap blocks: let them go
   572  556a a00400             	ldy #FN_CNT
   573  556d b780               	lda [df_fp],y
   574  556f 850c               	sta d3
   575  5571 18                 	clc
   576  5572 a580               	lda df_fp
   577  5574 691000             	adc #FN_ENT
   578  5577 8520               	sta a0
   579  5579 6422               	stz a0+2
   580                          @fp:
   581  557b c60c               	dec d3
   582  557d 3029               	bmi @end
   583  557f a00400             	ldy #4
   584  5582 b720               	lda [a0],y
   585  5584 29ff00             	and #$00ff
   586  5587 c90400             	cmp #K_STR
   587  558a d012               	bne @fx
   588  558c d40c               	pei (d3)
   589  558e d420               	pei (a0)
   590  5590 20fd36             	jsr vardata
   591  5593 20fe7d             	jsr freestr
   592  5596 68                 	pla
   593  5597 8520               	sta a0
   594  5599 6422               	stz a0+2
   595  559b 68                 	pla
   596  559c 850c               	sta d3
   597                          @fx:
   598  559e 18                 	clc
   599  559f a520               	lda a0
   600  55a1 693800             	adc #FN_ESIZE
   601  55a4 8520               	sta a0
   602  55a6 80d3               	bra @fp
   603                          @end:
   604  55a8 204f56             	jsr df_setfp
   605  55ab a24000             	ldx #t0
   606  55ae a00000             	ldy #FN_PREV
   607  55b1 208456             	jsr df_getl
   608  55b4 a01407a5409738c8...	+STD32 t0,D_FNFRAME
   609  55c1 a23400             	ldx #a5
   610  55c4 a00800             	ldy #FN_CALLER
   611  55c7 208456             	jsr df_getl
   612  55ca a00600             	ldy #FN_KIND
   613  55cd b780               	lda [df_fp],y
   614  55cf 851c               	sta d7
   615  55d1 641e               	stz d7+2
   616  55d3 a0d001             	ldy #FN_TYPE
   617  55d6 b780               	lda [df_fp],y
   618  55d8 8514               	sta d5
   619  55da 6416               	stz d5+2
   620  55dc 3b                 	tsc				; drop the frame
   621  55dd 18                 	clc
   622  55de 698802             	adc #FN_XSIZE
   623  55e1 1b                 	tcs
   624  55e2 a514               	lda d5
   625  55e4 c90200             	cmp #2
   626  55e7 f04a               	beq @rts			; a PROC gives nothing back
   627                          	; the result as the function's type
   628  55e9 a08000b738         	+LDD D_VA
   629  55ee a61c               	ldx d7
   630  55f0 e00400             	cpx #K_STR
   631  55f3 d006               	bne @rn
   632  55f5 c90300             	cmp #T_STR
   633  55f8 d03a               	bne @tm2
   634  55fa 60                 	rts
   635                          @rn:
   636  55fb c90300             	cmp #T_STR
   637  55fe f034               	beq @tm2
   638  5600 18a5386980008520...	+LEAD D_VA,a0
   639  560f a51c               	lda d7
   640  5611 c90300             	cmp #K_FLT
   641  5614 d003               	bne +
   642  5616 4c4f75             	jmp toflt
   643  5619 d41c               +	pei (d7)
   644  561b 20f774             	jsr toint
   645  561e 68                 	pla
   646  561f c90100             	cmp #K_INT
   647  5622 d00f               	bne @rts
   648  5624 a90000             	lda #0				; 32 bits
   649  5627 a606               	ldx d1+2
   650  5629 1001               	bpl +
   651  562b 3a                 	dec
   652  562c 8500               +	sta d0
   653  562e 8502               	sta d0+2
   654  5630 4cc480             	jmp setint
   655                          @rts:
   656  5633 60                 	rts
   657                          @tm2:
   658  5634 a903004ce31c       	+ERROR E_TM
   659                          @run:
   660  563a 3b                 	tsc				; each statement in the body starts from here
   661  563b a05407             	ldy #D_STMTSP
   662  563e 9738               	sta [a6],y
   663  5640 c8                 	iny
   664  5641 c8                 	iny
   665  5642 a90000             	lda #0
   666  5645 9738               	sta [a6],y
   667  5647 4c1f1a             	jmp newstmt
   668                          
   669                          ; df_fp = the frame of the call being set up: called from ucall with nothing else on the
   670                          ; stack (df_setfp), or with one word on it (df_setfp2)
   671                          df_setfp2:
   672  564a a90500             	lda #5
   673  564d 8003               	bra +
   674                          df_setfp:
   675  564f a90300             	lda #3
   676  5652 8580               +	sta df_fp
   677  5654 3b                 	tsc
   678  5655 18                 	clc
   679  5656 6580               	adc df_fp
   680  5658 8580               	sta df_fp
   681  565a 6482               	stz df_fp+2
   682  565c 60                 	rts
   683                          
   684                          ; A = FN_CNT of the frame at df_fp (Z set if 0; Y = FN_CNT)
   685                          df_cnt:
   686  565d a00400             	ldy #FN_CNT
   687  5660 b780               	lda [df_fp],y
   688  5662 60                 	rts
   689                          
   690                          ; A = a parameter's number -> A0 = its entry in the frame at df_fp
   691                          df_ent:
   692  5663 0a                 	asl
   693  5664 0a                 	asl
   694  5665 0a                 	asl
   695  5666 858e               	sta df_t			; * 8
   696  5668 0a                 	asl
   697  5669 0a                 	asl
   698  566a 0a                 	asl				; * 64
   699  566b 38                 	sec
   700  566c e58e               	sbc df_t			; * 56
   701  566e 18                 	clc
   702  566f 691000             	adc #FN_ENT
   703  5672 6580               	adc df_fp
   704  5674 8520               	sta a0
   705  5676 6422               	stz a0+2
   706  5678 60                 	rts
   707                          
   708                          ; the long at frame offset Y = the direct page long at X / the other way round
   709                          df_putl:
   710  5679 b500               	lda 0,x
   711  567b 9780               	sta [df_fp],y
   712  567d c8                 	iny
   713  567e c8                 	iny
   714  567f b502               	lda 2,x
   715  5681 9780               	sta [df_fp],y
   716  5683 60                 	rts
   717                          df_getl:
   718  5684 b780               	lda [df_fp],y
   719  5686 9500               	sta 0,x
   720  5688 c8                 	iny
   721  5689 c8                 	iny
   722  568a b780               	lda [df_fp],y
   723  568c 9502               	sta 2,x
   724  568e 60                 	rts
   725                          
   726                          ; the long at D_x(A6) (X = x) to D_y(A6) (Y = y)
   727                          df_dd:
   728  568f 848e               	sty df_t
   729  5691 9b                 	txy
   730  5692 b738               	lda [a6],y
   731  5694 aa                 	tax
   732  5695 c8                 	iny
   733  5696 c8                 	iny
   734  5697 b738               	lda [a6],y
   735  5699 a48e               	ldy df_t
   736  569b c8                 	iny
   737  569c c8                 	iny
   738  569d 9738               	sta [a6],y
   739  569f 88                 	dey
   740  56a0 88                 	dey
   741  56a1 8a                 	txa
   742  56a2 9738               	sta [a6],y
   743  56a4 60                 	rts
   744                          
   745                          ; what a multi-line call saves: D_xxx offset, frame offset, bytes
   746                          df_xtab:
   747  56a5 2800d8010800       	!word D_CURLIN, FN_SCURL, 8	; D_CURLIN, D_STMT
   748  56ab 5407e0011000       	!word D_STMTSP, FN_SSP, 16	; D_STMTSP, D_TMPBASE, D_GCFLOOR, D_CALLFR
   749  56b1 5800f0010100       	!word D_SLIF, FN_SSLIF, 1
   750  56b7 4800f4013800       	!word 72, FN_SAVE1, 56
   751  56bd c0002c023000       	!word D_SWVAL, FN_SAVE2, 48
   752  56c3 18075c022c00       	!word D_UFMT, FN_SAVE3, 44
   753                          df_xend:
   754                          
   755                          ; A = 0: copy the caller's state (df_xtab) into the frame at df_fp; A <> 0: put it back
   756                          df_xfer:
   757  56c9 858c               	sta df_dir
   758  56cb a20000             	ldx #0
   759                          @e:
   760  56ce 18                 	clc
   761  56cf a538               	lda a6
   762  56d1 7da556             	adc df_xtab,x
   763  56d4 8584               	sta df_src
   764  56d6 a53a               	lda a6+2
   765  56d8 690000             	adc #0
   766  56db 8586               	sta df_src+2
   767  56dd 18                 	clc
   768  56de a580               	lda df_fp
   769  56e0 7da756             	adc df_xtab+2,x
   770  56e3 8588               	sta df_dst
   771  56e5 648a               	stz df_dst+2
   772  56e7 a58c               	lda df_dir
   773  56e9 f010               	beq @c
   774  56eb a584               	lda df_src			; the other way round
   775  56ed a488               	ldy df_dst
   776  56ef 8588               	sta df_dst
   777  56f1 8484               	sty df_src
   778  56f3 a586               	lda df_src+2
   779  56f5 a48a               	ldy df_dst+2
   780  56f7 858a               	sta df_dst+2
   781  56f9 8486               	sty df_src+2
   782                          @c:
   783  56fb bca956             	ldy df_xtab+4,x
   784  56fe e220               	+A8
   785  5700 88                 -	dey
   786  5701 b784               	lda [df_src],y
   787  5703 9788               	sta [df_dst],y
   788  5705 c00000             	cpy #0
   789  5708 d0f6               	bne -
   790  570a c220               	+A16
   791  570c 8a                 	txa
   792  570d 18                 	clc
   793  570e 690600             	adc #6
   794  5711 aa                 	tax
   795  5712 e02400             	cpx #df_xend-df_xtab
   796  5715 d0b7               	bne @e
   797  5717 60                 	rts
   798                          
   799                          ; peek, with A = the character (high byte 0, Z set if it's 0)
   800                          df_peek:
   801  5718 20b60f             	jsr peek
   802  571b a500               	lda d0
   803  571d 29ff00             	and #$00ff
   804  5720 60                 	rts
   805                          
   806                          ; peeka0, the same way
   807                          df_pk0:
   808  5721 20b610             	jsr peeka0
   809  5724 a500               	lda d0
   810  5726 29ff00             	and #$00ff
   811  5729 60                 	rts
   812                          
   813                          ; ---------------------------------------------------------------- SWAP, MID$ =
   814                          
   815                          ; SWAP var, var (the same type)
   816                          st_swap:
   817  572a 205f39             	jsr target
   818  572d d426d424           	+PUSH32 a1
   819  5731 d41c               	pei (d7)
   820  5733 a92c00850020c70f   	+EXPECT ','
   821  573b 205f39             	jsr target
   822  573e 68                 	pla
   823  573f 8518               	sta d6
   824  5741 68852868852a       	+POP32 a2
   825  5747 a518               	lda d6
   826  5749 c51c               	cmp d7
   827  574b d07c               	bne @tm
   828  574d a61c               	ldx d7
   829  574f bd1d37             	lda ksize,x
   830  5752 29ff00             	and #$00ff
   831  5755 aa                 	tax
   832  5756 a00000             	ldy #0
   833                          @s:
   834  5759 b724               	lda [a1],y
   835  575b 48                 	pha
   836  575c b728               	lda [a2],y
   837  575e 9724               	sta [a1],y
   838  5760 68                 	pla
   839  5761 9728               	sta [a2],y
   840  5763 c8                 	iny
   841  5764 c8                 	iny
   842  5765 ca                 	dex
   843  5766 ca                 	dex
   844  5767 d0f0               	bne @s
   845  5769 a51c               	lda d7
   846  576b c90400             	cmp #K_STR
   847  576e d058               	bne @r
   848                          	; the heap blocks know who owns them
   849  5770 a5248520a5268522   	+MOV32 a1,a0
   850  5778 a528852ca52a852e   	+MOV32 a2,a3
   851  5780 209357             	jsr @own
   852  5783 a5288520a52a8522   	+MOV32 a2,a0
   853  578b a524852ca526852e   	+MOV32 a1,a3
   854                          @own:					; A0 now holds what A3 had
   855  5793 a720               	lda [a0]
   856  5795 8530               	sta a4
   857  5797 a00200             	ldy #2
   858  579a b720               	lda [a0],y
   859  579c 8532               	sta a4+2
   860  579e 0530               	ora a4
   861  57a0 f026               	beq @r
   862  57a2 38a530e908008530...	+SUBI32 8,a4
   863  57b1 a730               	lda [a4]
   864  57b3 c52c               	cmp a3
   865  57b5 d011               	bne @r
   866  57b7 a00200             	ldy #2
   867  57ba b730               	lda [a4],y
   868  57bc c52e               	cmp a3+2
   869  57be d008               	bne @r
   870  57c0 a520               	lda a0
   871  57c2 8730               	sta [a4]
   872  57c4 a522               	lda a0+2
   873  57c6 9730               	sta [a4],y
   874                          @r:
   875  57c8 60                 	rts
   876                          @tm:
   877  57c9 a903004ce31c       	+ERROR E_TM
   878                          
   879                          ; evalint, which has to fit in 32 bits (D0 = 0) -> D1
   880                          df_eint:
   881  57cf 202d80             	jsr evalint
   882  57d2 a5000502           	+TST32 d0
   883  57d6 d001               	bne df_fc
   884  57d8 60                 	rts
   885                          df_fc:
   886  57d9 a906004ce31c       	+ERROR E_FC
   887                          
   888                          ; MID$(var$, start [, n]) = string: replace characters (the length doesn't change)
   889                          st_midset:
   890  57df a92800850020c70f   	+EXPECT '('
   891  57e7 205f39             	jsr target
   892  57ea a51c               	lda d7
   893  57ec c90400             	cmp #K_STR
   894  57ef f006               	beq +
   895  57f1 a903004ce31c       	+ERROR E_TM
   896  57f7 d426d424           +	+PUSH32 a1
   897  57fb a92c00850020c70f   	+EXPECT ','
   898  5803 20cf57             	jsr df_eint
   899  5806 a5040506           	+TST32 d1
   900  580a f0cd               	beq df_fc
   901  580c d406d404           	+PUSH32 d1
   902  5810 a9ffff8504a90000...	+LDI32 65535,d1
   903  581a 201857             	jsr df_peek
   904  581d c92c00             	cmp #','
   905  5820 d009               	bne @nn
   906  5822 e634d002e636       	+INC32 a5
   907  5828 20cf57             	jsr df_eint
   908                          @nn:
   909  582b d406d404           	+PUSH32 d1
   910  582f a92900850020c70f   	+EXPECT ')'
   911  5837 a93d00850020c70f   	+EXPECT '='
   912  583f 201c80             	jsr evalstr
   913  5842 68850868850a       	+POP32 d2			; n
   914  5848 688504688506       	+POP32 d1			; start
   915  584e 688524688526       	+POP32 a1			; the variable
   916  5854 a00400             	ldy #4				; its length
   917  5857 b724               	lda [a1],y
   918  5859 850c               	sta d3
   919  585b c8                 	iny
   920  585c c8                 	iny
   921  585d b724               	lda [a1],y
   922  585f 850e               	sta d3+2
   923  5861 a50ec506d004a50c...	+CMP32 d1,d3
   924  586b b003               	bcs +
   925  586d 4cd957             	jmp df_fc
   926  5870 38a50ce504850ca5...+	+SUB32 d1,d3
   927  587d e60cd002e60e       	+INC32 d3			; room from start to the end
   928  5883 a08800b7388500c8...	+LDD32 D_VA+8,d0
   929  5890 a502c50ad004a500...	+CMP32 d2,d0
   930  589a 9008               	bcc +
   931  589c a5088500a50a8502   	+MOV32 d2,d0
   932  58a4 a502c50ed004a500...+	+CMP32 d3,d0
   933  58ae 9008               	bcc +
   934  58b0 a50c8500a50e8502   	+MOV32 d3,d0
   935  58b8 a724               +	lda [a1]
   936  58ba 18                 	clc
   937  58bb 6504               	adc d1
   938  58bd aa                 	tax
   939  58be a00200             	ldy #2
   940  58c1 b724               	lda [a1],y
   941  58c3 6506               	adc d1+2
   942  58c5 8526               	sta a1+2
   943  58c7 8624               	stx a1
   944  58c9 a524d002c626c624   	+DEC32 a1
   945  58d1 a08400b7388520c8...	+LDD32 D_VA+4,a0
   946  58de 4ce158             	jmp movebytes
   947                          
   948                          ; copy D0 bytes from A0 to A1, the right way round if they overlap
   949                          movebytes:
   950  58e1 a5000502           	+TST32 d0
   951  58e5 f06d               	beq @r
   952  58e7 a526c522d004a524...	+CMP32 a0,a1
   953  58f1 b003               	bcs +
   954  58f3 4cb97b             	jmp copyb
   955  58f6 f05c               +	beq @r
   956  58f8 18a52065008520a5...	+ADD32 d0,a0
   957  5905 18a52465008524a5...	+ADD32 d0,a1
   958                          @c:					; backwards, up to 32K at a time
   959  5912 a500               	lda d0
   960  5914 a602               	ldx d0+2
   961  5916 f003               	beq +
   962  5918 a90080             	lda #$8000
   963  591b 8590               +	sta df_n
   964  591d 38                 	sec
   965  591e a520               	lda a0
   966  5920 e590               	sbc df_n
   967  5922 8520               	sta a0
   968  5924 b002               	bcs +
   969  5926 c622               	dec a0+2
   970  5928 38                 +	sec
   971  5929 a524               	lda a1
   972  592b e590               	sbc df_n
   973  592d 8524               	sta a1
   974  592f b002               	bcs +
   975  5931 c626               	dec a1+2
   976  5933 38                 +	sec
   977  5934 a500               	lda d0
   978  5936 e590               	sbc df_n
   979  5938 8500               	sta d0
   980  593a b002               	bcs +
   981  593c c602               	dec d0+2
   982  593e a490               +	ldy df_n
   983  5940 e220               	+A8
   984  5942 88                 -	dey
   985  5943 b720               	lda [a0],y
   986  5945 9724               	sta [a1],y
   987  5947 c00000             	cpy #0
   988  594a d0f6               	bne -
   989  594c c220               	+A16
   990  594e a5000502           	+TST32 d0
   991  5952 d0be               	bne @c
   992                          @r:
   993  5954 60                 	rts
   994                          
   995                          ; ELSEIF reached by running: the end of a THEN part, go past ENDIF
   996                          st_elseif:
   997  5955 a90100             	lda #1
   998  5958 8518               	sta d6
   999  595a 641a               	stz d6+2
  1000  595c 4c3228             	jmp skipblock
  1001                          
  1002                          ; ---------------------------------------------------------------- ON ERROR, RESUME, ERROR
  1003                          
  1004                          ; ON ERROR GOTO line (0 = off)
  1005                          st_onerror:
  1006  595f e634d002e636       	+INC32 a5
  1007  5965 201857             	jsr df_peek
  1008  5968 c98800             	cmp #TK_GOTO
  1009  596b d04a               	bne @sn
  1010  596d e634d002e636       	+INC32 a5
  1011  5973 20fd05             	jsr jumpline
  1012  5976 a5000502           	+TST32 d0
  1013  597a f01a               	beq @off
  1014  597c a00807a5009738c8...	+STD32 d0,D_ONERR
  1015  5989 a9ff00             	lda #$ff
  1016  598c a02e07e2209738c2...	+STDB D_ONERRF
  1017  5995 60                 	rts
  1018                          @off:
  1019  5996 a02e07e220a90097...	+CLRDB D_ONERRF
  1020  59a1 a02f07b73829ff00   	+LDDB D_INERR
  1021  59a9 f00b               	beq @r
  1022                          	; inside the handler: stop with the error after all
  1023  59ab 20bd59             	jsr df_rsm
  1024  59ae a02c07b738         	+LDD D_ERRCODE
  1025  59b3 4ce31c             	jmp error
  1026                          @r:
  1027  59b6 60                 	rts
  1028                          @sn:
  1029  59b7 a900004ce31c       	+ERROR E_SN
  1030                          
  1031                          ; leave the handler: back in the line of the error -> A0 = its statement
  1032                          df_rsm:
  1033  59bd a02f07e220a90097...	+CLRDB D_INERR
  1034  59c8 a20c07             	ldx #D_ERRLIN
  1035  59cb a02800             	ldy #D_CURLIN
  1036  59ce 208f56             	jsr df_dd
  1037  59d1 a01007b7388520c8...	+LDD32 D_ERRSTMT,a0
  1038  59de 60                 	rts
  1039                          
  1040                          ; RESUME [0 | NEXT | line]
  1041                          st_resume:
  1042  59df a02f07b73829ff00   	+LDDB D_INERR
  1043  59e7 f04c               	beq @rw
  1044  59e9 201857             	jsr df_peek
  1045  59ec f026               	beq @same
  1046  59ee c93a00             	cmp #':'
  1047  59f1 f021               	beq @same
  1048  59f3 c9a200             	cmp #TK_ELSE
  1049  59f6 f01c               	beq @same
  1050  59f8 c98200             	cmp #TK_NEXT
  1051  59fb f01c               	beq @next
  1052  59fd 20fd05             	jsr jumpline
  1053  5a00 a5000502           	+TST32 d0
  1054  5a04 f00e               	beq @same
  1055  5a06 a02f07e220a90097...	+CLRDB D_INERR
  1056  5a11 4cce1c             	jmp goline
  1057                          @same:
  1058  5a14 20bd59             	jsr df_rsm
  1059  5a17 8006               	bra @go
  1060                          @next:
  1061  5a19 20bd59             	jsr df_rsm
  1062  5a1c 202710             	jsr skipstmt
  1063                          @go:
  1064  5a1f a5208534a5228536   	+MOV32 a0,a5
  1065  5a27 a05800e220a90097...	+CLRDB D_SLIF
  1066  5a32 4c1f1a             	jmp newstmt
  1067                          @rw:
  1068  5a35 a916004ce31c       	+ERROR E_RW
  1069                          
  1070                          ; ERROR n: cause error n (1-255)
  1071                          st_error:
  1072  5a3b 20cf57             	jsr df_eint
  1073  5a3e a506               	lda d1+2
  1074  5a40 d030               	bne @fc
  1075  5a42 a504               	lda d1
  1076  5a44 f02c               	beq @fc
  1077  5a46 c90001             	cmp #256
  1078  5a49 b027               	bcs @fc
  1079  5a4b a20000             	ldx #0
  1080                          @l:
  1081  5a4e bd6a21             	lda gwnum,x
  1082  5a51 29ff00             	and #$00ff
  1083  5a54 c504               	cmp d1
  1084  5a56 f016               	beq @e
  1085  5a58 e8                 	inx
  1086  5a59 e02d00             	cpx #E_LAST+1
  1087  5a5c 90f0               	bcc @l
  1088  5a5e a02407a5049738c8...	+STD32 d1,D_ERRNUM
  1089  5a6b a21700             	ldx #E_UP
  1090                          @e:
  1091  5a6e 8a                 	txa
  1092  5a6f 4ce31c             	jmp error
  1093                          @fc:
  1094  5a72 4cd957             	jmp df_fc
  1095                          
  1096                          fn_err:
  1097  5a75 a02407             	ldy #D_ERRNUM
  1098  5a78 8003               	bra +
  1099                          fn_erl:
  1100  5a7a a02807             	ldy #D_ERRLINE
  1101  5a7d b738               +	lda [a6],y
  1102  5a7f 8504               	sta d1
  1103  5a81 c8                 	iny
  1104  5a82 c8                 	iny
  1105  5a83 b738               	lda [a6],y
  1106  5a85 8506               	sta d1+2
  1107  5a87 64006402           	+CLR32 d0
  1108  5a8b 4cc480             	jmp setint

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
    24  5a8e e634d002e636       	+INC32 a5
    25  5a94 a0f807b73829ff00   	+LDDB D_FOUT			; (as evalp)
    26  5a9c 48                 	pha
    27  5a9d a0f807e220a90097...	+CLRDB D_FOUT
    28  5aa8 201c80             	jsr evalstr
    29  5aab 68                 	pla
    30  5aac a0f807e2209738c2...	+STDB D_FOUT
    31  5ab5 a08400b7388540c8...	+LDD32 D_VA+4, t0
    32  5ac2 a01807a5409738c8...	+STD32 t0, D_UFMT
    33  5acf a08800b7388540c8...	+LDD32 D_VA+8, t0
    34  5adc a01c07a5409738c8...	+STD32 t0, D_UFLEN
    35  5ae9 a5400542           	+TST32 t0
    36  5aed d006               	bne +
    37  5aef a906004ce31c       	+ERROR E_FC
    38  5af5 a02007a900009738...+	+CLRD32 D_UPOS
    39  5b01 a03007e220a90097...	+CLRDB D_UNL
    40  5b0c 20ad5b             	jsr us_peek
    41  5b0f c93b00             	cmp #';'
    42  5b12 f00b               	beq @s
    43  5b14 c92c00             	cmp #','
    44  5b17 f006               	beq @s
    45  5b19 a900004ce31c       	+ERROR E_SN
    46                          @s:
    47  5b1f e634d002e636       	+INC32 a5
    48                          @item:
    49  5b25 20ad5b             	jsr us_peek
    50  5b28 f06a               	beq @fin
    51  5b2a c93a00             	cmp #':'
    52  5b2d f065               	beq @fin
    53  5b2f c9a200             	cmp #TK_ELSE
    54  5b32 f060               	beq @fin
    55  5b34 a90100             	lda #1				; print up to the next field, going round if need be
    56  5b37 8500               	sta d0
    57  5b39 20bf5b             	jsr ufield
    58  5b3c 20862f             	jsr evalp
    59  5b3f a03107b73829ff00   	+LDDB D_UTYPE
    60  5b47 c90100             	cmp #1
    61  5b4a f00f               	beq @num
    62  5b4c a08000b738         	+LDD D_VA
    63  5b51 c90300             	cmp #T_STR
    64  5b54 d051               	bne @tm
    65  5b56 20225e             	jsr ustr
    66  5b59 800d               	bra @sep
    67                          @num:
    68  5b5b a08000b738         	+LDD D_VA
    69  5b60 c90300             	cmp #T_STR
    70  5b63 f042               	beq @tm
    71  5b65 20a05e             	jsr unum
    72                          @sep:
    73  5b68 a03007e220a90097...	+CLRDB D_UNL
    74  5b73 20ad5b             	jsr us_peek
    75  5b76 c93b00             	cmp #';'
    76  5b79 f005               	beq @more
    77  5b7b c92c00             	cmp #','
    78  5b7e d014               	bne @fin
    79                          @more:
    80  5b80 e634d002e636       	+INC32 a5
    81  5b86 a9ff00             	lda #$ff
    82  5b89 a03007e2209738c2...	+STDB D_UNL
    83  5b92 8091               	bra @item
    84                          @fin:
    85  5b94 6400               	stz d0				; the text after the last field
    86  5b96 20bf5b             	jsr ufield
    87  5b99 a03007b73829ff00   	+LDDB D_UNL
    88  5ba1 d003               	bne @r
    89  5ba3 20fc0d             	jsr crlf
    90                          @r:
    91  5ba6 60                 	rts
    92                          @tm:
    93  5ba7 a903004ce31c       	+ERROR E_TM
    94                          
    95                          ; peek, then A = the character (high byte 0), Z set at the end of the line
    96                          us_peek:
    97  5bad 20b60f             	jsr peek
    98  5bb0 a500               	lda d0
    99  5bb2 29ff00             	and #$00ff
   100  5bb5 60                 	rts
   101                          
   102                          ; D_UPOS = D_UPOS + 1 -> A (the format is at most 65535 bytes: the high word stays 0)
   103                          us_incpos:
   104  5bb6 a02007             	ldy #D_UPOS
   105  5bb9 b738               	lda [a6],y
   106  5bbb 1a                 	inc
   107  5bbc 9738               	sta [a6],y
   108  5bbe 60                 	rts
   109                          
   110                          ; print the format's text from D_UPOS up to the next field and read that field into D_U...
   111                          ; D0 = 1: go round to the start at the end (there must be a field somewhere); 0: stop at
   112                          ; the end
   113                          ufield:
   114  5bbf a500               	lda d0
   115  5bc1 8510               	sta d4
   116  5bc3 6414               	stz d5				; went round already
   117  5bc5 a01807b7388528c8...	+LDD32 D_UFMT, a2
   118                          @l:
   119  5bd2 a02007b738         	+LDD D_UPOS
   120  5bd7 850c               	sta d3
   121  5bd9 a01c07             	ldy #D_UFLEN
   122  5bdc d738               	cmp [a6],y
   123  5bde 9018               	bcc @c
   124  5be0 a510               	lda d4
   125  5be2 f052               	beq @none
   126  5be4 a514               	lda d5
   127  5be6 d05a               	bne @fc
   128  5be8 e614               	inc d5
   129  5bea a02007a900009738...	+CLRD32 D_UPOS
   130  5bf6 80da               	bra @l
   131                          @c:
   132  5bf8 18                 	clc				; A0 = the format + D_UPOS
   133  5bf9 a528               	lda a2
   134  5bfb 650c               	adc d3
   135  5bfd 8520               	sta a0
   136  5bff a52a               	lda a2+2
   137  5c01 690000             	adc #0
   138  5c04 8522               	sta a0+2
   139  5c06 205e5c             	jsr ustart			; a field here?
   140  5c09 a03107b73829ff00   	+LDDB D_UTYPE
   141  5c11 d02e               	bne @r
   142  5c13 a72029ff00         	+GETC a0
   143  5c18 c95f00             	cmp #'_'			; _ prints the next character as it is
   144  5c1b d00f               	bne @p
   145  5c1d 20b65b             	jsr us_incpos
   146  5c20 a01c07             	ldy #D_UFLEN
   147  5c23 d738               	cmp [a6],y
   148  5c25 b0ab               	bcs @l
   149  5c27 a00100             	ldy #1
   150  5c2a b720               	lda [a0],y
   151                          @p:
   152  5c2c 8500               	sta d0
   153  5c2e 205f0d             	jsr putc
   154  5c31 20b65b             	jsr us_incpos
   155  5c34 809c               	bra @l
   156                          @none:
   157  5c36 a03107e220a90097...	+CLRDB D_UTYPE
   158                          @r:
   159  5c41 60                 	rts
   160                          @fc:
   161  5c42 a906004ce31c       	+ERROR E_FC
   162                          
   163                          ; D_UTYPE = A, D_UPOS = D_UPOS + Y
   164                          us_settype:
   165  5c48 8482               	sty us_tmp
   166  5c4a a03107e2209738c2...	+STDB D_UTYPE
   167  5c53 a02007             	ldy #D_UPOS
   168  5c56 b738               	lda [a6],y
   169  5c58 18                 	clc
   170  5c59 6582               	adc us_tmp
   171  5c5b 9738               	sta [a6],y
   172  5c5d 60                 	rts
   173                          
   174                          ; is there a field at A0 (position D_UPOS)? sets D_UTYPE (0 = no) and moves D_UPOS past it
   175                          ; (Y below is the 68000's A3 - A0, us_rem is A1 - A0)
   176                          ustart:
   177  5c5e a03107e220a90097...	+CLRDB D_UTYPE
   178  5c69 a01c07             	ldy #D_UFLEN
   179  5c6c b738               	lda [a6],y
   180  5c6e a02007             	ldy #D_UPOS
   181  5c71 38                 	sec
   182  5c72 f738               	sbc [a6],y
   183  5c74 8580               	sta us_rem
   184  5c76 a72029ff00         	+GETC a0
   185  5c7b c92100             	cmp #'!'
   186  5c7e d005               	bne @bs
   187  5c80 a90200             	lda #2
   188  5c83 8008               	bra @one
   189                          @bs:
   190  5c85 c92600             	cmp #'&'
   191  5c88 d008               	bne @bk
   192  5c8a a90400             	lda #4
   193                          @one:
   194  5c8d a00100             	ldy #1
   195  5c90 80b6               	bra us_settype
   196                          @bk:
   197  5c92 c95c00             	cmp #92				; backslash
   198  5c95 d023               	bne @n
   199  5c97 a00100             	ldy #1
   200                          @bl:
   201  5c9a 20c55d             	jsr us_chr
   202  5c9d b01a               	bcs @no				; no closing \: just text
   203  5c9f c92000             	cmp #' '
   204  5ca2 d003               	bne @be
   205  5ca4 c8                 	iny
   206  5ca5 80f3               	bra @bl
   207                          @be:
   208  5ca7 c95c00             	cmp #92
   209  5caa d00d               	bne @no
   210  5cac c8                 	iny
   211  5cad 98                 	tya
   212  5cae a040079738         	+STD D_UWID
   213  5cb3 a8                 	tay
   214  5cb4 a90300             	lda #3
   215  5cb7 808f               	bra us_settype
   216                          @no:
   217  5cb9 60                 	rts
   218                          @n:
   219                          	; a number field? + # . $$ ** **$
   220  5cba a20c00             	ldx #12
   221  5cbd 7484               -	stz us_f,x			; UBEF UDIG UDEC UPT UCOMMA UPLUS UTRAIL USTAR UDOLLAR UEXP
   222  5cbf ca                 	dex
   223  5cc0 ca                 	dex
   224  5cc1 10fa               	bpl -
   225  5cc3 a00000             	ldy #0
   226  5cc6 c92b00             	cmp #'+'
   227  5cc9 d00e               	bne @st
   228                          	; + only starts a field if # or . (then #) or $$ or ** follows
   229  5ccb c8                 	iny
   230  5ccc 20d95d             	jsr us_numahead
   231  5ccf b0e8               	bcs @no
   232  5cd1 a28c00             	ldx #us_plus
   233  5cd4 20cf5d             	jsr us_setff
   234  5cd7 e684               	inc us_bef
   235                          @st:
   236  5cd9 20125e             	jsr us_is2star
   237  5cdc d018               	bne @dl
   238  5cde a28e00             	ldx #us_star
   239  5ce1 20cf5d             	jsr us_setff
   240  5ce4 e684               	inc us_bef
   241  5ce6 e684               	inc us_bef
   242  5ce8 c8                 	iny
   243  5ce9 c8                 	iny
   244  5cea 20c55d             	jsr us_chr
   245  5ced b02c               	bcs @digs
   246  5cef c92400             	cmp #'$'
   247  5cf2 d027               	bne @digs
   248  5cf4 8015               	bra @dol1
   249                          @dl:
   250  5cf6 20c55d             	jsr us_chr
   251  5cf9 c92400             	cmp #'$'
   252  5cfc d018               	bne @digs0
   253  5cfe c8                 	iny
   254  5cff 20c55d             	jsr us_chr
   255  5d02 b0b5               	bcs @no
   256  5d04 c92400             	cmp #'$'
   257  5d07 d0b0               	bne @no
   258  5d09 e684               	inc us_bef
   259                          @dol1:
   260  5d0b a28f00             	ldx #us_dollar
   261  5d0e 20cf5d             	jsr us_setff
   262  5d11 e684               	inc us_bef
   263  5d13 c8                 	iny
   264  5d14 8005               	bra @digs
   265                          @digs0:
   266                          	; it has to start with # or .#
   267  5d16 20d95d             	jsr us_numahead
   268  5d19 b09e               	bcs @no
   269                          @digs:
   270  5d1b 20c55d             	jsr us_chr
   271  5d1e 9003               	bcc +
   272  5d20 828700             	brl @end
   273  5d23 c92300             +	cmp #'#'
   274  5d26 d007               	bne @cm
   275  5d28 e684               	inc us_bef
   276  5d2a e686               	inc us_dig
   277  5d2c c8                 	iny
   278  5d2d 80ec               	bra @digs
   279                          @cm:
   280  5d2f c92c00             	cmp #','
   281  5d32 d00f               	bne @pt
   282  5d34 a584               	lda us_bef			; a comma only counts inside the digits
   283  5d36 f072               	beq @end
   284  5d38 a28b00             	ldx #us_comma
   285  5d3b 20cf5d             	jsr us_setff
   286  5d3e e684               	inc us_bef
   287  5d40 c8                 	iny
   288  5d41 80d8               	bra @digs
   289                          @pt:
   290  5d43 c92e00             	cmp #'.'
   291  5d46 d016               	bne @ex
   292  5d48 a28a00             	ldx #us_pt
   293  5d4b 20cf5d             	jsr us_setff
   294  5d4e c8                 	iny
   295                          @dd:
   296  5d4f 20c55d             	jsr us_chr
   297  5d52 b056               	bcs @end
   298  5d54 c92300             	cmp #'#'
   299  5d57 d005               	bne @ex
   300  5d59 e688               	inc us_dec
   301  5d5b c8                 	iny
   302  5d5c 80f1               	bra @dd
   303                          @ex:
   304                          	; ^^^^
   305  5d5e 98                 	tya
   306  5d5f 18                 	clc
   307  5d60 690400             	adc #4
   308  5d63 c580               	cmp us_rem
   309  5d65 f002               	beq +
   310  5d67 b01c               	bcs @tr
   311  5d69 bb                 +	tyx
   312  5d6a b720               	lda [a0],y
   313  5d6c c95e5e             	cmp #'^'+'^'*256
   314  5d6f d013               	bne @tr0
   315  5d71 c8                 	iny
   316  5d72 c8                 	iny
   317  5d73 b720               	lda [a0],y
   318  5d75 c95e5e             	cmp #'^'+'^'*256
   319  5d78 d00a               	bne @tr0
   320  5d7a a29000             	ldx #us_exp
   321  5d7d 20cf5d             	jsr us_setff
   322  5d80 c8                 	iny
   323  5d81 c8                 	iny
   324  5d82 8001               	bra @tr
   325                          @tr0:
   326  5d84 9b                 	txy
   327                          @tr:
   328  5d85 20c55d             	jsr us_chr
   329  5d88 b020               	bcs @end
   330  5d8a c92d00             	cmp #'-'
   331  5d8d d005               	bne @tp
   332  5d8f a90100             	lda #1
   333  5d92 800f               	bra @tset
   334                          @tp:
   335  5d94 c92b00             	cmp #'+'
   336  5d97 d011               	bne @end
   337  5d99 a58c               	lda us_plus
   338  5d9b 29ff00             	and #$00ff
   339  5d9e d00a               	bne @end
   340  5da0 a90200             	lda #2
   341                          @tset:
   342  5da3 a28d00             	ldx #us_trail
   343  5da6 20d25d             	jsr us_setb
   344  5da9 c8                 	iny
   345                          @end:
   346  5daa a20000             	ldx #0				; the field's description to D_UBEF..D_UEXP
   347  5dad 5a                 	phy
   348  5dae a03207             	ldy #D_UBEF
   349  5db1 b584               -	lda us_f,x
   350  5db3 9738               	sta [a6],y
   351  5db5 e8                 	inx
   352  5db6 e8                 	inx
   353  5db7 c8                 	iny
   354  5db8 c8                 	iny
   355  5db9 e00e00             	cpx #14
   356  5dbc d0f3               	bne -
   357  5dbe 7a                 	ply
   358  5dbf a90100             	lda #1
   359  5dc2 4c485c             	jmp us_settype
   360                          
   361                          ; the format byte at A0+Y -> A (carry clear), or carry set at the end of the format
   362                          us_chr:
   363  5dc5 c480               	cpy us_rem
   364  5dc7 b005               	bcs +
   365  5dc9 b720               	lda [a0],y
   366  5dcb 29ff00             	and #$00ff
   367  5dce 60                 +	rts
   368                          
   369                          ; the byte at direct page X = $ff (us_setff) or A (us_setb)
   370                          us_setff:
   371  5dcf a9ff00             	lda #$ff
   372                          us_setb:
   373  5dd2 e220               	+A8
   374  5dd4 9500               	sta 0,x
   375  5dd6 c220               	+A16
   376  5dd8 60                 	rts
   377                          
   378                          ; does a number field start at A0+Y? (# or .# or $$ or **) carry clear if so. keeps Y
   379                          us_numahead:
   380  5dd9 5a                 	phy
   381  5dda 20c55d             	jsr us_chr
   382  5ddd b02d               	bcs @nah
   383  5ddf c92300             	cmp #'#'
   384  5de2 f02b               	beq @yes
   385  5de4 c92e00             	cmp #'.'
   386  5de7 d00d               	bne @na2
   387  5de9 c8                 	iny
   388  5dea 20c55d             	jsr us_chr
   389  5ded b01d               	bcs @nah
   390  5def c92300             	cmp #'#'
   391  5df2 f01b               	beq @yes
   392  5df4 8016               	bra @nah
   393                          @na2:
   394  5df6 c92400             	cmp #'$'
   395  5df9 f005               	beq @na3
   396  5dfb c92a00             	cmp #'*'
   397  5dfe d00c               	bne @nah
   398                          @na3:
   399  5e00 8582               	sta us_tmp
   400  5e02 c8                 	iny
   401  5e03 20c55d             	jsr us_chr
   402  5e06 b004               	bcs @nah
   403  5e08 c582               	cmp us_tmp
   404  5e0a f003               	beq @yes
   405                          @nah:
   406  5e0c 7a                 	ply
   407  5e0d 38                 	sec
   408  5e0e 60                 	rts
   409                          @yes:
   410  5e0f 7a                 	ply
   411  5e10 18                 	clc
   412  5e11 60                 	rts
   413                          
   414                          ; ** at A0+Y? Z set if so. keeps Y
   415                          us_is2star:
   416  5e12 98                 	tya
   417  5e13 1a                 	inc
   418  5e14 c580               	cmp us_rem
   419  5e16 b006               	bcs +
   420  5e18 b720               	lda [a0],y
   421  5e1a c92a2a             	cmp #'*'+'*'*256
   422  5e1d 60                 	rts
   423  5e1e a90100             +	lda #1
   424  5e21 60                 	rts
   425                          
   426                          ; print the string VA in the field just read
   427                          ustr:
   428  5e22 a08400b7388520c8...	+LDD32 D_VA+4, a0
   429  5e2f a08800b7388504c8...	+LDD32 D_VA+8, d1
   430  5e3c a03107b73829ff00   	+LDDB D_UTYPE
   431  5e44 c90400             	cmp #4
   432  5e47 d003               	bne +
   433  5e49 4c930e             	jmp putn			; & all of it
   434  5e4c a20100             +	ldx #1				; ! one character
   435  5e4f c90200             	cmp #2
   436  5e52 f006               	beq @w
   437  5e54 a04007b738         	+LDD D_UWID
   438  5e59 aa                 	tax
   439                          @w:
   440  5e5a 8608               	stx d2
   441  5e5c 640a               	stz d2+2
   442  5e5e a50ac506d004a508...	+CMP32 d1, d2			; D1 <= D2: all of it
   443  5e68 b008               	bcs @p
   444  5e6a a5088504a50a8506   	+MOV32 d2, d1
   445                          @p:
   446  5e72 38a508e5048508a5...	+SUB32 d1, d2			; padding
   447  5e7f d408               	pei (d2)
   448  5e81 20930e             	jsr putn
   449  5e84 68                 	pla
   450  5e85 8508               	sta d2
   451                          @sp:
   452  5e87 a508               	lda d2
   453  5e89 f007               	beq @r
   454  5e8b 20010e             	jsr space
   455  5e8e c608               	dec d2
   456  5e90 80f5               	bra @sp
   457                          @r:
   458  5e92 60                 	rts
   459                          
   460                          ; A (low byte) to (A1)+, for unum. keeps X and Y
   461                          us_out:
   462  5e93 e220               	+A8
   463  5e95 8724               	sta [a1]
   464  5e97 c220               	+A16
   465  5e99 e624d002e626       	+INC32 a1
   466  5e9f 60                 	rts
   467                          
   468                          ; print the number VA in the field just read
   469                          unum:
   470  5ea0 18a5386980008520...	+LEAD D_VA, a0
   471  5eaf 204f75             	jsr toflt
   472  5eb2 a20000             	ldx #0				; the float to FPACC (both little endian)
   473  5eb5 a08400             	ldy #D_VA+4
   474  5eb8 b738               -	lda [a6],y
   475  5eba 9fe0fc1b           	sta FPACC,x
   476  5ebe c8                 	iny
   477  5ebf c8                 	iny
   478  5ec0 e8                 	inx
   479  5ec1 e8                 	inx
   480  5ec2 e00a00             	cpx #10
   481  5ec5 d0f1               	bne -
   482  5ec7 e220               	+A8
   483  5ec9 a920               	lda #X
   484  5ecb 8f53fc1b           	sta FP_CLASS
   485  5ecf c220               	+A16
   486  5ed1 afbffc1b           	lda FPCOND
   487  5ed5 290200             	and #2
   488  5ed8 851c               	sta d7				; D7 = negative
   489  5eda 641e               	stz d7+2
   490  5edc e220               	+A8
   491  5ede a922               	lda #X+2			; |x|
   492  5ee0 8f52fc1b           	sta FP_FUNC
   493  5ee4 c220               	+A16
   494  5ee6 a03e07b73829ff00   	+LDDB D_UEXP
   495  5eee aa                 	tax
   496  5eef a03607b738         	+LDD D_UDEC
   497  5ef4 c91400             	cmp #20
   498  5ef7 9003               	bcc +
   499  5ef9 a91300             	lda #19
   500  5efc 092000             +	ora #X
   501  5eff e220               	+A8
   502  5f01 e00000             	cpx #0
   503  5f04 d006               	bne @e
   504  5f06 8f55fc1b           	sta FP_TOAF
   505  5f0a 8004               	bra @t
   506                          @e:
   507  5f0c 8f56fc1b           	sta FP_TOAE
   508                          @t:
   509  5f10 afbffc1b           	lda FPCOND
   510  5f14 c220               	+A16
   511  5f16 292000             	and #$20
   512  5f19 f003               	beq +
   513  5f1b 824f01             	brl @over
   514                          +	; the digits before the point (or the mantissa's one digit), then the rest
   515  5f1e a20000             	ldx #0				; integer digits
   516  5f21 a04001             	ldy #D_SCRATCH
   517  5f24 e220               	+A8
   518                          @i:
   519  5f26 bfc0fc1b           	lda FPASCII,x
   520  5f2a f00e               	beq @ie
   521  5f2c c92e               	cmp #'.'
   522  5f2e f00a               	beq @ie
   523  5f30 c945               	cmp #'E'
   524  5f32 f006               	beq @ie
   525  5f34 9738               	sta [a6],y
   526  5f36 e8                 	inx
   527  5f37 c8                 	iny
   528  5f38 80ec               	bra @i
   529                          @ie:
   530  5f3a c220               	+A16
   531  5f3c 860c               	stx d3
   532  5f3e 8a                 	txa				; A4 = the rest: .digits and/or E+nn
   533  5f3f 18                 	clc
   534  5f40 69c0fc             	adc #FPASCII & $ffff
   535  5f43 8530               	sta a4
   536  5f45 a91b00             	lda #FPASCII >> 16
   537  5f48 8532               	sta a4+2
   538                          	; "0" with no # before the point prints nothing there
   539  5f4a e00100             	cpx #1
   540  5f4d d016               	bne @bl
   541  5f4f a04001b73829ff00   	+LDDB D_SCRATCH
   542  5f57 c93000             	cmp #'0'
   543  5f5a d009               	bne @bl
   544  5f5c a03407b738         	+LDD D_UDIG
   545  5f61 d002               	bne @bl
   546  5f63 640c               	stz d3
   547                          @bl:
   548                          	; build the left part at D_NUMBUF: sign, $, digits with commas
   549  5f65 18a5386900018524...	+LEAD D_NUMBUF, a1
   550  5f74 a03a07b73829ff00   	+LDDB D_UPLUS
   551  5f7c f00f               	beq @ns
   552  5f7e a92b00             	lda #'+'
   553  5f81 a61c               	ldx d7
   554  5f83 f003               	beq @ps
   555  5f85 a92d00             	lda #'-'
   556                          @ps:
   557  5f88 20935e             	jsr us_out
   558  5f8b 8014               	bra @dol
   559                          @ns:
   560  5f8d a03b07b73829ff00   	+LDDB D_UTRAIL
   561  5f95 d00a               	bne @dol
   562  5f97 a51c               	lda d7
   563  5f99 f006               	beq @dol
   564  5f9b a92d00             	lda #'-'
   565  5f9e 20935e             	jsr us_out
   566                          @dol:
   567  5fa1 a03d07b73829ff00   	+LDDB D_UDOLLAR
   568  5fa9 f006               	beq @dg
   569  5fab a92400             	lda #'$'
   570  5fae 20935e             	jsr us_out
   571                          @dg:
   572  5fb1 a03907b73829ff00   	+LDDB D_UCOMMA
   573  5fb9 8544               	sta t1
   574  5fbb a50c               	lda d3
   575  5fbd 8510               	sta d4				; digits left
   576  5fbf a04001             	ldy #D_SCRATCH
   577  5fc2 8020               	bra @de
   578                          @dl:
   579  5fc4 b738               	lda [a6],y
   580  5fc6 c8                 	iny
   581  5fc7 20935e             	jsr us_out
   582  5fca c610               	dec d4
   583  5fcc f016               	beq @de
   584  5fce a544               	lda t1
   585  5fd0 f012               	beq @de
   586  5fd2 a510               	lda d4				; a comma when the digits left are a multiple of 3
   587  5fd4 38                 	sec
   588  5fd5 e90300             -	sbc #3
   589  5fd8 f004               	beq +
   590  5fda b0f9               	bcs -
   591  5fdc 8006               	bra @de
   592  5fde a92c00             +	lda #','
   593  5fe1 20935e             	jsr us_out
   594                          @de:
   595  5fe4 a510               	lda d4
   596  5fe6 d0dc               	bne @dl
   597                          	; pad to the width
   598  5fe8 a524               	lda a1
   599  5fea 38                 	sec
   600  5feb e538               	sbc a6
   601  5fed 38                 	sec
   602  5fee e90001             	sbc #D_NUMBUF
   603  5ff1 8540               	sta t0				; length
   604  5ff3 a90000             	lda #0
   605  5ff6 20935e             	jsr us_out
   606  5ff9 a03207b738         	+LDD D_UBEF
   607  5ffe 38                 	sec
   608  5fff e540               	sbc t0
   609  6001 b00b               	bcs @pad
   610  6003 a92500             	lda #'%'			; too wide: % and all of it
   611  6006 8500               	sta d0
   612  6008 205f0d             	jsr putc
   613  600b a90000             	lda #0
   614                          @pad:
   615  600e 8508               	sta d2
   616  6010 a22000             	ldx #' '
   617  6013 a03c07b73829ff00   	+LDDB D_USTAR
   618  601b f003               	beq +
   619  601d a22a00             	ldx #'*'
   620  6020 8600               +	stx d0
   621                          @pl:
   622  6022 a508               	lda d2
   623  6024 f007               	beq @pp
   624  6026 205f0d             	jsr putc
   625  6029 c608               	dec d2
   626  602b 80f5               	bra @pl
   627                          @pp:
   628  602d 18a5386900018520...	+LEAD D_NUMBUF, a0
   629  603c 20480e             	jsr puts
   630                          	; the point, the decimals and the exponent
   631  603f a5308520a5328522   	+MOV32 a4, a0
   632  6047 20480e             	jsr puts
   633                          	; a trailing sign
   634  604a a03b07b73829ff00   	+LDDB D_UTRAIL
   635  6052 f018               	beq @r
   636  6054 aa                 	tax
   637  6055 a92d00             	lda #'-'
   638  6058 a41c               	ldy d7
   639  605a d00b               	bne @tc
   640  605c a92000             	lda #' '
   641  605f e00200             	cpx #2
   642  6062 d003               	bne @tc
   643  6064 a92b00             	lda #'+'
   644                          @tc:
   645  6067 8500               	sta d0
   646  6069 4c5f0d             	jmp putc
   647                          @r:
   648  606c 60                 	rts
   649                          @over:
   650  606d a92500             	lda #'%'			; doesn't fit at all
   651  6070 8500               	sta d0
   652  6072 205f0d             	jsr putc
   653  6075 200f78             	jsr numtext
   654  6078 4c480e             	jmp puts
   655                          
   656                          ; ---------------------------------------------------------------- RENUM
   657                          
   658                          ; RENUM [new [, from [, step]]]: renumber the lines from line "from" on (default: all),
   659                          ; starting at new (default 10), step apart (default 10), and change the line numbers in
   660                          ; GOTO, GOSUB, THEN, ELSE, ON ... GOTO/GOSUB, RESTORE, RUN and RESUME to match
   661                          st_renum:
   662  607b a90000             	lda #0				; D_RNEW, D_RFROM, D_RSTEP
   663  607e a04407             	ldy #D_RNEW
   664  6081 9738               -	sta [a6],y
   665  6083 c8                 	iny
   666  6084 c8                 	iny
   667  6085 c05007             	cpy #D_RNEW+12
   668  6088 d0f7               	bne -
   669  608a a90a00             	lda #10
   670  608d a04407             	ldy #D_RNEW
   671  6090 9738               	sta [a6],y
   672  6092 a04c07             	ldy #D_RSTEP
   673  6095 9738               	sta [a6],y
   674  6097 a94407             	lda #D_RNEW
   675  609a 8508               	sta d2
   676  609c 20e661             	jsr us_optnum
   677  609f d02d               	bne @go
   678  60a1 e634d002e636       	+INC32 a5
   679  60a7 a94807             	lda #D_RFROM
   680  60aa 8508               	sta d2
   681  60ac 20e661             	jsr us_optnum
   682  60af d01d               	bne @go
   683  60b1 e634d002e636       	+INC32 a5
   684  60b7 208405             	jsr linenum
   685  60ba a5000502           	+TST32 d0
   686  60be d006               	bne +
   687  60c0 a906004ce31c       	+ERROR E_FC
   688  60c6 a94c07             +	lda #D_RSTEP
   689  60c9 8508               	sta d2
   690  60cb 200062             	jsr us_stnum
   691                          @go:
   692                          	; the line before "from" has to stay below the new numbers, and the last new number
   693                          	; has to fit
   694  60ce 64106412           	+CLR32 d4			; lines being renumbered
   695  60d2 a9ffff             	lda #$ffff			; the line before "from" (none)
   696  60d5 8514               	sta d5
   697  60d7 8516               	sta d5+2
   698  60d9 200d62             	jsr us_first
   699                          @c:
   700  60dc f020               	beq @ce
   701  60de 202c62             	jsr us_cmpfrom
   702  60e1 b010               	bcs @in
   703  60e3 a00200             	ldy #LNUM
   704  60e6 b720               	lda [a0],y
   705  60e8 8514               	sta d5
   706  60ea a00400             	ldy #LNUM+2
   707  60ed b720               	lda [a0],y
   708  60ef 8516               	sta d5+2
   709  60f1 8006               	bra @cn
   710                          @in:
   711  60f3 e610d002e612       	+INC32 d4
   712                          @cn:
   713  60f9 201e62             	jsr us_next
   714  60fc 80de               	bra @c
   715                          @ce:
   716  60fe a5100512           	+TST32 d4
   717  6102 d003               	bne +
   718  6104 82cd00             	brl @done
   719  6107 a514               +	lda d5
   720  6109 2516               	and d5+2
   721  610b c9ffff             	cmp #$ffff
   722  610e f019               	beq @lo
   723  6110 a04407b7388540c8...	+LDD32 D_RNEW, t0
   724  611d a516c542d004a514...	+CMP32 t0, d5
   725  6127 b062               	bcs @fc
   726                          @lo:
   727  6129 a5108500a5128502   	+MOV32 d4, d0
   728  6131 a500d002c602c600   	+DEC32 d0
   729  6139 a04c07b7388504c8...	+LDD32 D_RSTEP, d1
   730  6146 204076             	jsr umul32
   731  6149 a5000502           	+TST32 d0
   732  614d d03c               	bne @fc
   733  614f a04407b7388540c8...	+LDD32 D_RNEW, t0
   734  615c 18a50465408504a5...	+ADD32 t0, d1
   735  6169 b020               	bcs @fc
   736  616b a504               	lda d1
   737  616d 2506               	and d1+2
   738  616f c9ffff             	cmp #$ffff			; DIRECT
   739  6172 f017               	beq @fc
   740                          	; pass 1: the references (the line numbers aren't changed yet)
   741  6174 200d62             	jsr us_first
   742                          @p1:
   743  6177 f018               	beq @p2
   744  6179 d422d420           	+PUSH32 a0
   745  617d 20e062             	jsr rnline
   746  6180 688520688522       	+POP32 a0
   747  6186 201e62             	jsr us_next
   748  6189 80ec               	bra @p1
   749                          @fc:
   750  618b a906004ce31c       	+ERROR E_FC
   751                          @p2:
   752                          	; pass 2: the line numbers
   753  6191 a04407b7388504c8...	+LDD32 D_RNEW, d1
   754  619e 200d62             	jsr us_first
   755                          @q:
   756  61a1 f031               	beq @done
   757  61a3 202c62             	jsr us_cmpfrom
   758  61a6 9027               	bcc @qn
   759  61a8 a00200             	ldy #LNUM
   760  61ab a504               	lda d1
   761  61ad 9720               	sta [a0],y
   762  61af c8                 	iny
   763  61b0 c8                 	iny
   764  61b1 a506               	lda d1+2
   765  61b3 9720               	sta [a0],y
   766  61b5 a04c07b7388540c8...	+LDD32 D_RSTEP, t0
   767  61c2 18a50465408504a5...	+ADD32 t0, d1
   768                          @qn:
   769  61cf 201e62             	jsr us_next
   770  61d2 80cd               	bra @q
   771                          @done:
   772  61d4 20db0c             	jsr clear_all
   773  61d7 a04000a900009738...	+CLRD32 D_CONTPTR
   774  61e3 4c6004             	jmp ready
   775                          
   776                          ; an optional line number at A5 to the long at D2(A6), then Z set if a comma follows
   777                          us_optnum:
   778  61e6 20ad5b             	jsr us_peek
   779  61e9 20fc0f             	jsr isdigit
   780  61ec b009               	bcs +
   781  61ee 208405             	jsr linenum
   782  61f1 200062             	jsr us_stnum
   783  61f4 20b60f             	jsr peek
   784  61f7 a500               +	lda d0
   785  61f9 29ff00             	and #$00ff
   786  61fc c92c00             	cmp #','
   787  61ff 60                 	rts
   788                          
   789                          ; the long at D2(A6) = D0
   790                          us_stnum:
   791  6200 a408               	ldy d2
   792  6202 a500               	lda d0
   793  6204 9738               	sta [a6],y
   794  6206 c8                 	iny
   795  6207 c8                 	iny
   796  6208 a502               	lda d0+2
   797  620a 9738               	sta [a6],y
   798  620c 60                 	rts
   799                          
   800                          ; A0 = the first program line, then as us_next
   801                          us_first:
   802  620d 18a5386900408520...	+LEAD D_SIZE, a0
   803  621c 800b               	bra +
   804                          ; A0 = the next line; A = its length word, Z set at the end of the program
   805                          us_next:
   806  621e 18                 	clc
   807  621f a720               	lda [a0]
   808  6221 6520               	adc a0
   809  6223 8520               	sta a0
   810  6225 9002               	bcc +
   811  6227 e622               	inc a0+2
   812  6229 a720               +	lda [a0]
   813  622b 60                 	rts
   814                          
   815                          ; compare line A0's number with D_RFROM: carry set if LNUM(A0) >= D_RFROM. keeps X
   816                          us_cmpfrom:
   817  622c a00400             	ldy #LNUM+2
   818  622f b720               	lda [a0],y
   819  6231 a04a07             	ldy #D_RFROM+2
   820  6234 d738               	cmp [a6],y
   821  6236 d00a               	bne +
   822  6238 a00200             	ldy #LNUM
   823  623b b720               	lda [a0],y
   824  623d a04807             	ldy #D_RFROM
   825  6240 d738               	cmp [a6],y
   826  6242 60                 +	rts
   827                          
   828                          ; the new number for old line D0 -> D1, carry set if there's no such line
   829                          rnmap:
   830  6243 d40ad408           	+PUSH32 d2
   831  6247 d422d420           	+PUSH32 a0
   832  624b 6408640a           	+CLR32 d2			; index among the renumbered lines
   833  624f 200d62             	jsr us_first
   834                          @l:
   835  6252 f064               	beq @no
   836  6254 a00200             	ldy #LNUM
   837  6257 b720               	lda [a0],y
   838  6259 c500               	cmp d0
   839  625b d04b               	bne @n
   840  625d a00400             	ldy #LNUM+2
   841  6260 b720               	lda [a0],y
   842  6262 c502               	cmp d0+2
   843  6264 d042               	bne @n
   844  6266 a5008504a5028506   	+MOV32 d0, d1			; found; it keeps its number if it's before "from"
   845  626e 202c62             	jsr us_cmpfrom
   846  6271 9032               	bcc @yes
   847  6273 a5088500a50a8502   	+MOV32 d2, d0
   848  627b a04c07b7388504c8...	+LDD32 D_RSTEP, d1
   849  6288 203476             	jsr mul32lo
   850  628b a04407b7388504c8...	+LDD32 D_RNEW, d1
   851  6298 18a50465008504a5...	+ADD32 d0, d1
   852                          @yes:
   853  62a5 18                 	clc
   854  62a6 8011               	bra +
   855                          @n:
   856  62a8 202c62             	jsr us_cmpfrom
   857  62ab 9006               	bcc @nx
   858  62ad e608d002e60a       	+INC32 d2
   859                          @nx:
   860  62b3 201e62             	jsr us_next
   861  62b6 809a               	bra @l
   862                          @no:
   863  62b8 38                 	sec
   864  62b9 688520688522       +	+POP32 a0			; (POP32 keeps the carry)
   865  62bf 68850868850a       	+POP32 d2
   866  62c5 60                 	rts
   867                          
   868                          ; (A2)+ -> (A3)+ and A, Z set if it's 0
   869                          us_mv:
   870  62c6 a728               	lda [a2]
   871  62c8 29ff00             	and #$00ff
   872  62cb e628d002e62a       	+INC32 a2
   873                          ; A (low byte) -> (A3)+. keeps A and gives Z for it
   874                          us_st3:
   875  62d1 aa                 	tax
   876  62d2 e220               	+A8
   877  62d4 872c               	sta [a3]
   878  62d6 c220               	+A16
   879  62d8 e62cd002e62e       	+INC32 a3
   880  62de 8a                 	txa
   881  62df 60                 	rts
   882                          
   883                          ; rewrite the references in line A0 (into D_CRUNCH, then back into the line)
   884                          rnline:
   885  62e0 a5208530a5228532   	+MOV32 a0, a4			; the line
   886  62e8 18                 	clc				; from
   887  62e9 a520               	lda a0
   888  62eb 690600             	adc #LH
   889  62ee 8528               	sta a2
   890  62f0 a522               	lda a0+2
   891  62f2 690000             	adc #0
   892  62f5 852a               	sta a2+2
   893  62f7 18a538690003852c...	+LEAD D_CRUNCH, a3		; to
   894                          @l:
   895  6306 20c662             	jsr us_mv
   896  6309 d003               	bne +
   897  630b 82f701             	brl @end
   898  630e c92200             +	cmp #34
   899  6311 f05a               	beq @str
   900  6313 c98e00             	cmp #TK_REM
   901  6316 f064               	beq @raw
   902  6318 c9ac00             	cmp #TK_APOS
   903  631b f05f               	beq @raw
   904  631d c98300             	cmp #TK_DATA
   905  6320 f065               	beq @data
   906  6322 c98800             	cmp #TK_GOTO
   907  6325 f023               	beq @list
   908  6327 c98c00             	cmp #TK_GOSUB
   909  632a f01e               	beq @list
   910  632c c9c100             	cmp #TK_THEN
   911  632f f014               	beq @one
   912  6331 c9a200             	cmp #TK_ELSE
   913  6334 f00f               	beq @one
   914  6336 c98b00             	cmp #TK_RESTORE
   915  6339 f00a               	beq @one
   916  633b c98900             	cmp #TK_RUN
   917  633e f005               	beq @one
   918  6340 c9bb00             	cmp #TK_RESUME
   919  6343 d0c1               	bne @l
   920                          @one:
   921  6345 20ac63             	jsr @num
   922  6348 80bc               	bra @l
   923                          @list:
   924  634a 20ac63             	jsr @num
   925  634d b0b7               	bcs @l
   926                          @ll:
   927  634f a728               	lda [a2]			; , another number (ON ... GOTO)
   928  6351 29ff00             	and #$00ff
   929  6354 c92000             	cmp #' '
   930  6357 d005               	bne @lc
   931  6359 20c662             	jsr us_mv
   932  635c 80f1               	bra @ll
   933                          @lc:
   934  635e c92c00             	cmp #','
   935  6361 d0a3               	bne @l
   936  6363 20c662             	jsr us_mv
   937  6366 20ac63             	jsr @num
   938  6369 90e4               	bcc @ll
   939  636b 8099               	bra @l
   940                          @str:
   941  636d 20c662             	jsr us_mv
   942  6370 d003               	bne +
   943  6372 829001             	brl @end
   944  6375 c92200             +	cmp #34
   945  6378 d0f3               	bne @str
   946  637a 808a               	bra @l
   947                          @raw:
   948  637c 20c662             	jsr us_mv
   949  637f d0fb               	bne @raw
   950  6381 828101             	brl @end
   951                          @tol:
   952  6384 827fff             	brl @l
   953                          @data:
   954  6387 6404               	stz d1
   955                          @dl:
   956  6389 a728               	lda [a2]
   957  638b 29ff00             	and #$00ff
   958  638e f0f4               	beq @tol
   959  6390 c92200             	cmp #34
   960  6393 d009               	bne @dq
   961  6395 aa                 	tax
   962  6396 a504               	lda d1
   963  6398 490100             	eor #1
   964  639b 8504               	sta d1
   965  639d 8a                 	txa
   966                          @dq:
   967  639e a604               	ldx d1
   968  63a0 d005               	bne @dc
   969  63a2 c93a00             	cmp #':'
   970  63a5 f0dd               	beq @tol
   971                          @dc:
   972  63a7 20c662             	jsr us_mv
   973  63aa 80dd               	bra @dl
   974                          ; spaces, then a line number to change. carry set if there was no number
   975                          @num:
   976  63ac a728               	lda [a2]
   977  63ae 29ff00             	and #$00ff
   978  63b1 c92000             	cmp #' '
   979  63b4 d005               	bne @nd
   980  63b6 20c662             	jsr us_mv
   981  63b9 80f1               	bra @num
   982                          @nd:
   983  63bb 8500               	sta d0
   984  63bd 20fc0f             	jsr isdigit
   985  63c0 9001               	bcc +
   986  63c2 60                 	rts				; carry set: no number
   987                          +	; read it (an overflowing number is left alone)
   988  63c3 a5288524a52a8526   	+MOV32 a2, a1
   989  63cb 64006402           	+CLR32 d0
   990                          @nr:
   991  63cf a728               	lda [a2]
   992  63d1 29ff00             	and #$00ff
   993  63d4 38                 	sec
   994  63d5 e93000             	sbc #'0'
   995  63d8 9055               	bcc @ne
   996  63da c90a00             	cmp #10
   997  63dd b050               	bcs @ne
   998  63df 8504               	sta d1
   999  63e1 e628d002e62a       	+INC32 a2
  1000  63e7 a502c99919d005a5...	+CMPI32 429496730, d0
  1001  63f3 b031               	bcs @nbig
  1002  63f5 a5008540a5028542   	+MOV32 d0, t0			; D0 = D0 * 10 + the digit
  1003  63fd 06002602           	+LSL32 d0
  1004  6401 06002602           	+LSL32 d0
  1005  6405 18a50065408500a5...	+ADD32 t0, d0
  1006  6412 06002602           	+LSL32 d0
  1007  6416 18                 	clc
  1008  6417 a500               	lda d0
  1009  6419 6504               	adc d1
  1010  641b 8500               	sta d0
  1011  641d a502               	lda d0+2
  1012  641f 690000             	adc #0
  1013  6422 8502               	sta d0+2
  1014  6424 90a9               	bcc @nr
  1015                          @nbig:
  1016  6426 a9ffff             	lda #$ffff
  1017  6429 8500               	sta d0
  1018  642b 8502               	sta d0+2
  1019  642d 80a0               	bra @nr
  1020                          @ne:
  1021  642f a5008514a5028516   	+MOV32 d0, d5
  1022  6437 204362             	jsr rnmap
  1023  643a b039               	bcs @nf
  1024                          	; write the new number
  1025  643c 64006402           	+CLR32 d0
  1026  6440 d42ad428           	+PUSH32 a2
  1027  6444 d42ed42c           	+PUSH32 a3
  1028  6448 d432d430           	+PUSH32 a4
  1029  644c 209377             	jsr itoa
  1030  644f 688530688532       	+POP32 a4
  1031  6455 68852c68852e       	+POP32 a3
  1032  645b 68852868852a       	+POP32 a2
  1033                          @nw:
  1034  6461 a72029ff00         	+GETC a0
  1035  6466 f00b               	beq @nok
  1036  6468 20d162             	jsr us_st3
  1037  646b e620d002e622       	+INC32 a0
  1038  6471 80ee               	bra @nw
  1039                          @nok:
  1040  6473 18                 	clc
  1041  6474 60                 	rts
  1042                          @nf:
  1043                          	; no such line: leave it, and say so
  1044  6475 d426d424           	+PUSH32 a1
  1045  6479 d42ad428           	+PUSH32 a2
  1046  647d d42ed42c           	+PUSH32 a3
  1047  6481 d432d430           	+PUSH32 a4
  1048  6485 20190e             	jsr pstr
  1049  6488 556e646566696e65...	!tx "Undefined line ",0
  1050  6498 64006402           	+CLR32 d0
  1051  649c a5148504a5168506   	+MOV32 d5, d1
  1052  64a4 20f20e             	jsr pint
  1053  64a7 20190e             	jsr pstr
  1054  64aa 20696e2000         	!tx " in ",0
  1055  64af a301               	lda 1,s				; A4 again (pint can change it)
  1056  64b1 8530               	sta a4
  1057  64b3 a303               	lda 3,s
  1058  64b5 8532               	sta a4+2
  1059  64b7 64006402           	+CLR32 d0
  1060  64bb a00200             	ldy #LNUM
  1061  64be b730               	lda [a4],y
  1062  64c0 8504               	sta d1
  1063  64c2 a00400             	ldy #LNUM+2
  1064  64c5 b730               	lda [a4],y
  1065  64c7 8506               	sta d1+2
  1066  64c9 20f20e             	jsr pint
  1067  64cc 20fc0d             	jsr crlf
  1068  64cf 688530688532       	+POP32 a4
  1069  64d5 68852c68852e       	+POP32 a3
  1070  64db 68852868852a       	+POP32 a2
  1071  64e1 688524688526       	+POP32 a1
  1072                          @nc:
  1073  64e7 a526c52ad004a524...	+CMP32 a2, a1
  1074  64f1 b010               	bcs @nok2
  1075  64f3 a72429ff00         	+GETC a1
  1076  64f8 20d162             	jsr us_st3
  1077  64fb e624d002e626       	+INC32 a1
  1078  6501 80e4               	bra @nc
  1079                          @nok2:
  1080  6503 18                 	clc
  1081  6504 60                 	rts
  1082                          @end:
  1083                          	; put it back in the line, which may be longer or shorter now
  1084  6505 a52c               	lda a3
  1085  6507 38                 	sec
  1086  6508 e538               	sbc a6
  1087  650a 38                 	sec
  1088  650b e90003             	sbc #D_CRUNCH
  1089  650e 8518               	sta d6				; the text with its zero
  1090  6510 641a               	stz d6+2
  1091  6512 c9f501             	cmp #MAXLINE+1
  1092  6515 9006               	bcc +
  1093  6517 a914004ce31c       	+ERROR E_LL
  1094  651d 18                 +	clc
  1095  651e 690700             	adc #LH+1
  1096  6521 29feff             	and #$fffe
  1097  6524 8514               	sta d5				; the new size
  1098  6526 6416               	stz d5+2
  1099  6528 a730               	lda [a4]
  1100  652a 8510               	sta d4				; the old size
  1101  652c 6412               	stz d4+2
  1102  652e a514               	lda d5
  1103  6530 38                 	sec
  1104  6531 e510               	sbc d4
  1105  6533 8504               	sta d1				; how much longer
  1106  6535 a90000             	lda #0
  1107  6538 e90000             	sbc #0
  1108  653b 8506               	sta d1+2
  1109  653d a504               	lda d1
  1110  653f d003               	bne +
  1111  6541 824701             	brl @copy
  1112  6544 d406d404           +	+PUSH32 d1
  1113  6548 d416d414           	+PUSH32 d5
  1114  654c d41ad418           	+PUSH32 d6
  1115  6550 d432d430           	+PUSH32 a4
  1116  6554 a506               	lda d1+2
  1117  6556 1003               	bpl +
  1118  6558 829b00             	brl @shrink
  1119  655b a01000b7388524c8...+	+LDD32 D_PRGEND, a1
  1120  6568 18a52465048524a5...	+ADD32 d1, a1
  1121  6575 18a5246902048524...	+ADDI32 2+1024, a1
  1122  6584 a00c00b7388540c8...	+LDD32 D_MEMTOP, t0
  1123  6591 a526c542d004a524...	+CMP32 t0, a1
  1124  659b 9006               	bcc +
  1125  659d a901004ce31c       	+ERROR E_OM
  1126  65a3 a5308520a5328522   +	+MOV32 a4, a0			; the rest of the program moves up
  1127  65ab 18a52065108520a5...	+ADD32 d4, a0
  1128  65b8 a01000b7388524c8...	+LDD32 D_PRGEND, a1
  1129  65c5 18a5246902008524...	+ADDI32 2, a1
  1130  65d4 a5048514a5068516   	+MOV32 d1, d5
  1131  65dc a5248504a5268506   	+MOV32 a1, d1
  1132  65e4 38a504e5208504a5...	+SUB32 a0, d1
  1133  65f1 20830c             	jsr moveup
  1134  65f4 8056               	bra @moved
  1135                          @shrink:
  1136  65f6 a5308524a5328526   	+MOV32 a4, a1			; the rest of the program moves down
  1137  65fe 18a52465108524a5...	+ADD32 d4, a1
  1138  660b a5308528a532852a   	+MOV32 a4, a2
  1139  6613 18a52865148528a5...	+ADD32 d5, a2
  1140  6620 a01000b7388504c8...	+LDD32 D_PRGEND, d1
  1141  662d 18a5046902008504...	+ADDI32 2, d1
  1142  663c 38a504e5248504a5...	+SUB32 a1, d1
  1143  6649 205b0c             	jsr movedown
  1144                          @moved:
  1145  664c 688530688532       	+POP32 a4
  1146  6652 68851868851a       	+POP32 d6
  1147  6658 688514688516       	+POP32 d5
  1148  665e 688504688506       	+POP32 d1
  1149  6664 a01000b7388540c8...	+LDD32 D_PRGEND, t0
  1150  6671 18a54065048540a5...	+ADD32 d1, t0
  1151  667e a01000a5409738c8...	+STD32 t0, D_PRGEND
  1152                          @copy:
  1153  668b a514               	lda d5
  1154  668d 8730               	sta [a4]
  1155  668f 18a53869fa028540...	+LEAD D_CRUNCH-LH, t0		; D_CRUNCH to LH(A4), D6 bytes
  1156  669e a518               	lda d6
  1157  66a0 18                 	clc
  1158  66a1 690600             	adc #LH
  1159  66a4 8544               	sta t1
  1160  66a6 a00600             	ldy #LH
  1161  66a9 e220               	+A8
  1162  66ab b740               -	lda [t0],y
  1163  66ad 9730               	sta [a4],y
  1164  66af c8                 	iny
  1165  66b0 c444               	cpy t1
  1166  66b2 d0f7               	bne -
  1167  66b4 a518               	lda d6				; LH + an odd length: there's a padding byte
  1168  66b6 4a                 	lsr
  1169  66b7 9004               	bcc +
  1170  66b9 a900               	lda #0
  1171  66bb 9730               	sta [a4],y
  1172  66bd c220               +	+A16
  1173  66bf 60                 	rts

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
    12  66c0 20d266             	jsr pk_inblk
    13  66c3 a542c91700d005a5...	+CMPI32 BASTOP+1,t0		; ends above BASTOP (the file buffers)?
    14  66cf b04a               	bcs pk_fc
    15  66d1 60                 	rts
    16                          
    17                          ; [A1, A1+D4) at or above DEF_LOMEM and not in the block (else Illegal function call).
    18                          ; t0 = A1+D4 afterwards. keeps everything else
    19                          pk_inblk:
    20  66d2 a526c90100d005a5...	+CMPI32 DEF_LOMEM,a1
    21  66de 903b               	bcc pk_fc
    22  66e0 18                 	clc
    23  66e1 a524               	lda a1
    24  66e3 6510               	adc d4
    25  66e5 8540               	sta t0
    26  66e7 a526               	lda a1+2
    27  66e9 6512               	adc d4+2
    28  66eb 8542               	sta t0+2
    29  66ed a00800b7388544c8...	+LDD32 D_HIMEM,t1
    30  66fa e644d002e646       	+INC32 t1			; the block is [LOMEM, HIMEM+1)
    31  6700 a526c546d004a524...	+CMP32 t1,a1
    32  670a b00e               	bcs @ok				; starts above it
    33  670c a542c53ad004a540...	+CMP32 a6,t0
    34  6716 f002               	beq @ok
    35  6718 b001               	bcs pk_fc			; ends inside or above its start
    36                          @ok:
    37  671a 60                 	rts
    38                          pk_fc:
    39  671b a906004ce31c       	+ERROR E_FC
    40                          
    41                          ; A0 = A0 + the word at (A0): the next line
    42                          pk_nxt:
    43  6721 a720               	lda [a0]
    44  6723 18                 	clc
    45  6724 6520               	adc a0
    46  6726 8520               	sta a0
    47  6728 9002               	bcc @r
    48  672a e622               	inc a0+2
    49                          @r:
    50  672c 60                 	rts
    51                          
    52                          ; MLIST address: the program listing (as LIST shows it, each line ending with a line
    53                          ; feed) at address, then a zero byte. Says how long that is, the zero included
    54                          st_mlist:
    55  672d 204280             	jsr evaladdr
    56  6730 a5048524a5068526   	+MOV32 d1,a1
    57  6738 206367             	jsr mltlen
    58  673b 20c066             	jsr memrange
    59  673e d412d410           	+PUSH32 d4
    60  6742 d426d424           	+PUSH32 a1
    61  6746 208767             	jsr mlistto
    62  6749 20190e             	jsr pstr
    63  674c 4c69737465642000   	!tx "Listed ",0
    64  6754 688514688516       	+POP32 d5
    65  675a 688510688512       	+POP32 d4
    66  6760 4ccf67             	jmp pk_tail
    67                          
    68                          ; the length of the program's listing as MLIST makes it (every line with its line feed,
    69                          ; then a zero) -> D4. Keeps A1
    70                          mltlen:
    71  6763 a90100             	lda #1
    72  6766 8510               	sta d4
    73  6768 6412               	stz d4+2
    74  676a 200a68             	jsr pk_first
    75                          @n:
    76  676d a720               	lda [a0]
    77  676f f015               	beq @ne
    78  6771 203f18             	jsr linelen
    79  6774 38                 	sec				; + 1
    80  6775 a510               	lda d4
    81  6777 6500               	adc d0
    82  6779 8510               	sta d4
    83  677b a512               	lda d4+2
    84  677d 6502               	adc d0+2
    85  677f 8512               	sta d4+2
    86  6781 202167             	jsr pk_nxt
    87  6784 80e7               	bra @n
    88                          @ne:
    89  6786 60                 	rts
    90                          
    91                          ; list the program at A1, as LIST shows it, each line ending with a line feed, then a
    92                          ; zero (the room was checked: mltlen). Keeps D4
    93                          mlistto:
    94  6787 d412d410           	+PUSH32 d4
    95  678b a0d007a5249738c8...	+STD32 a1,D_OUTPTR		; putc writes there now
    96  6798 200a68             	jsr pk_first
    97                          @l:
    98  679b a720               	lda [a0]
    99  679d f008               	beq @e
   100  679f 201019             	jsr listline
   101  67a2 202167             	jsr pk_nxt
   102  67a5 80f4               	bra @l
   103                          @e:
   104  67a7 a0d007b7388520c8...	+LDD32 D_OUTPTR,a0
   105  67b4 e220               	+A8
   106  67b6 a900               	lda #0
   107  67b8 8720               	sta [a0]
   108  67ba c220               	+A16
   109  67bc a0d007a900009738...	+CLRD32 D_OUTPTR		; back on the screen
   110  67c8 688510688512       	+POP32 d4
   111  67ce 60                 	rts
   112                          
   113                          ; print D4 as pdechex does, then " bytes at $" and D5 in 6 hex digits, a new line
   114                          pk_tail:
   115  67cf d416d414           	+PUSH32 d5
   116  67d3 a5108504a5128506   	+MOV32 d4,d1
   117  67db 200a6b             	jsr pdechex
   118  67de 20190e             	jsr pstr
   119  67e1 2062797465732061...	!tx " bytes at $",0
   120  67ed 688504688506       	+POP32 d1
   121  67f3 a90600             	lda #6
   122  67f6 20fc67             	jsr pk_hex
   123  67f9 4cfc0d             	jmp crlf
   124                          
   125                          ; print D1 in hex, at least A digits
   126                          pk_hex:
   127  67fc 8508               	sta d2
   128  67fe 640a               	stz d2+2
   129  6800 64006402           	+CLR32 d0
   130  6804 203a8b             	jsr hextext
   131  6807 4c480e             	jmp puts
   132                          
   133                          ; A0 = the first line (D_SIZE(A6))
   134                          pk_first:
   135  680a a90040             	lda #D_SIZE
   136  680d a22000             	ldx #a0
   137                          	; fall into pk_lea
   138                          
   139                          ; the pseudo register at X = A6 + A
   140                          pk_lea:
   141  6810 18                 	clc
   142  6811 6538               	adc a6
   143  6813 9500               	sta 0,x
   144  6815 a53a               	lda a6+2
   145  6817 690000             	adc #0
   146  681a 9502               	sta 2,x
   147  681c 60                 	rts
   148                          
   149                          ; INGEST address: the text at address, up to a zero byte, is merged into the program a
   150                          ; line at a time, as if it had been typed: a numbered line goes in (replacing one with
   151                          ; that number), a number on its own deletes that line. Blank lines are skipped; lines
   152                          ; end with a line feed, a carriage return, or both. The variables are cleared afterwards
   153                          st_ingest:
   154  681d 204280             	jsr evaladdr
   155  6820 a5048528a506852a   	+MOV32 d1,a2
   156  6828 a5048520a5068522   	+MOV32 d1,a0			; find the end
   157                          @z:
   158  6830 a522c92000d005a5...	+CMPI32 X1CEND,a0
   159  683c 9003               	bcc @z1
   160  683e 4c1b67             	jmp pk_fc			; no zero before the end of memory
   161                          @z1:
   162  6841 a720               	lda [a0]
   163  6843 e620d002e622       	+INC32 a0
   164  6849 29ff00             	and #$00ff
   165  684c d0e2               	bne @z
   166  684e a5208510a5228512   	+MOV32 a0,d4
   167  6856 38a510e5288510a5...	+SUB32 a2,d4			; its length (with the zero)
   168  6863 a5288524a52a8526   	+MOV32 a2,a1
   169  686b 20d266             	jsr pk_inblk			; it mustn't be where the program goes (or in low memory)
   170  686e a0d407a5289738c8...	+STD32 a2,D_INGP
   171  687b a0d807a900009738...	+CLRD32 D_INGN
   172  6887 a0dc07a900009738...	+CLRD32 D_INGL
   173                          @line:
   174  6893 a0dc07             	ldy #D_INGL
   175  6896 20716a             	jsr pk_incd
   176  6899 a0d407b7388528c8...	+LDD32 D_INGP,a2
   177  68a6 20fb68             	jsr ingline			; -> A2 at the line's end
   178                          @eol:
   179  68a9 a728               	lda [a2]			; past the line end: CR, LF or CR LF
   180  68ab 29ff00             	and #$00ff
   181  68ae f02b               	beq @done
   182  68b0 e628d002e62a       	+INC32 a2
   183  68b6 c90d00             	cmp #13
   184  68b9 d010               	bne @nx
   185  68bb a728               	lda [a2]
   186  68bd 29ff00             	and #$00ff
   187  68c0 c90a00             	cmp #10
   188  68c3 d006               	bne @nx
   189  68c5 e628d002e62a       	+INC32 a2
   190                          @nx:
   191  68cb a0d407a5289738c8...	+STD32 a2,D_INGP
   192  68d8 4c9368             	jmp @line
   193                          @done:
   194  68db 20806a             	jsr pk_clr
   195  68de 20190e             	jsr pstr
   196  68e1 496e676573746564...	!tx "Ingested ",0
   197  68eb a0d807b7388504c8...	+LDD32 D_INGN,d1
   198  68f8 4c906a             	jmp pk_lines
   199                          
   200                          ; one line of text at A2 (ending with a zero, a CR or a LF) into the program, as if it
   201                          ; had been typed: a numbered line goes in (replacing one with that number), a number on
   202                          ; its own deletes that line, a blank line is skipped (INGEST, LOADTEXT). -> A2 at the
   203                          ; line's end. The variables are cleared (clear_all). A line without a number: a message
   204                          ; ("Line D_INGL of the text ...") and Syntax error; one too long: Line too long. Changes
   205                          ; A5 and every pseudo register but A6
   206                          ingline:
   207                          @sp:
   208  68fb a728               	lda [a2]			; leading spaces and tabs
   209  68fd 29ff00             	and #$00ff
   210  6900 c92000             	cmp #' '
   211  6903 f005               	beq @sk
   212  6905 c90900             	cmp #9
   213  6908 d008               	bne @se
   214                          @sk:
   215  690a e628d002e62a       	+INC32 a2
   216  6910 80e9               	bra @sp
   217                          @se:
   218  6912 c90000             	cmp #0
   219  6915 d001               	bne @s1
   220  6917 60                 	rts
   221                          @s1:
   222  6918 c90d00             	cmp #13
   223  691b f005               	beq @e1				; a blank line
   224  691d c90a00             	cmp #10
   225  6920 d001               	bne @s2
   226                          @e1:
   227  6922 60                 	rts
   228                          @s2:
   229                          	; the line, up to its end, into a temporary copy (tabs made spaces)
   230  6923 a00000             	ldy #0
   231                          @ll:
   232  6926 b728               	lda [a2],y
   233  6928 29ff00             	and #$00ff
   234  692b f013               	beq @le
   235  692d c90d00             	cmp #13
   236  6930 f00e               	beq @le
   237  6932 c90a00             	cmp #10
   238  6935 f009               	beq @le
   239  6937 c8                 	iny
   240  6938 d0ec               	bne @ll				; (65536 or more: too long)
   241                          @ls:
   242  693a a914004ce31c       	+ERROR E_LL
   243                          @le:
   244  6940 c0ffff             	cpy #$ffff
   245  6943 f0f5               	beq @ls				; (with the zero, more than 65535)
   246  6945 840c               	sty d3
   247  6947 640e               	stz d3+2
   248  6949 c8                 	iny
   249  694a 8400               	sty d0
   250  694c 6402               	stz d0+2
   251  694e d42ad428           	+PUSH32 a2
   252  6952 d40ed40c           	+PUSH32 d3
   253  6956 20797b             	jsr talloc			; -> A0
   254  6959 68850c68850e       	+POP32 d3
   255  695f 68852868852a       	+POP32 a2
   256  6965 a5208534a5228536   	+MOV32 a0,a5
   257  696d a00000             	ldy #0
   258  6970 e220               	+A8
   259                          @cl:
   260  6972 c40c               	cpy d3
   261  6974 f00d               	beq @ce
   262  6976 b728               	lda [a2],y
   263  6978 c909               	cmp #9
   264  697a d002               	bne @cs
   265  697c a920               	lda #' '
   266                          @cs:
   267  697e 9720               	sta [a0],y
   268  6980 c8                 	iny
   269  6981 80ef               	bra @cl
   270                          @ce:
   271  6983 a900               	lda #0
   272  6985 9720               	sta [a0],y
   273  6987 c220               	+A16
   274  6989 18a528650c8528a5...	+ADD32 d3,a2
   275  6996 a0d407a5289738c8...	+STD32 a2,D_INGP		; (at the end of this line)
   276  69a3 a73429ff00         	+GETC a5
   277  69a8 8500               	sta d0
   278  69aa 6402               	stz d0+2
   279  69ac 20fc0f             	jsr isdigit
   280  69af 9003               	bcc @dg
   281  69b1 4c186a             	jmp @nonum
   282                          @dg:
   283                          	; the same as a line typed in
   284  69b4 208405             	jsr linenum
   285  69b7 a500851ca502851e   	+MOV32 d0,d7
   286  69bf 20a30f             	jsr skipsp
   287  69c2 a90003             	lda #D_CRUNCH
   288  69c5 a22400             	ldx #a1
   289  69c8 201068             	jsr pk_lea
   290  69cb 201d11             	jsr crunch
   291  69ce a5248518a526851a   	+MOV32 a1,d6
   292  69d6 a90003             	lda #D_CRUNCH
   293  69d9 a22000             	ldx #a0
   294  69dc 201068             	jsr pk_lea
   295  69df 38a518e5208518a5...	+SUB32 a0,d6
   296  69ec a51ac90000d005a5...	+CMPI32 1,d6
   297  69f8 d004               	bne @ins
   298  69fa 6418641a           	+CLR32 d6			; just a number: delete that line
   299                          @ins:
   300  69fe 20400b             	jsr edit_line
   301  6a01 20db0c             	jsr clear_all
   302  6a04 a0d807             	ldy #D_INGN
   303  6a07 20716a             	jsr pk_incd
   304  6a0a a0d407b7388528c8...	+LDD32 D_INGP,a2
   305  6a17 60                 	rts
   306                          @nonum:
   307  6a18 20806a             	jsr pk_clr
   308  6a1b 20190e             	jsr pstr
   309  6a1e 4c696e652000       	!tx "Line ",0
   310  6a24 64006402           	+CLR32 d0
   311  6a28 a0dc07b7388504c8...	+LDD32 D_INGL,d1
   312  6a35 20f20e             	jsr pint
   313  6a38 20190e             	jsr pstr
   314  6a3b 206f662074686520...	!tx " of the text has no line number: ",0
   315  6a5d a5348520a5368522   	+MOV32 a5,a0
   316  6a65 20480e             	jsr puts
   317  6a68 20fc0d             	jsr crlf
   318  6a6b a900004ce31c       	+ERROR E_SN
   319                          
   320                          ; the long at D_x(A6) (Y = x) plus one
   321                          pk_incd:
   322  6a71 b738               	lda [a6],y
   323  6a73 1a                 	inc
   324  6a74 9738               	sta [a6],y
   325  6a76 d007               	bne @r
   326  6a78 c8                 	iny
   327  6a79 c8                 	iny
   328  6a7a b738               	lda [a6],y
   329  6a7c 1a                 	inc
   330  6a7d 9738               	sta [a6],y
   331                          @r:
   332  6a7f 60                 	rts
   333                          
   334                          ; the program has changed: clear the variables, can't CONTinue
   335                          pk_clr:
   336  6a80 20db0c             	jsr clear_all
   337  6a83 a04000a900009738...	+CLRD32 D_CONTPTR
   338  6a8f 60                 	rts
   339                          
   340                          ; print D1 (unsigned), then " lines", a new line, and back to Ready
   341                          pk_lines:
   342  6a90 64006402           	+CLR32 d0
   343  6a94 20f20e             	jsr pint
   344  6a97 20190e             	jsr pstr
   345  6a9a 206c696e65730d00   	!tx " lines",13,0
   346  6aa2 4c6004             	jmp ready			; (the program has changed: anything running stops)
   347                          
   348                          ; ---------------------------------------------------------------- PACK, UNPACK
   349                          
   350                          ; a big endian long at A0 (any address) -> D0, A0 after it
   351                          getlong:
   352  6aa5 a00200             	ldy #2
   353  6aa8 b720               	lda [a0],y
   354  6aaa eb                 	xba
   355  6aab 8500               	sta d0
   356  6aad a720               	lda [a0]
   357  6aaf eb                 	xba
   358  6ab0 8502               	sta d0+2
   359  6ab2 18a5206904008520...	+ADDI32 4,a0
   360  6ac1 60                 	rts
   361                          ; D0 as a big endian long at A1 (any address), A1 after it. keeps D0
   362                          putlong:
   363  6ac2 a502               	lda d0+2
   364  6ac4 eb                 	xba
   365  6ac5 8724               	sta [a1]
   366  6ac7 a00200             	ldy #2
   367  6aca a500               	lda d0
   368  6acc eb                 	xba
   369  6acd 9724               	sta [a1],y
   370  6acf 18a5246904008524...	+ADDI32 4,a1
   371  6ade 60                 	rts
   372                          
   373                          ; the sum of D1 bytes at A0 -> D0 (a byte sum: the same whichever way round the words
   374                          ; and longs are). changes A0, D1
   375                          cksum:
   376  6adf 64006402           	+CLR32 d0
   377  6ae3 a00000             	ldy #0
   378                          @l:
   379  6ae6 a5040506           	+TST32 d1
   380  6aea f01d               	beq @r
   381  6aec b720               	lda [a0],y
   382  6aee 29ff00             	and #$00ff
   383  6af1 18                 	clc
   384  6af2 6500               	adc d0
   385  6af4 8500               	sta d0
   386  6af6 9002               	bcc @n
   387  6af8 e602               	inc d0+2
   388                          @n:
   389  6afa c8                 	iny
   390  6afb d002               	bne @d
   391  6afd e622               	inc a0+2			; on to the next 64K
   392                          @d:
   393  6aff a504d002c606c604   	+DEC32 d1
   394  6b07 80dd               	bra @l
   395                          @r:
   396  6b09 60                 	rts
   397                          
   398                          ; print D1 as decimal, then " ($hex)"
   399                          pdechex:
   400  6b0a d406d404           	+PUSH32 d1
   401  6b0e 64006402           	+CLR32 d0
   402  6b12 20f20e             	jsr pint
   403  6b15 20190e             	jsr pstr
   404  6b18 20282400           	!tx " ($",0
   405  6b1c 688504688506       	+POP32 d1
   406  6b22 a90100             	lda #1
   407  6b25 20fc67             	jsr pk_hex
   408  6b28 a92900             	lda #')'
   409  6b2b 8500               	sta d0
   410  6b2d 4c5f0d             	jmp putc
   411                          
   412                          ; one line header from A0 to A1 with its words and long the other way round (A0 = A1
   413                          ; is fine): little endian <-> big endian. -> X = the length word as it was at A0, A =
   414                          ; that word swapped
   415                          pk_swl:
   416  6b30 a00400             	ldy #4
   417  6b33 b720               	lda [a0],y
   418  6b35 eb                 	xba
   419  6b36 48                 	pha
   420  6b37 a00200             	ldy #2
   421  6b3a b720               	lda [a0],y
   422  6b3c eb                 	xba
   423  6b3d a00400             	ldy #4
   424  6b40 9724               	sta [a1],y			; (the high and low words change places too)
   425  6b42 68                 	pla
   426  6b43 a00200             	ldy #2
   427  6b46 9724               	sta [a1],y
   428  6b48 a720               	lda [a0]
   429  6b4a aa                 	tax
   430  6b4b eb                 	xba
   431  6b4c 8724               	sta [a1]
   432  6b4e 60                 	rts
   433                          
   434                          ; the line headers from A0 to A1 (the text is already there), up to the zero word.
   435                          ; Carry set: A0 is little endian (PACK); clear: A0 is big endian (UNPACK). A0 ends at
   436                          ; the zero word
   437                          pk_conv:
   438  6b4f 08                 	php
   439                          @l:
   440  6b50 a720               	lda [a0]
   441  6b52 f01e               	beq @d
   442  6b54 20306b             	jsr pk_swl
   443  6b57 28                 	plp
   444  6b58 08                 	php
   445  6b59 9001               	bcc @a
   446  6b5b 8a                 	txa
   447                          @a:
   448  6b5c 48                 	pha
   449  6b5d 18                 	clc
   450  6b5e 6520               	adc a0
   451  6b60 8520               	sta a0
   452  6b62 9002               	bcc @b
   453  6b64 e622               	inc a0+2
   454                          @b:
   455  6b66 68                 	pla
   456  6b67 18                 	clc
   457  6b68 6524               	adc a1
   458  6b6a 8524               	sta a1
   459  6b6c 90e2               	bcc @l
   460  6b6e e626               	inc a1+2
   461  6b70 80de               	bra @l
   462                          @d:
   463  6b72 28                 	plp
   464  6b73 60                 	rts
   465                          
   466                          ; PACK address: the program, packed (see PACKVER) at address
   467                          st_pack:
   468  6b74 204280             	jsr evaladdr
   469  6b77 a5048524a5068526   	+MOV32 d1,a1			; where
   470  6b7f 20a86b             	jsr pklen
   471                          	; it has to be in RAM, not in the stack's low memory, not in BASIC's own block
   472  6b82 20c066             	jsr memrange
   473  6b85 d426d424           	+PUSH32 a1
   474  6b89 20e96b             	jsr packto
   475  6b8c 688514688516       	+POP32 d5
   476  6b92 20190e             	jsr pstr
   477  6b95 5061636b65642000   	!tx "Packed ",0
   478  6b9d 4ccf67             	jmp pk_tail
   479                          pk_sig:
   480  6ba0 494d4c4250524f47   	!tx "IMLBPROG"
   481                          
   482                          ; D3.L = the program's lines' length (with the zero word), D4.L = the length of a pack of
   483                          ; them. Keeps the rest
   484                          pklen:
   485  6ba8 a01000b738850cc8...	+LDD32 D_PRGEND,d3
   486  6bb5 18a50c6902c0850c...	+ADDI32 2-D_SIZE,d3
   487  6bc4 38a50ce538850ca5...	+SUB32 a6,d3
   488  6bd1 a50c8510a50e8512   	+MOV32 d3,d4
   489  6bd9 18a5106914008510...	+ADDI32 PK_HDR,d4
   490  6be8 60                 	rts
   491                          
   492                          ; pack the program (D3 from pklen) at A1: the header, then the lines, their headers big
   493                          ; endian as the 68000 has them. Keeps D3-D7/A2-A6
   494                          packto:
   495  6be9 d426d424           	+PUSH32 a1
   496  6bed a00600             	ldy #6
   497                          @s:
   498  6bf0 b9a06b             	lda pk_sig,y
   499  6bf3 9724               	sta [a1],y
   500  6bf5 88                 	dey
   501  6bf6 88                 	dey
   502  6bf7 10f7               	bpl @s
   503  6bf9 18a5246908008524...	+ADDI32 8,a1
   504  6c08 a901008500a90000...	+LDI32 PACKVER,d0
   505  6c12 20c26a             	jsr putlong
   506  6c15 a50c8500a50e8502   	+MOV32 d3,d0
   507  6c1d 20c26a             	jsr putlong
   508  6c20 200a68             	jsr pk_first
   509  6c23 a50c8504a50e8506   	+MOV32 d3,d1
   510  6c2b 20df6a             	jsr cksum
   511  6c2e 20c26a             	jsr putlong
   512  6c31 200a68             	jsr pk_first			; the lines
   513  6c34 a50c8500a50e8502   	+MOV32 d3,d0
   514  6c3c 20b97b             	jsr copyb
   515                          	; their headers big endian, as the 68000 has them
   516  6c3f a301               	lda 1,s
   517  6c41 8524               	sta a1
   518  6c43 a303               	lda 3,s
   519  6c45 8526               	sta a1+2
   520  6c47 18a5246914008524...	+ADDI32 PK_HDR,a1
   521  6c56 200a68             	jsr pk_first
   522  6c59 38                 	sec
   523  6c5a 204f6b             	jsr pk_conv
   524  6c5d 68                 	pla
   525  6c5e 68                 	pla
   526  6c5f 60                 	rts
   527                          
   528                          ; UNPACK address: replace the program with the one packed at address (the variables
   529                          ; are cleared). Everything is checked before the program is touched
   530                          st_unpack:
   531  6c60 204280             	jsr evaladdr
   532  6c63 a5048528a506852a   	+MOV32 d1,a2			; the pack
   533  6c6b a90000851ca92000...	+LDI32 X1CEND,d7		; (it can be anywhere in memory)
   534  6c75 20906c             	jsr unpackfrom
   535  6c78 20190e             	jsr pstr
   536  6c7b 556e7061636b6564...	!tx "Unpacked ",0
   537  6c85 a5148504a5168506   	+MOV32 d5,d1
   538  6c8d 4c906a             	jmp pk_lines
   539                          
   540                          ; replace the program with the pack at A2, which can't go past D7 (the variables are
   541                          ; cleared, the files closed) -> D5.L = the lines. Everything is checked before the program
   542                          ; is touched: Not a packed program, Packed by another BASIC version, Out of memory
   543                          unpackfrom:
   544  6c90 a5288500a52a8502   	+MOV32 a2,d0
   545  6c98 18a5006914008500...	+ADDI32 PK_HDR,d0
   546  6ca7 a502c51ed004a500...	+CMP32 d7,d0
   547  6cb1 f002               	beq +
   548  6cb3 b03c               	bcs @np
   549                          +
   550  6cb5 a00600             	ldy #6
   551                          @s:
   552  6cb8 b728               	lda [a2],y
   553  6cba d9a06b             	cmp pk_sig,y
   554  6cbd d032               	bne @np
   555  6cbf 88                 	dey
   556  6cc0 88                 	dey
   557  6cc1 10f5               	bpl @s
   558  6cc3 a5288520a52a8522   	+MOV32 a2,a0
   559  6ccb 18a5206908008520...	+ADDI32 8,a0
   560  6cda 20a56a             	jsr getlong
   561  6cdd a502c90000d005a5...	+CMPI32 PACKVER,d0
   562  6ce9 f012               	beq @v
   563  6ceb a91f004ce31c       	+ERROR E_PV
   564                          @np:
   565  6cf1 a91e004ce31c       	+ERROR E_NP
   566                          @om:
   567  6cf7 a901004ce31c       	+ERROR E_OM
   568                          @v:
   569  6cfd 20a56a             	jsr getlong
   570  6d00 a500850ca502850e   	+MOV32 d0,d3			; the lines' length
   571  6d08 20a56a             	jsr getlong
   572  6d0b a5008510a5028512   	+MOV32 d0,d4			; their checksum
   573                          	; a sensible length that fits (with room to spare) in this block
   574  6d13 a50ec90000d005a5...	+CMPI32 2,d3			; (2: an empty program, just the zero word)
   575  6d1f 90d0               	bcc @np
   576  6d21 a50c               	lda d3
   577  6d23 4a                 	lsr
   578  6d24 b0cb               	bcs @np
   579  6d26 a5288500a52a8502   	+MOV32 a2,d0
   580  6d2e 18a5006914008500...	+ADDI32 PK_HDR,d0
   581  6d3d 18a500650c8500a5...	+ADD32 d3,d0
   582  6d4a a502c51ed004a500...	+CMP32 d7,d0
   583  6d54 f002               	beq +
   584  6d56 b099               	bcs @np
   585                          +
   586  6d58 a90044             	lda #D_SIZE+1024
   587  6d5b a22000             	ldx #a0
   588  6d5e 201068             	jsr pk_lea
   589  6d61 18a520650c8520a5...	+ADD32 d3,a0
   590  6d6e a00c00b7388540c8...	+LDD32 D_MEMTOP,t0
   591  6d7b a522c542d004a520...	+CMP32 t0,a0
   592  6d85 9003               	bcc @o1
   593  6d87 4cf76c             	jmp @om
   594                          @o1:
   595  6d8a 20ba6e             	jsr pk_pkl			; A0 = the pack's lines
   596  6d8d a50c8504a50e8506   	+MOV32 d3,d1
   597  6d95 20df6a             	jsr cksum
   598  6d98 a502c512d004a500...	+CMP32 d4,d0
   599  6da2 f003               	beq @c1
   600  6da4 4cf16c             	jmp @np
   601                          @c1:
   602                          	; the lines: each one's length is even and big enough, the numbers go up, the
   603                          	; text ends with a zero, and the zero word comes right at the end
   604  6da7 20ba6e             	jsr pk_pkl			; this line
   605  6daa a520852ca522852e   	+MOV32 a0,a3
   606  6db2 18a52c650c852ca5...	+ADD32 d3,a3
   607  6dbf 38a52ce90200852c...	+SUBI32 2,a3			; where the zero word has to be
   608  6dce 64146416           	+CLR32 d5			; lines
   609  6dd2 6418641a           	+CLR32 d6			; the next number has to be at least this
   610                          @ln:
   611  6dd6 a720               	lda [a0]			; the length (big endian)
   612  6dd8 eb                 	xba
   613  6dd9 8500               	sta d0
   614  6ddb 6402               	stz d0+2
   615  6ddd a500               	lda d0				; (xba sets Z from 8 bits only)
   616  6ddf d003               	bne @nz
   617  6de1 4c6d6e             	jmp @end
   618                          @nz:
   619  6de4 4a                 	lsr
   620  6de5 b072               	bcs @np2
   621  6de7 a500               	lda d0
   622  6de9 c90700             	cmp #LH+1
   623  6dec 906b               	bcc @np2
   624  6dee a5208524a5228526   	+MOV32 a0,a1
   625  6df6 18a52465008524a5...	+ADD32 d0,a1			; the next line
   626  6e03 a526c52ed004a524...	+CMP32 a3,a1
   627  6e0d f002               	beq @in
   628  6e0f b048               	bcs @np2
   629                          @in:
   630  6e11 a00200             	ldy #2				; the number (big endian)
   631  6e14 b720               	lda [a0],y
   632  6e16 eb                 	xba
   633  6e17 8506               	sta d1+2
   634  6e19 a00400             	ldy #4
   635  6e1c b720               	lda [a0],y
   636  6e1e eb                 	xba
   637  6e1f 8504               	sta d1
   638  6e21 a506c9ffffd005a5...	+CMPI32 DIRECT,d1
   639  6e2d b02a               	bcs @np2
   640  6e2f a506c51ad004a504...	+CMP32 d6,d1
   641  6e39 901e               	bcc @np2
   642  6e3b a5048518a506851a   	+MOV32 d1,d6
   643  6e43 e618d002e61a       	+INC32 d6
   644  6e49 a400               	ldy d0				; the text's zero (or the padding after it)
   645  6e4b 88                 	dey
   646  6e4c 88                 	dey
   647  6e4d b720               	lda [a0],y
   648  6e4f 8900ff             	bit #$ff00
   649  6e52 f008               	beq @zok
   650  6e54 89ff00             	bit #$00ff
   651  6e57 f003               	beq @zok
   652                          @np2:
   653  6e59 4cf16c             	jmp @np
   654                          @zok:
   655  6e5c e614d002e616       	+INC32 d5
   656  6e62 a5248520a5268522   	+MOV32 a1,a0
   657  6e6a 4cd66d             	jmp @ln
   658                          @end:
   659  6e6d a522c52ed004a520...	+CMP32 a3,a0
   660  6e77 d0e0               	bne @np2
   661                          	; all good: in it goes
   662  6e79 d416d414           	+PUSH32 d5
   663  6e7d 20ba6e             	jsr pk_pkl
   664  6e80 a90040             	lda #D_SIZE
   665  6e83 a22400             	ldx #a1
   666  6e86 201068             	jsr pk_lea
   667  6e89 a50c8500a50e8502   	+MOV32 d3,d0
   668  6e91 20e158             	jsr movebytes
   669  6e94 200a68             	jsr pk_first			; the headers little endian
   670  6e97 a5208524a5228526   	+MOV32 a0,a1
   671  6e9f 18                 	clc
   672  6ea0 204f6b             	jsr pk_conv
   673  6ea3 a01000a5209738c8...	+STD32 a0,D_PRGEND		; (the zero word)
   674  6eb0 20806a             	jsr pk_clr
   675  6eb3 688514688516       	+POP32 d5
   676  6eb9 60                 	rts
   677                          
   678                          ; A0 = the pack's lines (A2 + PK_HDR)
   679                          pk_pkl:
   680  6eba a5288520a52a8522   	+MOV32 a2,a0
   681  6ec2 18a5206914008520...	+ADDI32 PK_HDR,a0
   682  6ed1 60                 	rts
   683                          
   684                          ; ---------------------------------------------------------------- big ellipses
   685                          
   686                          ; FACC (or FARG) = ((the long at X) op (the long at Y)) / 2, op: carry clear +, set -;
   687                          ; then stored at D_xxx(A6), A = xxx
   688                          pk_eh:
   689  6ed2 48                 	pha
   690  6ed3 08                 	php
   691  6ed4 5a                 	phy
   692  6ed5 20f96e             	jsr pk_ldx
   693  6ed8 20e471             	jsr bf_ldi
   694  6edb fa                 	plx
   695  6edc 20f96e             	jsr pk_ldx
   696  6edf 20e971             	jsr bf_argi
   697  6ee2 a20400             	ldx #FP_ADD-FP_INIT
   698  6ee5 28                 	plp
   699  6ee6 9001               	bcc @a
   700  6ee8 e8                 	inx				; FP_SUB
   701                          @a:
   702  6ee9 203972             	jsr pk_fx
   703  6eec 202d72             	jsr bf_half
   704  6eef 68                 	pla
   705  6ef0 a22c00             	ldx #a3
   706  6ef3 201068             	jsr pk_lea
   707  6ef6 4c1572             	jmp bf_st
   708                          
   709                          ; D1 = the pseudo register at X
   710                          pk_ldx:
   711  6ef9 b500               	lda 0,x
   712  6efb 8504               	sta d1
   713  6efd b502               	lda 2,x
   714  6eff 8506               	sta d1+2
   715  6f01 60                 	rts
   716                          
   717                          ; A1-A4 = the four D_E.. addresses from pk_etab+Y (Y = 0 rows, 8 columns)
   718                          pk_ld4:
   719  6f02 a22400             	ldx #a1
   720                          @l:
   721  6f05 b9176f             	lda pk_etab,y
   722  6f08 201068             	jsr pk_lea
   723  6f0b c8                 	iny
   724  6f0c c8                 	iny
   725  6f0d e8                 	inx
   726  6f0e e8                 	inx
   727  6f0f e8                 	inx
   728  6f10 e8                 	inx
   729  6f11 e03400             	cpx #a1+16
   730  6f14 d0ef               	bne @l
   731  6f16 60                 	rts
   732                          pk_etab:
   733  6f17 a007b8079407ac07   	!word D_ECY, D_EB, D_ECX, D_EA	; rows
   734  6f1f 9407ac07a007b807   	!word D_ECX, D_EA, D_ECY, D_EB	; columns
   735                          
   736                          ; is the loop over: the pseudo register at X (not negative) >= A (the screen size), or
   737                          ; greater than D0 (signed)? carry set if so
   738                          pk_lim:
   739  6f27 8540               	sta t0
   740  6f29 b502               	lda 2,x
   741  6f2b d016               	bne @y
   742  6f2d b500               	lda 0,x
   743  6f2f c540               	cmp t0
   744  6f31 b010               	bcs @y
   745  6f33 38                 	sec
   746  6f34 a500               	lda d0
   747  6f36 f500               	sbc 0,x
   748  6f38 a502               	lda d0+2
   749  6f3a f502               	sbc 2,x
   750  6f3c 5003               	bvc @v
   751  6f3e 490080             	eor #$8000
   752                          @v:
   753  6f41 0a                 	asl				; carry = the sign of D0 - it
   754  6f42 60                 	rts
   755                          @y:
   756  6f43 38                 	sec
   757  6f44 60                 	rts
   758                          
   759                          ; an ellipse in the rectangle D2-D5 (in order) more than 512 pixels across: worked out a
   760                          ; row (and, for the outline, a column) at a time on the screen, with floats. D6 = fill
   761                          ; (stack, after the pushes: D2 at 1,s, D3 5, D4 9, D5 13, D6 17, D7 21)
   762                          bigellipse:
   763  6f45 a50ac512d004a508...	+CMP32 d4,d2
   764  6f4f d003               	bne @w
   765  6f51 4c7d45             	jmp dline			; no width: a line (D4 = D2 already)
   766                          @w:
   767  6f54 a50ec516d004a50c...	+CMP32 d5,d3
   768  6f5e d003               	bne @h
   769  6f60 4cd144             	jmp hline			; no height
   770                          @h:
   771  6f63 d41ed41c           	+PUSH32 d7
   772  6f67 d41ad418           	+PUSH32 d6
   773  6f6b d416d414           	+PUSH32 d5
   774  6f6f d412d410           	+PUSH32 d4
   775  6f73 d40ed40c           	+PUSH32 d3
   776  6f77 d40ad408           	+PUSH32 d2
   777                          	; the middle and the half sizes
   778  6f7b a20800             	ldx #d2
   779  6f7e a01000             	ldy #d4
   780  6f81 a99407             	lda #D_ECX
   781  6f84 18                 	clc
   782  6f85 20d26e             	jsr pk_eh
   783  6f88 a21000             	ldx #d4
   784  6f8b a00800             	ldy #d2
   785  6f8e a9ac07             	lda #D_EA
   786  6f91 38                 	sec
   787  6f92 20d26e             	jsr pk_eh
   788  6f95 a20c00             	ldx #d3
   789  6f98 a01400             	ldy #d5
   790  6f9b a9a007             	lda #D_ECY
   791  6f9e 18                 	clc
   792  6f9f 20d26e             	jsr pk_eh
   793  6fa2 a21400             	ldx #d5
   794  6fa5 a00c00             	ldy #d3
   795  6fa8 a9b807             	lda #D_EB
   796  6fab 38                 	sec
   797  6fac 20d26e             	jsr pk_eh
   798                          	; the rows on the screen: x = middle +- a * sqrt(1 - ((y - middle) / b)^2)
   799  6faf a305               	lda 5,s
   800  6fb1 850c               	sta d3
   801  6fb3 a307               	lda 7,s
   802  6fb5 850e               	sta d3+2
   803  6fb7 1004               	bpl @rl
   804  6fb9 640c640e           	+CLR32 d3
   805                          @rl:
   806  6fbd a30d               	lda 13,s
   807  6fbf 8500               	sta d0
   808  6fc1 a30f               	lda 15,s
   809  6fc3 8502               	sta d0+2
   810  6fc5 a0e601b738         	+LDD D_GH
   811  6fca a20c00             	ldx #d3
   812  6fcd 20276f             	jsr pk_lim
   813  6fd0 b044               	bcs @rd
   814  6fd2 a50c8504a50e8506   	+MOV32 d3,d1
   815  6fda a00000             	ldy #0
   816  6fdd 20026f             	jsr pk_ld4
   817  6fe0 20af70             	jsr bf_span			; -> D2, D4 (or N set: no span)
   818  6fe3 3029               	bmi @rn
   819  6fe5 a315               	lda 21,s			; the color
   820  6fe7 851c               	sta d7
   821  6fe9 a317               	lda 23,s
   822  6feb 851e               	sta d7+2
   823  6fed a311               	lda 17,s			; fill?
   824  6fef 0313               	ora 19,s
   825  6ff1 d018               	bne @rf
   826  6ff3 203c44             	jsr pset
   827  6ff6 a508               	lda d2				; exg d2,d4
   828  6ff8 a610               	ldx d4
   829  6ffa 8510               	sta d4
   830  6ffc 8608               	stx d2
   831  6ffe a50a               	lda d2+2
   832  7000 a612               	ldx d4+2
   833  7002 8512               	sta d4+2
   834  7004 860a               	stx d2+2
   835  7006 203c44             	jsr pset
   836  7009 8003               	bra @rn
   837                          @rf:
   838  700b 20d144             	jsr hline
   839                          @rn:
   840  700e e60cd002e60e       	+INC32 d3
   841  7014 80a7               	bra @rl
   842                          @rd:
   843  7016 a311               	lda 17,s
   844  7018 0313               	ora 19,s
   845  701a d06e               	bne @done
   846                          	; the outline needs the columns too (where it's steep, rows leave gaps)
   847  701c a301               	lda 1,s
   848  701e 8508               	sta d2
   849  7020 a303               	lda 3,s
   850  7022 850a               	sta d2+2
   851  7024 1004               	bpl @cl
   852  7026 6408640a           	+CLR32 d2
   853                          @cl:
   854  702a a309               	lda 9,s
   855  702c 8500               	sta d0
   856  702e a30b               	lda 11,s
   857  7030 8502               	sta d0+2
   858  7032 a0e401b738         	+LDD D_GW
   859  7037 a20800             	ldx #d2
   860  703a 20276f             	jsr pk_lim
   861  703d b04b               	bcs @done
   862  703f a5088504a50a8506   	+MOV32 d2,d1
   863  7047 d40ad408           	+PUSH32 d2
   864  704b a00800             	ldy #8
   865  704e 20026f             	jsr pk_ld4
   866  7051 20af70             	jsr bf_span			; -> D2, D4: the top and bottom
   867  7054 3026               	bmi @cn
   868  7056 a508850ca50a850e   	+MOV32 d2,d3
   869  705e a301               	lda 1,s
   870  7060 8508               	sta d2
   871  7062 a303               	lda 3,s
   872  7064 850a               	sta d2+2
   873  7066 a319               	lda 25,s
   874  7068 851c               	sta d7
   875  706a a31b               	lda 27,s
   876  706c 851e               	sta d7+2
   877  706e 203c44             	jsr pset
   878  7071 a510850ca512850e   	+MOV32 d4,d3
   879  7079 203c44             	jsr pset
   880                          @cn:
   881  707c 68850868850a       	+POP32 d2
   882  7082 e608d002e60a       	+INC32 d2
   883  7088 80a0               	bra @cl
   884                          @done:
   885  708a 68850868850a       	+POP32 d2
   886  7090 68850c68850e       	+POP32 d3
   887  7096 688510688512       	+POP32 d4
   888  709c 688514688516       	+POP32 d5
   889  70a2 68851868851a       	+POP32 d6
   890  70a8 68851c68851e       	+POP32 d7
   891  70ae 60                 	rts
   892                          
   893                          ; for row (or column) D1 of an ellipse with middle (A1) and half size (A2) that way,
   894                          ; and middle (A3) and half size (A4) the other way: the two ends of the span across it
   895                          ; -> D2, D4 (clamped to -1..32767). N set (D0 = -1) if it doesn't reach that row. keeps
   896                          ; D3, D5-D7, A1-A4
   897                          bf_span:
   898  70af d42ed42c           	+PUSH32 a3			; the other middle
   899  70b3 20e471             	jsr bf_ldi			; ((D1 - middle) / half) ^ 2
   900  70b6 a5248520a5268522   	+MOV32 a1,a0
   901  70be 20fd71             	jsr bf_arg
   902  70c1 a20500             	ldx #FP_SUB-FP_INIT
   903  70c4 203972             	jsr pk_fx
   904  70c7 a5288520a52a8522   	+MOV32 a2,a0
   905  70cf 20fd71             	jsr bf_arg
   906  70d2 a20300             	ldx #FP_DIV-FP_INIT
   907  70d5 203972             	jsr pk_fx
   908  70d8 a9e0fc8520a91b00...	+LDI32 FPACC,a0
   909  70e2 20fd71             	jsr bf_arg
   910  70e5 a20200             	ldx #FP_MUL-FP_INIT
   911  70e8 203972             	jsr pk_fx
   912  70eb 20c571             	jsr pk_stet
   913  70ee a92100             	lda #X+1			; 1 - that
   914  70f1 a20000             	ldx #0
   915  70f4 203c72             	jsr pk_fv
   916  70f7 20d071             	jsr pk_aret
   917  70fa a20500             	ldx #FP_SUB-FP_INIT
   918  70fd 203972             	jsr pk_fx
   919  7100 a21300             	ldx #FP_CLASS-FP_INIT
   920  7103 203972             	jsr pk_fx
   921  7106 e220               	+A8
   922  7108 afbffc1b           	lda FPCOND
   923  710c c220               	+A16
   924  710e 290200             	and #2
   925  7111 d047               	bne @none			; negative: the ellipse doesn't reach this far
   926  7113 a92100             	lda #X+1			; sqrt * the other half: how far either side
   927  7116 a21200             	ldx #FP_FUNC-FP_INIT
   928  7119 203c72             	jsr pk_fv
   929  711c a5308520a5328522   	+MOV32 a4,a0
   930  7124 20fd71             	jsr bf_arg
   931  7127 a20200             	ldx #FP_MUL-FP_INIT
   932  712a 203972             	jsr pk_fx
   933  712d 20c571             	jsr pk_stet
   934  7130 a20500             	ldx #FP_SUB-FP_INIT		; other middle - that
   935  7133 206e71             	jsr pk_end
   936  7136 a5048508a506850a   	+MOV32 d1,d2
   937  713e a20400             	ldx #FP_ADD-FP_INIT		; other middle + that
   938  7141 206e71             	jsr pk_end
   939  7144 a5048510a5068512   	+MOV32 d1,d4
   940  714c 68852c68852e       	+POP32 a3
   941  7152 64006402           	+CLR32 d0
   942  7156 a90000             	lda #0
   943  7159 60                 	rts
   944                          @none:
   945  715a 68852c68852e       	+POP32 a3
   946  7160 a9ffff8500a9ffff...	+LDI32 -1,d0
   947  716a a9ffff             	lda #$ffff
   948  716d 60                 	rts
   949                          
   950                          ; (bf_span) FACC = the other middle (pushed by bf_span) op D_ET (X = op) -> D1
   951                          pk_end:
   952  716e da                 	phx
   953  716f a305               	lda 5,s
   954  7171 8520               	sta a0
   955  7173 a307               	lda 7,s
   956  7175 8522               	sta a0+2
   957  7177 a9e0fc852ca91b00...	+LDI32 FPACC,a3
   958  7181 202774             	jsr fcopy
   959  7184 20d071             	jsr pk_aret
   960  7187 fa                 	plx
   961  7188 203972             	jsr pk_fx
   962                          	; fall into bf_int
   963                          
   964                          ; FACC rounded -> D1, clamped to -1..32767 (off the screen either way)
   965                          bf_int:
   966  718b a92700             	lda #X+7
   967  718e a21200             	ldx #FP_FUNC-FP_INIT
   968  7191 203c72             	jsr pk_fv
   969  7194 a21400             	ldx #FP_ISAVEC-FP_INIT
   970  7197 203972             	jsr pk_fx
   971  719a 20c074             	jsr rdfpint
   972  719d a502               	lda d0+2
   973  719f 300e               	bmi @neg
   974  71a1 0500               	ora d0
   975  71a3 0506               	ora d1+2
   976  71a5 d013               	bne @big
   977  71a7 a504               	lda d1
   978  71a9 c90080             	cmp #32768
   979  71ac b00c               	bcs @big
   980  71ae 60                 	rts
   981                          @neg:
   982  71af a9ffff8504a9ffff...	+LDI32 -1,d1
   983  71b9 60                 	rts
   984                          @big:
   985  71ba a9ff7f8504a90000...	+LDI32 32767,d1
   986  71c4 60                 	rts
   987                          
   988                          ; D_ET(A6) = FACC; FARG = D_ET(A6)
   989                          pk_stet:
   990  71c5 a9c407             	lda #D_ET
   991  71c8 a22c00             	ldx #a3
   992  71cb 201068             	jsr pk_lea
   993  71ce 8045               	bra bf_st
   994                          pk_aret:
   995  71d0 a9c407             	lda #D_ET
   996  71d3 a22000             	ldx #a0
   997  71d6 201068             	jsr pk_lea
   998  71d9 8022               	bra bf_arg
   999                          
  1000                          ; A = the sign of D1 as a word ($0000 or $ffff)
  1001                          pk_sgn:
  1002  71db a90000             	lda #0
  1003  71de a606               	ldx d1+2
  1004  71e0 1001               	bpl @r
  1005  71e2 3a                 	dec
  1006                          @r:
  1007  71e3 60                 	rts
  1008                          
  1009                          ; D1 (32 bits, signed) -> FACC / FARG (D0 = its sign; keeps D1)
  1010                          bf_ldi:
  1011  71e4 a92000             	lda #X
  1012  71e7 8003               	bra pk_ild
  1013                          bf_argi:
  1014  71e9 a96000             	lda #XA
  1015                          pk_ild:
  1016  71ec 48                 	pha
  1017  71ed 20db71             	jsr pk_sgn
  1018  71f0 8500               	sta d0
  1019  71f2 8502               	sta d0+2
  1020  71f4 20a774             	jsr wrfpint
  1021  71f7 68                 	pla
  1022  71f8 a20700             	ldx #FP_ILOAD-FP_INIT
  1023  71fb 803f               	bra pk_fv
  1024                          ; FARG = the float at A0
  1025                          bf_arg:
  1026  71fd d42ed42c           	+PUSH32 a3
  1027  7201 a9f0fc852ca91b00...	+LDI32 FPARG,a3
  1028  720b 202774             	jsr fcopy
  1029  720e 68852c68852e       	+POP32 a3
  1030  7214 60                 	rts
  1031                          ; the float at A3 = FACC
  1032                          bf_st:
  1033  7215 d422d420           	+PUSH32 a0
  1034  7219 a9e0fc8520a91b00...	+LDI32 FPACC,a0
  1035  7223 202774             	jsr fcopy
  1036  7226 688520688522       	+POP32 a0
  1037  722c 60                 	rts
  1038                          ; FACC = FACC / 2
  1039                          bf_half:
  1040  722d a96200             	lda #XA+2
  1041  7230 a20000             	ldx #0
  1042  7233 203c72             	jsr pk_fv
  1043  7236 a20300             	ldx #FP_DIV-FP_INIT
  1044                          	; fall into pk_fx
  1045                          
  1046                          ; an FP command: A (8 bits) to FP_INIT+X; pk_fx sends X (FACC, 80 bit)
  1047                          pk_fx:
  1048  7239 a92000             	lda #X
  1049                          pk_fv:
  1050  723c e220               	+A8
  1051  723e 9f40fc1b           	sta FP_INIT,x
  1052  7242 c220               	+A16
  1053  7244 60                 	rts
  1054                          
  1055                          
  1056                          ; ---------------------------------------------------------------- DRAWTEXT, TEXTWIDTH
  1057                          
  1058                          ; A1 = the glyph in "font" of character A (not in the font: the box)
  1059                          pk_glyph:
  1060  7245 38                 	sec
  1061  7246 e92000             	sbc #32
  1062  7249 9005               	bcc @box
  1063  724b c95f00             	cmp #95
  1064  724e 9003               	bcc @g
  1065                          @box:
  1066  7250 a95f00             	lda #95
  1067                          @g:
  1068  7253 8524               	sta a1				; * 10
  1069  7255 0a                 	asl
  1070  7256 0a                 	asl
  1071  7257 6524               	adc a1
  1072  7259 0a                 	asl
  1073  725a 18                 	clc
  1074  725b 6900fa             	adc #font & $ffff
  1075  725e 8524               	sta a1
  1076  7260 a91c00             	lda #(font >> 16) & $ffff
  1077  7263 690000             	adc #0
  1078  7266 8526               	sta a1+2
  1079  7268 60                 	rts
  1080                          
  1081                          ; a whole number (32 bits) to the long at D_xxx(A6), A = xxx
  1082                          pk_crd:
  1083  7269 48                 	pha
  1084  726a 202d80             	jsr evalint
  1085  726d 20db71             	jsr pk_sgn
  1086  7270 c500               	cmp d0
  1087  7272 d010               	bne @fc
  1088  7274 c502               	cmp d0+2
  1089  7276 d00c               	bne @fc
  1090  7278 7a                 	ply
  1091  7279 a504               	lda d1
  1092  727b 9738               	sta [a6],y
  1093  727d c8                 	iny
  1094  727e c8                 	iny
  1095  727f a506               	lda d1+2
  1096  7281 9738               	sta [a6],y
  1097  7283 60                 	rts
  1098                          @fc:
  1099  7284 4c4781             	jmp fcerr
  1100                          
  1101                          ; D0 = the next character (peek): A = it, 8 bits
  1102                          pk_peek:
  1103  7287 20b60f             	jsr peek
  1104  728a a500               	lda d0
  1105  728c 29ff00             	and #$00ff
  1106  728f 60                 	rts
  1107                          
  1108                          ; DRAWTEXT(x, y, text$ [, color]): text in BASIC's font (see "font" at the end), the top
  1109                          ; left corner of the first letter at (x, y), in GRCOLOR or the color given. Only the
  1110                          ; letters' pixels are drawn; anything off the screen is left out
  1111                          st_drawtext:
  1112  7290 f40000             	pea 0				; parentheses?
  1113  7293 208772             	jsr pk_peek
  1114  7296 c92800             	cmp #'('
  1115  7299 d00b               	bne @a
  1116  729b e634d002e636       	+INC32 a5
  1117  72a1 a90100             	lda #1
  1118  72a4 8301               	sta 1,s
  1119                          @a:
  1120  72a6 a9c001             	lda #D_GARG
  1121  72a9 206972             	jsr pk_crd
  1122  72ac a92c00850020c70f   	+EXPECT ','
  1123  72b4 a9c401             	lda #D_GARG+4
  1124  72b7 206972             	jsr pk_crd
  1125  72ba a92c00850020c70f   	+EXPECT ','
  1126  72c2 201c80             	jsr evalstr
  1127  72c5 a08600             	ldy #D_VA+6			; the text: pointer, then length (on top)
  1128  72c8 b738               	lda [a6],y
  1129  72ca 48                 	pha
  1130  72cb a08400             	ldy #D_VA+4
  1131  72ce b738               	lda [a6],y
  1132  72d0 48                 	pha
  1133  72d1 a08a00             	ldy #D_VA+10
  1134  72d4 b738               	lda [a6],y
  1135  72d6 48                 	pha
  1136  72d7 a08800             	ldy #D_VA+8
  1137  72da b738               	lda [a6],y
  1138  72dc 48                 	pha
  1139  72dd a90200             	lda #2
  1140  72e0 a0e0019738         	+STD D_GCNT
  1141  72e5 208772             	jsr pk_peek
  1142  72e8 c92c00             	cmp #','
  1143  72eb d014               	bne @nc
  1144  72ed e634d002e636       	+INC32 a5
  1145  72f3 a9c801             	lda #D_GARG+8
  1146  72f6 206972             	jsr pk_crd
  1147  72f9 a90300             	lda #3
  1148  72fc a0e0019738         	+STD D_GCNT
  1149                          @nc:
  1150  7301 a309               	lda 9,s
  1151  7303 f008               	beq @np
  1152  7305 a92900850020c70f   	+EXPECT ')'
  1153                          @np:
  1154  730d 200443             	jsr gsetup			; (not a graphics mode: Illegal function call)
  1155  7310 a90200             	lda #2
  1156  7313 8500               	sta d0
  1157  7315 6402               	stz d0+2
  1158  7317 20c743             	jsr gcolor			; -> D7
  1159  731a 688510688512       	+POP32 d4			; characters
  1160  7320 68852868852a       	+POP32 a2
  1161  7326 68                 	pla
  1162  7327 a0c001b7388514c8...	+LDD32 D_GARG,d5		; x
  1163  7334 a0c401b7388518c8...	+LDD32 D_GARG+4,d6		; y
  1164                          @ch:
  1165  7341 a5100512           	+TST32 d4
  1166  7345 f07f               	beq @r
  1167  7347 a510d002c612c610   	+DEC32 d4
  1168  734f a728               	lda [a2]
  1169  7351 29ff00             	and #$00ff
  1170  7354 e628d002e62a       	+INC32 a2
  1171  735a 204572             	jsr pk_glyph
  1172  735d a724               	lda [a1]			; its width
  1173  735f 29ff00             	and #$00ff
  1174  7362 48                 	pha
  1175  7363 e624d002e626       	+INC32 a1
  1176  7369 a518850ca51a850e   	+MOV32 d6,d3			; row by row
  1177  7371 a90800             	lda #8
  1178  7374 8530               	sta a4
  1179                          @row:
  1180  7376 a724               	lda [a1]
  1181  7378 29ff00             	and #$00ff
  1182  737b 852c               	sta a3
  1183  737d e624d002e626       	+INC32 a1
  1184  7383 a52c               	lda a3
  1185  7385 f025               	beq @rn				; nothing on this row
  1186  7387 a5148508a516850a   	+MOV32 d5,d2
  1187                          @col:
  1188  738f a508               	lda d2
  1189  7391 38                 	sec
  1190  7392 e514               	sbc d5
  1191  7394 c301               	cmp 1,s
  1192  7396 b014               	bcs @rn
  1193  7398 062c               	asl a3				; bit 7 is the left pixel
  1194  739a a52c               	lda a3
  1195  739c 890001             	bit #$0100
  1196  739f f003               	beq @cn
  1197  73a1 203c44             	jsr pset
  1198                          @cn:
  1199  73a4 e608d002e60a       	+INC32 d2
  1200  73aa 80e3               	bra @col
  1201                          @rn:
  1202  73ac e60cd002e60e       	+INC32 d3
  1203  73b2 c630               	dec a4
  1204  73b4 10c0               	bpl @row
  1205  73b6 68                 	pla
  1206  73b7 38                 	sec				; on to the next letter, a pixel further
  1207  73b8 6514               	adc d5
  1208  73ba 8514               	sta d5
  1209  73bc a516               	lda d5+2
  1210  73be 690000             	adc #0
  1211  73c1 8516               	sta d5+2
  1212  73c3 4c4173             	jmp @ch
  1213                          @r:
  1214  73c6 60                 	rts
  1215                          
  1216                          ; TEXTWIDTH(text$): how many pixels wide DRAWTEXT draws it (the letters and the 1 pixel
  1217                          ; gaps between them; 0 for "")
  1218                          fn_textwidth:
  1219  73c7 20b080             	jsr pstrarg
  1220  73ca a08400b7388528c8...	+LDD32 D_VA+4,a2
  1221  73d7 a08800b7388510c8...	+LDD32 D_VA+8,d4
  1222  73e4 64046406           	+CLR32 d1			; the width
  1223  73e8 a5100512           	+TST32 d4
  1224  73ec f032               	beq @r
  1225                          @l:
  1226  73ee a728               	lda [a2]
  1227  73f0 29ff00             	and #$00ff
  1228  73f3 e628d002e62a       	+INC32 a2
  1229  73f9 204572             	jsr pk_glyph
  1230  73fc a724               	lda [a1]
  1231  73fe 29ff00             	and #$00ff
  1232  7401 38                 	sec				; and the gap after it
  1233  7402 6504               	adc d1
  1234  7404 8504               	sta d1
  1235  7406 9002               	bcc @n
  1236  7408 e606               	inc d1+2
  1237                          @n:
  1238  740a a510d002c612c610   	+DEC32 d4
  1239  7412 a5100512           	+TST32 d4
  1240  7416 d0d6               	bne @l
  1241  7418 a504d002c606c604   	+DEC32 d1			; (no gap after the last one)
  1242                          @r:
  1243  7420 64006402           	+CLR32 d0
  1244  7424 4cc480             	jmp setint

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
    29  7427 a00800             	ldy #8
    30  742a b720               -	lda [a0],y
    31  742c 972c               	sta [a3],y
    32  742e 88                 	dey
    33  742f 88                 	dey
    34  7430 10f8               	bpl -
    35  7432 60                 	rts
    36                          
    37                          ; FPACC = the 10 bytes at D_VA+4 / at A0+4; and back. They keep the pseudo registers
    38                          nm_vain:
    39  7433 206774             	jsr nm_pva
    40                          nm_fin:
    41  7436 a00000             	ldy #0
    42  7439 bb                 -	tyx
    43  743a b780               	lda [nm_p],y
    44  743c 9fe0fc1b           	sta FPACC,x
    45  7440 c8                 	iny
    46  7441 c8                 	iny
    47  7442 c00a00             	cpy #10
    48  7445 d0f2               	bne -
    49  7447 60                 	rts
    50                          nm_a0in:
    51  7448 207774             	jsr nm_pa0
    52  744b 80e9               	bra nm_fin
    53                          nm_vaout:
    54  744d 206774             	jsr nm_pva
    55  7450 8003               	bra nm_fout
    56                          nm_a0out:
    57  7452 207774             	jsr nm_pa0
    58                          nm_fout:
    59  7455 a00000             	ldy #0
    60  7458 bb                 -	tyx
    61  7459 bfe0fc1b           	lda FPACC,x
    62  745d 9780               	sta [nm_p],y
    63  745f c8                 	iny
    64  7460 c8                 	iny
    65  7461 c00a00             	cpy #10
    66  7464 d0f2               	bne -
    67  7466 60                 	rts
    68                          nm_pva:
    69  7467 18a5386984008580...	+LEAD D_VA+4,nm_p
    70  7476 60                 	rts
    71                          nm_pa0:
    72  7477 18                 	clc
    73  7478 a520               	lda a0
    74  747a 690400             	adc #4
    75  747d 8580               	sta nm_p
    76  747f a522               	lda a0+2
    77  7481 690000             	adc #0
    78  7484 8582               	sta nm_p+2
    79  7486 60                 	rts
    80                          
    81                          ; FP_CLASS on FACC -> A = FPCOND
    82                          nm_class:
    83  7487 e220               	+A8
    84  7489 a920               	lda #X
    85  748b 8f53fc1b           	sta FP_CLASS
    86  748f afbffc1b           	lda FPCOND
    87  7493 c220               	+A16
    88  7495 29ff00             	and #$00ff
    89  7498 60                 	rts
    90                          
    91                          ; FACC after an operation: infinite -> Overflow, not a number -> Illegal function call
    92                          fcheck:
    93  7499 208774             	jsr nm_class
    94  749c 892000             	bit #$20
    95  749f d038               	bne nm_ov
    96  74a1 891000             	bit #$10
    97  74a4 d039               	bne nm_fc
    98  74a6 60                 	rts
    99                          
   100                          ; D0:D1 to FPINT (little endian). keeps all registers
   101                          wrfpint:
   102  74a7 a504               	lda d1
   103  74a9 8fd8fc1b           	sta FPINT
   104  74ad a506               	lda d1+2
   105  74af 8fdafc1b           	sta FPINT+2
   106  74b3 a500               	lda d0
   107  74b5 8fdcfc1b           	sta FPINT+4
   108  74b9 a502               	lda d0+2
   109  74bb 8fdefc1b           	sta FPINT+6
   110  74bf 60                 	rts
   111                          
   112                          ; FPINT -> D0:D1
   113                          rdfpint:
   114  74c0 afd8fc1b           	lda FPINT
   115  74c4 8504               	sta d1
   116  74c6 afdafc1b           	lda FPINT+2
   117  74ca 8506               	sta d1+2
   118  74cc afdcfc1b           	lda FPINT+4
   119  74d0 8500               	sta d0
   120  74d2 afdefc1b           	lda FPINT+6
   121  74d6 8502               	sta d0+2
   122  74d8 60                 	rts
   123                          
   124                          nm_ov:
   125  74d9 a904004ce31c       	+ERROR E_OV
   126                          nm_fc:
   127  74df a906004ce31c       	+ERROR E_FC
   128                          nm_tm:
   129  74e5 a903004ce31c       	+ERROR E_TM
   130                          nm_om:
   131  74eb a901004ce31c       	+ERROR E_OM
   132                          nm_ls:
   133  74f1 a90c004ce31c       	+ERROR E_LS
   134                          
   135                          ; the value at A0 to an integer (floats are rounded), in place -> D0:D1. keeps A0-A2
   136                          toint:
   137  74f7 a720               	lda [a0]
   138  74f9 c90100             	cmp #T_INT
   139  74fc d014               	bne @f
   140  74fe a00400             	ldy #4				; D0:D1 = the 8 bytes at A0+4 (high long first)
   141  7501 a20000             	ldx #0
   142  7504 b720               -	lda [a0],y
   143  7506 9500               	sta d0,x
   144  7508 c8                 	iny
   145  7509 c8                 	iny
   146  750a e8                 	inx
   147  750b e8                 	inx
   148  750c e00800             	cpx #8
   149  750f d0f3               	bne -
   150  7511 60                 	rts
   151                          @f:
   152  7512 c90200             	cmp #T_FLT
   153  7515 d0ce               	bne nm_tm
   154  7517 204874             	jsr nm_a0in
   155  751a e220               	+A8
   156  751c a927               	lda #X+7			; round
   157  751e 8f52fc1b           	sta FP_FUNC
   158  7522 a920               	lda #X
   159  7524 8f54fc1b           	sta FP_ISAVEC
   160  7528 afbffc1b           	lda FPCOND
   161  752c c220               	+A16
   162  752e 292000             	and #$20
   163  7531 d0a6               	bne nm_ov
   164  7533 20c074             	jsr rdfpint
   165  7536 a90100             	lda #T_INT
   166  7539 8720               	sta [a0]
   167  753b a00400             	ldy #4
   168  753e a20000             	ldx #0
   169  7541 b500               -	lda d0,x
   170  7543 9720               	sta [a0],y
   171  7545 c8                 	iny
   172  7546 c8                 	iny
   173  7547 e8                 	inx
   174  7548 e8                 	inx
   175  7549 e00800             	cpx #8
   176  754c d0f3               	bne -
   177  754e 60                 	rts
   178                          
   179                          ; the value at A0 to a float, in place. keeps A0-A2 (and all the others)
   180                          toflt:
   181  754f a720               	lda [a0]
   182  7551 c90200             	cmp #T_FLT
   183  7554 f03b               	beq @r
   184  7556 c90100             	cmp #T_INT
   185  7559 d08a               	bne nm_tm
   186  755b a00800             	ldy #8				; FPINT = the low long, then the high long
   187  755e b720               	lda [a0],y
   188  7560 8fd8fc1b           	sta FPINT
   189  7564 a00a00             	ldy #10
   190  7567 b720               	lda [a0],y
   191  7569 8fdafc1b           	sta FPINT+2
   192  756d a00400             	ldy #4
   193  7570 b720               	lda [a0],y
   194  7572 8fdcfc1b           	sta FPINT+4
   195  7576 a00600             	ldy #6
   196  7579 b720               	lda [a0],y
   197  757b 8fdefc1b           	sta FPINT+6
   198  757f e220               	+A8
   199  7581 a920               	lda #X
   200  7583 8f47fc1b           	sta FP_ILOAD
   201  7587 c220               	+A16
   202  7589 a90200             	lda #T_FLT
   203  758c 8720               	sta [a0]
   204  758e 205274             	jsr nm_a0out
   205                          @r:
   206  7591 60                 	rts
   207                          
   208                          ; compare D0:D1 with D2:D3 (signed) -> D4 = 1 equal, 2 less, 4 greater
   209                          cmp64:
   210  7592 a50a               	lda d2+2
   211  7594 490080             	eor #$8000
   212  7597 8598               	sta nm_s
   213  7599 a502               	lda d0+2
   214  759b 490080             	eor #$8000
   215  759e c598               	cmp nm_s
   216  75a0 d012               	bne @ne
   217  75a2 a500               	lda d0
   218  75a4 c508               	cmp d2
   219  75a6 d00c               	bne @ne
   220  75a8 a506               	lda d1+2
   221  75aa c50e               	cmp d3+2
   222  75ac d006               	bne @ne
   223  75ae a504               	lda d1
   224  75b0 c50c               	cmp d3
   225  75b2 f00c               	beq nm_eq
   226                          @ne:
   227  75b4 9005               	bcc nm_lt
   228                          nm_gt:
   229  75b6 a90400             	lda #4
   230  75b9 8008               	bra nm_d4
   231                          nm_lt:
   232  75bb a90200             	lda #2
   233  75be 8003               	bra nm_d4
   234                          nm_eq:
   235  75c0 a90100             	lda #1
   236                          nm_d4:
   237  75c3 8510               	sta d4
   238  75c5 6412               	stz d4+2
   239  75c7 60                 	rts
   240                          
   241                          ; compare the strings VB and VA -> D4 = 1 equal, 2 less, 4 greater
   242                          strcmp:
   243  75c8 a09400b7388520c8...	+LDD32 D_VB+4,a0
   244  75d5 a09800b7388500c8...	+LDD32 D_VB+8,d0
   245  75e2 a08400b7388524c8...	+LDD32 D_VA+4,a1
   246  75ef a08800b7388504c8...	+LDD32 D_VA+8,d1
   247  75fc a502c506d004a500...	+CMP32 d1,d0			; the shorter length (strings are at most 65535 long)
   248  7606 a600               	ldx d0
   249  7608 9002               	bcc @m
   250  760a a604               	ldx d1
   251                          @m:
   252  760c a00000             	ldy #0
   253  760f e00000             	cpx #0
   254  7612 f010               	beq @len
   255                          @l:
   256  7614 e220               	+A8
   257  7616 b720               	lda [a0],y
   258  7618 d724               	cmp [a1],y
   259  761a c220               	+A16
   260  761c 909d               	bcc nm_lt
   261  761e d096               	bne nm_gt
   262  7620 c8                 	iny
   263  7621 ca                 	dex
   264  7622 d0f0               	bne @l
   265                          @len:
   266  7624 a502c506d004a500...	+CMP32 d1,d0
   267  762e 908b               	bcc nm_lt
   268  7630 d084               	bne nm_gt
   269  7632 808c               	bra nm_eq
   270                          
   271                          ; D0 = D0 * D1, the low 32 bits. keeps D1-D7
   272                          mul32lo:
   273  7634 205476             	jsr nm_mu
   274  7637 a5688500a56a8502   	+MOV32 rt_r,d0
   275  763f 60                 	rts
   276                          
   277                          ; D0:D1 = D0 * D1 (unsigned 32 x 32 -> 64). keeps D2-D7
   278                          umul32:
   279  7640 205476             	jsr nm_mu
   280  7643 a5688504a56a8506   	+MOV32 rt_r,d1
   281  764b a56c8500a56e8502   	+MOV32 rt_r+4,d0
   282  7653 60                 	rts
   283                          
   284                          nm_mu:
   285  7654 a5008560a5028562   	+MOV32 d0,rt_x
   286  765c a5048564a5068566   	+MOV32 d1,rt_y
   287  7664 4cf600             	jmp rt_mulu32
   288                          
   289                          ; D0:D1 = D0:D1 * D2:D3 (the low 64 bits). keeps D2-D7
   290                          mul64:
   291  7667 a5048560a5068562   	+MOV32 d1,rt_x			; alo*blo, 64 bits
   292  766f a50c8564a50e8566   	+MOV32 d3,rt_y
   293  7677 20f600             	jsr rt_mulu32
   294  767a a20600             	ldx #6
   295  767d b568               -	lda rt_r,x
   296  767f 9588               	sta nm_w,x
   297  7681 ca                 	dex
   298  7682 ca                 	dex
   299  7683 10f8               	bpl -
   300  7685 a5008560a5028562   	+MOV32 d0,rt_x			; + ahi*blo << 32
   301  768d a50c8564a50e8566   	+MOV32 d3,rt_y
   302  7695 20bc76             	jsr nm_mad
   303  7698 a5048560a5068562   	+MOV32 d1,rt_x			; + alo*bhi << 32
   304  76a0 a5088564a50a8566   	+MOV32 d2,rt_y
   305  76a8 20bc76             	jsr nm_mad
   306  76ab a5888504a58a8506   	+MOV32 nm_w,d1
   307  76b3 a58c8500a58e8502   	+MOV32 nm_w+4,d0
   308  76bb 60                 	rts
   309                          
   310                          nm_mad:
   311  76bc 20f600             	jsr rt_mulu32
   312  76bf 18                 	clc
   313  76c0 a58c               	lda nm_w+4
   314  76c2 6568               	adc rt_r
   315  76c4 858c               	sta nm_w+4
   316  76c6 a58e               	lda nm_w+6
   317  76c8 656a               	adc rt_r+2
   318  76ca 858e               	sta nm_w+6
   319  76cc 60                 	rts
   320                          
   321                          ; the 64 bit number at direct page X (high long), X+4 (low long) = -itself
   322                          nm_neg64:
   323  76cd 38                 	sec
   324  76ce a90000             	lda #0
   325  76d1 f504               	sbc 4,x
   326  76d3 9504               	sta 4,x
   327  76d5 a90000             	lda #0
   328  76d8 f506               	sbc 6,x
   329  76da 9506               	sta 6,x
   330  76dc a90000             	lda #0
   331  76df f500               	sbc 0,x
   332  76e1 9500               	sta 0,x
   333  76e3 a90000             	lda #0
   334  76e6 f502               	sbc 2,x
   335  76e8 9502               	sta 2,x
   336  76ea 60                 	rts
   337                          
   338                          ; D0:D1 / D2:D3 (signed, rounding toward zero) -> D0:D1 quotient, D2:D3 remainder (with
   339                          ; the sign of the dividend). keeps D4-D7
   340                          divs64:
   341  76eb a508               	lda d2
   342  76ed 050a               	ora d2+2
   343  76ef 050c               	ora d3
   344  76f1 050e               	ora d3+2
   345  76f3 d006               	bne @go
   346  76f5 a905004ce31c       	+ERROR E_DZ
   347                          @go:
   348  76fb 6498               	stz nm_s
   349  76fd a502               	lda d0+2
   350  76ff 100b               	bpl @p1
   351  7701 a20000             	ldx #d0
   352  7704 20cd76             	jsr nm_neg64
   353  7707 a90300             	lda #3
   354  770a 8598               	sta nm_s
   355                          @p1:
   356  770c a50a               	lda d2+2
   357  770e 100d               	bpl @p2
   358  7710 a20800             	ldx #d2
   359  7713 20cd76             	jsr nm_neg64
   360  7716 a598               	lda nm_s
   361  7718 490100             	eor #1
   362  771b 8598               	sta nm_s
   363                          @p2:
   364  771d 6488               	stz nm_w			; the remainder (little endian)
   365  771f 648a               	stz nm_w+2
   366  7721 648c               	stz nm_w+4
   367  7723 648e               	stz nm_w+6
   368  7725 a24000             	ldx #64
   369                          @l:
   370  7728 0604               	asl d1
   371  772a 2606               	rol d1+2
   372  772c 2600               	rol d0
   373  772e 2602               	rol d0+2
   374  7730 2688               	rol nm_w
   375  7732 268a               	rol nm_w+2
   376  7734 268c               	rol nm_w+4
   377  7736 268e               	rol nm_w+6
   378  7738 a58e               	lda nm_w+6
   379  773a c50a               	cmp d2+2
   380  773c d010               	bne @c
   381  773e a58c               	lda nm_w+4
   382  7740 c508               	cmp d2
   383  7742 d00a               	bne @c
   384  7744 a58a               	lda nm_w+2
   385  7746 c50e               	cmp d3+2
   386  7748 d004               	bne @c
   387  774a a588               	lda nm_w
   388  774c c50c               	cmp d3
   389                          @c:
   390  774e 901b               	bcc @nx
   391  7750 38                 	sec
   392  7751 a588               	lda nm_w
   393  7753 e50c               	sbc d3
   394  7755 8588               	sta nm_w
   395  7757 a58a               	lda nm_w+2
   396  7759 e50e               	sbc d3+2
   397  775b 858a               	sta nm_w+2
   398  775d a58c               	lda nm_w+4
   399  775f e508               	sbc d2
   400  7761 858c               	sta nm_w+4
   401  7763 a58e               	lda nm_w+6
   402  7765 e50a               	sbc d2+2
   403  7767 858e               	sta nm_w+6
   404  7769 e604               	inc d1				; a quotient bit (bit 0 is clear after the shift)
   405                          @nx:
   406  776b ca                 	dex
   407  776c d0ba               	bne @l
   408  776e a588850ca58a850e   	+MOV32 nm_w,d3
   409  7776 a58c8508a58e850a   	+MOV32 nm_w+4,d2
   410  777e 4698               	lsr nm_s
   411  7780 9006               	bcc @q
   412  7782 a20000             	ldx #d0
   413  7785 20cd76             	jsr nm_neg64
   414                          @q:
   415  7788 4698               	lsr nm_s
   416  778a 9006               	bcc @r
   417  778c a20800             	ldx #d2
   418  778f 20cd76             	jsr nm_neg64
   419                          @r:
   420  7792 60                 	rts
   421                          
   422                          ; D0:D1 as signed decimal text -> A0 (zero terminated, in D_NUMBUF). keeps D0-D7/A1-A6
   423                          itoa:
   424  7793 a5008588a502858a   	+MOV32 d0,nm_w			; nm_w = |D0:D1| (high long first)
   425  779b a504858ca506858e   	+MOV32 d1,nm_w+4
   426  77a3 6498               	stz nm_s
   427  77a5 a502               	lda d0+2
   428  77a7 1008               	bpl @p
   429  77a9 e698               	inc nm_s
   430  77ab a28800             	ldx #nm_w
   431  77ae 20cd76             	jsr nm_neg64
   432                          @p:
   433  77b1 a02801             	ldy #D_NUMBUF+40
   434  77b4 a90000             	lda #0
   435                          @l:
   436  77b7 e220               	+A8
   437  77b9 9738               	sta [a6],y
   438  77bb c220               	+A16
   439  77bd a90000             	lda #0				; nm_w = nm_w / 10, A = the remainder
   440  77c0 a24000             	ldx #64
   441                          @d:
   442  77c3 068c               	asl nm_w+4
   443  77c5 268e               	rol nm_w+6
   444  77c7 2688               	rol nm_w
   445  77c9 268a               	rol nm_w+2
   446  77cb 2a                 	rol
   447  77cc c90a00             	cmp #10
   448  77cf 9005               	bcc @n
   449  77d1 e90a00             	sbc #10
   450  77d4 e68c               	inc nm_w+4
   451                          @n:
   452  77d6 ca                 	dex
   453  77d7 d0ea               	bne @d
   454  77d9 093000             	ora #'0'
   455  77dc 88                 	dey
   456  77dd a688               	ldx nm_w
   457  77df d0d6               	bne @l
   458  77e1 a68a               	ldx nm_w+2
   459  77e3 d0d2               	bne @l
   460  77e5 a68c               	ldx nm_w+4
   461  77e7 d0ce               	bne @l
   462  77e9 a68e               	ldx nm_w+6
   463  77eb d0ca               	bne @l
   464  77ed e220               	+A8
   465  77ef 9738               	sta [a6],y
   466  77f1 c220               	+A16
   467  77f3 a598               	lda nm_s
   468  77f5 f00a               	beq nm_a0y
   469  77f7 88                 	dey
   470  77f8 a92d00             	lda #'-'
   471  77fb e220               	+A8
   472  77fd 9738               	sta [a6],y
   473  77ff c220               	+A16
   474                          ; A0 = A6 + Y
   475                          nm_a0y:
   476  7801 98                 	tya
   477  7802 18                 	clc
   478  7803 6538               	adc a6
   479  7805 8520               	sta a0
   480  7807 a53a               	lda a6+2
   481  7809 690000             	adc #0
   482  780c 8522               	sta a0+2
   483  780e 60                 	rts
   484                          
   485                          ; VA (a number) as text -> A0 (zero terminated), no spaces added
   486                          numtext:
   487  780f a08000b738         	+LDD D_VA
   488  7814 c90100             	cmp #T_INT
   489  7817 d01d               	bne @f
   490  7819 a08400b7388500c8...	+LDD32 D_VA+4,d0
   491  7826 a08800b7388504c8...	+LDD32 D_VA+8,d1
   492  7833 4c9377             	jmp itoa
   493                          @f:
   494  7836 203374             	jsr nm_vain
   495  7839 e220               	+A8
   496  783b a932               	lda #X+18			; 18 significant digits
   497  783d 8f51fc1b           	sta FP_TOA
   498  7841 a20000             	ldx #0
   499  7844 a00001             	ldy #D_NUMBUF
   500  7847 bfc0fc1b           -	lda FPASCII,x
   501  784b 9738               	sta [a6],y
   502  784d f00b               	beq @z
   503  784f e8                 	inx
   504  7850 c8                 	iny
   505  7851 e02000             	cpx #32
   506  7854 d0f1               	bne -
   507  7856 a900               	lda #0
   508  7858 9738               	sta [a6],y
   509                          @z:
   510  785a c220               	+A16
   511  785c a00001             	ldy #D_NUMBUF
   512  785f 200178             	jsr nm_a0y
   513  7862 a720               	lda [a0]			; -0 is 0
   514  7864 c92d30             	cmp #'-'+'0'*256
   515  7867 d010               	bne @r
   516  7869 a00200             	ldy #2
   517  786c b720               	lda [a0],y
   518  786e 29ff00             	and #$00ff
   519  7871 d006               	bne @r
   520  7873 e620d002e622       	+INC32 a0
   521                          @r:
   522  7879 60                 	rts
   523                          
   524                          ; is the character in A (low byte) a hex digit? -> carry clear and A = its value if so
   525                          nm_hexa:
   526  787a 29ff00             	and #$00ff
   527  787d c96100             	cmp #'a'
   528  7880 9003               	bcc @u
   529  7882 e92000             	sbc #$20
   530                          @u:
   531  7885 38                 	sec
   532  7886 e93000             	sbc #'0'
   533  7889 9014               	bcc @no
   534  788b c90a00             	cmp #10
   535  788e 900d               	bcc @ok
   536  7890 e90700             	sbc #7
   537  7893 c90a00             	cmp #10
   538  7896 9007               	bcc @no
   539  7898 c91000             	cmp #16
   540  789b b001               	bcs @r
   541                          @ok:
   542  789d 18                 	clc
   543                          @r:
   544  789e 60                 	rts
   545                          @no:
   546  789f 38                 	sec
   547  78a0 60                 	rts
   548                          
   549                          ; is the character in A a digit? carry clear if so. keeps A
   550                          nm_dig:
   551  78a1 c93000             	cmp #'0'
   552  78a4 9004               	bcc @no
   553  78a6 c93a00             	cmp #'9'+1
   554  78a9 60                 	rts
   555                          @no:
   556  78aa 38                 	sec
   557  78ab 60                 	rts
   558                          
   559                          ; is D0.B a hex digit? -> D0 = its value, carry clear if so
   560                          hexval:
   561  78ac a500               	lda d0
   562  78ae 207a78             	jsr nm_hexa
   563  78b1 b002               	bcs @r
   564  78b3 8500               	sta d0
   565                          @r:
   566  78b5 60                 	rts
   567                          
   568                          ; D0:D1 = D0:D1 << 1
   569                          nm_x2:
   570  78b6 0604               	asl d1
   571  78b8 2606               	rol d1+2
   572  78ba 2600               	rol d0
   573  78bc 2602               	rol d0+2
   574  78be 60                 	rts
   575                          
   576                          ; hex digits at A0 -> D0:D1, D2 = how many. Overflow if more than 16
   577                          hexnum:
   578  78bf 64006402           	+CLR32 d0
   579  78c3 64046406           	+CLR32 d1
   580  78c7 6408640a           	+CLR32 d2
   581                          @l:
   582  78cb a720               	lda [a0]
   583  78cd 207a78             	jsr nm_hexa
   584  78d0 b024               	bcs @e
   585  78d2 850c               	sta d3
   586  78d4 640e               	stz d3+2
   587  78d6 e620d002e622       	+INC32 a0
   588  78dc e608               	inc d2
   589  78de a508               	lda d2
   590  78e0 c91100             	cmp #17
   591  78e3 b012               	bcs @ov
   592  78e5 a20400             	ldx #4
   593  78e8 20b678             -	jsr nm_x2
   594  78eb ca                 	dex
   595  78ec d0fa               	bne -
   596  78ee a504               	lda d1
   597  78f0 050c               	ora d3
   598  78f2 8504               	sta d1
   599  78f4 80d5               	bra @l
   600                          @e:
   601  78f6 60                 	rts
   602                          @ov:
   603  78f7 4cd974             	jmp nm_ov
   604                          
   605                          ; a number at A0 -> VA, A0 after it. N set (D0 = -1) if there isn't one. Forms: 123 (an
   606                          ; integer), 1.5 or 1E10 (a float), &HFF or 0FFh (hex, 64 bits)
   607                          parsenum:
   608  78fa a720               	lda [a0]
   609  78fc 29ff00             	and #$00ff
   610  78ff c92600             	cmp #'&'
   611  7902 d02b               	bne @h
   612  7904 a00100             	ldy #1
   613  7907 b720               	lda [a0],y
   614  7909 29ff00             	and #$00ff
   615  790c c94800             	cmp #'H'
   616  790f f005               	beq @amp
   617  7911 c96800             	cmp #'h'
   618  7914 d016               	bne @fl
   619                          @amp:
   620  7916 18a5206902008520...	+ADDI32 2,a0
   621  7925 20bf78             	jsr hexnum
   622  7928 a508               	lda d2
   623  792a d02d               	bne @int
   624                          @fl:
   625  792c 828001             	brl @fail
   626                          @h:
   627  792f a00000             	ldy #0				; hex with an h at the end? (it has to start with a digit)
   628                          @hl:
   629  7932 b720               	lda [a0],y
   630  7934 207a78             	jsr nm_hexa
   631  7937 b003               	bcs @he
   632  7939 c8                 	iny
   633  793a 80f6               	bra @hl
   634                          @he:
   635  793c c00000             	cpy #0
   636  793f f023               	beq @dec
   637  7941 b720               	lda [a0],y
   638  7943 29ff00             	and #$00ff
   639  7946 c94800             	cmp #'H'
   640  7949 f005               	beq @hx
   641  794b c96800             	cmp #'h'
   642  794e d014               	bne @dec
   643                          @hx:
   644  7950 20bf78             	jsr hexnum
   645  7953 e620d002e622       	+INC32 a0			; the h
   646                          @int:
   647  7959 20c480             	jsr setint
   648  795c a90000             	lda #0
   649  795f 8500               	sta d0
   650  7961 8502               	sta d0+2
   651  7963 60                 	rts
   652                          @dec:
   653  7964 a00000             	ldy #0				; Y: length so far
   654  7967 a20000             	ldx #0				; digits
   655  796a 649a               	stz nm_f			; float?
   656                          @d1:
   657  796c b720               	lda [a0],y
   658  796e 29ff00             	and #$00ff
   659  7971 20a178             	jsr nm_dig
   660  7974 b004               	bcs @pt
   661  7976 c8                 	iny
   662  7977 e8                 	inx
   663  7978 80f2               	bra @d1
   664                          @pt:
   665  797a c92e00             	cmp #'.'
   666  797d d011               	bne @ex
   667  797f e69a               	inc nm_f
   668  7981 c8                 	iny
   669                          @d2:
   670  7982 b720               	lda [a0],y
   671  7984 29ff00             	and #$00ff
   672  7987 20a178             	jsr nm_dig
   673  798a b004               	bcs @ex
   674  798c c8                 	iny
   675  798d e8                 	inx
   676  798e 80f2               	bra @d2
   677                          @ex:
   678  7990 869c               	stx nm_n
   679  7992 8a                 	txa
   680  7993 f03b               	beq @chk			; no digits: fails below
   681  7995 b720               	lda [a0],y
   682  7997 29ff00             	and #$00ff
   683  799a c94500             	cmp #'E'
   684  799d f005               	beq @e1
   685  799f c96500             	cmp #'e'
   686  79a2 d02c               	bne @chk
   687                          @e1:
   688  79a4 bb                 	tyx				; in case it isn't an exponent
   689  79a5 c8                 	iny
   690  79a6 b720               	lda [a0],y
   691  79a8 29ff00             	and #$00ff
   692  79ab c92b00             	cmp #'+'
   693  79ae f005               	beq @e2
   694  79b0 c92d00             	cmp #'-'
   695  79b3 d001               	bne @e3
   696                          @e2:
   697  79b5 c8                 	iny
   698                          @e3:
   699  79b6 b720               	lda [a0],y
   700  79b8 29ff00             	and #$00ff
   701  79bb 20a178             	jsr nm_dig
   702  79be 9003               	bcc @e4
   703  79c0 9b                 	txy				; not an exponent after all
   704  79c1 800d               	bra @chk
   705                          @e4:
   706  79c3 e69a               	inc nm_f
   707                          @e5:
   708  79c5 c8                 	iny
   709  79c6 b720               	lda [a0],y
   710  79c8 29ff00             	and #$00ff
   711  79cb 20a178             	jsr nm_dig
   712  79ce 90f5               	bcc @e5
   713                          @chk:
   714  79d0 849e               	sty nm_len			; nm_st = the start, A0 after the number
   715  79d2 a52085a0a52285a2   	+MOV32 a0,nm_st
   716  79da 98                 	tya
   717  79db 18                 	clc
   718  79dc 6520               	adc a0
   719  79de 8520               	sta a0
   720  79e0 a522               	lda a0+2
   721  79e2 690000             	adc #0
   722  79e5 8522               	sta a0+2
   723  79e7 a59c               	lda nm_n
   724  79e9 d003               	bne @nz
   725  79eb 4caf7a             	jmp @fail
   726                          @nz:
   727  79ee a59a               	lda nm_f
   728  79f0 d075               	bne @flt
   729  79f2 a59c               	lda nm_n
   730  79f4 c91400             	cmp #20
   731  79f7 b06e               	bcs @flt
   732                          	; an integer of up to 19 digits (too big for 64 bits signed: a float)
   733  79f9 64006402           	+CLR32 d0
   734  79fd 64046406           	+CLR32 d1
   735  7a01 a00000             	ldy #0
   736                          @il:
   737  7a04 c49e               	cpy nm_len
   738  7a06 f058               	beq @ichk
   739  7a08 20b678             	jsr nm_x2			; *2
   740  7a0b a5008590a5028592   	+MOV32 d0,nm_t
   741  7a13 a5048594a5068596   	+MOV32 d1,nm_t+4
   742  7a1b 20b678             	jsr nm_x2			; *8
   743  7a1e 20b678             	jsr nm_x2
   744  7a21 b7a0               	lda [nm_st],y			; + the digit
   745  7a23 29ff00             	and #$00ff
   746  7a26 38                 	sec
   747  7a27 e93000             	sbc #'0'
   748  7a2a 18                 	clc
   749  7a2b 6504               	adc d1
   750  7a2d 8504               	sta d1
   751  7a2f a506               	lda d1+2
   752  7a31 690000             	adc #0
   753  7a34 8506               	sta d1+2
   754  7a36 a500               	lda d0
   755  7a38 690000             	adc #0
   756  7a3b 8500               	sta d0
   757  7a3d a502               	lda d0+2
   758  7a3f 690000             	adc #0
   759  7a42 8502               	sta d0+2
   760  7a44 18                 	clc				; + *2
   761  7a45 a504               	lda d1
   762  7a47 6594               	adc nm_t+4
   763  7a49 8504               	sta d1
   764  7a4b a506               	lda d1+2
   765  7a4d 6596               	adc nm_t+6
   766  7a4f 8506               	sta d1+2
   767  7a51 a500               	lda d0
   768  7a53 6590               	adc nm_t
   769  7a55 8500               	sta d0
   770  7a57 a502               	lda d0+2
   771  7a59 6592               	adc nm_t+2
   772  7a5b 8502               	sta d0+2
   773  7a5d c8                 	iny
   774  7a5e 80a4               	bra @il
   775                          @ichk:
   776  7a60 a502               	lda d0+2
   777  7a62 3003               	bmi @flt
   778  7a64 4c5979             	jmp @int
   779                          @flt:
   780                          	; the driver reads it
   781  7a67 a59e               	lda nm_len
   782  7a69 c92000             	cmp #32
   783  7a6c b041               	bcs @fail
   784  7a6e a00000             	ldy #0
   785  7a71 e220               	+A8
   786  7a73 c49e               -	cpy nm_len
   787  7a75 f00a               	beq +
   788  7a77 b7a0               	lda [nm_st],y
   789  7a79 bb                 	tyx
   790  7a7a 9fc0fc1b           	sta FPASCII,x
   791  7a7e c8                 	iny
   792  7a7f 80f2               	bra -
   793  7a81 bb                 +	tyx
   794  7a82 a900               	lda #0
   795  7a84 9fc0fc1b           	sta FPASCII,x
   796  7a88 a920               	lda #X
   797  7a8a 8f50fc1b           	sta FP_FROMA
   798  7a8e afbffc1b           	lda FPCOND
   799  7a92 c220               	+A16
   800  7a94 294000             	and #$40
   801  7a97 d016               	bne @fail
   802  7a99 209974             	jsr fcheck
   803  7a9c 204d74             	jsr nm_vaout
   804  7a9f a90200             	lda #T_FLT
   805  7aa2 a080009738         	+STD D_VA
   806  7aa7 a90000             	lda #0
   807  7aaa 8500               	sta d0
   808  7aac 8502               	sta d0+2
   809  7aae 60                 	rts
   810                          @fail:
   811  7aaf a9ffff             	lda #$ffff
   812  7ab2 8500               	sta d0
   813  7ab4 8502               	sta d0+2
   814  7ab6 60                 	rts
   815                          
   816                          ; text at A0, length D0, to a number in VA. D0 = 0 if it was all a number (spaces around
   817                          ; it are fine), 1 if a number had other text after it, -1 if there was no number (VA = 0)
   818                          strnum:
   819  7ab7 a502               	lda d0+2
   820  7ab9 d007               	bne @63
   821  7abb a500               	lda d0
   822  7abd c94000             	cmp #64
   823  7ac0 9003               	bcc @c
   824                          @63:
   825  7ac2 a93f00             	lda #63
   826                          @c:
   827  7ac5 aa                 	tax
   828  7ac6 18a5386940018524...	+LEAD D_SCRATCH,a1
   829  7ad5 a00000             	ldy #0
   830  7ad8 e220               	+A8
   831  7ada e00000             	cpx #0
   832  7add f008               	beq @z
   833  7adf b720               -	lda [a0],y
   834  7ae1 9724               	sta [a1],y
   835  7ae3 c8                 	iny
   836  7ae4 ca                 	dex
   837  7ae5 d0f8               	bne -
   838                          @z:
   839  7ae7 a900               	lda #0
   840  7ae9 9724               	sta [a1],y
   841  7aeb c220               	+A16
   842  7aed a5248520a5268522   	+MOV32 a1,a0
   843  7af5 20b610             	jsr peeka0
   844  7af8 641c641e           	+CLR32 d7			; negative
   845  7afc a500               	lda d0
   846  7afe 29ff00             	and #$00ff
   847  7b01 c92d00             	cmp #'-'
   848  7b04 d004               	bne @pl
   849  7b06 e61c               	inc d7
   850  7b08 8005               	bra @sg
   851                          @pl:
   852  7b0a c92b00             	cmp #'+'
   853  7b0d d006               	bne @n
   854                          @sg:
   855  7b0f e620d002e622       	+INC32 a0
   856                          @n:
   857  7b15 a720               	lda [a0]
   858  7b17 29ff00             	and #$00ff
   859  7b1a c92e00             	cmp #'.'
   860  7b1d f00a               	beq @p
   861  7b1f c92600             	cmp #'&'
   862  7b22 f005               	beq @p
   863  7b24 20a178             	jsr nm_dig
   864  7b27 b02a               	bcs @none
   865                          @p:
   866  7b29 20fa78             	jsr parsenum			; (keeps D7)
   867  7b2c a502               	lda d0+2
   868  7b2e 3023               	bmi @none
   869  7b30 a51c               	lda d7
   870  7b32 f00d               	beq @e
   871  7b34 d422d420           	+PUSH32 a0
   872  7b38 20b93d             	jsr negva
   873  7b3b 688520688522       	+POP32 a0
   874                          @e:
   875  7b41 20b610             	jsr peeka0
   876  7b44 a500               	lda d0
   877  7b46 29ff00             	and #$00ff
   878  7b49 f003               	beq @s
   879  7b4b a90100             	lda #1
   880                          @s:
   881  7b4e 6402               	stz d0+2
   882  7b50 8500               	sta d0
   883  7b52 60                 	rts
   884                          @none:
   885  7b53 64006402           	+CLR32 d0
   886  7b57 64046406           	+CLR32 d1
   887  7b5b 20c480             	jsr setint
   888  7b5e a9ffff             	lda #$ffff
   889  7b61 8500               	sta d0
   890  7b63 8502               	sta d0+2
   891  7b65 60                 	rts
   892                          
   893                          ; ---------------------------------------------------------------- strings
   894                          
   895                          ; D1 = (D0 + 1) and -2
   896                          nm_even:
   897  7b66 18                 	clc
   898  7b67 a500               	lda d0
   899  7b69 690100             	adc #1
   900  7b6c 29feff             	and #$fffe
   901  7b6f 8504               	sta d1
   902  7b71 a502               	lda d0+2
   903  7b73 690000             	adc #0
   904  7b76 8506               	sta d1+2
   905  7b78 60                 	rts
   906                          
   907                          ; room for D0 bytes of temporary string -> A0. keeps D0
   908                          talloc:
   909  7b79 20667b             	jsr nm_even
   910  7b7c a02000b7388520c8...	+LDD32 D_TMPPTR,a0
   911  7b89 38a520e5048520a5...	+SUB32 d1,a0
   912  7b96 a01e00             	ldy #D_STRTOP+2
   913  7b99 a522               	lda a0+2
   914  7b9b d738               	cmp [a6],y
   915  7b9d d007               	bne @c
   916  7b9f a01c00             	ldy #D_STRTOP
   917  7ba2 a520               	lda a0
   918  7ba4 d738               	cmp [a6],y
   919                          @c:
   920  7ba6 b003               	bcs @ok
   921  7ba8 4ceb74             	jmp nm_om
   922                          @ok:
   923  7bab a02000a5209738c8...	+STD32 a0,D_TMPPTR
   924  7bb8 60                 	rts
   925                          
   926                          ; copy D0 bytes from A0 to A1 (A0 and A1 end after them, D0 = 0)
   927                          copyb:
   928  7bb9 a500               	lda d0
   929  7bbb 0502               	ora d0+2
   930  7bbd f03f               	beq @r
   931  7bbf a00000             	ldy #0
   932  7bc2 a600               	ldx d0				; X: the count mod 65536, D0+2: the 64K rounds left
   933  7bc4 d002               	bne @l
   934  7bc6 c602               	dec d0+2
   935                          @l:
   936  7bc8 e220               	+A8
   937  7bca b720               	lda [a0],y
   938  7bcc 9724               	sta [a1],y
   939  7bce c220               	+A16
   940  7bd0 c8                 	iny
   941  7bd1 d004               	bne @n
   942  7bd3 e622               	inc a0+2
   943  7bd5 e626               	inc a1+2
   944                          @n:
   945  7bd7 ca                 	dex
   946  7bd8 d0ee               	bne @l
   947  7bda a502               	lda d0+2
   948  7bdc f004               	beq @d
   949  7bde c602               	dec d0+2
   950  7be0 80e6               	bra @l
   951                          @d:
   952  7be2 6400               	stz d0
   953  7be4 98                 	tya
   954  7be5 18                 	clc
   955  7be6 6520               	adc a0
   956  7be8 8520               	sta a0
   957  7bea a522               	lda a0+2
   958  7bec 690000             	adc #0
   959  7bef 8522               	sta a0+2
   960  7bf1 98                 	tya
   961  7bf2 18                 	clc
   962  7bf3 6524               	adc a1
   963  7bf5 8524               	sta a1
   964  7bf7 a526               	lda a1+2
   965  7bf9 690000             	adc #0
   966  7bfc 8526               	sta a1+2
   967                          @r:
   968  7bfe 60                 	rts
   969                          
   970                          ; VA = a new temporary string of D0 bytes -> A0 = where to put them. keeps D0
   971                          mkstr:
   972  7bff a502               	lda d0+2
   973  7c01 d026               	bne nm_lsj
   974  7c03 20797b             	jsr talloc
   975                          nm_setstr:
   976  7c06 a90300             	lda #T_STR
   977  7c09 a080009738         	+STD D_VA
   978  7c0e a08400a5209738c8...	+STD32 a0,D_VA+4
   979  7c1b a08800a5009738c8...	+STD32 d0,D_VA+8
   980  7c28 60                 	rts
   981                          nm_lsj:
   982  7c29 4cf174             	jmp nm_ls
   983                          
   984                          ; VA = VB + VA (strings)
   985                          concat:
   986  7c2c a09800b7388500c8...	+LDD32 D_VB+8,d0
   987  7c39 a08800             	ldy #D_VA+8
   988  7c3c 18                 	clc
   989  7c3d a500               	lda d0
   990  7c3f 7738               	adc [a6],y
   991  7c41 8500               	sta d0
   992  7c43 c8                 	iny
   993  7c44 c8                 	iny
   994  7c45 a502               	lda d0+2
   995  7c47 7738               	adc [a6],y
   996  7c49 8502               	sta d0+2
   997  7c4b d0dc               	bne nm_lsj
   998  7c4d 20797b             	jsr talloc
   999  7c50 a5208524a5228526   	+MOV32 a0,a1
  1000  7c58 d422d420           	+PUSH32 a0
  1001  7c5c d402d400           	+PUSH32 d0
  1002  7c60 a09400b7388520c8...	+LDD32 D_VB+4,a0
  1003  7c6d a09800b7388500c8...	+LDD32 D_VB+8,d0
  1004  7c7a 20b97b             	jsr copyb
  1005  7c7d a08400b7388520c8...	+LDD32 D_VA+4,a0
  1006  7c8a a08800b7388500c8...	+LDD32 D_VA+8,d0
  1007  7c97 20b97b             	jsr copyb
  1008  7c9a 688500688502       	+POP32 d0
  1009  7ca0 688520688522       	+POP32 a0
  1010  7ca6 825dff             	brl nm_setstr
  1011                          
  1012                          ; nm_sz = the size of a heap block holding as many characters as the long at direct
  1013                          ; page X (BLKSIZE: ((n + 1) and -2) + 8)
  1014                          nm_bsz:
  1015  7ca9 18                 	clc
  1016  7caa b500               	lda 0,x
  1017  7cac 690900             	adc #9
  1018  7caf 29feff             	and #$fffe
  1019  7cb2 85ac               	sta nm_sz
  1020  7cb4 b502               	lda 2,x
  1021  7cb6 690000             	adc #0
  1022  7cb9 85ae               	sta nm_sz+2
  1023  7cbb 60                 	rts
  1024                          
  1025                          ; D1 = BLKSIZE(D0)
  1026                          nm_blksz:
  1027  7cbc a20000             	ldx #d0
  1028  7cbf 20a97c             	jsr nm_bsz
  1029  7cc2 a5ac8504a5ae8506   	+MOV32 nm_sz,d1
  1030  7cca 60                 	rts
  1031                          
  1032                          ; A0 = STRTOP, A2 = A0 + D1: carry set if A2 <= TMPPTR (it fits)
  1033                          nm_fit:
  1034  7ccb a01c00b7388520c8...	+LDD32 D_STRTOP,a0
  1035  7cd8 18                 	clc
  1036  7cd9 a520               	lda a0
  1037  7cdb 6504               	adc d1
  1038  7cdd 8528               	sta a2
  1039  7cdf a522               	lda a0+2
  1040  7ce1 6506               	adc d1+2
  1041  7ce3 852a               	sta a2+2
  1042  7ce5 a02200             	ldy #D_TMPPTR+2
  1043  7ce8 b738               	lda [a6],y
  1044  7cea c52a               	cmp a2+2
  1045  7cec d007               	bne @r
  1046  7cee a02000             	ldy #D_TMPPTR
  1047  7cf1 b738               	lda [a6],y
  1048  7cf3 c528               	cmp a2
  1049                          @r:
  1050  7cf5 60                 	rts
  1051                          
  1052                          ; store the string VA in the descriptor at A1 (a string variable)
  1053                          strassign:
  1054  7cf6 a08800b7388500c8...	+LDD32 D_VA+8,d0
  1055  7d03 a500               	lda d0
  1056  7d05 0502               	ora d0+2
  1057  7d07 d018               	bne @ne
  1058  7d09 20fe7d             	jsr freestr			; empty
  1059  7d0c a90000             	lda #0
  1060  7d0f 8724               	sta [a1]
  1061  7d11 a00200             	ldy #2
  1062  7d14 9724               	sta [a1],y
  1063  7d16 a00400             	ldy #4
  1064  7d19 9724               	sta [a1],y
  1065  7d1b a00600             	ldy #6
  1066  7d1e 9724               	sta [a1],y
  1067  7d20 60                 	rts
  1068                          @ne:
  1069  7d21 20bc7c             	jsr nm_blksz
  1070  7d24 20cb7c             	jsr nm_fit
  1071  7d27 b045               	bcs @ok
  1072  7d29 d402d400           	+PUSH32 d0
  1073  7d2d d406d404           	+PUSH32 d1
  1074  7d31 d426d424           	+PUSH32 a1
  1075  7d35 18a5386984008540...	+LEAD D_VA+4,t0			; the source can move too
  1076  7d44 a04400a5409738c8...	+STD32 t0,D_GCROOT
  1077  7d51 20987e             	jsr gc
  1078  7d54 688524688526       	+POP32 a1
  1079  7d5a 688504688506       	+POP32 d1
  1080  7d60 688500688502       	+POP32 d0
  1081  7d66 20cb7c             	jsr nm_fit
  1082  7d69 b003               	bcs @ok
  1083  7d6b 4ceb74             	jmp nm_om
  1084                          @ok:
  1085  7d6e a01c00a5289738c8...	+STD32 a2,D_STRTOP
  1086  7d7b a524               	lda a1				; owner
  1087  7d7d 8720               	sta [a0]
  1088  7d7f a00200             	ldy #2
  1089  7d82 a526               	lda a1+2
  1090  7d84 9720               	sta [a0],y
  1091  7d86 a00400             	ldy #4				; length
  1092  7d89 a500               	lda d0
  1093  7d8b 9720               	sta [a0],y
  1094  7d8d a00600             	ldy #6
  1095  7d90 a502               	lda d0+2
  1096  7d92 9720               	sta [a0],y
  1097  7d94 18a5206908008520...	+ADDI32 8,a0
  1098  7da3 a520852ca522852e   	+MOV32 a0,a3			; the characters
  1099  7dab d402d400           	+PUSH32 d0
  1100  7daf d426d424           	+PUSH32 a1
  1101  7db3 d42ed42c           	+PUSH32 a3
  1102  7db7 a5208524a5228526   	+MOV32 a0,a1
  1103  7dbf a08400b7388520c8...	+LDD32 D_VA+4,a0
  1104  7dcc 20b97b             	jsr copyb
  1105  7dcf 68852c68852e       	+POP32 a3
  1106  7dd5 688524688526       	+POP32 a1
  1107  7ddb 688500688502       	+POP32 d0
  1108  7de1 20fe7d             	jsr freestr
  1109  7de4 a52c               	lda a3
  1110  7de6 8724               	sta [a1]
  1111  7de8 a00200             	ldy #2
  1112  7deb a52e               	lda a3+2
  1113  7ded 9724               	sta [a1],y
  1114  7def a00400             	ldy #4
  1115  7df2 a500               	lda d0
  1116  7df4 9724               	sta [a1],y
  1117  7df6 a00600             	ldy #6
  1118  7df9 a502               	lda d0+2
  1119  7dfb 9724               	sta [a1],y
  1120                          nm_rts:
  1121  7dfd 60                 	rts
  1122                          
  1123                          ; the descriptor at A1 lets go of its heap block. keeps D0/A1/A3
  1124                          freestr:
  1125  7dfe a724               	lda [a1]
  1126  7e00 8508               	sta d2
  1127  7e02 a00200             	ldy #2
  1128  7e05 b724               	lda [a1],y
  1129  7e07 850a               	sta d2+2
  1130  7e09 0508               	ora d2
  1131  7e0b f0f0               	beq nm_rts
  1132  7e0d a508               	lda d2				; only a heap block can be let go of (a parameter can
  1133  7e0f 4a                 	lsr				; point at program text or a temporary string)
  1134  7e10 b0eb               	bcs nm_rts
  1135  7e12 a01800b7388540c8...	+LDD32 D_STRBOT,t0
  1136  7e1f a50ac542d004a508...	+CMP32 t0,d2
  1137  7e29 906c               	bcc @r
  1138  7e2b a01c00b7388540c8...	+LDD32 D_STRTOP,t0
  1139  7e38 a50ac542d004a508...	+CMP32 t0,d2
  1140  7e42 b053               	bcs @r
  1141  7e44 38                 	sec
  1142  7e45 a508               	lda d2
  1143  7e47 e90800             	sbc #8
  1144  7e4a 8528               	sta a2
  1145  7e4c a50a               	lda d2+2
  1146  7e4e e90000             	sbc #0
  1147  7e51 852a               	sta a2+2
  1148  7e53 a728               	lda [a2]			; the block's owner must be A1
  1149  7e55 c524               	cmp a1
  1150  7e57 d03e               	bne @r
  1151  7e59 a00200             	ldy #2
  1152  7e5c b728               	lda [a2],y
  1153  7e5e c526               	cmp a1+2
  1154  7e60 d035               	bne @r
  1155  7e62 a90000             	lda #0
  1156  7e65 8728               	sta [a2]
  1157  7e67 9728               	sta [a2],y
  1158  7e69 a00400             	ldy #4				; its length
  1159  7e6c b728               	lda [a2],y
  1160  7e6e 8540               	sta t0
  1161  7e70 a00600             	ldy #6
  1162  7e73 b728               	lda [a2],y
  1163  7e75 8542               	sta t0+2
  1164  7e77 a24000             	ldx #t0
  1165  7e7a 20a97c             	jsr nm_bsz
  1166  7e7d a5ac8504a5ae8506   	+MOV32 nm_sz,d1
  1167  7e85 a02400             	ldy #D_GARBAGE
  1168  7e88 18                 	clc
  1169  7e89 b738               	lda [a6],y
  1170  7e8b 6504               	adc d1
  1171  7e8d 9738               	sta [a6],y
  1172  7e8f c8                 	iny
  1173  7e90 c8                 	iny
  1174  7e91 b738               	lda [a6],y
  1175  7e93 6506               	adc d1+2
  1176  7e95 9738               	sta [a6],y
  1177                          @r:
  1178  7e97 60                 	rts
  1179                          
  1180                          ; garbage collection: slide the live strings in the heap down over the dead ones. A live
  1181                          ; block's owner still points at it. D_GCROOT, if set, is one more string pointer to update.
  1182                          ; keeps all the pseudo registers
  1183                          gc:
  1184  7e98 a05c07b7388580c8...	+LDD32 D_GCFLOOR,nm_p		; in an FN/PROC call: only what the call made
  1185  7ea5 a5800582           	+TST32 nm_p
  1186  7ea9 d00d               	bne @fl
  1187  7eab a01800b7388580c8...	+LDD32 D_STRBOT,nm_p
  1188                          @fl:
  1189  7eb8 a5808584a5828586   	+MOV32 nm_p,nm_q		; nm_p: from, nm_q: to
  1190  7ec0 a01c00b73885a4c8...	+LDD32 D_STRTOP,nm_top
  1191  7ecd a04400b73885b4c8...	+LDD32 D_GCROOT,nm_root
  1192                          @l:
  1193  7eda a582c5a6d004a580...	+CMP32 nm_top,nm_p
  1194  7ee4 9042               	bcc @go
  1195  7ee6 a01c00a5849738c8...	+STD32 nm_q,D_STRTOP
  1196  7ef3 a02400a900009738...	+CLRD32 D_GARBAGE
  1197  7eff a04400a900009738...	+CLRD32 D_GCROOT
  1198  7f0b 60                 	rts
  1199                          @same:
  1200  7f0c 18a58465ac8584a5...	+ADD32 nm_sz,nm_q
  1201                          @dead:
  1202  7f19 18a58065ac8580a5...	+ADD32 nm_sz,nm_p
  1203  7f26 80b2               	bra @l
  1204                          @go:
  1205  7f28 a00400             	ldy #4				; the length
  1206  7f2b b780               	lda [nm_p],y
  1207  7f2d 85a8               	sta nm_bl
  1208  7f2f c8                 	iny
  1209  7f30 c8                 	iny
  1210  7f31 b780               	lda [nm_p],y
  1211  7f33 85aa               	sta nm_bl+2
  1212  7f35 a2a800             	ldx #nm_bl
  1213  7f38 20a97c             	jsr nm_bsz
  1214  7f3b a780               	lda [nm_p]			; owner
  1215  7f3d 85b0               	sta nm_own
  1216  7f3f a00200             	ldy #2
  1217  7f42 b780               	lda [nm_p],y
  1218  7f44 85b2               	sta nm_own+2
  1219  7f46 05b0               	ora nm_own
  1220  7f48 f0cf               	beq @dead
  1221  7f4a 18                 	clc				; nm_e = from + 8
  1222  7f4b a580               	lda nm_p
  1223  7f4d 690800             	adc #8
  1224  7f50 85bc               	sta nm_e
  1225  7f52 a582               	lda nm_p+2
  1226  7f54 690000             	adc #0
  1227  7f57 85be               	sta nm_e+2
  1228  7f59 a7b0               	lda [nm_own]
  1229  7f5b c5bc               	cmp nm_e
  1230  7f5d d0ba               	bne @dead
  1231  7f5f b7b0               	lda [nm_own],y
  1232  7f61 c5be               	cmp nm_e+2
  1233  7f63 d0b4               	bne @dead
  1234  7f65 18                 	clc				; the owner points at the new place
  1235  7f66 a584               	lda nm_q
  1236  7f68 690800             	adc #8
  1237  7f6b 87b0               	sta [nm_own]
  1238  7f6d a586               	lda nm_q+2
  1239  7f6f 690000             	adc #0
  1240  7f72 97b0               	sta [nm_own],y
  1241  7f74 a5b4               	lda nm_root
  1242  7f76 05b6               	ora nm_root+2
  1243  7f78 f04c               	beq @mv
  1244  7f7a a7b4               	lda [nm_root]			; root pointer
  1245  7f7c 85b8               	sta nm_r
  1246  7f7e b7b4               	lda [nm_root],y
  1247  7f80 85ba               	sta nm_r+2
  1248  7f82 a5bac5bed004a5b8...	+CMP32 nm_e,nm_r
  1249  7f8c 9038               	bcc @mv
  1250  7f8e 18a5bc65a885bca5...	+ADD32 nm_bl,nm_e
  1251  7f9b a5bac5bed004a5b8...	+CMP32 nm_e,nm_r
  1252  7fa5 f002               	beq @rt
  1253  7fa7 b01d               	bcs @mv
  1254                          @rt:
  1255  7fa9 18                 	clc
  1256  7faa a5b8               	lda nm_r
  1257  7fac 6584               	adc nm_q
  1258  7fae 85b8               	sta nm_r
  1259  7fb0 a5ba               	lda nm_r+2
  1260  7fb2 6586               	adc nm_q+2
  1261  7fb4 85ba               	sta nm_r+2
  1262  7fb6 38                 	sec
  1263  7fb7 a5b8               	lda nm_r
  1264  7fb9 e580               	sbc nm_p
  1265  7fbb 87b4               	sta [nm_root]
  1266  7fbd a00200             	ldy #2
  1267  7fc0 a5ba               	lda nm_r+2
  1268  7fc2 e582               	sbc nm_p+2
  1269  7fc4 97b4               	sta [nm_root],y
  1270                          @mv:
  1271  7fc6 a586c582d004a584...	+CMP32 nm_p,nm_q
  1272  7fd0 d003               	bne @cp
  1273  7fd2 4c0c7f             	jmp @same
  1274                          @cp:
  1275  7fd5 a5ae               	lda nm_sz+2			; X = words to move
  1276  7fd7 4a                 	lsr
  1277  7fd8 a5ac               	lda nm_sz
  1278  7fda 6a                 	ror
  1279  7fdb aa                 	tax
  1280  7fdc a00000             	ldy #0
  1281                          @c:
  1282  7fdf b780               	lda [nm_p],y
  1283  7fe1 9784               	sta [nm_q],y
  1284  7fe3 c8                 	iny
  1285  7fe4 c8                 	iny
  1286  7fe5 d004               	bne @cn
  1287  7fe7 e682               	inc nm_p+2
  1288  7fe9 e686               	inc nm_q+2
  1289                          @cn:
  1290  7feb ca                 	dex
  1291  7fec d0f1               	bne @c
  1292  7fee 98                 	tya
  1293  7fef 18                 	clc
  1294  7ff0 6580               	adc nm_p
  1295  7ff2 8580               	sta nm_p
  1296  7ff4 a582               	lda nm_p+2
  1297  7ff6 690000             	adc #0
  1298  7ff9 8582               	sta nm_p+2
  1299  7ffb 98                 	tya
  1300  7ffc 18                 	clc
  1301  7ffd 6584               	adc nm_q
  1302  7fff 8584               	sta nm_q
  1303  8001 a586               	lda nm_q+2
  1304  8003 690000             	adc #0
  1305  8006 8586               	sta nm_q+2
  1306  8008 82cffe             	brl @l
  1307                          
  1308                          ; ---------------------------------------------------------------- evaluation helpers
  1309                          
  1310                          evalnum:
  1311  800b 20f73b             	jsr eval
  1312  800e a08000b738         	+LDD D_VA
  1313  8013 c90300             	cmp #T_STR
  1314  8016 f001               	beq @tm
  1315  8018 60                 	rts
  1316                          @tm:
  1317  8019 4ce574             	jmp nm_tm
  1318                          
  1319                          evalstr:
  1320  801c 20f73b             	jsr eval
  1321  801f a08000b738         	+LDD D_VA
  1322  8024 c90300             	cmp #T_STR
  1323  8027 d001               	bne @tm
  1324  8029 60                 	rts
  1325                          @tm:
  1326  802a 4ce574             	jmp nm_tm
  1327                          
  1328                          ; -> D0:D1
  1329                          evalint:
  1330  802d 200b80             	jsr evalnum
  1331  8030 18a5386980008520...	+LEAD D_VA,a0
  1332  803f 4cf774             	jmp toint
  1333                          
  1334                          ; a 24 bit address -> D1
  1335                          evaladdr:
  1336  8042 202d80             	jsr evalint
  1337  8045 a506               	lda d1+2
  1338  8047 c90001             	cmp #$0100
  1339  804a 800c               	bra nm_chk
  1340                          
  1341                          ; 0-255 -> D1
  1342                          evalbyte:
  1343  804c 202d80             	jsr evalint
  1344  804f a506               	lda d1+2
  1345  8051 d00e               	bne nm_fcj
  1346  8053 a504               	lda d1
  1347  8055 c90001             	cmp #256
  1348                          nm_chk:					; carry clear and D0 = 0, or Illegal function call
  1349  8058 b007               	bcs nm_fcj
  1350  805a a500               	lda d0
  1351  805c 0502               	ora d0+2
  1352  805e d001               	bne nm_fcj
  1353  8060 60                 	rts
  1354                          nm_fcj:
  1355  8061 4cdf74             	jmp nm_fc
  1356                          
  1357                          ; a condition -> D0 = 0 if false (Z set if so)
  1358                          evaltruth:
  1359  8064 200b80             	jsr evalnum
  1360  8067 a08000b738         	+LDD D_VA
  1361  806c c90100             	cmp #T_INT
  1362  806f d021               	bne @f
  1363  8071 a08400b7388500c8...	+LDD32 D_VA+4,d0
  1364  807e a08800             	ldy #D_VA+8
  1365  8081 b738               	lda [a6],y
  1366  8083 0500               	ora d0
  1367  8085 8500               	sta d0
  1368  8087 c8                 	iny
  1369  8088 c8                 	iny
  1370  8089 b738               	lda [a6],y
  1371  808b 0502               	ora d0+2
  1372  808d 8502               	sta d0+2
  1373  808f 0500               	ora d0
  1374  8091 60                 	rts
  1375                          @f:
  1376  8092 203374             	jsr nm_vain
  1377  8095 208774             	jsr nm_class
  1378  8098 290100             	and #1
  1379  809b 490100             	eor #1
  1380  809e 6402               	stz d0+2
  1381  80a0 8500               	sta d0
  1382  80a2 60                 	rts
  1383                          
  1384                          ; ( number ) -> VA
  1385                          pnum:
  1386  80a3 a92800850020c70f   	+EXPECT '('
  1387  80ab 200b80             	jsr evalnum
  1388  80ae 800b               	bra nm_close
  1389                          
  1390                          ; ( string ) -> VA
  1391                          pstrarg:
  1392  80b0 a92800850020c70f   	+EXPECT '('
  1393  80b8 201c80             	jsr evalstr
  1394                          nm_close:
  1395  80bb a92900850020c70f   	+EXPECT ')'
  1396  80c3 60                 	rts
  1397                          
  1398                          ; VA = the integer D0:D1
  1399                          setint:
  1400  80c4 a90100             	lda #T_INT
  1401  80c7 a080009738         	+STD D_VA
  1402  80cc a08400             	ldy #D_VA+4
  1403  80cf a20000             	ldx #0
  1404  80d2 b500               -	lda d0,x
  1405  80d4 9738               	sta [a6],y
  1406  80d6 c8                 	iny
  1407  80d7 c8                 	iny
  1408  80d8 e8                 	inx
  1409  80d9 e8                 	inx
  1410  80da e00800             	cpx #8
  1411  80dd d0f3               	bne -
  1412  80df 60                 	rts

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
    16  80e0 20a380             	jsr pnum
    17  80e3 204d81             	jsr fu_vaflt
    18  80e6 a08400             	ldy #D_VA+4
    19                          ; the float at D_Y(A6) -> FACC (fu_yarg: -> FARG). changes A, X, Y, t0
    20                          fu_yacc:
    21  80e9 a20000             	ldx #0
    22                          fu_yfp:
    23  80ec a90500             	lda #5
    24  80ef 8540               	sta t0
    25  80f1 b738               -	lda [a6],y
    26  80f3 9fe0fc1b           	sta FPACC,x
    27  80f7 c8                 	iny
    28  80f8 c8                 	iny
    29  80f9 e8                 	inx
    30  80fa e8                 	inx
    31  80fb c640               	dec t0
    32  80fd d0f2               	bne -
    33  80ff 60                 	rts
    34                          fu_yarg:
    35  8100 a21000             	ldx #FPARG-FPACC
    36  8103 80e7               	bra fu_yfp
    37                          
    38                          ; FACC -> the float at D_Y(A6). changes A, X, Y
    39                          fu_accy:
    40  8105 a20000             	ldx #0
    41  8108 bfe0fc1b           -	lda FPACC,x
    42  810c 9738               	sta [a6],y
    43  810e c8                 	iny
    44  810f c8                 	iny
    45  8110 e8                 	inx
    46  8111 e8                 	inx
    47  8112 e00a00             	cpx #10
    48  8115 d0f1               	bne -
    49  8117 60                 	rts
    50                          
    51                          ; FP command: write A (8 bits) to the switch at IO+X -> A = FPCOND (16 bits, Z if 0)
    52                          fu_class:
    53  8118 a92000             	lda #X
    54  811b a25300             	ldx #FP_CLASS-IO
    55                          fu_fp:
    56  811e e220               	+A8
    57  8120 9f00fc1b           	sta IO,x
    58  8124 c220               	+A16
    59  8126 afbffc1b           	lda FPCOND
    60  812a 29ff00             	and #$00ff
    61  812d 60                 	rts
    62                          
    63                          fu_positive:
    64  812e 201881             	jsr fu_class
    65  8131 290300             	and #3
    66  8134 d011               	bne fcerr
    67  8136 60                 	rts
    68                          
    69                          ; A = the byte limit check: D0:D1 must be 0-255 (fu_u8) or 0-65535 (fu_u16)
    70                          fu_u8:
    71  8137 a504               	lda d1
    72  8139 c90001             	cmp #256
    73  813c b009               	bcs fcerr
    74                          fu_u16:
    75  813e a500               	lda d0
    76  8140 0502               	ora d0+2
    77  8142 0506               	ora d1+2
    78  8144 d001               	bne fcerr
    79  8146 60                 	rts
    80                          
    81                          fcerr:
    82  8147 a906004ce31c       	+ERROR E_FC
    83                          
    84                          ; VA to a float / an integer (-> D0:D1), in place
    85                          fu_vaflt:
    86  814d 18a5386980008520...	+LEAD D_VA,a0
    87  815c 4c4f75             	jmp toflt
    88                          fu_vaint:
    89  815f 18a5386980008520...	+LEAD D_VA,a0
    90  816e 4cf774             	jmp toint
    91                          
    92                          ; VA (a string) -> A0 = its text, D0 = its length
    93                          fu_vastr:
    94  8171 a08400b7388520c8...	+LDD32 D_VA+4,a0
    95  817e a08800b7388500c8...	+LDD32 D_VA+8,d0
    96  818b 60                 	rts
    97                          
    98                          ; Z set if the next character at A5 (after spaces) is A. fu_take also takes it
    99                          fu_isnext:
   100  818c 48                 	pha
   101  818d 20b60f             	jsr peek
   102  8190 68                 	pla
   103  8191 4500               	eor d0
   104  8193 29ff00             	and #$00ff
   105  8196 60                 	rts
   106                          fu_take:
   107  8197 208c81             	jsr fu_isnext
   108  819a d009               	bne +
   109  819c e634d002e636       	+INC32 a5
   110  81a2 a90000             	lda #0
   111  81a5 60                 +	rts
   112                          
   113                          ; VA = an integer: fu_setsx: A (signed 16 bits); fu_set32s: D1 (signed 32 bits);
   114                          ; fu_setb: A.b; fu_setw: A.w; fu_setd1: D1 (unsigned); fu_zero: 0
   115                          fu_setsx:
   116  81a6 8504               	sta d1
   117  81a8 0a                 	asl
   118  81a9 a90000             	lda #0
   119  81ac 9001               	bcc +
   120  81ae 3a                 	dec
   121  81af 8506               +	sta d1+2
   122  81b1 801a               	bra fu_setd0a
   123                          fu_set32s:
   124  81b3 a506               	lda d1+2
   125  81b5 0a                 	asl
   126  81b6 a90000             	lda #0
   127  81b9 9012               	bcc fu_setd0a
   128  81bb 3a                 	dec
   129  81bc 800f               	bra fu_setd0a
   130                          fu_zero:
   131  81be a90000             	lda #0
   132  81c1 8003               	bra fu_setw
   133                          fu_setb:
   134  81c3 29ff00             	and #$00ff
   135                          fu_setw:
   136  81c6 8504               	sta d1
   137  81c8 6406               	stz d1+2
   138                          fu_setd1:
   139  81ca a90000             	lda #0
   140                          fu_setd0a:
   141  81cd 8500               	sta d0
   142  81cf 8502               	sta d0+2
   143  81d1 4cc480             	jmp setint
   144                          
   145                          fn_sgn:
   146  81d4 20a380             	jsr pnum
   147  81d7 a08000b738         	+LDD D_VA
   148  81dc c90100             	cmp #T_INT
   149  81df d01a               	bne @f
   150  81e1 a08600             	ldy #D_VA+6
   151  81e4 b738               	lda [a6],y			; the top word
   152  81e6 302c               	bmi @neg
   153  81e8 a08400             	ldy #D_VA+4
   154  81eb 1738               	ora [a6],y
   155  81ed a08800             	ldy #D_VA+8
   156  81f0 1738               	ora [a6],y
   157  81f2 a08a00             	ldy #D_VA+10
   158  81f5 1738               	ora [a6],y
   159  81f7 f0ad               	beq fu_setsx
   160  81f9 800f               	bra @one
   161                          @f:
   162  81fb a08400             	ldy #D_VA+4
   163  81fe 20e980             	jsr fu_yacc
   164  8201 201881             	jsr fu_class
   165  8204 4a                 	lsr
   166  8205 b008               	bcs @zero
   167  8207 4a                 	lsr
   168  8208 b00a               	bcs @neg
   169                          @one:
   170  820a a90100             	lda #1
   171  820d 8097               	bra fu_setsx
   172                          @zero:
   173  820f a90000             	lda #0
   174  8212 8092               	bra fu_setsx
   175                          @neg:
   176  8214 a9ffff             	lda #$ffff
   177  8217 808d               	bra fu_setsx
   178                          
   179                          ; INT(number or string): the largest integer not above it. A string that isn't a number is 0
   180                          ; (fn_round: A = the FP_FUNC command instead of D6)
   181                          fn_int:
   182  8219 a92400             	lda #X+4			; floor
   183                          fn_round:
   184  821c 48                 	pha
   185  821d 20b688             	jsr pnum0
   186  8220 a08000b738         	+LDD D_VA
   187  8225 c90300             	cmp #T_STR
   188  8228 d00f               	bne @n
   189  822a 207181             	jsr fu_vastr
   190  822d 20b77a             	jsr strnum
   191  8230 a5000502           	+TST32 d0
   192  8234 f003               	beq @n
   193  8236 68                 	pla
   194  8237 8085               	bra fu_zero
   195                          @n:
   196  8239 a08000b738         	+LDD D_VA
   197  823e c90100             	cmp #T_INT
   198  8241 f021               	beq @r
   199  8243 a08400             	ldy #D_VA+4
   200  8246 20e980             	jsr fu_yacc
   201  8249 68                 	pla
   202  824a a25200             	ldx #FP_FUNC-IO
   203  824d 201e81             	jsr fu_fp
   204  8250 a92000             	lda #X
   205  8253 a25400             	ldx #FP_ISAVEC-IO
   206  8256 201e81             	jsr fu_fp
   207  8259 292000             	and #$20
   208  825c d008               	bne @ov
   209  825e 20c074             	jsr rdfpint
   210  8261 4cc480             	jmp setint
   211                          @r:
   212  8264 68                 	pla
   213  8265 60                 	rts
   214                          @ov:
   215  8266 a904004ce31c       	+ERROR E_OV
   216                          
   217                          fn_fix:
   218  826c a92600             	lda #X+6			; toward zero
   219  826f 80ab               	bra fn_round
   220                          fn_cint:
   221  8271 a92700             	lda #X+7			; nearest
   222  8274 80a6               	bra fn_round
   223                          
   224                          fn_abs:
   225  8276 20a380             	jsr pnum
   226  8279 a08000b738         	+LDD D_VA
   227  827e c90100             	cmp #T_INT
   228  8281 d00a               	bne @f
   229  8283 a08600             	ldy #D_VA+6
   230  8286 b738               	lda [a6],y
   231  8288 100d               	bpl @r
   232  828a 4cb93d             	jmp negva
   233                          @f:
   234  828d a08c00             	ldy #D_VA+12			; the sign and exponent word
   235  8290 b738               	lda [a6],y
   236  8292 29ff7f             	and #$7fff
   237  8295 9738               	sta [a6],y
   238                          @r:
   239  8297 60                 	rts
   240                          
   241                          fn_sqr:
   242  8298 20e080             	jsr pflt
   243  829b 201881             	jsr fu_class
   244  829e 290200             	and #2
   245  82a1 f003               	beq +
   246  82a3 4c4781             	jmp fcerr
   247  82a6 a92100             +	lda #X+1
   248  82a9 805f               	bra fu_fpfunc
   249                          
   250                          fn_log:
   251  82ab 20e080             	jsr pflt
   252  82ae 202e81             	+POSITIVE
   253  82b1 a92000             	lda #X
   254  82b4 a24600             	ldx #FP_LN-IO
   255  82b7 8054               	bra fu_fpres
   256                          
   257                          fn_log10:
   258  82b9 20e080             	jsr pflt
   259  82bc 202e81             	+POSITIVE
   260  82bf a92000             	lda #X+0
   261  82c2 8046               	bra fu_fpfunc
   262                          
   263                          fn_exp:
   264  82c4 a92000             	lda #X
   265  82c7 a24900             	ldx #FP_EXP-IO
   266  82ca 8035               	bra fu_pfx
   267                          fn_sin:
   268  82cc a92000             	lda #X
   269  82cf a24a00             	ldx #FP_SIN-IO
   270  82d2 802d               	bra fu_pfx
   271                          fn_cos:
   272  82d4 a92000             	lda #X
   273  82d7 a24b00             	ldx #FP_COS-IO
   274  82da 8025               	bra fu_pfx
   275                          fn_tan:
   276  82dc a92000             	lda #X
   277  82df a24c00             	ldx #FP_TAN-IO
   278  82e2 801d               	bra fu_pfx
   279                          fn_atn:
   280  82e4 a92000             	lda #X
   281  82e7 a24d00             	ldx #FP_ATN-IO
   282  82ea 8015               	bra fu_pfx
   283                          fn_asn:
   284  82ec a92800             	lda #X+8
   285  82ef 800d               	bra fu_pffunc
   286                          fn_acs:
   287  82f1 a92900             	lda #X+9
   288  82f4 8008               	bra fu_pffunc
   289                          
   290                          fn_pi:
   291  82f6 a93000             	lda #X+16
   292  82f9 a24000             	ldx #FP_INIT-IO
   293  82fc 800f               	bra fu_fpres
   294                          
   295                          ; ( number ) to FACC, then the FP command A at IO+X, then fresult (fu_pffunc: an FP_FUNC)
   296                          fu_pffunc:
   297  82fe a25200             	ldx #FP_FUNC-IO
   298                          fu_pfx:
   299  8301 48                 	pha
   300  8302 da                 	phx
   301  8303 20e080             	jsr pflt
   302  8306 fa                 	plx
   303  8307 68                 	pla
   304  8308 8003               	bra fu_fpres
   305                          fu_fpfunc:
   306  830a a25200             	ldx #FP_FUNC-IO
   307                          fu_fpres:
   308  830d 201e81             	jsr fu_fp
   309                          ; FACC -> VA, after checking it
   310                          fresult:
   311  8310 209974             	jsr fcheck
   312  8313 a08400             	ldy #D_VA+4
   313  8316 200581             	jsr fu_accy
   314  8319 a90200             	lda #T_FLT
   315  831c a080009738         	+STD D_VA
   316  8321 60                 	rts
   317                          
   318                          ; D0:D1 = 8 random bytes
   319                          fu_rnd8:
   320  8322 a20700             	ldx #7
   321  8325 e220               	+A8
   322  8327 8f21fc1b           -	sta IO_RANDBYTE			; makes a new random byte
   323  832b af21fc1b           	lda IO_RANDBYTE
   324  832f 9500               	sta d0,x
   325  8331 ca                 	dex
   326  8332 10f3               	bpl -
   327  8334 c220               	+A16
   328  8336 60                 	rts
   329                          
   330                          ; RND or RND(x): a random number from 0 up to (not including) 1
   331                          fn_rnd:
   332  8337 a92800             	lda #'('
   333  833a 208c81             	jsr fu_isnext
   334  833d d003               	bne @g
   335  833f 20a380             	jsr pnum
   336                          @g:
   337  8342 202283             	jsr fu_rnd8
   338  8345 a502               	lda d0+2
   339  8347 29ff3f             	and #$3fff			; 62 bits
   340  834a 8502               	sta d0+2
   341  834c 20a774             	jsr wrfpint
   342  834f a92000             	lda #X
   343  8352 a24700             	ldx #FP_ILOAD-IO
   344  8355 201e81             	jsr fu_fp
   345  8358 a900008500a90040...	+LDI32 $40000000,d0		; 2^62
   346  8362 64046406           	+CLR32 d1
   347  8366 20a774             	jsr wrfpint
   348  8369 a96000             	lda #XA
   349  836c a24700             	ldx #FP_ILOAD-IO
   350  836f 201e81             	jsr fu_fp
   351  8372 a92000             	lda #X
   352  8375 a24300             	ldx #FP_DIV-IO
   353  8378 8093               	bra fu_fpres
   354                          
   355                          ; ---------------------------------------------------------------- time
   356                          
   357                          ; TIMEGET: read the clock. TIME$ and the TIME... variables all describe that moment
   358                          st_timeget:
   359  837a e220               	+A8
   360  837c 8fb2fc1b           	sta IO_CLOCK_UPDATE
   361  8380 c220               	+A16
   362  8382 60                 	rts
   363                          
   364                          ; ---------------------------------------------------------------- SLEEP, BEEP
   365                          
   366                          ; SLEEP ms: wait ms milliseconds (0 to 2^32 - 1), by the clock; Ctrl-Z stops it. It waits
   367                          ; up to 30000 ms at a time (beepnow counts within a minute). t4 = the ms left (32 bits),
   368                          ; t5 = this time's, t2 = when it began
   369                          st_sleep:
   370  8383 202d80             	jsr evalint
   371  8386 a5000502           	+TST32 d0
   372  838a d04c               	bne @fc
   373  838c a504               	lda d1
   374  838e 8550               	sta t4
   375  8390 a506               	lda d1+2
   376  8392 8552               	sta t4+2
   377                          @chunk:
   378  8394 a550               	lda t4
   379  8396 0552               	ora t4+2
   380  8398 d001               	bne +
   381  839a 60                 	rts
   382  839b a552               +	lda t4+2			; this time's: up to 30000
   383  839d d007               	bne @big
   384  839f a550               	lda t4
   385  83a1 c93175             	cmp #30001
   386  83a4 9003               	bcc @small
   387                          @big:
   388  83a6 a93075             	lda #30000
   389                          @small:
   390  83a9 8554               	sta t5
   391  83ab a550               	lda t4
   392  83ad 38                 	sec
   393  83ae e554               	sbc t5
   394  83b0 8550               	sta t4
   395  83b2 a552               	lda t4+2
   396  83b4 e90000             	sbc #0
   397  83b7 8552               	sta t4+2
   398  83b9 208485             	jsr beepnow
   399  83bc 8548               	sta t2
   400                          @w:
   401  83be 209419             	jsr brkkey			; Ctrl-Z?
   402  83c1 f003               	beq @nb
   403  83c3 4c9721             	jmp do_break
   404                          @nb:
   405  83c6 208485             	jsr beepnow
   406  83c9 38                 	sec
   407  83ca e548               	sbc t2
   408  83cc b004               	bcs +
   409  83ce 18                 	clc
   410  83cf 6960ea             	adc #60000			; (past a minute)
   411  83d2 c554               +	cmp t5
   412  83d4 90e8               	bcc @w
   413  83d6 80bc               	bra @chunk
   414                          @fc:
   415  83d8 4cdf74             	jmp nm_fc
   416                          
   417                          
   418                          ; BEEP frequency, ms [, volume [, pan]]: a sine wave of 1-7000 Hz for 0-30000 ms, at a
   419                          ; volume of 0-65535 (default $B000) and a pan of -32768 (left) to 32767 (right; default
   420                          ; 0, the middle), on voice 31 (docs/audio.md), then silence. It waits (Ctrl-Z stops it). One cycle of the sine plays over and over:
   421                          ; the longest of the tables (64 samples ... 4) that the rate (frequency x samples, up to
   422                          ; 28000 a second) allows. t4 = the frequency, t5 = the time, t4+2 = the volume, t5+2 =
   423                          ; the pan, t6 = the table, t7 = its samples, t3 = the rate, t2 = when it started
   424                          st_beep:
   425  83db 202d80             	jsr evalint
   426  83de a5000502           	+TST32 d0
   427  83e2 d02f               	bne @fc1
   428  83e4 a506               	lda d1+2
   429  83e6 d02b               	bne @fc1
   430  83e8 a504               	lda d1
   431  83ea f027               	beq @fc1
   432  83ec c9591b             	cmp #7001
   433  83ef b022               	bcs @fc1
   434  83f1 8550               	sta t4
   435  83f3 a92c00850020c70f   	+EXPECT ','
   436  83fb 202d80             	jsr evalint
   437  83fe a5000502           	+TST32 d0
   438  8402 d00f               	bne @fc1
   439  8404 a506               	lda d1+2
   440  8406 d00b               	bne @fc1
   441  8408 a504               	lda d1
   442  840a c93175             	cmp #30001
   443  840d b004               	bcs @fc1
   444  840f 8554               	sta t5
   445  8411 8003               	bra +
   446                          @fc1:
   447  8413 4cdf74             	jmp nm_fc
   448  8416 a900b0             +	lda #$b000			; (the volume and the pan, if they aren't given)
   449  8419 8552               	sta t4+2
   450  841b 6456               	stz t5+2
   451  841d 20b60f             	jsr peek
   452  8420 c92c00             	cmp #','
   453  8423 d050               	bne @args
   454  8425 e634d002e636       	+INC32 a5
   455  842b 202d80             	jsr evalint			; the volume: 0-65535
   456  842e a5000502           	+TST32 d0
   457  8432 d0df               	bne @fc1
   458  8434 a506               	lda d1+2
   459  8436 d0db               	bne @fc1
   460  8438 a504               	lda d1
   461  843a 8552               	sta t4+2
   462  843c 20b60f             	jsr peek
   463  843f c92c00             	cmp #','
   464  8442 d031               	bne @args
   465  8444 e634d002e636       	+INC32 a5
   466  844a 202d80             	jsr evalint			; the pan: -32768 to 32767
   467  844d a500               	lda d0
   468  844f 2502               	and d0+2
   469  8451 c9ffff             	cmp #$ffff
   470  8454 f010               	beq @neg
   471  8456 a5000502           	+TST32 d0
   472  845a d0b7               	bne @fc1
   473  845c a506               	lda d1+2
   474  845e d0b3               	bne @fc1
   475  8460 a504               	lda d1
   476  8462 3039               	bmi @fc				; (32768 and up)
   477  8464 800b               	bra @pan
   478                          @neg:
   479  8466 a506               	lda d1+2			; (negative: D0 is -1, D1 at least -32768)
   480  8468 c9ffff             	cmp #$ffff
   481  846b d0a6               	bne @fc1
   482  846d a504               	lda d1
   483  846f 10a2               	bpl @fc1
   484                          @pan:
   485  8471 a504               	lda d1
   486  8473 8556               	sta t5+2
   487                          @args:
   488  8475 a554               	lda t5
   489  8477 d001               	bne +
   490  8479 60                 	rts
   491  847a a9af85             +	lda #beepsine			; the table: 64 samples while they fit
   492  847d 8558               	sta t6
   493  847f a94000             	lda #64
   494  8482 855c               	sta t7
   495  8484 a20000             	ldx #0
   496                          @t:
   497  8487 a550               	lda t4
   498  8489 dda585             	cmp beeplim,x
   499  848c 9012               	bcc @ok
   500  848e f010               	beq @ok
   501  8490 a558               	lda t6				; (the next table follows)
   502  8492 18                 	clc
   503  8493 655c               	adc t7
   504  8495 8558               	sta t6
   505  8497 465c               	lsr t7
   506  8499 e8                 	inx
   507  849a e8                 	inx
   508  849b 80ea               	bra @t
   509                          @fc:
   510  849d 4cdf74             	jmp nm_fc
   511                          @ok:
   512  84a0 a550               	lda t4				; the rate: the frequency x the samples
   513  84a2 a65c               	ldx t7
   514                          @m:
   515  84a4 e00100             	cpx #1
   516  84a7 f008               	beq @g
   517  84a9 0a                 	asl
   518  84aa 48                 	pha
   519  84ab 8a                 	txa
   520  84ac 4a                 	lsr
   521  84ad aa                 	tax
   522  84ae 68                 	pla
   523  84af 80f3               	bra @m
   524                          @g:
   525  84b1 854c               	sta t3
   526  84b3 af11fd1b           	lda IO_SND_ON			; the sound on, if it isn't (and then the mix / 1:
   527  84b7 298000             	and #$0080			; BEEP alone at its full level)
   528  84ba d010               	bne +
   529  84bc e220               	+A8
   530  84be a980               	lda #$80
   531  84c0 8f11fd1b           	sta IO_SND_ON
   532  84c4 a900               	lda #0
   533  84c6 8f28fd1b           	sta IO_SND_MIX
   534  84ca c220               	+A16
   535  84cc a91d00             +	lda #(CB >> 16)			; start, end, loop start, loop end: the cycle
   536  84cf 8506               	sta d1+2
   537  84d1 a558               	lda t6
   538  84d3 8504               	sta d1
   539  84d5 a20000             	ldx #0
   540  84d8 206585             	jsr beepreg
   541  84db a558               	lda t6
   542  84dd 18                 	clc
   543  84de 655c               	adc t7
   544  84e0 3a                 	dec
   545  84e1 8504               	sta d1
   546  84e3 a20100             	ldx #1
   547  84e6 206585             	jsr beepreg
   548  84e9 a558               	lda t6
   549  84eb 8504               	sta d1
   550  84ed a20200             	ldx #2
   551  84f0 206585             	jsr beepreg
   552  84f3 a558               	lda t6
   553  84f5 18                 	clc
   554  84f6 655c               	adc t7
   555  84f8 3a                 	dec
   556  84f9 8504               	sta d1
   557  84fb a20300             	ldx #3
   558  84fe 206585             	jsr beepreg
   559  8501 6406               	stz d1+2			; the rate
   560  8503 a54c               	lda t3
   561  8505 8504               	sta d1
   562  8507 a20400             	ldx #4
   563  850a 206585             	jsr beepreg
   564  850d a552               	lda t4+2			; the volume, the pan, no filter
   565  850f 8504               	sta d1
   566  8511 a20500             	ldx #5
   567  8514 206585             	jsr beepreg
   568  8517 a556               	lda t5+2
   569  8519 8504               	sta d1
   570  851b a20600             	ldx #6
   571  851e 206585             	jsr beepreg
   572  8521 6404               	stz d1
   573  8523 a20700             	ldx #7
   574  8526 206585             	jsr beepreg
   575  8529 e220               	+A8
   576  852b a91f               	lda #BEEPVOICE
   577  852d 8f07fd1b           	sta IO_SND_TRIGGER
   578  8531 c220               	+A16
   579  8533 208485             	jsr beepnow			; wait: t5 ms by the clock
   580  8536 8548               	sta t2
   581                          @w:
   582  8538 209419             	jsr brkkey			; Ctrl-Z?
   583  853b f00d               	beq @nb
   584  853d e220               	+A8
   585  853f a91f               	lda #BEEPVOICE
   586  8541 8f09fd1b           	sta IO_SND_OFF
   587  8545 c220               	+A16
   588  8547 4c9721             	jmp do_break
   589                          @nb:
   590  854a 208485             	jsr beepnow
   591  854d 38                 	sec
   592  854e e548               	sbc t2
   593  8550 b004               	bcs +
   594  8552 18                 	clc
   595  8553 6960ea             	adc #60000			; (past a minute)
   596  8556 c554               +	cmp t5
   597  8558 90de               	bcc @w
   598  855a e220               	+A8
   599  855c a91f               	lda #BEEPVOICE
   600  855e 8f09fd1b           	sta IO_SND_OFF
   601  8562 c220               	+A16
   602  8564 60                 	rts
   603                          
   604                          ; register X of BEEP's voice = d1 (24 bits)
   605                          beepreg:
   606  8565 a504               	lda d1
   607  8567 8f02fd1b           	sta IO_SND_REG
   608  856b a506               	lda d1+2
   609  856d 29ff00             	and #$00ff
   610  8570 8f04fd1b           	sta IO_SND_REG+2
   611  8574 e220               	+A8
   612  8576 8a                 	txa
   613  8577 8f06fd1b           	sta IO_SND_REG_SELECT
   614  857b a91f               	lda #BEEPVOICE
   615  857d 8f01fd1b           	sta IO_SND_REG_WRITE
   616  8581 c220               	+A16
   617  8583 60                 	rts
   618                          
   619                          ; A = the time within the minute, in ms
   620                          beepnow:
   621  8584 e220               	+A8
   622  8586 8fb2fc1b           	sta IO_CLOCK_UPDATE
   623  858a c220               	+A16
   624  858c afacfc1b           	lda IO_CLOCK_SECOND
   625  8590 29ff00             	and #$00ff
   626  8593 aa                 	tax
   627  8594 afa8fc1b           	lda IO_CLOCK_MS
   628  8598 e00000             -	cpx #0
   629  859b f007               	beq +
   630  859d 18                 	clc
   631  859e 69e803             	adc #1000
   632  85a1 ca                 	dex
   633  85a2 80f4               	bra -
   634  85a4 60                 +	rts
   635                          
   636                          ; the highest frequency each table can play (28000 / its samples)
   637                          beeplim:
   638  85a5 b5016b03d606ac0d...	!word 437,875,1750,3500,7000
   639                          ; one cycle of a sine wave (8 bit signed), as 64 samples, then 32, 16, 8 and 4
   640                          beepsine:
   641                          	; 64 samples
   642  85af 000c1925313c4751...	!byte $00,$0c,$19,$25,$31,$3c,$47,$51,$5a,$62,$6a,$70,$75,$7a,$7d,$7e
   643  85bf 7f7e7d7a75706a62...	!byte $7f,$7e,$7d,$7a,$75,$70,$6a,$62,$5a,$51,$47,$3c,$31,$25,$19,$0c
   644  85cf 00f4e7dbcfc4b9af...	!byte $00,$f4,$e7,$db,$cf,$c4,$b9,$af,$a6,$9e,$96,$90,$8b,$86,$83,$82
   645  85df 818283868b90969e...	!byte $81,$82,$83,$86,$8b,$90,$96,$9e,$a6,$af,$b9,$c4,$cf,$db,$e7,$f4
   646                          	; 32 samples
   647  85ef 001931475a6a757d...	!byte $00,$19,$31,$47,$5a,$6a,$75,$7d,$7f,$7d,$75,$6a,$5a,$47,$31,$19
   648  85ff 00e7cfb9a6968b83...	!byte $00,$e7,$cf,$b9,$a6,$96,$8b,$83,$81,$83,$8b,$96,$a6,$b9,$cf,$e7
   649                          	; 16 samples
   650  860f 00315a757f755a31...	!byte $00,$31,$5a,$75,$7f,$75,$5a,$31,$00,$cf,$a6,$8b,$81,$8b,$a6,$cf
   651                          	; 8 samples
   652  861f 005a7f5a00a681a6   	!byte $00,$5a,$7f,$5a,$00,$a6,$81,$a6
   653                          	; 4 samples
   654  8627 007f0081           	!byte $00,$7f,$00,$81
   655                          
   656                          ; a clock byte at A0 -> VA
   657                          tbyte:
   658  862b a720               	lda [a0]
   659  862d 4cc381             	jmp fu_setb
   660                          ; a 16 bit little endian clock value at A0 -> D1
   661                          tword:
   662  8630 a720               	lda [a0]
   663  8632 8504               	sta d1
   664  8634 6406               	stz d1+2
   665  8636 60                 	rts
   666                          
   667                          fn_tyear:
   668  8637 afaffc1b           	lda IO_CLOCK_YEAR
   669  863b 4cc681             	jmp fu_setw
   670                          fn_tms:
   671  863e afa8fc1b           	lda IO_CLOCK_MS
   672  8642 4cc681             	jmp fu_setw
   673                          fn_tmonth:
   674  8645 afadfc1b           	lda IO_CLOCK_MONTH
   675  8649 4cc381             	jmp fu_setb
   676                          fn_tdom:
   677  864c afaefc1b           	lda IO_CLOCK_DOM
   678  8650 4cc381             	jmp fu_setb
   679                          fn_tdow:
   680  8653 afb1fc1b           	lda IO_CLOCK_DOW
   681  8657 4cc381             	jmp fu_setb
   682                          fn_thour:
   683  865a afaafc1b           	lda IO_CLOCK_HOUR
   684  865e 4cc381             	jmp fu_setb
   685                          fn_tminute:
   686  8661 afabfc1b           	lda IO_CLOCK_MINUTE
   687  8665 4cc381             	jmp fu_setb
   688                          fn_tsecond:
   689  8668 afacfc1b           	lda IO_CLOCK_SECOND
   690  866c 4cc381             	jmp fu_setb
   691                          fn_tepoch:
   692  866f a20200             	ldx #2				; 8 bytes, little endian: low long -> D1, high -> D0
   693  8672 bfa0fc1b           -	lda IO_CLOCK_EPOCH,x
   694  8676 9504               	sta d1,x
   695  8678 bfa4fc1b           	lda IO_CLOCK_EPOCH+4,x
   696  867c 9500               	sta d0,x
   697  867e ca                 	dex
   698  867f ca                 	dex
   699  8680 10f0               	bpl -
   700  8682 4cc480             	jmp setint
   701                          
   702                          ; D1.W as D2.W decimal digits (with leading zeros, more digits if it needs them) at A1
   703                          ; (A1 advances). keeps D0-D3/A0
   704                          tdec:
   705  8685 a504               	lda d1
   706  8687 8560               	sta rt_x
   707  8689 a20000             	ldx #0				; digits (pushed on the stack, last first)
   708                          @l:
   709  868c 6462               	stz rt_x+2
   710  868e a90a00             	lda #10
   711  8691 8564               	sta rt_y
   712  8693 da                 	phx
   713  8694 206300             	jsr rt_divu16
   714  8697 fa                 	plx
   715  8698 a56a               	lda rt_r+2
   716  869a 093000             	ora #'0'
   717  869d 48                 	pha
   718  869e e8                 	inx
   719  869f a568               	lda rt_r
   720  86a1 8560               	sta rt_x
   721  86a3 d0e7               	bne @l
   722                          @z:
   723  86a5 e408               	cpx d2
   724  86a7 b007               	bcs @c
   725  86a9 a93000             	lda #'0'
   726  86ac 48                 	pha
   727  86ad e8                 	inx
   728  86ae 80f5               	bra @z
   729                          @c:
   730  86b0 68                 	pla
   731  86b1 20b886             	jsr fu_put1
   732  86b4 ca                 	dex
   733  86b5 d0f9               	bne @c
   734  86b7 60                 	rts
   735                          
   736                          ; the byte A at A1, A1 + 1
   737                          fu_put1:
   738  86b8 e220               	+A8
   739  86ba 8724               	sta [a1]
   740  86bc c220               	+A16
   741  86be e624d002e626       	+INC32 a1
   742  86c4 60                 	rts
   743                          
   744                          ; TIME$: the time in ISO 8601 form, YYYY-MM-DDTHH:MM:SS.mmm (local time)
   745                          fn_time:
   746  86c5 18a5386900018524...	+LEAD D_NUMBUF,a1
   747  86d4 a20000             	ldx #0
   748                          @l:
   749  86d7 da                 	phx
   750  86d8 bd3587             	lda fu_ttab+3,x			; added to it
   751  86db 29ff00             	and #$00ff
   752  86de 8504               	sta d1
   753  86e0 bd3387             	lda fu_ttab+1,x			; digits
   754  86e3 29ff00             	and #$00ff
   755  86e6 8508               	sta d2
   756  86e8 bd3287             	lda fu_ttab,x			; the clock field
   757  86eb 29ff00             	and #$00ff
   758  86ee aa                 	tax
   759  86ef bf00fc1b           	lda IO,x
   760  86f3 a408               	ldy d2
   761  86f5 c00200             	cpy #2
   762  86f8 d003               	bne @w
   763  86fa 29ff00             	and #$00ff			; 2 digits: a byte
   764                          @w:
   765  86fd 18                 	clc
   766  86fe 6504               	adc d1
   767  8700 8504               	sta d1
   768  8702 208586             	jsr tdec
   769  8705 fa                 	plx
   770  8706 bd3487             	lda fu_ttab+2,x			; what follows it
   771  8709 29ff00             	and #$00ff
   772  870c f009               	beq @e
   773  870e 20b886             	jsr fu_put1
   774  8711 e8                 	inx
   775  8712 e8                 	inx
   776  8713 e8                 	inx
   777  8714 e8                 	inx
   778  8715 80c0               	bra @l
   779                          @e:
   780  8717 18a5386900018520...	+LEAD D_NUMBUF,a0
   781  8726 38                 	sec
   782  8727 a524               	lda a1
   783  8729 e520               	sbc a0
   784  872b 8500               	sta d0
   785  872d 6402               	stz d0+2
   786  872f 4c9c8b             	jmp copystr
   787                          
   788                          fu_ttab:				; clock field, digits, what follows, added to it
   789  8732 af042d00           	!byte IO_CLOCK_YEAR-IO, 4, '-', 0
   790  8736 ad022d01           	!byte IO_CLOCK_MONTH-IO, 2, '-', 1
   791  873a ae025400           	!byte IO_CLOCK_DOM-IO, 2, 'T', 0
   792  873e aa023a00           	!byte IO_CLOCK_HOUR-IO, 2, ':', 0
   793  8742 ab023a00           	!byte IO_CLOCK_MINUTE-IO, 2, ':', 0
   794  8746 ac022e00           	!byte IO_CLOCK_SECOND-IO, 2, '.', 0
   795  874a a8030000           	!byte IO_CLOCK_MS-IO, 3, 0, 0
   796                          
   797                          ; RNDBYTE or RNDBYTE(): a random byte, 0-255
   798                          fn_rndbyte:
   799  874e a92800             	lda #'('
   800  8751 209781             	jsr fu_take
   801  8754 d008               	bne @g
   802  8756 a92900850020c70f   	+EXPECT ')'
   803                          @g:
   804  875e e220               	+A8
   805  8760 8f21fc1b           	sta IO_RANDBYTE
   806  8764 af21fc1b           	lda IO_RANDBYTE
   807  8768 c220               	+A16
   808  876a 4cc381             	jmp fu_setb
   809                          
   810                          ; IRND(limit): a random integer from 0 to limit-1 (limit 1 or more, up to 64 bits)
   811                          fn_irnd:
   812  876d 20a380             	jsr pnum
   813  8770 205f81             	jsr fu_vaint
   814  8773 a502               	lda d0+2
   815  8775 3038               	bmi @fc
   816  8777 0500               	ora d0
   817  8779 0504               	ora d1
   818  877b 0506               	ora d1+2
   819  877d f030               	beq @fc
   820  877f a5008508a502850a   	+MOV32 d0,d2			; the limit
   821  8787 a504850ca506850e   	+MOV32 d1,d3
   822  878f 202283             	jsr fu_rnd8			; 64 random bits, top bit cleared (so it's positive)
   823  8792 a502               	lda d0+2
   824  8794 29ff7f             	and #$7fff
   825  8797 8502               	sta d0+2
   826  8799 20eb76             	jsr divs64			; the remainder
   827  879c a5088500a50a8502   	+MOV32 d2,d0
   828  87a4 a50c8504a50e8506   	+MOV32 d3,d1
   829  87ac 4cc480             	jmp setint
   830                          @fc:
   831  87af 4c4781             	jmp fcerr
   832                          
   833                          ; ROOT(x, n): the nth root of x (an odd root of a negative number is negative)
   834                          fn_root:
   835  87b2 a92800850020c70f   	+EXPECT '('
   836  87ba 200b80             	jsr evalnum
   837  87bd 204d81             	jsr fu_vaflt
   838  87c0 a08e00b738488888...	+PUSHVA
   839  87cd a92c00850020c70f   	+EXPECT ','
   840  87d5 200b80             	jsr evalnum
   841  87d8 a92900850020c70f   	+EXPECT ')'
   842  87e0 a09000689738c8c8...	+POPVB				; VB = x, VA = n
   843  87ed 204d81             	jsr fu_vaflt
   844                          	; VC = 1/n
   845  87f0 a08400             	ldy #D_VA+4
   846  87f3 200081             	jsr fu_yarg
   847  87f6 a96000             	lda #XA
   848  87f9 a25300             	ldx #FP_CLASS-IO
   849  87fc 201e81             	jsr fu_fp
   850  87ff 4a                 	lsr
   851  8800 9003               	bcc +
   852  8802 4c4781             	jmp fcerr
   853                          +
   854  8805 a92100             	lda #X+1
   855  8808 a24000             	ldx #FP_INIT-IO
   856  880b 201e81             	jsr fu_fp
   857  880e a92000             	lda #X
   858  8811 a24300             	ldx #FP_DIV-IO
   859  8814 201e81             	jsr fu_fp
   860  8817 a0a400             	ldy #D_VC+4
   861  881a 200581             	jsr fu_accy
   862  881d 641c               	stz d7				; negate the result?
   863  881f a09400             	ldy #D_VB+4
   864  8822 20e980             	jsr fu_yacc
   865  8825 201881             	jsr fu_class
   866  8828 290200             	and #2
   867  882b f049               	beq @pos
   868                          	; x < 0: n has to be an odd integer. FACC = n, FARG = n rounded
   869  882d a08400             	ldy #D_VA+4
   870  8830 20e980             	jsr fu_yacc
   871  8833 a92700             	lda #X+7
   872  8836 a25200             	ldx #FP_FUNC-IO
   873  8839 201e81             	jsr fu_fp
   874  883c a20800             	ldx #8
   875  883f bfe0fc1b           -	lda FPACC,x
   876  8843 9ff0fc1b           	sta FPARG,x
   877  8847 ca                 	dex
   878  8848 ca                 	dex
   879  8849 10f4               	bpl -
   880  884b a08400             	ldy #D_VA+4
   881  884e 20e980             	jsr fu_yacc
   882  8851 a92000             	lda #X
   883  8854 a24f00             	ldx #FP_CMP-IO
   884  8857 201e81             	jsr fu_fp
   885  885a 4a                 	lsr
   886  885b 9035               	bcc @fc				; not an integer
   887  885d 205f81             	jsr fu_vaint
   888  8860 a504               	lda d1
   889  8862 4a                 	lsr
   890  8863 902d               	bcc @fc				; even
   891  8865 a09400             	ldy #D_VB+4
   892  8868 20e980             	jsr fu_yacc
   893  886b a92200             	lda #X+2			; |x|
   894  886e a25200             	ldx #FP_FUNC-IO
   895  8871 201e81             	jsr fu_fp
   896  8874 e61c               	inc d7
   897                          @pos:
   898  8876 a0a400             	ldy #D_VC+4
   899  8879 200081             	jsr fu_yarg
   900  887c a92000             	lda #X
   901  887f a24e00             	ldx #FP_POW-IO
   902  8882 201e81             	jsr fu_fp
   903  8885 a51c               	lda d7
   904  8887 d003               	bne +
   905  8889 4c1083             	jmp fresult
   906  888c a92300             +	lda #X+3			; negate
   907  888f 4c0a83             	jmp fu_fpfunc
   908                          @fc:
   909  8892 4c4781             	jmp fcerr
   910                          
   911                          fn_peek:
   912  8895 a92800850020c70f   	+EXPECT '('
   913  889d 204280             	jsr evaladdr
   914  88a0 a92900850020c70f   	+EXPECT ')'
   915  88a8 a704               	lda [d1]
   916  88aa 4cc381             	jmp fu_setb
   917                          
   918                          fn_fre:
   919  88ad 20b688             	jsr pnum0
   920  88b0 202a04             	jsr fre
   921  88b3 4cc480             	jmp setint
   922                          
   923                          ; ( anything ), ignored
   924                          pnum0:
   925  88b6 a92800850020c70f   	+EXPECT '('
   926  88be 20f73b             	jsr eval
   927  88c1 a92900850020c70f   	+EXPECT ')'
   928  88c9 60                 	rts
   929                          
   930                          fn_pos:
   931  88ca 20b688             	jsr pnum0
   932  88cd af14fc1b           	lda IO_CON_CURSORH		; 0 = the first column, like LOCATE
   933  88d1 4cc381             	jmp fu_setb
   934                          
   935                          fn_lomem:
   936  88d4 a5388504a53a8506   	+MOV32 a6,d1
   937  88dc 4cca81             	jmp fu_setd1
   938                          fn_himem:
   939  88df a00800b7388504c8...	+LDD32 D_HIMEM,d1
   940  88ec 4cca81             	jmp fu_setd1
   941                          
   942                          ; ---------------------------------------------------------------- CALL
   943                          
   944                          ; CALL address [, A [, X [, Y]]]    (a statement)
   945                          ; CALL(address [, A ...])           (a function: X:A when it returns, X the high word)
   946                          ; JSL to the address in native mode, A/X/Y 16 bits, D = 0, DB = its bank. It returns with RTL
   947                          docall:
   948  88ef a90000             	lda #0
   949  88f2 800b               	bra callcore
   950                          fn_call:
   951  88f4 a92800850020c70f   	+EXPECT '('
   952  88fc a90100             	lda #1
   953                          callcore:
   954  88ff 48                 	pha				; the form
   955  8900 204280             	jsr evaladdr
   956  8903 d406d404           	+PUSH32 d1			; the address
   957  8907 f40000             	pea 0				; the count (in bytes)
   958  890a f40000             	pea 0				; Y
   959  890d f40000             	pea 0				; X
   960  8910 f40000             	pea 0				; A: the frame is S+1: A, X, Y, count, address, form
   961                          @l:
   962  8913 a92c00             	lda #','
   963  8916 209781             	jsr fu_take
   964  8919 d020               	bne @e
   965  891b 202d80             	jsr evalint
   966  891e a307               	lda 7,s
   967  8920 c90600             	cmp #6
   968  8923 9003               	bcc +
   969  8925 4c4781             	jmp fcerr			; more than three
   970  8928 3b                 +	tsc
   971  8929 18                 	clc
   972  892a 6307               	adc 7,s
   973  892c aa                 	tax
   974  892d a504               	lda d1
   975  892f 9f010000           	sta+3 1,x			; bank 0: the frame
   976  8933 a307               	lda 7,s
   977  8935 1a                 	inc
   978  8936 1a                 	inc
   979  8937 8307               	sta 7,s
   980  8939 80d8               	bra @l
   981                          @e:
   982  893b a30d               	lda 13,s
   983  893d f008               	beq @go
   984  893f a92900850020c70f   	+EXPECT ')'
   985                          @go:
   986  8947 d436d434           	+PUSH32 a5			; (the frame is now at S+9)
   987  894b d43ad438           	+PUSH32 a6
   988  894f 4b                 	phk				; the return address (S+12)
   989  8950 f47289             	pea @ret-1
   990  8953 e220               	+A8
   991  8955 a316               	lda 22,s			; the bank of the routine, for the RTL (S+13)
   992  8957 48                 	pha
   993  8958 c220               	+A16
   994  895a a315               	lda 21,s			; the address - 1 (S+15)
   995  895c 3a                 	dec
   996  895d 48                 	pha
   997  895e e220               	+A8
   998  8960 a319               	lda 25,s			; DB = the routine's bank
   999  8962 48                 	pha
  1000  8963 ab                 	plb
  1001  8964 c220               	+A16
  1002  8966 a90000             	lda #0
  1003  8969 5b                 	tcd
  1004  896a a313               	lda 19,s			; Y
  1005  896c a8                 	tay
  1006  896d a311               	lda 17,s			; X
  1007  896f aa                 	tax
  1008  8970 a30f               	lda 15,s			; A
  1009  8972 6b                 	rtl				; "JSL" to the routine
  1010                          @ret:
  1011  8973 c238               	rep #$38			; back: 16 bits, binary
  1012  8975 4b                 	phk
  1013  8976 ab                 	plb
  1014  8977 48                 	pha
  1015  8978 a90002             	lda #BDP
  1016  897b 5b                 	tcd
  1017  897c 68                 	pla
  1018  897d 8504               	sta d1
  1019  897f 8606               	stx d1+2
  1020  8981 68853868853a       	+POP32 a6
  1021  8987 688534688536       	+POP32 a5
  1022  898d 3b                 	tsc
  1023  898e 18                 	clc
  1024  898f 690e00             	adc #14
  1025  8992 1b                 	tcs
  1026  8993 4cb381             	jmp fu_set32s
  1027                          
  1028                          ; ---------------------------------------------------------------- string functions
  1029                          
  1030                          fn_len:
  1031  8996 20b080             	jsr pstrarg
  1032  8999 a08800b7388504c8...	+LDD32 D_VA+8,d1
  1033  89a6 4cca81             	jmp fu_setd1
  1034                          
  1035                          fn_asc:
  1036  89a9 20b080             	jsr pstrarg
  1037  89ac a08800b738c8c817...	+TSTD32 D_VA+8
  1038  89b5 d003               	bne +
  1039  89b7 4c4781             	jmp fcerr
  1040  89ba 207181             +	jsr fu_vastr
  1041  89bd a720               	lda [a0]
  1042  89bf 4cc381             	jmp fu_setb
  1043                          
  1044                          ; VAL(string): the number at the start of it (0 if none)
  1045                          fn_val:
  1046  89c2 20b080             	jsr pstrarg
  1047  89c5 207181             	jsr fu_vastr
  1048  89c8 4cb77a             	jmp strnum
  1049                          
  1050                          fn_chr:
  1051  89cb 20a380             	jsr pnum
  1052  89ce 205f81             	jsr fu_vaint
  1053  89d1 203781             	jsr fu_u8
  1054  89d4 a504               	lda d1
  1055  89d6 8508               	sta d2
  1056  89d8 a90100             	lda #1
  1057  89db 4cf68d             	jmp fu_fill
  1058                          
  1059                          fn_str:
  1060  89de 20a380             	jsr pnum
  1061  89e1 200f78             	jsr numtext
  1062  89e4 6408               	stz d2				; add a space?
  1063  89e6 a720               	lda [a0]
  1064  89e8 29ff00             	and #$00ff
  1065  89eb c92d00             	cmp #'-'
  1066  89ee f002               	beq +
  1067  89f0 e608               	inc d2
  1068  89f2 a00000             +	ldy #0
  1069  89f5 b720               -	lda [a0],y
  1070  89f7 29ff00             	and #$00ff
  1071  89fa f003               	beq +
  1072  89fc c8                 	iny
  1073  89fd 80f6               	bra -
  1074  89ff 98                 +	tya				; (the digits are copied without the 68000's extra zero)
  1075  8a00 18                 	clc
  1076  8a01 6508               	adc d2
  1077  8a03 8500               	sta d0
  1078  8a05 6402               	stz d0+2
  1079  8a07 a5208528a522852a   	+MOV32 a0,a2
  1080  8a0f 20ff7b             	jsr mkstr
  1081  8a12 a5208524a5228526   	+MOV32 a0,a1
  1082  8a1a a508               	lda d2
  1083  8a1c f00e               	beq +
  1084  8a1e a92000             	lda #' '
  1085  8a21 20b886             	jsr fu_put1
  1086  8a24 a500d002c602c600   	+DEC32 d0
  1087  8a2c a5288520a52a8522   +	+MOV32 a2,a0
  1088  8a34 4cb97b             	jmp copyb
  1089                          
  1090                          ; ( string , n ) -> VA = the string, D1 = n (0-65535)
  1091                          strn:
  1092  8a37 a92800850020c70f   	+EXPECT '('
  1093  8a3f 201c80             	jsr evalstr
  1094  8a42 a08e00b738488888...	+PUSHVA
  1095  8a4f a92c00850020c70f   	+EXPECT ','
  1096  8a57 202d80             	jsr evalint
  1097  8a5a 203e81             	jsr fu_u16
  1098  8a5d d404               	pei (d1)
  1099  8a5f a92900850020c70f   	+EXPECT ')'
  1100  8a67 fa                 	plx
  1101  8a68 a08000             	ldy #D_VA			; the string back into VA (the 68000 also leaves it in VB)
  1102  8a6b 68                 -	pla
  1103  8a6c 9738               	sta [a6],y
  1104  8a6e c8                 	iny
  1105  8a6f c8                 	iny
  1106  8a70 c09000             	cpy #D_VA+16
  1107  8a73 d0f6               	bne -
  1108  8a75 8604               	stx d1
  1109  8a77 6406               	stz d1+2
  1110  8a79 60                 	rts
  1111                          
  1112                          fn_left:
  1113  8a7a 20378a             	jsr strn
  1114  8a7d a08800             	ldy #D_VA+8
  1115  8a80 a504               	lda d1
  1116  8a82 d738               	cmp [a6],y
  1117  8a84 b002               	bcs +
  1118  8a86 9738               	sta [a6],y
  1119  8a88 60                 +	rts
  1120                          
  1121                          fn_right:
  1122  8a89 20378a             	jsr strn
  1123  8a8c a08800             	ldy #D_VA+8
  1124  8a8f a504               	lda d1
  1125  8a91 d738               	cmp [a6],y
  1126  8a93 b00d               	bcs +
  1127  8a95 b738               	lda [a6],y
  1128  8a97 38                 	sec
  1129  8a98 e504               	sbc d1
  1130  8a9a 48                 	pha
  1131  8a9b a504               	lda d1
  1132  8a9d 9738               	sta [a6],y
  1133  8a9f 68                 	pla
  1134  8aa0 8001               	bra fu_vaadd
  1135  8aa2 60                 +	rts
  1136                          
  1137                          ; D_VA+4 (the string pointer) + A
  1138                          fu_vaadd:
  1139  8aa3 18                 	clc
  1140  8aa4 a08400             	ldy #D_VA+4
  1141  8aa7 7738               	adc [a6],y
  1142  8aa9 9738               	sta [a6],y
  1143  8aab c8                 	iny
  1144  8aac c8                 	iny
  1145  8aad b738               	lda [a6],y
  1146  8aaf 690000             	adc #0
  1147  8ab2 9738               	sta [a6],y
  1148  8ab4 60                 	rts
  1149                          
  1150                          ; MID$(string, start [, length])
  1151                          fn_mid:
  1152  8ab5 a92800850020c70f   	+EXPECT '('
  1153  8abd 201c80             	jsr evalstr
  1154  8ac0 a08e00b738488888...	+PUSHVA
  1155  8acd a92c00850020c70f   	+EXPECT ','
  1156  8ad5 202d80             	jsr evalint
  1157  8ad8 203e81             	jsr fu_u16
  1158  8adb a504               	lda d1
  1159  8add d003               	bne +
  1160  8adf 4c4781             	jmp fcerr
  1161  8ae2 d404               +	pei (d1)			; start
  1162  8ae4 a9ffff             	lda #65535			; the length if none is given
  1163  8ae7 8504               	sta d1
  1164  8ae9 a92c00             	lda #','
  1165  8aec 209781             	jsr fu_take
  1166  8aef d006               	bne @nl
  1167  8af1 202d80             	jsr evalint
  1168  8af4 203e81             	jsr fu_u16
  1169                          @nl:
  1170  8af7 d404               	pei (d1)
  1171  8af9 a92900850020c70f   	+EXPECT ')'
  1172  8b01 68                 	pla
  1173  8b02 8514               	sta d5				; length
  1174  8b04 68                 	pla
  1175  8b05 8518               	sta d6				; start
  1176  8b07 a08000             	ldy #D_VA
  1177  8b0a 68                 -	pla
  1178  8b0b 9738               	sta [a6],y
  1179  8b0d c8                 	iny
  1180  8b0e c8                 	iny
  1181  8b0f c09000             	cpy #D_VA+16
  1182  8b12 d0f6               	bne -
  1183  8b14 a08800             	ldy #D_VA+8
  1184  8b17 a518               	lda d6
  1185  8b19 3a                 	dec
  1186  8b1a d738               	cmp [a6],y
  1187  8b1c 9006               	bcc @in
  1188  8b1e a90000             	lda #0				; past the end
  1189  8b21 9738               	sta [a6],y
  1190  8b23 60                 	rts
  1191                          @in:
  1192  8b24 8504               	sta d1
  1193  8b26 20a38a             	jsr fu_vaadd
  1194  8b29 a08800             	ldy #D_VA+8
  1195  8b2c b738               	lda [a6],y
  1196  8b2e 38                 	sec
  1197  8b2f e504               	sbc d1				; what's left
  1198  8b31 c514               	cmp d5
  1199  8b33 9002               	bcc +
  1200  8b35 a514               	lda d5
  1201  8b37 9738               +	sta [a6],y
  1202  8b39 60                 	rts
  1203                          
  1204                          ; D0:D1 as hex digits (at least D2.W of them) -> A0 text, D0 length
  1205                          hextext:
  1206  8b3a a02801             	ldy #D_NUMBUF+40
  1207  8b3d a90000             	lda #0
  1208  8b40 e220               	+A8
  1209  8b42 9738               	sta [a6],y
  1210  8b44 c220               	+A16
  1211  8b46 640c               	stz d3				; digits
  1212                          @l:
  1213  8b48 88                 	dey
  1214  8b49 a504               	lda d1
  1215  8b4b 290f00             	and #15
  1216  8b4e aa                 	tax
  1217  8b4f bd8c8b             	lda fu_hexdig,x
  1218  8b52 e220               	+A8
  1219  8b54 9738               	sta [a6],y
  1220  8b56 c220               	+A16
  1221  8b58 e60c               	inc d3
  1222  8b5a a20400             	ldx #4
  1223  8b5d 4602               -	lsr d0+2
  1224  8b5f 6600               	ror d0
  1225  8b61 6606               	ror d1+2
  1226  8b63 6604               	ror d1
  1227  8b65 ca                 	dex
  1228  8b66 d0f5               	bne -
  1229  8b68 a50c               	lda d3
  1230  8b6a c508               	cmp d2
  1231  8b6c 90da               	bcc @l
  1232  8b6e a500               	lda d0
  1233  8b70 0502               	ora d0+2
  1234  8b72 0504               	ora d1
  1235  8b74 0506               	ora d1+2
  1236  8b76 d0d0               	bne @l
  1237  8b78 98                 	tya
  1238  8b79 18                 	clc
  1239  8b7a 6538               	adc a6
  1240  8b7c 8520               	sta a0
  1241  8b7e a53a               	lda a6+2
  1242  8b80 690000             	adc #0
  1243  8b83 8522               	sta a0+2
  1244  8b85 a50c               	lda d3
  1245  8b87 8500               	sta d0
  1246  8b89 6402               	stz d0+2
  1247  8b8b 60                 	rts
  1248                          fu_hexdig:
  1249  8b8c 3031323334353637...	!tx "0123456789ABCDEF"
  1250                          
  1251                          ; VA = a temporary copy of D0 bytes at A0
  1252                          copystr:
  1253  8b9c a5208528a522852a   	+MOV32 a0,a2
  1254  8ba4 20ff7b             	jsr mkstr
  1255  8ba7 a5208524a5228526   	+MOV32 a0,a1
  1256  8baf a5288520a52a8522   	+MOV32 a2,a0
  1257  8bb7 4cb97b             	jmp copyb
  1258                          
  1259                          ; HEX$(n): hex digits without leading zeros. A negative number is shown as its 64 bit
  1260                          ; two's complement (HEX$(-1) = "FFFFFFFFFFFFFFFF")
  1261                          fn_hex:
  1262  8bba 20a380             	jsr pnum
  1263  8bbd 205f81             	jsr fu_vaint
  1264  8bc0 a90100             	lda #1
  1265  8bc3 8508               	sta d2
  1266  8bc5 203a8b             	jsr hextext
  1267  8bc8 80d2               	bra copystr
  1268                          
  1269                          ; DEC(hex string): its value. A $, 0x or &H in front or an h after are allowed. Anything
  1270                          ; else that isn't hex gives 0
  1271                          fn_dec:
  1272  8bca 20b080             	jsr pstrarg
  1273  8bcd 207181             	jsr fu_vastr
  1274  8bd0 a500               	lda d0				; (a string is 65535 bytes at most)
  1275  8bd2 c93f00             	cmp #63
  1276  8bd5 9003               	bcc +
  1277  8bd7 a93f00             	lda #63
  1278  8bda 8540               +	sta t0
  1279  8bdc 18a5386940018524...	+LEAD D_SCRATCH,a1
  1280  8beb a00000             	ldy #0
  1281  8bee e220               	+A8
  1282  8bf0 c440               -	cpy t0
  1283  8bf2 f007               	beq +
  1284  8bf4 b720               	lda [a0],y
  1285  8bf6 9724               	sta [a1],y
  1286  8bf8 c8                 	iny
  1287  8bf9 80f5               	bra -
  1288  8bfb a900               +	lda #0
  1289  8bfd 9724               	sta [a1],y
  1290  8bff c220               	+A16
  1291  8c01 a5248520a5268522   	+MOV32 a1,a0
  1292  8c09 20b610             	jsr peeka0
  1293  8c0c a500               	lda d0
  1294  8c0e 29ff00             	and #$00ff
  1295  8c11 c92400             	cmp #'$'
  1296  8c14 f02c               	beq @p1
  1297  8c16 c92600             	cmp #'&'
  1298  8c19 f014               	beq @amp
  1299  8c1b c93000             	cmp #'0'
  1300  8c1e d028               	bne @num
  1301  8c20 20888c             	jsr fu_dec1
  1302  8c23 c97800             	cmp #'x'
  1303  8c26 f014               	beq @p2
  1304  8c28 c95800             	cmp #'X'
  1305  8c2b f00f               	beq @p2
  1306  8c2d 8019               	bra @num
  1307                          @amp:
  1308  8c2f 20888c             	jsr fu_dec1
  1309  8c32 c94800             	cmp #'H'
  1310  8c35 f005               	beq @p2
  1311  8c37 c96800             	cmp #'h'
  1312  8c3a d049               	bne @zero
  1313                          @p2:
  1314  8c3c e620d002e622       	+INC32 a0
  1315                          @p1:
  1316  8c42 e620d002e622       	+INC32 a0
  1317                          @num:
  1318  8c48 20bf78             	jsr hexnum
  1319  8c4b a508               	lda d2
  1320  8c4d f036               	beq @zero
  1321  8c4f a720               	lda [a0]
  1322  8c51 29ff00             	and #$00ff
  1323  8c54 c96800             	cmp #'h'
  1324  8c57 f005               	beq @h
  1325  8c59 c94800             	cmp #'H'
  1326  8c5c d006               	bne @e
  1327                          @h:
  1328  8c5e e620d002e622       	+INC32 a0
  1329                          @e:
  1330  8c64 d402d400           	+PUSH32 d0
  1331  8c68 d406d404           	+PUSH32 d1
  1332  8c6c 20b610             	jsr peeka0
  1333  8c6f 688504688506       	+POP32 d1
  1334  8c75 688500688502       	+POP32 d0
  1335  8c7b a720               	lda [a0]
  1336  8c7d 29ff00             	and #$00ff
  1337  8c80 d003               	bne @zero
  1338  8c82 4cc480             	jmp setint
  1339                          @zero:
  1340  8c85 4cbe81             	jmp fu_zero
  1341                          ; A = the byte at 1(A0)
  1342                          fu_dec1:
  1343  8c88 a00100             	ldy #1
  1344  8c8b b720               	lda [a0],y
  1345  8c8d 29ff00             	and #$00ff
  1346  8c90 60                 	rts
  1347                          
  1348                          ; INSTR([start,] string, find): where find is in string (1 = the first character), or 0
  1349                          fn_instr:
  1350  8c91 a92800850020c70f   	+EXPECT '('
  1351  8c99 f40000             	pea 0
  1352  8c9c f40100             	pea 1				; start
  1353  8c9f 20f73b             	jsr eval
  1354  8ca2 a08000b738         	+LDD D_VA
  1355  8ca7 c90300             	cmp #T_STR
  1356  8caa f026               	beq @s
  1357  8cac 205f81             	jsr fu_vaint
  1358  8caf a500               	lda d0
  1359  8cb1 0502               	ora d0+2
  1360  8cb3 f003               	beq +
  1361  8cb5 4c4781             	jmp fcerr
  1362                          +
  1363  8cb8 a504               	lda d1
  1364  8cba 0506               	ora d1+2
  1365  8cbc d003               	bne +
  1366  8cbe 4c4781             	jmp fcerr
  1367                          +
  1368  8cc1 68                 	pla
  1369  8cc2 68                 	pla
  1370  8cc3 d406d404           	+PUSH32 d1
  1371  8cc7 a92c00850020c70f   	+EXPECT ','
  1372  8ccf 201c80             	jsr evalstr
  1373                          @s:
  1374  8cd2 a08e00b738488888...	+PUSHVA
  1375  8cdf a92c00850020c70f   	+EXPECT ','
  1376  8ce7 201c80             	jsr evalstr
  1377  8cea a92900850020c70f   	+EXPECT ')'
  1378  8cf2 a09000689738c8c8...	+POPVB
  1379  8cff 688514688516       	+POP32 d5			; start
  1380  8d05 a09400b7388520c8...	+LDD32 D_VB+4,a0		; string
  1381  8d12 a09800b7388500c8...	+LDD32 D_VB+8,d0
  1382  8d1f a08400b7388524c8...	+LDD32 D_VA+4,a1		; find
  1383  8d2c a08800b7388504c8...	+LDD32 D_VA+8,d1
  1384  8d39 38                 	sec				; last place it could start (0 based)
  1385  8d3a a500               	lda d0
  1386  8d3c e504               	sbc d1
  1387  8d3e 8508               	sta d2
  1388  8d40 a502               	lda d0+2
  1389  8d42 e506               	sbc d1+2
  1390  8d44 850a               	sta d2+2
  1391  8d46 9056               	bcc @no
  1392  8d48 a514850ca516850e   	+MOV32 d5,d3
  1393  8d50 a50cd002c60ec60c   	+DEC32 d3			; place (0 based)
  1394                          @l:
  1395  8d58 a50ac50ed004a508...	+CMP32 d3,d2
  1396  8d62 903a               	bcc @no
  1397  8d64 18                 	clc
  1398  8d65 a520               	lda a0
  1399  8d67 650c               	adc d3
  1400  8d69 8528               	sta a2
  1401  8d6b a522               	lda a0+2
  1402  8d6d 650e               	adc d3+2
  1403  8d6f 852a               	sta a2+2
  1404  8d71 a00000             	ldy #0
  1405                          @c:
  1406  8d74 c404               	cpy d1
  1407  8d76 f00d               	beq @yes
  1408  8d78 e220               	+A8
  1409  8d7a b728               	lda [a2],y
  1410  8d7c d724               	cmp [a1],y
  1411  8d7e c220               	+A16
  1412  8d80 d014               	bne @n
  1413  8d82 c8                 	iny
  1414  8d83 80ef               	bra @c
  1415                          @yes:
  1416  8d85 a50c8504a50e8506   	+MOV32 d3,d1
  1417  8d8d e604d002e606       	+INC32 d1
  1418  8d93 4cca81             	jmp fu_setd1
  1419                          @n:
  1420  8d96 e60cd002e60e       	+INC32 d3
  1421  8d9c 80ba               	bra @l
  1422                          @no:
  1423  8d9e 4cbe81             	jmp fu_zero
  1424                          @fc:
  1425  8da1 4c4781             	jmp fcerr
  1426                          
  1427                          ; STRING$(n, character code or string)
  1428                          fn_string:
  1429  8da4 a92800850020c70f   	+EXPECT '('
  1430  8dac 202d80             	jsr evalint
  1431  8daf 203e81             	jsr fu_u16
  1432  8db2 d404               	pei (d1)
  1433  8db4 a92c00850020c70f   	+EXPECT ','
  1434  8dbc 20f73b             	jsr eval
  1435  8dbf a92900850020c70f   	+EXPECT ')'
  1436  8dc7 a08000b738         	+LDD D_VA
  1437  8dcc c90300             	cmp #T_STR
  1438  8dcf d01a               	bne @n
  1439  8dd1 a08800b738c8c817...	+TSTD32 D_VA+8
  1440  8dda d003               	bne +
  1441  8ddc 4c4781             	jmp fcerr
  1442  8ddf 207181             +	jsr fu_vastr
  1443  8de2 a720               	lda [a0]
  1444  8de4 29ff00             	and #$00ff
  1445  8de7 8508               	sta d2
  1446  8de9 800a               	bra @m
  1447                          @n:
  1448  8deb 205f81             	jsr fu_vaint
  1449  8dee 203781             	jsr fu_u8
  1450  8df1 a504               	lda d1
  1451  8df3 8508               	sta d2
  1452                          @m:
  1453  8df5 68                 	pla
  1454                          ; VA = A copies of the byte D2
  1455                          fu_fill:
  1456  8df6 8500               	sta d0
  1457  8df8 6402               	stz d0+2
  1458                          ; VA = D0 copies of the byte D2
  1459                          fillstr:
  1460  8dfa 20ff7b             	jsr mkstr
  1461  8dfd a5000502           	+TST32 d0
  1462  8e01 f010               	beq @r
  1463  8e03 a00000             	ldy #0
  1464  8e06 a508               	lda d2
  1465  8e08 e220               	+A8
  1466  8e0a 9720               -	sta [a0],y
  1467  8e0c c8                 	iny
  1468  8e0d c400               	cpy d0
  1469  8e0f d0f9               	bne -
  1470  8e11 c220               	+A16
  1471                          @r:
  1472  8e13 60                 	rts
  1473                          
  1474                          fn_space:
  1475  8e14 20a380             	jsr pnum
  1476  8e17 205f81             	jsr fu_vaint
  1477  8e1a 203e81             	jsr fu_u16
  1478  8e1d a92000             	lda #' '
  1479  8e20 8508               	sta d2
  1480  8e22 a504               	lda d1
  1481  8e24 80d0               	bra fu_fill
  1482                          
  1483                          ; (casestr: D5 = 'a' to make capitals, 'A' for small letters)
  1484                          fn_ucase:
  1485  8e26 a96100             	lda #'a'
  1486  8e29 8003               	bra casestr
  1487                          fn_lcase:
  1488  8e2b a94100             	lda #'A'
  1489                          casestr:
  1490  8e2e 48                 	pha
  1491  8e2f 20b080             	jsr pstrarg
  1492  8e32 68                 	pla
  1493  8e33 8514               	sta d5
  1494  8e35 207181             	jsr fu_vastr
  1495  8e38 a5208528a522852a   	+MOV32 a0,a2
  1496  8e40 20ff7b             	jsr mkstr
  1497  8e43 a5000502           	+TST32 d0
  1498  8e47 f020               	beq @r
  1499  8e49 a00000             	ldy #0
  1500                          @l:
  1501  8e4c b728               	lda [a2],y
  1502  8e4e 29ff00             	and #$00ff
  1503  8e51 aa                 	tax
  1504  8e52 38                 	sec
  1505  8e53 e514               	sbc d5
  1506  8e55 c91a00             	cmp #26
  1507  8e58 8a                 	txa
  1508  8e59 b003               	bcs +
  1509  8e5b 492000             	eor #$20
  1510  8e5e e220               +	+A8
  1511  8e60 9720               	sta [a0],y
  1512  8e62 c220               	+A16
  1513  8e64 c8                 	iny
  1514  8e65 c400               	cpy d0
  1515  8e67 d0e3               	bne @l
  1516                          @r:
  1517  8e69 60                 	rts
  1518                          
  1519                          ; INKEY$: the key waiting, or "" if there's none
  1520                          fn_inkey:
  1521  8e6a 64006402           	+CLR32 d0
  1522  8e6e e220               	+A8
  1523  8e70 af00fc1b           	lda IO_KEYQ_SIZE
  1524  8e74 c220               	+A16
  1525  8e76 29ff00             	and #$00ff
  1526  8e79 d003               	bne +
  1527  8e7b 4cff7b             	jmp mkstr
  1528  8e7e af01fc1b           +	lda IO_KEYQ_WAITING
  1529  8e82 29ff00             	and #$00ff
  1530  8e85 8508               	sta d2
  1531  8e87 e220               	+A8
  1532  8e89 8f02fc1b           	sta IO_KEYQ_DEQUEUE
  1533  8e8d c220               	+A16
  1534  8e8f a90100             	lda #1
  1535  8e92 4cf68d             	jmp fu_fill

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
    24  8e95 3294559597952f98...	!word st_open,st_close,st_write,st_kill,st_name,st_prefix,st_catalog,st_filer
    25  8ea5 e1980299           	!word st_mkdir,st_rmdir
    26                          
    27                          ; call the MLI: A = the call number, the table at FT -> D0 = the ProDOS error, Z set if
    28                          ; none (A = it too). Keeps the other pseudo registers
    29                          mli:
    30  8ea9 e220               	+A8
    31  8eab 8ff40f00           	sta+3 FTRAMP+4
    32  8eaf c220               	+A16
    33  8eb1 a92210             	lda #$1022			; JSL $001010
    34  8eb4 8ff00f00           	sta+3 FTRAMP
    35  8eb8 a91000             	lda #(MLI_ENTRY >> 8) & $ffff
    36  8ebb 8ff20f00           	sta+3 FTRAMP+2
    37  8ebf a9000f             	lda #FT & $ffff
    38  8ec2 8ff50f00           	sta+3 FTRAMP+5
    39  8ec6 a9006b             	lda #$6b00 | (FT >> 16)		; the bank, RTL
    40  8ec9 8ff70f00           	sta+3 FTRAMP+7
    41  8ecd 22f00f00           	jsl FTRAMP
    42  8ed1 29ff00             	and #$00ff
    43  8ed4 8500               	sta d0
    44  8ed6 6402               	stz d0+2
    45  8ed8 60                 	rts
    46                          
    47                          ; CLOSE with ref_num 0: every file the MLI has open (a cold start: files left open before
    48                          ; a reset). Keeps all but D0
    49                          mliclose0:
    50  8ed9 a90100             	lda #1				; +0 1, +1 ref_num 0
    51  8edc 8f000f00           	sta+3 FT
    52  8ee0 a9cc00             	lda #$cc
    53  8ee3 80c4               	bra mli
    54                          
    55                          ; store A1 as a 3 byte little endian pointer at FT+X (a parameter table field). Keeps all
    56                          ; but A
    57                          put24:
    58  8ee5 a524               	lda a1
    59  8ee7 9f000f00           	sta+3 FT,x
    60  8eeb a525               	lda a1+1
    61  8eed 9f010f00           	sta+3 FT+1,x
    62  8ef1 60                 	rts
    63                          
    64                          ; the ProDOS error D0.B as a BASIC error (doesn't return; ON ERROR can trap it)
    65                          ferr:
    66  8ef2 a20000             	ldx #0
    67                          @l:
    68  8ef5 bd148f             	lda fi_etab,x
    69  8ef8 29ff00             	and #$00ff
    70  8efb f011               	beq @io
    71  8efd c500               	cmp d0
    72  8eff f004               	beq @f
    73  8f01 e8                 	inx
    74  8f02 e8                 	inx
    75  8f03 80f0               	bra @l
    76                          @f:
    77  8f05 bd158f             	lda fi_etab+1,x
    78  8f08 29ff00             	and #$00ff
    79  8f0b 4ce31c             	jmp error
    80                          @io:
    81  8f0e a924004ce31c       	+ERROR E_IO			; $27, $52 and anything else
    82                          fi_etab:
    83  8f14 4320462150234725...	!byte $43,E_BN,$46,E_FNF,$50,E_AO,$47,E_FE,$48,E_DK,$4c,E_IE,$40,E_NM,$4b,E_NM
    84  8f24 42294929282a452a...	!byte $42,E_TF,$49,E_TF,$28,E_DU,$45,E_DU,$2b,E_PD,$4e,E_PD,$44,E_PN,$4d,E_FC
    85  8f34 00                 	!byte 0
    86                          
    87                          ; Y = A + D3 (the file's byte in one of the D_F... arrays), A = that byte (Z set if 0)
    88                          fi_at:
    89  8f35 18                 	clc
    90  8f36 650c               	adc d3
    91  8f38 a8                 	tay
    92  8f39 b738               	lda [a6],y
    93  8f3b 29ff00             	and #$00ff
    94  8f3e 60                 	rts
    95                          
    96                          ; the byte at D_x+D3 (fi_at's Y) = A
    97                          fi_st:
    98  8f3f e220               	+A8
    99  8f41 9738               	sta [a6],y
   100  8f43 c220               	+A16
   101  8f45 60                 	rts
   102                          
   103                          ; A = the ref_num of file index D3 in the high byte, A in the low (+0 pcount, +1 ref_num)
   104                          fi_pref:
   105  8f46 48                 	pha
   106  8f47 a9e007             	lda #D_FREF
   107  8f4a 20358f             	jsr fi_at
   108  8f4d eb                 	xba
   109  8f4e 0301               	ora 1,s
   110  8f50 7a                 	ply
   111  8f51 60                 	rts
   112                          
   113                          ; a file number D0:D1 (from evalint) -> D3.L = its index (0-7); Bad file number if it isn't
   114                          ; 1-8. Keeps all but D3
   115                          fnum:
   116  8f52 a500               	lda d0
   117  8f54 0502               	ora d0+2
   118  8f56 0506               	ora d1+2
   119  8f58 d00d               	bne fi_bn
   120  8f5a a504               	lda d1
   121  8f5c 3a                 	dec
   122  8f5d c90800             	cmp #8
   123  8f60 b005               	bcs fi_bn
   124  8f62 850c               	sta d3
   125  8f64 640e               	stz d3+2
   126  8f66 60                 	rts
   127                          fi_bn:
   128  8f67 a920004ce31c       	+ERROR E_BN
   129                          
   130                          ; [#]n at A5 -> D3 = the index of file n (not checked for being open)
   131                          fi_hashn:
   132  8f6d 20b60f             	jsr peek
   133  8f70 c92300             	cmp #'#'
   134  8f73 d006               	bne @n
   135  8f75 e634d002e636       	+INC32 a5
   136                          @n:
   137  8f7b 202d80             	jsr evalint
   138  8f7e 80d2               	bra fnum
   139                          
   140                          ; [#]n at A5 -> D3 = the index of file n, which must be open (else Bad file number), and
   141                          ; D2.L = its mode (1 INPUT, 2 OUTPUT)
   142                          fileno:
   143  8f80 206d8f             	jsr fi_hashn
   144                          	; fall into fmode
   145                          
   146                          ; file index D3 -> D2.L = its mode (1 INPUT, 2 OUTPUT); Bad file number if it isn't open.
   147                          ; Keeps all but D2
   148                          fmode:
   149  8f83 a9e007             	lda #D_FREF
   150  8f86 20358f             	jsr fi_at
   151  8f89 f0dc               	beq fi_bn
   152  8f8b a9e807             	lda #D_FMODE
   153  8f8e 20358f             	jsr fi_at
   154  8f91 290300             	and #3
   155  8f94 8508               	sta d2
   156  8f96 640a               	stz d2+2
   157  8f98 60                 	rts
   158                          
   159                          ; the "#n," of PRINT # and WRITE # at A5: D_FOUT = n (a file open for output, else Bad file
   160                          ; number / Bad file mode). No # there: D_FOUT = 0 (the screen)
   161                          pfile:
   162  8f99 a0f807e220a90097...	+CLRDB D_FOUT
   163  8fa4 20b60f             	jsr peek
   164  8fa7 c92300             	cmp #'#'
   165  8faa d023               	bne @r
   166  8fac 20808f             	jsr fileno
   167  8faf a508               	lda d2
   168  8fb1 c90200             	cmp #2
   169  8fb4 d01a               	bne fi_bm
   170  8fb6 a50c               	lda d3
   171  8fb8 1a                 	inc
   172  8fb9 a0f807e2209738c2...	+STDB D_FOUT
   173  8fc2 20a190             	jsr stmtend			; a comma, or nothing (PRINT #1: a new line)
   174  8fc5 f008               	beq @r
   175  8fc7 a92c00850020c70f   	+EXPECT ','
   176                          @r:
   177  8fcf 60                 	rts
   178                          fi_bm:
   179  8fd0 a922004ce31c       	+ERROR E_BM
   180                          
   181                          ; the column the output is at (D_FOUT's file, or the screen's cursor) -> D0.L. Keeps the rest
   182                          outcol:
   183  8fd6 a0f807b73829ff00   	+LDDB D_FOUT
   184  8fde f009               	beq @s
   185  8fe0 18                 	clc
   186  8fe1 69ef07             	adc #D_FCOL-1
   187  8fe4 a8                 	tay
   188  8fe5 b738               	lda [a6],y
   189  8fe7 8004               	bra @r
   190                          @s:
   191  8fe9 af14fc1b           	lda IO_CON_CURSORH
   192                          @r:
   193  8fed 29ff00             	and #$00ff
   194  8ff0 8500               	sta d0
   195  8ff2 6402               	stz d0+2
   196  8ff4 60                 	rts
   197                          
   198                          ; is the word at X (code bank, upper case, zero terminated) next at A5 (after spaces), as a
   199                          ; whole word? If so A5 goes past it and Z is set, else Z is clear. For AS, OUTPUT and
   200                          ; APPEND, which aren't keywords. Keeps D1-D7/A0-A4
   201                          isword:
   202  8ff5 da                 	phx
   203  8ff6 20b60f             	jsr peek
   204  8ff9 fa                 	plx
   205  8ffa a00000             	ldy #0
   206                          @l:
   207  8ffd bd0000             	lda+2 0,x
   208  9000 29ff00             	and #$00ff
   209  9003 f00f               	beq @e
   210  9005 8540               	sta t0
   211  9007 b734               	lda [a5],y
   212  9009 29ff00             	and #$00ff
   213  900c c540               	cmp t0
   214  900e d02b               	bne @no
   215  9010 e8                 	inx
   216  9011 c8                 	iny
   217  9012 80e9               	bra @l
   218                          @e:
   219  9014 b734               	lda [a5],y			; it mustn't go on as a longer name
   220  9016 29ff00             	and #$00ff
   221  9019 201b10             	jsr cr_islab
   222  901c 901d               	bcc @no
   223  901e c92400             	cmp #'$'
   224  9021 f018               	beq @no
   225  9023 c92500             	cmp #'%'
   226  9026 f013               	beq @no
   227  9028 c92600             	cmp #'&'
   228  902b f00e               	beq @no
   229  902d 98                 	tya
   230  902e 18                 	clc
   231  902f 6534               	adc a5
   232  9031 8534               	sta a5
   233  9033 9002               	bcc +
   234  9035 e636               	inc a5+2
   235  9037 a90000             +	lda #0
   236  903a 60                 	rts
   237                          @no:
   238  903b a90100             	lda #1
   239  903e 60                 	rts
   240                          
   241                          w_as:
   242  903f 415300             	!tx "AS",0
   243                          w_output:
   244  9042 4f555450555400     	!tx "OUTPUT",0
   245                          w_append:
   246  9049 415050454e4400     	!tx "APPEND",0
   247                          
   248                          ; a string expression at A5 -> a counted path (up to 64 characters, else Bad file name) at
   249                          ; A1 (65 bytes). Keeps A1
   250                          getpath:
   251  9050 d426d424           	+PUSH32 a1
   252  9054 201c80             	jsr evalstr
   253  9057 688524688526       	+POP32 a1
   254  905d a08800b7388500c8...	+LDD32 D_VA+8, d0
   255  906a a502               	lda d0+2
   256  906c d02d               	bne @nm
   257  906e a500               	lda d0
   258  9070 c94100             	cmp #65
   259  9073 b026               	bcs @nm
   260  9075 a08400b7388520c8...	+LDD32 D_VA+4, a0
   261  9082 a600               	ldx d0
   262  9084 a00000             	ldy #0
   263  9087 e220               	+A8
   264  9089 a500               	lda d0
   265  908b 8724               	sta [a1]
   266  908d 8a                 	txa
   267  908e f008               	beq @r
   268                          @l:
   269  9090 b720               	lda [a0],y
   270  9092 c8                 	iny
   271  9093 9724               	sta [a1],y
   272  9095 ca                 	dex
   273  9096 d0f8               	bne @l
   274                          @r:
   275  9098 c220               	+A16
   276  909a 60                 	rts
   277                          @nm:
   278  909b a928004ce31c       	+ERROR E_NM
   279                          
   280                          ; at the end of a statement (nothing, : or ELSE)? Z set if so. D0 = A = the next character
   281                          stmtend:
   282  90a1 20b60f             	jsr peek
   283  90a4 f008               	beq @r
   284  90a6 c93a00             	cmp #':'
   285  90a9 f003               	beq @r
   286  90ab c9a200             	cmp #TK_ELSE
   287                          @r:
   288  90ae 60                 	rts
   289                          
   290                          ; MLI call A with a 2 parameter table: +1 the ref_num of file index D3, +2 a 3 byte value
   291                          ; D1 -> D1.L = that value after the call (GET_MARK, SET_MARK, GET_EOF, SET_EOF), D0.B = the
   292                          ; ProDOS error, Z set if none. Keeps all but D0-D1
   293                          fcall2:
   294  90af 48                 	pha
   295  90b0 a90200             	lda #2
   296  90b3 20468f             	jsr fi_pref
   297  90b6 8f000f00           	sta+3 FT
   298  90ba a504               	lda d1
   299  90bc 8f020f00           	sta+3 FT+2
   300  90c0 a505               	lda d1+1
   301  90c2 8f030f00           	sta+3 FT+3
   302  90c6 68                 	pla
   303  90c7 20a98e             	jsr mli
   304  90ca af020f00           	lda+3 FT+2
   305  90ce 8504               	sta d1
   306  90d0 af040f00           	lda+3 FT+4
   307  90d4 29ff00             	and #$00ff
   308  90d7 8506               	sta d1+2
   309  90d9 a500               	lda d0
   310  90db 60                 	rts
   311                          
   312                          ; CREATE the path at A1 (counted) with file type D1.B and storage type D2.B ($01 a file, $0D
   313                          ; a directory), access $C3, dated now -> D0.B = the ProDOS error, Z set if none. Keeps all
   314                          ; but D0
   315                          create:
   316  90dc a90700             	lda #7
   317  90df 8f000f00           	sta+3 FT
   318  90e3 a20100             	ldx #1
   319  90e6 20e58e             	jsr put24
   320  90e9 a504               	lda d1
   321  90eb eb                 	xba
   322  90ec 2900ff             	and #$ff00
   323  90ef 09c300             	ora #$c3
   324  90f2 8f040f00           	sta+3 FT+4			; +4 access, +5 file_type
   325  90f6 a90000             	lda #0
   326  90f9 8f060f00           	sta+3 FT+6			; aux_type
   327  90fd 8f0a0f00           	sta+3 FT+10
   328  9101 8f0b0f00           	sta+3 FT+11			; the dates
   329  9105 a508               	lda d2
   330  9107 29ff00             	and #$00ff
   331  910a 8f080f00           	sta+3 FT+8			; storage_type, +9 0
   332  910e a9c000             	lda #$c0
   333  9111 4ca98e             	jmp mli
   334                          
   335                          ; close file index D3 (if it's open) -> D0.B = the ProDOS error, Z set if none. The number
   336                          ; is free afterwards even if the CLOSE failed. Keeps all but D0
   337                          closef:
   338  9114 6400               	stz d0
   339  9116 6402               	stz d0+2
   340  9118 a9e807             	lda #D_FMODE
   341  911b 20358f             	jsr fi_at
   342  911e a90000             	lda #0
   343  9121 203f8f             	jsr fi_st
   344  9124 a9e007             	lda #D_FREF
   345  9127 20358f             	jsr fi_at
   346  912a f016               	beq @r
   347  912c 48                 	pha
   348  912d a90000             	lda #0
   349  9130 203f8f             	jsr fi_st
   350  9133 68                 	pla
   351  9134 eb                 	xba
   352  9135 090100             	ora #1
   353  9138 8f000f00           	sta+3 FT
   354  913c a9cc00             	lda #$cc
   355  913f 20a98e             	jsr mli
   356                          @r:
   357  9142 a500               	lda d0
   358  9144 60                 	rts
   359                          
   360                          ; close every file (RUN, NEW, CLEAR, END, LOMEM, editing the program); errors are ignored.
   361                          ; Keeps all registers
   362                          closeall:
   363  9145 d402d400           	+PUSH32 d0
   364  9149 d40ed40c           	+PUSH32 d3
   365  914d a0f807e220a90097...	+CLRDB D_FOUT
   366  9158 a90700             	lda #7
   367  915b 850c               	sta d3
   368  915d 640e               	stz d3+2
   369                          @l:
   370  915f 201491             	jsr closef
   371  9162 c60c               	dec d3
   372  9164 10f9               	bpl @l
   373  9166 68850c68850e       	+POP32 d3
   374  916c 688500688502       	+POP32 d0
   375  9172 60                 	rts
   376                          
   377                          ; write D2.L bytes at A0 to file index D3 (open for output), counting its column (a CR
   378                          ; makes it 0; it stops at 255). ProDOS errors are BASIC errors. Keeps all but D0
   379                          fwrite:
   380  9173 d40ad408           	+PUSH32 d2
   381  9177 d412d410           	+PUSH32 d4
   382  917b d422d420           	+PUSH32 a0
   383                          @l:
   384  917f a508               	lda d2
   385  9181 050a               	ora d2+2
   386  9183 f07c               	beq @x
   387  9185 a50a               	lda d2+2			; at most 32K at a time
   388  9187 d007               	bne @big
   389  9189 a508               	lda d2
   390  918b c90180             	cmp #$8001
   391  918e 9003               	bcc @c
   392                          @big:
   393  9190 a90080             	lda #$8000
   394                          @c:
   395  9193 8510               	sta d4
   396  9195 8f050f00           	sta+3 FT+5
   397  9199 a90400             	lda #4
   398  919c 20468f             	jsr fi_pref
   399  919f 8f000f00           	sta+3 FT
   400  91a3 a520               	lda a0
   401  91a5 8f020f00           	sta+3 FT+2
   402  91a9 a521               	lda a0+1
   403  91ab 8f030f00           	sta+3 FT+3
   404  91af a9cb00             	lda #$cb
   405  91b2 20a98e             	jsr mli
   406  91b5 f003               	beq @ok
   407  91b7 4cf28e             	jmp ferr
   408                          @ok:
   409  91ba a9f007             	lda #D_FCOL			; the column
   410  91bd 20358f             	jsr fi_at
   411  91c0 5a                 	phy
   412  91c1 8540               	sta t0
   413  91c3 a00000             	ldy #0
   414                          @cl:
   415  91c6 b720               	lda [a0],y
   416  91c8 29ff00             	and #$00ff
   417  91cb c90d00             	cmp #13
   418  91ce d004               	bne @cn
   419  91d0 6440               	stz t0
   420  91d2 8009               	bra @ce
   421                          @cn:
   422  91d4 a540               	lda t0
   423  91d6 c9ff00             	cmp #$ff
   424  91d9 f002               	beq @ce
   425  91db e640               	inc t0
   426                          @ce:
   427  91dd c8                 	iny
   428  91de c410               	cpy d4
   429  91e0 d0e4               	bne @cl
   430  91e2 7a                 	ply
   431  91e3 a540               	lda t0
   432  91e5 203f8f             	jsr fi_st
   433  91e8 18                 	clc
   434  91e9 a520               	lda a0
   435  91eb 6510               	adc d4
   436  91ed 8520               	sta a0
   437  91ef 9002               	bcc +
   438  91f1 e622               	inc a0+2
   439  91f3 38                 +	sec
   440  91f4 a508               	lda d2
   441  91f6 e510               	sbc d4
   442  91f8 8508               	sta d2
   443  91fa b083               	bcs @l
   444  91fc c60a               	dec d2+2
   445  91fe 827eff             	brl @l
   446                          @x:
   447  9201 688520688522       	+POP32 a0
   448  9207 688510688512       	+POP32 d4
   449  920d 68850868850a       	+POP32 d2
   450  9213 60                 	rts
   451                          
   452                          ; go back D0.L bytes in file index D3 (INPUT # read further than it used), and forget the
   453                          ; CR at the end of the last line (D_FMODE bit 7) -> D0.B = the ProDOS error, Z set if none.
   454                          ; Keeps all but D0-D1
   455                          fback:
   456  9214 d402d400           	+PUSH32 d0
   457  9218 a9cf00             	lda #$cf			; GET_MARK
   458  921b 20af90             	jsr fcall2
   459  921e d018               	bne @r
   460  9220 38                 	sec
   461  9221 a504               	lda d1
   462  9223 e301               	sbc 1,s
   463  9225 8504               	sta d1
   464  9227 a506               	lda d1+2
   465  9229 e303               	sbc 3,s
   466  922b 8506               	sta d1+2
   467  922d a9ce00             	lda #$ce			; SET_MARK
   468  9230 20af90             	jsr fcall2
   469  9233 d003               	bne @r
   470  9235 203d92             	jsr fi_nocr
   471                          @r:
   472  9238 68                 	pla
   473  9239 68                 	pla
   474  923a a500               	lda d0
   475  923c 60                 	rts
   476                          
   477                          ; clear D_FMODE bit 7 of file index D3
   478                          fi_nocr:
   479  923d a9e807             	lda #D_FMODE
   480  9240 20358f             	jsr fi_at
   481  9243 297f00             	and #$7f
   482  9246 4c3f8f             	jmp fi_st
   483                          
   484                          ; read the next line of file index D3 (open for INPUT: NEWLINE stops a READ at a CR) into a
   485                          ; temporary string -> A0 = the text (a zero after it), D1.L = its length, D2.L = how many
   486                          ; bytes ended it (1: a CR or a LF; 0: the end of the file). Carry set (D1 = 0) if the file
   487                          ; was already at its end. A LF right after a CR is skipped (D_FMODE bit 7 says the last line
   488                          ; ended with a CR); if a READ went past a LF, the mark goes back to just after it. Lines
   489                          ; can be up to 65535 characters (else String too long). Keeps D3-D7/A1-A4
   490                          ;   D4 the bytes in the buffer, D5 its size, D6 the bytes read, D7 the request, A4 the buffer
   491                          frdline:
   492  9249 d412d410           	+PUSH32 d4
   493  924d d416d414           	+PUSH32 d5
   494  9251 d41ad418           	+PUSH32 d6
   495  9255 d41ed41c           	+PUSH32 d7
   496  9259 d426d424           	+PUSH32 a1
   497  925d d432d430           	+PUSH32 a4
   498  9261 a90001             	lda #256
   499  9264 8514               	sta d5
   500  9266 6416               	stz d5+2
   501  9268 1a                 	inc
   502  9269 8500               	sta d0
   503  926b 6402               	stz d0+2
   504  926d 20797b             	jsr talloc
   505  9270 a5208530a5228532   	+MOV32 a0, a4
   506  9278 6410               	stz d4
   507  927a 6412               	stz d4+2
   508  927c 641a               	stz d6+2
   509  927e 641e               	stz d7+2
   510                          @rd:
   511  9280 a90400             	lda #4
   512  9283 20468f             	jsr fi_pref
   513  9286 8f000f00           	sta+3 FT
   514  928a 18                 	clc
   515  928b a530               	lda a4
   516  928d 6510               	adc d4
   517  928f 8f020f00           	sta+3 FT+2
   518  9293 a532               	lda a4+2
   519  9295 690000             	adc #0
   520  9298 e220               	+A8
   521  929a 8f040f00           	sta+3 FT+4
   522  929e c220               	+A16
   523  92a0 38                 	sec
   524  92a1 a514               	lda d5
   525  92a3 e510               	sbc d4
   526  92a5 851c               	sta d7				; the request
   527  92a7 8f050f00           	sta+3 FT+5
   528  92ab a9ca00             	lda #$ca
   529  92ae 20a98e             	jsr mli
   530  92b1 f01c               	beq @got
   531  92b3 c94c00             	cmp #$4c
   532  92b6 f003               	beq @eof
   533  92b8 4cf28e             	jmp ferr
   534                          @eof:
   535  92bb 6408               	stz d2				; the end of the file
   536  92bd 640a               	stz d2+2
   537  92bf a510               	lda d4
   538  92c1 f003               	beq +
   539  92c3 820c01             	brl @fin
   540  92c6 6404               +	stz d1				; nothing at all
   541  92c8 6406               	stz d1+2
   542  92ca 20f693             	jsr fi_pop
   543  92cd 38                 	sec
   544  92ce 60                 	rts
   545                          @got:
   546  92cf af070f00           	lda+3 FT+7
   547  92d3 8518               	sta d6				; the bytes read
   548  92d5 a9e807             	lda #D_FMODE
   549  92d8 20358f             	jsr fi_at
   550  92db 898000             	bit #$80
   551  92de f037               	beq @nsk
   552  92e0 203d92             	jsr fi_nocr
   553  92e3 a730               	lda [a4]
   554  92e5 29ff00             	and #$00ff
   555  92e8 c90a00             	cmp #10				; the LF of a CR LF: drop it
   556  92eb d02a               	bne @nsk
   557  92ed c618               	dec d6
   558  92ef c61c               	dec d7
   559  92f1 a5308524a5328526   	+MOV32 a4, a1
   560  92f9 a5308520a5328522   	+MOV32 a4, a0
   561  9301 e620d002e622       	+INC32 a0
   562  9307 a518               	lda d6
   563  9309 8500               	sta d0
   564  930b 6402               	stz d0+2
   565  930d 20b97b             	jsr copyb
   566  9310 a518               	lda d6
   567  9312 d003               	bne @nsk
   568  9314 8269ff             	brl @rd
   569                          @nsk:
   570  9317 18                 	clc				; a LF in what was read?
   571  9318 a530               	lda a4
   572  931a 6510               	adc d4
   573  931c 8520               	sta a0
   574  931e a532               	lda a4+2
   575  9320 690000             	adc #0
   576  9323 8522               	sta a0+2
   577  9325 a00000             	ldy #0
   578                          @lf:
   579  9328 c418               	cpy d6
   580  932a b029               	bcs @nolf
   581  932c b720               	lda [a0],y
   582  932e 29ff00             	and #$00ff
   583  9331 c90a00             	cmp #10
   584  9334 f003               	beq @islf
   585  9336 c8                 	iny
   586  9337 80ef               	bra @lf
   587                          @islf:
   588  9339 98                 	tya				; the line ends there
   589  933a 18                 	clc
   590  933b 6510               	adc d4
   591  933d 8510               	sta d4
   592  933f 8440               	sty t0
   593  9341 a518               	lda d6
   594  9343 38                 	sec
   595  9344 e540               	sbc t0
   596  9346 3a                 	dec				; the bytes read after the LF: go back
   597  9347 f02f               	beq @one
   598  9349 8500               	sta d0
   599  934b 6402               	stz d0+2
   600  934d 201492             	jsr fback
   601  9350 f026               	beq @one
   602  9352 4cf28e             	jmp ferr
   603                          @nolf:
   604  9355 a518               	lda d6
   605  9357 f075               	beq @short
   606  9359 a418               	ldy d6
   607  935b 88                 	dey
   608  935c b720               	lda [a0],y
   609  935e 29ff00             	and #$00ff
   610  9361 c90d00             	cmp #13
   611  9364 d01b               	bne @nocr
   612  9366 98                 	tya				; a CR (the NEWLINE stop)
   613  9367 18                 	clc
   614  9368 6510               	adc d4
   615  936a 8510               	sta d4
   616  936c a9e807             	lda #D_FMODE
   617  936f 20358f             	jsr fi_at
   618  9372 098000             	ora #$80
   619  9375 203f8f             	jsr fi_st
   620                          @one:
   621  9378 a90100             	lda #1
   622  937b 8508               	sta d2
   623  937d 640a               	stz d2+2
   624  937f 8051               	bra @fin
   625                          @nocr:
   626  9381 a510               	lda d4
   627  9383 18                 	clc
   628  9384 6518               	adc d6
   629  9386 8510               	sta d4
   630  9388 a518               	lda d6
   631  938a c51c               	cmp d7
   632  938c 9040               	bcc @short			; less than asked for: the end of the file
   633  938e a514               	lda d5				; the buffer is full: twice the size
   634  9390 c9ffff             	cmp #$ffff
   635  9393 b05b               	bcs @ls
   636  9395 0a                 	asl
   637  9396 9003               	bcc +
   638  9398 a9ffff             	lda #$ffff
   639  939b 8514               +	sta d5
   640  939d 8500               	sta d0
   641  939f 6402               	stz d0+2
   642  93a1 e600d002e602       	+INC32 d0
   643  93a7 20797b             	jsr talloc
   644  93aa a5208524a5228526   	+MOV32 a0, a1
   645  93b2 a5308520a5328522   	+MOV32 a4, a0
   646  93ba a5248530a5268532   	+MOV32 a1, a4
   647  93c2 a510               	lda d4
   648  93c4 8500               	sta d0
   649  93c6 6402               	stz d0+2
   650  93c8 20b97b             	jsr copyb
   651  93cb 82b2fe             	brl @rd
   652                          @short:
   653  93ce 6408               	stz d2
   654  93d0 640a               	stz d2+2
   655                          @fin:
   656  93d2 a410               	ldy d4
   657  93d4 a90000             	lda #0
   658  93d7 e220               	+A8
   659  93d9 9730               	sta [a4],y
   660  93db c220               	+A16
   661  93dd a5308520a5328522   	+MOV32 a4, a0
   662  93e5 a510               	lda d4
   663  93e7 8504               	sta d1
   664  93e9 6406               	stz d1+2
   665  93eb 20f693             	jsr fi_pop
   666  93ee 18                 	clc
   667  93ef 60                 	rts
   668                          @ls:
   669  93f0 a90c004ce31c       	+ERROR E_LS
   670                          
   671                          ; frdline's end: pull what it kept (the return address is under them)
   672                          fi_pop:
   673  93f6 fa                 	plx				; (this routine's return address)
   674  93f7 688530688532       	+POP32 a4
   675  93fd 688524688526       	+POP32 a1
   676  9403 68851c68851e       	+POP32 d7
   677  9409 68851868851a       	+POP32 d6
   678  940f 688514688516       	+POP32 d5
   679  9415 688510688512       	+POP32 d4
   680  941b da                 	phx
   681  941c 60                 	rts
   682                          
   683                          ; S -> A1 (bank 0): the space a statement just took on the stack (tsc, sbc, tcs)
   684                          fi_sa1:
   685  941d 3b                 	tsc
   686  941e 1a                 	inc
   687  941f 1a                 	inc
   688  9420 1a                 	inc				; (above this call's return address)
   689  9421 8524               	sta a1
   690  9423 6426               	stz a1+2
   691  9425 60                 	rts
   692                          
   693                          fi_sn:
   694  9426 a900004ce31c       	+ERROR E_SN
   695                          fi_ao:
   696  942c a923004ce31c       	+ERROR E_AO
   697                          
   698                          ; OPEN path$ FOR INPUT|OUTPUT|APPEND AS [#]n
   699                          ;   INPUT: the file must be there. OUTPUT: made if it isn't (TXT), emptied if it is.
   700                          ;   APPEND: made if it isn't, written at its end
   701                          st_open:
   702  9432 3b                 	tsc				; 66 bytes: the path
   703  9433 38                 	sec
   704  9434 e94200             	sbc #66
   705  9437 1b                 	tcs
   706  9438 201d94             	jsr fi_sa1
   707  943b 205090             	jsr getpath
   708  943e a98100850020c70f   	+EXPECT TK_FOR
   709  9446 a90100             	lda #1				; the mode: 1 INPUT, 2 OUTPUT, 3 APPEND
   710  9449 8510               	sta d4
   711  944b 6412               	stz d4+2
   712  944d 20b60f             	jsr peek
   713  9450 c98400             	cmp #TK_INPUT
   714  9453 d008               	bne @o
   715  9455 e634d002e636       	+INC32 a5
   716  945b 8014               	bra @as
   717                          @o:
   718  945d e610               	inc d4
   719  945f a24290             	ldx #w_output
   720  9462 20f58f             	jsr isword
   721  9465 f00a               	beq @as
   722  9467 e610               	inc d4
   723  9469 a24990             	ldx #w_append
   724  946c 20f58f             	jsr isword
   725  946f d0b5               	bne fi_sn
   726                          @as:
   727  9471 a23f90             	ldx #w_as
   728  9474 20f58f             	jsr isword
   729  9477 d0ad               	bne fi_sn
   730  9479 d410               	pei (d4)
   731  947b 206d8f             	jsr fi_hashn
   732  947e 68                 	pla
   733  947f 8510               	sta d4
   734  9481 a9e007             	lda #D_FREF
   735  9484 20358f             	jsr fi_at
   736  9487 d0a3               	bne fi_ao
   737  9489 201d94             	jsr fi_sa1
   738  948c a510               	lda d4
   739  948e c90100             	cmp #1
   740  9491 f017               	beq @open
   741  9493 a90400             	lda #$04			; OUTPUT, APPEND: make it if it isn't there (TXT)
   742  9496 8504               	sta d1
   743  9498 a90100             	lda #$01
   744  949b 8508               	sta d2
   745  949d 20dc90             	jsr create
   746  94a0 f008               	beq @open
   747  94a2 c94700             	cmp #$47			; (it's there already)
   748  94a5 f003               	beq @open
   749  94a7 4cf28e             	jmp ferr
   750                          @open:
   751  94aa a90300             	lda #3
   752  94ad 8f000f00           	sta+3 FT
   753  94b1 a20100             	ldx #1
   754  94b4 20e58e             	jsr put24			; +1 the path
   755  94b7 a90000             	lda #0
   756  94ba 8f030f00           	sta+3 FT+3
   757  94be a50c               	lda d3				; +4 the I/O buffer
   758  94c0 0a                 	asl
   759  94c1 0a                 	asl
   760  94c2 698017             	adc #(MLI_FBUFS >> 8) & $ffff
   761  94c5 8f050f00           	sta+3 FT+5
   762  94c9 a9c800             	lda #$c8
   763  94cc 20a98e             	jsr mli
   764  94cf f003               	beq +
   765  94d1 4cf28e             	jmp ferr
   766  94d4 af070f00           +	lda+3 FT+7			; +7 the ref_num
   767  94d8 29ff00             	and #$00ff
   768  94db 8514               	sta d5
   769  94dd a9e007             	lda #D_FREF
   770  94e0 20358f             	jsr fi_at
   771  94e3 a514               	lda d5
   772  94e5 203f8f             	jsr fi_st
   773  94e8 a9f007             	lda #D_FCOL
   774  94eb 20358f             	jsr fi_at
   775  94ee a90000             	lda #0
   776  94f1 203f8f             	jsr fi_st
   777  94f4 a9e807             	lda #D_FMODE
   778  94f7 20358f             	jsr fi_at
   779  94fa a510               	lda d4
   780  94fc c90100             	cmp #1
   781  94ff f026               	beq @in
   782  9501 a90200             	lda #2
   783  9504 203f8f             	jsr fi_st
   784  9507 6404               	stz d1
   785  9509 6406               	stz d1+2
   786  950b a9d000             	lda #$d0			; OUTPUT: SET_EOF 0
   787  950e a610               	ldx d4
   788  9510 e00200             	cpx #2
   789  9513 f00b               	beq @set
   790  9515 a9d100             	lda #$d1			; APPEND: GET_EOF, then SET_MARK there
   791  9518 20af90             	jsr fcall2
   792  951b d02d               	bne @cerr
   793  951d a9ce00             	lda #$ce
   794                          @set:
   795  9520 20af90             	jsr fcall2
   796  9523 d025               	bne @cerr
   797  9525 801c               	bra @done
   798                          @in:
   799  9527 203f8f             	jsr fi_st			; INPUT: NEWLINE on, at a CR
   800  952a a90300             	lda #3
   801  952d 20468f             	jsr fi_pref
   802  9530 8f000f00           	sta+3 FT
   803  9534 a9ff0d             	lda #$0dff
   804  9537 8f020f00           	sta+3 FT+2
   805  953b a9c900             	lda #$c9
   806  953e 20a98e             	jsr mli
   807  9541 d007               	bne @cerr
   808                          @done:
   809  9543 3b                 	tsc
   810  9544 18                 	clc
   811  9545 694200             	adc #66
   812  9548 1b                 	tcs
   813  9549 60                 	rts
   814                          @cerr:
   815  954a d400               	pei (d0)			; close it again
   816  954c 201491             	jsr closef
   817  954f 68                 	pla
   818  9550 8500               	sta d0
   819  9552 4cf28e             	jmp ferr
   820                          
   821                          ; CLOSE [[#]n [, [#]n ...]]: no numbers, every file. Closing a number that isn't open is
   822                          ; nothing
   823                          st_close:
   824  9555 20a190             	jsr stmtend
   825  9558 f01b               	beq @all
   826                          @l:
   827  955a 206d8f             	jsr fi_hashn
   828  955d 201491             	jsr closef
   829  9560 f003               	beq +
   830  9562 4cf28e             	jmp ferr
   831  9565 20b60f             +	jsr peek
   832  9568 c92c00             	cmp #','
   833  956b d029               	bne @r
   834  956d e634d002e636       	+INC32 a5
   835  9573 80e5               	bra @l
   836                          @all:
   837  9575 6410               	stz d4				; the first error
   838  9577 a90700             	lda #7
   839  957a 850c               	sta d3
   840  957c 640e               	stz d3+2
   841                          @a:
   842  957e 201491             	jsr closef
   843  9581 f006               	beq @an
   844  9583 a610               	ldx d4
   845  9585 d002               	bne @an
   846  9587 8510               	sta d4
   847                          @an:
   848  9589 c60c               	dec d3
   849  958b 10f1               	bpl @a
   850  958d a510               	lda d4
   851  958f f005               	beq @r
   852  9591 8500               	sta d0
   853  9593 4cf28e             	jmp ferr
   854                          @r:
   855  9596 60                 	rts
   856                          
   857                          ; WRITE [#n,] items: strings in quotes, numbers without spaces, commas between them, then
   858                          ; a CR (to file n, or the screen)
   859                          st_write:
   860  9597 20998f             	jsr pfile
   861                          @l:
   862  959a 20a190             	jsr stmtend
   863  959d f059               	beq @end
   864  959f 20862f             	jsr evalp
   865  95a2 a08000b738         	+LDD D_VA
   866  95a7 c90300             	cmp #T_STR
   867  95aa d02b               	bne @num
   868  95ac a92200             	lda #'"'
   869  95af 20040e             	jsr cr_putca
   870  95b2 a08400b7388520c8...	+LDD32 D_VA+4, a0
   871  95bf a08800b7388504c8...	+LDD32 D_VA+8, d1
   872  95cc 20930e             	jsr putn
   873  95cf a92200             	lda #'"'
   874  95d2 20040e             	jsr cr_putca
   875  95d5 8006               	bra @sep
   876                          @num:
   877  95d7 200f78             	jsr numtext
   878  95da 20480e             	jsr puts
   879                          @sep:
   880  95dd 20b60f             	jsr peek
   881  95e0 c92c00             	cmp #','
   882  95e3 f005               	beq @c
   883  95e5 c93b00             	cmp #';'
   884  95e8 d00e               	bne @end
   885                          @c:
   886  95ea e634d002e636       	+INC32 a5
   887  95f0 a92c00             	lda #','
   888  95f3 20040e             	jsr cr_putca
   889  95f6 80a2               	bra @l
   890                          @end:
   891  95f8 20fc0d             	jsr crlf
   892  95fb a0f807e220a90097...	+CLRDB D_FOUT
   893  9606 60                 	rts
   894                          
   895                          ; [#]n of INPUT #/LINE INPUT # -> D3: a file open for INPUT (else Bad file mode), then the
   896                          ; comma
   897                          fi_infile:
   898  9607 20808f             	jsr fileno
   899  960a a508               	lda d2
   900  960c c90100             	cmp #1
   901  960f f003               	beq +
   902  9611 4cd08f             	jmp fi_bm
   903  9614 a92c00850020c70f   +	+EXPECT ','
   904  961c 60                 	rts
   905                          
   906                          fi_ie:
   907  961d a927004ce31c       	+ERROR E_IE
   908                          
   909                          ; INPUT #n, var [, var ...]: fields as INPUT reads them (a quoted string, or text up to a
   910                          ; comma), from as many lines as it takes: a field that ends a line without a comma after
   911                          ; it makes the next one start on a new line, and empty lines are skipped there. An empty
   912                          ; field is "" or 0; one that isn't a number for a numeric variable is a Type mismatch.
   913                          ; What's left of the last line is read by the next INPUT # (the file goes back to it)
   914                          ;   on the stack: 1,s where it is in the line (0: no line yet), 5,s the line's end,
   915                          ;   9,s the bytes that ended it, 13,s the index
   916                          st_finput:
   917  9623 200796             	jsr fi_infile
   918  9626 d40e               	pei (d3+2)
   919  9628 d40c               	pei (d3)
   920  962a a20600             	ldx #6
   921  962d f40000             -	pea 0
   922  9630 ca                 	dex
   923  9631 d0fa               	bne -
   924                          @var:
   925  9633 205f39             	jsr target			; -> A1, D7
   926  9636 a301               	lda 1,s
   927  9638 0303               	ora 3,s
   928  963a f01d               	beq @rl
   929  963c 200d97             	jsr fi_posa0
   930  963f 20b610             	jsr peeka0
   931  9642 d04b               	bne @fld
   932  9644 200d97             	jsr fi_posa0			; the end of the line: after a comma, an empty field
   933  9647 a520d002c622c620   	+DEC32 a0
   934  964f a72029ff00         	+GETC a0
   935  9654 c92c00             	cmp #','
   936  9657 f036               	beq @fld
   937                          @rl:
   938  9659 a30d               	lda 13,s
   939  965b 850c               	sta d3
   940  965d a30f               	lda 15,s
   941  965f 850e               	sta d3+2
   942  9661 204992             	jsr frdline			; (keeps A1, D7)
   943  9664 b0b7               	bcs fi_ie
   944  9666 a520               	lda a0
   945  9668 8301               	sta 1,s
   946  966a a522               	lda a0+2
   947  966c 8303               	sta 3,s
   948  966e 18a52065048520a5...	+ADD32 d1, a0
   949  967b a520               	lda a0
   950  967d 8305               	sta 5,s
   951  967f a522               	lda a0+2
   952  9681 8307               	sta 7,s
   953  9683 a508               	lda d2
   954  9685 8309               	sta 9,s
   955  9687 200d97             	jsr fi_posa0
   956  968a 20b610             	jsr peeka0
   957  968d f0ca               	beq @rl				; an empty line
   958                          @fld:
   959  968f 200d97             	jsr fi_posa0
   960  9692 205931             	jsr field			; -> A0, D1, A3 after it
   961  9695 a52c               	lda a3
   962  9697 8301               	sta 1,s
   963  9699 a52e               	lda a3+2
   964  969b 8303               	sta 3,s
   965  969d a51c               	lda d7
   966  969f c90400             	cmp #K_STR
   967  96a2 f00f               	beq @val
   968  96a4 a504               	lda d1
   969  96a6 0506               	ora d1+2
   970  96a8 d009               	bne @val
   971  96aa 6400               	stz d0				; an empty field: 0
   972  96ac 6402               	stz d0+2
   973  96ae 20c480             	jsr setint
   974  96b1 8005               	bra @set
   975                          @val:
   976  96b3 200431             	jsr io_val
   977  96b6 d04f               	bne @tm
   978                          @set:
   979  96b8 20fa3a             	jsr assign
   980  96bb 20b60f             	jsr peek
   981  96be c92c00             	cmp #','
   982  96c1 d009               	bne @done
   983  96c3 e634d002e636       	+INC32 a5
   984  96c9 8267ff             	brl @var
   985                          @done:
   986  96cc a301               	lda 1,s				; anything left on the line? the file goes back to it
   987  96ce 0303               	ora 3,s
   988  96d0 f02e               	beq @x
   989  96d2 200d97             	jsr fi_posa0
   990  96d5 20b610             	jsr peeka0
   991  96d8 f026               	beq @x
   992  96da 38                 	sec
   993  96db a305               	lda 5,s
   994  96dd e301               	sbc 1,s
   995  96df 8500               	sta d0
   996  96e1 a307               	lda 7,s
   997  96e3 e303               	sbc 3,s
   998  96e5 8502               	sta d0+2
   999  96e7 18                 	clc
  1000  96e8 a500               	lda d0
  1001  96ea 6309               	adc 9,s
  1002  96ec 8500               	sta d0
  1003  96ee 9002               	bcc +
  1004  96f0 e602               	inc d0+2
  1005  96f2 a30d               +	lda 13,s
  1006  96f4 850c               	sta d3
  1007  96f6 640e               	stz d3+2
  1008  96f8 201492             	jsr fback
  1009  96fb f003               	beq @x
  1010  96fd 4cf28e             	jmp ferr
  1011                          @x:
  1012  9700 3b                 	tsc
  1013  9701 18                 	clc
  1014  9702 691000             	adc #16
  1015  9705 1b                 	tcs
  1016  9706 60                 	rts
  1017                          @tm:
  1018  9707 a903004ce31c       	+ERROR E_TM
  1019                          
  1020                          ; A0 = st_finput's position in the line (3,s after this call's return address)
  1021                          fi_posa0:
  1022  970d a303               	lda 3,s
  1023  970f 8520               	sta a0
  1024  9711 a305               	lda 5,s
  1025  9713 8522               	sta a0+2
  1026  9715 60                 	rts
  1027                          
  1028                          ; LINE INPUT #n, var$: the next line, as it is
  1029                          st_flinput:
  1030  9716 200796             	jsr fi_infile
  1031  9719 d40c               	pei (d3)
  1032  971b 205f39             	jsr target
  1033  971e 68                 	pla
  1034  971f 850c               	sta d3
  1035  9721 640e               	stz d3+2
  1036  9723 a51c               	lda d7
  1037  9725 c90400             	cmp #K_STR
  1038  9728 d00e               	bne @tm
  1039  972a 204992             	jsr frdline			; (keeps A1, D7)
  1040  972d 9003               	bcc +
  1041  972f 4c1d96             	jmp fi_ie
  1042                          +
  1043  9732 203431             	jsr io_vstr
  1044  9735 4cfa3a             	jmp assign
  1045                          @tm:
  1046  9738 a903004ce31c       	+ERROR E_TM
  1047                          
  1048                          ; ( [#]n ) -> D3 = the index of open file n, D2 = its mode
  1049                          fparen:
  1050  973e a92800850020c70f   	+EXPECT '('
  1051  9746 20808f             	jsr fileno
  1052  9749 a92900850020c70f   	+EXPECT ')'
  1053  9751 60                 	rts
  1054                          
  1055                          fi_ferr:
  1056  9752 4cf28e             	jmp ferr
  1057                          
  1058                          ; EOF(n): -1 if file n is at its end (nothing more to read), else 0
  1059                          fn_eof:
  1060  9755 203e97             	jsr fparen
  1061  9758 a9d100             	lda #$d1			; GET_EOF
  1062  975b 20af90             	jsr fcall2
  1063  975e d0f2               	bne fi_ferr
  1064  9760 a5048510a5068512   	+MOV32 d1, d4
  1065  9768 a9cf00             	lda #$cf			; GET_MARK
  1066  976b 20af90             	jsr fcall2
  1067  976e d0e2               	bne fi_ferr
  1068  9770 a506c512d004a504...	+CMP32 d4, d1
  1069  977a b075               	bcs @yes
  1070  977c a9e807             	lda #D_FMODE			; one byte left after a line that ended with a CR: the
  1071  977f 20358f             	jsr fi_at			; end, if it's the LF of a CR LF
  1072  9782 298000             	and #$80
  1073  9785 f065               	beq @no
  1074  9787 a5048514a5068516   	+MOV32 d1, d5
  1075  978f e604d002e606       	+INC32 d1
  1076  9795 a506c512d004a504...	+CMP32 d4, d1
  1077  979f d04b               	bne @no
  1078  97a1 a90400             	lda #4				; READ it (into FBYTE)
  1079  97a4 20468f             	jsr fi_pref
  1080  97a7 8f000f00           	sta+3 FT
  1081  97ab a9e00f             	lda #FBYTE & $ffff
  1082  97ae 8f020f00           	sta+3 FT+2
  1083  97b2 a90000             	lda #FBYTE >> 16
  1084  97b5 8f040f00           	sta+3 FT+4
  1085  97b9 a90100             	lda #1
  1086  97bc 8f050f00           	sta+3 FT+5
  1087  97c0 a9ca00             	lda #$ca
  1088  97c3 20a98e             	jsr mli
  1089  97c6 d08a               	bne fi_ferr
  1090  97c8 afe00f00           	lda+3 FBYTE
  1091  97cc 29ff00             	and #$00ff
  1092  97cf c90a00             	cmp #10
  1093  97d2 d005               	bne @back
  1094  97d4 203d92             	jsr fi_nocr
  1095  97d7 8018               	bra @yes
  1096                          @back:
  1097  97d9 a5148504a5168506   	+MOV32 d5, d1			; not a LF: back to it
  1098  97e1 a9ce00             	lda #$ce
  1099  97e4 20af90             	jsr fcall2
  1100  97e7 f003               	beq +
  1101  97e9 4cf28e             	jmp ferr
  1102                          +
  1103                          @no:
  1104  97ec a90000             	lda #0
  1105  97ef 8003               	bra @set
  1106                          @yes:
  1107  97f1 a9ffff             	lda #$ffff
  1108                          @set:
  1109  97f4 8500               	sta d0
  1110  97f6 8502               	sta d0+2
  1111  97f8 8504               	sta d1
  1112  97fa 8506               	sta d1+2
  1113  97fc 4cc480             	jmp setint
  1114                          
  1115                          ; LOF(n): the length of file n in bytes
  1116                          fn_lof:
  1117  97ff 203e97             	jsr fparen
  1118  9802 a9d100             	lda #$d1			; GET_EOF
  1119  9805 20af90             	jsr fcall2
  1120  9808 f003               	beq +
  1121  980a 4cf28e             	jmp ferr
  1122  980d 6400               +	stz d0
  1123  980f 6402               	stz d0+2
  1124  9811 4cc480             	jmp setint
  1125                          
  1126                          ; MLI call D4 with a path from A5 and a 1 parameter table: +1 the path (KILL, PREFIX)
  1127                          pathop:
  1128  9814 3b                 	tsc				; 66 bytes: the path
  1129  9815 38                 	sec
  1130  9816 e94200             	sbc #66
  1131  9819 1b                 	tcs
  1132  981a 201d94             	jsr fi_sa1
  1133  981d d410               	pei (d4)
  1134  981f 205090             	jsr getpath
  1135  9822 68                 	pla
  1136  9823 8510               	sta d4
  1137  9825 207c98             	jsr fi_call1x
  1138                          	; fall into fi_drop
  1139                          
  1140                          ; a statement's end: drop the 66 bytes it took on the stack (reached with a branch)
  1141                          fi_drop:
  1142  9828 3b                 	tsc
  1143  9829 18                 	clc
  1144  982a 694200             	adc #66
  1145  982d 1b                 	tcs
  1146  982e 60                 	rts
  1147                          
  1148                          ; KILL path$: delete a file (or an empty directory)
  1149                          st_kill:
  1150  982f a9c100             	lda #$c1			; DESTROY
  1151  9832 8510               	sta d4
  1152  9834 80de               	bra pathop
  1153                          
  1154                          ; PREFIX [path$]: set the prefix (a full path, or partial: from the prefix). Alone: print it
  1155                          st_prefix:
  1156  9836 20a190             	jsr stmtend
  1157  9839 f007               	beq @show
  1158  983b a9c600             	lda #$c6			; SET_PREFIX
  1159  983e 8510               	sta d4
  1160  9840 80d2               	bra pathop
  1161                          @show:
  1162  9842 3b                 	tsc				; 66 bytes: the prefix
  1163  9843 38                 	sec
  1164  9844 e94200             	sbc #66
  1165  9847 1b                 	tcs
  1166  9848 201d94             	jsr fi_sa1
  1167  984b a90000             	lda #0
  1168  984e e220               	+A8
  1169  9850 8724               	sta [a1]
  1170  9852 c220               	+A16
  1171  9854 a9c700             	lda #$c7			; GET_PREFIX
  1172  9857 8510               	sta d4
  1173  9859 207c98             	jsr fi_call1x
  1174  985c a724               	lda [a1]
  1175  985e 29ff00             	and #$00ff
  1176  9861 8504               	sta d1
  1177  9863 6406               	stz d1+2
  1178  9865 a5248520a5268522   	+MOV32 a1, a0
  1179  986d e620d002e622       	+INC32 a0
  1180  9873 20930e             	jsr putn
  1181  9876 20fc0d             	jsr crlf
  1182  9879 4c2898             	jmp fi_drop
  1183                          
  1184                          ; the 1 parameter table with A1, MLI call D4 (errors: ferr)
  1185                          fi_call1x:
  1186  987c a90100             	lda #1
  1187  987f 8f000f00           	sta+3 FT
  1188  9883 a20100             	ldx #1
  1189  9886 20e58e             	jsr put24
  1190  9889 a510               	lda d4
  1191  988b 20a98e             	jsr mli
  1192  988e f003               	beq +
  1193  9890 4cf28e             	jmp ferr
  1194  9893 60                 +	rts
  1195                          
  1196                          ; NAME old$ AS new$: rename a file or directory (in the same directory)
  1197                          st_name:
  1198  9894 3b                 	tsc				; 132 bytes: the old path, the new one (+66)
  1199  9895 38                 	sec
  1200  9896 e98400             	sbc #132
  1201  9899 1b                 	tcs
  1202  989a 201d94             	jsr fi_sa1
  1203  989d 205090             	jsr getpath
  1204  98a0 a23f90             	ldx #w_as
  1205  98a3 20f58f             	jsr isword
  1206  98a6 f003               	beq +
  1207  98a8 4c2694             	jmp fi_sn
  1208                          +
  1209  98ab 201d94             	jsr fi_sa1
  1210  98ae a524               	lda a1
  1211  98b0 18                 	clc
  1212  98b1 694200             	adc #66
  1213  98b4 8524               	sta a1
  1214  98b6 205090             	jsr getpath
  1215  98b9 a90200             	lda #2
  1216  98bc 8f000f00           	sta+3 FT
  1217  98c0 a20400             	ldx #4
  1218  98c3 20e58e             	jsr put24			; +4 the new path
  1219  98c6 201d94             	jsr fi_sa1
  1220  98c9 a20100             	ldx #1
  1221  98cc 20e58e             	jsr put24			; +1 the old one
  1222  98cf a9c200             	lda #$c2			; RENAME
  1223  98d2 20a98e             	jsr mli
  1224  98d5 f003               	beq +
  1225  98d7 4cf28e             	jmp ferr
  1226  98da 3b                 +	tsc
  1227  98db 18                 	clc
  1228  98dc 698400             	adc #132
  1229  98df 1b                 	tcs
  1230  98e0 60                 	rts
  1231                          
  1232                          ; MKDIR path$: make a directory
  1233                          st_mkdir:
  1234  98e1 3b                 	tsc				; 66 bytes: the path
  1235  98e2 38                 	sec
  1236  98e3 e94200             	sbc #66
  1237  98e6 1b                 	tcs
  1238  98e7 201d94             	jsr fi_sa1
  1239  98ea 205090             	jsr getpath
  1240  98ed a90f00             	lda #$0f			; DIR
  1241  98f0 8504               	sta d1
  1242  98f2 a90d00             	lda #$0d
  1243  98f5 8508               	sta d2
  1244  98f7 20dc90             	jsr create
  1245  98fa d003               	bne +
  1246  98fc 4c2898             	jmp fi_drop
  1247  98ff 4cf28e             +	jmp ferr
  1248                          
  1249                          ; RMDIR path$: delete an empty directory (Path not found if it isn't a directory)
  1250                          st_rmdir:
  1251  9902 3b                 	tsc				; 66 bytes: the path
  1252  9903 38                 	sec
  1253  9904 e94200             	sbc #66
  1254  9907 1b                 	tcs
  1255  9908 201d94             	jsr fi_sa1
  1256  990b 205090             	jsr getpath
  1257  990e a90a00             	lda #$0a
  1258  9911 8f000f00           	sta+3 FT
  1259  9915 a20100             	ldx #1
  1260  9918 20e58e             	jsr put24
  1261  991b a9c400             	lda #$c4			; GET_FILE_INFO
  1262  991e 20a98e             	jsr mli
  1263  9921 f003               	beq +
  1264  9923 4cf28e             	jmp ferr
  1265  9926 af080f00           +	lda+3 FT+8			; the storage type
  1266  992a 29ff00             	and #$00ff
  1267  992d c90d00             	cmp #$0d
  1268  9930 d00b               	bne @pn
  1269  9932 a9c100             	lda #$c1			; DESTROY
  1270  9935 8510               	sta d4
  1271  9937 207c98             	jsr fi_call1x
  1272  993a 4c2898             	jmp fi_drop
  1273                          @pn:
  1274  993d a92c004ce31c       	+ERROR E_PN
  1275                          
  1276                          ; CATALOG [path$]: as the filer's C command (the prefix's directory if no path)
  1277                          st_catalog:
  1278  9943 3b                 	tsc				; 66 bytes: the path
  1279  9944 38                 	sec
  1280  9945 e94200             	sbc #66
  1281  9948 1b                 	tcs
  1282  9949 6424               	stz a1
  1283  994b 6426               	stz a1+2
  1284  994d 20a190             	jsr stmtend
  1285  9950 f006               	beq @p
  1286  9952 201d94             	jsr fi_sa1
  1287  9955 205090             	jsr getpath
  1288                          @p:
  1289  9958 200f0e             	jsr col0
  1290  995b a524               	lda a1
  1291  995d a626               	ldx a1+2
  1292  995f 22201000           	jsl MLI_CATALOG
  1293  9963 29ff00             	and #$00ff
  1294  9966 8500               	sta d0
  1295  9968 6402               	stz d0+2
  1296  996a d003               	bne +
  1297  996c 4c2898             	jmp fi_drop
  1298  996f 4cf28e             +	jmp ferr
  1299                          
  1300                          ; FILER: the ROM filer's command line; back here when it quits
  1301                          st_filer:
  1302  9972 200f0e             	jsr col0
  1303  9975 22181000           	jsl MLI_FILER
  1304  9979 60                 	rts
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
  1315  997a 3b                 	tsc				; 132 bytes: SAVETEMP's path, then the path
  1316  997b 38                 	sec
  1317  997c e98400             	sbc #132
  1318  997f 1b                 	tcs
  1319  9980 201d94             	jsr fi_sa1
  1320  9983 203a9b             	jsr sv_a1p
  1321  9986 205090             	jsr getpath
  1322  9989 201d94             	jsr fi_sa1			; a final / is allowed
  1323  998c 203a9b             	jsr sv_a1p
  1324  998f a724               	lda [a1]
  1325  9991 29ff00             	and #$00ff
  1326  9994 c90200             	cmp #2
  1327  9997 9014               	bcc +
  1328  9999 a8                 	tay
  1329  999a b724               	lda [a1],y
  1330  999c 29ff00             	and #$00ff
  1331  999f c92f00             	cmp #'/'
  1332  99a2 d009               	bne +
  1333  99a4 e220               	+A8
  1334  99a6 a724               	lda [a1]
  1335  99a8 3a                 	dec
  1336  99a9 8724               	sta [a1]
  1337  99ab c220               	+A16
  1338  99ad 20a86b             +	jsr pklen			; D3 = the lines' length, D4 the pack's
  1339  99b0 206ca1             	jsr lsroom
  1340  99b3 a01c00b7388524c8...	+LDD32 D_STRTOP,a1		; the pack goes in the free memory
  1341  99c0 20e96b             	jsr packto
  1342  99c3 a9fc00851ca90000...	+LDI32 $fc,d7			; BAS
  1343                          	; fall into savecommon
  1344                          
  1345                          ; (SAVE, SAVETEXT, in their 132 byte frame: SAVETEMP's path, then the path) write the D4
  1346                          ; bytes at D_STRTOP as the file, type D7: through SAVETEMP in the same directory, which
  1347                          ; is then renamed to the name (a file there before is replaced; a directory: File
  1348                          ; already exists)
  1349                          savecommon:
  1350  99cd a90a00             	lda #$0a			; GET_FILE_INFO: not a directory
  1351  99d0 8f000f00           	sta+3 FT
  1352  99d4 201d94             	jsr fi_sa1
  1353  99d7 203a9b             	jsr sv_a1p
  1354  99da a20100             	ldx #1
  1355  99dd 20e58e             	jsr put24
  1356  99e0 a9c400             	lda #$c4
  1357  99e3 20a98e             	jsr mli
  1358  99e6 f008               	beq @gi
  1359  99e8 c94600             	cmp #$46			; (not there is fine)
  1360  99eb f01e               	beq @tp
  1361  99ed 4cf28e             	jmp ferr
  1362                          @gi:
  1363  99f0 af080f00           	lda+3 FT+8
  1364  99f4 29ff00             	and #$00ff
  1365  99f7 c90d00             	cmp #$0d
  1366  99fa f005               	beq @fe
  1367  99fc c90f00             	cmp #$0f
  1368  99ff d00a               	bne @tp
  1369                          @fe:
  1370  9a01 a94700             	lda #$47			; a directory: File already exists
  1371  9a04 8500               	sta d0
  1372  9a06 6402               	stz d0+2
  1373  9a08 4cf28e             	jmp ferr
  1374                          @tp:
  1375  9a0b 201d94             	jsr fi_sa1			; SAVETEMP's path: the path's directory (up to its
  1376  9a0e a524               	lda a1				; last /), then the name
  1377  9a10 18                 	clc
  1378  9a11 694200             	adc #66
  1379  9a14 8520               	sta a0
  1380  9a16 6422               	stz a0+2
  1381  9a18 a720               	lda [a0]
  1382  9a1a 29ff00             	and #$00ff
  1383  9a1d a8                 	tay
  1384                          @ld:
  1385  9a1e c00000             	cpy #0
  1386  9a21 f00d               	beq @ld2
  1387  9a23 b720               	lda [a0],y
  1388  9a25 29ff00             	and #$00ff
  1389  9a28 c92f00             	cmp #'/'
  1390  9a2b f003               	beq @ld2
  1391  9a2d 88                 	dey
  1392  9a2e 80ee               	bra @ld
  1393                          @ld2:
  1394  9a30 8404               	sty d1
  1395  9a32 98                 	tya
  1396  9a33 18                 	clc
  1397  9a34 690800             	adc #8
  1398  9a37 c94100             	cmp #65
  1399  9a3a 900a               	bcc +
  1400  9a3c a94000             	lda #$40			; too long: Bad file name
  1401  9a3f 8500               	sta d0
  1402  9a41 6402               	stz d0+2
  1403  9a43 4cf28e             	jmp ferr
  1404  9a46 8508               +	sta d2
  1405  9a48 a00000             	ldy #0
  1406                          @c0:
  1407  9a4b c404               	cpy d1
  1408  9a4d f00b               	beq @c1
  1409  9a4f c8                 	iny
  1410  9a50 e220               	+A8
  1411  9a52 b720               	lda [a0],y
  1412  9a54 9724               	sta [a1],y
  1413  9a56 c220               	+A16
  1414  9a58 80f1               	bra @c0
  1415                          @c1:
  1416  9a5a a20000             	ldx #0
  1417                          @c2:
  1418  9a5d e00800             	cpx #8
  1419  9a60 f00d               	beq @c3
  1420  9a62 c8                 	iny
  1421  9a63 e220               	+A8
  1422  9a65 bd439b             	lda savetemp,x
  1423  9a68 9724               	sta [a1],y
  1424  9a6a c220               	+A16
  1425  9a6c e8                 	inx
  1426  9a6d 80ee               	bra @c2
  1427                          @c3:
  1428  9a6f e220               	+A8
  1429  9a71 a508               	lda d2
  1430  9a73 8724               	sta [a1]
  1431  9a75 c220               	+A16
  1432  9a77 a90100             	lda #1				; DESTROY one left behind (not there is fine)
  1433  9a7a 8f000f00           	sta+3 FT
  1434  9a7e a20100             	ldx #1
  1435  9a81 20e58e             	jsr put24
  1436  9a84 a9c100             	lda #$c1
  1437  9a87 20a98e             	jsr mli
  1438  9a8a f008               	beq +
  1439  9a8c c94600             	cmp #$46
  1440  9a8f f003               	beq +
  1441  9a91 4cf28e             	jmp ferr
  1442  9a94 201d94             +	jsr fi_sa1
  1443  9a97 a51c               	lda d7				; the file type
  1444  9a99 8504               	sta d1
  1445  9a9b 6406               	stz d1+2
  1446  9a9d a901008508a90000...	+LDI32 1,d2
  1447  9aa7 20dc90             	jsr create
  1448  9aaa f003               	beq +
  1449  9aac 4cf28e             	jmp ferr
  1450  9aaf 201d94             +	jsr fi_sa1
  1451  9ab2 20a6a1             	jsr lsopen
  1452  9ab5 d060               	bne @fail
  1453  9ab7 a01c00b7388528c8...	+LDD32 D_STRTOP,a2
  1454  9ac4 a9cb01             	lda #$1cb			; WRITE (and CLOSE), errors back here
  1455  9ac7 20daa1             	jsr lsxfer
  1456  9aca d04b               	bne @fail
  1457  9acc a90100             	lda #1				; DESTROY the old file (not there is fine)
  1458  9acf 8f000f00           	sta+3 FT
  1459  9ad3 201d94             	jsr fi_sa1
  1460  9ad6 203a9b             	jsr sv_a1p
  1461  9ad9 a20100             	ldx #1
  1462  9adc 20e58e             	jsr put24
  1463  9adf a9c100             	lda #$c1
  1464  9ae2 20a98e             	jsr mli
  1465  9ae5 f005               	beq +
  1466  9ae7 c94600             	cmp #$46
  1467  9aea d02b               	bne @fail
  1468  9aec a90200             +	lda #2				; RENAME SAVETEMP to the name (if that fails, the
  1469  9aef 8f000f00           	sta+3 FT			; program is in SAVETEMP)
  1470  9af3 201d94             	jsr fi_sa1
  1471  9af6 a20100             	ldx #1
  1472  9af9 20e58e             	jsr put24
  1473  9afc 203a9b             	jsr sv_a1p
  1474  9aff a20400             	ldx #4
  1475  9b02 20e58e             	jsr put24
  1476  9b05 a9c200             	lda #$c2
  1477  9b08 20a98e             	jsr mli
  1478  9b0b f003               	beq +
  1479  9b0d 4cf28e             	jmp ferr
  1480  9b10 3b                 +	tsc
  1481  9b11 18                 	clc
  1482  9b12 698400             	adc #132
  1483  9b15 1b                 	tcs
  1484  9b16 60                 	rts
  1485                          @fail:
  1486  9b17 201d94             	jsr fi_sa1			; DESTROY SAVETEMP, then the error
  1487  9b1a d402d400           	+PUSH32 d0
  1488  9b1e a90100             	lda #1
  1489  9b21 8f000f00           	sta+3 FT
  1490  9b25 a20100             	ldx #1
  1491  9b28 20e58e             	jsr put24
  1492  9b2b a9c100             	lda #$c1
  1493  9b2e 20a98e             	jsr mli
  1494  9b31 688500688502       	+POP32 d0
  1495  9b37 4cf28e             	jmp ferr
  1496                          
  1497                          ; A1 += 66: from SAVETEMP's path to the path (st_save's stack frame)
  1498                          sv_a1p:
  1499  9b3a a524               	lda a1
  1500  9b3c 18                 	clc
  1501  9b3d 694200             	adc #66
  1502  9b40 8524               	sta a1
  1503  9b42 60                 	rts
  1504                          savetemp:
  1505  9b43 5341564554454d50   	!tx "SAVETEMP"
  1506                          
  1507                          ; SAVETEXT path$: the program as a text file (TXT): as LIST shows it, each line ending
  1508                          ; with a return. Saved as SAVE does (through SAVETEMP)
  1509                          st_savetext:
  1510  9b4b 3b                 	tsc				; (the same frame as SAVE's)
  1511  9b4c 38                 	sec
  1512  9b4d e98400             	sbc #132
  1513  9b50 1b                 	tcs
  1514  9b51 201d94             	jsr fi_sa1
  1515  9b54 203a9b             	jsr sv_a1p
  1516  9b57 205090             	jsr getpath
  1517  9b5a 201d94             	jsr fi_sa1			; a final / is allowed
  1518  9b5d 203a9b             	jsr sv_a1p
  1519  9b60 a724               	lda [a1]
  1520  9b62 29ff00             	and #$00ff
  1521  9b65 c90200             	cmp #2
  1522  9b68 9014               	bcc +
  1523  9b6a a8                 	tay
  1524  9b6b b724               	lda [a1],y
  1525  9b6d 29ff00             	and #$00ff
  1526  9b70 c92f00             	cmp #'/'
  1527  9b73 d009               	bne +
  1528  9b75 e220               	+A8
  1529  9b77 a724               	lda [a1]
  1530  9b79 3a                 	dec
  1531  9b7a 8724               	sta [a1]
  1532  9b7c c220               	+A16
  1533  9b7e 206367             +	jsr mltlen			; D4 = the listing's length, with its zero
  1534  9b81 206ca1             	jsr lsroom
  1535  9b84 a01c00b7388524c8...	+LDD32 D_STRTOP,a1		; the listing goes in the free memory
  1536  9b91 208767             	jsr mlistto
  1537  9b94 a510d002c612c610   	+DEC32 d4			; (not the zero)
  1538  9b9c a01c00b7388520c8...	+LDD32 D_STRTOP,a0		; line feeds become returns
  1539  9ba9 a5108540a5128542   	+MOV32 d4,t0
  1540  9bb1 a5400542           -	+TST32 t0
  1541  9bb5 f022               	beq +
  1542  9bb7 a720               	lda [a0]
  1543  9bb9 29ff00             	and #$00ff
  1544  9bbc c90a00             	cmp #10
  1545  9bbf d008               	bne ++
  1546  9bc1 e220               	+A8
  1547  9bc3 a90d               	lda #13
  1548  9bc5 8720               	sta [a0]
  1549  9bc7 c220               	+A16
  1550  9bc9 e620d002e622       ++	+INC32 a0
  1551  9bcf a540d002c642c640   	+DEC32 t0
  1552  9bd7 80d8               	bra -
  1553  9bd9 a90400851ca90000...+	+LDI32 $04,d7			; TXT
  1554  9be3 4ccd99             	jmp savecommon
  1555                          
  1556                          ; LOADTEXT path$: replace the program with a text file (TXT; SAVETEXT's, or any): it's
  1557                          ; taken in a line at a time as INGEST does (numbered lines go in, blank lines are skipped;
  1558                          ; lines end with a return, a line feed or both). The variables are cleared and the files
  1559                          ; closed; a running program stops. Lines can be up to LTMAX characters (else Line too
  1560                          ; long). A file that isn't TXT: Bad file mode
  1561                          st_loadtext:
  1562  9be6 3b                 	tsc				; 68 bytes: the path, then (67,s) the last line ended
  1563  9be7 38                 	sec				; with a return
  1564  9be8 e94400             	sbc #68
  1565  9beb 1b                 	tcs
  1566  9bec 201d94             	jsr fi_sa1
  1567  9bef 205090             	jsr getpath
  1568  9bf2 a90a00             	lda #$0a			; GET_FILE_INFO: is it a text file?
  1569  9bf5 8f000f00           	sta+3 FT
  1570  9bf9 a20100             	ldx #1
  1571  9bfc 20e58e             	jsr put24
  1572  9bff a9c400             	lda #$c4
  1573  9c02 20a98e             	jsr mli
  1574  9c05 f003               	beq +
  1575  9c07 4cf28e             	jmp ferr
  1576  9c0a af050f00           +	lda+3 FT+5
  1577  9c0e 29ff00             	and #$00ff
  1578  9c11 c90400             	cmp #$04
  1579  9c14 d00c               	bne @bm
  1580  9c16 af080f00           	lda+3 FT+8
  1581  9c1a 29ff00             	and #$00ff
  1582  9c1d c90d00             	cmp #$0d
  1583  9c20 9006               	bcc +
  1584                          @bm:
  1585  9c22 a922004ce31c       	+ERROR E_BM
  1586  9c28 201d94             +	jsr fi_sa1
  1587  9c2b 20a6a1             	jsr lsopen
  1588  9c2e f003               	beq +
  1589  9c30 4cf28e             	jmp ferr
  1590  9c33 a514               +	lda d5
  1591  9c35 a0f907e2209738c2...	+STDB D_LSREF			; (an error now closes it: lsabort)
  1592  9c3e a90300             	lda #3				; NEWLINE: a READ stops at $08-$0F (CR, LF ... tab)
  1593  9c41 8f000f00           	sta+3 FT
  1594  9c45 e220               	+A8
  1595  9c47 a514               	lda d5
  1596  9c49 8f010f00           	sta+3 FT+1
  1597  9c4d a9f8               	lda #$f8
  1598  9c4f 8f020f00           	sta+3 FT+2
  1599  9c53 a908               	lda #$08
  1600  9c55 8f030f00           	sta+3 FT+3
  1601  9c59 c220               	+A16
  1602  9c5b a9c900             	lda #$c9
  1603  9c5e 20a98e             	jsr mli
  1604  9c61 f003               	beq +
  1605  9c63 4cf28e             	jmp ferr
  1606  9c66 20bb0c             +	jsr do_new			; the old program goes
  1607  9c69 a0d807a900009738...	+CLRD32 D_INGN
  1608  9c75 a0dc07a900009738...	+CLRD32 D_INGL
  1609  9c81 a90000             	lda #0
  1610  9c84 8343               	sta 67,s
  1611                          @line:
  1612  9c86 640c               	stz d3				; a line into MLI_LTBUF: its length
  1613                          @rd:
  1614  9c88 a9ff07             	lda #LTMAX
  1615  9c8b 38                 	sec
  1616  9c8c e50c               	sbc d3
  1617  9c8e d006               	bne +
  1618  9c90 a914004ce31c       	+ERROR E_LL			; full, and no end yet
  1619  9c96 8508               +	sta d2
  1620  9c98 a90400             	lda #4				; READ (ingline changes D5: the ref is in D_LSREF)
  1621  9c9b 8f000f00           	sta+3 FT
  1622  9c9f a0f907b73829ff00   	+LDDB D_LSREF
  1623  9ca7 e220               	+A8
  1624  9ca9 8f010f00           	sta+3 FT+1
  1625  9cad a917               	lda #MLI_LTBUF >> 16
  1626  9caf 8f040f00           	sta+3 FT+4
  1627  9cb3 c220               	+A16
  1628  9cb5 a900a8             	lda #MLI_LTBUF & $ffff
  1629  9cb8 18                 	clc
  1630  9cb9 650c               	adc d3
  1631  9cbb 8f020f00           	sta+3 FT+2
  1632  9cbf a508               	lda d2
  1633  9cc1 8f050f00           	sta+3 FT+5
  1634  9cc5 a9ca00             	lda #$ca
  1635  9cc8 20a98e             	jsr mli
  1636  9ccb f00e               	beq @got
  1637  9ccd c94c00             	cmp #$4c
  1638  9cd0 f003               	beq +
  1639  9cd2 4cf28e             	jmp ferr
  1640  9cd5 a50c               +	lda d3
  1641  9cd7 f05f               	beq @eof			; the end, after a whole line
  1642  9cd9 8036               	bra @end			; the last line, without an end
  1643                          @got:
  1644  9cdb af070f00           	lda+3 FT+7
  1645  9cdf 18                 	clc
  1646  9ce0 650c               	adc d3
  1647  9ce2 850c               	sta d3
  1648  9ce4 aa                 	tax
  1649  9ce5 ca                 	dex
  1650  9ce6 bf00a817           	lda+3 MLI_LTBUF,x		; what it stopped at
  1651  9cea 29ff00             	and #$00ff
  1652  9ced c90d00             	cmp #13
  1653  9cf0 f016               	beq @cr
  1654  9cf2 c90a00             	cmp #10
  1655  9cf5 d091               	bne @rd				; a tab or the like (or the end of the file): read on
  1656  9cf7 c60c               	dec d3				; a line feed: right after a return it ends nothing
  1657  9cf9 a343               	lda 67,s
  1658  9cfb f014               	beq @end
  1659  9cfd a90000             	lda #0
  1660  9d00 8343               	sta 67,s
  1661  9d02 a50c               	lda d3
  1662  9d04 f080               	beq @line
  1663  9d06 8009               	bra @end
  1664                          @cr:
  1665  9d08 c60c               	dec d3
  1666  9d0a a90100             	lda #1
  1667  9d0d 8343               	sta 67,s
  1668  9d0f 8005               	bra @end1
  1669                          @end:
  1670  9d11 a90000             	lda #0
  1671  9d14 8343               	sta 67,s
  1672                          @end1:
  1673  9d16 a60c               	ldx d3
  1674  9d18 e220               	+A8
  1675  9d1a a900               	lda #0
  1676  9d1c 9f00a817           	sta+3 MLI_LTBUF,x
  1677  9d20 c220               	+A16
  1678  9d22 a0dc07             	ldy #D_INGL
  1679  9d25 20716a             	jsr pk_incd
  1680  9d28 a900a88528a91700...	+LDI32 MLI_LTBUF,a2
  1681  9d32 20fb68             	jsr ingline
  1682  9d35 824eff             	brl @line
  1683                          @eof:
  1684  9d38 a0f907b73829ff00   	+LDDB D_LSREF
  1685  9d40 8514               	sta d5
  1686  9d42 6416               	stz d5+2
  1687  9d44 a90000             	lda #0
  1688  9d47 a0f907e2209738c2...	+STDB D_LSREF
  1689  9d50 207ea2             	jsr lsclose
  1690  9d53 f003               	beq +
  1691  9d55 4cf28e             	jmp ferr
  1692  9d58 20806a             +	jsr pk_clr
  1693  9d5b 3b                 	tsc
  1694  9d5c 18                 	clc
  1695  9d5d 694400             	adc #68
  1696  9d60 1b                 	tcs
  1697  9d61 4c6004             	jmp ready
  1698                          
  1699                          ; EDIT: the program in the screen editor (docs/editor.md), as LIST shows it; when the
  1700                          ; editor ends, the text becomes the program, a line at a time as INGEST takes it (a line
  1701                          ; that has an error: the error is shown, and the next line goes on). The variables are
  1702                          ; cleared and the files closed; a running program stops. The text is in the free memory
  1703                          ; while it's edited (the editor can use all of it), and at the top of memory while it's
  1704                          ; taken in (MEMTOP is lowered below it, so the new program can't reach it)
  1705                          st_edit:
  1706  9d64 af281000           	lda+3 EDVEC			; is there an editor? (JML to "IMLEDITR" at +8)
  1707  9d68 29ff00             	and #$00ff
  1708  9d6b c95c00             	cmp #$5c
  1709  9d6e d068               	bne @du
  1710  9d70 af291000           	lda+3 EDVEC+1
  1711  9d74 8520               	sta a0
  1712  9d76 af2b1000           	lda+3 EDVEC+3
  1713  9d7a 29ff00             	and #$00ff
  1714  9d7d 8522               	sta a0+2
  1715  9d7f a00800             	ldy #8
  1716  9d82 a20000             	ldx #0
  1717  9d85 e220               	+A8
  1718  9d87 b720               -	lda [a0],y
  1719  9d89 dd3d9f             	cmp edsig,x
  1720  9d8c d048               	bne @du8
  1721  9d8e c8                 	iny
  1722  9d8f e8                 	inx
  1723  9d90 e00800             	cpx #8
  1724  9d93 90f2               	bcc -
  1725  9d95 c220               	+A16
  1726  9d97 20db0c             	jsr clear_all
  1727  9d9a 206367             	jsr mltlen			; D4 = the listing's length, with its zero
  1728  9d9d a01c00b7388524c8...	+LDD32 D_STRTOP,a1		; the free memory: the editor's buffer
  1729  9daa a00c00b7388514c8...	+LDD32 D_MEMTOP,d5
  1730  9db7 38a514e5248514a5...	+SUB32 a1,d5			; its size
  1731  9dc4 a516c512d004a514...	+CMP32 d4,d5
  1732  9dce b00e               	bcs +
  1733  9dd0 a901004ce31c       	+ERROR E_OM
  1734                          @du8:
  1735  9dd6 c220               	+A16
  1736                          @du:
  1737  9dd8 a92a004ce31c       	+ERROR E_DU
  1738  9dde d426d424           +	+PUSH32 a1
  1739  9de2 208767             	jsr mlistto
  1740  9de5 688520688522       	+POP32 a0
  1741  9deb d422d420           	+PUSH32 a0
  1742  9def a720               -	lda [a0]			; line feeds become returns
  1743  9df1 29ff00             	and #$00ff
  1744  9df4 f015               	beq +
  1745  9df6 c90a00             	cmp #10
  1746  9df9 d008               	bne ++
  1747  9dfb e220               	+A8
  1748  9dfd a90d               	lda #13
  1749  9dff 8720               	sta [a0]
  1750  9e01 c220               	+A16
  1751  9e03 e620d002e622       ++	+INC32 a0
  1752  9e09 80e4               	bra -
  1753  9e0b 68852868852a       +	+POP32 a2			; the table (at FT): the buffer, its size, the length
  1754  9e11 a528               	lda a2
  1755  9e13 8f000f00           	sta+3 FT
  1756  9e17 e220               	+A8
  1757  9e19 a52a               	lda a2+2
  1758  9e1b 8f020f00           	sta+3 FT+2
  1759  9e1f c220               	+A16
  1760  9e21 a514               	lda d5
  1761  9e23 8f030f00           	sta+3 FT+3
  1762  9e27 e220               	+A8
  1763  9e29 a516               	lda d5+2
  1764  9e2b 8f050f00           	sta+3 FT+5
  1765  9e2f c220               	+A16
  1766  9e31 d42ad428           	+PUSH32 a2
  1767  9e35 22281000           	jsl EDVEC
  1768  9e39 000f00             	!24 FT
  1769  9e3c af060f00           	lda+3 FT+6			; the length
  1770  9e40 8510               	sta d4
  1771  9e42 af080f00           	lda+3 FT+8
  1772  9e46 29ff00             	and #$00ff
  1773  9e49 8512               	sta d4+2
  1774  9e4b 68852868852a       	+POP32 a2			; the text
  1775  9e51 20bb0c             	jsr do_new
  1776  9e54 a00c00b738852cc8...	+LDD32 D_MEMTOP,a3		; the text (and its zero) to the top of memory
  1777  9e61 38a52ce510852ca5...	+SUB32 d4,a3
  1778  9e6e a52cd002c62ec62c   	+DEC32 a3
  1779  9e76 a52c               	lda a3
  1780  9e78 29feff             	and #$fffe
  1781  9e7b 852c               	sta a3
  1782  9e7d a52c8524a52e8526   	+MOV32 a3,a1
  1783  9e85 a5108504a5128506   	+MOV32 d4,d1
  1784  9e8d e604d002e606       	+INC32 d1
  1785  9e93 a526c52ad004a524...	+CMP32 a2,a1
  1786  9e9d f002               	beq @dn
  1787  9e9f b024               	bcs @up
  1788                          @dn:
  1789  9ea1 e220               	+A8
  1790  9ea3 a728               	lda [a2]
  1791  9ea5 8724               	sta [a1]
  1792  9ea7 c220               	+A16
  1793  9ea9 e628d002e62a       	+INC32 a2
  1794  9eaf e624d002e626       	+INC32 a1
  1795  9eb5 a504d002c606c604   	+DEC32 d1
  1796  9ebd a5040506           	+TST32 d1
  1797  9ec1 d0de               	bne @dn
  1798  9ec3 8040               	bra @moved
  1799                          @up:
  1800  9ec5 18a52865048528a5...	+ADD32 d1,a2
  1801  9ed2 18a52465048524a5...	+ADD32 d1,a1
  1802  9edf a528d002c62ac628   -	+DEC32 a2
  1803  9ee7 a524d002c626c624   	+DEC32 a1
  1804  9eef e220               	+A8
  1805  9ef1 a728               	lda [a2]
  1806  9ef3 8724               	sta [a1]
  1807  9ef5 c220               	+A16
  1808  9ef7 a504d002c606c604   	+DEC32 d1
  1809  9eff a5040506           	+TST32 d1
  1810  9f03 d0da               	bne -
  1811                          @moved:
  1812  9f05 a0fa07a52c9738c8...	+STD32 a3,D_EDP
  1813  9f12 a00c00a52c9738c8...	+STD32 a3,D_MEMTOP		; (the variables and temporaries stay under it)
  1814  9f1f 20db0c             	jsr clear_all
  1815  9f22 a0d807a900009738...	+CLRD32 D_INGN
  1816  9f2e a0dc07a900009738...	+CLRD32 D_INGL
  1817  9f3a 4c459f             	jmp edline
  1818                          edsig:
  1819  9f3d 494d4c4544495452   	!tx "IMLEDITR"
  1820                          
  1821                          ; take in the edited text's lines from D_EDP (an error comes back here, at ederr)
  1822                          edline:
  1823  9f45 a0fa07b7388528c8...	+LDD32 D_EDP,a2
  1824  9f52 a728               	lda [a2]
  1825  9f54 29ff00             	and #$00ff
  1826  9f57 f00e               	beq @done
  1827  9f59 a0dc07             	ldy #D_INGL
  1828  9f5c 20716a             	jsr pk_incd
  1829  9f5f 20fb68             	jsr ingline			; -> A2 at the line's end
  1830  9f62 20a49f             	jsr edeol
  1831  9f65 80de               	bra edline
  1832                          @done:
  1833  9f67 a0fa07a900009738...	+CLRD32 D_EDP			; memory as it was
  1834  9f73 207c9f             	jsr edmemtop
  1835  9f76 20806a             	jsr pk_clr
  1836  9f79 4c6004             	jmp ready
  1837                          
  1838                          ; D_MEMTOP from HIMEM again (HIMEM+1, even)
  1839                          edmemtop:
  1840  9f7c a00800b7388500c8...	+LDD32 D_HIMEM,d0
  1841  9f89 e600d002e602       	+INC32 d0
  1842  9f8f a500               	lda d0
  1843  9f91 29feff             	and #$fffe
  1844  9f94 8500               	sta d0
  1845  9f96 a00c00a5009738c8...	+STD32 d0,D_MEMTOP
  1846  9fa3 60                 	rts
  1847                          
  1848                          ; past the line's end at A2 (a return, a line feed, or both) -> D_EDP
  1849                          edeol:
  1850  9fa4 a728               	lda [a2]
  1851  9fa6 29ff00             	and #$00ff
  1852  9fa9 f01b               	beq @s
  1853  9fab e628d002e62a       	+INC32 a2
  1854  9fb1 c90d00             	cmp #13
  1855  9fb4 d010               	bne @s
  1856  9fb6 a728               	lda [a2]
  1857  9fb8 29ff00             	and #$00ff
  1858  9fbb c90a00             	cmp #10
  1859  9fbe d006               	bne @s
  1860  9fc0 e628d002e62a       	+INC32 a2
  1861                          @s:
  1862  9fc6 a0fa07a5289738c8...	+STD32 a2,D_EDP
  1863  9fd3 60                 	rts
  1864                          
  1865                          ; an error (A) in the line of the edited text at D_EDP: shown with the line's number in
  1866                          ; the text, and on to the next line
  1867                          ederr:
  1868  9fd4 851c               	sta d7
  1869  9fd6 204c05             	jsr toplevel
  1870  9fd9 200f0e             	jsr col0
  1871  9fdc a93f00             	lda #'?'
  1872  9fdf 208f19             	jsr tk_putc
  1873  9fe2 a51c               	lda d7
  1874  9fe4 a26c1e             	ldx #errmsgs
  1875  9fe7 208d13             	jsr tk_putn
  1876  9fea 20190e             	jsr pstr
  1877  9fed 206572726f722069...	!tx " error in line ",0
  1878  9ffd 64006402           	+CLR32 d0
  1879  a001 a0dc07b7388504c8...	+LDD32 D_INGL,d1
  1880  a00e 20f20e             	jsr pint
  1881  a011 20190e             	jsr pstr
  1882  a014 206f662074686520...	!tx " of the text",0
  1883  a021 20fc0d             	jsr crlf
  1884  a024 a0fa07b7388528c8...	+LDD32 D_EDP,a2			; the rest of the line
  1885  a031 a728               -	lda [a2]
  1886  a033 29ff00             	and #$00ff
  1887  a036 f012               	beq +
  1888  a038 c90d00             	cmp #13
  1889  a03b f00d               	beq +
  1890  a03d c90a00             	cmp #10
  1891  a040 f008               	beq +
  1892  a042 e628d002e62a       	+INC32 a2
  1893  a048 80e7               	bra -
  1894  a04a 20a49f             +	jsr edeol
  1895  a04d 4c459f             	jmp edline
  1896                          
  1897                          ; an error stopped LOADTEXT while it had its file open: close it
  1898                          lsabort:
  1899  a050 a0f907b73829ff00   	+LDDB D_LSREF
  1900  a058 f013               	beq +
  1901  a05a 8514               	sta d5
  1902  a05c 6416               	stz d5+2
  1903  a05e a90000             	lda #0
  1904  a061 a0f907e2209738c2...	+STDB D_LSREF
  1905  a06a 207ea2             	jsr lsclose
  1906  a06d 60                 +	rts
  1907                          
  1908                          ; LOAD path$: replace the program with a BAS file SAVE made (as UNPACK: the variables are
  1909                          ; cleared and the files closed; a running program stops). A file of another type is a Bad
  1910                          ; file mode
  1911                          st_load:
  1912  a06e 3b                 	tsc				; 66 bytes: the path
  1913  a06f 38                 	sec
  1914  a070 e94200             	sbc #66
  1915  a073 1b                 	tcs
  1916  a074 201d94             	jsr fi_sa1
  1917  a077 205090             	jsr getpath
  1918  a07a a90a00             	lda #$0a			; GET_FILE_INFO: is it a BAS file?
  1919  a07d 8f000f00           	sta+3 FT
  1920  a081 a20100             	ldx #1
  1921  a084 20e58e             	jsr put24
  1922  a087 a9c400             	lda #$c4
  1923  a08a 20a98e             	jsr mli
  1924  a08d f003               	beq +
  1925  a08f 4cf28e             	jmp ferr
  1926  a092 af050f00           +	lda+3 FT+5
  1927  a096 29ff00             	and #$00ff
  1928  a099 c9fc00             	cmp #$fc
  1929  a09c f006               	beq +
  1930  a09e a922004ce31c       	+ERROR E_BM
  1931  a0a4 201d94             +	jsr fi_sa1
  1932  a0a7 20a6a1             	jsr lsopen
  1933  a0aa f003               	beq +
  1934  a0ac 4cf28e             	jmp ferr
  1935  a0af a90200             +	lda #2				; GET_EOF: its length -> D4
  1936  a0b2 8f000f00           	sta+3 FT
  1937  a0b6 a514               	lda d5
  1938  a0b8 e220               	+A8
  1939  a0ba 8f010f00           	sta+3 FT+1
  1940  a0be c220               	+A16
  1941  a0c0 a9d100             	lda #$d1
  1942  a0c3 20a98e             	jsr mli
  1943  a0c6 f003               	beq +
  1944  a0c8 828800             	brl @ce
  1945  a0cb af020f00           +	lda+3 FT+2
  1946  a0cf 8510               	sta d4
  1947  a0d1 af040f00           	lda+3 FT+4
  1948  a0d5 29ff00             	and #$00ff
  1949  a0d8 8512               	sta d4+2
  1950  a0da a02000b7388540c8...	+LDD32 D_TMPPTR,t0		; room for it in the free memory?
  1951  a0e7 a01c00b7388544c8...	+LDD32 D_STRTOP,t1
  1952  a0f4 38a540e5448540a5...	+SUB32 t1,t0
  1953  a101 a542c512d004a540...	+CMP32 d4,t0
  1954  a10b 9056               	bcc @om
  1955  a10d a01c00b7388528c8...	+LDD32 D_STRTOP,a2
  1956  a11a a9ca00             	lda #$ca			; READ
  1957  a11d 20daa1             	jsr lsxfer
  1958  a120 f003               	beq +
  1959  a122 4cf28e             	jmp ferr
  1960  a125 a01c00b7388528c8...+	+LDD32 D_STRTOP,a2
  1961  a132 a528851ca52a851e   	+MOV32 a2,d7
  1962  a13a 18a51c6510851ca5...	+ADD32 d4,d7			; (the pack can't go past what was read)
  1963  a147 3b                 	tsc
  1964  a148 18                 	clc
  1965  a149 694200             	adc #66
  1966  a14c 1b                 	tcs
  1967  a14d 20906c             	jsr unpackfrom
  1968  a150 4c6004             	jmp ready
  1969                          @ce:
  1970  a153 d402d400           	+PUSH32 d0			; an error with the file open: close it first
  1971  a157 207ea2             	jsr lsclose
  1972  a15a 688500688502       	+POP32 d0
  1973  a160 4cf28e             	jmp ferr
  1974                          @om:
  1975  a163 207ea2             	jsr lsclose
  1976  a166 a901004ce31c       	+ERROR E_OM
  1977                          
  1978                          ; is there room for D4.L bytes in the free memory (from D_STRTOP up to the temporary
  1979                          ; strings)? Out of memory if not
  1980                          lsroom:
  1981  a16c a02000b7388540c8...	+LDD32 D_TMPPTR,t0
  1982  a179 a01c00b7388544c8...	+LDD32 D_STRTOP,t1
  1983  a186 38a540e5448540a5...	+SUB32 t1,t0
  1984  a193 a542c512d004a540...	+CMP32 d4,t0
  1985  a19d b006               	bcs +
  1986  a19f a901004ce31c       	+ERROR E_OM
  1987  a1a5 60                 +	rts
  1988                          
  1989                          ; OPEN the counted path at A1 with the LOAD/SAVE I/O buffer -> D5 = the ref_num, D0 = the
  1990                          ; error (Z set if none)
  1991                          lsopen:
  1992  a1a6 a90300             	lda #3
  1993  a1a9 8f000f00           	sta+3 FT
  1994  a1ad a20100             	ldx #1
  1995  a1b0 20e58e             	jsr put24
  1996  a1b3 a900a48524a91700...	+LDI32 MLI_LSBUF,a1
  1997  a1bd a20400             	ldx #4
  1998  a1c0 20e58e             	jsr put24
  1999  a1c3 a9c800             	lda #$c8
  2000  a1c6 20a98e             	jsr mli
  2001  a1c9 d00e               	bne +
  2002  a1cb af070f00           	lda+3 FT+7
  2003  a1cf 29ff00             	and #$00ff
  2004  a1d2 8514               	sta d5
  2005  a1d4 6416               	stz d5+2
  2006  a1d6 a90000             	lda #0
  2007  a1d9 60                 +	rts
  2008                          
  2009                          ; READ (A = $CA) or WRITE ($CB) D4.L bytes at A2 with ref_num D5, 32K at a time, then CLOSE
  2010                          ; -> D0 = the CLOSE's error, Z set if none. Another ProDOS error (or a READ that comes up
  2011                          ; short) closes the file and is a BASIC error, or with bit 8 of A set, comes back in D0 (Z
  2012                          ; clear). Keeps D4/D5/A2
  2013                          lsxfer:
  2014  a1da 8518               	sta d6
  2015  a1dc d412d410           	+PUSH32 d4
  2016  a1e0 a528852ca52a852e   	+MOV32 a2,a3
  2017                          @l:
  2018  a1e8 a5100512           	+TST32 d4
  2019  a1ec d003               	bne +
  2020  a1ee 828700             	brl @c
  2021  a1f1 a512               +	lda d4+2
  2022  a1f3 d007               	bne @big
  2023  a1f5 a510               	lda d4
  2024  a1f7 c90080             	cmp #$8000
  2025  a1fa 9003               	bcc @n
  2026                          @big:
  2027  a1fc a90080             	lda #$8000
  2028                          @n:
  2029  a1ff 8508               	sta d2				; this piece
  2030  a201 a90400             	lda #4
  2031  a204 8f000f00           	sta+3 FT
  2032  a208 a514               	lda d5
  2033  a20a e220               	+A8
  2034  a20c 8f010f00           	sta+3 FT+1
  2035  a210 c220               	+A16
  2036  a212 a52c8524a52e8526   	+MOV32 a3,a1
  2037  a21a a20200             	ldx #2
  2038  a21d 20e58e             	jsr put24
  2039  a220 a508               	lda d2
  2040  a222 8f050f00           	sta+3 FT+5
  2041  a226 a518               	lda d6
  2042  a228 20a98e             	jsr mli
  2043  a22b d02b               	bne @e
  2044  a22d af070f00           	lda+3 FT+7
  2045  a231 f01e               	beq @eof
  2046  a233 8508               	sta d2
  2047  a235 18                 	clc
  2048  a236 652c               	adc a3
  2049  a238 852c               	sta a3
  2050  a23a a52e               	lda a3+2
  2051  a23c 690000             	adc #0
  2052  a23f 852e               	sta a3+2
  2053  a241 38                 	sec
  2054  a242 a510               	lda d4
  2055  a244 e508               	sbc d2
  2056  a246 8510               	sta d4
  2057  a248 a512               	lda d4+2
  2058  a24a e90000             	sbc #0
  2059  a24d 8512               	sta d4+2
  2060  a24f 8097               	bra @l
  2061                          @eof:
  2062  a251 a94c00             	lda #$4c			; (shorter than it said)
  2063  a254 8500               	sta d0
  2064  a256 6402               	stz d0+2
  2065                          @e:
  2066  a258 d402d400           	+PUSH32 d0
  2067  a25c 207ea2             	jsr lsclose
  2068  a25f 688500688502       	+POP32 d0
  2069  a265 a518               	lda d6
  2070  a267 290001             	and #$0100
  2071  a26a d003               	bne +
  2072  a26c 4cf28e             	jmp ferr
  2073  a26f 688510688512       +	+POP32 d4
  2074  a275 a500               	lda d0
  2075  a277 60                 	rts
  2076                          @c:
  2077  a278 688510688512       	+POP32 d4
  2078                          	; fall into lsclose
  2079                          
  2080                          ; CLOSE ref_num D5 -> D0 = the error, Z set if none
  2081                          lsclose:
  2082  a27e a90100             	lda #1
  2083  a281 8f000f00           	sta+3 FT
  2084  a285 a514               	lda d5
  2085  a287 e220               	+A8
  2086  a289 8f010f00           	sta+3 FT+1
  2087  a28d c220               	+A16
  2088  a28f a9cc00             	lda #$cc
  2089  a292 4ca98e             	jmp mli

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
    11  a295 20b642             	jsr textback			; (in a graphics mode the text wouldn't show)
    12  a298 2054a5             	jsr pgstart
    13  a29b 20b60f             	jsr peek
    14  a29e f00f               	beq @manual
    15  a2a0 a500               	lda d0
    16  a2a2 29ff00             	and #$00ff
    17  a2a5 c93a00             	cmp #':'
    18  a2a8 f005               	beq @manual
    19  a2aa c9a200             	cmp #TK_ELSE
    20  a2ad d00d               	bne @topic
    21                          @manual:
    22  a2af a9745a8520a91c00...	+LDI32 manual, a0
    23  a2b9 4c5da5             	jmp pager
    24                          @topic:
    25                          	; the topic: a keyword (a token) or a word
    26  a2bc 18a5386980018524...	+LEAD D_WORD, a1
    27  a2cb a500               	lda d0
    28  a2cd 29ff00             	and #$00ff
    29  a2d0 c98000             	cmp #$80
    30  a2d3 9032               	bcc @word
    31  a2d5 e634d002e636       	+INC32 a5
    32  a2db c9ff00             	cmp #TK_EXT
    33  a2de d012               	bne @tk
    34  a2e0 a73429ff00         	+GETC a5
    35  a2e5 8500               	sta d0
    36  a2e7 e634d002e636       	+INC32 a5
    37  a2ed 2034a5             	jsr kwname2
    38  a2f0 8003               	bra @cp
    39                          @tk:
    40  a2f2 2029a5             	jsr kwname
    41                          @cp:
    42  a2f5 a00000             	ldy #0
    43  a2f8 e220               	+A8
    44                          @cpl:
    45  a2fa b720               	lda [a0],y
    46  a2fc 9724               	sta [a1],y
    47  a2fe f003               	beq @cpe
    48  a300 c8                 	iny
    49  a301 80f7               	bra @cpl
    50                          @cpe:
    51  a303 c220               	+A16
    52  a305 8062               	bra @find
    53                          @word:
    54  a307 a73429ff00         	+GETC a5
    55  a30c 8500               	sta d0
    56  a30e c92400             	cmp #'$'
    57  a311 f014               	beq @wc
    58  a313 c92500             	cmp #'%'
    59  a316 f00f               	beq @wc
    60  a318 c92600             	cmp #'&'
    61  a31b f00a               	beq @wc
    62  a31d 201610             	jsr islabel
    63  a320 b03f               	bcs @we
    64  a322 a500               	lda d0
    65  a324 29ff00             	and #$00ff
    66                          @wc:
    67  a327 c96100             	cmp #'a'
    68  a32a 9008               	bcc @wu
    69  a32c c97b00             	cmp #'z'+1
    70  a32f b003               	bcs @wu
    71  a331 e91f00             	sbc #$20-1			; (carry clear)
    72                          @wu:
    73  a334 e220               	+A8
    74  a336 8724               	sta [a1]
    75  a338 c220               	+A16
    76  a33a e624d002e626       	+INC32 a1
    77  a340 e634d002e636       	+INC32 a5
    78  a346 18a53869a8018520...	+LEAD D_WORD+40, a0
    79  a355 a526c522d004a524...	+CMP32 a0, a1
    80  a35f 90a6               	bcc @word
    81                          @we:
    82  a361 e220               	+A8
    83  a363 a900               	lda #0
    84  a365 8724               	sta [a1]
    85  a367 c220               	+A16
    86                          @find:
    87  a369 a5348520a5368522   	+MOV32 a5, a0			; whatever else is on the statement (HELP FNX: FN)
    88  a371 202710             	jsr skipstmt
    89  a374 a5208534a5228536   	+MOV32 a0, a5
    90  a37c 18a5386980018520...	+LEAD D_WORD, a0
    91  a38b a72029ff00         	+GETC a0
    92  a390 f068               	beq @none
    93  a392 a9eea48524a91d00...	+LEAC hp_kws, a1
    94  a39c 2016a5             	jsr strsame
    95  a39f d003               	bne +
    96  a3a1 82b300             	brl @list
    97                          +
    98                          	; the help table: names, an empty name, the text
    99  a3a4 a9161c8528a91c00...	+LDI32 helptab, a2
   100                          @l:
   101  a3ae 20f7a4             	jsr hp_a2b
   102  a3b1 f047               	beq @none			; the end of the table
   103  a3b3 640c               	stz d3				; matched
   104                          @n:
   105  a3b5 20f7a4             	jsr hp_a2b
   106  a3b8 f026               	beq @ne
   107  a3ba 18a5386980018520...	+LEAD D_WORD, a0
   108  a3c9 a5288524a52a8526   	+MOV32 a2, a1
   109  a3d1 2016a5             	jsr strsame
   110  a3d4 d005               	bne @ns
   111  a3d6 a90100             	lda #1
   112  a3d9 850c               	sta d3
   113                          @ns:
   114  a3db 20fda4             	jsr hp_skip
   115  a3de 80d5               	bra @n
   116                          @ne:
   117  a3e0 e628d002e62a       	+INC32 a2			; the text
   118  a3e6 a50c               	lda d3
   119  a3e8 d005               	bne @show
   120  a3ea 20fda4             	jsr hp_skip
   121  a3ed 80bf               	bra @l
   122                          @show:
   123  a3ef a5288520a52a8522   	+MOV32 a2, a0
   124  a3f7 4c5da5             	jmp pager
   125                          @none:
   126  a3fa 20190e             	jsr pstr
   127  a3fd 4e6f2068656c7020...	!tx "No help for ",0
   128  a40a 18a5386980018520...	+LEAD D_WORD, a0
   129  a419 20480e             	jsr puts
   130  a41c 20190e             	jsr pstr
   131  a41f 2e2048454c50204b...	!tx ". HELP KEYWORDS lists what there is, HELP the manual.",13,0
   132  a456 60                 	rts
   133                          @list:
   134                          	; HELP KEYWORDS: every name in the help table, in columns
   135  a457 20190e             	jsr pstr
   136  a45a 48454c5020697320...	!tx "HELP is there for these (HELP name):",13,0
   137  a480 a9161c8528a91c00...	+LDI32 helptab, a2
   138  a48a 6410               	stz d4				; column
   139  a48c a24200             	ldx #66				; the last column a name can start in
   140  a48f 200ba5             	jsr hp_vm9
   141  a492 f003               	beq +
   142  a494 a21a00             	ldx #26
   143  a497 861c               +	stx d7
   144                          @ll:
   145  a499 20f7a4             	jsr hp_a2b
   146  a49c f04d               	beq @le
   147                          @ln:
   148  a49e 20f7a4             	jsr hp_a2b
   149  a4a1 f03d               	beq @lt
   150  a4a3 a5288520a52a8522   	+MOV32 a2, a0
   151  a4ab a51c               	lda d7				; a new row?
   152  a4ad c510               	cmp d4
   153  a4af b005               	bcs @lp
   154  a4b1 20fc0d             	jsr crlf
   155  a4b4 6410               	stz d4
   156                          @lp:
   157  a4b6 20480e             	jsr puts
   158                          @lsk:
   159  a4b9 e610               	inc d4
   160  a4bb 20f7a4             	jsr hp_a2b
   161  a4be 08                 	php
   162  a4bf e628d002e62a       	+INC32 a2
   163  a4c5 28                 	plp
   164  a4c6 d0f1               	bne @lsk
   165                          @lpad:
   166  a4c8 a510               	lda d4				; to the next 13 column stop
   167                          @lm:
   168  a4ca c90d00             	cmp #13
   169  a4cd 9005               	bcc @lr
   170  a4cf e90d00             	sbc #13
   171  a4d2 80f6               	bra @lm
   172                          @lr:
   173  a4d4 c90000             	cmp #0
   174  a4d7 f0c5               	beq @ln
   175  a4d9 20010e             	jsr space
   176  a4dc e610               	inc d4
   177  a4de 80e8               	bra @lpad
   178                          @lt:
   179  a4e0 e628d002e62a       	+INC32 a2			; skip the text
   180  a4e6 20fda4             	jsr hp_skip
   181  a4e9 80ae               	bra @ll
   182                          @le:
   183  a4eb 4cfc0d             	jmp crlf
   184                          
   185                          hp_kws:
   186  a4ee 4b4559574f524453...	!tx "KEYWORDS",0
   187                          
   188                          ; A = the byte at A2 (Z set if it's 0)
   189                          hp_a2b:
   190  a4f7 a728               	lda [a2]
   191  a4f9 29ff00             	and #$00ff
   192  a4fc 60                 	rts
   193                          
   194                          ; move A2 past the zero that ends the string at A2
   195                          hp_skip:
   196  a4fd a728               	lda [a2]
   197  a4ff e628d002e62a       	+INC32 a2
   198  a505 29ff00             	and #$00ff
   199  a508 d0f3               	bne hp_skip
   200  a50a 60                 	rts
   201                          
   202                          ; Z set if IO_VIDMODE is 9 (80 columns)
   203                          hp_vm9:
   204  a50b e220               	+A8
   205  a50d af20fc1b           	lda IO_VIDMODE
   206  a511 c909               	cmp #9
   207  a513 c220               	+A16
   208  a515 60                 	rts
   209                          
   210                          ; are the zero terminated strings at A0 and A1 the same? Z set if so. keeps A2
   211                          ; (A0 and A1 are kept too)
   212                          strsame:
   213  a516 a00000             	ldy #0
   214  a519 e220               	+A8
   215                          @l:
   216  a51b b720               	lda [a0],y
   217  a51d d724               	cmp [a1],y
   218  a51f d005               	bne @r
   219  a521 c8                 	iny
   220  a522 c900               	cmp #0
   221  a524 d0f5               	bne @l
   222                          @r:
   223  a526 c220               	+A16
   224  a528 60                 	rts
   225                          
   226                          ; the name of token D0 -> A0
   227                          kwname:
   228  a529 a500               	lda d0
   229  a52b 297f00             	and #$7f
   230  a52e aa                 	tax
   231  a52f a09a14             	ldy #kwtab
   232  a532 800a               	bra hp_kwn
   233                          ; the name of two byte token D0 (the TX_ number) -> A0
   234                          kwname2:
   235  a534 a500               	lda d0
   236  a536 29ff00             	and #$ff
   237  a539 3a                 	dec
   238  a53a aa                 	tax
   239  a53b a0a513             	ldy #kwtab2
   240                          ; A0 = the address of string X (from 0) of the table at Y (in the code bank)
   241                          hp_kwn:
   242  a53e ca                 	dex
   243  a53f 300b               	bmi @d
   244                          @s:
   245  a541 b90000             	lda+2 0,y
   246  a544 c8                 	iny
   247  a545 29ff00             	and #$00ff
   248  a548 d0f7               	bne @s
   249  a54a 80f2               	bra hp_kwn
   250                          @d:
   251  a54c 8420               	sty a0
   252  a54e a91d00             	lda #CB >> 16
   253  a551 8522               	sta a0+2
   254  a553 60                 	rts
   255                          
   256                          ; the pager: start counting rows (D_PGROW) for a new piece of text
   257                          pgstart:
   258  a554 a90000             	lda #0
   259  a557 a064079738         	+STD D_PGROW
   260  a55c 60                 	rts
   261                          
   262                          ; print the text at A0 (lines end with 10, the text with 0), word wrapped to the screen
   263                          ; width (a long line's next lines keep its indent), stopping every screenful for a key:
   264                          ; space goes on, anything else stops
   265                          pager:
   266  a55d a5208528a522852a   	+MOV32 a0, a2
   267  a565 a24f00             	ldx #79				; the width we fill (one less than the screen's)
   268  a568 200ba5             	jsr hp_vm9
   269  a56b f003               	beq +
   270  a56d a22700             	ldx #39
   271  a570 8614               +	stx d5
   272                          @line:
   273  a572 20f7a4             	jsr hp_a2b
   274  a575 d001               	bne +
   275  a577 60                 	rts
   276                          +
   277                          	; the indent
   278  a578 6410               	stz d4
   279                          @in:
   280  a57a 20f7a4             	jsr hp_a2b
   281  a57d c92000             	cmp #' '
   282  a580 d00a               	bne @ie
   283  a582 e628d002e62a       	+INC32 a2
   284  a588 e610               	inc d4
   285  a58a 80ee               	bra @in
   286                          @ie:
   287  a58c a514               	lda d5
   288  a58e 4a                 	lsr
   289  a58f c510               	cmp d4				; at most half the width
   290  a591 b002               	bcs @is
   291  a593 8510               	sta d4
   292                          @is:
   293  a595 a510               	lda d4
   294  a597 850c               	sta d3				; column
   295  a599 202fa6             	jsr @indent
   296                          @w:
   297                          	; spaces before the next word
   298  a59c 6404               	stz d1
   299                          @sp:
   300  a59e 20f7a4             	jsr hp_a2b
   301  a5a1 c92000             	cmp #' '
   302  a5a4 d00a               	bne @wl
   303  a5a6 e628d002e62a       	+INC32 a2
   304  a5ac e604               	inc d1
   305  a5ae 80ee               	bra @sp
   306                          @wl:
   307                          	; the word's length
   308  a5b0 a00000             	ldy #0
   309                          @wlc:
   310  a5b3 b728               	lda [a2],y
   311  a5b5 29ff00             	and #$00ff
   312  a5b8 f00d               	beq @wle
   313  a5ba c90a00             	cmp #10
   314  a5bd f008               	beq @wle
   315  a5bf c92000             	cmp #' '
   316  a5c2 f003               	beq @wle
   317  a5c4 c8                 	iny
   318  a5c5 80ec               	bra @wlc
   319                          @wle:
   320  a5c7 8408               	sty d2
   321  a5c9 98                 	tya
   322  a5ca f04c               	beq @eol			; the end of the line
   323  a5cc 18                 	clc
   324  a5cd 650c               	adc d3
   325  a5cf 6504               	adc d1
   326  a5d1 c514               	cmp d5
   327  a5d3 f016               	beq @fit
   328  a5d5 9014               	bcc @fit
   329  a5d7 a50c               	lda d3				; doesn't fit: on the next line (unless it's the first word)
   330  a5d9 c510               	cmp d4
   331  a5db f00e               	beq @fit
   332  a5dd 203fa6             	jsr @nl
   333  a5e0 304c               	bmi @stop
   334  a5e2 a510               	lda d4
   335  a5e4 850c               	sta d3
   336  a5e6 202fa6             	jsr @indent
   337  a5e9 6404               	stz d1
   338                          @fit:
   339  a5eb a50c               	lda d3
   340  a5ed 18                 	clc
   341  a5ee 6504               	adc d1
   342  a5f0 850c               	sta d3
   343                          @fs:
   344  a5f2 a504               	lda d1
   345  a5f4 f007               	beq @fw
   346  a5f6 c604               	dec d1
   347  a5f8 20010e             	jsr space
   348  a5fb 80f5               	bra @fs
   349                          @fw:
   350  a5fd a50c               	lda d3
   351  a5ff 18                 	clc
   352  a600 6508               	adc d2
   353  a602 850c               	sta d3
   354                          @fc:
   355  a604 20f7a4             	jsr hp_a2b
   356  a607 8500               	sta d0
   357  a609 e628d002e62a       	+INC32 a2
   358  a60f 205f0d             	jsr putc
   359  a612 c608               	dec d2
   360  a614 d0ee               	bne @fc
   361  a616 8084               	bra @w
   362                          @eol:
   363  a618 20f7a4             	jsr hp_a2b
   364  a61b c90a00             	cmp #10
   365  a61e d006               	bne @el
   366  a620 e628d002e62a       	+INC32 a2
   367                          @el:
   368  a626 203fa6             	jsr @nl
   369  a629 3003               	bmi @stop
   370  a62b 8244ff             	brl @line
   371                          @stop:
   372  a62e 60                 	rts
   373                          ; the indent: D4 spaces
   374                          @indent:
   375  a62f a510               	lda d4
   376  a631 8500               	sta d0
   377                          @ii:
   378  a633 a500               	lda d0
   379  a635 f007               	beq @ir
   380  a637 c600               	dec d0
   381  a639 20010e             	jsr space
   382  a63c 80f5               	bra @ii
   383                          @ir:
   384  a63e 60                 	rts
   385                          ; a new line, and a pause when the screen is full. N set if the reader wants to stop
   386                          @nl:
   387  a63f 20fc0d             	jsr crlf
   388  a642 a90100             	lda #1
   389  a645 8500               	sta d0
   390  a647 6402               	stz d0+2
   391                          	; (falls into pgrows)
   392                          
   393                          ; D0 more rows have been printed: pause if that fills the screen. N set (D0 = -1) if
   394                          ; the reader wants to stop. keeps D1-D7/A0-A6
   395                          pgrows:
   396  a649 a06407b738         	+LDD D_PGROW
   397  a64e 18                 	clc
   398  a64f 6500               	adc d0
   399  a651 9738               	sta [a6],y
   400  a653 a22100             	ldx #33				; rows before a pause
   401  a656 200ba5             	jsr hp_vm9
   402  a659 f003               	beq +
   403  a65b a21000             	ldx #16
   404  a65e a06407b738         +	+LDD D_PGROW			; (doesn't change X)
   405  a663 8600               	stx d0
   406  a665 c500               	cmp d0
   407  a667 9047               	bcc pg_ok
   408  a669 a90000             	lda #0
   409  a66c 9738               	sta [a6],y
   410                          ; "-- press space for more --": N set (D0 = -1) if a key other than space was pressed
   411                          pgpause:
   412  a66e d422d420           	+PUSH32 a0
   413  a672 a9c0a68520a91d00...	+LEAC pg_more, a0
   414  a67c 20480e             	jsr puts
   415  a67f 20f80e             	jsr getkey
   416  a682 d400               	pei (d0)
   417  a684 a9c0a68520a91d00...	+LEAC pg_more, a0		; rub the prompt out
   418                          @rub:
   419  a68e a72029ff00         	+GETC a0
   420  a693 f00b               	beq @rd
   421  a695 20190e             	jsr pstr
   422  a698 08200800           	!tx 8," ",8,0
   423  a69c e620               	inc a0
   424  a69e 80ee               	bra @rub
   425                          @rd:
   426  a6a0 fa                 	plx
   427  a6a1 688520688522       	+POP32 a0
   428  a6a7 8a                 	txa
   429  a6a8 29ff00             	and #$00ff
   430  a6ab c92000             	cmp #' '
   431  a6ae d008               	bne pg_no
   432                          pg_ok:
   433  a6b0 6400               	stz d0
   434  a6b2 6402               	stz d0+2
   435  a6b4 a90000             	lda #0
   436  a6b7 60                 	rts
   437                          pg_no:
   438  a6b8 a9ffff             	lda #$ffff
   439  a6bb 8500               	sta d0
   440  a6bd 8502               	sta d0+2
   441  a6bf 60                 	rts
   442                          pg_more:
   443  a6c0 2d2d207072657373...	!tx "-- press space for more --",0

; ******** Source: b816.a
    35                          	; HELP
    36                          
    37                          codeend
    38                          !if codeend > $10000 {
    39                          	!error "the code doesn't fit in bank $1D"
    40                          }
