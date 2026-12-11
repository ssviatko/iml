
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
    25                          IO_VIDBUSY = IO+$22	; $80 while the console draws a frame
    26                          IO_VIDCON = IO+$23	; $80 if a console that draws the screen is there
    27                          IO_TICKS = IO+$24	; 2 bytes: 60 a second
    28                          IO_BLIT = IO+$70	; the blitter (docs/accelerators.md): write to start it
    29                          IO_SPRON = IO+$7e	; $80: the sprites on
    30                          IO_SPRTAB = IO+$80	; 4 bytes: the sprite table's address
    31                          IO_LAYER = IO+$84	; 4 bytes: the tile layer's parameter block (0: none)
    32                          IO_CLOCK_EPOCH = IO+$a0	; 8 bytes, little endian: seconds since 1970 (UTC)
    33                          IO_CLOCK_MS = IO+$a8	; 2 bytes: milliseconds
    34                          IO_CLOCK_HOUR = IO+$aa
    35                          IO_CLOCK_MINUTE = IO+$ab
    36                          IO_CLOCK_SECOND = IO+$ac
    37                          IO_CLOCK_MONTH = IO+$ad	; 0-11
    38                          IO_CLOCK_DOM = IO+$ae
    39                          IO_CLOCK_YEAR = IO+$af	; 2 bytes
    40                          IO_CLOCK_DOW = IO+$b1	; 0-6, Sunday = 0
    41                          IO_CLOCK_UPDATE = IO+$b2	; write: read the clock into the above
    42                          IO_SND_REG_WRITE = IO+$101	; the sound (docs/audio.md), for BEEP: write a voice
    43                          IO_SND_REG = IO+$102	; 4 bytes: a register's value
    44                          IO_SND_REG_SELECT = IO+$106	; the register
    45                          IO_SND_TRIGGER = IO+$107	; write a voice: it starts
    46                          IO_SND_OFF = IO+$109	; write a voice: it stops
    47                          IO_SND_ON = IO+$111	; $80: sound on
    48                          IO_SND_MIX = IO+$128	; the mix: the voices' sum / 2^n
    49                          BEEPVOICE = 31	; BEEP's voice
    50                          
    51                          MLI_ENTRY = $1010	; the ProDOS 8 MLI in ROM (docs/mli.md): D6.B call, A6 table
    52                          MLI_FILER = $1018	; the ROM filer's command line (returns when it quits)
    53                          MLI_CATALOG = $1020	; print a catalog: A0 = counted path (0 = the prefix)
    54                          EDVEC = $1028	; the screen editor (docs/editor.md): JMP abs.l, A6 = its table
    55                          MLI_FBUFS = $178000	; the I/O buffers of files #1-#8, 1024 bytes each
    56                          MLI_LSBUF = $17a400	; the I/O buffer of LOAD and SAVE
    57                          MLI_LTBUF = $17a800	; LOADTEXT: a line of the file (2048 bytes)
    58                          LTMAX = 2047	; (the longest line LOADTEXT takes)
    59                          BASTOP = MLI_FBUFS	; BASIC's memory (blocks, packs, listings) ends here: the
    60                          					; file, filer and LOAD/SAVE buffers are above it
    61                          
    62                          FP_INIT = IO+$40	; FP commands: bit 6 = 0 FACC / 1 FARG, $20 = 80 bit
    63                          FP_MUL = IO+$42
    64                          FP_DIV = IO+$43
    65                          FP_ADD = IO+$44
    66                          FP_SUB = IO+$45
    67                          FP_LN = IO+$46
    68                          FP_ILOAD = IO+$47
    69                          FP_EXP = IO+$49
    70                          FP_SIN = IO+$4a
    71                          FP_COS = IO+$4b
    72                          FP_TAN = IO+$4c
    73                          FP_ATN = IO+$4d
    74                          FP_POW = IO+$4e
    75                          FP_CMP = IO+$4f
    76                          FP_FROMA = IO+$50
    77                          FP_TOA = IO+$51
    78                          FP_FUNC = IO+$52	; low bits: 0 log10 1 sqrt 2 abs 3 neg 4 floor 5 ceil 6 trunc 7 round 8 asin 9 acos
    79                          FP_CLASS = IO+$53	; FPCOND: 1 zero, 2 negative, $10 NaN, $20 infinite
    80                          FP_ISAVEC = IO+$54	; to FPINT, FPCOND $20 if out of range
    81                          FP_TOAF = IO+$55	; fixed point text, low bits = decimals
    82                          FP_TOAE = IO+$56	; exponent text
    83                          FPCOND = $1bfcbf
    84                          FPASCII = $1bfcc0
    85                          FPINT = $1bfcd8
    86                          FPACC = $1bfce0
    87                          FPARG = $1bfcf0
    88                          X = $20	; extended (80 bit) operation on FACC
    89                          XA = $60	; extended operation on FARG
    90                          
    91                          BRKKEY = 26	; Ctrl-Z stops a program (Ctrl-C belongs to tconsole)
    92                          DEF_LOMEM = $10000
    93                          DEF_HIMEM = $16ffff
    94                          RAMTOP = $180000	; video memory starts here
    95                          X1CEND = $200000	; the end of memory (UNPACK can read the ROM too)
    96                          
    97                          ; ---------------------------------------------------------------- internal variables (at LOMEM, A6)
    98                          
    99                          D_MAGIC = 0
   100                          D_LOMEM = 4	; where this block was set up (checked by the warm start)
   101                          D_HIMEM = 8	; HIMEM as given (last usable byte)
   102                          D_MEMTOP = 12	; HIMEM+1, even: the variable table grows down from here
   103                          D_PRGEND = 16	; the zero word that ends the program
   104                          D_VARBOT = 20	; bottom of the variable table
   105                          D_STRBOT = 24	; string heap: start
   106                          D_STRTOP = 28	; string heap: next free byte
   107                          D_TMPPTR = 32	; temporary strings: grow down from VARBOT, reset every statement
   108                          D_GARBAGE = 36	; bytes of dead strings in the heap
   109                          D_CURLIN = 40	; line being run (D_DIRBUF for a direct command)
   110                          D_STMT = 44	; start of the statement being run
   111                          D_CSP = 48	; control stack pointer (grows down)
   112                          D_DATLIN = 52	; READ position: line,
   113                          D_DATPTR = 56	; and text pointer
   114                          D_CONTLIN = 60	; CONT: line,
   115                          D_CONTPTR = 64	; and text pointer (0 = can't continue)
   116                          D_GCROOT = 68	; garbage collection: one more string pointer to update
   117                          D_FORVAR = 72	; FOR: variable address
   118                          D_INSAVE = 76	; INPUT: start of the statement, to redo it
   119                          D_SWDEFP = 80	; SWITCH: DEFAULT text pointer (0 = none),
   120                          D_SWDEFL = 84	; and line
   121                          D_SLIF = 88	; .b running the THEN part of a one line IF
   122                          D_TRACE = 89	; .b TRON
   123                          D_DATIN = 90	; .b READ: 0 = find a DATA statement, 1 = at its first item, 2 = after an item
   124                          D_FORKIND = 92	; .w FOR: variable kind
   125                          D_NAMELEN = 94	; .w name just parsed
   126                          D_NAME = 96	; 32 bytes
   127                          D_VA = 128	; value accumulator (16 bytes)
   128                          D_VB = 144	; left operand
   129                          D_VC = 160	; scratch value
   130                          D_VZERO = 176	; 16 zero bytes: the value of a missing array element
   131                          D_SWVAL = 192	; SWITCH value
   132                          D_FORLIM = 208	; FOR limit
   133                          D_FORSTEP = 224	; FOR step
   134                          D_WORK = 240	; 8 bytes
   135                          D_NUMBUF = 256	; 64 bytes: number to text
   136                          D_SCRATCH = 320	; 64 bytes: text to number
   137                          D_WORD = 384	; 64 bytes: keyword being crunched
   138                          D_GARG = 448	; 8 longs: graphics statement arguments
   139                          D_GCNT = 480	; .w how many
   140                          D_GRCOLOR = 482	; .w GRCOLOR
   141                          D_GW = 484	; .w screen width in pixels
   142                          D_GH = 486	; .w height
   143                          D_GROW = 488	; .w bytes per row
   144                          D_GDEEP = 490	; .b 1 = 4096 colors (2 bytes per pixel)
   145                          D_SPRAREA = 492	; the sprite area: its start,
   146                          D_SPRLEN = 496	; and length
   147                          D_PMLO = 500	; ?Protected memory: what's in the way, from,
   148                          D_PMHI = 504	; to,
   149                          D_PMWHAT = 508	; and its name
   150                          D_INBUF = 512	; 256 bytes: input line
   151                          D_ONERR = 1800	; ON ERROR GOTO line
   152                          D_ERRLIN = 1804	; the line (pointer) of the last trapped error
   153                          D_ERRSTMT = 1808	; and its statement
   154                          D_FNFRAME = 1812	; the innermost FN call's parameters (0 = none)
   155                          D_UFMT = 1816	; PRINT USING: the format,
   156                          D_UFLEN = 1820	; its length,
   157                          D_UPOS = 1824	; where we are in it
   158                          D_ERRNUM = 1828	; ERR
   159                          D_ERRLINE = 1832	; ERL
   160                          D_ERRCODE = 1836	; .w the error (our number)
   161                          D_ONERRF = 1838	; .b ON ERROR is set
   162                          D_INERR = 1839	; .b running an error handler
   163                          D_UNL = 1840	; .b PRINT USING: no new line at the end
   164                          D_UTYPE = 1841	; .b field: 1 number, 2 !, 3 \ \, 4 &
   165                          D_UBEF = 1842	; .w positions before the point
   166                          D_UDIG = 1844	; .w # positions before the point
   167                          D_UDEC = 1846	; .w digits after the point
   168                          D_UPT = 1848	; .b there is a point
   169                          D_UCOMMA = 1849	; .b commas
   170                          D_UPLUS = 1850	; .b leading +
   171                          D_UTRAIL = 1851	; .b trailing sign: 1 -, 2 +
   172                          D_USTAR = 1852	; .b ** fill
   173                          D_UDOLLAR = 1853	; .b $
   174                          D_UEXP = 1854	; .b ^^^^
   175                          D_UWID = 1856	; .w \ \ width
   176                          D_RNEW = 1860	; RENUM: new first number,
   177                          D_RFROM = 1864	; from this old line,
   178                          D_RSTEP = 1868	; step
   179                          D_LBLCNT = 1872	; .w labels in the cache
   180                          D_LBLOK = 1874	; .b 0 = no cache, 1 = all labels in it, 2 = too many for it
   181                          D_STMTSP = 1876	; the stack pointer each statement starts with
   182                          D_TMPBASE = 1880	; temporary strings start here (0 = at VARBOT)
   183                          D_GCFLOOR = 1884	; garbage collection leaves the heap below this alone (0 = none)
   184                          D_CALLFR = 1888	; the innermost multi-line FN/PROC call's frame (0 = none)
   185                          D_PGROW = 1892	; .w HELP's pager: rows since the last pause
   186                          D_GRAD = 1894	; .b drawing a gradient: pset works out each pixel's color
   187                          D_GDX = 1896	; gradient: the change along x (fixed point, 4096 = 1)
   188                          D_GDY = 1898	; .w and along y
   189                          D_GMIN = 1924	; the value at the start color (64 bits)
   190                          D_GRANGE = 1932	; from there to the end color (64 bits)
   191                          D_ECX = 1940	; big ellipses: the middle x (a float, 10 bytes),
   192                          D_ECY = 1952	; the middle y,
   193                          D_EA = 1964	; half the width,
   194                          D_EB = 1976	; half the height,
   195                          D_ET = 1988	; and a scratch value
   196                          D_OUTPTR = 2000	; when not 0, putc writes here instead (MLIST)
   197                          D_INGP = 2004	; INGEST: where it is in the text,
   198                          D_INGN = 2008	; lines taken in,
   199                          D_INGL = 2012	; and the text line it's on
   200                          D_FREF = 2016	; 8 bytes: files #1-#8: the ProDOS ref_num (0 = not open)
   201                          D_FMODE = 2024	; 8 bytes: 0 closed, 1 INPUT, 2 OUTPUT or APPEND; bit 7 (INPUT):
   202                          					; the last line ended with a CR (a LF next is skipped)
   203                          D_FCOL = 2032	; 8 bytes: the column PRINT # is at in each file (stops at 255)
   204                          D_FOUT = 2040	; .b putc writes to this file (1-8; PRINT #, WRITE #), 0 = screen
   205                          D_LSREF = 2041	; .b LOADTEXT's file (its ref_num) while it reads it, else 0
   206                          D_EDP = 2042	; EDIT: where it is in the edited text (0 = not taking it in)
   207                          					; (2046-2047 free)
   208                          D_GSHIFT = 1908	; .w shift that brings the range under 65536
   209                          D_GRNG16 = 1910	; .w the range shifted
   210                          D_GC1 = 1912	; 3 bytes: the start color's red, green, blue
   211                          D_GDR = 1916	; .w end - start: red
   212                          D_GDG = 1918	; .w green
   213                          D_GDB = 1920	; .w blue
   214                          D_NODITHER = 1922	; .b DITHER 0 (zero, the start: gradients are dithered)
   215                          D_CRUNCH = 768	; 512 bytes: crunched program line
   216                          D_DIRBUF = 1280	; a direct command as a line: length, $ffff, text, then a zero word
   217                          D_CSTBOT = 2048	; control stack
   218                          D_CSTTOP = 10240
   219                          D_LBLTAB = 10240	; label cache: LBLMAX entries of LB_SIZE
   220                          D_SIZE = 16384	; the program starts here
   221                          
   222                          ; label cache entries (built when a label is first looked up, dropped when the program
   223                          ; or the variables are cleared)
   224                          LB_NAME = 0	; the name, in the program text (after the *)
   225                          LB_LINE = 4	; the line it starts
   226                          LB_HASH = 8	; .w
   227                          LB_LEN = 10	; .w
   228                          LB_SIZE = 12
   229                          LBLMAX = (D_SIZE-D_LBLTAB)/LB_SIZE
   230                          
   231                          MAXLINE = 500	; crunched line length limit
   232                          
   233                          ; an FN call's parameters, on the stack: entries are laid out like variables
   234                          FN_PREV = 0	; the call outside this one
   235                          FN_CNT = 4	; .w parameters
   236                          FN_KIND = 6	; .w the function's kind
   237                          FN_CALLER = 8	; the caller's text pointer
   238                          FN_EXPR = 12	; the definition's expression
   239                          FN_ENT = 16
   240                          FN_ESIZE = 56	; size.l, kind.b, namelen.b, name (32), data (16)
   241                          FN_MAX = 8
   242                          FN_SIZE = FN_ENT+FN_MAX*FN_ESIZE
   243                          
   244                          ; a program line: length.w (whole line, even), number.l, the crunched text, a zero
   245                          LNUM = 2	; offset of the line number
   246                          LH = 6	; offset of the text
   247                          DIRECT = $ffffffff	; the line number of a direct command
   248                          
   249                          ; values: a 16 byte block. +0 type.w, +4 data: int64 (hi.l, lo.l), 80 bit float (Intel
   250                          ; byte order, 10 bytes), or string (pointer.l, length.l)
   251                          T_INT = 1
   252                          T_FLT = 2
   253                          T_STR = 3
   254                          
   255                          ; variable kinds (the suffix): %, &, none, $. Bit 7 set = array
   256                          K_INT = 1	; 32 bit integer (4 bytes)
   257                          K_LONG = 2	; 64 bit integer (8 bytes)
   258                          K_FLT = 3	; 80 bit float (10 bytes)
   259                          K_STR = 4	; string descriptor: pointer.l, length.l (8 bytes)
   260                          
   261                          ; variable table entry: size.l, kind.b, namelen.b, name (padded to even), data
   262                          ; array data: ndims.w, count.l * ndims, elements
   263                          ; string heap block: owner.l (the descriptor), length.l, the characters (padded to even)
   264                          
   265                          ; control stack frames
   266                          FRAME = 52
   267                          F_FOR = 1
   268                          F_GOSUB = 2
   269                          F_WHILE = 3
   270                          F_REPEAT = 4
   271                          F_CALL = 5	; a multi-line FN/PROC is running (RETURN, NEXT, FOR stop here)
   272                          FR_TYPE = 0	; .w
   273                          FR_KIND = 2	; .w FOR: variable kind
   274                          FR_VAR = 4	; FOR: variable address
   275                          FR_LINE = 8
   276                          FR_TEXT = 12
   277                          FR_LIMIT = 16	; FOR: limit value (16)
   278                          FR_STEP = 32	; FOR: step value (16)
   279                          FR_SLIF = 48	; .b
   280                          
   281                          ; operators for binop
   282                          OP_ADD = 1
   283                          OP_SUB = 2
   284                          OP_MUL = 3
   285                          OP_DIV = 4
   286                          OP_IDIV = 5
   287                          OP_MOD = 6
   288                          OP_POW = 7
   289                          OP_AND = 8
   290                          OP_OR = 9
   291                          OP_XOR = 10
   292                          OP_REL = 16	; relational: OP_REL + mask of 1 = equal, 2 = less, 4 = greater
   293                          OP_EQ = OP_REL+1
   294                          OP_LT = OP_REL+2
   295                          OP_LE = OP_REL+3
   296                          OP_GT = OP_REL+4
   297                          OP_GE = OP_REL+5
   298                          OP_NE = OP_REL+6
   299                          
   300                          ; error numbers (index into errmsgs)
   301                          E_SN = 0	; syntax
   302                          E_OM = 1	; out of memory
   303                          E_US = 2	; undefined statement (line)
   304                          E_TM = 3	; type mismatch
   305                          E_OV = 4	; overflow
   306                          E_DZ = 5	; division by zero
   307                          E_FC = 6	; illegal function call
   308                          E_NF = 7	; NEXT without FOR
   309                          E_RG = 8	; RETURN without GOSUB
   310                          E_OD = 9	; out of data
   311                          E_BS = 10	; bad subscript
   312                          E_DD = 11	; redimensioned array
   313                          E_LS = 12	; string too long
   314                          E_CN = 13	; can't continue
   315                          E_ST = 14	; formula too complex
   316                          E_WW = 15	; WEND without WHILE
   317                          E_UR = 16	; UNTIL without REPEAT
   318                          E_WH = 17	; WHILE without WEND
   319                          E_IF = 18	; IF without ENDIF
   320                          E_SW = 19	; SWITCH without ENDSWITCH
   321                          E_LL = 20	; line too long
   322                          E_UF = 21	; undefined function
   323                          E_RW = 22	; RESUME without error
   324                          E_UP = 23	; unprintable error (ERROR n with a number BASIC doesn't use)
   325                          E_ID = 24	; illegal direct
   326                          E_UL = 25	; undefined label
   327                          E_AN = 26	; array not dimensioned
   328                          E_DF = 27	; DEF without END FN/END PROC
   329                          E_EF = 28	; END FN without RETURN
   330                          E_EP = 29	; END PROC without PROC
   331                          E_NP = 30	; not a packed program (or a damaged one)
   332                          E_PV = 31	; packed by a different version of BASIC
   333                          E_BN = 32	; bad file number (not 1-8, or not open)
   334                          E_FNF = 33	; file not found
   335                          E_BM = 34	; bad file mode (INPUT # from an output file, ...)
   336                          E_AO = 35	; file already open
   337                          E_IO = 36	; device I/O error (and any other ProDOS error)
   338                          E_FE = 37	; file already exists
   339                          E_DK = 38	; disk full
   340                          E_IE = 39	; input past end
   341                          E_NM = 40	; bad file name
   342                          E_TF = 41	; too many files
   343                          E_DU = 42	; device unavailable
   344                          E_PD = 43	; permission denied
   345                          E_PN = 44	; path not found
   346                          E_PM = 45	; protected memory (D_PMWHAT, D_PMLO, D_PMHI say what)
   347                          E_LAST = 45	; the last error number
   348                          
   349                          ; ---------------------------------------------------------------- tokens
   350                          
   351                          TK_END = $80	; statements, in the order of stmttab
   352                          TK_FOR = $81
   353                          TK_NEXT = $82
   354                          TK_DATA = $83
   355                          TK_INPUT = $84
   356                          TK_DIM = $85
   357                          TK_READ = $86
   358                          TK_LET = $87
   359                          TK_GOTO = $88
   360                          TK_RUN = $89
   361                          TK_IF = $8a
   362                          TK_RESTORE = $8b
   363                          TK_GOSUB = $8c
   364                          TK_RETURN = $8d
   365                          TK_REM = $8e
   366                          TK_STOP = $8f
   367                          TK_ON = $90
   368                          TK_POKE = $91
   369                          TK_PRINT = $92
   370                          TK_CONT = $93
   371                          TK_LIST = $94
   372                          TK_CLEAR = $95
   373                          TK_NEW = $96
   374                          TK_CLS = $97
   375                          TK_LOCATE = $98
   376                          TK_COLOR = $99
   377                          TK_WHILE = $9a
   378                          TK_WEND = $9b
   379                          TK_REPEAT = $9c
   380                          TK_UNTIL = $9d
   381                          TK_SWITCH = $9e
   382                          TK_CASE = $9f
   383                          TK_DEFAULT = $a0
   384                          TK_ENDSWITCH = $a1
   385                          TK_ELSE = $a2
   386                          TK_ENDIF = $a3
   387                          TK_CALL = $a4
   388                          TK_MONITOR = $a5
   389                          TK_BYE = $a6
   390                          TK_DELETE = $a7
   391                          TK_RANDOMIZE = $a8
   392                          TK_TRON = $a9
   393                          TK_TROFF = $aa
   394                          TK_LINE = $ab
   395                          TK_APOS = $ac	; ' (a REM)
   396                          TK_LOMEM = $ad
   397                          TK_HIMEM = $ae
   398                          TK_GR = $af
   399                          TK_TEXT = $b0
   400                          TK_GRCLS = $b1
   401                          TK_PLOT = $b2
   402                          TK_GRCOLOR = $b3
   403                          TK_RECTANGLE = $b4
   404                          TK_CIRCLE = $b5
   405                          TK_FILLRECT = $b6
   406                          TK_FILLCIRCLE = $b7
   407                          TK_DEF = $b8
   408                          TK_SWAP = $b9
   409                          TK_RENUM = $ba
   410                          TK_RESUME = $bb
   411                          TK_ERROR = $bc
   412                          TK_ELSEIF = $bd
   413                          TK_LABELS = $be
   414                          TK_ARRAYS = $bf
   415                          TK_PROC = $c0
   416                          TK_LASTST = $c0	; last statement token
   417                          TK_THEN = $c1	; other keywords
   418                          TK_TO = $c2
   419                          TK_STEP = $c3
   420                          TK_AND = $c4
   421                          TK_OR = $c5
   422                          TK_XOR = $c6
   423                          TK_NOT = $c7
   424                          TK_MOD = $c8
   425                          TK_TAB = $c9
   426                          TK_SPC = $ca
   427                          TK_USING = $cb
   428                          TK_FN = $cc
   429                          TK_FIRSTFN = $cd	; functions, in the order of fntab
   430                          TK_EXT = $ff	; a two byte token: $ff, then TX_... (1-32, so it never
   431                          					; looks like another token, a quote, a colon or an end of line)
   432                          TX_TIMEGET = 1	; the statement
   433                          TX_FIRSTFN = 2	; then functions, in the order of fntab2
   434                          TX_LASTFN = 11
   435                          TX_HELP = 12	; a statement
   436                          TX_PACK = 13	; a statement
   437                          TX_UNPACK = 14	; a statement
   438                          TX_GRADRECT = 15	; a statement
   439                          TX_GRADCIRCLE = 16	; a statement
   440                          TX_DITHER = 17	; a statement
   441                          TX_DRAWTEXT = 18	; a statement
   442                          TX_TEXTWIDTH = 19	; a function
   443                          TX_MLIST = 20	; a statement
   444                          TX_INGEST = 21	; a statement
   445                          TX_OPEN = 22	; statements: files (OPEN ... RMDIR, in the order of fsttab)
   446                          TX_CLOSE = 23
   447                          TX_WRITE = 24
   448                          TX_KILL = 25
   449                          TX_NAME = 26
   450                          TX_PREFIX = 27
   451                          TX_CATALOG = 28
   452                          TX_FILER = 29
   453                          TX_MKDIR = 30
   454                          TX_RMDIR = 31
   455                          TX_SLEEP = 32	; a statement (32: a space, never a quote, colon or token)
   456                          ; the sprites: 33, then 35-54 (34 is a quote: never used, a dummy in kwtab2). Up to 57:
   457                          ; never a quote, a colon, a zero or a token, so the scanners that step over a line byte by
   458                          ; byte (skipstmt and the rest) aren't fooled
   459                          TX_SPRITES = 33	; a statement
   460                          TX_SPRITE = 35	; statements, in the order of sprstab
   461                          TX_LOADSHAPES = 44
   462                          TX_SAVESHAPES = 45
   463                          TX_FRAME = 49
   464                          TX_SHAPESIZE = 50	; functions, in the order of sprftab
   465                          TX_TICKS = 54
   466                          ; the tiles: 55-57, then 59 up (58 is a colon: a dummy in kwtab2). Codes from 59 to 127
   467                          ; are as safe as 35-57: the byte by byte scanners only look for a zero, a quote, a colon
   468                          ; and tokens ($80 up), and look for * and digits only where a statement or a jump target
   469                          ; starts, never right after $FF
   470                          TX_TILES = 55	; statements, in sprstab too
   471                          TX_LOADTILES = 57
   472                          TX_LOADMAP = 62
   473                          TX_SAVEMAP = 63
   474                          TX_TILE = 64	; a statement, and a function: TILE(x, y)
   475                          TX_TILEKEY = 68	; the last statement
   476                          TX_TILEAT = 69	; a function
   477                          
   478                          ; PACK/UNPACK: a packed program starts with "IMLBPROG", then this (change it whenever
   479                          ; keywords are renumbered, so a pack from an older BASIC isn't misread), the length of
   480                          ; the lines and their checksum, then the lines as they are stored
   481                          PACKVER = 3	; (2: the sprite keywords, 3: the tiles. Older packs unpack)
   482                          PK_HDR = 20	; header size
   483                          TK_MID = TK_FIRSTFN+27
   484                          TK_ERR = TK_FIRSTFN+38	; (ON ERR GOTO: ON ERROR GOTO, as Applesoft's ONERR)
   485                          TK_EOF = $f7
   486                          TK_LOF = $f8
   487                          TK_SAVE = $f9	; statements after the functions (newstmt checks for them)
   488                          TK_LOAD = $fa
   489                          TK_SAVETEXT = $fb
   490                          TK_LOADTEXT = $fc
   491                          TK_EDIT = $fd
   492                          TK_BEEP = $fe
   493                          TK_LASTFN = $f8
   494                          
   495                          ; the sprites (from the sprites section)
   496                          SPR_AREA = $170000	; the default sprite area
   497                          SPR_LEN = $8000
   498                          SPMAGIC = $53485054	; "SHPT" (SHPS before the tiles: an old area is set up again)
   499                          SH_START = 4
   500                          SH_LEN = 8
   501                          SH_FLOOR = 12
   502                          SH_FREE = 16
   503                          SH_TAB = 32
   504                          SH_REC = 34
   505                          SH_DIR = 1168
   506                          SH_LAY = 3216	; the tile layer's parameter block (24 bytes, little endian)
   507                          SH_TCNT = 3240	; .l how many tiles the tile set has (0: no tile set)
   508                          SH_MSZ = 3244	; .l the tile size LOADMAP's file gave (for SAVEMAP), or 0
   509                          SH_SIZE = 3248
   510                          NSPR = 63
   511                          SR_SIZE = 18
   512                          SPRMAXF = 2+64*(14+2048)	; the biggest sprite table file
   513                          SPRMINF = 2+14+128	; the smallest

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
     1                          manual = $1c0000 + $1c16
     2                          font = $1c0000 + $f700
     3                          fontend = $1c0000 + $fac0
     4                          dataend = $1c0000 + $fac0

; ******** Source: b816.a
    13                          
    14                          	* = $0000
    15                          	!al
    16                          	!rl
    17  0000 4c7401             	jmp cold			; $1D0000
    18  0003 ea                 	nop
    19  0004 4ca101             	jmp warm			; $1D0004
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
    34  018f 207d03             	jsr setup
    35  0192 201591             	jsr mliclose0			; (files left open before a reset)
    36  0195 20ec0c             	jsr do_new
    37  0198 20caa9             	jsr sx_cold			; (the sprite area empty)
    38  019b 202c04             	jsr banner
    39  019e 4c9104             	jmp ready
    40                          
    41                          warm:
    42  01a1 206901             	jsr cr_enter
    43  01a4 a2ffdf             	ldx #STACKTOP
    44  01a7 9a                 	txs
    45  01a8 af001000           	lda+3 BPTR			; where BASIC was last
    46  01ac 8538               	sta a6
    47  01ae af021000           	lda+3 BPTR+2
    48  01b2 853a               	sta a6+2
    49  01b4 208102             	jsr checkblock
    50  01b7 f00f               	beq @ok
    51  01b9 a900008538a90100...	+LDI32 DEF_LOMEM, a6		; or the default place (an image just loaded with bload)
    52  01c3 208102             	jsr checkblock
    53  01c6 d0ac               	bne cold
    54                          @ok:
    55  01c8 203102             	jsr cr_setbptr
    56  01cb a0fa07b738c8c817...	+TSTD32 D_EDP			; stopped while EDIT took its text in: memory as it was
    57  01d4 f012               	beq +
    58  01d6 a0fa07a900009738...	+CLRD32 D_EDP
    59  01e2 20b8a1             	jsr edmemtop
    60  01e5 200c0d             	jsr clear_all
    61  01e8 20dc02             +	jsr checkprog			; the program could have been changed from outside
    62  01eb f02a               	beq @same
    63  01ed 204d0e             	jsr pstr
    64  01f0 50726f6772616d20...	!tx "Program changed: variables cleared",13,0
    65  0214 200c0d             	jsr clear_all
    66                          @same:
    67  0217 a05207e220a90097...	+CLRDB D_LBLOK
    68  0222 a04000             	ldy #D_CONTPTR
    69  0225 206602             	jsr cr_sty0
    70  0228 203e02             	jsr cr_cspinit
    71  022b 202c04             	jsr banner
    72  022e 4c9104             	jmp ready
    73                          
    74                          ; BPTR = A6
    75                          cr_setbptr:
    76  0231 a538               	lda a6
    77  0233 8f001000           	sta+3 BPTR
    78  0237 a53a               	lda a6+2
    79  0239 8f021000           	sta+3 BPTR+2
    80  023d 60                 	rts
    81                          
    82                          ; D_CSP = the top of the control stack
    83                          cr_cspinit:
    84  023e 18a5386900288520...	+LEAD D_CSTTOP, a0
    85  024d a03000             	ldy #D_CSP
    86                          	; fall into cr_puta0
    87                          
    88                          ; the long at [A6],Y = A0
    89                          cr_puta0:
    90  0250 a520               	lda a0
    91  0252 9738               	sta [a6],y
    92  0254 c8                 	iny
    93  0255 c8                 	iny
    94  0256 a522               	lda a0+2
    95  0258 9738               	sta [a6],y
    96  025a 60                 	rts
    97                          
    98                          ; A0 = the long at [A6],Y
    99                          cr_geta0:
   100  025b b738               	lda [a6],y
   101  025d 8520               	sta a0
   102  025f c8                 	iny
   103  0260 c8                 	iny
   104  0261 b738               	lda [a6],y
   105  0263 8522               	sta a0+2
   106  0265 60                 	rts
   107                          
   108                          ; the long at [A6],Y = 0
   109                          cr_sty0:
   110  0266 a90000             	lda #0
   111  0269 9738               	sta [a6],y
   112  026b c8                 	iny
   113  026c c8                 	iny
   114  026d 9738               	sta [a6],y
   115  026f 60                 	rts
   116                          
   117                          ; compare the long at direct page X with D_MEMTOP: carry set if >=
   118                          cr_cmpmt:
   119  0270 a00e00             	ldy #D_MEMTOP+2
   120  0273 b502               	lda 2,x
   121  0275 d738               	cmp [a6],y
   122  0277 d007               	bne +
   123  0279 a00c00             	ldy #D_MEMTOP
   124  027c b500               	lda 0,x
   125  027e d738               	cmp [a6],y
   126  0280 60                 +	rts
   127                          
   128                          ; is there a BASIC block at A6? Z set if so
   129                          checkblock:
   130  0281 a538               	lda a6
   131  0283 4a                 	lsr
   132  0284 b052               	bcs @no
   133  0286 a53ac90100d005a5...	+CMPI32 DEF_LOMEM, a6
   134  0292 9044               	bcc @no
   135  0294 a53ac91700d005a5...	+CMPI32 BASTOP-D_SIZE, a6
   136  02a0 b036               	bcs @no
   137  02a2 a738               	lda [a6]
   138  02a4 c9494d             	cmp #MAGIC_LO
   139  02a7 d02e               	bne @r
   140  02a9 a00200             	ldy #D_MAGIC+2
   141  02ac b738               	lda [a6],y
   142  02ae c94c36             	cmp #MAGIC_HI
   143  02b1 d024               	bne @r
   144  02b3 a00a00             	ldy #D_HIMEM+2			; (a block must stay below the file buffers)
   145  02b6 b738               	lda [a6],y
   146  02b8 c91700             	cmp #BASTOP >> 16
   147  02bb 900b               	bcc @hok
   148  02bd d019               	bne @no
   149  02bf 88                 	dey
   150  02c0 88                 	dey
   151  02c1 b738               	lda [a6],y
   152  02c3 c90080             	cmp #BASTOP & $ffff
   153  02c6 b010               	bcs @no
   154                          @hok:
   155  02c8 a00400             	ldy #D_LOMEM
   156  02cb b738               	lda [a6],y
   157  02cd c538               	cmp a6
   158  02cf d006               	bne @r
   159  02d1 c8                 	iny
   160  02d2 c8                 	iny
   161  02d3 b738               	lda [a6],y
   162  02d5 c53a               	cmp a6+2
   163                          @r:
   164  02d7 60                 	rts
   165                          @no:
   166  02d8 a90100             	lda #1				; clear Z
   167  02db 60                 	rts
   168                          
   169                          ; walk the program: Z set if it's intact and ends at D_PRGEND. Otherwise it's cut off at
   170                          ; the first bad line (or emptied), D_PRGEND is updated and Z is clear
   171                          checkprog:
   172  02dc 18a5386900408520...	+LEAD D_SIZE, a0
   173  02eb 640c640e           	+CLR32 d3			; the next line number must be at least this
   174                          @l:
   175  02ef a720               	lda [a0]
   176  02f1 f05f               	beq @end
   177  02f3 858e               	sta cr_t
   178  02f5 4a                 	lsr
   179  02f6 b055               	bcs @bad
   180  02f8 a58e               	lda cr_t
   181  02fa c90700             	cmp #LH+1
   182  02fd 904e               	bcc @bad
   183  02ff a00200             	ldy #LNUM
   184  0302 b720               	lda [a0],y
   185  0304 8504               	sta d1
   186  0306 c8                 	iny
   187  0307 c8                 	iny
   188  0308 b720               	lda [a0],y
   189  030a 8506               	sta d1+2
   190  030c 2504               	and d1
   191  030e c9ffff             	cmp #$ffff			; DIRECT
   192  0311 f03a               	beq @bad
   193  0313 a506c50ed004a504...	+CMP32 d3, d1
   194  031d 902e               	bcc @bad
   195  031f a504850ca506850e   	+MOV32 d1, d3
   196  0327 e60cd002e60e       	+INC32 d3
   197  032d 18                 	clc
   198  032e a520               	lda a0
   199  0330 658e               	adc cr_t
   200  0332 8524               	sta a1
   201  0334 a522               	lda a0+2
   202  0336 690000             	adc #0
   203  0339 8526               	sta a1+2
   204  033b a22400             	ldx #a1
   205  033e 207002             	jsr cr_cmpmt
   206  0341 b00a               	bcs @bad
   207  0343 a5248520a5268522   	+MOV32 a1, a0
   208  034b 80a2               	bra @l
   209                          @bad:
   210  034d a90000             	lda #0
   211  0350 8720               	sta [a0]
   212                          @end:
   213  0352 a01000             	ldy #D_PRGEND
   214  0355 b738               	lda [a6],y
   215  0357 c520               	cmp a0
   216  0359 d008               	bne @ch
   217  035b c8                 	iny
   218  035c c8                 	iny
   219  035d b738               	lda [a6],y
   220  035f c522               	cmp a0+2
   221  0361 f009               	beq @r
   222                          @ch:
   223  0363 a01000             	ldy #D_PRGEND
   224  0366 205002             	jsr cr_puta0
   225  0369 a90100             	lda #1				; changed: clear Z
   226                          @r:
   227  036c 60                 	rts
   228                          
   229                          ; no files open in the block at A6 (D_FREF ... D_FOUT)
   230                          nofiles:
   231  036d a0e007             	ldy #D_FREF
   232  0370 a90000             	lda #0
   233  0373 9738               -	sta [a6],y
   234  0375 c8                 	iny
   235  0376 c8                 	iny
   236  0377 c00008             	cpy #D_FREF+32
   237  037a d0f7               	bne -
   238  037c 60                 	rts
   239                          
   240                          ; set up an empty block at A6 with HIMEM D0
   241                          setup:
   242  037d 203102             	jsr cr_setbptr
   243  0380 a9494d             	lda #MAGIC_LO
   244  0383 8738               	sta [a6]
   245  0385 a00200             	ldy #D_MAGIC+2
   246  0388 a94c36             	lda #MAGIC_HI
   247  038b 9738               	sta [a6],y
   248  038d a00400             	ldy #D_LOMEM
   249  0390 a538               	lda a6
   250  0392 9738               	sta [a6],y
   251  0394 c8                 	iny
   252  0395 c8                 	iny
   253  0396 a53a               	lda a6+2
   254  0398 9738               	sta [a6],y
   255  039a a00800a5009738c8...	+STD32 d0, D_HIMEM
   256  03a7 e600d002e602       	+INC32 d0
   257  03ad a500               	lda d0
   258  03af 29feff             	and #$fffe
   259  03b2 8500               	sta d0
   260  03b4 a00c00a5009738c8...	+STD32 d0, D_MEMTOP
   261  03c1 a0fa07a900009738...	+CLRD32 D_EDP
   262  03cd a05900e220a90097...	+CLRDB D_TRACE
   263  03d8 a9ff0f             	lda #$fff			; white in every mode
   264  03db a0e2019738         	+STD D_GRCOLOR
   265  03e0 a900008540a91700...	+LDI32 SPR_AREA,t0		; the default sprite area
   266  03ea a0ec01a5409738c8...	+STD32 t0,D_SPRAREA
   267  03f7 a900808540a90000...	+LDI32 SPR_LEN,t0
   268  0401 a0f001a5409738c8...	+STD32 t0,D_SPRLEN
   269  040e a08207e220a90097...	+CLRDB D_NODITHER		; gradients dithered
   270  0419 206d03             	jsr nofiles
   271  041c a0b000             	ldy #D_VZERO
   272  041f a90000             	lda #0
   273  0422 9738               -	sta [a6],y
   274  0424 c8                 	iny
   275  0425 c8                 	iny
   276  0426 c0c000             	cpy #D_VZERO+16
   277  0429 d0f7               	bne -
   278  042b 60                 	rts
   279                          
   280                          banner:
   281  042c 204d0e             	jsr pstr
   282  042f 494d4c2042415349...	!tx "IML BASIC 65816 1.0",13,0
   283  0444 205b04             	jsr fre
   284  0447 20260f             	jsr pint
   285  044a 204d0e             	jsr pstr
   286  044d 2062797465732066...	!tx " bytes free",13,0
   287  045a 60                 	rts
   288                          
   289                          ; free bytes in D0:D1 (as an int64)
   290                          fre:
   291  045b a02000             	ldy #D_TMPPTR
   292  045e b738               	lda [a6],y
   293  0460 8504               	sta d1
   294  0462 c8                 	iny
   295  0463 c8                 	iny
   296  0464 b738               	lda [a6],y
   297  0466 8506               	sta d1+2
   298  0468 a01c00             	ldy #D_STRTOP
   299  046b 38                 	sec
   300  046c a504               	lda d1
   301  046e f738               	sbc [a6],y
   302  0470 8504               	sta d1
   303  0472 c8                 	iny
   304  0473 c8                 	iny
   305  0474 a506               	lda d1+2
   306  0476 f738               	sbc [a6],y
   307  0478 8506               	sta d1+2
   308  047a a02400             	ldy #D_GARBAGE
   309  047d 18                 	clc
   310  047e a504               	lda d1
   311  0480 7738               	adc [a6],y
   312  0482 8504               	sta d1
   313  0484 c8                 	iny
   314  0485 c8                 	iny
   315  0486 a506               	lda d1+2
   316  0488 7738               	adc [a6],y
   317  048a 8506               	sta d1+2
   318  048c 64006402           	+CLR32 d0
   319  0490 60                 	rts
   320                          
   321                          ; ---------------------------------------------------------------- command loop
   322                          
   323                          ready:
   324  0491 a2ffdf             	ldx #STACKTOP
   325  0494 9a                 	txs
   326  0495 207d05             	jsr toplevel
   327  0498 20430e             	jsr col0
   328  049b 204d0e             	jsr pstr
   329  049e 52656164790d00     	!tx "Ready",13,0
   330                          main:
   331  04a5 a2ffdf             	ldx #STACKTOP
   332  04a8 9a                 	txs
   333  04a9 207d05             	jsr toplevel
   334  04ac a01400             	ldy #D_VARBOT
   335  04af 205b02             	jsr cr_geta0
   336  04b2 a02000             	ldy #D_TMPPTR
   337  04b5 205002             	jsr cr_puta0
   338  04b8 20490f             	jsr inputline
   339  04bb 30e8               	bmi main			; Ctrl-Z
   340  04bd a5208534a5228536   	+MOV32 a0, a5
   341  04c5 20ea0f             	jsr peek
   342  04c8 f0db               	beq main
   343  04ca c93000             	cmp #'0'
   344  04cd 9005               	bcc @direct
   345  04cf c93a00             	cmp #'9'+1
   346  04d2 9065               	bcc @number
   347                          @direct:
   348  04d4 18a5386906058524...	+LEAD D_DIRBUF+LH, a1
   349  04e3 205111             	jsr crunch
   350  04e6 18a5386900058520...	+LEAD D_DIRBUF, a0
   351  04f5 a524               	lda a1
   352  04f7 38                 	sec
   353  04f8 e520               	sbc a0
   354  04fa 1a                 	inc
   355  04fb 29feff             	and #$fffe
   356  04fe 8500               	sta d0
   357  0500 6402               	stz d0+2
   358  0502 8720               	sta [a0]
   359  0504 a8                 	tay
   360  0505 a90000             	lda #0
   361  0508 9720               	sta [a0],y			; no line after it
   362  050a a00200             	ldy #LNUM
   363  050d a9ffff             	lda #$ffff			; DIRECT
   364  0510 9720               	sta [a0],y
   365  0512 c8                 	iny
   366  0513 c8                 	iny
   367  0514 9720               	sta [a0],y
   368  0516 a02800             	ldy #D_CURLIN
   369  0519 205002             	jsr cr_puta0
   370  051c 18                 	clc
   371  051d a520               	lda a0
   372  051f 690600             	adc #LH
   373  0522 8534               	sta a5
   374  0524 a522               	lda a0+2
   375  0526 690000             	adc #0
   376  0529 8536               	sta a5+2
   377  052b a05800e220a90097...	+CLRDB D_SLIF
   378  0536 4c851b             	jmp newstmt
   379                          
   380                          @number:
   381  0539 20b505             	jsr linenum
   382  053c a500851ca502851e   	+MOV32 d0, d7
   383  0544 20d70f             	jsr skipsp
   384  0547 18a5386900038524...	+LEAD D_CRUNCH, a1
   385  0556 205111             	jsr crunch
   386  0559 a524               	lda a1				; length with the final zero
   387  055b 38                 	sec
   388  055c e538               	sbc a6
   389  055e 38                 	sec
   390  055f e90003             	sbc #D_CRUNCH
   391  0562 c90100             	cmp #1
   392  0565 d003               	bne +
   393  0567 a90000             	lda #0				; no text: delete the line
   394  056a 8518               +	sta d6
   395  056c 641a               	stz d6+2
   396  056e 20710b             	jsr edit_line
   397  0571 200c0d             	jsr clear_all
   398  0574 a04000             	ldy #D_CONTPTR
   399  0577 206602             	jsr cr_sty0
   400  057a 8228ff             	brl main
   401                          
   402                          ; back at the top level: no FN/PROC is running
   403                          toplevel:
   404  057d a06607e220a90097...	+CLRDB D_GRAD
   405  0588 a0d007             	ldy #D_OUTPTR			; output back on the screen
   406  058b 206602             	jsr cr_sty0
   407  058e a0f807e220a90097...	+CLRDB D_FOUT
   408  0599 a05407             	ldy #D_STMTSP
   409  059c a9ffdf             	lda #STACKTOP
   410  059f 9738               	sta [a6],y
   411  05a1 a90000             	lda #0				; and D_TMPBASE, D_GCFLOOR, D_CALLFR = 0
   412  05a4 c8                 	iny
   413  05a5 c8                 	iny
   414  05a6 9738               -	sta [a6],y
   415  05a8 c8                 	iny
   416  05a9 c8                 	iny
   417  05aa c06407             	cpy #D_CALLFR+4
   418  05ad d0f7               	bne -
   419  05af a01407             	ldy #D_FNFRAME
   420  05b2 4c6602             	jmp cr_sty0
   421                          
   422                          ; parse a line number at A5 into D0 (0-4294967294). keeps D2-D7
   423                          linenum:
   424  05b5 20ea0f             	jsr peek
   425  05b8 c93000             	cmp #'0'
   426  05bb 906a               	bcc @sn
   427  05bd c93a00             	cmp #'9'+1
   428  05c0 b065               	bcs @sn
   429  05c2 64006402           	+CLR32 d0
   430                          @l:
   431  05c6 a73429ff00         	+GETC a5
   432  05cb 38                 	sec
   433  05cc e93000             	sbc #'0'
   434  05cf 905c               	bcc @e
   435  05d1 c90a00             	cmp #10
   436  05d4 b057               	bcs @e
   437  05d6 8504               	sta d1
   438  05d8 6406               	stz d1+2
   439  05da e634d002e636       	+INC32 a5
   440  05e0 a502c99919d005a5...	+CMPI32 429496729, d0		; *10 would overflow
   441  05ec f002               	beq +
   442  05ee b037               	bcs @sn
   443  05f0 a5008590a5028592   +	+MOV32 d0, cr_u
   444  05f8 06002602           	+LSL32 d0
   445  05fc 06002602           	+LSL32 d0
   446  0600 18a50065908500a5...	+ADD32 cr_u, d0
   447  060d 06002602           	+LSL32 d0
   448  0611 18a50065048500a5...	+ADD32 d1, d0
   449  061e b007               	bcs @sn
   450  0620 2500               	and d0
   451  0622 c9ffff             	cmp #$ffff			; DIRECT
   452  0625 d09f               	bne @l
   453                          @sn:
   454  0627 a900004c591e       	+ERROR E_SN
   455                          @e:
   456  062d 60                 	rts
   457                          
   458                          ; a line number or a *label at A5 -> D0 = the line number. keeps D2-D7 (and A0-A2)
   459                          jumpline:
   460  062e 20ea0f             	jsr peek
   461  0631 c92a00             	cmp #'*'
   462  0634 f003               	beq +
   463  0636 4cb505             	jmp linenum
   464  0639 d40ad408           +	+PUSH32 d2
   465  063d d422d420           	+PUSH32 a0
   466  0641 d42ad428           	+PUSH32 a2
   467  0645 e634d002e636       	+INC32 a5
   468  064b a5348528a536852a   	+MOV32 a5, a2			; the name
   469                          @n:
   470  0653 a73429ff00         	+GETC a5
   471  0658 8500               	sta d0
   472  065a 204f10             	jsr cr_islab
   473  065d b008               	bcs @e
   474  065f e634d002e636       	+INC32 a5
   475  0665 80ec               	bra @n
   476                          @e:
   477  0667 a534               	lda a5
   478  0669 38                 	sec
   479  066a e528               	sbc a2
   480  066c 8508               	sta d2				; its length
   481  066e 640a               	stz d2+2
   482  0670 f02f               	beq @sn
   483  0672 20a706             	jsr lblfind
   484  0675 a5200522           	+TST32 a0
   485  0679 f020               	beq @ul
   486  067b a00200             	ldy #LNUM
   487  067e b720               	lda [a0],y
   488  0680 8500               	sta d0
   489  0682 c8                 	iny
   490  0683 c8                 	iny
   491  0684 b720               	lda [a0],y
   492  0686 8502               	sta d0+2
   493  0688 68852868852a       	+POP32 a2
   494  068e 688520688522       	+POP32 a0
   495  0694 68850868850a       	+POP32 d2
   496  069a 60                 	rts
   497                          @ul:
   498  069b a919004c591e       	+ERROR E_UL
   499                          @sn:
   500  06a1 a900004c591e       	+ERROR E_SN
   501                          
   502                          ; the line that label A2 (D2 characters) starts -> A0, or 0. keeps D2/A2 (and the rest)
   503                          lblfind:
   504  06a7 a05207b73829ff00   	+LDDB D_LBLOK
   505  06af d003               	bne +
   506  06b1 20ec07             	jsr lblbuild
   507  06b4 200d07             +	jsr cr_hash
   508  06b7 202e07             	jsr cr_lookup
   509  06ba b00e               	bcs @nf
   510  06bc a00400             	ldy #LB_LINE
   511  06bf b780               	lda [cr_p],y
   512  06c1 8520               	sta a0
   513  06c3 c8                 	iny
   514  06c4 c8                 	iny
   515  06c5 b780               	lda [cr_p],y
   516  06c7 8522               	sta a0+2
   517  06c9 60                 	rts
   518                          @nf:
   519  06ca 64206422           	+CLR32 a0
   520  06ce a05207b73829ff00   	+LDDB D_LBLOK
   521  06d6 c90200             	cmp #2
   522  06d9 f001               	beq lblscan			; the cache is full: look through the program
   523  06db 60                 	rts
   524                          
   525                          ; look through the program for label A2 (D2 characters) -> A0 line, or 0. keeps D2/A2
   526                          lblscan:
   527  06dc 18a5386900408520...	+LEAD D_SIZE, a0
   528                          @l:
   529  06eb a720               	lda [a0]
   530  06ed f011               	beq @no
   531  06ef 20a707             	jsr cr_lblat
   532  06f2 c508               	cmp d2
   533  06f4 d005               	bne @n
   534  06f6 208307             	jsr cr_cmpn
   535  06f9 f009               	beq @r
   536                          @n:
   537  06fb 20e007             	jsr cr_nextline
   538  06fe 80eb               	bra @l
   539                          @no:
   540  0700 64206422           	+CLR32 a0
   541                          @r:
   542  0704 60                 	rts
   543                          
   544                          ; hash of the label A2 (D2 characters) -> D3.W. keeps the rest
   545                          lblhash:
   546  0705 200d07             	jsr cr_hash
   547  0708 850c               	sta d3
   548  070a 640e               	stz d3+2
   549  070c 60                 	rts
   550                          
   551                          ; the hash of label A2 (D2 characters) -> A and cr_h. keeps the pseudo registers
   552                          cr_hash:
   553  070d 6488               	stz cr_h
   554  070f a00000             	ldy #0
   555  0712 b728               -	lda [a2],y
   556  0714 29ff00             	and #$ff
   557  0717 858e               	sta cr_t
   558  0719 a588               	lda cr_h
   559  071b 0a                 	asl
   560  071c 0a                 	asl
   561  071d 0a                 	asl
   562  071e 0a                 	asl
   563  071f 0a                 	asl
   564  0720 38                 	sec
   565  0721 e588               	sbc cr_h			; * 31
   566  0723 18                 	clc
   567  0724 658e               	adc cr_t
   568  0726 8588               	sta cr_h
   569  0728 c8                 	iny
   570  0729 c408               	cpy d2
   571  072b d0e5               	bne -
   572  072d 60                 	rts
   573                          
   574                          ; look for label A2 (D2 characters, hash cr_h) in the cache: carry clear and cr_p = its
   575                          ; entry if it's there, else carry set and cr_p = the entry after the last one
   576                          cr_lookup:
   577  072e 18a5386900288580...	+LEAD D_LBLTAB, cr_p
   578  073d a05007b738         	+LDD D_LBLCNT
   579  0742 858a               	sta cr_c
   580                          @l:
   581  0744 a58a               	lda cr_c
   582  0746 f039               	beq @no
   583  0748 c68a               	dec cr_c
   584  074a a00800             	ldy #LB_HASH
   585  074d b780               	lda [cr_p],y
   586  074f c588               	cmp cr_h
   587  0751 d01d               	bne @n
   588  0753 a00a00             	ldy #LB_LEN
   589  0756 b780               	lda [cr_p],y
   590  0758 c508               	cmp d2
   591  075a d014               	bne @n
   592  075c a00000             	ldy #LB_NAME
   593  075f b780               	lda [cr_p],y
   594  0761 8584               	sta cr_q
   595  0763 c8                 	iny
   596  0764 c8                 	iny
   597  0765 b780               	lda [cr_p],y
   598  0767 8586               	sta cr_q+2
   599  0769 208307             	jsr cr_cmpn
   600  076c d002               	bne @n
   601  076e 18                 	clc
   602  076f 60                 	rts
   603                          @n:
   604  0770 18a580690c008580...	+ADDI32 LB_SIZE, cr_p
   605  077f 80c3               	bra @l
   606                          @no:
   607  0781 38                 	sec
   608  0782 60                 	rts
   609                          
   610                          ; compare the D2 characters at cr_q and A2: Z set if they're the same
   611                          cr_cmpn:
   612  0783 a00000             	ldy #0
   613  0786 b784               -	lda [cr_q],y
   614  0788 5728               	eor [a2],y
   615  078a 29ff00             	and #$ff
   616  078d d005               	bne +
   617  078f c8                 	iny
   618  0790 c408               	cpy d2
   619  0792 d0f2               	bne -
   620  0794 60                 +	rts
   621                          
   622                          ; the label at the start of line A0 -> A1 = its name, D0 = its length (0 if none)
   623                          lblat:
   624  0795 20a707             	jsr cr_lblat
   625  0798 8500               	sta d0
   626  079a 6402               	stz d0+2
   627  079c a5848524a5868526   	+MOV32 cr_q, a1
   628  07a4 a500               	lda d0
   629  07a6 60                 	rts
   630                          
   631                          ; the same -> cr_q = the name, A = its length (Z set if none). keeps the pseudo registers
   632                          cr_lblat:
   633  07a7 a00600             	ldy #LH
   634  07aa b720               -	lda [a0],y
   635  07ac 29ff00             	and #$ff
   636  07af c8                 	iny
   637  07b0 c92000             	cmp #' '
   638  07b3 f0f5               	beq -
   639  07b5 c92a00             	cmp #'*'
   640  07b8 d022               	bne @none
   641  07ba 848c               	sty cr_s
   642  07bc b720               -	lda [a0],y
   643  07be 29ff00             	and #$ff
   644  07c1 204f10             	jsr cr_islab
   645  07c4 b003               	bcs +
   646  07c6 c8                 	iny
   647  07c7 80f3               	bra -
   648  07c9 18                 +	clc
   649  07ca a520               	lda a0
   650  07cc 658c               	adc cr_s
   651  07ce 8584               	sta cr_q
   652  07d0 a522               	lda a0+2
   653  07d2 690000             	adc #0
   654  07d5 8586               	sta cr_q+2
   655  07d7 98                 	tya
   656  07d8 38                 	sec
   657  07d9 e58c               	sbc cr_s
   658  07db 60                 	rts
   659                          @none:
   660  07dc a90000             	lda #0
   661  07df 60                 	rts
   662                          
   663                          ; A0 = the next line
   664                          cr_nextline:
   665  07e0 a720               	lda [a0]
   666  07e2 18                 	clc
   667  07e3 6520               	adc a0
   668  07e5 8520               	sta a0
   669  07e7 9002               	bcc +
   670  07e9 e622               	inc a0+2
   671  07eb 60                 +	rts
   672                          
   673                          ; build the label cache from the program (the first line with a label wins). keeps all
   674                          lblbuild:
   675  07ec d422d420           	+PUSH32 a0
   676  07f0 d42ad428           	+PUSH32 a2
   677  07f4 d40ad408           	+PUSH32 d2
   678  07f8 a05007             	ldy #D_LBLCNT
   679  07fb a90000             	lda #0
   680  07fe 9738               	sta [a6],y
   681  0800 a90100             	lda #1
   682  0803 a05207e2209738c2...	+STDB D_LBLOK
   683  080c 18a5386900408520...	+LEAD D_SIZE, a0
   684                          @l:
   685  081b a720               	lda [a0]
   686  081d f066               	beq @done
   687  081f 20a707             	jsr cr_lblat
   688  0822 f05c               	beq @nx
   689  0824 8508               	sta d2
   690  0826 640a               	stz d2+2
   691  0828 a5848528a586852a   	+MOV32 cr_q, a2
   692  0830 200d07             	jsr cr_hash
   693  0833 202e07             	jsr cr_lookup			; already there?
   694  0836 9048               	bcc @nx				; a duplicate: the first one counts
   695  0838 a05007b738         	+LDD D_LBLCNT
   696  083d c90002             	cmp #LBLMAX
   697  0840 900e               	bcc @add
   698  0842 a90200             	lda #2				; full: the rest are found by looking
   699  0845 a05207e2209738c2...	+STDB D_LBLOK
   700  084e 8030               	bra @nx
   701                          @add:
   702  0850 a00000             	ldy #LB_NAME
   703  0853 a528               	lda a2
   704  0855 9780               	sta [cr_p],y
   705  0857 c8                 	iny
   706  0858 c8                 	iny
   707  0859 a52a               	lda a2+2
   708  085b 9780               	sta [cr_p],y
   709  085d a00400             	ldy #LB_LINE
   710  0860 a520               	lda a0
   711  0862 9780               	sta [cr_p],y
   712  0864 c8                 	iny
   713  0865 c8                 	iny
   714  0866 a522               	lda a0+2
   715  0868 9780               	sta [cr_p],y
   716  086a a00800             	ldy #LB_HASH
   717  086d a588               	lda cr_h
   718  086f 9780               	sta [cr_p],y
   719  0871 a00a00             	ldy #LB_LEN
   720  0874 a508               	lda d2
   721  0876 9780               	sta [cr_p],y
   722  0878 a05007b738         	+LDD D_LBLCNT
   723  087d 1a                 	inc
   724  087e 9738               	sta [a6],y
   725                          @nx:
   726  0880 20e007             	jsr cr_nextline
   727  0883 8096               	bra @l
   728                          @done:
   729  0885 68850868850a       	+POP32 d2
   730  088b 68852868852a       	+POP32 a2
   731  0891 688520688522       	+POP32 a0
   732  0897 60                 	rts
   733                          
   734                          ; A0 = the next variable entry
   735                          cr_nextvar:
   736  0898 a00200             	ldy #2
   737  089b b720               	lda [a0],y
   738  089d aa                 	tax
   739  089e a720               	lda [a0]
   740  08a0 18                 	clc
   741  08a1 6520               	adc a0
   742  08a3 8520               	sta a0
   743  08a5 8a                 	txa
   744  08a6 6522               	adc a0+2
   745  08a8 8522               	sta a0+2
   746                          	; fall into cr_isarr
   747                          
   748                          ; Z clear if the variable entry at A0 is an array
   749                          cr_isarr:
   750  08aa a00400             	ldy #4
   751  08ad b720               	lda [a0],y
   752  08af 298000             	and #$80
   753  08b2 60                 	rts
   754                          
   755                          ; A0 = D_VARBOT
   756                          cr_vbot:
   757  08b3 a01400             	ldy #D_VARBOT
   758  08b6 4c5b02             	jmp cr_geta0
   759                          
   760                          ; ARRAYS: list the arrays (in the order they were made): name(largest indexes),
   761                          ; elements, bytes
   762                          st_arrays:
   763                          	; count them first, then show the oldest (highest in memory) first
   764  08b9 64146416           	+CLR32 d5
   765  08bd 20b308             	jsr cr_vbot
   766                          @c:
   767  08c0 a22000             	ldx #a0
   768  08c3 207002             	jsr cr_cmpmt
   769  08c6 b010               	bcs @show
   770  08c8 20aa08             	jsr cr_isarr
   771  08cb f006               	beq @cn
   772  08cd e614d002e616       	+INC32 d5
   773                          @cn:
   774  08d3 209808             	jsr cr_nextvar
   775  08d6 80e8               	bra @c
   776                          @show:
   777  08d8 a5140516           	+TST32 d5
   778  08dc d001               	bne +
   779  08de 60                 	rts
   780  08df a514d002c616c614   +	+DEC32 d5			; the one to show: number D5 from the bottom
   781  08e7 20b308             	jsr cr_vbot
   782  08ea a5148510a5168512   	+MOV32 d5, d4
   783  08f2 20aa08             	jsr cr_isarr
   784                          @f:
   785  08f5 f00e               	beq @fn
   786  08f7 a5100512           	+TST32 d4
   787  08fb f00d               	beq @got
   788  08fd a510d002c612c610   	+DEC32 d4
   789                          @fn:
   790  0905 209808             	jsr cr_nextvar
   791  0908 80eb               	bra @f
   792                          @got:
   793  090a a520851ca522851e   	+MOV32 a0, d7			; the entry (A4 on the 68000)
   794                          	; the name and its suffix
   795  0912 a00500             	ldy #5
   796  0915 b720               	lda [a0],y
   797  0917 29ff00             	and #$ff
   798  091a 8504               	sta d1
   799  091c 6406               	stz d1+2
   800  091e 18a5206906008520...	+ADDI32 6, a0
   801  092d 20c70e             	jsr putn
   802  0930 206a0a             	jsr cr_kind
   803  0933 bd7c0a             	lda cr_sfx,x
   804  0936 29ff00             	and #$ff
   805  0939 f003               	beq +
   806  093b 20380e             	jsr cr_putca
   807  093e a92800             +	lda #'('
   808  0941 20380e             	jsr cr_putca
   809  0944 a51c8520a51e8522   	+MOV32 d7, a0
   810  094c 201839             	jsr vardata			; A1 = ndims.w, counts
   811  094f a724               	lda [a1]
   812  0951 3a                 	dec
   813  0952 850c               	sta d3
   814  0954 18                 	clc
   815  0955 a524               	lda a1
   816  0957 690200             	adc #2
   817  095a 8508               	sta d2				; D2 = the counts
   818  095c a526               	lda a1+2
   819  095e 690000             	adc #0
   820  0961 850a               	sta d2+2
   821  0963 a901008518a90000...	+LDI32 1, d6			; elements
   822                          @d:
   823  096d a708               	lda [d2]
   824  096f 8504               	sta d1
   825  0971 a00200             	ldy #2
   826  0974 b708               	lda [d2],y
   827  0976 8506               	sta d1+2
   828  0978 18a5086904008508...	+ADDI32 4, d2
   829  0987 d406d404           	+PUSH32 d1
   830  098b a504d002c606c604   	+DEC32 d1			; the largest index
   831  0993 64006402           	+CLR32 d0
   832  0997 20260f             	jsr pint
   833  099a 688504688506       	+POP32 d1
   834  09a0 a5188500a51a8502   	+MOV32 d6, d0
   835  09a8 207078             	jsr mul32lo
   836  09ab a5008518a502851a   	+MOV32 d0, d6
   837  09b3 a50c               	lda d3
   838  09b5 f006               	beq +
   839  09b7 a92c00             	lda #','
   840  09ba 20380e             	jsr cr_putca
   841  09bd c60c               +	dec d3
   842  09bf 10ac               	bpl @d
   843  09c1 a92900             	lda #')'
   844  09c4 20380e             	jsr cr_putca
   845  09c7 20350e             -	jsr space
   846  09ca af14fc1b           	lda IO_CON_CURSORH
   847  09ce 29ff00             	and #$ff
   848  09d1 c91800             	cmp #24
   849  09d4 90f1               	bcc -
   850  09d6 64006402           	+CLR32 d0
   851  09da a5188504a51a8506   	+MOV32 d6, d1
   852  09e2 20260f             	jsr pint
   853  09e5 204d0e             	jsr pstr
   854  09e8 20656c656d656e74...	!tx " elements, ",0
   855  09f4 206a0a             	jsr cr_kind			; bytes: elements * size + the header
   856  09f7 bd3839             	lda ksize,x
   857  09fa 29ff00             	and #$ff
   858  09fd 8504               	sta d1
   859  09ff 6406               	stz d1+2
   860  0a01 a5188500a51a8502   	+MOV32 d6, d0
   861  0a09 207078             	jsr mul32lo
   862  0a0c d402d400           	+PUSH32 d0			; (vardata changes D0)
   863  0a10 a51c8520a51e8522   	+MOV32 d7, a0
   864  0a18 201839             	jsr vardata
   865  0a1b 688500688502       	+POP32 d0
   866  0a21 a724               	lda [a1]
   867  0a23 0a                 	asl
   868  0a24 0a                 	asl
   869  0a25 18                 	clc
   870  0a26 690200             	adc #2
   871  0a29 18                 	clc
   872  0a2a 6500               	adc d0
   873  0a2c 8500               	sta d0
   874  0a2e a502               	lda d0+2
   875  0a30 690000             	adc #0
   876  0a33 8502               	sta d0+2
   877  0a35 38                 	sec				; D1 = A1 - the entry + D0
   878  0a36 a524               	lda a1
   879  0a38 e51c               	sbc d7
   880  0a3a 8504               	sta d1
   881  0a3c a526               	lda a1+2
   882  0a3e e51e               	sbc d7+2
   883  0a40 8506               	sta d1+2
   884  0a42 18a50465008504a5...	+ADD32 d0, d1
   885  0a4f 64006402           	+CLR32 d0
   886  0a53 20260f             	jsr pint
   887  0a56 204d0e             	jsr pstr
   888  0a59 2062797465730d00   	!tx " bytes",13,0
   889  0a61 20fa1a             	jsr brkkey
   890  0a64 d003               	bne +
   891  0a66 826ffe             	brl @show
   892  0a69 60                 +	rts
   893                          
   894                          ; X = the kind of the variable entry at D7 (without the array bit)
   895                          cr_kind:
   896  0a6a a51c8520a51e8522   	+MOV32 d7, a0
   897  0a72 a00400             	ldy #4
   898  0a75 b720               	lda [a0],y
   899  0a77 297f00             	and #$7f
   900  0a7a aa                 	tax
   901  0a7b 60                 	rts
   902                          
   903                          cr_sfx:
   904  0a7c 0025260024         	!by 0,'%','&',0,'$'
   905                          
   906                          ; LABELS: list the labels and their lines
   907                          st_labels:
   908  0a81 18a5386900408520...	+LEAD D_SIZE, a0
   909                          @l:
   910  0a90 a720               	lda [a0]
   911  0a92 d001               	bne +
   912  0a94 60                 	rts
   913  0a95 20a707             +	jsr cr_lblat
   914  0a98 d003               	bne +
   915  0a9a 829a00             	brl @nx
   916                          +
   917  0a9d 8508               	sta d2				; D2 = the length, D6 = the name, D7 = the line
   918  0a9f 640a               	stz d2+2
   919  0aa1 a520851ca522851e   	+MOV32 a0, d7
   920  0aa9 a5848518a586851a   	+MOV32 cr_q, d6
   921  0ab1 a92a00             	lda #'*'
   922  0ab4 20380e             	jsr cr_putca
   923  0ab7 a5188520a51a8522   	+MOV32 d6, a0
   924  0abf a5088504a50a8506   	+MOV32 d2, d1
   925  0ac7 20c70e             	jsr putn
   926  0aca 20350e             -	jsr space			; the line number in column 20 (or after a space)
   927  0acd af14fc1b           	lda IO_CON_CURSORH
   928  0ad1 29ff00             	and #$ff
   929  0ad4 c91400             	cmp #20
   930  0ad7 90f1               	bcc -
   931  0ad9 a51c8520a51e8522   	+MOV32 d7, a0
   932  0ae1 64006402           	+CLR32 d0
   933  0ae5 a00200             	ldy #LNUM
   934  0ae8 b720               	lda [a0],y
   935  0aea 8504               	sta d1
   936  0aec c8                 	iny
   937  0aed c8                 	iny
   938  0aee b720               	lda [a0],y
   939  0af0 8506               	sta d1+2
   940  0af2 20260f             	jsr pint
   941  0af5 a5188528a51a852a   	+MOV32 d6, a2
   942  0afd 20a706             	jsr lblfind			; the one a jump would go to
   943  0b00 a522c51ed004a520...	+CMP32 d7, a0
   944  0b0a f01b               	beq +
   945  0b0c 204d0e             	jsr pstr
   946  0b0f 2020286475706c69...	!tx "  (duplicate: not used)",0
   947  0b27 20300e             +	jsr crlf
   948  0b2a 20fa1a             	jsr brkkey
   949  0b2d d00e               	bne @r
   950  0b2f a51c8520a51e8522   	+MOV32 d7, a0
   951                          @nx:
   952  0b37 20e007             	jsr cr_nextline
   953  0b3a 8253ff             	brl @l
   954                          @r:
   955  0b3d 60                 	rts
   956                          
   957                          ; ---------------------------------------------------------------- program lines
   958                          
   959                          ; line D0 -> A0 = the first line with that number or above (or the end of the program).
   960                          ; D1 = 1 if it's that line exactly. keeps D0
   961                          findline:
   962  0b3e 18a5386900408520...	+LEAD D_SIZE, a0
   963                          findfrom:
   964  0b4d 64046406           	+CLR32 d1
   965                          @l:
   966  0b51 a720               	lda [a0]
   967  0b53 f01b               	beq @r
   968  0b55 a00400             	ldy #LNUM+2
   969  0b58 b720               	lda [a0],y
   970  0b5a c502               	cmp d0+2
   971  0b5c d007               	bne +
   972  0b5e a00200             	ldy #LNUM
   973  0b61 b720               	lda [a0],y
   974  0b63 c500               	cmp d0
   975  0b65 b005               +	bcs @f				; LNUM >= D0
   976  0b67 20e007             	jsr cr_nextline
   977  0b6a 80e5               	bra @l
   978                          @f:
   979  0b6c d002               	bne @r
   980  0b6e e604               	inc d1
   981                          @r:
   982  0b70 60                 	rts
   983                          
   984                          ; replace, insert or delete line D7 with the D6 bytes at D_CRUNCH (D6 = 0: delete)
   985                          edit_line:
   986  0b71 a51c8500a51e8502   	+MOV32 d7, d0
   987  0b79 203e0b             	jsr findline
   988  0b7c a504               	lda d1
   989  0b7e f049               	beq @ins
   990                          	; delete the old line
   991  0b80 a720               	lda [a0]
   992  0b82 8500               	sta d0
   993  0b84 6402               	stz d0+2
   994  0b86 20770c             	jsr cr_pe2			; A1 = D_PRGEND + 2
   995  0b89 18                 	clc				; cr_u = the end of the line
   996  0b8a a520               	lda a0
   997  0b8c 6500               	adc d0
   998  0b8e 8590               	sta cr_u
   999  0b90 a522               	lda a0+2
  1000  0b92 690000             	adc #0
  1001  0b95 8592               	sta cr_u+2
  1002  0b97 38                 	sec				; bytes to move
  1003  0b98 a524               	lda a1
  1004  0b9a e590               	sbc cr_u
  1005  0b9c 8504               	sta d1
  1006  0b9e a526               	lda a1+2
  1007  0ba0 e592               	sbc cr_u+2
  1008  0ba2 8506               	sta d1+2
  1009  0ba4 a5908524a5928526   	+MOV32 cr_u, a1			; from
  1010  0bac a5208528a522852a   	+MOV32 a0, a2
  1011  0bb4 208c0c             	jsr movedown
  1012  0bb7 a01000             	ldy #D_PRGEND
  1013  0bba 38                 	sec
  1014  0bbb b738               	lda [a6],y
  1015  0bbd e500               	sbc d0
  1016  0bbf 9738               	sta [a6],y
  1017  0bc1 c8                 	iny
  1018  0bc2 c8                 	iny
  1019  0bc3 b738               	lda [a6],y
  1020  0bc5 e502               	sbc d0+2
  1021  0bc7 9738               	sta [a6],y
  1022                          @ins:
  1023  0bc9 a518051a           	+TST32 d6
  1024  0bcd d001               	bne +
  1025  0bcf 60                 	rts
  1026                          +
  1027  0bd0 a518               	lda d6
  1028  0bd2 18                 	clc
  1029  0bd3 690700             	adc #LH+1
  1030  0bd6 29feff             	and #$fffe			; new line size
  1031  0bd9 8514               	sta d5
  1032  0bdb 6416               	stz d5+2
  1033  0bdd 20770c             	jsr cr_pe2
  1034  0be0 18                 	clc
  1035  0be1 a524               	lda a1
  1036  0be3 6514               	adc d5
  1037  0be5 8590               	sta cr_u
  1038  0be7 a526               	lda a1+2
  1039  0be9 690000             	adc #0
  1040  0bec 8592               	sta cr_u+2
  1041  0bee 18a5906900048590...	+ADDI32 1024, cr_u
  1042  0bfd a29000             	ldx #cr_u
  1043  0c00 207002             	jsr cr_cmpmt
  1044  0c03 b06c               	bcs @om
  1045                          	; open a gap
  1046  0c05 38                 	sec				; A1 = the end of the block to move
  1047  0c06 a524               	lda a1
  1048  0c08 e520               	sbc a0
  1049  0c0a 8504               	sta d1				; bytes
  1050  0c0c a526               	lda a1+2
  1051  0c0e e522               	sbc a0+2
  1052  0c10 8506               	sta d1+2
  1053  0c12 20b40c             	jsr moveup			; moves [A0, A1) up by D5
  1054  0c15 a01000             	ldy #D_PRGEND
  1055  0c18 18                 	clc
  1056  0c19 b738               	lda [a6],y
  1057  0c1b 6514               	adc d5
  1058  0c1d 9738               	sta [a6],y
  1059  0c1f c8                 	iny
  1060  0c20 c8                 	iny
  1061  0c21 b738               	lda [a6],y
  1062  0c23 690000             	adc #0
  1063  0c26 9738               	sta [a6],y
  1064  0c28 a514               	lda d5
  1065  0c2a 8720               	sta [a0]
  1066  0c2c a00200             	ldy #LNUM
  1067  0c2f a51c               	lda d7
  1068  0c31 9720               	sta [a0],y
  1069  0c33 c8                 	iny
  1070  0c34 c8                 	iny
  1071  0c35 a51e               	lda d7+2
  1072  0c37 9720               	sta [a0],y
  1073  0c39 18a5206906008520...	+ADDI32 LH, a0
  1074  0c48 18a5386900038524...	+LEAD D_CRUNCH, a1
  1075  0c57 a00000             	ldy #0
  1076  0c5a e220               	+A8
  1077  0c5c b724               -	lda [a1],y
  1078  0c5e 9720               	sta [a0],y
  1079  0c60 c8                 	iny
  1080  0c61 c418               	cpy d6
  1081  0c63 d0f7               	bne -
  1082  0c65 a518               	lda d6				; LH + an odd length: there's a padding byte
  1083  0c67 4a                 	lsr
  1084  0c68 9004               	bcc +
  1085  0c6a a900               	lda #0
  1086  0c6c 9720               	sta [a0],y
  1087  0c6e c220               +	+A16
  1088                          @r:
  1089  0c70 60                 	rts
  1090                          @om:
  1091  0c71 a901004c591e       	+ERROR E_OM
  1092                          
  1093                          ; A1 = D_PRGEND + 2
  1094                          cr_pe2:
  1095  0c77 a01000             	ldy #D_PRGEND
  1096  0c7a 18                 	clc
  1097  0c7b b738               	lda [a6],y
  1098  0c7d 690200             	adc #2
  1099  0c80 8524               	sta a1
  1100  0c82 c8                 	iny
  1101  0c83 c8                 	iny
  1102  0c84 b738               	lda [a6],y
  1103  0c86 690000             	adc #0
  1104  0c89 8526               	sta a1+2
  1105  0c8b 60                 	rts
  1106                          
  1107                          ; copy D1 bytes from A1 down to A2 (A2 < A1), word aligned. keeps D0/D5
  1108                          movedown:
  1109  0c8c 46066604           	+LSR32 d1
  1110  0c90 a5040506           	+TST32 d1
  1111  0c94 f01d               	beq @r
  1112  0c96 a00000             	ldy #0
  1113  0c99 b724               -	lda [a1],y
  1114  0c9b 9728               	sta [a2],y
  1115  0c9d c8                 	iny
  1116  0c9e c8                 	iny
  1117  0c9f d004               	bne +
  1118  0ca1 e626               	inc a1+2			; on to the next 64K
  1119  0ca3 e62a               	inc a2+2
  1120  0ca5 a504d002c606c604   +	+DEC32 d1
  1121  0cad a5040506           	+TST32 d1
  1122  0cb1 d0e6               	bne -
  1123                          @r:
  1124  0cb3 60                 	rts
  1125                          
  1126                          ; move the D1 bytes ending at A1 up by D5 bytes (word aligned). keeps A0/D5
  1127                          moveup:
  1128  0cb4 18                 	clc
  1129  0cb5 a524               	lda a1
  1130  0cb7 6514               	adc d5
  1131  0cb9 8528               	sta a2
  1132  0cbb a526               	lda a1+2
  1133  0cbd 6516               	adc d5+2
  1134  0cbf 852a               	sta a2+2
  1135  0cc1 46066604           	+LSR32 d1
  1136  0cc5 a5040506           	+TST32 d1
  1137  0cc9 f020               	beq @r
  1138  0ccb a00000             	ldy #0
  1139  0cce c00000             -	cpy #0
  1140  0cd1 d004               	bne +
  1141  0cd3 c626               	dec a1+2			; Y wraps: down to the 64K below
  1142  0cd5 c62a               	dec a2+2
  1143  0cd7 88                 +	dey
  1144  0cd8 88                 	dey
  1145  0cd9 b724               	lda [a1],y
  1146  0cdb 9728               	sta [a2],y
  1147  0cdd a504d002c606c604   	+DEC32 d1
  1148  0ce5 a5040506           	+TST32 d1
  1149  0ce9 d0e3               	bne -
  1150                          @r:
  1151  0ceb 60                 	rts
  1152                          
  1153                          ; NEW: no program, nothing else either
  1154                          do_new:
  1155  0cec 18a5386900408520...	+LEAD D_SIZE, a0
  1156  0cfb a90000             	lda #0
  1157  0cfe 8720               	sta [a0]
  1158  0d00 a01000             	ldy #D_PRGEND
  1159  0d03 205002             	jsr cr_puta0
  1160  0d06 a04000             	ldy #D_CONTPTR
  1161  0d09 206602             	jsr cr_sty0
  1162                          	; fall into clear_all
  1163                          
  1164                          ; CLEAR: forget the variables, strings, the control stack and the READ position, and
  1165                          ; close the files
  1166                          clear_all:
  1167  0d0c 20a5a9             	jsr sx_clear			; (the sprites hidden and off)
  1168  0d0f 208193             	jsr closeall
  1169  0d12 a00c00             	ldy #D_MEMTOP
  1170  0d15 205b02             	jsr cr_geta0
  1171  0d18 a01400             	ldy #D_VARBOT
  1172  0d1b 205002             	jsr cr_puta0
  1173  0d1e a02000             	ldy #D_TMPPTR
  1174  0d21 205002             	jsr cr_puta0
  1175  0d24 20770c             	jsr cr_pe2
  1176  0d27 a5248520a5268522   	+MOV32 a1, a0
  1177  0d2f a01800             	ldy #D_STRBOT
  1178  0d32 205002             	jsr cr_puta0
  1179  0d35 a01c00             	ldy #D_STRTOP
  1180  0d38 205002             	jsr cr_puta0
  1181  0d3b a02400             	ldy #D_GARBAGE
  1182  0d3e 206602             	jsr cr_sty0
  1183  0d41 a04400             	ldy #D_GCROOT
  1184  0d44 206602             	jsr cr_sty0
  1185  0d47 a02e07             	ldy #D_ONERRF			; and D_INERR
  1186  0d4a a90000             	lda #0
  1187  0d4d 9738               	sta [a6],y
  1188  0d4f a05207e220a90097...	+CLRDB D_LBLOK
  1189  0d5a 203e02             	jsr cr_cspinit
  1190  0d5d 18a5386900408520...	+LEAD D_SIZE, a0
  1191                          	; fall into restore_at
  1192                          
  1193                          ; RESTORE to the line at A0
  1194                          restore_at:
  1195  0d6c a03400             	ldy #D_DATLIN
  1196  0d6f 205002             	jsr cr_puta0
  1197  0d72 18a5206906008520...	+ADDI32 LH, a0
  1198  0d81 a03800             	ldy #D_DATPTR
  1199  0d84 205002             	jsr cr_puta0
  1200  0d87 a05a00e220a90097...	+CLRDB D_DATIN
  1201  0d92 60                 	rts
  1202                          
  1203                          ; ---------------------------------------------------------------- console
  1204                          
  1205                          ; print D0.B. keeps all registers
  1206                          putc:
  1207  0d93 a0d007             	ldy #D_OUTPTR
  1208  0d96 b738               	lda [a6],y
  1209  0d98 c8                 	iny
  1210  0d99 c8                 	iny
  1211  0d9a 1738               	ora [a6],y
  1212  0d9c d067               	bne @mem
  1213  0d9e a0f807b73829ff00   	+LDDB D_FOUT
  1214  0da6 d00f               	bne @file
  1215  0da8 e220               	+A8
  1216  0daa a500               	lda d0
  1217  0dac 8f12fc1b           	sta IO_CON_CHAROUT
  1218  0db0 8f13fc1b           	sta IO_CON_REGISTER
  1219  0db4 c220               	+A16
  1220  0db6 60                 	rts
  1221                          @file:
  1222  0db7 da                 	phx
  1223  0db8 d402d400           	+PUSH32 d0
  1224  0dbc d40ad408           	+PUSH32 d2
  1225  0dc0 d40ed40c           	+PUSH32 d3
  1226  0dc4 d422d420           	+PUSH32 a0
  1227  0dc8 3a                 	dec
  1228  0dc9 850c               	sta d3
  1229  0dcb 640e               	stz d3+2
  1230  0dcd a500               	lda d0
  1231  0dcf e220               	+A8
  1232  0dd1 8fe00f00           	sta+3 FBYTE
  1233  0dd5 c220               	+A16
  1234  0dd7 a9e00f8520a90000...	+LDI32 FBYTE, a0
  1235  0de1 a90100             	lda #1
  1236  0de4 8508               	sta d2
  1237  0de6 640a               	stz d2+2
  1238  0de8 20af93             	jsr fwrite
  1239  0deb 688520688522       	+POP32 a0
  1240  0df1 68850c68850e       	+POP32 d3
  1241  0df7 68850868850a       	+POP32 d2
  1242  0dfd 688500688502       	+POP32 d0
  1243  0e03 fa                 	plx
  1244  0e04 60                 	rts
  1245                          @mem:
  1246  0e05 d422d420           	+PUSH32 a0
  1247  0e09 a0d007             	ldy #D_OUTPTR
  1248  0e0c 205b02             	jsr cr_geta0
  1249  0e0f e220               	+A8
  1250  0e11 a500               	lda d0
  1251  0e13 c90d               	cmp #13
  1252  0e15 d002               	bne +
  1253  0e17 a90a               	lda #10				; lines end with a line feed in memory
  1254  0e19 8720               +	sta [a0]
  1255  0e1b c220               	+A16
  1256  0e1d e620d002e622       	+INC32 a0
  1257  0e23 a0d007             	ldy #D_OUTPTR
  1258  0e26 205002             	jsr cr_puta0
  1259  0e29 688520688522       	+POP32 a0
  1260  0e2f 60                 	rts
  1261                          
  1262                          crlf:
  1263  0e30 a90d00             	lda #13
  1264  0e33 8003               	bra cr_putca
  1265                          
  1266                          space:
  1267  0e35 a92000             	lda #' '
  1268                          	; fall into cr_putca
  1269                          
  1270                          ; print A.B. keeps all the pseudo registers (and X)
  1271                          cr_putca:
  1272  0e38 d400               	pei (d0)
  1273  0e3a 8500               	sta d0
  1274  0e3c 20930d             	jsr putc
  1275  0e3f 68                 	pla
  1276  0e40 8500               	sta d0
  1277  0e42 60                 	rts
  1278                          
  1279                          ; start a new line unless the cursor is at the left edge
  1280                          col0:
  1281  0e43 af14fc1b           	lda IO_CON_CURSORH
  1282  0e47 29ff00             	and #$ff
  1283  0e4a d0e4               	bne crlf
  1284  0e4c 60                 	rts
  1285                          
  1286                          ; print the zero terminated string after the call. keeps all registers
  1287                          pstr:
  1288  0e4d a301               	lda 1,s				; the JSR's last byte
  1289  0e4f aa                 	tax
  1290  0e50 e8                 -	inx
  1291  0e51 bd0000             	lda+2 0,x			; (DB = the code bank)
  1292  0e54 29ff00             	and #$ff
  1293  0e57 f005               	beq +
  1294  0e59 20380e             	jsr cr_putca
  1295  0e5c 80f2               	bra -
  1296  0e5e 8a                 +	txa				; return after the zero
  1297  0e5f 8301               	sta 1,s
  1298  0e61 60                 	rts
  1299                          
  1300                          ; is putc writing to a file (D_FOUT, and D_OUTPTR is 0)? carry set if so, A = the file
  1301                          ; index
  1302                          cr_tofile:
  1303  0e62 a0d007b738c8c817...	+TSTD32 D_OUTPTR
  1304  0e6b d00d               	bne @no
  1305  0e6d a0f807b73829ff00   	+LDDB D_FOUT
  1306  0e75 f003               	beq @no
  1307  0e77 3a                 	dec
  1308  0e78 38                 	sec
  1309  0e79 60                 	rts
  1310                          @no:
  1311  0e7a 18                 	clc
  1312  0e7b 60                 	rts
  1313                          
  1314                          ; print the zero terminated string at A0. keeps all registers
  1315                          puts:
  1316  0e7c 20620e             	jsr cr_tofile			; to a file: in one WRITE
  1317  0e7f 9033               	bcc @c
  1318  0e81 d402d400           	+PUSH32 d0
  1319  0e85 d406d404           	+PUSH32 d1
  1320  0e89 d422d420           	+PUSH32 a0
  1321  0e8d a00000             	ldy #0
  1322  0e90 b720               -	lda [a0],y
  1323  0e92 29ff00             	and #$ff
  1324  0e95 f003               	beq +
  1325  0e97 c8                 	iny
  1326  0e98 80f6               	bra -
  1327  0e9a 8404               +	sty d1
  1328  0e9c 6406               	stz d1+2
  1329  0e9e 20c70e             	jsr putn
  1330  0ea1 688520688522       	+POP32 a0
  1331  0ea7 688504688506       	+POP32 d1
  1332  0ead 688500688502       	+POP32 d0
  1333  0eb3 60                 	rts
  1334                          @c:
  1335  0eb4 a00000             	ldy #0
  1336  0eb7 b720               -	lda [a0],y
  1337  0eb9 29ff00             	and #$ff
  1338  0ebc f008               	beq +
  1339  0ebe 5a                 	phy
  1340  0ebf 20380e             	jsr cr_putca
  1341  0ec2 7a                 	ply
  1342  0ec3 c8                 	iny
  1343  0ec4 80f1               	bra -
  1344  0ec6 60                 +	rts
  1345                          
  1346                          ; print D1 bytes at A0 (-> A0 after them, D1 = 0)
  1347                          putn:
  1348  0ec7 a5040506           	+TST32 d1
  1349  0ecb f058               	beq @r
  1350  0ecd 20620e             	jsr cr_tofile			; to a file: in one WRITE
  1351  0ed0 9035               	bcc @l
  1352  0ed2 d40ad408           	+PUSH32 d2
  1353  0ed6 d40ed40c           	+PUSH32 d3
  1354  0eda 850c               	sta d3
  1355  0edc 640e               	stz d3+2
  1356  0ede a5048508a506850a   	+MOV32 d1, d2
  1357  0ee6 20af93             	jsr fwrite
  1358  0ee9 18a52065048520a5...	+ADD32 d1, a0
  1359  0ef6 6404               	stz d1
  1360  0ef8 6406               	stz d1+2
  1361  0efa 68850c68850e       	+POP32 d3
  1362  0f00 68850868850a       	+POP32 d2
  1363  0f06 60                 	rts
  1364                          @l:
  1365  0f07 a72029ff00         -	+GETC a0
  1366  0f0c 8500               	sta d0
  1367  0f0e 20930d             	jsr putc
  1368  0f11 e620d002e622       	+INC32 a0
  1369  0f17 a504d002c606c604   	+DEC32 d1
  1370  0f1f a5040506           	+TST32 d1
  1371  0f23 d0e2               	bne -
  1372                          @r:
  1373  0f25 60                 	rts
  1374                          
  1375                          ; print D0:D1 as a signed decimal number
  1376                          pint:
  1377  0f26 20cf79             	jsr itoa
  1378  0f29 4c7c0e             	jmp puts
  1379                          
  1380                          ; wait for a key -> D0 (Z set if it's 0)
  1381                          getkey:
  1382  0f2c af00fc1b           	lda IO_KEYQ_SIZE
  1383  0f30 29ff00             	and #$ff
  1384  0f33 f0f7               	beq getkey
  1385  0f35 e220               	+A8
  1386  0f37 af01fc1b           	lda IO_KEYQ_WAITING
  1387  0f3b 8f02fc1b           	sta IO_KEYQ_DEQUEUE
  1388  0f3f c220               	+A16
  1389  0f41 29ff00             	and #$ff
  1390  0f44 8500               	sta d0
  1391  0f46 6402               	stz d0+2
  1392  0f48 60                 	rts
  1393                          
  1394                          ; read a line into D_INBUF -> A0. N set (D0 = -1) if Ctrl-Z was pressed
  1395                          inputline:
  1396  0f49 18a5386900028520...	+LEAD D_INBUF, a0
  1397  0f58 64046406           	+CLR32 d1
  1398                          @l:
  1399  0f5c 202c0f             	jsr getkey
  1400  0f5f c90d00             	cmp #13
  1401  0f62 f042               	beq @cr
  1402  0f64 c90800             	cmp #8
  1403  0f67 f026               	beq @bs
  1404  0f69 c91a00             	cmp #BRKKEY
  1405  0f6c f05a               	beq @brk
  1406  0f6e c92000             	cmp #' '
  1407  0f71 90e9               	bcc @l
  1408  0f73 a504               	lda d1
  1409  0f75 c9fa00             	cmp #250
  1410  0f78 b0e2               	bcs @l
  1411  0f7a e220               	+A8
  1412  0f7c a500               	lda d0
  1413  0f7e 8720               	sta [a0]
  1414  0f80 c220               	+A16
  1415  0f82 e620d002e622       	+INC32 a0
  1416  0f88 e604               	inc d1
  1417  0f8a 20930d             	jsr putc
  1418  0f8d 80cd               	bra @l
  1419                          @bs:
  1420  0f8f a504               	lda d1
  1421  0f91 f0c9               	beq @l
  1422  0f93 c604               	dec d1
  1423  0f95 a520d002c622c620   	+DEC32 a0
  1424  0f9d 204d0e             	jsr pstr
  1425  0fa0 08200800           	!by 8,' ',8,0
  1426  0fa4 80b6               	bra @l
  1427                          @cr:
  1428  0fa6 e220               	+A8
  1429  0fa8 a900               	lda #0
  1430  0faa 8720               	sta [a0]
  1431  0fac c220               	+A16
  1432  0fae 20300e             	jsr crlf
  1433  0fb1 18a5386900028520...	+LEAD D_INBUF, a0
  1434  0fc0 64006402           	+CLR32 d0
  1435  0fc4 a90000             	lda #0				; Z set, N clear
  1436  0fc7 60                 	rts
  1437                          @brk:
  1438  0fc8 204d0e             	jsr pstr
  1439  0fcb 5e5a0d00           	!tx "^Z",13,0
  1440  0fcf a9ffff             	lda #$ffff
  1441  0fd2 8500               	sta d0
  1442  0fd4 8502               	sta d0+2			; N set
  1443  0fd6 60                 	rts
  1444                          
  1445                          ; ---------------------------------------------------------------- text scanning
  1446                          
  1447                          ; skip spaces at A5 (A = the next character)
  1448                          skipsp:
  1449  0fd7 a73429ff00         	+GETC a5
  1450  0fdc c92000             	cmp #' '
  1451  0fdf d008               	bne +
  1452  0fe1 e634d002e636       	+INC32 a5
  1453  0fe7 80ee               	bra skipsp
  1454  0fe9 60                 +	rts
  1455                          
  1456                          ; skip spaces at A5, then D0 = the next character (not taken). Z set at the end of the line
  1457                          peek:
  1458  0fea 20d70f             	jsr skipsp
  1459  0fed c9ac00             	cmp #TK_APOS			; a ' comment counts as the end of the line (D0 = 0),
  1460  0ff0 d003               	bne cr_setd0			; so it can follow any statement
  1461  0ff2 a90000             	lda #0
  1462                          cr_setd0:
  1463  0ff5 8500               	sta d0
  1464  0ff7 6402               	stz d0+2
  1465  0ff9 aa                 	tax				; Z set if it's 0
  1466  0ffa 60                 	rts
  1467                          
  1468                          ; the next character must be D0, take it
  1469                          expect:
  1470  0ffb a500               	lda d0
  1471  0ffd 48                 	pha
  1472  0ffe 20ea0f             	jsr peek
  1473  1001 68                 	pla
  1474  1002 4500               	eor d0
  1475  1004 29ff00             	and #$ff
  1476  1007 d007               	bne +
  1477  1009 e634d002e636       	+INC32 a5
  1478  100f 60                 	rts
  1479  1010 a900004c591e       +	+ERROR E_SN
  1480                          
  1481                          ; is D0.B a letter? carry clear if so
  1482                          isalpha:
  1483  1016 a500               	lda d0
  1484  1018 29ff00             	and #$ff
  1485                          ; the same for A (keeps A, X, Y)
  1486                          cr_isal:
  1487  101b c94100             	cmp #'A'
  1488  101e 900e               	bcc cr_no
  1489  1020 c95b00             	cmp #'Z'+1
  1490  1023 9008               	bcc +
  1491  1025 c96100             	cmp #'a'
  1492  1028 9004               	bcc cr_no
  1493  102a c97b00             	cmp #'z'+1			; carry clear if below
  1494  102d 60                 +	rts
  1495                          cr_no:
  1496  102e 38                 	sec
  1497  102f 60                 	rts
  1498                          
  1499                          ; is D0.B a digit? carry clear if so
  1500                          isdigit:
  1501  1030 a500               	lda d0
  1502  1032 29ff00             	and #$ff
  1503                          ; the same for A (keeps A, X, Y)
  1504                          cr_isdg:
  1505  1035 c93000             	cmp #'0'
  1506  1038 90f4               	bcc cr_no
  1507  103a c93a00             	cmp #'9'+1			; carry clear if below
  1508  103d 60                 	rts
  1509                          
  1510                          ; is D0.B the start of a jump target (a digit or the * of a label)? carry clear if so
  1511                          isjump:
  1512  103e a500               	lda d0
  1513  1040 29ff00             	and #$ff
  1514  1043 c92a00             	cmp #'*'
  1515  1046 d0ed               	bne cr_isdg
  1516  1048 18                 	clc
  1517  1049 60                 	rts
  1518                          
  1519                          ; can D0.B be in a label (letters, digits, _)? carry clear if so
  1520                          islabel:
  1521  104a a500               	lda d0
  1522  104c 29ff00             	and #$ff
  1523                          ; the same for A (keeps A, X, Y)
  1524                          cr_islab:
  1525  104f c95f00             	cmp #'_'
  1526  1052 f005               	beq +
  1527  1054 201b10             	jsr cr_isal
  1528  1057 b0dc               	bcs cr_isdg
  1529  1059 18                 +	clc
  1530  105a 60                 	rts
  1531                          
  1532                          ; A0 at a statement: move it to the ':' or the zero that ends it (keeps D1-D7/A1-A4)
  1533                          skipstmt:
  1534                          @l:
  1535  105b a72029ff00         	+GETC a0
  1536  1060 f036               	beq @e
  1537  1062 c93a00             	cmp #':'
  1538  1065 f031               	beq @e
  1539  1067 c92200             	cmp #34
  1540  106a d01a               	bne @t
  1541  106c e620d002e622       	+INC32 a0
  1542                          @q:
  1543  1072 a72029ff00         	+GETC a0
  1544  1077 f01f               	beq @e
  1545  1079 e620d002e622       	+INC32 a0
  1546  107f c92200             	cmp #34
  1547  1082 d0ee               	bne @q
  1548  1084 80d5               	bra @l
  1549                          @t:
  1550  1086 c98e00             	cmp #TK_REM
  1551  1089 f012               	beq skipeol
  1552  108b c9ac00             	cmp #TK_APOS
  1553  108e f00d               	beq skipeol
  1554  1090 e620d002e622       	+INC32 a0
  1555  1096 80c3               	bra @l
  1556                          @e:
  1557  1098 8500               	sta d0
  1558  109a 6402               	stz d0+2
  1559  109c 60                 	rts
  1560                          
  1561                          ; A0 to the zero at the end of the line
  1562                          skipeol:
  1563  109d a72029ff00         	+GETC a0
  1564  10a2 f008               	beq +
  1565  10a4 e620d002e622       	+INC32 a0
  1566  10aa 80f1               	bra skipeol
  1567  10ac 60                 +	rts
  1568                          
  1569                          ; A0 at the ':' or zero after a statement in line A1: go to the start of the next statement
  1570                          ; (into the next line if need be). N set (D0 = -1) at the end of the program
  1571                          nextstmt:
  1572  10ad a72029ff00         	+GETC a0
  1573  10b2 f008               	beq @nl
  1574  10b4 e620d002e622       	+INC32 a0
  1575  10ba 801e               	bra @ok
  1576                          @nl:
  1577  10bc a724               	lda [a1]
  1578  10be 18                 	clc
  1579  10bf 6524               	adc a1
  1580  10c1 8524               	sta a1
  1581  10c3 9002               	bcc +
  1582  10c5 e626               	inc a1+2
  1583  10c7 a724               +	lda [a1]
  1584  10c9 f017               	beq @end
  1585  10cb 18                 	clc
  1586  10cc a524               	lda a1
  1587  10ce 690600             	adc #LH
  1588  10d1 8520               	sta a0
  1589  10d3 a526               	lda a1+2
  1590  10d5 690000             	adc #0
  1591  10d8 8522               	sta a0+2
  1592                          @ok:
  1593  10da 64006402           	+CLR32 d0
  1594  10de a90000             	lda #0
  1595  10e1 60                 	rts
  1596                          @end:
  1597  10e2 a9ffff             	lda #$ffff
  1598  10e5 8500               	sta d0
  1599  10e7 8502               	sta d0+2
  1600  10e9 60                 	rts
  1601                          
  1602                          ; skip spaces at A0, D0 = the next byte (Z set if it's 0)
  1603                          peeka0:
  1604  10ea a72029ff00         	+GETC a0
  1605  10ef c92000             	cmp #' '
  1606  10f2 d008               	bne +
  1607  10f4 e620d002e622       	+INC32 a0
  1608  10fa 80ee               	bra peeka0
  1609  10fc 4cf50f             +	jmp cr_setd0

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
     9  10ff a734               	lda [a5]
    10  1101 e634d002e636       	+INC32 a5
    11  1107 29ff00             	and #$00ff
    12  110a 8500               	sta d0
    13  110c 60                 	rts
    14                          tk_peek5:				; A = d0 = the byte at A5 (not taken), Z set if 0
    15  110d a734               	lda [a5]
    16  110f 29ff00             	and #$00ff
    17  1112 8500               	sta d0
    18  1114 60                 	rts
    19                          tk_put:					; the byte at A1 = A, A1 + 1. keeps A
    20  1115 e220               	+A8
    21  1117 8724               	sta [a1]
    22  1119 c220               	+A16
    23  111b e624d002e626       	+INC32 a1
    24  1121 60                 	rts
    25                          tk_g1:					; A = the byte at A1 (taken), Z set if 0
    26  1122 a724               	lda [a1]
    27  1124 e624d002e626       	+INC32 a1
    28  112a 29ff00             	and #$00ff
    29  112d 60                 	rts
    30                          tk_chk:					; Line too long unless A1 - A3 < MAXLINE
    31  112e a524               	lda a1
    32  1130 38                 	sec
    33  1131 e52c               	sbc a3
    34  1133 c9f401             	cmp #MAXLINE
    35  1136 b001               	bcs +
    36  1138 60                 	rts
    37  1139 a914004c591e       +	+ERROR E_LL
    38                          tk_wput:				; D_WORD(A6) + D2 = A (a byte), D2 + 1
    39  113f 48                 	pha
    40  1140 a508               	lda d2
    41  1142 18                 	clc
    42  1143 698001             	adc #D_WORD
    43  1146 a8                 	tay
    44  1147 68                 	pla
    45  1148 e220               	+A8
    46  114a 9738               	sta [a6],y
    47  114c c220               	+A16
    48  114e e608               	inc d2
    49  1150 60                 	rts
    50                          
    51                          ; crunch the text at A5 into tokens at A1. Keywords are whole words, so they have to be
    52                          ; separated from names (FOR I=1 TO 10, not FORI=1TO10). Letters outside strings, REM and
    53                          ; DATA are made upper case. Returns A1 after the final zero
    54                          crunch:
    55  1151 a524852ca526852e   	+MOV32 a1,a3			; start, for the length check
    56                          @l:
    57  1159 202e11             	jsr tk_chk
    58  115c 20ff10             	jsr tk_get5
    59  115f d003               	bne +
    60  1161 82d901             	brl @end
    61  1164 c92200             +	cmp #'"'
    62  1167 f02f               	beq @str
    63  1169 c93f00             	cmp #'?'
    64  116c f019               	beq @print
    65  116e c92700             	cmp #$27
    66  1171 f01c               	beq @apos
    67  1173 c92a00             	cmp #'*'
    68  1176 f035               	beq @star
    69  1178 201610             	jsr isalpha
    70  117b b003               	bcs +
    71  117d 829100             	brl @word
    72  1180 a500               +	lda d0
    73  1182 201511             	jsr tk_put
    74  1185 80d2               	bra @l
    75                          @print:
    76  1187 a99200             	lda #TK_PRINT
    77  118a 201511             	jsr tk_put
    78  118d 80ca               	bra @l
    79                          @apos:
    80  118f a9ac00             	lda #TK_APOS
    81  1192 201511             	jsr tk_put
    82  1195 826101             	brl @raw
    83                          @str:
    84  1198 201511             	jsr tk_put
    85                          @sl:
    86  119b 20ff10             	jsr tk_get5
    87  119e d003               	bne +
    88  11a0 829a01             	brl @end
    89  11a3 201511             +	jsr tk_put
    90  11a6 c92200             	cmp #'"'
    91  11a9 d0f0               	bne @sl
    92  11ab 80ac               	bra @l
    93                          @star:
    94                          	; *name is a label at the start of a statement or after GOTO, GOSUB, THEN, ELSE,
    95                          	; RESTORE, RUN, RESUME or a comma (ON ... GOTO); anywhere else * multiplies
    96  11ad 201511             	jsr tk_put
    97  11b0 200d11             	jsr tk_peek5
    98  11b3 201610             	jsr isalpha
    99  11b6 b0a1               	bcs @l
   100  11b8 a524               	lda a1
   101  11ba 18                 	clc				; Y = the offset of the * from the start, minus 1
   102  11bb e52c               	sbc a3
   103  11bd a8                 	tay
   104                          @sb:
   105  11be c00000             	cpy #0
   106  11c1 f020               	beq @lab			; the start of the line
   107  11c3 88                 	dey
   108  11c4 b72c               	lda [a3],y
   109  11c6 29ff00             	and #$00ff
   110  11c9 c92000             	cmp #' '
   111  11cc f0f0               	beq @sb
   112  11ce 8540               	sta t0
   113  11d0 a20800             	ldx #@aftere-@after-1
   114  11d3 bd0812             -	lda @after,x
   115  11d6 29ff00             	and #$00ff
   116  11d9 c540               	cmp t0
   117  11db f006               	beq @lab
   118  11dd ca                 	dex
   119  11de 10f3               	bpl -
   120  11e0 8276ff             	brl @l
   121                          @lab:
   122  11e3 200d11             	jsr tk_peek5
   123  11e6 204a10             	jsr islabel
   124  11e9 9003               	bcc +
   125  11eb 826bff             	brl @l
   126  11ee e634d002e636       +	+INC32 a5
   127  11f4 a500               	lda d0
   128  11f6 c96100             	cmp #'a'
   129  11f9 9008               	bcc @lu
   130  11fb c97b00             	cmp #'z'+1
   131  11fe b003               	bcs @lu
   132  1200 29df00             	and #$00df
   133                          @lu:
   134  1203 201511             	jsr tk_put
   135  1206 80db               	bra @lab
   136                          @after:
   137  1208 3a2c888cc1a28b89...	!byte ':',',',TK_GOTO,TK_GOSUB,TK_THEN,TK_ELSE,TK_RESTORE,TK_RUN,TK_RESUME
   138                          @aftere:
   139                          @word:
   140                          	; a name or a keyword: letters and digits, then maybe $ % &
   141  1211 6408               	stz d2				; length
   142  1213 a534d002c636c634   	+DEC32 a5
   143                          @wl:
   144  121b 200d11             	jsr tk_peek5
   145  121e 201610             	jsr isalpha
   146  1221 9005               	bcc @wc
   147  1223 203010             	jsr isdigit
   148  1226 b01c               	bcs @wsfx
   149                          @wc:
   150  1228 a500               	lda d0
   151  122a c96100             	cmp #'a'
   152  122d 9003               	bcc @wu
   153  122f e92000             	sbc #$20
   154                          @wu:
   155  1232 e634d002e636       	+INC32 a5
   156  1238 a608               	ldx d2
   157  123a e02800             	cpx #40
   158  123d b0dc               	bcs @wl				; much too long to be anything; the name check catches it
   159  123f 203f11             	jsr tk_wput
   160  1242 80d7               	bra @wl
   161                          @wsfx:
   162  1244 a500               	lda d0
   163  1246 c92400             	cmp #'$'
   164  1249 f01c               	beq @ws
   165  124b c92500             	cmp #'%'
   166  124e f017               	beq @ws
   167  1250 c92600             	cmp #'&'
   168  1253 d01d               	bne @we
   169  1255 a00100             	ldy #1
   170  1258 b734               	lda [a5],y
   171  125a 29ff00             	and #$00ff
   172  125d c94800             	cmp #'H'			; A&H.. would be odd; &H after a name is not a suffix
   173  1260 f010               	beq @we
   174  1262 c96800             	cmp #'h'
   175  1265 f00b               	beq @we
   176                          @ws:
   177  1267 e634d002e636       	+INC32 a5
   178  126d a500               	lda d0
   179  126f 203f11             	jsr tk_wput
   180                          @we:
   181  1272 a90000             	lda #0
   182  1275 203f11             	jsr tk_wput
   183  1278 204d13             	jsr findkw
   184  127b a500               	lda d0
   185  127d d03f               	bne @kw
   186                          	; FNname / PROCname: the FN or PROC keyword, then the name
   187  127f a08001             	ldy #D_WORD
   188  1282 b738               	lda [a6],y
   189  1284 c9464e             	cmp #'F'+'N'*256
   190  1287 d013               	bne @pr
   191  1289 a08201             	ldy #D_WORD+2
   192  128c 204313             	jsr tk_isal
   193  128f b050               	bcs @name
   194  1291 a9cc00             	lda #TK_FN
   195  1294 201511             	jsr tk_put
   196  1297 a98201             	lda #D_WORD+2
   197  129a 8048               	bra @nl0
   198                          @pr:
   199  129c c95052             	cmp #'P'+'R'*256
   200  129f d040               	bne @name
   201  12a1 a08201             	ldy #D_WORD+2
   202  12a4 b738               	lda [a6],y
   203  12a6 c94f43             	cmp #'O'+'C'*256
   204  12a9 d036               	bne @name
   205  12ab a08401             	ldy #D_WORD+4
   206  12ae 204313             	jsr tk_isal
   207  12b1 b02e               	bcs @name
   208  12b3 a9c000             	lda #TK_PROC
   209  12b6 201511             	jsr tk_put
   210  12b9 a98401             	lda #D_WORD+4
   211  12bc 8026               	bra @nl0
   212                          @kw:
   213  12be c900ff             	cmp #TK_EXT*256
   214  12c1 900e               	bcc @k1
   215  12c3 48                 	pha
   216  12c4 a9ff00             	lda #TK_EXT			; a two byte token
   217  12c7 201511             	jsr tk_put
   218  12ca 68                 	pla
   219  12cb 201511             	jsr tk_put
   220  12ce 8288fe             	brl @l
   221                          @k1:
   222  12d1 201511             	jsr tk_put
   223  12d4 c98e00             	cmp #TK_REM
   224  12d7 f020               	beq @raw
   225  12d9 c98300             	cmp #TK_DATA
   226  12dc f028               	beq @data
   227  12de 8278fe             	brl @l
   228                          @name:
   229  12e1 a98001             	lda #D_WORD
   230                          @nl0:
   231  12e4 8508               	sta d2
   232                          @nl:
   233  12e6 a408               	ldy d2
   234  12e8 b738               	lda [a6],y
   235  12ea 29ff00             	and #$00ff
   236  12ed d003               	bne +
   237  12ef 8267fe             	brl @l
   238  12f2 201511             +	jsr tk_put
   239  12f5 e608               	inc d2
   240  12f7 80ed               	bra @nl
   241                          @raw:
   242                          	; the rest of the line as it is
   243  12f9 202e11             	jsr tk_chk
   244  12fc 20ff10             	jsr tk_get5
   245  12ff f03c               	beq @end
   246  1301 201511             	jsr tk_put
   247  1304 80f3               	bra @raw
   248                          @data:
   249                          	; as it is, up to a ':' outside quotes
   250  1306 6404               	stz d1				; in quotes
   251                          @dl:
   252  1308 202e11             	jsr tk_chk
   253  130b 200d11             	jsr tk_peek5
   254  130e f027               	beq @end0
   255  1310 c92200             	cmp #'"'
   256  1313 d007               	bne @dq
   257  1315 a504               	lda d1
   258  1317 49ff00             	eor #$00ff
   259  131a 8504               	sta d1
   260                          @dq:
   261  131c a504               	lda d1
   262  131e d00a               	bne @dc
   263  1320 a500               	lda d0
   264  1322 c93a00             	cmp #':'
   265  1325 d003               	bne @dc
   266  1327 822ffe             	brl @l
   267                          @dc:
   268  132a e634d002e636       	+INC32 a5
   269  1330 a500               	lda d0
   270  1332 201511             	jsr tk_put
   271  1335 80d1               	bra @dl
   272                          @end0:
   273  1337 e634d002e636       	+INC32 a5
   274                          @end:
   275  133d a90000             	lda #0
   276  1340 4c1511             	jmp tk_put
   277                          
   278                          ; is the byte at D_WORD+Y(A6) a letter? carry clear if so (d0 = it)
   279                          tk_isal:
   280  1343 b738               	lda [a6],y
   281  1345 29ff00             	and #$00ff
   282  1348 8500               	sta d0
   283  134a 4c1610             	jmp isalpha
   284                          
   285                          ; look up the word at D_WORD. D0 = its token, or 0. keeps the pseudo registers but d0
   286                          findkw:
   287  134d a20016             	ldx #kwtab
   288  1350 a98000             	lda #$80
   289  1353 206213             	jsr tk_find
   290  1356 d009               	bne @r
   291  1358 a2d913             	ldx #kwtab2
   292  135b a901ff             	lda #TK_EXT*256+1		; two byte tokens
   293  135e 206213             	jsr tk_find
   294                          @r:
   295  1361 60                 	rts
   296                          
   297                          ; look in table X (numbered from A): D0 = the token, Z clear if found
   298                          tk_find:
   299  1362 8540               	sta t0
   300                          @l:
   301  1364 bd0000             	lda+2 0,x
   302  1367 29ff00             	and #$00ff
   303  136a f02a               	beq @no				; end of the table
   304  136c a08001             	ldy #D_WORD
   305  136f e220               	+A8
   306                          @c:
   307  1371 bd0000             	lda+2 0,x
   308  1374 d738               	cmp [a6],y
   309  1376 d00f               	bne @skip
   310  1378 e8                 	inx
   311  1379 c8                 	iny
   312  137a c900               	cmp #0
   313  137c d0f3               	bne @c
   314  137e c220               	+A16
   315  1380 a540               	lda t0
   316  1382 8500               	sta d0
   317  1384 6402               	stz d0+2
   318  1386 60                 	rts
   319                          @skip:
   320  1387 c220               	+A16
   321                          @s:
   322  1389 bd0000             	lda+2 0,x
   323  138c e8                 	inx
   324  138d 29ff00             	and #$00ff
   325  1390 d0f7               	bne @s
   326  1392 e640               	inc t0
   327  1394 80ce               	bra @l
   328                          @no:
   329  1396 6400               	stz d0
   330  1398 6402               	stz d0+2
   331  139a a90000             	lda #0
   332  139d 60                 	rts
   333                          
   334                          ; X = the address of string A (0 = the first) of the zero separated table X. uses A, Y
   335                          tk_nth:
   336  139e a8                 	tay
   337  139f f00c               	beq @r
   338                          @s:
   339  13a1 bd0000             	lda+2 0,x
   340  13a4 e8                 	inx
   341  13a5 29ff00             	and #$00ff
   342  13a8 d0f7               	bne @s
   343  13aa 88                 	dey
   344  13ab d0f4               	bne @s
   345                          @r:
   346  13ad 60                 	rts
   347                          
   348                          ; print keyword D0 (a token). keeps the pseudo registers
   349                          putkw:
   350  13ae a500               	lda d0
   351  13b0 297f00             	and #$007f
   352  13b3 a20016             	ldx #kwtab
   353  13b6 8009               	bra tk_putn
   354                          
   355                          ; print two byte keyword D0 (the TX_ number). keeps the pseudo registers
   356                          putkwx:
   357  13b8 a500               	lda d0
   358  13ba 29ff00             	and #$00ff
   359  13bd 3a                 	dec
   360  13be a2d913             	ldx #kwtab2
   361                          ; print string A of table X (code bank). keeps the pseudo registers
   362                          tk_putn:
   363  13c1 209e13             	jsr tk_nth
   364  13c4 d422d420           	+PUSH32 a0
   365  13c8 8620               	stx a0
   366  13ca a91d00             	lda #CB>>16
   367  13cd 8522               	sta a0+2
   368  13cf 207c0e             	jsr puts
   369  13d2 688520688522       	+POP32 a0
   370  13d8 60                 	rts
   371                          
   372                          ; the keywords with two byte tokens ($ff, then 1, 2, ...)
   373                          kwtab2:
   374  13d9 54494d4547455400...	!tx "TIMEGET",0,"TIME$",0,"TIMEYEAR",0,"TIMEMONTH",0,"TIMEDOM",0,"TIMEDOW",0
   375  140a 54494d45484f5552...	!tx "TIMEHOUR",0,"TIMEMINUTE",0,"TIMESECOND",0,"TIMEMS",0,"TIMEEPOCH",0
   376  143a 48454c5000504143...	!tx "HELP",0,"PACK",0,"UNPACK",0,"GRADRECTANGLE",0,"GRADCIRCLE",0,"DITHER",0,"DRAWTEXT",0,"TEXTWIDTH",0,"MLIST",0,"INGEST",0
   377  148b 4f50454e00434c4f...	!tx "OPEN",0,"CLOSE",0,"WRITE",0,"KILL",0,"NAME",0,"PREFIX",0,"CATALOG",0,"FILER",0
   378  14bb 4d4b44495200524d...	!tx "MKDIR",0,"RMDIR",0
   379  14c7 534c45455000       	!tx "SLEEP",0
   380  14cd 5350524954455300   	!tx "SPRITES",0
   381  14d5 0100               	!byte 1,0
   382  14d7 5350524954450053...	!tx "SPRITE",0,"SPRITEMOVE",0,"SPRITESHAPE",0,"SPRITEHIDE",0
   383  1500 5350524954455348...	!tx "SPRITESHOW",0,"SHAPE",0,"SHAPEPLOT",0,"SHAPEROW",0,"SHAPEGRAB",0,"LOADSHAPES",0
   384  1539 5341564553484150...	!tx "SAVESHAPES",0,"SHAPECLEAR",0,"STAMP",0,"SPRITEMEM",0,"FRAME",0
   385  1565 534841504553495a...	!tx "SHAPESIZE",0,"SPRITEX",0,"SPRITEY",0,"SPRITEHIT",0,"TICKS",0
   386  158f 54494c4553005449...	!tx "TILES",0,"TILESET",0,"LOADTILES",0
   387  15a7 0100               	!byte 1,0
   388  15a9 54494c4547524142...	!tx "TILEGRAB",0,"TILEROW",0,"TILEMAP",0,"LOADMAP",0,"SAVEMAP",0,"TILE",0
   389  15d7 4d4150524f570053...	!tx "MAPROW",0,"SCROLL",0,"TILEWINDOW",0,"TILEKEY",0,"TILEAT",0
   390  15ff 00                 	!byte 0
   391                          
   392                          ; the keywords in token order (from $80). A word is a keyword only if it matches exactly
   393                          kwtab:
   394  1600 454e4400464f5200...	!tx "END",0,"FOR",0,"NEXT",0,"DATA",0,"INPUT",0,"DIM",0,"READ",0,"LET",0
   395  1625 474f544f0052554e...	!tx "GOTO",0,"RUN",0,"IF",0,"RESTORE",0,"GOSUB",0,"RETURN",0,"REM",0,"STOP",0
   396  164f 4f4e00504f4b4500...	!tx "ON",0,"POKE",0,"PRINT",0,"CONT",0,"LIST",0,"CLEAR",0,"NEW",0,"CLS",0
   397  1675 4c4f434154450043...	!tx "LOCATE",0,"COLOR",0,"WHILE",0,"WEND",0,"REPEAT",0,"UNTIL",0,"SWITCH",0,"CASE",0
   398  16a6 44454641554c5400...	!tx "DEFAULT",0,"ENDSWITCH",0,"ELSE",0,"ENDIF",0,"CALL",0,"MONITOR",0,"BYE",0,"DELETE",0
   399  16db 52414e444f4d495a...	!tx "RANDOMIZE",0,"TRON",0,"TROFF",0,"LINE",0,"'",0,"LOMEM",0,"HIMEM",0
   400  1703 4752005445585400...	!tx "GR",0,"TEXT",0,"GRCLS",0,"PLOT",0,"GRCOLOR",0,"RECTANGLE",0,"CIRCLE",0
   401  172f 46494c4c52454354...	!tx "FILLRECTANGLE",0,"FILLCIRCLE",0
   402  1748 4445460053574150...	!tx "DEF",0,"SWAP",0,"RENUM",0,"RESUME",0,"ERROR",0,"ELSEIF",0,"LABELS",0,"ARRAYS",0,"PROC",0
   403                          	; $c1
   404  177e 5448454e00544f00...	!tx "THEN",0,"TO",0,"STEP",0,"AND",0,"OR",0,"XOR",0,"NOT",0,"MOD",0,"TAB",0,"SPC",0
   405  17a6 5553494e4700464e...	!tx "USING",0,"FN",0
   406                          	; $cd: functions
   407  17af 53474e00494e5400...	!tx "SGN",0,"INT",0,"FIX",0,"ABS",0,"SQR",0,"RND",0,"LOG",0,"LN",0
   408  17ce 4c4f473130004558...	!tx "LOG10",0,"EXP",0,"SIN",0,"COS",0,"TAN",0,"ATN",0,"ASN",0,"ACS",0
   409  17f0 504900524f4f5400...	!tx "PI",0,"ROOT",0,"PEEK",0,"FRE",0,"LEN",0,"ASC",0,"VAL",0,"CHR$",0
   410  1812 53545224004c4546...	!tx "STR$",0,"LEFT$",0,"RIGHT$",0,"MID$",0,"HEX$",0,"DEC",0,"INSTR",0
   411  1838 535452494e472400...	!tx "STRING$",0,"SPACE$",0,"UCASE$",0,"LCASE$",0,"INKEY$",0,"POS",0,"CINT",0
   412  1865 4552520045524c00...	!tx "ERR",0,"ERL",0,"RNDBYTE",0,"IRND",0,"EOF",0,"LOF",0,"SAVE",0,"LOAD",0,"SAVETEXT",0,"LOADTEXT",0,"EDIT",0,"BEEP",0
   413  18a8 00                 	!byte 0
   414                          
   415                          ; ---------------------------------------------------------------- LIST, DELETE
   416                          
   417                          ; parse a line range at A5: [n][-[m]] -> D6 = from, D7 = to. D5 = 1 if anything was given
   418                          range:
   419  18a9 6418641a           	+CLR32 d6
   420  18ad a9feff851ca9ffff...	+LDI32 DIRECT-1,d7
   421  18b7 64146416           	+CLR32 d5
   422  18bb 20ea0f             	jsr peek
   423  18be 203010             	jsr isdigit
   424  18c1 b01b               	bcs @dash
   425  18c3 20b505             	jsr linenum
   426  18c6 a5008518a502851a   	+MOV32 d0,d6
   427  18ce a500851ca502851e   	+MOV32 d0,d7
   428  18d6 a90100             	lda #1
   429  18d9 8514               	sta d5
   430  18db 20ea0f             	jsr peek
   431                          @dash:
   432  18de a500               	lda d0
   433  18e0 29ff00             	and #$00ff
   434  18e3 c92d00             	cmp #'-'
   435  18e6 d028               	bne @r
   436  18e8 e634d002e636       	+INC32 a5
   437  18ee a90100             	lda #1
   438  18f1 8514               	sta d5
   439  18f3 a9feff851ca9ffff...	+LDI32 DIRECT-1,d7
   440  18fd 20ea0f             	jsr peek
   441  1900 203010             	jsr isdigit
   442  1903 b00b               	bcs @r
   443  1905 20b505             	jsr linenum
   444  1908 a500851ca502851e   	+MOV32 d0,d7
   445                          @r:
   446  1910 60                 	rts
   447                          
   448                          ; d0:d1 = 0:the number of line A0. Z set if it's DIRECT (a direct command)
   449                          tk_lnum:
   450  1911 6400               	stz d0
   451  1913 6402               	stz d0+2
   452  1915 a00200             	ldy #LNUM
   453  1918 b720               	lda [a0],y
   454  191a 8504               	sta d1
   455  191c c8                 	iny
   456  191d c8                 	iny
   457  191e b720               	lda [a0],y
   458  1920 8506               	sta d1+2
   459  1922 2504               	and d1
   460  1924 c9ffff             	cmp #$ffff
   461  1927 60                 	rts
   462                          
   463                          ; A0 = the next line (A0 + its length). A = the next line's length, Z set if it's the end
   464                          tk_nxl:
   465  1928 18                 	clc
   466  1929 a720               	lda [a0]
   467  192b 6520               	adc a0
   468  192d 8520               	sta a0
   469  192f a522               	lda a0+2
   470  1931 690000             	adc #0
   471  1934 8522               	sta a0+2
   472  1936 a720               	lda [a0]
   473  1938 60                 	rts
   474                          
   475                          st_list:
   476  1939 20a918             	jsr range
   477  193c a5188500a51a8502   	+MOV32 d6,d0
   478  1944 203e0b             	jsr findline
   479  1947 2098a7             	jsr pgstart
   480                          @l:
   481  194a a720               	lda [a0]
   482  194c f054               	beq @done
   483  194e 201119             	jsr tk_lnum
   484  1951 a51ec506d004a51c...	+CMP32 d1,d7			; past the end of the range?
   485  195b 9045               	bcc @done
   486  195d 20761a             	jsr listline
   487  1960 20a519             	jsr linelen			; the rows it took (a long line wraps)
   488  1963 a25000             	ldx #80
   489  1966 af20fc1b           	lda IO_VIDMODE
   490  196a 29ff00             	and #$00ff
   491  196d c90900             	cmp #9
   492  1970 f003               	beq +
   493  1972 a22800             	ldx #40
   494  1975 8640               +	stx t0
   495  1977 a20100             	ldx #1
   496  197a a500               	lda d0
   497  197c c540               -	cmp t0
   498  197e 9005               	bcc +
   499  1980 e540               	sbc t0
   500  1982 e8                 	inx
   501  1983 80f7               	bra -
   502  1985 8600               +	stx d0
   503  1987 6402               	stz d0+2
   504  1989 d422d420           	+PUSH32 a0
   505  198d 208da8             	jsr pgrows			; a full screen: wait for space
   506  1990 688520688522       	+POP32 a0
   507  1996 a500               	lda d0				; (-1: stop)
   508  1998 3008               	bmi @done
   509  199a 202819             	jsr tk_nxl
   510  199d 20fa1a             	jsr brkkey
   511  19a0 f0a8               	beq @l
   512                          @done:
   513  19a2 4c9104             	jmp ready
   514                          
   515                          ; how many characters LIST prints for line A0 -> D0. keeps everything else
   516                          linelen:
   517  19a5 d406d404           	+PUSH32 d1
   518  19a9 d40ad408           	+PUSH32 d2
   519  19ad d40ed40c           	+PUSH32 d3
   520  19b1 d422d420           	+PUSH32 a0
   521  19b5 d42ad428           	+PUSH32 a2
   522  19b9 a5208528a522852a   	+MOV32 a0,a2
   523  19c1 201119             	jsr tk_lnum
   524  19c4 20cf79             	jsr itoa			; the number
   525  19c7 a90100             	lda #1				; and the space after it
   526  19ca 850c               	sta d3
   527  19cc a00000             	ldy #0
   528                          @n:
   529  19cf b720               	lda [a0],y
   530  19d1 29ff00             	and #$00ff
   531  19d4 f005               	beq @t
   532  19d6 e60c               	inc d3
   533  19d8 c8                 	iny
   534  19d9 80f4               	bra @n
   535                          @t:
   536  19db a90600             	lda #LH
   537  19de 8544               	sta t1
   538  19e0 6408               	stz d2				; in quotes
   539  19e2 6404               	stz d1				; the last keyword
   540                          @l:
   541  19e4 a444               	ldy t1
   542  19e6 b728               	lda [a2],y
   543  19e8 29ff00             	and #$00ff
   544  19eb f064               	beq @e
   545  19ed e644               	inc t1
   546  19ef c92200             	cmp #'"'
   547  19f2 d009               	bne @q
   548  19f4 48                 	pha
   549  19f5 a508               	lda d2
   550  19f7 49ff00             	eor #$00ff
   551  19fa 8508               	sta d2
   552  19fc 68                 	pla
   553                          @q:
   554  19fd a608               	ldx d2
   555  19ff d04c               	bne @one
   556  1a01 c98000             	cmp #$80
   557  1a04 9047               	bcc @one
   558  1a06 c9ff00             	cmp #TK_EXT
   559  1a09 d00f               	bne @kw
   560  1a0b a444               	ldy t1
   561  1a0d b728               	lda [a2],y
   562  1a0f e644               	inc t1
   563  1a11 29ff00             	and #$00ff
   564  1a14 3a                 	dec
   565  1a15 a2d913             	ldx #kwtab2
   566  1a18 8008               	bra @kn
   567                          @kw:
   568  1a1a 8504               	sta d1
   569  1a1c 297f00             	and #$007f
   570  1a1f a20016             	ldx #kwtab
   571                          @kn:
   572  1a22 209e13             	jsr tk_nth
   573                          @kl:
   574  1a25 bd0000             	lda+2 0,x
   575  1a28 e8                 	inx
   576  1a29 29ff00             	and #$00ff
   577  1a2c f004               	beq @kd
   578  1a2e e60c               	inc d3
   579  1a30 80f3               	bra @kl
   580                          @kd:
   581  1a32 a504               	lda d1
   582  1a34 c98e00             	cmp #TK_REM
   583  1a37 f005               	beq @raw
   584  1a39 c9ac00             	cmp #TK_APOS
   585  1a3c d0a6               	bne @l
   586                          @raw:
   587  1a3e a444               	ldy t1
   588  1a40 b728               	lda [a2],y
   589  1a42 29ff00             	and #$00ff
   590  1a45 f00a               	beq @e
   591  1a47 e644               	inc t1
   592  1a49 e60c               	inc d3
   593  1a4b 80f1               	bra @raw
   594                          @one:
   595  1a4d e60c               	inc d3
   596  1a4f 8093               	bra @l
   597                          @e:
   598  1a51 a50c               	lda d3
   599  1a53 8500               	sta d0
   600  1a55 6402               	stz d0+2
   601  1a57 68852868852a       	+POP32 a2
   602  1a5d 688520688522       	+POP32 a0
   603  1a63 68850c68850e       	+POP32 d3
   604  1a69 68850868850a       	+POP32 d2
   605  1a6f 688504688506       	+POP32 d1
   606  1a75 60                 	rts
   607                          
   608                          ; print line A0 (number, a space, the text). keeps A0
   609                          listline:
   610  1a76 d422d420           	+PUSH32 a0
   611  1a7a d426d424           	+PUSH32 a1
   612  1a7e 18                 	clc
   613  1a7f a520               	lda a0
   614  1a81 690600             	adc #LH
   615  1a84 8524               	sta a1
   616  1a86 a522               	lda a0+2
   617  1a88 690000             	adc #0
   618  1a8b 8526               	sta a1+2
   619  1a8d 201119             	jsr tk_lnum
   620  1a90 20260f             	jsr pint
   621  1a93 20350e             	jsr space
   622  1a96 6404               	stz d1				; in quotes
   623                          @l:
   624  1a98 202211             	jsr tk_g1
   625  1a9b f048               	beq @e
   626  1a9d c92200             	cmp #'"'
   627  1aa0 d009               	bne @t
   628  1aa2 48                 	pha
   629  1aa3 a504               	lda d1
   630  1aa5 49ff00             	eor #$00ff
   631  1aa8 8504               	sta d1
   632  1aaa 68                 	pla
   633                          @t:
   634  1aab a604               	ldx d1
   635  1aad d027               	bne @c
   636  1aaf c98000             	cmp #$80
   637  1ab2 9022               	bcc @c
   638  1ab4 c9ff00             	cmp #TK_EXT
   639  1ab7 d00a               	bne @k
   640  1ab9 202211             	jsr tk_g1
   641  1abc 8500               	sta d0
   642  1abe 20b813             	jsr putkwx
   643  1ac1 80d5               	bra @l
   644                          @k:
   645  1ac3 8500               	sta d0
   646  1ac5 20ae13             	jsr putkw
   647  1ac8 a500               	lda d0
   648  1aca c98e00             	cmp #TK_REM
   649  1acd f00c               	beq @raw
   650  1acf c9ac00             	cmp #TK_APOS
   651  1ad2 f007               	beq @raw
   652  1ad4 80c2               	bra @l
   653                          @c:
   654  1ad6 20f51a             	jsr tk_putc
   655  1ad9 80bd               	bra @l
   656                          @raw:
   657  1adb 202211             	jsr tk_g1
   658  1ade f005               	beq @e
   659  1ae0 20f51a             	jsr tk_putc
   660  1ae3 80f6               	bra @raw
   661                          @e:
   662  1ae5 20300e             	jsr crlf
   663  1ae8 688524688526       	+POP32 a1
   664  1aee 688520688522       	+POP32 a0
   665  1af4 60                 	rts
   666                          
   667                          ; print the byte in A (d0 = it)
   668                          tk_putc:
   669  1af5 8500               	sta d0
   670  1af7 4c930d             	jmp putc
   671                          
   672                          ; Ctrl-Z (the break key) waiting? Z clear (and the key taken) if so
   673                          brkkey:
   674  1afa af00fc1b           	lda IO_KEYQ_SIZE
   675  1afe 29ff00             	and #$00ff
   676  1b01 f015               	beq @r
   677  1b03 e220               	+A8
   678  1b05 a91a               	lda #BRKKEY
   679  1b07 8f04fc1b           	sta IO_KEYQ_FIND		; anywhere in the queue
   680  1b0b c220               	+A16
   681  1b0d 6402               	stz d0+2
   682  1b0f af05fc1b           	lda IO_KEYQ_FOUND
   683  1b13 29ff00             	and #$00ff
   684  1b16 8500               	sta d0
   685                          @r:
   686  1b18 60                 	rts
   687                          
   688                          st_delete:
   689  1b19 20a918             	jsr range
   690  1b1c a5140516           	+TST32 d5
   691  1b20 f05d               	beq @sn
   692                          @l:
   693  1b22 a5188500a51a8502   	+MOV32 d6,d0
   694  1b2a 203e0b             	jsr findline
   695  1b2d a720               	lda [a0]
   696  1b2f f03c               	beq @done
   697  1b31 201119             	jsr tk_lnum
   698  1b34 a51ec506d004a51c...	+CMP32 d1,d7
   699  1b3e 902d               	bcc @done
   700  1b40 a5048518a506851a   	+MOV32 d1,d6			; delete this one
   701  1b48 d41ad418           	+PUSH32 d6
   702  1b4c d41ed41c           	+PUSH32 d7
   703  1b50 a504851ca506851e   	+MOV32 d1,d7
   704  1b58 6418641a           	+CLR32 d6
   705  1b5c 20710b             	jsr edit_line
   706  1b5f 68851c68851e       	+POP32 d7
   707  1b65 68851868851a       	+POP32 d6
   708  1b6b 80b5               	bra @l
   709                          @done:
   710  1b6d 200c0d             	jsr clear_all
   711  1b70 a04000a900009738...	+CLRD32 D_CONTPTR
   712  1b7c 4c9104             	jmp ready
   713                          @sn:
   714  1b7f a900004c591e       	+ERROR E_SN
   715                          
   716                          ; ---------------------------------------------------------------- running
   717                          
   718                          ; start the statement at A5 (or the ':' or end of line before it)
   719                          newstmt:
   720  1b85 a05407             	ldy #D_STMTSP			; (STACKTOP, or the base of an FN/PROC call)
   721  1b88 b738               	lda [a6],y
   722  1b8a 1b                 	tcs
   723  1b8b 20fa1a             	jsr brkkey			; Ctrl-Z? (even behind keys typed ahead)
   724  1b8e f003               	beq @nb
   725  1b90 4c3123             	jmp do_break
   726                          @nb:
   727  1b93 a01400b7388500c8...	+LDD32 D_VARBOT,d0		; temporaries start again (below the caller's, in a call)
   728  1ba0 a05807b7388504c8...	+LDD32 D_TMPBASE,d1
   729  1bad 0504               	ora d1
   730  1baf f014               	beq @tb
   731  1bb1 a506c502d004a504...	+CMP32 d0,d1
   732  1bbb b008               	bcs @tb
   733  1bbd a5048500a5068502   	+MOV32 d1,d0
   734                          @tb:
   735  1bc5 a02000a5009738c8...	+STD32 d0,D_TMPPTR
   736                          	; low on space and some of the heap is dead: compact it now, while no temporary
   737                          	; string can be pointing into it
   738  1bd2 a02400b738c8c817...	+TSTD32 D_GARBAGE
   739  1bdb f023               	beq @s
   740  1bdd a01c00             	ldy #D_STRTOP
   741  1be0 38                 	sec
   742  1be1 a500               	lda d0
   743  1be3 f738               	sbc [a6],y
   744  1be5 8500               	sta d0
   745  1be7 c8                 	iny
   746  1be8 c8                 	iny
   747  1be9 a502               	lda d0+2
   748  1beb f738               	sbc [a6],y
   749  1bed 8502               	sta d0+2
   750  1bef a502c90200d005a5...	+CMPI32 $22000,d0
   751  1bfb b003               	bcs @s
   752  1bfd 20d480             	jsr gc
   753                          @s:
   754  1c00 20ff10             	jsr tk_get5
   755  1c03 d003               	bne +
   756  1c05 4cbf1d             	jmp nextline
   757  1c08 c92000             +	cmp #' '
   758  1c0b f0f3               	beq @s
   759  1c0d c93a00             	cmp #':'
   760  1c10 f0ee               	beq @s
   761  1c12 a02c00             	ldy #D_STMT
   762  1c15 a534               	lda a5
   763  1c17 38                 	sec
   764  1c18 e90100             	sbc #1
   765  1c1b 9738               	sta [a6],y
   766  1c1d c8                 	iny
   767  1c1e c8                 	iny
   768  1c1f a536               	lda a5+2
   769  1c21 e90000             	sbc #0
   770  1c24 9738               	sta [a6],y
   771  1c26 a500               	lda d0
   772  1c28 c98000             	cmp #$80
   773  1c2b b003               	bcs +
   774  1c2d 4ce61c             	jmp ns_let
   775  1c30 c9e800             +	cmp #TK_MID
   776  1c33 d006               	bne @nm
   777  1c35 20075a             	jsr st_midset
   778  1c38 828e00             	brl after_stmt
   779                          @nm:
   780  1c3b c9f900             	cmp #TK_SAVE
   781  1c3e d006               	bne @nl
   782  1c40 20b69b             	jsr st_save
   783  1c43 828300             	brl after_stmt
   784                          @nl:
   785  1c46 c9fa00             	cmp #TK_LOAD
   786  1c49 d006               	bne @nt
   787  1c4b 20aaa2             	jsr st_load
   788  1c4e 827800             	brl after_stmt
   789                          @nt:
   790  1c51 c9fb00             	cmp #TK_SAVETEXT
   791  1c54 d006               	bne @nu
   792  1c56 20879d             	jsr st_savetext
   793  1c59 826d00             	brl after_stmt
   794                          @nu:
   795  1c5c c9fc00             	cmp #TK_LOADTEXT
   796  1c5f d006               	bne @nk
   797  1c61 20229e             	jsr st_loadtext
   798  1c64 826200             	brl after_stmt
   799                          @nk:
   800  1c67 c9fd00             	cmp #TK_EDIT
   801  1c6a d003               	bne @nb2
   802  1c6c 4ca09f             	jmp st_edit			; (it ends at ready)
   803                          @nb2:
   804  1c6f c9fe00             	cmp #TK_BEEP
   805  1c72 d006               	bne @ne
   806  1c74 201786             	jsr st_beep
   807  1c77 824f00             	brl after_stmt
   808                          @ne:
   809  1c7a c9ff00             	cmp #TK_EXT
   810  1c7d d03d               	bne @nx
   811  1c7f 20ff10             	jsr tk_get5			; a two byte token: TIMEGET, HELP... are statements
   812  1c82 c91600             	cmp #TX_OPEN			; the file statements: from a table
   813  1c85 900f               	bcc @xs
   814  1c87 c92000             	cmp #TX_RMDIR+1
   815  1c8a b00a               	bcs @xs				; (SLEEP: from the table)
   816  1c8c e91500             	sbc #TX_OPEN-1			; (carry clear)
   817  1c8f 0a                 	asl
   818  1c90 aa                 	tax
   819  1c91 fcd190             	jsr (fsttab,x)
   820  1c94 8033               	bra after_stmt
   821                          @xs:
   822  1c96 c92100             	cmp #TX_SPRITES			; the sprites: b816sx.a
   823  1c99 900a               	bcc @xs0
   824  1c9b c94500             	cmp #TX_TILEKEY+1
   825  1c9e b005               	bcs @xs0
   826  1ca0 206ca9             	jsr sx_stmt
   827  1ca3 8024               	bra after_stmt
   828                          @xs0:
   829  1ca5 a20000             	ldx #0
   830                          @xl:
   831  1ca8 bd0f1d             	lda tk_xst,x
   832  1cab f033               	beq ns_sn
   833  1cad c500               	cmp d0
   834  1caf f006               	beq @xf
   835  1cb1 e8                 	inx
   836  1cb2 e8                 	inx
   837  1cb3 e8                 	inx
   838  1cb4 e8                 	inx
   839  1cb5 80f1               	bra @xl
   840                          @xf:
   841  1cb7 fc111d             	jsr (tk_xst+2,x)
   842  1cba 800d               	bra after_stmt
   843                          @nx:
   844  1cbc c9c100             	cmp #TK_LASTST+1
   845  1cbf b01f               	bcs ns_sn
   846  1cc1 297f00             	and #$007f
   847  1cc4 0a                 	asl
   848  1cc5 aa                 	tax
   849  1cc6 fc3d1d             	jsr (stmttab,x)
   850                          after_stmt:
   851  1cc9 20ea0f             	jsr peek
   852  1ccc f00f               	beq @ns
   853  1cce a500               	lda d0
   854  1cd0 29ff00             	and #$00ff
   855  1cd3 c93a00             	cmp #':'
   856  1cd6 f005               	beq @ns
   857  1cd8 c9a200             	cmp #TK_ELSE
   858  1cdb d003               	bne ns_sn
   859                          @ns:
   860  1cdd 4c851b             	jmp newstmt
   861                          ns_sn:
   862  1ce0 a900004c591e       	+ERROR E_SN
   863                          ns_let:
   864  1ce6 a500               	lda d0
   865  1ce8 c92a00             	cmp #'*'			; *label: nothing to do
   866  1ceb d010               	bne @nl
   867                          @lb:
   868  1ced 200d11             	jsr tk_peek5
   869  1cf0 204a10             	jsr islabel
   870  1cf3 b0d4               	bcs after_stmt
   871  1cf5 e634d002e636       	+INC32 a5
   872  1cfb 80f0               	bra @lb
   873                          @nl:
   874  1cfd a534d002c636c634   	+DEC32 a5
   875  1d05 201610             	jsr isalpha
   876  1d08 b0d6               	bcs ns_sn
   877  1d0a 203730             	jsr st_let
   878  1d0d 80ba               	bra after_stmt
   879                          
   880                          ; the two byte statements: TX_ number, routine
   881                          tk_xst:
   882  1d0f 0c00d1a40d00a86d...	!word TX_HELP,st_help,TX_PACK,st_pack,TX_UNPACK,st_unpack
   883  1d1b 0f00f34c1000f94c...	!word TX_GRADRECT,st_gradrect,TX_GRADCIRCLE,st_gradcircle,TX_DITHER,st_dither
   884  1d27 1200cc7414006169...	!word TX_DRAWTEXT,st_drawtext,TX_MLIST,st_mlist,TX_INGEST,st_ingest
   885  1d33 0100b6852000bf85...	!word TX_TIMEGET,st_timeget,TX_SLEEP,st_sleep,0
   886                          
   887                          stmttab:
   888  1d3d 5825fd2c3d2e2326...	!word st_end,st_for,st_next,st_data,st_input,st_dim,st_read,st_let
   889  1d4d e127a7273c293335...	!word st_goto,st_run,st_if,st_restore,st_gosub,st_return,st_rem,st_stop
   890  1d5d 8e2882275730c325...	!word st_on,st_poke,st_print,st_cont,st_list,st_clear,st_new,st_cls
   891  1d6d b8262a27d02a4d2b...	!word st_locate,st_color,st_while,st_wend,st_repeat,st_until,st_switch,st_case
   892  1d7d d52ccf2ae529cf2a...	!word st_case,st_endsw,st_else,st_endif,st_call,st_monitor,st_monitor,st_delete
   893  1d8d 6e2655266226ce33...	!word st_randomize,st_tron,st_troff,st_line,st_rem,st_lomem,st_himem
   894  1d9b f444104596451849...	!word st_gr,st_text,st_grcls,st_plot,st_grcolor,st_rect,st_circle,st_fillrect,st_fillcircle
   895  1dad 32525259af62075c...	!word st_def,st_swap,st_renum,st_resume,st_error,st_elseif,st_labels,st_arrays,st_proc
   896                          
   897                          ; the end of a line: go on to the next one
   898                          nextline:
   899  1dbf a02800b7388520c8...	+LDD32 D_CURLIN,a0
   900  1dcc 201119             	jsr tk_lnum
   901  1dcf f01f               	beq @direct
   902  1dd1 202819             	jsr tk_nxl
   903  1dd4 f006               	beq @end
   904  1dd6 20f31d             	jsr enterline
   905  1dd9 4c851b             	jmp newstmt
   906                          @end:
   907  1ddc a06007b738c8c817...	+TSTD32 D_CALLFR		; the end of the program in an FN/PROC body
   908  1de5 f006               	beq @pend
   909  1de7 a91b004c591e       	+ERROR E_DF
   910                          @pend:
   911  1ded 208193             	jsr closeall			; the program ended: as END
   912                          @direct:
   913  1df0 4c9104             	jmp ready
   914                          
   915                          ; make A0 the current line, A5 its start
   916                          enterline:
   917  1df3 a02800a5209738c8...	+STD32 a0,D_CURLIN
   918  1e00 18                 	clc
   919  1e01 a520               	lda a0
   920  1e03 690600             	adc #LH
   921  1e06 8534               	sta a5
   922  1e08 a522               	lda a0+2
   923  1e0a 690000             	adc #0
   924  1e0d 8536               	sta a5+2
   925  1e0f a05800e220a90097...	+CLRDB D_SLIF
   926  1e1a a05900b73829ff00   	+LDDB D_TRACE
   927  1e22 f01f               	beq @r
   928  1e24 a95b00             	lda #'['
   929  1e27 20f51a             	jsr tk_putc
   930  1e2a 201119             	jsr tk_lnum
   931  1e2d 20260f             	jsr pint
   932  1e30 a95d00             	lda #']'
   933  1e33 20f51a             	jsr tk_putc
   934  1e36 a02800b7388520c8...	+LDD32 D_CURLIN,a0
   935                          @r:
   936  1e43 60                 	rts
   937                          
   938                          ; go to line D0
   939                          goline:
   940  1e44 203e0b             	jsr findline
   941  1e47 a5040506           	+TST32 d1
   942  1e4b f006               	beq @us
   943  1e4d 20f31d             	jsr enterline
   944  1e50 4c851b             	jmp newstmt
   945                          @us:
   946  1e53 a902004c591e       	+ERROR E_US
   947                          
   948                          ; ---------------------------------------------------------------- errors and break
   949                          
   950                          ; error A (16 bits)
   951                          error:
   952  1e59 a2ffdf             	ldx #STACKTOP
   953  1e5c 9a                 	txs
   954  1e5d 48                 	pha
   955  1e5e 208ca2             	jsr lsabort			; (LOADTEXT's file, if it was reading one)
   956  1e61 a0fa07b738c8c817...	+TSTD32 D_EDP
   957  1e6a f004               	beq +
   958  1e6c 68                 	pla
   959  1e6d 4c10a2             	jmp ederr			; EDIT taking in its text: on to the next line
   960  1e70 68                 +	pla
   961  1e71 48                 	pha				; the error
   962  1e72 a06007b738c8c817...	+TSTD32 D_CALLFR		; inside an FN/PROC body: not trapped
   963  1e7b 48                 	pha
   964  1e7c 207d05             	jsr toplevel
   965  1e7f 68                 	pla
   966  1e80 8508               	sta d2
   967  1e82 68                 	pla
   968  1e83 8500               	sta d0
   969  1e85 6402               	stz d0+2
   970  1e87 c91700             	cmp #E_UP
   971  1e8a f013               	beq @num
   972  1e8c aa                 	tax
   973  1e8d bd0323             	lda gwnum,x
   974  1e90 29ff00             	and #$00ff
   975  1e93 a02407             	ldy #D_ERRNUM
   976  1e96 9738               	sta [a6],y
   977  1e98 c8                 	iny
   978  1e99 c8                 	iny
   979  1e9a a90000             	lda #0
   980  1e9d 9738               	sta [a6],y
   981                          @num:
   982  1e9f a500               	lda d0
   983  1ea1 a02c079738         	+STD D_ERRCODE
   984  1ea6 a02800b7388520c8...	+LDD32 D_CURLIN,a0
   985  1eb3 201119             	jsr tk_lnum
   986  1eb6 08                 	php
   987  1eb7 a02807a5049738c8...	+STD32 d1,D_ERRLINE
   988  1ec4 28                 	plp
   989  1ec5 d00e               	bne @p
   990  1ec7 a02807a900009738...	+CLRD32 D_ERRLINE
   991  1ed3 806f               	bra @show			; direct commands aren't trapped
   992                          @p:
   993  1ed5 a508               	lda d2
   994  1ed7 d06b               	bne @show
   995  1ed9 a02e07b73829ff00   	+LDDB D_ONERRF
   996  1ee1 f061               	beq @show
   997  1ee3 a02f07b73829ff00   	+LDDB D_INERR
   998  1eeb d057               	bne @show			; an error in the handler stops the program
   999  1eed a00c07a5209738c8...	+STD32 a0,D_ERRLIN
  1000  1efa a02c00b7388540c8...	+LDD32 D_STMT,t0
  1001  1f07 a01007a5409738c8...	+STD32 t0,D_ERRSTMT
  1002  1f14 a500               	lda d0
  1003  1f16 851c               	sta d7
  1004  1f18 a00807b7388500c8...	+LDD32 D_ONERR,d0
  1005  1f25 203e0b             	jsr findline
  1006  1f28 a5040506           	+TST32 d1
  1007  1f2c f012               	beq @nh
  1008  1f2e a9ff00             	lda #$ff
  1009  1f31 a02f07e2209738c2...	+STDB D_INERR
  1010  1f3a 20f31d             	jsr enterline
  1011  1f3d 4c851b             	jmp newstmt
  1012                          @nh:
  1013  1f40 a51c               	lda d7
  1014  1f42 8500               	sta d0
  1015                          @show:
  1016  1f44 a02f07e220a90097...	+CLRDB D_INERR
  1017  1f4f a02c07b738         	+LDD D_ERRCODE			; (d0 was changed by tk_lnum)
  1018  1f54 48                 	pha
  1019  1f55 20de44             	jsr textback
  1020  1f58 20430e             	jsr col0
  1021  1f5b a93f00             	lda #'?'
  1022  1f5e 20f51a             	jsr tk_putc
  1023  1f61 68                 	pla
  1024  1f62 a2f41f             	ldx #errmsgs
  1025  1f65 20c113             	jsr tk_putn
  1026  1f68 a02c07b738         	+LDD D_ERRCODE
  1027  1f6d c91700             	cmp #E_UP
  1028  1f70 d017               	bne @e
  1029  1f72 64006402           	+CLR32 d0
  1030  1f76 a02407b7388504c8...	+LDD32 D_ERRNUM,d1
  1031  1f83 20350e             	jsr space
  1032  1f86 20260f             	jsr pint
  1033                          @e:
  1034  1f89 204d0e             	jsr pstr
  1035  1f8c 206572726f7200     	!tx " error",0
  1036  1f93 20d61f             	jsr inline
  1037  1f96 a02c07b738         	+LDD D_ERRCODE
  1038  1f9b c92d00             	cmp #E_PM
  1039  1f9e d008               	bne tk_stop2
  1040  1fa0 20dea9             	jsr sx_pmshow			; (what was in the way)
  1041  1fa3 8003               	bra tk_stop2
  1042                          ; " in <line>", a new line, no CONT, the control stack empty, and back to Ready
  1043                          tk_stop:
  1044  1fa5 20d61f             	jsr inline
  1045                          tk_stop2:
  1046  1fa8 20300e             	jsr crlf
  1047  1fab a04000a900009738...	+CLRD32 D_CONTPTR
  1048  1fb7 18a5386900288540...	+LEAD D_CSTTOP,t0
  1049  1fc6 a03000a5409738c8...	+STD32 t0,D_CSP
  1050  1fd3 4c9104             	jmp ready
  1051                          
  1052                          ; print " in <line>" unless it was a direct command
  1053                          inline:
  1054  1fd6 a02800b7388520c8...	+LDD32 D_CURLIN,a0
  1055  1fe3 201119             	jsr tk_lnum
  1056  1fe6 f00b               	beq @r
  1057  1fe8 204d0e             	jsr pstr
  1058  1feb 20696e2000         	!tx " in ",0
  1059  1ff0 4c260f             	jmp pint
  1060                          @r:
  1061  1ff3 60                 	rts
  1062                          
  1063                          errmsgs:
  1064  1ff4 53796e746178004f...	!tx "Syntax",0,"Out of memory",0,"Undefined line",0,"Type mismatch",0
  1065  2026 4f766572666c6f77...	!tx "Overflow",0,"Division by zero",0,"Illegal function call",0
  1066  2056 4e45585420776974...	!tx "NEXT without FOR",0,"RETURN without GOSUB",0,"Out of DATA",0
  1067  2088 4261642073756273...	!tx "Bad subscript",0,"Redimensioned array",0,"String too long",0
  1068  20ba 43616e277420636f...	!tx "Can't continue",0,"Formula too complex",0,"WEND without WHILE",0
  1069  20f0 554e54494c207769...	!tx "UNTIL without REPEAT",0,"WHILE without WEND",0,"IF without ENDIF",0
  1070  2129 5357495443482077...	!tx "SWITCH without ENDSWITCH",0,"Line too long",0,"Undefined function",0
  1071  2163 524553554d452077...	!tx "RESUME without",0,"Unprintable",0,"Illegal direct",0,"Undefined label",0,"Array not dimensioned",0
  1072  21b3 4445462077697468...	!tx "DEF without END",0,"END FN without RETURN",0,"END PROC without PROC",0
  1073  21ef 4e6f742061207061...	!tx "Not a packed program",0,"Packed by another BASIC version",0
  1074  2224 4261642066696c65...	!tx "Bad file number",0,"File not found",0,"Bad file mode",0,"File already open",0
  1075  2263 4465766963652049...	!tx "Device I/O error",0,"File already exists",0,"Disk full",0,"Input past end",0
  1076  22a1 4261642066696c65...	!tx "Bad file name",0,"Too many files",0,"Device unavailable",0,"Permission denied",0
  1077  22e3 50617468206e6f74...	!tx "Path not found",0,"Protected memory",0
  1078                          
  1079                          ; the error numbers ERR gives (the GW-BASIC numbers where there is one), by error
  1080                          gwnum:
  1081  2303 0207080d060b0501...	!byte 2,7,8,13,6,11,5,1,3,4,9,10,15,17,16,30,31,29,32,33,23,18,20,0,12,8,35,36,37,38
  1082  2321 2728               	!byte 39,40
  1083  2323 34353637393a3d3e...	!byte 52,53,54,55,57,58,61,62,64,67,68,70,76,41
  1084                          
  1085                          ; Ctrl-Z: stop, remembering where for CONT
  1086                          do_break:
  1087  2331 20de44             	jsr textback
  1088  2334 20430e             	jsr col0
  1089  2337 a06007b738c8c817...	+TSTD32 D_CALLFR
  1090  2340 f009               	beq @top
  1091  2342 207d05             	jsr toplevel			; stopped inside an FN/PROC: no CONT
  1092  2345 208f23             	jsr tk_break
  1093  2348 4ca51f             	jmp tk_stop
  1094                          @top:
  1095  234b a04000a5349738c8...	+STD32 a5,D_CONTPTR
  1096  2358 a02800b7388520c8...	+LDD32 D_CURLIN,a0
  1097  2365 a03c00a5209738c8...	+STD32 a0,D_CONTLIN
  1098  2372 201119             	jsr tk_lnum
  1099  2375 d00c               	bne @p
  1100  2377 a04000a900009738...	+CLRD32 D_CONTPTR		; can't continue a direct command
  1101                          @p:
  1102  2383 208f23             	jsr tk_break
  1103  2386 20d61f             	jsr inline
  1104  2389 20300e             	jsr crlf
  1105  238c 4c9104             	jmp ready
  1106                          
  1107                          tk_break:
  1108  238f 204d0e             	jsr pstr
  1109  2392 427265616b00       	!tx "Break",0
  1110  2398 60                 	rts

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
    12  2399 20ea0f             	jsr peek
    13  239c a500               	lda d0
    14  239e 29ff00             	and #$00ff
    15  23a1 60                 	rts
    16                          
    17                          ; A = the byte at A0, A0 + 1, Z set if it's 0
    18                          fl_getb:
    19  23a2 a720               	lda [a0]
    20  23a4 e620d002e622       	+INC32 a0
    21  23aa 29ff00             	and #$00ff
    22  23ad 60                 	rts
    23                          
    24                          ; A0 to the next token outside strings: A = it, carry clear. carry set at the end of the
    25                          ; line, or at REM or '
    26                          fl_tok:
    27  23ae 20a223             	jsr fl_getb
    28  23b1 f01d               	beq @no
    29  23b3 c92200             	cmp #34
    30  23b6 d00c               	bne @t
    31                          @q:
    32  23b8 20a223             	jsr fl_getb
    33  23bb f013               	beq @no
    34  23bd c92200             	cmp #34
    35  23c0 d0f6               	bne @q
    36  23c2 80ea               	bra fl_tok
    37                          @t:
    38  23c4 c98e00             	cmp #TK_REM
    39  23c7 f007               	beq @no
    40  23c9 c9ac00             	cmp #TK_APOS
    41  23cc f002               	beq @no
    42  23ce 18                 	clc
    43  23cf 60                 	rts
    44                          @no:
    45  23d0 38                 	sec
    46  23d1 60                 	rts
    47                          
    48                          ; t0 = the long at [A0],Y
    49                          fl_ld0:
    50  23d2 b720               	lda [a0],y
    51  23d4 8540               	sta t0
    52  23d6 c8                 	iny
    53  23d7 c8                 	iny
    54  23d8 b720               	lda [a0],y
    55  23da 8542               	sta t0+2
    56  23dc 60                 	rts
    57                          
    58                          ; the long at [A0],Y = t0
    59                          fl_st0:
    60  23dd a540               	lda t0
    61  23df 9720               	sta [a0],y
    62  23e1 c8                 	iny
    63  23e2 c8                 	iny
    64  23e3 a542               	lda t0+2
    65  23e5 9720               	sta [a0],y
    66  23e7 60                 	rts
    67                          
    68                          ; the long at [A2],Y to the pseudo register at X (a direct page address). Y + 4
    69                          fl_ldl:
    70  23e8 b728               	lda [a2],y
    71  23ea 9500               	sta 0,x
    72  23ec c8                 	iny
    73  23ed c8                 	iny
    74  23ee b728               	lda [a2],y
    75  23f0 9502               	sta 2,x
    76  23f2 c8                 	iny
    77  23f3 c8                 	iny
    78  23f4 60                 	rts
    79                          
    80                          ; copy 16 bytes (fl_cpv) or A words (fl_cpn) in the block: from D_x (X) to D_y (Y)
    81                          fl_cpv:
    82  23f5 a90800             	lda #8
    83                          fl_cpn:
    84  23f8 8540               	sta t0
    85                          @l:
    86  23fa 5a                 	phy
    87  23fb 9b                 	txy
    88  23fc b738               	lda [a6],y
    89  23fe 7a                 	ply
    90  23ff 9738               	sta [a6],y
    91  2401 e8                 	inx
    92  2402 e8                 	inx
    93  2403 c8                 	iny
    94  2404 c8                 	iny
    95  2405 c640               	dec t0
    96  2407 d0f1               	bne @l
    97  2409 60                 	rts
    98                          
    99                          ; A = the type of the innermost multi-line FN/PROC call (FN_TYPE), 0 if none. -> A0 frame
   100                          fl_calltype:
   101  240a a06007b7388520c8...	+LDD32 D_CALLFR, a0
   102  2417 0520               	ora a0
   103  2419 f005               	beq @r
   104  241b a0d001             	ldy #FN_TYPE
   105  241e b720               	lda [a0],y
   106                          @r:
   107  2420 60                 	rts
   108                          
   109                          ; A0 = D_CSP, A1 = the top of the control stack
   110                          fl_csp:
   111  2421 a03000b7388520c8...	+LDD32 D_CSP, a0
   112  242e 18a5386900288524...	+LEAD D_CSTTOP, a1
   113  243d 60                 	rts
   114                          
   115                          ; A = the type of the frame on top of the control stack (A0), 0 (Z set) if it's empty
   116                          fl_toptype:
   117  243e 202124             	jsr fl_csp
   118                          ; A = the type of the frame at A0, 0 (Z set) if A0 is at the top (A1)
   119                          fl_type:
   120  2441 a522c526d004a520...	+CMP32 a1, a0
   121  244b b003               	bcs @e
   122  244d a720               	lda [a0]			; FR_TYPE
   123  244f 60                 	rts
   124                          @e:
   125  2450 a90000             	lda #0
   126  2453 60                 	rts
   127                          
   128                          ; A0 to the next frame
   129                          fl_skip:
   130  2454 18a5206934008520...	+ADDI32 FRAME, a0
   131  2463 60                 	rts
   132                          
   133                          ; drop the frame at A0 and everything above it: D_CSP = A0 + FRAME
   134                          fl_pop:
   135  2464 205424             	jsr fl_skip
   136  2467 a03000a5209738c8...	+STD32 a0, D_CSP
   137  2474 60                 	rts
   138                          
   139                          ; the frame at A0 -> D_CURLIN, A5, D_SLIF
   140                          fl_resume:
   141  2475 a00800             	ldy #FR_LINE
   142  2478 20d223             	jsr fl_ld0
   143  247b a02800a5409738c8...	+STD32 t0, D_CURLIN
   144  2488 a00c00             	ldy #FR_TEXT
   145  248b b720               	lda [a0],y
   146  248d 8534               	sta a5
   147  248f c8                 	iny
   148  2490 c8                 	iny
   149  2491 b720               	lda [a0],y
   150  2493 8536               	sta a5+2
   151  2495 a03000             	ldy #FR_SLIF
   152  2498 b720               	lda [a0],y
   153  249a a05800e2209738c2...	+STDB D_SLIF
   154  24a3 60                 	rts
   155                          
   156                          ; push a frame of type A that comes back to A5 in this line -> A0
   157                          fl_pushf:
   158  24a4 48                 	pha
   159  24a5 200028             	jsr pushframe
   160  24a8 68                 	pla
   161  24a9 8720               	sta [a0]			; FR_TYPE
   162  24ab a02800b7388540c8...	+LDD32 D_CURLIN, t0
   163  24b8 a00800             	ldy #FR_LINE
   164  24bb 20dd23             	jsr fl_st0
   165  24be a5348540a5368542   	+MOV32 a5, t0
   166  24c6 a00c00             	ldy #FR_TEXT
   167  24c9 20dd23             	jsr fl_st0
   168  24cc a05800b73829ff00   	+LDDB D_SLIF
   169  24d4 a03000             	ldy #FR_SLIF
   170  24d7 e220               	+A8
   171  24d9 9720               	sta [a0],y
   172  24db c220               	+A16
   173  24dd 60                 	rts
   174                          
   175                          ; Z set if FR_VAR of the frame at A0 is D7
   176                          fl_isvar:
   177  24de a00400             	ldy #FR_VAR
   178  24e1 b720               	lda [a0],y
   179  24e3 c51c               	cmp d7
   180  24e5 d006               	bne @r
   181  24e7 c8                 	iny
   182  24e8 c8                 	iny
   183  24e9 b720               	lda [a0],y
   184  24eb c51e               	cmp d7+2
   185                          @r:
   186  24ed 60                 	rts
   187                          
   188                          ; start scanning statements: A0 = A5, A1 = D_CURLIN, D5 = 0 (nesting), past this statement
   189                          fl_scan0:
   190  24ee a5348520a5368522   	+MOV32 a5, a0
   191  24f6 a02800b7388524c8...	+LDD32 D_CURLIN, a1
   192  2503 6414               	stz d5
   193  2505 6416               	stz d5+2
   194  2507 4c5b10             	jmp skipstmt
   195                          
   196                          ; the next statement (nextstmt), then its first byte (peeka0): A = it, carry clear.
   197                          ; carry set at the end of the program
   198                          fl_nextpk:
   199  250a 20ad10             	jsr nextstmt
   200  250d 300a               	bmi @e
   201  250f 20ea10             	jsr peeka0
   202  2512 a500               	lda d0
   203  2514 29ff00             	and #$00ff
   204  2517 18                 	clc
   205  2518 60                 	rts
   206                          @e:
   207  2519 38                 	sec
   208  251a 60                 	rts
   209                          
   210                          ; carry on at A0 + 1 in line A1 (past the keyword found): after_stmt
   211                          fl_past:
   212  251b e620d002e622       	+INC32 a0
   213  2521 202725             	jsr fl_go
   214  2524 4cc91c             	jmp after_stmt
   215                          
   216                          ; A5 = A0, D_CURLIN = A1, not in a one line IF
   217                          fl_go:
   218  2527 a5208534a5228536   	+MOV32 a0, a5
   219  252f a02800a5249738c8...	+STD32 a1, D_CURLIN
   220  253c a05800e220a90097...	+CLRDB D_SLIF
   221  2547 60                 	rts
   222                          
   223                          ; RUN: clear everything, no CONT
   224                          fl_clr:
   225  2548 200c0d             	jsr clear_all
   226  254b a04000a900009738...	+CLRD32 D_CONTPTR
   227  2557 60                 	rts
   228                          
   229                          ; ---------------------------------------------------------------- simple statements
   230                          
   231                          st_end:
   232  2558 209923             	jsr fl_peek
   233  255b c9c000             	cmp #TK_PROC
   234  255e f017               	beq @proc
   235  2560 c9cc00             	cmp #TK_FN
   236  2563 f026               	beq @fn
   237  2565 a04000a900009738...	+CLRD32 D_CONTPTR
   238  2571 208193             	jsr closeall
   239  2574 4c9104             	jmp ready
   240                          @proc:
   241  2577 e634d002e636       	+INC32 a5
   242  257d 200a24             	jsr fl_calltype
   243  2580 c90200             	cmp #2
   244  2583 f00c               	beq endcall
   245  2585 a91d004c591e       	+ERROR E_EP
   246                          @fn:
   247  258b a91c004c591e       	+ERROR E_EF			; an FN has to end with RETURN value
   248                          
   249                          ; the end of a multi-line FN/PROC: drop its control stack, back to ucall
   250                          endcall:
   251  2591 202124             	jsr fl_csp
   252                          @l:
   253  2594 204124             	jsr fl_type
   254  2597 f017               	beq @r
   255  2599 c90500             	cmp #F_CALL
   256  259c 08                 	php
   257  259d 205424             	jsr fl_skip
   258  25a0 28                 	plp
   259  25a1 d0f1               	bne @l
   260  25a3 a03000a5209738c8...	+STD32 a0, D_CSP
   261                          @r:
   262  25b0 a05407             	ldy #D_STMTSP
   263  25b3 b738               	lda [a6],y
   264  25b5 1b                 	tcs
   265  25b6 60                 	rts
   266                          
   267                          st_stop:
   268  25b7 4c3123             	jmp do_break
   269                          
   270                          st_new:
   271  25ba 20ec0c             	jsr do_new
   272  25bd 4c9104             	jmp ready
   273                          
   274                          st_clear:
   275  25c0 4c0c0d             	jmp clear_all
   276                          
   277                          st_cont:
   278  25c3 a04000b7388540c8...	+LDD32 D_CONTPTR, t0
   279  25d0 0540               	ora t0
   280  25d2 f03c               	beq @cn
   281  25d4 a5408534a5428536   	+MOV32 t0, a5
   282  25dc a04000a900009738...	+CLRD32 D_CONTPTR
   283  25e8 a03c00b7388540c8...	+LDD32 D_CONTLIN, t0
   284  25f5 a02800a5409738c8...	+STD32 t0, D_CURLIN
   285  2602 a05800e220a90097...	+CLRDB D_SLIF
   286  260d 4c851b             	jmp newstmt
   287                          @cn:
   288  2610 a90d004c591e       	+ERROR E_CN
   289                          
   290                          st_rem:
   291  2616 a5348520a5368522   	+MOV32 a5, a0
   292  261e 209d10             	jsr skipeol
   293  2621 800b               	bra fl_seta5
   294                          
   295                          st_data:
   296  2623 a5348520a5368522   	+MOV32 a5, a0
   297  262b 205b10             	jsr skipstmt
   298                          fl_seta5:
   299  262e a5208534a5228536   	+MOV32 a0, a5
   300  2636 60                 	rts
   301                          
   302                          st_monitor:
   303  2637 e220               	+A8
   304  2639 a900               	lda #0
   305  263b 8f7efc1b           	sta IO_SPRON			; (the sprites off)
   306  263f 8f84fc1b           	sta IO_LAYER			; (and the tile layer)
   307  2643 8f85fc1b           	sta IO_LAYER+1
   308  2647 8f86fc1b           	sta IO_LAYER+2
   309  264b 8f87fc1b           	sta IO_LAYER+3
   310  264f c220               	+A16
   311  2651 5c03001c           	jml $1c0003
   312                          
   313                          st_tron:
   314  2655 a9ff00             	lda #$ff
   315  2658 a05900e2209738c2...	+STDB D_TRACE
   316  2661 60                 	rts
   317                          st_troff:
   318  2662 a05900e220a90097...	+CLRDB D_TRACE
   319  266d 60                 	rts
   320                          
   321                          st_randomize:
   322  266e 209923             	jsr fl_peek			; the random numbers come from the machine: nothing to seed
   323  2671 f008               	beq @r
   324  2673 c93a00             	cmp #':'
   325  2676 f003               	beq @r
   326  2678 4c123e             	jmp eval
   327                          @r:
   328  267b 60                 	rts
   329                          
   330                          st_cls:
   331  267c e220               	+A8
   332  267e a920               	lda #' '
   333  2680 8f12fc1b           	sta IO_CON_CHAROUT
   334  2684 a500               	lda d0
   335  2686 8f10fc1b           	sta IO_CON_CLS
   336  268a a900               	lda #0
   337  268c 8f14fc1b           	sta IO_CON_CURSORH
   338  2690 8f15fc1b           	sta IO_CON_CURSORV
   339  2694 c220               	+A16
   340  2696 60                 	rts
   341                          
   342                          ; D0 = 1, D1 = 2: gargs
   343                          fl_g12:
   344  2697 a90100             	lda #1
   345  269a 8500               	sta d0
   346  269c 6402               	stz d0+2
   347  269e 1a                 	inc
   348  269f 8504               	sta d1
   349  26a1 6406               	stz d1+2
   350  26a3 4c2944             	jmp gargs
   351                          
   352                          ; D1 must be below 16
   353                          fl_lt16:
   354  26a6 a506               	lda d1+2
   355  26a8 d008               	bne fl_fc
   356  26aa a504               	lda d1
   357  26ac c91000             	cmp #16
   358  26af b001               	bcs fl_fc
   359  26b1 60                 	rts
   360                          
   361                          fl_fc:
   362  26b2 a906004c591e       	+ERROR E_FC
   363                          
   364                          ; LOCATE(column, row) or LOCATE(row): move the text cursor (0 based)
   365                          st_locate:
   366  26b8 209726             	jsr fl_g12
   367  26bb a0c001b738850cc8...	+LDD32 D_GARG, d3		; column
   368  26c8 a0c401b7388508c8...	+LDD32 D_GARG+4, d2		; row
   369  26d5 a0e001b738         	+LDD D_GCNT
   370  26da c90100             	cmp #1
   371  26dd d00c               	bne @chk
   372  26df a50c8508a50e850a   	+MOV32 d3, d2			; just a row: column 0
   373  26e7 640c640e           	+CLR32 d3
   374                          @chk:
   375  26eb a25000             	ldx #80
   376  26ee a02200             	ldy #34
   377  26f1 e220               	+A8
   378  26f3 af20fc1b           	lda IO_VIDMODE
   379  26f7 c909               	cmp #9
   380  26f9 c220               	+A16
   381  26fb f006               	beq @s
   382  26fd a22800             	ldx #40
   383  2700 a01100             	ldy #17
   384                          @s:
   385  2703 8640               	stx t0
   386  2705 8444               	sty t1
   387  2707 a50e               	lda d3+2
   388  2709 050a               	ora d2+2
   389  270b d0a5               	bne fl_fc
   390  270d a50c               	lda d3
   391  270f c540               	cmp t0
   392  2711 b09f               	bcs fl_fc
   393  2713 a508               	lda d2
   394  2715 c544               	cmp t1
   395  2717 b099               	bcs fl_fc
   396  2719 e220               	+A8
   397  271b a50c               	lda d3
   398  271d 8f14fc1b           	sta IO_CON_CURSORH
   399  2721 a508               	lda d2
   400  2723 8f15fc1b           	sta IO_CON_CURSORV
   401  2727 c220               	+A16
   402  2729 60                 	rts
   403                          
   404                          ; COLOR(foreground [, background]): text colors, 0-15
   405                          st_color:
   406  272a 209726             	jsr fl_g12
   407  272d a0c001b7388504c8...	+LDD32 D_GARG, d1
   408  273a 20a626             	jsr fl_lt16
   409  273d e220               	+A8
   410  273f af11fc1b           	lda IO_CON_COLOR
   411  2743 c220               	+A16
   412  2745 29f000             	and #$f0
   413  2748 0504               	ora d1
   414  274a 8508               	sta d2
   415  274c a0e001b738         	+LDD D_GCNT
   416  2751 c90200             	cmp #2
   417  2754 d021               	bne @set
   418  2756 a0c401b7388504c8...	+LDD32 D_GARG+4, d1
   419  2763 20a626             	jsr fl_lt16
   420  2766 a504               	lda d1
   421  2768 0a                 	asl
   422  2769 0a                 	asl
   423  276a 0a                 	asl
   424  276b 0a                 	asl
   425  276c 8540               	sta t0
   426  276e a508               	lda d2
   427  2770 290f00             	and #$0f
   428  2773 0540               	ora t0
   429  2775 8508               	sta d2
   430                          @set:
   431  2777 e220               	+A8
   432  2779 a508               	lda d2
   433  277b 8f11fc1b           	sta IO_CON_COLOR
   434  277f c220               	+A16
   435  2781 60                 	rts
   436                          
   437                          ; POKE address, byte
   438                          st_poke:
   439  2782 207e82             	jsr evaladdr
   440  2785 d406d404           	+PUSH32 d1
   441  2789 a92c00850020fb0f   	+EXPECT ','
   442  2791 208882             	jsr evalbyte
   443  2794 688520688522       	+POP32 a0
   444  279a e220               	+A8
   445  279c a504               	lda d1
   446  279e 8720               	sta [a0]
   447  27a0 c220               	+A16
   448  27a2 60                 	rts
   449                          
   450                          ; CALL address [, D0 [, D1 ...]]
   451                          st_call:
   452  27a3 202b8b             	jsr docall
   453  27a6 60                 	rts
   454                          
   455                          ; ---------------------------------------------------------------- RUN, GOTO, GOSUB, ON
   456                          
   457                          st_run:
   458  27a7 209923             	jsr fl_peek
   459  27aa 203e10             	jsr isjump
   460  27ad b013               	bcs @top
   461  27af 202e06             	jsr jumpline
   462  27b2 d402d400           	+PUSH32 d0
   463  27b6 204825             	jsr fl_clr
   464  27b9 688500688502       	+POP32 d0
   465  27bf 4c441e             	jmp goline
   466                          @top:
   467  27c2 204825             	jsr fl_clr
   468  27c5 18a5386900408520...	+LEAD D_SIZE, a0
   469  27d4 a720               	lda [a0]
   470  27d6 f006               	beq @r
   471  27d8 20f31d             	jsr enterline
   472  27db 4c851b             	jmp newstmt
   473                          @r:
   474  27de 4c9104             	jmp ready
   475                          
   476                          st_goto:
   477  27e1 202e06             	jsr jumpline
   478  27e4 4c441e             	jmp goline
   479                          
   480                          st_gosub:
   481  27e7 202e06             	jsr jumpline
   482  27ea d402d400           	+PUSH32 d0
   483  27ee 20fa27             	jsr gosubframe
   484  27f1 688500688502       	+POP32 d0
   485  27f7 4c441e             	jmp goline
   486                          
   487                          ; push a GOSUB frame returning to A5
   488                          gosubframe:
   489  27fa a90200             	lda #F_GOSUB
   490  27fd 4ca424             	jmp fl_pushf
   491                          
   492                          ; make room for a frame on the control stack -> A0
   493                          pushframe:
   494  2800 a03000b7388520c8...	+LDD32 D_CSP, a0
   495  280d 38a520e934008520...	+SUBI32 FRAME, a0
   496  281c 18a5386900088524...	+LEAD D_CSTBOT, a1
   497  282b a522c526d004a520...	+CMP32 a1, a0
   498  2835 900e               	bcc @om
   499  2837 a03000a5209738c8...	+STD32 a0, D_CSP
   500  2844 60                 	rts
   501                          @om:
   502  2845 a901004c591e       	+ERROR E_OM
   503                          
   504                          st_return:
   505  284b 209923             	jsr fl_peek			; RETURN value: the end of an FN
   506  284e f018               	beq @g
   507  2850 c93a00             	cmp #':'
   508  2853 f013               	beq @g
   509  2855 c9a200             	cmp #TK_ELSE
   510  2858 f00e               	beq @g
   511  285a 200a24             	jsr fl_calltype
   512  285d c90100             	cmp #1
   513  2860 d026               	bne @rg
   514  2862 20123e             	jsr eval
   515  2865 4c9125             	jmp endcall
   516                          @g:
   517  2868 202124             	jsr fl_csp
   518                          @l:
   519  286b 204124             	jsr fl_type
   520  286e f018               	beq @rg
   521  2870 c90200             	cmp #F_GOSUB
   522  2873 f00a               	beq @f
   523  2875 c90500             	cmp #F_CALL
   524  2878 f00e               	beq @rg
   525  287a 205424             	jsr fl_skip
   526  287d 80ec               	bra @l
   527                          @f:
   528  287f 207524             	jsr fl_resume
   529  2882 206424             	jsr fl_pop
   530  2885 4cc91c             	jmp after_stmt
   531                          @rg:
   532  2888 a908004c591e       	+ERROR E_RG
   533                          
   534                          ; ON expr GOTO/GOSUB line, line, ...
   535                          st_on:
   536  288e 209923             	jsr fl_peek
   537  2891 c9bc00             	cmp #TK_ERROR
   538  2894 f01e               	beq @oe
   539  2896 c9f300             	cmp #TK_ERR			; ON ERR GOTO line: the same as ON ERROR GOTO (ON (ERR)
   540  2899 d01c               	bne @ne				; GOTO ... is the computed GOTO)
   541  289b d436d434           	+PUSH32 a5
   542  289f e634d002e636       	+INC32 a5
   543  28a5 209923             	jsr fl_peek
   544  28a8 aa                 	tax
   545  28a9 688534688536       	+POP32 a5
   546  28af e08800             	cpx #TK_GOTO
   547  28b2 d003               	bne @ne
   548                          @oe:
   549  28b4 4c875b             	jmp st_onerror
   550                          @ne:
   551  28b7 206982             	jsr evalint
   552  28ba a504851ca506851e   	+MOV32 d1, d7			; the choice (only the low long matters if the high is 0)
   553  28c2 a5000502           	+TST32 d0
   554  28c6 f004               	beq @k
   555  28c8 641c641e           	+CLR32 d7			; way out of range: nothing chosen
   556                          @k:
   557  28cc 209923             	jsr fl_peek
   558  28cf 8518               	sta d6
   559  28d1 c98800             	cmp #TK_GOTO
   560  28d4 f00b               	beq @ok
   561  28d6 c98c00             	cmp #TK_GOSUB
   562  28d9 f006               	beq @ok
   563  28db a900004c591e       	+ERROR E_SN
   564                          @ok:
   565  28e1 e634d002e636       	+INC32 a5
   566  28e7 64146416           	+CLR32 d5			; the line chosen, if any
   567  28eb 6410               	stz d4				; found one
   568                          @l:
   569  28ed 202e06             	jsr jumpline
   570  28f0 a51cd002c61ec61c   	+DEC32 d7
   571  28f8 a51c051e           	+TST32 d7
   572  28fc d00a               	bne @n
   573  28fe a5008514a5028516   	+MOV32 d0, d5
   574  2906 e610               	inc d4
   575                          @n:
   576  2908 209923             	jsr fl_peek
   577  290b c92c00             	cmp #','
   578  290e d008               	bne @e
   579  2910 e634d002e636       	+INC32 a5
   580  2916 80d5               	bra @l
   581                          @e:
   582  2918 a510               	lda d4
   583  291a f01f               	beq @r
   584  291c a518               	lda d6
   585  291e c98c00             	cmp #TK_GOSUB
   586  2921 d00d               	bne @g
   587  2923 d416d414           	+PUSH32 d5
   588  2927 20fa27             	jsr gosubframe
   589  292a 688514688516       	+POP32 d5
   590                          @g:
   591  2930 a5148500a5168502   	+MOV32 d5, d0
   592  2938 4c441e             	jmp goline
   593                          @r:
   594  293b 60                 	rts
   595                          
   596                          ; ---------------------------------------------------------------- IF, ELSE, ENDIF
   597                          
   598                          ; IF cond THEN stmts [ELSE stmts]      on one line
   599                          ; IF cond THEN line [ELSE line]
   600                          ; IF cond GOTO line [ELSE ...]
   601                          ; IF cond THEN                         with nothing after THEN: a block, up to ENDIF,
   602                          ;   ... [ELSE ...] ENDIF               with an optional ELSE on a line of its own
   603                          st_if:
   604  293c 20a082             	jsr evaltruth
   605  293f a500               	lda d0
   606  2941 0502               	ora d0+2
   607  2943 851c               	sta d7				; not 0 if true
   608  2945 209923             	jsr fl_peek
   609  2948 c98800             	cmp #TK_GOTO
   610  294b f038               	beq @goto
   611  294d c9c100             	cmp #TK_THEN
   612  2950 f006               	beq @then
   613  2952 a900004c591e       	+ERROR E_SN
   614                          @then:
   615  2958 e634d002e636       	+INC32 a5
   616  295e 209923             	jsr fl_peek
   617  2961 f032               	beq @block
   618  2963 c98e00             	cmp #TK_REM
   619  2966 f02d               	beq @block
   620  2968 c9ac00             	cmp #TK_APOS
   621  296b f028               	beq @block
   622  296d a51c               	lda d7
   623  296f f03d               	beq @false
   624  2971 203e10             	jsr isjump
   625  2974 9019               	bcc @jl
   626  2976 a9ff00             	lda #$ff			; THEN statements
   627  2979 a05800e2209738c2...	+STDB D_SLIF
   628  2982 4c851b             	jmp newstmt
   629                          @goto:
   630  2985 e634d002e636       	+INC32 a5
   631  298b a51c               	lda d7
   632  298d f01f               	beq @false
   633                          @jl:
   634  298f 202e06             	jsr jumpline
   635  2992 4c441e             	jmp goline
   636                          @block:
   637  2995 a51c               	lda d7
   638  2997 f00e               	beq @bfalse
   639  2999 a5348520a5368522   	+MOV32 a5, a0			; true: on to the next line
   640  29a1 209d10             	jsr skipeol
   641  29a4 4c2e26             	jmp fl_seta5
   642                          @bfalse:
   643  29a7 6418               	stz d6				; find ELSE or ENDIF
   644  29a9 641a               	stz d6+2
   645  29ab 4c042a             	jmp skipblock
   646                          @false:
   647                          	; find this IF's ELSE on the same line (IFs nested on the line have their own ELSEs)
   648  29ae a5348520a5368522   	+MOV32 a5, a0
   649  29b6 6404               	stz d1
   650                          @fl:
   651  29b8 20ae23             	jsr fl_tok
   652  29bb b025               	bcs @none
   653  29bd c98a00             	cmp #TK_IF
   654  29c0 d004               	bne @fe
   655  29c2 e604               	inc d1
   656  29c4 80f2               	bra @fl
   657                          @fe:
   658  29c6 c9a200             	cmp #TK_ELSE
   659  29c9 d0ed               	bne @fl
   660  29cb c604               	dec d1
   661  29cd 10e9               	bpl @fl
   662  29cf a5208534a5228536   	+MOV32 a0, a5			; after the ELSE
   663  29d7 209923             	jsr fl_peek
   664  29da 203e10             	jsr isjump
   665  29dd 90b0               	bcc @jl
   666  29df 4c851b             	jmp newstmt
   667                          @none:
   668  29e2 4cbf1d             	jmp nextline
   669                          
   670                          ; ELSE reached by running: the end of a THEN part
   671                          st_else:
   672  29e5 a05800b73829ff00   	+LDDB D_SLIF
   673  29ed f00e               	beq @block
   674  29ef a05800e220a90097...	+CLRDB D_SLIF
   675  29fa 4cbf1d             	jmp nextline
   676                          @block:
   677  29fd a90100             	lda #1				; find ENDIF
   678  2a00 8518               	sta d6
   679  2a02 641a               	stz d6+2
   680                          	; fall into skipblock
   681                          
   682                          ; skip the rest of an IF block from A5: D6 = 0 to stop after ELSE or ENDIF, 1 for ENDIF only
   683                          skipblock:
   684  2a04 20ee24             	jsr fl_scan0
   685                          @l:
   686  2a07 200a25             	jsr fl_nextpk
   687  2a0a b078               	bcs @if
   688  2a0c c98a00             	cmp #TK_IF
   689  2a0f f04d               	beq @nif
   690  2a11 c9a300             	cmp #TK_ENDIF
   691  2a14 f054               	beq @end
   692  2a16 c9a200             	cmp #TK_ELSE
   693  2a19 f05d               	beq @else
   694  2a1b c9bd00             	cmp #TK_ELSEIF
   695  2a1e f005               	beq @elseif
   696                          @sk:
   697  2a20 205b10             	jsr skipstmt
   698  2a23 80e2               	bra @l
   699                          @elseif:
   700  2a25 a514               	lda d5
   701  2a27 0518               	ora d6
   702  2a29 d045               	bne @sk1
   703                          	; test it: true runs this part, false keeps looking
   704  2a2b 208a2a             	jsr fl_past1
   705  2a2e 20a082             	jsr evaltruth
   706  2a31 a500               	lda d0
   707  2a33 0502               	ora d0+2
   708  2a35 851c               	sta d7
   709  2a37 209923             	jsr fl_peek
   710  2a3a c9c100             	cmp #TK_THEN
   711  2a3d d006               	bne @et
   712  2a3f e634d002e636       	+INC32 a5
   713                          @et:
   714  2a45 a05800e220a90097...	+CLRDB D_SLIF
   715  2a50 a51c               	lda d7
   716  2a52 f003               	beq @ef
   717  2a54 4c851b             	jmp newstmt
   718                          @ef:
   719  2a57 6418               	stz d6
   720  2a59 20ee24             	jsr fl_scan0			; (A0 = A5, A1 = the line, D5 = 0, skipstmt)
   721  2a5c 80a9               	bra @l
   722                          @nif:
   723  2a5e 20932a             	jsr isblockif
   724  2a61 d002               	bne @nb
   725  2a63 e614               	inc d5
   726                          @nb:
   727  2a65 209d10             	jsr skipeol
   728  2a68 809d               	bra @l
   729                          @end:
   730  2a6a c614               	dec d5
   731  2a6c 1002               	bpl @sk1
   732  2a6e 800e               	bra @fd				; found: carry on after ENDIF
   733                          @sk1:
   734  2a70 e620d002e622       	+INC32 a0
   735  2a76 80a8               	bra @sk
   736                          @else:
   737  2a78 a514               	lda d5
   738  2a7a 0518               	ora d6
   739  2a7c d0f2               	bne @sk1
   740                          @fd:
   741  2a7e 208a2a             	jsr fl_past1
   742  2a81 4c851b             	jmp newstmt
   743                          @if:
   744  2a84 a912004c591e       	+ERROR E_IF
   745                          
   746                          ; A5 = A0 + 1, D_CURLIN = A1, not in a one line IF
   747                          fl_past1:
   748  2a8a e620d002e622       	+INC32 a0
   749  2a90 4c2725             	jmp fl_go
   750                          
   751                          ; is the IF at A0 the start of a block (nothing after its THEN)? Z set if so. keeps A0
   752                          isblockif:
   753  2a93 a5208528a522852a   	+MOV32 a0, a2
   754                          @l:
   755  2a9b 20ae23             	jsr fl_tok
   756  2a9e b019               	bcs @no
   757  2aa0 c9c100             	cmp #TK_THEN
   758  2aa3 d0f6               	bne @l
   759                          @s:
   760  2aa5 20a223             	jsr fl_getb
   761  2aa8 f014               	beq @yes
   762  2aaa c92000             	cmp #' '
   763  2aad f0f6               	beq @s
   764  2aaf c98e00             	cmp #TK_REM
   765  2ab2 f00a               	beq @yes
   766  2ab4 c9ac00             	cmp #TK_APOS
   767  2ab7 f005               	beq @yes
   768                          @no:
   769  2ab9 a20100             	ldx #1
   770  2abc 8003               	bra @r
   771                          @yes:
   772  2abe a20000             	ldx #0
   773                          @r:
   774  2ac1 a5288520a52a8522   	+MOV32 a2, a0
   775  2ac9 6402               	stz d0+2
   776  2acb 8600               	stx d0
   777  2acd 8a                 	txa
   778  2ace 60                 	rts
   779                          
   780                          st_endif:
   781                          st_endsw:
   782  2acf 60                 	rts
   783                          
   784                          ; ---------------------------------------------------------------- WHILE, REPEAT
   785                          
   786                          st_while:
   787  2ad0 20a082             	jsr evaltruth
   788  2ad3 a500               	lda d0
   789  2ad5 0502               	ora d0+2
   790  2ad7 f01f               	beq @skip
   791                          	; true: push a frame that comes back to this WHILE, unless it's already there
   792  2ad9 20282b             	jsr fl_topwh
   793  2adc f019               	beq @r
   794  2ade a90300             	lda #F_WHILE
   795  2ae1 20a424             	jsr fl_pushf
   796  2ae4 a02c00b7388540c8...	+LDD32 D_STMT, t0
   797  2af1 a00c00             	ldy #FR_TEXT
   798  2af4 4cdd23             	jmp fl_st0
   799                          @r:
   800  2af7 60                 	rts
   801                          @skip:
   802                          	; false: drop this WHILE's frame if it's on top, then go past the matching WEND
   803  2af8 20282b             	jsr fl_topwh
   804  2afb d003               	bne @s
   805  2afd 206424             	jsr fl_pop
   806                          @s:
   807  2b00 20ee24             	jsr fl_scan0
   808                          @l:
   809  2b03 200a25             	jsr fl_nextpk
   810  2b06 b01a               	bcs @wh
   811  2b08 c99a00             	cmp #TK_WHILE
   812  2b0b d004               	bne @w
   813  2b0d e614               	inc d5
   814  2b0f 800c               	bra @n
   815                          @w:
   816  2b11 c99b00             	cmp #TK_WEND
   817  2b14 d007               	bne @n
   818  2b16 c614               	dec d5
   819  2b18 1003               	bpl @n
   820  2b1a 4c1b25             	jmp fl_past
   821                          @n:
   822  2b1d 205b10             	jsr skipstmt
   823  2b20 80e1               	bra @l
   824                          @wh:
   825  2b22 a911004c591e       	+ERROR E_WH
   826                          
   827                          ; Z set if the frame on top of the control stack (A0) is this WHILE's (FR_TEXT = D_STMT)
   828                          fl_topwh:
   829  2b28 203e24             	jsr fl_toptype
   830  2b2b c90300             	cmp #F_WHILE
   831  2b2e d01c               	bne @r
   832  2b30 a02c00b7388540c8...	+LDD32 D_STMT, t0
   833  2b3d a00c00             	ldy #FR_TEXT
   834  2b40 b720               	lda [a0],y
   835  2b42 c540               	cmp t0
   836  2b44 d006               	bne @r
   837  2b46 c8                 	iny
   838  2b47 c8                 	iny
   839  2b48 b720               	lda [a0],y
   840  2b4a c542               	cmp t0+2
   841                          @r:
   842  2b4c 60                 	rts
   843                          
   844                          ; WEND: back to the WHILE, which tests again
   845                          st_wend:
   846  2b4d 203e24             	jsr fl_toptype
   847  2b50 c90300             	cmp #F_WHILE
   848  2b53 d006               	bne @ww
   849  2b55 207524             	jsr fl_resume
   850  2b58 4c851b             	jmp newstmt
   851                          @ww:
   852  2b5b a90f004c591e       	+ERROR E_WW
   853                          
   854                          st_repeat:
   855  2b61 a90400             	lda #F_REPEAT
   856  2b64 4ca424             	jmp fl_pushf
   857                          
   858                          st_until:
   859  2b67 203e24             	jsr fl_toptype
   860  2b6a c90400             	cmp #F_REPEAT
   861  2b6d d01f               	bne @ur
   862  2b6f 20a082             	jsr evaltruth
   863  2b72 a03000b7388520c8...	+LDD32 D_CSP, a0
   864  2b7f a500               	lda d0
   865  2b81 0502               	ora d0+2
   866  2b83 f003               	beq @again
   867  2b85 4c6424             	jmp fl_pop
   868                          @again:
   869  2b88 207524             	jsr fl_resume
   870  2b8b 4c851b             	jmp newstmt
   871                          @ur:
   872  2b8e a910004c591e       	+ERROR E_UR
   873                          
   874                          ; ---------------------------------------------------------------- SWITCH
   875                          
   876                          ; SWITCH expr
   877                          ; CASE value [, value ...]     (statements for the case; the next CASE/DEFAULT ends them)
   878                          ; DEFAULT                      (statements when no CASE matches)
   879                          ; ENDSWITCH
   880                          st_switch:
   881  2b94 20123e             	jsr eval
   882  2b97 a28000             	ldx #D_VA
   883  2b9a a0c000             	ldy #D_SWVAL
   884  2b9d 20f523             	jsr fl_cpv
   885  2ba0 a05000a900009738...	+CLRD32 D_SWDEFP
   886  2bac 20ee24             	jsr fl_scan0
   887                          @l:
   888  2baf 200a25             	jsr fl_nextpk
   889  2bb2 9006               	bcc @c
   890  2bb4 a913004c591e       	+ERROR E_SW
   891                          @c:
   892  2bba c99e00             	cmp #TK_SWITCH
   893  2bbd f018               	beq @nest
   894  2bbf c9a100             	cmp #TK_ENDSWITCH
   895  2bc2 f017               	beq @endsw
   896  2bc4 a614               	ldx d5
   897  2bc6 d00a               	bne @n
   898  2bc8 c9a000             	cmp #TK_DEFAULT
   899  2bcb f04c               	beq @def
   900  2bcd c99f00             	cmp #TK_CASE
   901  2bd0 f07c               	beq @case
   902                          @n:
   903  2bd2 205b10             	jsr skipstmt
   904  2bd5 80d8               	bra @l
   905                          @nest:
   906  2bd7 e614               	inc d5
   907  2bd9 80f7               	bra @n
   908                          @endsw:
   909  2bdb c614               	dec d5
   910  2bdd 1032               	bpl @n1
   911                          	; no CASE matched
   912  2bdf a05000b7388540c8...	+LDD32 D_SWDEFP, t0
   913  2bec 0540               	ora t0
   914  2bee f01b               	beq @past
   915  2bf0 a5408520a5428522   	+MOV32 t0, a0
   916  2bf8 a05400b7388524c8...	+LDD32 D_SWDEFL, a1
   917  2c05 202725             	jsr fl_go
   918  2c08 4c851b             	jmp newstmt
   919                          @past:
   920  2c0b 208a2a             	jsr fl_past1
   921  2c0e 4c851b             	jmp newstmt
   922                          @n1:
   923  2c11 e620d002e622       	+INC32 a0
   924  2c17 80b9               	bra @n
   925                          @def:
   926  2c19 a05000b738c8c817...	+TSTD32 D_SWDEFP
   927  2c22 d0ed               	bne @n1
   928  2c24 a5208540a5228542   	+MOV32 a0, t0
   929  2c2c e640d002e642       	+INC32 t0
   930  2c32 a05000a5409738c8...	+STD32 t0, D_SWDEFP
   931  2c3f a05400a5249738c8...	+STD32 a1, D_SWDEFL
   932  2c4c 80c3               	bra @n1
   933                          @case:
   934  2c4e a5208534a5228536   	+MOV32 a0, a5
   935  2c56 e634d002e636       	+INC32 a5
   936  2c5c a02800a5249738c8...	+STD32 a1, D_CURLIN		; for errors in the values
   937                          @cl:
   938  2c69 20123e             	jsr eval
   939  2c6c a2c000             	ldx #D_SWVAL
   940  2c6f a09000             	ldy #D_VB
   941  2c72 20f523             	jsr fl_cpv
   942  2c75 a91100             	lda #OP_EQ
   943  2c78 8500               	sta d0
   944  2c7a 6402               	stz d0+2
   945  2c7c 200242             	jsr binop
   946  2c7f a08800b738c8c817...	+TSTD32 D_VA+8
   947  2c88 d02a               	bne @match
   948  2c8a 209923             	jsr fl_peek
   949  2c8d c92c00             	cmp #','
   950  2c90 d008               	bne @cn
   951  2c92 e634d002e636       	+INC32 a5
   952  2c98 80cf               	bra @cl
   953                          @cn:
   954  2c9a a5348520a5368522   	+MOV32 a5, a0
   955  2ca2 a02800b7388524c8...	+LDD32 D_CURLIN, a1
   956  2caf 6414               	stz d5
   957  2cb1 821eff             	brl @n
   958                          @match:
   959  2cb4 a5348520a5368522   	+MOV32 a5, a0
   960  2cbc 205b10             	jsr skipstmt			; past the rest of the values
   961  2cbf a5208534a5228536   	+MOV32 a0, a5
   962  2cc7 a05800e220a90097...	+CLRDB D_SLIF
   963  2cd2 4c851b             	jmp newstmt
   964                          
   965                          ; CASE or DEFAULT reached by running: the end of a case. Go past ENDSWITCH
   966                          st_case:
   967  2cd5 20ee24             	jsr fl_scan0
   968                          @l:
   969  2cd8 200a25             	jsr fl_nextpk
   970  2cdb b01a               	bcs @sw
   971  2cdd c99e00             	cmp #TK_SWITCH
   972  2ce0 d004               	bne @e
   973  2ce2 e614               	inc d5
   974  2ce4 800c               	bra @n
   975                          @e:
   976  2ce6 c9a100             	cmp #TK_ENDSWITCH
   977  2ce9 d007               	bne @n
   978  2ceb c614               	dec d5
   979  2ced 1003               	bpl @n
   980  2cef 4c1b25             	jmp fl_past
   981                          @n:
   982  2cf2 205b10             	jsr skipstmt
   983  2cf5 80e1               	bra @l
   984                          @sw:
   985  2cf7 a913004c591e       	+ERROR E_SW
   986                          
   987                          ; ---------------------------------------------------------------- FOR, NEXT
   988                          
   989                          st_for:
   990  2cfd 208d37             	jsr getname
   991  2d00 a73429ff00         	+GETC a5
   992  2d05 c92800             	cmp #'('
   993  2d08 f04e               	beq @sn
   994  2d0a a51c               	lda d7
   995  2d0c c90400             	cmp #K_STR
   996  2d0f d006               	bne @nt
   997  2d11 a903004c591e       	+ERROR E_TM
   998                          @nt:
   999  2d17 203d39             	jsr scalar			; -> A1
  1000  2d1a a04800a5249738c8...	+STD32 a1, D_FORVAR
  1001  2d27 a51c               	lda d7
  1002  2d29 a05c009738         	+STD D_FORKIND
  1003  2d2e a93d00850020fb0f   	+EXPECT '='
  1004  2d36 204782             	jsr evalnum
  1005  2d39 a04800b7388524c8...	+LDD32 D_FORVAR, a1
  1006  2d46 a05c00b738         	+LDD D_FORKIND
  1007  2d4b 851c               	sta d7
  1008  2d4d 20153d             	jsr assign
  1009  2d50 209923             	jsr fl_peek
  1010  2d53 c9c200             	cmp #TK_TO
  1011  2d56 f006               	beq @to
  1012                          @sn:
  1013  2d58 a900004c591e       	+ERROR E_SN
  1014                          @to:
  1015  2d5e e634d002e636       	+INC32 a5
  1016  2d64 204782             	jsr evalnum
  1017  2d67 201e2e             	jsr forconv
  1018  2d6a a28000             	ldx #D_VA
  1019  2d6d a0d000             	ldy #D_FORLIM
  1020  2d70 20f523             	jsr fl_cpv
  1021  2d73 209923             	jsr fl_peek
  1022  2d76 c9c300             	cmp #TK_STEP
  1023  2d79 d00b               	bne @one
  1024  2d7b e634d002e636       	+INC32 a5
  1025  2d81 204782             	jsr evalnum
  1026  2d84 8028               	bra @st
  1027                          @one:
  1028  2d86 a90100             	lda #T_INT
  1029  2d89 a080009738         	+STD D_VA
  1030  2d8e a08400a900009738...	+CLRD32 D_VA+4
  1031  2d9a a08800a900009738...	+CLRD32 D_VA+8
  1032  2da6 a90100             	lda #1
  1033  2da9 a088009738         	+STD D_VA+8
  1034                          @st:
  1035  2dae 201e2e             	jsr forconv
  1036  2db1 a28000             	ldx #D_VA
  1037  2db4 a0e000             	ldy #D_FORSTEP
  1038  2db7 20f523             	jsr fl_cpv
  1039                          	; a FOR for the same variable that's still on the stack goes, with everything above it
  1040  2dba 202124             	jsr fl_csp
  1041  2dbd a04800b738851cc8...	+LDD32 D_FORVAR, d7
  1042                          @fl:
  1043  2dca 204124             	jsr fl_type
  1044  2dcd f019               	beq @push
  1045  2dcf c90500             	cmp #F_CALL
  1046  2dd2 f014               	beq @push
  1047  2dd4 c90100             	cmp #F_FOR
  1048  2dd7 d00a               	bne @fn
  1049  2dd9 20de24             	jsr fl_isvar
  1050  2ddc d005               	bne @fn
  1051  2dde 206424             	jsr fl_pop
  1052  2de1 8005               	bra @push
  1053                          @fn:
  1054  2de3 205424             	jsr fl_skip
  1055  2de6 80e2               	bra @fl
  1056                          @push:
  1057  2de8 a90100             	lda #F_FOR
  1058  2deb 20a424             	jsr fl_pushf
  1059  2dee a05c00b738         	+LDD D_FORKIND
  1060  2df3 a00200             	ldy #FR_KIND
  1061  2df6 9720               	sta [a0],y
  1062  2df8 a04800b7388540c8...	+LDD32 D_FORVAR, t0
  1063  2e05 a00400             	ldy #FR_VAR
  1064  2e08 20dd23             	jsr fl_st0
  1065  2e0b 38                 	sec				; limit and step (they're next to each other)
  1066  2e0c a520               	lda a0
  1067  2e0e e538               	sbc a6
  1068  2e10 18                 	clc
  1069  2e11 691000             	adc #FR_LIMIT
  1070  2e14 a8                 	tay
  1071  2e15 a2d000             	ldx #D_FORLIM
  1072  2e18 a91000             	lda #16
  1073  2e1b 4cf823             	jmp fl_cpn
  1074                          
  1075                          ; the FOR limit or step in VA to the type of the loop variable
  1076                          forconv:
  1077  2e1e 18a5386980008520...	+LEAD D_VA, a0
  1078  2e2d a05c00b738         	+LDD D_FORKIND
  1079  2e32 c90300             	cmp #K_FLT
  1080  2e35 d003               	bne @i
  1081  2e37 4c8b77             	jmp toflt
  1082                          @i:
  1083  2e3a 4c3377             	jmp toint
  1084                          
  1085                          st_next:
  1086  2e3d 641c641e           	+CLR32 d7			; variable address, 0 = any
  1087  2e41 209923             	jsr fl_peek
  1088  2e44 201610             	jsr isalpha
  1089  2e47 b017               	bcs @find
  1090  2e49 208d37             	jsr getname
  1091  2e4c 206a38             	jsr findvar
  1092  2e4f a5200522           	+TST32 a0
  1093  2e53 f034               	beq @nf
  1094  2e55 201839             	jsr vardata
  1095  2e58 a524851ca526851e   	+MOV32 a1, d7
  1096                          @find:
  1097  2e60 202124             	jsr fl_csp
  1098                          @l:
  1099  2e63 204124             	jsr fl_type
  1100  2e66 f021               	beq @nf
  1101  2e68 c90100             	cmp #F_FOR
  1102  2e6b d00b               	bne @skip
  1103  2e6d a51c051e           	+TST32 d7
  1104  2e71 f01c               	beq @found
  1105  2e73 20de24             	jsr fl_isvar
  1106  2e76 f017               	beq @found
  1107                          @skip:
  1108  2e78 a720               	lda [a0]
  1109  2e7a c90200             	cmp #F_GOSUB
  1110  2e7d f00a               	beq @nf
  1111  2e7f c90500             	cmp #F_CALL
  1112  2e82 f005               	beq @nf
  1113  2e84 205424             	jsr fl_skip
  1114  2e87 80da               	bra @l
  1115                          @nf:
  1116  2e89 a907004c591e       	+ERROR E_NF
  1117                          @found:
  1118  2e8f a03000a5209738c8...	+STD32 a0, D_CSP
  1119  2e9c a5208528a522852a   	+MOV32 a0, a2			; the frame
  1120  2ea4 a00400             	ldy #FR_VAR
  1121  2ea7 a22400             	ldx #a1
  1122  2eaa 20e823             	jsr fl_ldl
  1123  2ead a00200             	ldy #FR_KIND
  1124  2eb0 b728               	lda [a2],y
  1125  2eb2 c90300             	cmp #K_FLT
  1126  2eb5 d003               	bne @int
  1127  2eb7 4c422f             	jmp @flt
  1128                          @int:
  1129                          	; integer: var += step, compare with the limit
  1130  2eba c90100             	cmp #K_INT
  1131  2ebd d010               	bne @long
  1132  2ebf a724               	lda [a1]
  1133  2ec1 8504               	sta d1
  1134  2ec3 a00200             	ldy #2
  1135  2ec6 b724               	lda [a1],y
  1136  2ec8 8506               	sta d1+2
  1137  2eca 201030             	jsr fl_sx
  1138  2ecd 800f               	bra @ia
  1139                          @long:
  1140  2ecf a00000             	ldy #0
  1141  2ed2 a20000             	ldx #d0
  1142  2ed5 201d30             	jsr fl_lda1
  1143  2ed8 a20400             	ldx #d1
  1144  2edb 201d30             	jsr fl_lda1
  1145                          @ia:
  1146  2ede 18                 	clc
  1147  2edf a02800             	ldy #FR_STEP+8
  1148  2ee2 a504               	lda d1
  1149  2ee4 7728               	adc [a2],y
  1150  2ee6 8504               	sta d1
  1151  2ee8 c8                 	iny
  1152  2ee9 c8                 	iny
  1153  2eea a506               	lda d1+2
  1154  2eec 7728               	adc [a2],y
  1155  2eee 8506               	sta d1+2
  1156  2ef0 a02400             	ldy #FR_STEP+4
  1157  2ef3 a500               	lda d0
  1158  2ef5 7728               	adc [a2],y
  1159  2ef7 8500               	sta d0
  1160  2ef9 c8                 	iny
  1161  2efa c8                 	iny
  1162  2efb a502               	lda d0+2
  1163  2efd 7728               	adc [a2],y
  1164  2eff 8502               	sta d0+2
  1165  2f01 a00200             	ldy #FR_KIND
  1166  2f04 b728               	lda [a2],y
  1167  2f06 c90100             	cmp #K_INT
  1168  2f09 d010               	bne @sl
  1169  2f0b a504               	lda d1
  1170  2f0d 8724               	sta [a1]
  1171  2f0f a00200             	ldy #2
  1172  2f12 a506               	lda d1+2
  1173  2f14 9724               	sta [a1],y
  1174  2f16 201030             	jsr fl_sx			; compare the 32 bit value, sign extended
  1175  2f19 800f               	bra @ic
  1176                          @sl:
  1177  2f1b a00000             	ldy #0
  1178  2f1e a20000             	ldx #d0
  1179  2f21 202a30             	jsr fl_sta1
  1180  2f24 a20400             	ldx #d1
  1181  2f27 202a30             	jsr fl_sta1
  1182                          @ic:
  1183  2f2a a01400             	ldy #FR_LIMIT+4
  1184  2f2d a20800             	ldx #d2
  1185  2f30 20e823             	jsr fl_ldl
  1186  2f33 a20c00             	ldx #d3
  1187  2f36 20e823             	jsr fl_ldl
  1188  2f39 20ce77             	jsr cmp64			; D4 = 1 equal, 2 less, 4 greater (var vs limit)
  1189  2f3c a02600             	ldy #FR_STEP+6			; the sign of the step
  1190  2f3f 829700             	brl @test
  1191                          @flt:
  1192  2f42 a5248520a5268522   	+MOV32 a1, a0
  1193  2f4a a9e0fc852ca91b00...	+LDI32 FPACC, a3
  1194  2f54 206376             	jsr fcopy
  1195  2f57 a5288520a52a8522   	+MOV32 a2, a0
  1196  2f5f 18a5206924008520...	+ADDI32 FR_STEP+4, a0
  1197  2f6e a9f0fc852ca91b00...	+LDI32 FPARG, a3
  1198  2f78 206376             	jsr fcopy
  1199  2f7b e220               	+A8
  1200  2f7d a920               	lda #X
  1201  2f7f 8f44fc1b           	sta FP_ADD
  1202  2f83 c220               	+A16
  1203  2f85 20d576             	jsr fcheck
  1204  2f88 a9e0fc8520a91b00...	+LDI32 FPACC, a0
  1205  2f92 a524852ca526852e   	+MOV32 a1, a3
  1206  2f9a 206376             	jsr fcopy
  1207  2f9d a5288520a52a8522   	+MOV32 a2, a0
  1208  2fa5 18a5206914008520...	+ADDI32 FR_LIMIT+4, a0
  1209  2fb4 a9f0fc852ca91b00...	+LDI32 FPARG, a3
  1210  2fbe 206376             	jsr fcopy
  1211  2fc1 e220               	+A8
  1212  2fc3 a920               	lda #X
  1213  2fc5 8f4ffc1b           	sta FP_CMP
  1214  2fc9 afbffc1b           	lda FPCOND
  1215  2fcd c220               	+A16
  1216  2fcf 29ff00             	and #$00ff
  1217  2fd2 8510               	sta d4
  1218  2fd4 6412               	stz d4+2
  1219  2fd6 a02c00             	ldy #FR_STEP+12			; the sign of the step (the byte at +13)
  1220                          @test:
  1221  2fd9 b728               	lda [a2],y
  1222  2fdb 3007               	bmi @neg
  1223  2fdd a510               	lda d4
  1224  2fdf 290300             	and #3				; step >= 0: go on while var <= limit
  1225  2fe2 8005               	bra @t
  1226                          @neg:
  1227  2fe4 a510               	lda d4
  1228  2fe6 290500             	and #5				; step < 0: go on while var >= limit
  1229                          @t:
  1230  2fe9 aa                 	tax
  1231  2fea a5288520a52a8522   	+MOV32 a2, a0
  1232  2ff2 8a                 	txa
  1233  2ff3 f006               	beq @done
  1234  2ff5 207524             	jsr fl_resume
  1235  2ff8 4c851b             	jmp newstmt
  1236                          @done:
  1237  2ffb 206424             	jsr fl_pop
  1238  2ffe 209923             	jsr fl_peek
  1239  3001 c92c00             	cmp #','
  1240  3004 d009               	bne @r
  1241  3006 e634d002e636       	+INC32 a5
  1242  300c 4c3d2e             	jmp st_next
  1243                          @r:
  1244  300f 60                 	rts
  1245                          
  1246                          ; D0 = the sign of D1, extended
  1247                          fl_sx:
  1248  3010 a20000             	ldx #0
  1249  3013 a506               	lda d1+2
  1250  3015 1001               	bpl @p
  1251  3017 ca                 	dex
  1252                          @p:
  1253  3018 8600               	stx d0
  1254  301a 8602               	stx d0+2
  1255  301c 60                 	rts
  1256                          
  1257                          ; the long at [A1],Y to the pseudo register at X (fl_lda1), or back (fl_sta1). Y + 4
  1258                          fl_lda1:
  1259  301d b724               	lda [a1],y
  1260  301f 9500               	sta 0,x
  1261  3021 c8                 	iny
  1262  3022 c8                 	iny
  1263  3023 b724               	lda [a1],y
  1264  3025 9502               	sta 2,x
  1265  3027 c8                 	iny
  1266  3028 c8                 	iny
  1267  3029 60                 	rts
  1268                          fl_sta1:
  1269  302a b500               	lda 0,x
  1270  302c 9724               	sta [a1],y
  1271  302e c8                 	iny
  1272  302f c8                 	iny
  1273  3030 b502               	lda 2,x
  1274  3032 9724               	sta [a1],y
  1275  3034 c8                 	iny
  1276  3035 c8                 	iny
  1277  3036 60                 	rts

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
    11  3037 207a3b             	jsr target			; -> A1, D7
    12  303a d426d424           	+PUSH32 a1
    13  303e d41c               	pei (d7)
    14  3040 a93d00850020fb0f   	+EXPECT '='
    15  3048 20123e             	jsr eval
    16  304b 68                 	pla
    17  304c 851c               	sta d7
    18  304e 688524688526       	+POP32 a1
    19  3054 4c153d             	jmp assign
    20                          
    21                          ; PRINT [#n,] items: to file n if there's a #n (D_FOUT, for putc), else to the screen
    22                          st_print:
    23  3057 20d591             	jsr pfile
    24  305a 20be31             	jsr io_peek
    25  305d c9cb00             	cmp #TK_USING
    26  3060 d005               	bne @p
    27  3062 20c25c             	jsr st_using
    28  3065 800f               	bra @r
    29                          @p:
    30  3067 641c               	stz d7				; 1: the last item was ; or , (no new line)
    31  3069 641e               	stz d7+2
    32  306b 8015               	bra @l
    33                          @end:
    34  306d a51c051e           	+TST32 d7
    35  3071 d003               	bne @r
    36  3073 20300e             	jsr crlf
    37                          @r:
    38  3076 a0f807e220a90097...	+CLRDB D_FOUT			; output back on the screen
    39  3081 60                 	rts
    40                          @l:
    41  3082 20be31             	jsr io_peek
    42  3085 f0e6               	beq @end
    43  3087 c93a00             	cmp #':'
    44  308a f0e1               	beq @end
    45  308c c9a200             	cmp #TK_ELSE
    46  308f f0dc               	beq @end
    47  3091 a20100             	ldx #1
    48  3094 861c               	stx d7
    49  3096 641e               	stz d7+2
    50  3098 c93b00             	cmp #';'
    51  309b d008               	bne @c
    52  309d e634d002e636       	+INC32 a5
    53  30a3 80dd               	bra @l
    54                          @c:
    55  30a5 c92c00             	cmp #','
    56  30a8 d04a               	bne @t
    57  30aa e634d002e636       	+INC32 a5
    58  30b0 a0f807b73829ff00   	+LDDB D_FOUT
    59  30b8 d019               	bne @fz
    60                          @z:
    61  30ba 20350e             	jsr space			; to the next 14 column zone
    62  30bd af14fc1b           	lda IO_CON_CURSORH
    63  30c1 29ff00             	and #$00ff
    64                          @m:
    65  30c4 c90e00             	cmp #14
    66  30c7 9005               	bcc @mz
    67  30c9 e90e00             	sbc #14
    68  30cc 80f6               	bra @m
    69                          @mz:
    70  30ce aa                 	tax
    71  30cf d0e9               	bne @z
    72  30d1 80af               	bra @l
    73                          @fz:
    74  30d3 201292             	jsr outcol			; a file: 14 - column MOD 14 spaces
    75  30d6 a500               	lda d0
    76                          @fm:
    77  30d8 c90e00             	cmp #14
    78  30db 9005               	bcc @fmz
    79  30dd e90e00             	sbc #14
    80  30e0 80f6               	bra @fm
    81                          @fmz:
    82  30e2 49ffff             	eor #$ffff
    83  30e5 38                 	sec
    84  30e6 690e00             	adc #14
    85  30e9 8504               	sta d1
    86                          @fzl:
    87  30eb 20350e             	jsr space
    88  30ee c604               	dec d1
    89  30f0 d0f9               	bne @fzl
    90  30f2 808e               	bra @l
    91                          @t:
    92  30f4 c9c900             	cmp #TK_TAB
    93  30f7 d017               	bne @s
    94  30f9 e634d002e636       	+INC32 a5
    95  30ff 205031             	jsr parenbytep			; TAB(0) is the first column
    96                          @tl:
    97  3102 201292             	jsr outcol
    98  3105 a500               	lda d0
    99  3107 c504               	cmp d1
   100  3109 b021               	bcs @gl
   101  310b 20350e             	jsr space
   102  310e 80f2               	bra @tl
   103                          @s:
   104  3110 c9ca00             	cmp #TK_SPC
   105  3113 d01a               	bne @e
   106  3115 e634d002e636       	+INC32 a5
   107  311b 205031             	jsr parenbytep
   108                          @sl:
   109  311e a504               	lda d1
   110  3120 29ff00             	and #$00ff
   111  3123 f007               	beq @gl
   112  3125 20350e             	jsr space
   113  3128 c604               	dec d1
   114  312a 80f2               	bra @sl
   115                          @gl:
   116  312c 8253ff             	brl @l
   117                          @e:
   118  312f 205831             	jsr evalp
   119  3132 208131             	jsr printva
   120  3135 641c               	stz d7
   121  3137 641e               	stz d7+2
   122  3139 8246ff             	brl @l
   123                          
   124                          ; ( byte expression ) -> D1
   125                          parenbyte:
   126  313c a92800850020fb0f   	+EXPECT '('
   127  3144 208882             	jsr evalbyte
   128  3147 a92900850020fb0f   	+EXPECT ')'
   129  314f 60                 	rts
   130                          
   131                          ; parenbyte while printing to a file: as evalp
   132                          parenbytep:
   133  3150 206931             	jsr io_fsave
   134  3153 203c31             	jsr parenbyte
   135  3156 8006               	bra io_frest
   136                          
   137                          ; eval while printing (PRINT, WRITE): the expression could call a function that prints
   138                          ; (to the screen or another file), so D_FOUT is 0 while it runs and put back after it
   139                          evalp:
   140  3158 206931             	jsr io_fsave
   141  315b 20123e             	jsr eval
   142                          	; fall into io_frest
   143                          
   144                          ; (branch here) D_FOUT = what io_fsave kept on the stack, then return
   145                          io_frest:
   146  315e 68                 	pla
   147  315f a0f807e2209738c2...	+STDB D_FOUT
   148  3168 60                 	rts
   149                          
   150                          ; D_FOUT on the stack (under the return address: the caller pulls it with io_frest), then 0
   151                          io_fsave:
   152  3169 a0f807b73829ff00   	+LDDB D_FOUT
   153  3171 aa                 	tax
   154  3172 68                 	pla
   155  3173 da                 	phx
   156  3174 48                 	pha
   157  3175 a0f807e220a90097...	+CLRDB D_FOUT
   158  3180 60                 	rts
   159                          
   160                          ; print VA: strings as they are, numbers with a space (or -) in front and a space after
   161                          printva:
   162  3181 a08000b738         	+LDD D_VA
   163  3186 c90300             	cmp #T_STR
   164  3189 d01d               	bne @n
   165  318b a08400b7388520c8...	+LDD32 D_VA+4, a0
   166  3198 a08800b7388504c8...	+LDD32 D_VA+8, d1
   167  31a5 4cc70e             	jmp putn
   168                          @n:
   169  31a8 204b7a             	jsr numtext			; -> A0
   170  31ab a720               	lda [a0]
   171  31ad 29ff00             	and #$00ff
   172  31b0 c92d00             	cmp #'-'
   173  31b3 f003               	beq @p
   174  31b5 20350e             	jsr space
   175                          @p:
   176  31b8 207c0e             	jsr puts
   177  31bb 4c350e             	jmp space
   178                          
   179                          ; peek, -> A = the character (high byte 0), Z set at the end of the line
   180                          io_peek:
   181  31be 20ea0f             	jsr peek
   182  31c1 a500               	lda d0
   183  31c3 29ff00             	and #$00ff
   184  31c6 60                 	rts
   185                          
   186                          ; peeka0 (skip spaces at A0) for the text at A3: A0 = A3 first
   187                          io_pka3:
   188  31c7 a52c8520a52e8522   	+MOV32 a3, a0
   189                          ; skip spaces at A0 -> A = the next byte (high byte 0), Z set if it's 0. keeps all but A0
   190                          io_pka0:
   191  31cf a720               	lda [a0]
   192  31d1 29ff00             	and #$00ff
   193  31d4 c92000             	cmp #' '
   194  31d7 d008               	bne @r
   195  31d9 e620d002e622       	+INC32 a0
   196  31df 80ee               	bra io_pka0
   197                          @r:
   198  31e1 29ff00             	and #$00ff			; Z
   199  31e4 60                 	rts
   200                          
   201                          ; ---------------------------------------------------------------- INPUT, LINE INPUT
   202                          
   203                          ; an optional "prompt" followed by ; or , : print it. carry set if it ended with a comma
   204                          io_prompt:
   205  31e5 20be31             	jsr io_peek
   206  31e8 c92200             	cmp #'"'
   207  31eb d01e               	bne @n
   208  31ed 20123e             	jsr eval			; the prompt
   209  31f0 208131             	jsr printva
   210  31f3 20be31             	jsr io_peek
   211  31f6 c92c00             	cmp #','
   212  31f9 d008               	bne @s
   213  31fb e634d002e636       	+INC32 a5
   214  3201 38                 	sec
   215  3202 60                 	rts
   216                          @s:
   217  3203 a93b00850020fb0f   	+EXPECT ';'
   218                          @n:
   219  320b 18                 	clc
   220  320c 60                 	rts
   221                          
   222                          ; Ctrl-Z in INPUT / LINE INPUT
   223                          io_brk:
   224  320d a02c00b7388534c8...	+LDD32 D_STMT, a5
   225  321a 4c3123             	jmp do_break
   226                          
   227                          st_input:
   228  321d 20be31             	jsr io_peek
   229  3220 c92300             	cmp #'#'
   230  3223 d003               	bne @nf
   231  3225 4c5f98             	jmp st_finput
   232                          @nf:
   233  3228 a04c00a5349738c8...	+STD32 a5, D_INSAVE
   234                          @again:
   235  3235 20e531             	jsr io_prompt
   236  3238 b006               	bcs @read
   237  323a 204d0e             	jsr pstr
   238  323d 3f2000             	!tx "? ",0
   239                          @read:
   240  3240 d436d434           	+PUSH32 a5
   241  3244 20490f             	jsr inputline
   242  3247 a500               	lda d0
   243  3249 30c2               	bmi io_brk
   244  324b 688534688536       	+POP32 a5
   245  3251 a520852ca522852e   	+MOV32 a0, a3			; the typed line
   246                          @var:
   247  3259 d42ed42c           	+PUSH32 a3
   248  325d 207a3b             	jsr target			; -> A1, D7
   249  3260 68852c68852e       	+POP32 a3
   250  3266 a52c8520a52e8522   	+MOV32 a3, a0
   251  326e 202b33             	jsr field			; -> A0 = text, D1 = length, A3 after the field (keeps A1, D7)
   252  3271 20d632             	jsr io_val
   253  3274 d03b               	bne @redo
   254  3276 d42ed42c           	+PUSH32 a3
   255  327a 20153d             	jsr assign
   256  327d 68852c68852e       	+POP32 a3
   257  3283 20be31             	jsr io_peek
   258  3286 c92c00             	cmp #','
   259  3289 d00d               	bne @done
   260  328b e634d002e636       	+INC32 a5
   261  3291 20c731             	jsr io_pka3
   262  3294 f01b               	beq @redo			; not enough typed
   263  3296 80c1               	bra @var
   264                          @done:
   265  3298 20c731             	jsr io_pka3
   266  329b f013               	beq @r
   267  329d 204d0e             	jsr pstr
   268  32a0 3f45787472612069...	!tx "?Extra ignored",13,0
   269                          @r:
   270  32b0 60                 	rts
   271                          @redo:
   272  32b1 204d0e             	jsr pstr
   273  32b4 3f5265646f206672...	!tx "?Redo from start",13,0
   274  32c6 a04c00b7388534c8...	+LDD32 D_INSAVE, a5
   275  32d3 825fff             	brl @again
   276                          
   277                          ; the text at A0 (length D1) into VA for a variable of kind D7: a string as it is, or a
   278                          ; number (strnum). Z set if fine, clear if the text isn't a number. keeps A1, A3, D7
   279                          io_val:
   280  32d6 a51c               	lda d7
   281  32d8 c90400             	cmp #K_STR
   282  32db f029               	beq io_vstr
   283  32dd a5048500a5068502   	+MOV32 d1, d0
   284  32e5 d426d424           	+PUSH32 a1
   285  32e9 d42ed42c           	+PUSH32 a3
   286  32ed d41c               	pei (d7)
   287  32ef 20f37c             	jsr strnum
   288  32f2 68                 	pla
   289  32f3 851c               	sta d7
   290  32f5 68852c68852e       	+POP32 a3
   291  32fb 688524688526       	+POP32 a1
   292  3301 a5000502           	+TST32 d0
   293  3305 60                 	rts
   294                          ; VA = the string at A0, length D1. Z set
   295                          io_vstr:
   296  3306 a08400             	ldy #D_VA+4
   297  3309 a520               	lda a0
   298  330b 9738               	sta [a6],y
   299  330d c8                 	iny
   300  330e c8                 	iny
   301  330f a522               	lda a0+2
   302  3311 9738               	sta [a6],y
   303  3313 c8                 	iny
   304  3314 c8                 	iny
   305  3315 a504               	lda d1
   306  3317 9738               	sta [a6],y
   307  3319 c8                 	iny
   308  331a c8                 	iny
   309  331b a506               	lda d1+2
   310  331d 9738               	sta [a6],y
   311  331f a90300             	lda #T_STR
   312  3322 a080009738         	+STD D_VA
   313  3327 a90000             	lda #0
   314  332a 60                 	rts
   315                          
   316                          ; the next field of an INPUT line at A0: a quoted string, or text up to a comma (spaces
   317                          ; around it removed). -> A0 = start, D1 = length, A3 = after it (and after its comma)
   318                          field:
   319  332b 20cf31             	jsr io_pka0
   320  332e c92200             	cmp #'"'
   321  3331 d00e               	bne @u
   322  3333 e620d002e622       	+INC32 a0
   323  3339 206833             	jsr io_scanq
   324  333c 20cf31             	jsr io_pka0
   325  333f 8006               	bra @comma
   326                          @u:
   327  3341 a92c00             	lda #','
   328  3344 209733             	jsr io_scanu
   329                          @comma:
   330  3347 a720               	lda [a0]
   331  3349 29ff00             	and #$00ff
   332  334c c92c00             	cmp #','
   333  334f d006               	bne @r
   334  3351 e620d002e622       	+INC32 a0
   335                          @r:
   336  3357 a520852ca522852e   	+MOV32 a0, a3
   337  335f a5288520a52a8522   	+MOV32 a2, a0
   338  3367 60                 	rts
   339                          
   340                          ; A0 just after an opening quote: A2 = A0, D1 = the length up to the closing quote (or the
   341                          ; end of the line), A0 after the closing quote (or at the zero)
   342                          io_scanq:
   343  3368 a5208528a522852a   	+MOV32 a0, a2
   344  3370 a00000             	ldy #0
   345                          @l:
   346  3373 b728               	lda [a2],y
   347  3375 29ff00             	and #$00ff
   348  3378 f00a               	beq @e
   349  337a c8                 	iny
   350  337b c92200             	cmp #'"'
   351  337e d0f3               	bne @l
   352  3380 98                 	tya
   353  3381 3a                 	dec
   354  3382 8001               	bra @s
   355                          @e:
   356  3384 98                 	tya
   357                          @s:
   358  3385 8504               	sta d1
   359  3387 6406               	stz d1+2
   360                          ; A0 = A2 + Y
   361                          io_a0y:
   362  3389 98                 	tya
   363  338a 18                 	clc
   364  338b 6528               	adc a2
   365  338d 8520               	sta a0
   366  338f a52a               	lda a2+2
   367  3391 690000             	adc #0
   368  3394 8522               	sta a0+2
   369  3396 60                 	rts
   370                          
   371                          ; text at A0 up to a zero, a comma or the character A: A2 = A0, A0 at the end, D1 = the
   372                          ; length without the spaces at the end
   373                          io_scanu:
   374  3397 8580               	sta io_stop
   375  3399 a5208528a522852a   	+MOV32 a0, a2
   376  33a1 a00000             	ldy #0
   377                          @l:
   378  33a4 b728               	lda [a2],y
   379  33a6 29ff00             	and #$00ff
   380  33a9 f00c               	beq @e
   381  33ab c92c00             	cmp #','
   382  33ae f007               	beq @e
   383  33b0 c580               	cmp io_stop
   384  33b2 f003               	beq @e
   385  33b4 c8                 	iny
   386  33b5 80ed               	bra @l
   387                          @e:
   388  33b7 208933             	jsr io_a0y
   389                          @t:
   390  33ba 98                 	tya				; trim spaces off the end
   391  33bb f00c               	beq @z
   392  33bd 88                 	dey
   393  33be b728               	lda [a2],y
   394  33c0 29ff00             	and #$00ff
   395  33c3 c92000             	cmp #' '
   396  33c6 f0f2               	beq @t
   397  33c8 c8                 	iny
   398                          @z:
   399  33c9 8404               	sty d1
   400  33cb 6406               	stz d1+2
   401  33cd 60                 	rts
   402                          
   403                          ; LINE INPUT ["prompt";] string variable: the whole line
   404                          st_line:
   405  33ce 20be31             	jsr io_peek
   406  33d1 c98400             	cmp #TK_INPUT
   407  33d4 f003               	beq @i
   408  33d6 4c2449             	jmp st_gline
   409                          @i:
   410  33d9 e634d002e636       	+INC32 a5
   411  33df 20be31             	jsr io_peek
   412  33e2 c92300             	cmp #'#'
   413  33e5 d003               	bne @nf
   414  33e7 4c5299             	jmp st_flinput
   415                          @nf:
   416  33ea 20e531             	jsr io_prompt
   417  33ed 207a3b             	jsr target
   418  33f0 a51c               	lda d7
   419  33f2 c90400             	cmp #K_STR
   420  33f5 d03c               	bne @tm
   421  33f7 d426d424           	+PUSH32 a1
   422  33fb d436d434           	+PUSH32 a5
   423  33ff 20490f             	jsr inputline
   424  3402 a500               	lda d0
   425  3404 1003               	bpl @ok
   426  3406 4c0d32             	jmp io_brk
   427                          @ok:
   428  3409 688534688536       	+POP32 a5
   429  340f 688524688526       	+POP32 a1
   430  3415 a00000             	ldy #0
   431                          @len:
   432  3418 b720               	lda [a0],y
   433  341a 29ff00             	and #$00ff
   434  341d f003               	beq @le
   435  341f c8                 	iny
   436  3420 80f6               	bra @len
   437                          @le:
   438  3422 8404               	sty d1
   439  3424 6406               	stz d1+2
   440  3426 200633             	jsr io_vstr
   441  3429 a90400             	lda #K_STR
   442  342c 851c               	sta d7
   443  342e 641e               	stz d7+2
   444  3430 4c153d             	jmp assign
   445                          @tm:
   446  3433 a903004c591e       	+ERROR E_TM
   447                          
   448                          ; ---------------------------------------------------------------- READ, DATA, RESTORE
   449                          
   450                          st_read:
   451                          @l:
   452  3439 207a3b             	jsr target			; -> A1, D7
   453  343c d426d424           	+PUSH32 a1
   454  3440 d41c               	pei (d7)
   455  3442 208734             	jsr dataitem			; -> A0, D1
   456  3445 68                 	pla
   457  3446 851c               	sta d7
   458  3448 688524688526       	+POP32 a1
   459  344e 20d632             	jsr io_val
   460  3451 d014               	bne @sn
   461  3453 20153d             	jsr assign
   462  3456 20be31             	jsr io_peek
   463  3459 c92c00             	cmp #','
   464  345c d008               	bne @r
   465  345e e634d002e636       	+INC32 a5
   466  3464 80d3               	bra @l
   467                          @r:
   468  3466 60                 	rts
   469                          @sn:
   470  3467 a03400b7388540c8...	+LDD32 D_DATLIN, t0		; the error is in the DATA line
   471  3474 a02800a5409738c8...	+STD32 t0, D_CURLIN
   472  3481 a900004c591e       	+ERROR E_SN
   473                          
   474                          ; the next DATA item -> A0 = text, D1 = length
   475                          dataitem:
   476  3487 a03800b7388520c8...	+LDD32 D_DATPTR, a0
   477  3494 a03400b7388524c8...	+LDD32 D_DATLIN, a1
   478  34a1 a05a00b73829ff00   	+LDDB D_DATIN
   479  34a9 f015               	beq @search
   480  34ab c90100             	cmp #1
   481  34ae f035               	beq @item
   482  34b0 20cf31             	jsr io_pka0			; after an item: a comma, or the end of the statement
   483  34b3 c92c00             	cmp #','
   484  34b6 d008               	bne @search
   485  34b8 e620d002e622       	+INC32 a0
   486  34be 8025               	bra @item
   487                          @search:
   488  34c0 a724               	lda [a1]			; no program at all
   489  34c2 f069               	beq @od
   490                          @sl:
   491  34c4 20cf31             	jsr io_pka0
   492  34c7 f00d               	beq @next
   493  34c9 c93a00             	cmp #':'
   494  34cc f008               	beq @next
   495  34ce c98300             	cmp #TK_DATA
   496  34d1 f00c               	beq @found
   497  34d3 205b10             	jsr skipstmt
   498                          @next:
   499  34d6 20ad10             	jsr nextstmt
   500  34d9 a500               	lda d0
   501  34db 3050               	bmi @od
   502  34dd 80e5               	bra @sl
   503                          @found:
   504  34df e620d002e622       	+INC32 a0
   505                          @item:
   506  34e5 20cf31             	jsr io_pka0
   507  34e8 c92200             	cmp #'"'
   508  34eb d00b               	bne @u
   509  34ed e620d002e622       	+INC32 a0
   510  34f3 206833             	jsr io_scanq
   511  34f6 8006               	bra @save
   512                          @u:
   513  34f8 a93a00             	lda #':'
   514  34fb 209733             	jsr io_scanu
   515                          @save:
   516  34fe a03800a5209738c8...	+STD32 a0, D_DATPTR
   517  350b a03400a5249738c8...	+STD32 a1, D_DATLIN
   518  3518 a90200             	lda #2
   519  351b a05a00e2209738c2...	+STDB D_DATIN
   520  3524 a5288520a52a8522   	+MOV32 a2, a0
   521  352c 60                 	rts
   522                          @od:
   523  352d a909004c591e       	+ERROR E_OD
   524                          
   525                          ; RESTORE [line]
   526                          st_restore:
   527  3533 20ea0f             	jsr peek
   528  3536 203e10             	jsr isjump
   529  3539 b00f               	bcs @top
   530  353b 202e06             	jsr jumpline
   531  353e 203e0b             	jsr findline
   532  3541 a5040506           	+TST32 d1
   533  3545 f015               	beq @us
   534  3547 4c6c0d             	jmp restore_at
   535                          @top:
   536  354a 18a5386900408520...	+LEAD D_SIZE, a0
   537  3559 4c6c0d             	jmp restore_at
   538                          @us:
   539  355c a902004c591e       	+ERROR E_US
   540                          
   541                          ; ---------------------------------------------------------------- DIM
   542                          
   543                          ; the SUBBLK bytes on the stack (as the caller sees them at S+1) are at A2 (bank 0)
   544                          st_dim:
   545  3562 208d37             	jsr getname
   546  3565 a734               	lda [a5]
   547  3567 29ff00             	and #$00ff
   548  356a c92800             	cmp #'('
   549  356d d054               	bne @sn
   550  356f 3b                 	tsc
   551  3570 38                 	sec
   552  3571 e94800             	sbc #SUBBLK
   553  3574 1b                 	tcs
   554  3575 20973a             	jsr subscripts			; -> D6 = number of dimensions, the largest indexes at S+1
   555  3578 20cf35             	jsr io_sub
   556  357b a618               	ldx d6
   557  357d a00000             	ldy #0
   558                          @c:
   559  3580 18                 	clc				; counts are one more than the largest index
   560  3581 b728               	lda [a2],y
   561  3583 690100             	adc #1
   562  3586 9728               	sta [a2],y
   563  3588 c8                 	iny
   564  3589 c8                 	iny
   565  358a b728               	lda [a2],y
   566  358c 690000             	adc #0
   567  358f 9728               	sta [a2],y
   568  3591 c8                 	iny
   569  3592 c8                 	iny
   570  3593 ca                 	dex
   571  3594 d0ea               	bne @c
   572  3596 a51c               	lda d7
   573  3598 098000             	ora #$80
   574  359b 851c               	sta d7
   575  359d 206a38             	jsr findvar
   576  35a0 a5200522           	+TST32 a0
   577  35a4 d023               	bne @dd
   578  35a6 20cf35             	jsr io_sub
   579  35a9 20563c             	jsr makearray
   580  35ac 3b                 	tsc
   581  35ad 18                 	clc
   582  35ae 694800             	adc #SUBBLK
   583  35b1 1b                 	tcs
   584  35b2 20be31             	jsr io_peek
   585  35b5 c92c00             	cmp #','
   586  35b8 d008               	bne @r
   587  35ba e634d002e636       	+INC32 a5
   588  35c0 80a0               	bra st_dim
   589                          @r:
   590  35c2 60                 	rts
   591                          @sn:
   592  35c3 a900004c591e       	+ERROR E_SN
   593                          @dd:
   594  35c9 a90b004c591e       	+ERROR E_DD
   595                          
   596                          ; A2 = the caller's S+1 (S+3 here)
   597                          io_sub:
   598  35cf 3b                 	tsc
   599  35d0 1a                 	inc
   600  35d1 1a                 	inc
   601  35d2 1a                 	inc
   602  35d3 8528               	sta a2
   603  35d5 642a               	stz a2+2
   604  35d7 60                 	rts
   605                          
   606                          ; ---------------------------------------------------------------- LOMEM, HIMEM
   607                          
   608                          ; HIMEM address: the last byte the variables can use. Clears the variables
   609                          st_himem:
   610  35d8 207e82             	jsr evaladdr
   611  35db a5048500a5068502   	+MOV32 d1, d0
   612  35e3 a502c91700d005a5...	+CMPI32 BASTOP, d0		; (below the file buffers)
   613  35ef b06d               	bcs io_fc
   614  35f1 a01000b7388508c8...	+LDD32 D_PRGEND, d2
   615  35fe 18a5086900048508...	+ADDI32 1024, d2
   616  360d a502c50ad004a500...	+CMP32 d2, d0
   617  3617 9045               	bcc io_fc
   618  3619 a5008504a5028506   	+MOV32 d0, d1			; not over the sprite area or shapes in use
   619  3621 a5388500a53a8502   	+MOV32 a6, d0
   620  3629 20d4a9             	jsr sx_block
   621  362c a5048500a5068502   	+MOV32 d1, d0
   622  3634 a00800a5009738c8...	+STD32 d0, D_HIMEM
   623  3641 e600d002e602       	+INC32 d0
   624  3647 a500               	lda d0
   625  3649 29feff             	and #$fffe
   626  364c 8500               	sta d0
   627  364e a00c00a5009738c8...	+STD32 d0, D_MEMTOP
   628  365b 4c0c0d             	jmp clear_all
   629                          io_fc:
   630  365e a906004c591e       	+ERROR E_FC
   631                          
   632                          ; LOMEM address: use the BASIC buffer there, or start a new empty one there
   633                          st_lomem:
   634  3664 207e82             	jsr evaladdr
   635  3667 a5048500a5068502   	+MOV32 d1, d0
   636  366f a500               	lda d0
   637  3671 4a                 	lsr
   638  3672 b0ea               	bcs io_fc
   639  3674 a502c90100d005a5...	+CMPI32 DEF_LOMEM, d0
   640  3680 90dc               	bcc io_fc
   641  3682 208193             	jsr closeall			; (the files belong to this block)
   642  3685 d43ad438           	+PUSH32 a6
   643  3689 a5008538a502853a   	+MOV32 d0, a6
   644  3691 208102             	jsr checkblock
   645  3694 d003               	bne +
   646  3696 82a500             	brl @use
   647                          +	; nothing there: a new buffer, up to the same HIMEM (or the default HIMEM if the
   648                          	; current one is below the new buffer)
   649  3699 a301               	lda 1,s
   650  369b 8520               	sta a0
   651  369d a303               	lda 3,s
   652  369f 8522               	sta a0+2
   653  36a1 a00800             	ldy #D_HIMEM
   654  36a4 b720               	lda [a0],y
   655  36a6 8500               	sta d0
   656  36a8 c8                 	iny
   657  36a9 c8                 	iny
   658  36aa b720               	lda [a0],y
   659  36ac 8502               	sta d0+2
   660  36ae a502c91700d005a5...	+CMPI32 BASTOP, d0
   661  36ba 900a               	bcc @hb
   662  36bc a9ffff8500a91600...	+LDI32 DEF_HIMEM, d0
   663                          @hb:
   664  36c6 a5388504a53a8506   	+MOV32 a6, d1
   665  36ce 18a5046900448504...	+ADDI32 D_SIZE+1024, d1
   666  36dd a502c506d004a500...	+CMP32 d1, d0
   667  36e7 b01f               	bcs @hm
   668  36e9 a9ffff8500a91600...	+LDI32 DEF_HIMEM, d0
   669  36f3 a502c506d004a500...	+CMP32 d1, d0
   670  36fd b009               	bcs @hm
   671  36ff 68853868853a       	+POP32 a6
   672  3705 8256ff             	brl io_fc
   673                          @hm:
   674  3708 a5008504a5028506   	+MOV32 d0, d1			; not over the sprite area or shapes in use (an
   675  3710 a5388500a53a8502   	+MOV32 a6, d0			; error goes back to the old block)
   676  3718 a301               	lda 1,s
   677  371a 8538               	sta a6
   678  371c a303               	lda 3,s
   679  371e 853a               	sta a6+2
   680  3720 20d4a9             	jsr sx_block
   681  3723 a5008538a502853a   	+MOV32 d0, a6
   682  372b a5048500a5068502   	+MOV32 d1, d0
   683  3733 207d03             	jsr setup
   684  3736 20ec0c             	jsr do_new
   685  3739 68                 	pla
   686  373a 68                 	pla
   687  373b 4c9104             	jmp ready
   688                          @use:
   689  373e 68                 	pla
   690  373f 68                 	pla
   691  3740 a538               	lda a6
   692  3742 8f001000           	sta+3 BPTR
   693  3746 a53a               	lda a6+2
   694  3748 8f021000           	sta+3 BPTR+2
   695  374c 206d03             	jsr nofiles			; (closed with the old block: none of its files are open)
   696  374f a05207e220a90097...	+CLRDB D_LBLOK
   697  375a 20dc02             	jsr checkprog
   698  375d f003               	beq @ok
   699  375f 200c0d             	jsr clear_all
   700                          @ok:
   701  3762 a04000a900009738...	+CLRD32 D_CONTPTR
   702  376e 18a5386900288520...	+LEAD D_CSTTOP, a0
   703  377d a03000a5209738c8...	+STD32 a0, D_CSP
   704  378a 4c9104             	jmp ready
   705                          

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
    13  378d 20ea0f             	jsr peek
    14  3790 a500               	lda d0
    15  3792 29ff00             	and #$00ff
    16  3795 201138             	jsr xp_alpha
    17  3798 b071               	bcs @sn
    18  379a a06000             	ldy #D_NAME
    19                          @l:
    20  379d a734               	lda [a5]
    21  379f 29ff00             	and #$00ff
    22  37a2 201138             	jsr xp_alpha
    23  37a5 9005               	bcc @c
    24  37a7 201e38             	jsr xp_digit
    25  37aa b01c               	bcs @sfx
    26                          @c:
    27  37ac c96100             	cmp #'a'			; (crunch made it upper case already, apart from DATA/INPUT text)
    28  37af 9003               	bcc @u
    29  37b1 e92000             	sbc #$20
    30                          @u:
    31  37b4 e634d002e636       	+INC32 a5
    32  37ba c08000             	cpy #D_NAME+32
    33  37bd b04c               	bcs @sn
    34  37bf e220               	+A8
    35  37c1 9738               	sta [a6],y
    36  37c3 c220               	+A16
    37  37c5 c8                 	iny
    38  37c6 80d5               	bra @l
    39                          @sfx:
    40  37c8 aa                 	tax				; the character after the name
    41  37c9 98                 	tya
    42  37ca 38                 	sec
    43  37cb e96000             	sbc #D_NAME
    44  37ce a05e009738         	+STD D_NAMELEN
    45  37d3 8a                 	txa
    46  37d4 a20300             	ldx #K_FLT
    47  37d7 c92400             	cmp #'$'
    48  37da d005               	bne @i
    49  37dc a20400             	ldx #K_STR
    50  37df 801f               	bra @t
    51                          @i:
    52  37e1 c92500             	cmp #'%'
    53  37e4 d005               	bne @lg
    54  37e6 a20100             	ldx #K_INT
    55  37e9 8015               	bra @t
    56                          @lg:
    57  37eb c92600             	cmp #'&'
    58  37ee d016               	bne @r
    59  37f0 a00100             	ldy #1
    60  37f3 b734               	lda [a5],y
    61  37f5 29ff00             	and #$00ff
    62  37f8 c94800             	cmp #'H'			; &H after a name starts a number, not a suffix
    63  37fb f009               	beq @r
    64  37fd a20200             	ldx #K_LONG
    65                          @t:
    66  3800 e634d002e636       	+INC32 a5
    67                          @r:
    68  3806 861c               	stx d7
    69  3808 641e               	stz d7+2
    70  380a 60                 	rts
    71                          @sn:
    72  380b a900004c591e       	+ERROR E_SN
    73                          
    74                          ; A = a character (high byte 0): carry clear if it's a letter. keeps A, X and Y
    75                          xp_alpha:
    76  3811 48                 	pha
    77  3812 29dfff             	and #$ffdf
    78  3815 38                 	sec
    79  3816 e94100             	sbc #'A'
    80  3819 c91a00             	cmp #26
    81  381c 68                 	pla
    82  381d 60                 	rts
    83                          
    84                          ; A = a character (high byte 0): carry clear if it's a digit. keeps A, X and Y
    85                          xp_digit:
    86  381e 48                 	pha
    87  381f 38                 	sec
    88  3820 e93000             	sbc #'0'
    89  3823 c90a00             	cmp #10
    90  3826 68                 	pla
    91  3827 60                 	rts
    92                          
    93                          ; xp_key = D7.b | D_NAMELEN.b << 8, t0 = A6+D_NAME-6 (so [t0],y lines up with [entry],y)
    94                          ; -> X = the name length
    95                          xp_mkkey:
    96  3828 a05e00b738         	+LDD D_NAMELEN
    97  382d aa                 	tax
    98  382e eb                 	xba
    99  382f 8580               	sta xp_key
   100  3831 a51c               	lda d7
   101  3833 29ff00             	and #$00ff
   102  3836 0580               	ora xp_key
   103  3838 8580               	sta xp_key
   104  383a 18a538695a008540...	+LEAD D_NAME-6, t0
   105  3849 60                 	rts
   106                          
   107                          ; the entry at A0: Z set if it's D7/D_NAME (xp_mkkey made the key)
   108                          xp_match:
   109  384a a00400             	ldy #4
   110  384d b720               	lda [a0],y
   111  384f c580               	cmp xp_key
   112  3851 d016               	bne @r
   113  3853 eb                 	xba
   114  3854 29ff00             	and #$00ff
   115  3857 aa                 	tax
   116  3858 a00600             	ldy #6
   117  385b e220               	+A8
   118                          @c:
   119  385d b720               	lda [a0],y
   120  385f d740               	cmp [t0],y
   121  3861 d004               	bne @x
   122  3863 c8                 	iny
   123  3864 ca                 	dex
   124  3865 d0f6               	bne @c
   125                          @x:
   126  3867 c220               	+A16
   127                          @r:
   128  3869 60                 	rts
   129                          
   130                          ; find the variable D_NAME of kind D7 (bit 7 = array) -> A0 entry, or 0 (Z set if 0).
   131                          ; keeps D7
   132                          findvar:
   133  386a 202838             	jsr xp_mkkey
   134  386d a01407b738c8c817...	+TSTD32 D_FNFRAME
   135  3876 f059               	beq @vars
   136  3878 a51c               	lda d7
   137  387a 29ff00             	and #$00ff
   138  387d c94000             	cmp #$40
   139  3880 b04f               	bcs @vars
   140  3882 a01407b7388528c8...	+LDD32 D_FNFRAME, a2
   141                          @fr:
   142  388f a00400             	ldy #FN_CNT
   143  3892 b728               	lda [a2],y
   144  3894 8582               	sta xp_cnt
   145  3896 18                 	clc
   146  3897 a528               	lda a2
   147  3899 691000             	adc #FN_ENT
   148  389c 8520               	sta a0
   149  389e a52a               	lda a2+2
   150  38a0 690000             	adc #0
   151  38a3 8522               	sta a0+2
   152                          @fl:
   153  38a5 a582               	lda xp_cnt
   154  38a7 f018               	beq @fn
   155  38a9 c682               	dec xp_cnt
   156  38ab 204a38             	jsr xp_match
   157  38ae f063               	beq @ok				; a parameter: A0 is laid out like a variable
   158  38b0 18a5206938008520...	+ADDI32 FN_ESIZE, a0
   159  38bf 80e4               	bra @fl
   160                          @fn:
   161  38c1 a00200             	ldy #FN_PREV+2			; the next call out
   162  38c4 b728               	lda [a2],y
   163  38c6 aa                 	tax
   164  38c7 a728               	lda [a2]
   165  38c9 8528               	sta a2
   166  38cb 862a               	stx a2+2
   167  38cd 052a               	ora a2+2
   168  38cf d0be               	bne @fr
   169                          @vars:
   170  38d1 a01400b7388520c8...	+LDD32 D_VARBOT, a0
   171  38de a00c00b7388528c8...	+LDD32 D_MEMTOP, a2
   172                          @l:
   173  38eb a522c52ad004a520...	+CMP32 a2, a0
   174  38f5 b018               	bcs @nf
   175  38f7 204a38             	jsr xp_match
   176  38fa f017               	beq @ok
   177  38fc 18                 	clc
   178  38fd a520               	lda a0
   179  38ff 6720               	adc [a0]
   180  3901 aa                 	tax
   181  3902 a00200             	ldy #2
   182  3905 a522               	lda a0+2
   183  3907 7720               	adc [a0],y
   184  3909 8522               	sta a0+2
   185  390b 8620               	stx a0
   186  390d 80dc               	bra @l
   187                          @nf:
   188  390f 64206422           	+CLR32 a0
   189                          @ok:
   190  3913 a5200522           	+TST32 a0
   191  3917 60                 	rts
   192                          
   193                          ; A0 = a variable entry -> A1 = its data (D0 = the name length rounded up to even)
   194                          vardata:
   195  3918 a00500             	ldy #5
   196  391b b720               	lda [a0],y
   197  391d 29ff00             	and #$00ff
   198  3920 1a                 	inc
   199  3921 29feff             	and #$fffe
   200  3924 8500               	sta d0
   201  3926 6402               	stz d0+2
   202  3928 18                 	clc
   203  3929 690600             	adc #6
   204  392c 6520               	adc a0				; (no carry out of the add above)
   205  392e 8524               	sta a1
   206  3930 a522               	lda a0+2
   207  3932 690000             	adc #0
   208  3935 8526               	sta a1+2
   209  3937 60                 	rts
   210                          
   211                          ; sizes of the kinds
   212                          ksize:
   213  3938 0004080a08         	!byte 0,4,8,10,8
   214                          
   215                          ; the scalar D_NAME of kind D7: find it or make it -> A1 data. keeps D7
   216                          scalar:
   217  393d 206a38             	jsr findvar
   218  3940 f003               	beq @new
   219  3942 4c1839             	jmp vardata
   220                          @new:
   221  3945 a51c               	lda d7
   222  3947 29ff00             	and #$00ff
   223  394a aa                 	tax
   224  394b bd3839             	lda ksize,x
   225  394e 29ff00             	and #$00ff
   226  3951 8518               	sta d6
   227  3953 641a               	stz d6+2
   228                          	; fall into newvar
   229                          
   230                          ; make a variable D_NAME of kind D7 with D6 bytes of data (even) -> A0 entry, A1 data
   231                          ; (zeroed). Only done when no temporary strings are in use. keeps D7
   232                          newvar:
   233  3955 a05e00b738         	+LDD D_NAMELEN
   234  395a 1a                 	inc
   235  395b 29feff             	and #$fffe
   236  395e 18                 	clc
   237  395f 690600             	adc #6
   238  3962 8500               	sta d0
   239  3964 6402               	stz d0+2
   240  3966 18a50065188500a5...	+ADD32 d6, d0			; entry size
   241  3973 20573a             	jsr @room
   242  3976 9037               	bcc @ok
   243  3978 a02400b738c8c817...	+TSTD32 D_GARBAGE
   244  3981 f026               	beq @om
   245  3983 d402d400           	+PUSH32 d0
   246  3987 d41ad418           	+PUSH32 d6
   247  398b d41ed41c           	+PUSH32 d7
   248  398f 20d480             	jsr gc
   249  3992 68851c68851e       	+POP32 d7
   250  3998 68851868851a       	+POP32 d6
   251  399e 688500688502       	+POP32 d0
   252  39a4 20573a             	jsr @room
   253  39a7 9006               	bcc @ok
   254                          @om:
   255  39a9 a901004c591e       	+ERROR E_OM
   256                          @ok:
   257                          	; the new entry goes below any temporary strings still in use (an FN body making a
   258                          	; variable while the caller is half way through an expression); its size then covers
   259                          	; them too, so the table can still be walked
   260  39af a02000b7388520c8...	+LDD32 D_TMPPTR, a0
   261  39bc 38a520e5008520a5...	+SUB32 d0, a0
   262  39c9 a01400b7388504c8...	+LDD32 D_VARBOT, d1
   263  39d6 38a504e5208504a5...	+SUB32 a0, d1
   264  39e3 a01400a5209738c8...	+STD32 a0, D_VARBOT
   265  39f0 a02000a5209738c8...	+STD32 a0, D_TMPPTR
   266  39fd a504               	lda d1
   267  39ff 8720               	sta [a0]
   268  3a01 a00200             	ldy #2
   269  3a04 a506               	lda d1+2
   270  3a06 9720               	sta [a0],y
   271  3a08 202838             	jsr xp_mkkey			; -> X = the name length
   272  3a0b a00400             	ldy #4
   273  3a0e a580               	lda xp_key
   274  3a10 9720               	sta [a0],y			; kind, name length
   275  3a12 a00600             	ldy #6
   276  3a15 e220               	+A8
   277                          @n:
   278  3a17 b740               	lda [t0],y
   279  3a19 9720               	sta [a0],y
   280  3a1b c8                 	iny
   281  3a1c ca                 	dex
   282  3a1d d0f8               	bne @n
   283  3a1f c220               	+A16
   284  3a21 201839             	jsr vardata
   285  3a24 a5248540a5268542   	+MOV32 a1, t0
   286  3a2c a5188544a51a8546   	+MOV32 d6, t1			; bytes to clear
   287  3a34 a00000             	ldy #0
   288                          @z:
   289  3a37 a90000             	lda #0
   290  3a3a a646               	ldx t1+2
   291  3a3c f00c               	beq @lo
   292                          @zk:					; 64K at a time
   293  3a3e 9740               	sta [t0],y
   294  3a40 c8                 	iny
   295  3a41 c8                 	iny
   296  3a42 d0fa               	bne @zk
   297  3a44 e642               	inc t0+2
   298  3a46 c646               	dec t1+2
   299  3a48 80ed               	bra @z
   300                          @lo:
   301  3a4a a644               	ldx t1
   302  3a4c f008               	beq @r
   303                          @zl:
   304  3a4e 9740               	sta [t0],y
   305  3a50 c8                 	iny
   306  3a51 c8                 	iny
   307  3a52 ca                 	dex
   308  3a53 ca                 	dex
   309  3a54 d0f8               	bne @zl
   310                          @r:
   311  3a56 60                 	rts
   312                          @room:					; carry set if D0 bytes don't fit below the variables
   313  3a57 a02000b7388504c8...	+LDD32 D_TMPPTR, d1
   314  3a64 a01c00             	ldy #D_STRTOP
   315  3a67 38                 	sec
   316  3a68 a504               	lda d1
   317  3a6a f738               	sbc [a6],y
   318  3a6c 8504               	sta d1
   319  3a6e c8                 	iny
   320  3a6f c8                 	iny
   321  3a70 a506               	lda d1+2
   322  3a72 f738               	sbc [a6],y
   323  3a74 8506               	sta d1+2
   324  3a76 38a504e900018504...	+SUBI32 256, d1
   325  3a85 900e               	bcc @no
   326  3a87 a506c502d004a504...	+CMP32 d0, d1
   327  3a91 9002               	bcc @no
   328  3a93 18                 	clc
   329  3a94 60                 	rts
   330                          @no:
   331  3a95 38                 	sec
   332  3a96 60                 	rts
   333                          
   334                          ; subscripts in parentheses at A5, for the array D_NAME of kind D7. The caller makes
   335                          ; SUBBLK bytes on the stack: the values go there (up to 8, longs, at S+1 for the caller).
   336                          ; D6 = how many. Keeps the name and D7 (expressions in the subscripts can use other
   337                          ; variables). Block: +0 the values, +32 name length, +34 kind, +36 name, +68 count
   338                          SUBBLK		= 72
   339                          subscripts:
   340  3a97 a05e00b738         	+LDD D_NAMELEN
   341  3a9c 8323               	sta 3+32,s
   342  3a9e a51c               	lda d7
   343  3aa0 8325               	sta 3+34,s
   344  3aa2 20453b             	jsr xp_blk
   345  3aa5 a02400             	ldy #36
   346                          @sv:
   347  3aa8 b744               	lda [t1],y
   348  3aaa 9740               	sta [t0],y
   349  3aac c8                 	iny
   350  3aad c8                 	iny
   351  3aae c04400             	cpy #68
   352  3ab1 d0f5               	bne @sv
   353  3ab3 a90000             	lda #0
   354  3ab6 8347               	sta 3+68,s
   355  3ab8 e634d002e636       	+INC32 a5			; the (
   356                          @l:
   357  3abe 20123e             	jsr eval
   358  3ac1 18a5386980008520...	+LEAD D_VA, a0
   359  3ad0 203377             	jsr toint
   360  3ad3 a5000502           	+TST32 d0
   361  3ad7 d00e               	bne @bs
   362  3ad9 a506               	lda d1+2
   363  3adb c90001             	cmp #$0100
   364  3ade b007               	bcs @bs
   365  3ae0 a347               	lda 3+68,s
   366  3ae2 c90800             	cmp #8
   367  3ae5 9006               	bcc @k
   368                          @bs:
   369  3ae7 a90a004c591e       	+ERROR E_BS
   370                          @k:
   371  3aed 20453b             	jsr xp_blk
   372  3af0 a347               	lda 3+68,s
   373  3af2 0a                 	asl
   374  3af3 0a                 	asl
   375  3af4 a8                 	tay
   376  3af5 a504               	lda d1
   377  3af7 9740               	sta [t0],y
   378  3af9 c8                 	iny
   379  3afa c8                 	iny
   380  3afb a506               	lda d1+2
   381  3afd 9740               	sta [t0],y
   382  3aff a347               	lda 3+68,s
   383  3b01 1a                 	inc
   384  3b02 8347               	sta 3+68,s
   385  3b04 20ea0f             	jsr peek
   386  3b07 e634d002e636       	+INC32 a5
   387  3b0d a500               	lda d0
   388  3b0f 29ff00             	and #$00ff
   389  3b12 c92c00             	cmp #','
   390  3b15 f0a7               	beq @l
   391  3b17 c92900             	cmp #')'
   392  3b1a d023               	bne @sn
   393  3b1c a323               	lda 3+32,s
   394  3b1e a05e009738         	+STD D_NAMELEN
   395  3b23 a325               	lda 3+34,s
   396  3b25 851c               	sta d7
   397  3b27 20453b             	jsr xp_blk
   398  3b2a a02400             	ldy #36
   399                          @rs:
   400  3b2d b740               	lda [t0],y
   401  3b2f 9744               	sta [t1],y
   402  3b31 c8                 	iny
   403  3b32 c8                 	iny
   404  3b33 c04400             	cpy #68
   405  3b36 d0f5               	bne @rs
   406  3b38 a347               	lda 3+68,s
   407  3b3a 8518               	sta d6
   408  3b3c 641a               	stz d6+2
   409  3b3e 60                 	rts
   410                          @sn:
   411  3b3f a900004c591e       	+ERROR E_SN
   412                          
   413                          ; (called by subscripts only) t0 = subscripts' block on the stack, t1 = A6+D_NAME-36
   414                          xp_blk:
   415  3b45 3b                 	tsc
   416  3b46 18                 	clc
   417  3b47 690500             	adc #5
   418  3b4a 8540               	sta t0
   419  3b4c 6442               	stz t0+2
   420  3b4e 18a538693c008544...	+LEAD D_NAME-36, t1
   421  3b5d 60                 	rts
   422                          
   423                          ; D0 = D0 * D1 (the low 32 bits). keeps the other registers
   424                          xp_mullo:
   425  3b5e a5008560a5028562   	+MOV32 d0, rt_x
   426  3b66 a5048564a5068566   	+MOV32 d1, rt_y
   427  3b6e 20f600             	jsr rt_mulu32
   428  3b71 a5688500a56a8502   	+MOV32 rt_r, d0
   429  3b79 60                 	rts
   430                          
   431                          ; an assignment target at A5 (variable or array element) -> A1 data, D7 kind
   432                          target:
   433  3b7a 208d37             	jsr getname
   434  3b7d a734               	lda [a5]
   435  3b7f 29ff00             	and #$00ff
   436  3b82 c92800             	cmp #'('
   437  3b85 f003               	beq @a
   438  3b87 4c3d39             	jmp scalar
   439                          @a:
   440  3b8a a90100             	lda #1				; make the array if it isn't there
   441  3b8d 8514               	sta d5
   442  3b8f 6416               	stz d5+2
   443                          	; fall into arrayref
   444                          
   445                          ; an array element: D_NAME, kind D7, A5 at the (. The array has to have been made with
   446                          ; DIM (D5 isn't used any more)
   447                          ; -> A1 element, D7 kind
   448                          arrayref:
   449  3b91 a514               	lda d5
   450  3b93 48                 	pha
   451  3b94 3b                 	tsc
   452  3b95 38                 	sec
   453  3b96 e94800             	sbc #SUBBLK
   454  3b99 1b                 	tcs
   455  3b9a 20973a             	jsr subscripts
   456  3b9d a349               	lda SUBBLK+1,s
   457  3b9f 8514               	sta d5
   458  3ba1 a51c               	lda d7
   459  3ba3 098000             	ora #$80
   460  3ba6 851c               	sta d7
   461  3ba8 206a38             	jsr findvar
   462  3bab d006               	bne @have
   463  3bad a91a004c591e       	+ERROR E_AN			; no DIM for it
   464                          @have:
   465  3bb3 201839             	jsr vardata			; A1 = ndims.w, counts
   466  3bb6 a724               	lda [a1]
   467  3bb8 c518               	cmp d6
   468  3bba f006               	beq @nd
   469                          @bs:
   470  3bbc a90a004c591e       	+ERROR E_BS
   471                          @nd:
   472  3bc2 18a5246902008524...	+ADDI32 2, a1
   473                          	; offset = ((i0 * c1 + i1) * c2 + i2) ...
   474  3bd1 64006402           	+CLR32 d0
   475  3bd5 3b                 	tsc
   476  3bd6 1a                 	inc
   477  3bd7 8548               	sta t2				; the indexes
   478  3bd9 644a               	stz t2+2
   479  3bdb 644c               	stz t3
   480                          @o:
   481  3bdd a724               	lda [a1]			; count
   482  3bdf 8504               	sta d1
   483  3be1 a00200             	ldy #2
   484  3be4 b724               	lda [a1],y
   485  3be6 8506               	sta d1+2
   486  3be8 18a5246904008524...	+ADDI32 4, a1
   487  3bf7 a44c               	ldy t3				; index
   488  3bf9 b748               	lda [t2],y
   489  3bfb 8508               	sta d2
   490  3bfd c8                 	iny
   491  3bfe c8                 	iny
   492  3bff b748               	lda [t2],y
   493  3c01 850a               	sta d2+2
   494  3c03 a50ac506d004a508...	+CMP32 d1, d2
   495  3c0d b0ad               	bcs @bs
   496  3c0f 205e3b             	jsr xp_mullo
   497  3c12 18a50065088500a5...	+ADD32 d2, d0
   498  3c1f a54c               	lda t3
   499  3c21 18                 	clc
   500  3c22 690400             	adc #4
   501  3c25 854c               	sta t3
   502  3c27 4a                 	lsr
   503  3c28 4a                 	lsr
   504  3c29 c518               	cmp d6
   505  3c2b d0b0               	bne @o
   506  3c2d a51c               	lda d7
   507  3c2f 297f00             	and #$007f
   508  3c32 851c               	sta d7
   509  3c34 aa                 	tax
   510  3c35 bd3839             	lda ksize,x
   511  3c38 29ff00             	and #$00ff
   512  3c3b 8504               	sta d1
   513  3c3d 6406               	stz d1+2
   514  3c3f 205e3b             	jsr xp_mullo
   515  3c42 18a52465008524a5...	+ADD32 d0, a1
   516  3c4f 3b                 	tsc
   517  3c50 18                 	clc
   518  3c51 694a00             	adc #SUBBLK+2
   519  3c54 1b                 	tcs
   520  3c55 60                 	rts
   521                          
   522                          ; make array D_NAME of kind D7 (bit 7 set or not) with D6 dimensions, counts at A2
   523                          makearray:
   524  3c56 a51c               	lda d7
   525  3c58 098000             	ora #$80
   526  3c5b 851c               	sta d7
   527  3c5d a90100             	lda #1				; elements
   528  3c60 8510               	sta d4
   529  3c62 6412               	stz d4+2
   530  3c64 644c               	stz t3
   531                          @t:
   532  3c66 a44c               	ldy t3
   533  3c68 b728               	lda [a2],y
   534  3c6a 8564               	sta rt_y
   535  3c6c c8                 	iny
   536  3c6d c8                 	iny
   537  3c6e b728               	lda [a2],y
   538  3c70 8566               	sta rt_y+2
   539  3c72 0564               	ora rt_y
   540  3c74 f018               	beq @fc
   541  3c76 a5108560a5128562   	+MOV32 d4, rt_x
   542  3c7e 20f600             	jsr rt_mulu32
   543  3c81 a56c               	lda rt_r+4
   544  3c83 056e               	ora rt_r+6
   545  3c85 d007               	bne @fc
   546  3c87 a56a               	lda rt_r+2
   547  3c89 c90001             	cmp #$0100
   548  3c8c 9006               	bcc @k
   549                          @fc:
   550  3c8e a906004c591e       	+ERROR E_FC
   551                          @k:
   552  3c94 a5688510a56a8512   	+MOV32 rt_r, d4
   553  3c9c a54c               	lda t3
   554  3c9e 18                 	clc
   555  3c9f 690400             	adc #4
   556  3ca2 854c               	sta t3
   557  3ca4 4a                 	lsr
   558  3ca5 4a                 	lsr
   559  3ca6 c518               	cmp d6
   560  3ca8 d0bc               	bne @t
   561  3caa a51c               	lda d7
   562  3cac 297f00             	and #$007f
   563  3caf aa                 	tax
   564  3cb0 bd3839             	lda ksize,x
   565  3cb3 29ff00             	and #$00ff
   566  3cb6 8504               	sta d1
   567  3cb8 6406               	stz d1+2
   568  3cba a5108500a5128502   	+MOV32 d4, d0
   569  3cc2 205e3b             	jsr xp_mullo			; bytes of elements
   570  3cc5 d41ad418           	+PUSH32 d6
   571  3cc9 d42ad428           	+PUSH32 a2
   572  3ccd a518               	lda d6
   573  3ccf 0a                 	asl
   574  3cd0 0a                 	asl
   575  3cd1 1a                 	inc
   576  3cd2 1a                 	inc
   577  3cd3 18                 	clc
   578  3cd4 6500               	adc d0
   579  3cd6 8518               	sta d6				; data size
   580  3cd8 a502               	lda d0+2
   581  3cda 690000             	adc #0
   582  3cdd 851a               	sta d6+2
   583  3cdf 205539             	jsr newvar
   584  3ce2 68852868852a       	+POP32 a2
   585  3ce8 68851868851a       	+POP32 d6
   586  3cee a518               	lda d6
   587  3cf0 8724               	sta [a1]
   588  3cf2 18a5246902008524...	+ADDI32 2, a1
   589  3d01 a518               	lda d6
   590  3d03 0a                 	asl
   591  3d04 0a                 	asl
   592  3d05 854c               	sta t3
   593  3d07 a00000             	ldy #0
   594                          @c:
   595  3d0a b728               	lda [a2],y
   596  3d0c 9724               	sta [a1],y
   597  3d0e c8                 	iny
   598  3d0f c8                 	iny
   599  3d10 c44c               	cpy t3
   600  3d12 d0f6               	bne @c
   601  3d14 60                 	rts
   602                          
   603                          ; store VA in the variable at A1 of kind D7
   604                          assign:
   605  3d15 a51c               	lda d7
   606  3d17 c90400             	cmp #K_STR
   607  3d1a f079               	beq @str
   608  3d1c a08000b738         	+LDD D_VA
   609  3d21 c90300             	cmp #T_STR
   610  3d24 f07c               	beq @tm
   611  3d26 18a5386980008520...	+LEAD D_VA, a0
   612  3d35 a51c               	lda d7
   613  3d37 c90300             	cmp #K_FLT
   614  3d3a f03a               	beq @flt
   615  3d3c d426d424           	+PUSH32 a1
   616  3d40 d41ed41c           	+PUSH32 d7
   617  3d44 203377             	jsr toint
   618  3d47 68851c68851e       	+POP32 d7
   619  3d4d 688524688526       	+POP32 a1
   620  3d53 a00000             	ldy #0
   621  3d56 a51c               	lda d7
   622  3d58 c90100             	cmp #K_INT
   623  3d5b f00e               	beq @i32
   624  3d5d a500               	lda d0
   625  3d5f 8724               	sta [a1]
   626  3d61 a00200             	ldy #2
   627  3d64 a502               	lda d0+2
   628  3d66 9724               	sta [a1],y
   629  3d68 a00400             	ldy #4
   630                          @i32:
   631  3d6b a504               	lda d1
   632  3d6d 9724               	sta [a1],y
   633  3d6f c8                 	iny
   634  3d70 c8                 	iny
   635  3d71 a506               	lda d1+2
   636  3d73 9724               	sta [a1],y
   637  3d75 60                 	rts
   638                          @flt:
   639  3d76 d426d424           	+PUSH32 a1
   640  3d7a 208b77             	jsr toflt
   641  3d7d 68852c68852e       	+POP32 a3
   642  3d83 18a5386984008520...	+LEAD D_VA+4, a0
   643  3d92 4c6376             	jmp fcopy
   644                          @str:
   645  3d95 a08000b738         	+LDD D_VA
   646  3d9a c90300             	cmp #T_STR
   647  3d9d d003               	bne @tm
   648  3d9f 4c327f             	jmp strassign
   649                          @tm:
   650  3da2 a903004c591e       	+ERROR E_TM
   651                          
   652                          ; load the variable at A1 of kind D7 into VA
   653                          loadvar:
   654  3da8 18a5386980008520...	+LEAD D_VA, a0
   655  3db7 a51c               	lda d7
   656  3db9 c90100             	cmp #K_INT
   657  3dbc f039               	beq @i32
   658  3dbe a20800             	ldx #8
   659  3dc1 a00100             	ldy #T_INT
   660  3dc4 c90400             	cmp #K_STR
   661  3dc7 d003               	bne @nf
   662  3dc9 a00300             	ldy #T_STR
   663                          @nf:
   664  3dcc c90300             	cmp #K_FLT
   665  3dcf d006               	bne @cp
   666  3dd1 a00200             	ldy #T_FLT
   667  3dd4 a20a00             	ldx #10
   668                          @cp:
   669  3dd7 98                 	tya
   670  3dd8 8720               	sta [a0]			; the type
   671  3dda 18a5386984008540...	+LEAD D_VA+4, t0
   672  3de9 a00000             	ldy #0
   673                          @l:
   674  3dec b724               	lda [a1],y
   675  3dee 9740               	sta [t0],y
   676  3df0 c8                 	iny
   677  3df1 c8                 	iny
   678  3df2 ca                 	dex
   679  3df3 ca                 	dex
   680  3df4 d0f6               	bne @l
   681  3df6 60                 	rts
   682                          @i32:
   683  3df7 a724               	lda [a1]
   684  3df9 8504               	sta d1
   685  3dfb a00200             	ldy #2
   686  3dfe b724               	lda [a1],y
   687  3e00 8506               	sta d1+2
   688  3e02 a20000             	ldx #0
   689  3e05 c90080             	cmp #$8000
   690  3e08 9001               	bcc @p
   691  3e0a ca                 	dex
   692                          @p:
   693  3e0b 8600               	stx d0
   694  3e0d 8602               	stx d0+2
   695  3e0f 4c0083             	jmp setint
   696                          
   697                          ; ---------------------------------------------------------------- expressions
   698                          
   699                          ; evaluate the expression at A5 into VA
   700                          eval:
   701  3e12 3b                 	tsc
   702  3e13 c90020             	cmp #STKLIMIT
   703  3e16 b006               	bcs ex_xor
   704  3e18 a90e004c591e       	+ERROR E_ST
   705                          
   706                          ex_xor:
   707  3e1e a20000             	ldx #xp_dxor-xp_d
   708  3e21 8021               	bra xp_level
   709                          ex_or:
   710  3e23 a20800             	ldx #xp_dor-xp_d
   711  3e26 801c               	bra xp_level
   712                          ex_and:
   713  3e28 a21000             	ldx #xp_dand-xp_d
   714  3e2b 8017               	bra xp_level
   715                          ex_add:
   716  3e2d a21800             	ldx #xp_dadd-xp_d
   717  3e30 8012               	bra xp_level
   718                          ex_mod:
   719  3e32 a22000             	ldx #xp_dmod-xp_d
   720  3e35 800d               	bra xp_level
   721                          ex_idiv:
   722  3e37 a22800             	ldx #xp_didiv-xp_d
   723  3e3a 8008               	bra xp_level
   724                          ex_mul:
   725  3e3c a23000             	ldx #xp_dmul-xp_d
   726  3e3f 8003               	bra xp_level
   727                          ex_pow:
   728  3e41 a23800             	ldx #xp_dpow-xp_d
   729                          	; fall into xp_level
   730                          
   731                          ; a level of binary operators: X = its descriptor in xp_d. left operand, then while one of
   732                          ; the level's operators follows: push VA, the right operand, VA = VB op VA
   733                          xp_level:
   734  3e44 da                 	phx
   735  3e45 fca73e             	jsr (xp_d,x)
   736                          @l:
   737  3e48 20ea0f             	jsr peek
   738  3e4b a301               	lda 1,s
   739  3e4d aa                 	tax
   740  3e4e a500               	lda d0
   741  3e50 29ff00             	and #$00ff
   742  3e53 8540               	sta t0
   743  3e55 bdab3e             	lda xp_d+4,x
   744  3e58 29ff00             	and #$00ff
   745  3e5b c540               	cmp t0
   746  3e5d f00f               	beq @o1
   747  3e5f bdad3e             	lda xp_d+6,x
   748  3e62 29ff00             	and #$00ff
   749  3e65 c540               	cmp t0
   750  3e67 d03c               	bne @r
   751  3e69 bdae3e             	lda xp_d+7,x
   752  3e6c 8003               	bra @o
   753                          @o1:
   754  3e6e bdac3e             	lda xp_d+5,x
   755                          @o:
   756  3e71 29ff00             	and #$00ff
   757  3e74 48                 	pha				; the operator
   758  3e75 e634d002e636       	+INC32 a5
   759  3e7b a08e00b738488888...	+PUSHVA
   760  3e88 a313               	lda 16+2+1,s			; the level (under VA and the operator)
   761  3e8a aa                 	tax
   762  3e8b fca93e             	jsr (xp_d+2,x)
   763  3e8e a09000689738c8c8...	+POPVB
   764  3e9b 68                 	pla
   765  3e9c 8500               	sta d0
   766  3e9e 6402               	stz d0+2
   767  3ea0 200242             	jsr binop
   768  3ea3 80a3               	bra @l
   769                          @r:
   770  3ea5 fa                 	plx
   771  3ea6 60                 	rts
   772                          
   773                          ; the levels: left operand, right operand, then two operator characters with their
   774                          ; OP_ codes (the same one twice when the level has one operator)
   775                          xp_d:
   776                          xp_dxor:
   777  3ea7 233e233e           	!word ex_or, ex_or
   778  3eab c60ac60a           	!byte TK_XOR, OP_XOR, TK_XOR, OP_XOR
   779                          xp_dor:
   780  3eaf 283e283e           	!word ex_and, ex_and
   781  3eb3 c509c509           	!byte TK_OR, OP_OR, TK_OR, OP_OR
   782                          xp_dand:
   783  3eb7 e73ee73e           	!word ex_not, ex_not
   784  3ebb c408c408           	!byte TK_AND, OP_AND, TK_AND, OP_AND
   785                          xp_dadd:
   786  3ebf 323e323e           	!word ex_mod, ex_mod
   787  3ec3 2b012d02           	!byte '+', OP_ADD, '-', OP_SUB
   788                          xp_dmod:
   789  3ec7 373e373e           	!word ex_idiv, ex_idiv
   790  3ecb c806c806           	!byte TK_MOD, OP_MOD, TK_MOD, OP_MOD
   791                          xp_didiv:
   792  3ecf 3c3e3c3e           	!word ex_mul, ex_mul
   793  3ed3 5c055c05           	!byte 92, OP_IDIV, 92, OP_IDIV	; backslash
   794                          xp_dmul:
   795  3ed7 a13fa13f           	!word ex_neg, ex_neg
   796  3edb 2a032f04           	!byte '*', OP_MUL, '/', OP_DIV
   797                          xp_dpow:
   798  3edf 2940a63f           	!word primary, powarg		; the right side of ^ can have a sign (2^-1)
   799  3ee3 5e075e07           	!byte '^', OP_POW, '^', OP_POW
   800                          
   801                          ex_not:
   802  3ee7 20ea0f             	jsr peek
   803  3eea a500               	lda d0
   804  3eec 29ff00             	and #$00ff
   805  3eef c9c700             	cmp #TK_NOT
   806  3ef2 d03a               	bne ex_rel
   807  3ef4 e634d002e636       	+INC32 a5
   808  3efa 20e73e             	jsr ex_not
   809  3efd 18a5386980008520...	+LEAD D_VA, a0
   810  3f0c 203377             	jsr toint
   811  3f0f a50049ffff8500a5...	+NOT32 d0
   812  3f1d a50449ffff8504a5...	+NOT32 d1
   813  3f2b 4c0083             	jmp setint
   814                          
   815                          ex_rel:
   816  3f2e 202d3e             	jsr ex_add
   817                          @l:
   818  3f31 20ea0f             	jsr peek
   819  3f34 a20000             	ldx #0				; mask
   820  3f37 a500               	lda d0
   821                          @o:
   822  3f39 29ff00             	and #$00ff
   823  3f3c c93d00             	cmp #'='
   824  3f3f d006               	bne @lt
   825  3f41 8a                 	txa
   826  3f42 090100             	ora #1
   827  3f45 8014               	bra @n
   828                          @lt:
   829  3f47 c93c00             	cmp #'<'
   830  3f4a d006               	bne @gt
   831  3f4c 8a                 	txa
   832  3f4d 090200             	ora #2
   833  3f50 8009               	bra @n
   834                          @gt:
   835  3f52 c93e00             	cmp #'>'
   836  3f55 d00f               	bne @e
   837  3f57 8a                 	txa
   838  3f58 090400             	ora #4
   839                          @n:
   840  3f5b aa                 	tax
   841  3f5c e634d002e636       	+INC32 a5
   842  3f62 a734               	lda [a5]
   843  3f64 80d3               	bra @o
   844                          @e:
   845  3f66 8a                 	txa
   846  3f67 f031               	beq @r
   847  3f69 c90700             	cmp #7				; <=> isn't an operator
   848  3f6c f02d               	beq @sn
   849  3f6e 48                 	pha
   850  3f6f a08e00b738488888...	+PUSHVA
   851  3f7c 202d3e             	jsr ex_add
   852  3f7f a09000689738c8c8...	+POPVB
   853  3f8c 68                 	pla
   854  3f8d 18                 	clc
   855  3f8e 691000             	adc #OP_REL
   856  3f91 8500               	sta d0
   857  3f93 6402               	stz d0+2
   858  3f95 200242             	jsr binop
   859  3f98 8097               	bra @l
   860                          @r:
   861  3f9a 60                 	rts
   862                          @sn:
   863  3f9b a900004c591e       	+ERROR E_SN
   864                          
   865                          ; unary minus binds less tightly than ^ (-2^2 is -4)
   866                          ex_neg:
   867  3fa1 a2413e             	ldx #ex_pow
   868  3fa4 8003               	bra xp_sign
   869                          powarg:					; the right side of ^ can have a sign (2^-1)
   870  3fa6 a22940             	ldx #primary
   871                          	; fall into xp_sign
   872                          
   873                          ; signs, then the operand: X = the routine for the operand without a sign
   874                          xp_sign:
   875  3fa9 ca                 	dex
   876  3faa da                 	phx				; rts goes to it
   877                          @l:
   878  3fab 20ea0f             	jsr peek
   879  3fae a500               	lda d0
   880  3fb0 29ff00             	and #$00ff
   881  3fb3 c92b00             	cmp #'+'
   882  3fb6 d008               	bne @m
   883  3fb8 e634d002e636       	+INC32 a5
   884  3fbe 80eb               	bra @l
   885                          @m:
   886  3fc0 c92d00             	cmp #'-'
   887  3fc3 f001               	beq @n
   888  3fc5 60                 	rts				; to the routine
   889                          @n:
   890  3fc6 e634d002e636       	+INC32 a5
   891  3fcc a301               	lda 1,s
   892  3fce aa                 	tax
   893  3fcf e8                 	inx
   894  3fd0 20a93f             	jsr xp_sign
   895  3fd3 68                 	pla
   896                          	; fall into negva
   897                          
   898                          ; VA = -VA
   899                          negva:
   900  3fd4 a08000b738         	+LDD D_VA
   901  3fd9 c90100             	cmp #T_INT
   902  3fdc d032               	bne @f
   903  3fde 18a5386980008520...	+LEAD D_VA, a0
   904  3fed 203377             	jsr toint
   905  3ff0 38                 	sec
   906  3ff1 a90000             	lda #0
   907  3ff4 e504               	sbc d1
   908  3ff6 8504               	sta d1
   909  3ff8 a90000             	lda #0
   910  3ffb e506               	sbc d1+2
   911  3ffd 8506               	sta d1+2
   912  3fff a90000             	lda #0
   913  4002 e500               	sbc d0
   914  4004 8500               	sta d0
   915  4006 a90000             	lda #0
   916  4009 e502               	sbc d0+2
   917  400b 8502               	sta d0+2
   918  400d 4c0083             	jmp setint
   919                          @f:
   920  4010 c90200             	cmp #T_FLT
   921  4013 d00e               	bne @tm
   922  4015 a08d00             	ldy #D_VA+13			; the sign is the top bit of the last byte
   923  4018 e220               	+A8
   924  401a b738               	lda [a6],y
   925  401c 4980               	eor #$80
   926  401e 9738               	sta [a6],y
   927  4020 c220               	+A16
   928  4022 60                 	rts
   929                          @tm:
   930  4023 a903004c591e       	+ERROR E_TM
   931                          
   932                          primary:
   933  4029 3b                 	tsc
   934  402a c90020             	cmp #STKLIMIT
   935  402d 9029               	bcc @st
   936  402f 20ea0f             	jsr peek
   937  4032 a500               	lda d0
   938  4034 29ff00             	and #$00ff
   939  4037 201e38             	jsr xp_digit
   940  403a 9028               	bcc @num
   941  403c c92e00             	cmp #'.'
   942  403f f023               	beq @num
   943  4041 c92600             	cmp #'&'
   944  4044 f01e               	beq @num
   945  4046 c92200             	cmp #34
   946  4049 f031               	beq @str
   947  404b c92800             	cmp #'('
   948  404e f067               	beq @par
   949  4050 201138             	jsr xp_alpha
   950  4053 9073               	bcc @var
   951  4055 4cfc40             	jmp xp_ptok
   952                          @st:
   953  4058 a90e004c591e       	+ERROR E_ST
   954                          @sn:
   955  405e a900004c591e       	+ERROR E_SN
   956                          @num:
   957  4064 a5348520a5368522   	+MOV32 a5, a0
   958  406c 20367b             	jsr parsenum
   959  406f a500               	lda d0
   960  4071 30eb               	bmi @sn				; D0 = -1: not a number
   961  4073 a5208534a5228536   	+MOV32 a0, a5
   962  407b 60                 	rts
   963                          @str:
   964  407c e634d002e636       	+INC32 a5
   965  4082 a5348500a5368502   	+MOV32 a5, d0			; the pointer
   966  408a a00000             	ldy #0
   967                          @sl:
   968  408d b734               	lda [a5],y
   969  408f 29ff00             	and #$00ff
   970  4092 f00c               	beq @se
   971  4094 c8                 	iny
   972  4095 c92200             	cmp #34
   973  4098 d0f3               	bne @sl
   974  409a 88                 	dey				; the closing quote isn't part of it
   975  409b 8404               	sty d1
   976  409d c8                 	iny
   977  409e 8002               	bra @sz
   978                          @se:
   979  40a0 8404               	sty d1
   980                          @sz:
   981  40a2 6406               	stz d1+2
   982  40a4 98                 	tya
   983  40a5 18                 	clc
   984  40a6 6534               	adc a5
   985  40a8 8534               	sta a5
   986  40aa a536               	lda a5+2
   987  40ac 690000             	adc #0
   988  40af 8536               	sta a5+2
   989  40b1 a90300             	lda #T_STR
   990  40b4 4c7d41             	jmp xp_setv
   991                          @par:
   992  40b7 e634d002e636       	+INC32 a5
   993  40bd 20123e             	jsr eval
   994  40c0 a92900             	lda #')'
   995  40c3 8500               	sta d0
   996  40c5 4cfb0f             	jmp expect
   997                          @var:
   998  40c8 208d37             	jsr getname
   999  40cb a734               	lda [a5]
  1000  40cd 29ff00             	and #$00ff
  1001  40d0 c92800             	cmp #'('
  1002  40d3 d00a               	bne @scalar
  1003  40d5 6414               	stz d5
  1004  40d7 6416               	stz d5+2
  1005  40d9 20913b             	jsr arrayref
  1006  40dc 4ca83d             	jmp loadvar
  1007                          @scalar:
  1008  40df 206a38             	jsr findvar
  1009  40e2 f006               	beq @zero
  1010  40e4 201839             	jsr vardata
  1011  40e7 4ca83d             	jmp loadvar
  1012                          @zero:
  1013  40ea 18a53869b0008524...	+LEAD D_VZERO, a1		; a variable that doesn't exist yet reads as 0 or ""
  1014  40f9 4ca83d             	jmp loadvar
  1015                          
  1016                          ; primary: a token (a function, CALL, LOMEM, HIMEM, FN, a two byte token)
  1017                          xp_ptok:
  1018  40fc c9cd00             	cmp #TK_FIRSTFN
  1019  40ff 9013               	bcc @kw
  1020  4101 c9f900             	cmp #TK_LASTFN+1
  1021  4104 b03a               	bcs @ext
  1022  4106 e634d002e636       	+INC32 a5
  1023  410c e9cc00             	sbc #TK_FIRSTFN-1		; carry is clear
  1024  410f 0a                 	asl
  1025  4110 aa                 	tax
  1026  4111 7caa41             	jmp (fntab,x)
  1027                          @kw:
  1028  4114 e634d002e636       	+INC32 a5
  1029  411a c9a400             	cmp #TK_CALL
  1030  411d d003               	bne @k1
  1031  411f 4c308b             	jmp fn_call
  1032                          @k1:
  1033  4122 c9ad00             	cmp #TK_LOMEM
  1034  4125 d003               	bne @k2
  1035  4127 4c108b             	jmp fn_lomem
  1036                          @k2:
  1037  412a c9ae00             	cmp #TK_HIMEM
  1038  412d d003               	bne @k3
  1039  412f 4c1b8b             	jmp fn_himem
  1040                          @k3:
  1041  4132 c9cc00             	cmp #TK_FN
  1042  4135 d003               	bne @sn
  1043  4137 4c1555             	jmp fn_user
  1044                          @sn:
  1045  413a a900004c591e       	+ERROR E_SN
  1046                          ; a two byte token in an expression
  1047                          @ext:
  1048  4140 c9ff00             	cmp #TK_EXT
  1049  4143 d0f5               	bne @sn
  1050  4145 e634d002e636       	+INC32 a5
  1051  414b a734               	lda [a5]
  1052  414d 29ff00             	and #$00ff
  1053  4150 e634d002e636       	+INC32 a5
  1054  4156 c91300             	cmp #TX_TEXTWIDTH
  1055  4159 d003               	bne @x0
  1056  415b 4c0376             	jmp fn_textwidth
  1057                          @x0:
  1058  415e c93200             	cmp #TX_SHAPESIZE		; the sprites: b816sx.a
  1059  4161 9008               	bcc @x1
  1060  4163 c94600             	cmp #TX_TILEAT+1
  1061  4166 b0d2               	bcs @sn
  1062  4168 4c9ba9             	jmp sx_fn
  1063                          @x1:
  1064  416b c90200             	cmp #TX_FIRSTFN
  1065  416e 90ca               	bcc @sn
  1066  4170 c90c00             	cmp #TX_LASTFN+1
  1067  4173 b0c5               	bcs @sn
  1068  4175 e90100             	sbc #TX_FIRSTFN-1		; carry is clear
  1069  4178 0a                 	asl
  1070  4179 aa                 	tax
  1071  417a 7c9641             	jmp (fntab2,x)
  1072                          
  1073                          
  1074                          ; VA = type A, data D0:D1 (8 bytes)
  1075                          xp_setv:
  1076  417d a08000             	ldy #D_VA
  1077  4180 9738               	sta [a6],y
  1078  4182 a20000             	ldx #0
  1079  4185 a08400             	ldy #D_VA+4
  1080                          @l:
  1081  4188 b500               	lda d0,x
  1082  418a 9738               	sta [a6],y
  1083  418c c8                 	iny
  1084  418d c8                 	iny
  1085  418e e8                 	inx
  1086  418f e8                 	inx
  1087  4190 e00800             	cpx #8
  1088  4193 d0f3               	bne @l
  1089  4195 60                 	rts
  1090                          
  1091                          fntab2:
  1092  4196 0189738881888888...	!word fn_time,fn_tyear,fn_tmonth,fn_tdom,fn_tdow,fn_thour,fn_tminute,fn_tsecond
  1093  41a6 7a88ab88           	!word fn_tms,fn_tepoch
  1094                          
  1095                          fntab:
  1096  41aa 10845584a884b284...	!word fn_sgn,fn_int,fn_fix,fn_abs,fn_sqr,fn_rnd,fn_log,fn_log
  1097  41ba f584008508851085...	!word fn_log10,fn_exp,fn_sin,fn_cos,fn_tan,fn_atn,fn_asn,fn_acs
  1098  41ca 3285ee89d18ae98a...	!word fn_pi,fn_root,fn_peek,fn_fre,fn_len,fn_asc,fn_val,fn_chr
  1099  41da 1a8cb68cc58cf18c...	!word fn_str,fn_left,fn_right,fn_mid,fn_hex,fn_dec,fn_instr
  1100  41e8 e08f509062906790...	!word fn_string,fn_space,fn_ucase,fn_lcase,fn_inkey,fn_pos,fn_cint,fn_err,fn_erl,fn_rndbyte,fn_irnd
  1101  41fe 91993b9a           	!word fn_eof,fn_lof
  1102                          
  1103                          ; ---------------------------------------------------------------- operators
  1104                          
  1105                          ; VA = VB op VA, D0 = the operator (D7 = it too, as on the 68000). The operator stays on
  1106                          ; the stack (3,s in xp_bop) so no callee has to keep D7
  1107                          binop:
  1108  4202 a500               	lda d0
  1109  4204 851c               	sta d7
  1110  4206 641e               	stz d7+2
  1111  4208 48                 	pha
  1112  4209 200e42             	jsr xp_bop
  1113  420c 68                 	pla
  1114  420d 60                 	rts
  1115                          
  1116                          xp_bop:
  1117  420e a08000b738         	+LDD D_VA
  1118  4213 aa                 	tax
  1119  4214 a09000b738         	+LDD D_VB
  1120  4219 c90300             	cmp #T_STR
  1121  421c d003               	bne @ns
  1122  421e 4c5843             	jmp @str
  1123                          @ns:
  1124  4221 e00300             	cpx #T_STR
  1125  4224 d003               	bne @nt
  1126  4226 4c7843             	jmp @tm
  1127                          @nt:
  1128  4229 8544               	sta t1				; VB's type
  1129  422b 8640               	stx t0				; VA's
  1130  422d a303               	lda 3,s
  1131  422f c91000             	cmp #OP_REL
  1132  4232 b00e               	bcs @mixed
  1133  4234 aa                 	tax
  1134  4235 bd9143             	lda xp_cls-1,x
  1135  4238 29ff00             	and #$00ff
  1136  423b f005               	beq @mixed
  1137  423d 4a                 	lsr
  1138  423e b06d               	bcs @float
  1139  4240 800e               	bra @int
  1140                          @mixed:
  1141  4242 a540               	lda t0				; + - * and comparisons: integers if both are
  1142  4244 c90100             	cmp #T_INT
  1143  4247 d064               	bne @float
  1144  4249 a544               	lda t1
  1145  424b c90100             	cmp #T_INT
  1146  424e d05d               	bne @float
  1147                          @int:
  1148  4250 18a5386990008520...	+LEAD D_VB, a0
  1149  425f 203377             	jsr toint
  1150  4262 d402d400           	+PUSH32 d0
  1151  4266 d406d404           	+PUSH32 d1
  1152  426a 18a5386980008520...	+LEAD D_VA, a0
  1153  4279 203377             	jsr toint
  1154  427c a5008508a502850a   	+MOV32 d0, d2
  1155  4284 a504850ca506850e   	+MOV32 d1, d3
  1156  428c 688504688506       	+POP32 d1
  1157  4292 688500688502       	+POP32 d0
  1158                          	; D0:D1 = left, D2:D3 = right
  1159  4298 a303               	lda 3,s
  1160  429a c91000             	cmp #OP_REL
  1161  429d b008               	bcs @icmp
  1162  429f 0a                 	asl
  1163  42a0 aa                 	tax
  1164  42a1 fca143             	jsr (xp_it-2,x)
  1165  42a4 4c0083             	jmp setint
  1166                          @icmp:
  1167  42a7 20ce77             	jsr cmp64
  1168  42aa 829300             	brl @relres
  1169                          @float:
  1170  42ad 18a5386990008520...	+LEAD D_VB, a0
  1171  42bc 208b77             	jsr toflt
  1172  42bf 18a5386980008520...	+LEAD D_VA, a0
  1173  42ce 208b77             	jsr toflt
  1174  42d1 a09400             	ldy #D_VB+4
  1175  42d4 a20000             	ldx #0
  1176  42d7 207e43             	jsr xp_tofp
  1177  42da a08400             	ldy #D_VA+4
  1178  42dd a21000             	ldx #FPARG-FPACC
  1179  42e0 207e43             	jsr xp_tofp
  1180  42e3 a303               	lda 3,s
  1181  42e5 c91000             	cmp #OP_REL
  1182  42e8 b043               	bcs @fcmp
  1183  42ea aa                 	tax
  1184  42eb bd9b43             	lda xp_ft-1,x
  1185  42ee 29ff00             	and #$00ff
  1186  42f1 aa                 	tax
  1187  42f2 e220               	+A8
  1188  42f4 a920               	lda #X
  1189  42f6 9f00fc1b           	sta IO,x
  1190  42fa c220               	+A16
  1191  42fc a303               	lda 3,s
  1192  42fe c90400             	cmp #OP_DIV
  1193  4301 d009               	bne @fk
  1194  4303 afbffc1b           	lda FPCOND
  1195  4307 298000             	and #$0080
  1196  430a d066               	bne @dz
  1197                          @fk:
  1198  430c 20d576             	jsr fcheck
  1199  430f a20000             	ldx #0
  1200  4312 a08400             	ldy #D_VA+4
  1201                          @fc:
  1202  4315 bfe0fc1b           	lda FPACC,x
  1203  4319 9738               	sta [a6],y
  1204  431b c8                 	iny
  1205  431c c8                 	iny
  1206  431d e8                 	inx
  1207  431e e8                 	inx
  1208  431f e00a00             	cpx #10
  1209  4322 d0f1               	bne @fc
  1210  4324 a90200             	lda #T_FLT
  1211  4327 a080009738         	+STD D_VA
  1212  432c 60                 	rts
  1213                          @fcmp:
  1214  432d e220               	+A8
  1215  432f a920               	lda #X
  1216  4331 8f4ffc1b           	sta FP_CMP
  1217  4335 c220               	+A16
  1218  4337 afbffc1b           	lda FPCOND
  1219  433b 29ff00             	and #$00ff
  1220  433e 8510               	sta d4
  1221                          @relres:
  1222                          	; D4 = what was found (1 equal, 2 less, 4 greater); the operator wants op-OP_REL
  1223  4340 a303               	lda 3,s
  1224  4342 38                 	sec
  1225  4343 e91000             	sbc #OP_REL
  1226  4346 2510               	and d4
  1227  4348 f003               	beq @z
  1228  434a a9ffff             	lda #$ffff
  1229                          @z:
  1230  434d 8500               	sta d0
  1231  434f 8502               	sta d0+2
  1232  4351 8504               	sta d1
  1233  4353 8506               	sta d1+2
  1234  4355 4c0083             	jmp setint
  1235                          @str:
  1236  4358 e00300             	cpx #T_STR
  1237  435b d01b               	bne @tm
  1238  435d a303               	lda 3,s
  1239  435f c90100             	cmp #OP_ADD
  1240  4362 d003               	bne @s1
  1241  4364 4c687e             	jmp concat
  1242                          @s1:
  1243  4367 c91000             	cmp #OP_REL
  1244  436a 900c               	bcc @tm
  1245  436c 200478             	jsr strcmp
  1246  436f 82ceff             	brl @relres
  1247                          @dz:
  1248  4372 a905004c591e       	+ERROR E_DZ
  1249                          @tm:
  1250  4378 a903004c591e       	+ERROR E_TM
  1251                          
  1252                          ; 10 bytes from D_xx(A6) (Y) to FPACC+X (X = 0 or 16 for FPARG)
  1253                          xp_tofp:
  1254  437e b738               	lda [a6],y
  1255  4380 9fe0fc1b           	sta FPACC,x
  1256  4384 c8                 	iny
  1257  4385 c8                 	iny
  1258  4386 e8                 	inx
  1259  4387 e8                 	inx
  1260  4388 8a                 	txa
  1261  4389 290f00             	and #$000f
  1262  438c c90a00             	cmp #10
  1263  438f d0ed               	bne xp_tofp
  1264  4391 60                 	rts
  1265                          
  1266                          ; how each operator 1-10 is done: 0 integers if both are, 1 float, 2 integers
  1267                          xp_cls:
  1268  4392 0000000102020102...	!byte 0,0,0,1,2,2,1,2,2,2
  1269                          
  1270                          ; the FP command for + - * / and ^ (the low byte of its address)
  1271                          xp_ft:
  1272  439c 4445424300004e     	!byte <FP_ADD,<FP_SUB,<FP_MUL,<FP_DIV,0,0,<FP_POW
  1273                          
  1274                          ; integer operations: D0:D1 = D0:D1 op D2:D3
  1275                          xp_it:
  1276  43a3 b743d143a3780000...	!word xp_iadd,xp_isub,mul64,0,divs64,xp_imod,0,xp_iand,xp_ior,xp_ixor
  1277                          
  1278                          xp_iadd:
  1279  43b7 18                 	clc
  1280  43b8 a504               	lda d1
  1281  43ba 650c               	adc d3
  1282  43bc 8504               	sta d1
  1283  43be a506               	lda d1+2
  1284  43c0 650e               	adc d3+2
  1285  43c2 8506               	sta d1+2
  1286  43c4 a500               	lda d0
  1287  43c6 6508               	adc d2
  1288  43c8 8500               	sta d0
  1289  43ca a502               	lda d0+2
  1290  43cc 650a               	adc d2+2
  1291  43ce 8502               	sta d0+2
  1292  43d0 60                 	rts
  1293                          xp_isub:
  1294  43d1 38                 	sec
  1295  43d2 a504               	lda d1
  1296  43d4 e50c               	sbc d3
  1297  43d6 8504               	sta d1
  1298  43d8 a506               	lda d1+2
  1299  43da e50e               	sbc d3+2
  1300  43dc 8506               	sta d1+2
  1301  43de a500               	lda d0
  1302  43e0 e508               	sbc d2
  1303  43e2 8500               	sta d0
  1304  43e4 a502               	lda d0+2
  1305  43e6 e50a               	sbc d2+2
  1306  43e8 8502               	sta d0+2
  1307  43ea 60                 	rts
  1308                          xp_imod:
  1309  43eb 202779             	jsr divs64
  1310  43ee a5088500a50a8502   	+MOV32 d2, d0
  1311  43f6 a50c8504a50e8506   	+MOV32 d3, d1
  1312  43fe 60                 	rts
  1313                          xp_iand:
  1314  43ff a20600             	ldx #6
  1315                          @l:
  1316  4402 b500               	lda d0,x
  1317  4404 3508               	and d2,x
  1318  4406 9500               	sta d0,x
  1319  4408 ca                 	dex
  1320  4409 ca                 	dex
  1321  440a 10f6               	bpl @l
  1322  440c 60                 	rts
  1323                          xp_ior:
  1324  440d a20600             	ldx #6
  1325                          @l:
  1326  4410 b500               	lda d0,x
  1327  4412 1508               	ora d2,x
  1328  4414 9500               	sta d0,x
  1329  4416 ca                 	dex
  1330  4417 ca                 	dex
  1331  4418 10f6               	bpl @l
  1332  441a 60                 	rts
  1333                          xp_ixor:
  1334  441b a20600             	ldx #6
  1335                          @l:
  1336  441e b500               	lda d0,x
  1337  4420 5508               	eor d2,x
  1338  4422 9500               	sta d0,x
  1339  4424 ca                 	dex
  1340  4425 ca                 	dex
  1341  4426 10f6               	bpl @l
  1342  4428 60                 	rts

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
    65  4429 a504               	lda d1
    66  442b 48                 	pha
    67  442c a500               	lda d0
    68  442e 48                 	pha
    69  442f a90000             	lda #0
    70  4432 a0e001             	ldy #D_GCNT
    71  4435 9738               	sta [a6],y
    72  4437 a92800             	lda #'('
    73  443a 207c44             	jsr gf_skip
    74  443d 48                 	pha				; S+1 parentheses?, S+3 fewest, S+5 most
    75                          @l:
    76  443e 209644             	jsr gf_int32
    77  4441 a0e001             	ldy #D_GCNT
    78  4444 b738               	lda [a6],y
    79  4446 c305               	cmp 5,s
    80  4448 b02c               	bcs @sn				; too many
    81  444a 1a                 	inc
    82  444b 9738               	sta [a6],y
    83  444d 3a                 	dec
    84  444e 0a                 	asl
    85  444f 0a                 	asl
    86  4450 69c001             	adc #D_GARG
    87  4453 a8                 	tay
    88  4454 20ae44             	jsr gf_std1
    89  4457 a92c00             	lda #','
    90  445a 207c44             	jsr gf_skip
    91  445d d0df               	bne @l
    92  445f 68                 	pla
    93  4460 f008               	beq @c
    94  4462 a92900850020fb0f   	+EXPECT ')'
    95                          @c:
    96  446a a0e001             	ldy #D_GCNT
    97  446d b738               	lda [a6],y
    98  446f c301               	cmp 1,s
    99  4471 fa                 	plx
   100  4472 fa                 	plx
   101  4473 9001               	bcc @sn
   102  4475 60                 	rts
   103                          @sn:
   104  4476 a900004c591e       	+ERROR E_SN
   105                          
   106                          ; A = a character: if it's next (after spaces), take it and return A = 1 (Z clear),
   107                          ; otherwise A = 0 (Z set)
   108                          gf_skip:
   109  447c 48                 	pha
   110  447d 20ea0f             	jsr peek
   111  4480 68                 	pla
   112  4481 4500               	eor d0
   113  4483 29ff00             	and #$00ff
   114  4486 d00a               	bne @n
   115  4488 e634d002e636       	+INC32 a5
   116  448e a90100             	lda #1
   117  4491 60                 	rts
   118                          @n:
   119  4492 a90000             	lda #0
   120  4495 60                 	rts
   121                          
   122                          ; a whole number that fits in 32 bits (signed) -> D1
   123                          gf_int32:
   124  4496 206982             	jsr evalint
   125  4499 a506               	lda d1+2
   126  449b 0a                 	asl
   127  449c a90000             	lda #0
   128  449f 9001               	bcc @p
   129  44a1 3a                 	dec
   130                          @p:
   131  44a2 c500               	cmp d0
   132  44a4 d005               	bne @fc
   133  44a6 c502               	cmp d0+2
   134  44a8 d001               	bne @fc
   135  44aa 60                 	rts
   136                          @fc:
   137  44ab 4c8383             	jmp fcerr
   138                          
   139                          ; the long at D_xx(A6) (Y = xx) = D1
   140                          gf_std1:
   141  44ae a504               	lda d1
   142  44b0 9738               	sta [a6],y
   143  44b2 c8                 	iny
   144  44b3 c8                 	iny
   145  44b4 a506               	lda d1+2
   146  44b6 9738               	sta [a6],y
   147  44b8 60                 	rts
   148                          
   149                          ; gargs with D0 = A, D1 = X
   150                          gf_ga:
   151  44b9 8500               	sta d0
   152  44bb 8604               	stx d1
   153  44bd 4c2944             	jmp gargs
   154                          
   155                          ; one argument -> D0
   156                          gf_arg1:
   157  44c0 a90100             	lda #1
   158  44c3 aa                 	tax
   159  44c4 20b944             	jsr gf_ga
   160  44c7 a0c001b7388500c8...	+LDD32 D_GARG,d0
   161  44d4 60                 	rts
   162                          
   163                          ; the video mode = A
   164                          gf_setmode:
   165  44d5 e220               	+A8
   166  44d7 8f20fc1b           	sta IO_VIDMODE
   167  44db c220               	+A16
   168  44dd 60                 	rts
   169                          
   170                          ; after an error or Ctrl-Z in a graphics mode, go back to text so the message shows
   171                          textback:
   172  44de af20fc1b           	lda IO_VIDMODE
   173  44e2 29ff00             	and #$00ff
   174  44e5 c90800             	cmp #8
   175  44e8 b009               	bcs @r
   176  44ea a90900             	lda #9
   177  44ed 20d544             	jsr gf_setmode
   178  44f0 4c7c26             	jmp st_cls
   179                          @r:
   180  44f3 60                 	rts
   181                          
   182                          ; GR(mode): 0, 1, 2 (16 colors) or 4, 5, 6 (4096 colors). Clears the screen
   183                          st_gr:
   184  44f4 20c044             	jsr gf_arg1
   185  44f7 a502               	lda d0+2
   186  44f9 d012               	bne @fc
   187  44fb a500               	lda d0
   188  44fd c90700             	cmp #7
   189  4500 b00b               	bcs @fc
   190  4502 c90300             	cmp #3
   191  4505 f006               	beq @fc
   192  4507 20d544             	jsr gf_setmode
   193  450a 4c9645             	jmp st_grcls
   194                          @fc:
   195  450d 4c8383             	jmp fcerr
   196                          
   197                          ; TEXT(mode): 8 (40 columns) or 9 (80 columns). Clears the screen
   198                          st_text:
   199  4510 20c044             	jsr gf_arg1
   200  4513 a502               	lda d0+2
   201  4515 d012               	bne @fc
   202  4517 a500               	lda d0
   203  4519 c90800             	cmp #8
   204  451c f005               	beq @ok
   205  451e c90900             	cmp #9
   206  4521 d006               	bne @fc
   207                          @ok:
   208  4523 20d544             	jsr gf_setmode
   209  4526 4c7c26             	jmp st_cls
   210                          @fc:
   211  4529 4c8383             	jmp fcerr
   212                          
   213                          ; the size of the graphics mode now in use -> D_GW, D_GH, D_GROW, D_GDEEP. Not a
   214                          ; graphics mode: Illegal function call
   215                          gsetup:
   216  452c af20fc1b           	lda IO_VIDMODE
   217  4530 29ff00             	and #$00ff
   218  4533 c90700             	cmp #7
   219  4536 b023               	bcs @fc
   220  4538 c90300             	cmp #3
   221  453b f01e               	beq @fc
   222  453d 0a                 	asl
   223  453e 0a                 	asl
   224  453f 0a                 	asl
   225  4540 aa                 	tax
   226  4541 a0e401             	ldy #D_GW
   227                          @l:
   228  4544 bd5e45             	lda gf_modes,x
   229  4547 c0ea01             	cpy #D_GDEEP
   230  454a f008               	beq @b
   231  454c 9738               	sta [a6],y
   232  454e e8                 	inx
   233  454f e8                 	inx
   234  4550 c8                 	iny
   235  4551 c8                 	iny
   236  4552 80f0               	bra @l
   237                          @b:
   238  4554 e220               	+A8
   239  4556 9738               	sta [a6],y
   240  4558 c220               	+A16
   241  455a 60                 	rts
   242                          @fc:
   243  455b 4c8383             	jmp fcerr
   244                          gf_modes:
   245  455e 780044003c000000...	!word 120,68,60,0, 240,136,120,0, 480,272,240,0, 0,0,0,0
   246  457e 78004400f0000100...	!word 120,68,240,1, 240,136,480,1, 480,272,960,1
   247                          
   248                          ; GRCLS: clear the graphics screen to black
   249                          st_grcls:
   250  4596 202c45             	jsr gsetup
   251  4599 a0e601             	ldy #D_GH
   252  459c b738               	lda [a6],y
   253  459e 8560               	sta rt_x
   254  45a0 a0e801             	ldy #D_GROW
   255  45a3 b738               	lda [a6],y
   256  45a5 8564               	sta rt_y
   257  45a7 200800             	jsr rt_mulu16
   258  45aa a5688540a56a8542   	+MOV32 rt_r,t0
   259  45b2 46426640           	+LSR32 t0			; words
   260  45b6 a900008520a91800...	+LDI32 VIDSTART,a0
   261  45c0 a00000             	ldy #0
   262                          @c:
   263  45c3 a90000             	lda #0
   264  45c6 9720               	sta [a0],y
   265  45c8 c8                 	iny
   266  45c9 c8                 	iny
   267  45ca d002               	bne @n
   268  45cc e622               	inc a0+2
   269                          @n:
   270  45ce a540d002c642c640   	+DEC32 t0
   271  45d6 a5400542           	+TST32 t0
   272  45da d0e7               	bne @c
   273  45dc 60                 	rts
   274                          
   275                          ; GRCOLOR(color): the color for drawing when none is given
   276                          st_grcolor:
   277  45dd 20c044             	jsr gf_arg1
   278  45e0 a502               	lda d0+2
   279  45e2 d008               	bne @fc
   280  45e4 a500               	lda d0
   281  45e6 a0e201             	ldy #D_GRCOLOR
   282  45e9 9738               	sta [a6],y
   283  45eb 60                 	rts
   284                          @fc:
   285  45ec 4c8383             	jmp fcerr
   286                          
   287                          ; D7 = the color to draw with: argument D0 if there are more than D0 arguments, otherwise
   288                          ; GRCOLOR. 16 color modes: 0-15 (GRCOLOR uses its low 4 bits), put in both nibbles.
   289                          ; 4096 color modes: 16 bits (not swapped here: see the top)
   290                          gcolor:
   291  45ef a500               	lda d0
   292  45f1 a0e001             	ldy #D_GCNT
   293  45f4 d738               	cmp [a6],y
   294  45f6 b025               	bcs @def
   295  45f8 0a                 	asl
   296  45f9 0a                 	asl
   297  45fa 69c001             	adc #D_GARG
   298  45fd a8                 	tay
   299  45fe b738               	lda [a6],y
   300  4600 851c               	sta d7
   301  4602 c8                 	iny
   302  4603 c8                 	iny
   303  4604 b738               	lda [a6],y
   304  4606 851e               	sta d7+2
   305  4608 d036               	bne @fc
   306  460a a0ea01b73829ff00   	+LDDB D_GDEEP
   307  4612 d02b               	bne @r
   308  4614 a51c               	lda d7
   309  4616 c91000             	cmp #16
   310  4619 b025               	bcs @fc
   311  461b 801a               	bra @nib
   312                          @def:
   313  461d 641e               	stz d7+2
   314  461f a0e201             	ldy #D_GRCOLOR
   315  4622 b738               	lda [a6],y
   316  4624 851c               	sta d7
   317  4626 a0ea01b73829ff00   	+LDDB D_GDEEP
   318  462e d00f               	bne @r
   319  4630 a51c               	lda d7
   320  4632 290f00             	and #15
   321  4635 851c               	sta d7
   322                          @nib:
   323  4637 0a                 	asl
   324  4638 0a                 	asl
   325  4639 0a                 	asl
   326  463a 0a                 	asl
   327  463b 051c               	ora d7
   328  463d 851c               	sta d7
   329                          @r:
   330  463f 60                 	rts
   331                          @fc:
   332  4640 4c8383             	jmp fcerr
   333                          
   334                          ; coordinates in D_GARG must be within -32768..32767
   335                          gcoords:
   336  4643 a0e001             	ldy #D_GCNT
   337  4646 b738               	lda [a6],y
   338  4648 aa                 	tax
   339  4649 a0c001             	ldy #D_GARG
   340                          @l:
   341  464c b738               	lda [a6],y
   342  464e 0a                 	asl
   343  464f a90000             	lda #0
   344  4652 9001               	bcc @p
   345  4654 3a                 	dec
   346                          @p:
   347  4655 c8                 	iny
   348  4656 c8                 	iny
   349  4657 d738               	cmp [a6],y
   350  4659 d006               	bne @fc
   351  465b c8                 	iny
   352  465c c8                 	iny
   353  465d ca                 	dex
   354  465e d0ec               	bne @l
   355  4660 60                 	rts
   356                          @fc:
   357  4661 4c8383             	jmp fcerr
   358                          
   359                          ; plot (D2, D3) in color D7 (off the screen: nothing). keeps everything but D0/D1/A0
   360                          pset:
   361  4664 a50a               	lda d2+2			; whole coordinates: anything off the screen (however
   362  4666 d053               	bne @r				; far) is left out, never wrapped around onto it
   363  4668 a50e               	lda d3+2
   364  466a d04f               	bne @r
   365  466c a0e401             	ldy #D_GW
   366  466f a508               	lda d2
   367  4671 d738               	cmp [a6],y
   368  4673 b046               	bcs @r
   369  4675 a0e601             	ldy #D_GH
   370  4678 a50c               	lda d3
   371  467a d738               	cmp [a6],y
   372  467c b03d               	bcs @r
   373  467e 8560               	sta rt_x
   374  4680 a0e801             	ldy #D_GROW
   375  4683 b738               	lda [a6],y
   376  4685 8564               	sta rt_y
   377  4687 200800             	jsr rt_mulu16
   378  468a a568               	lda rt_r
   379  468c 8520               	sta a0
   380  468e a56a               	lda rt_r+2
   381  4690 18                 	clc
   382  4691 691800             	adc #VIDSTART >> 16
   383  4694 8522               	sta a0+2
   384  4696 a0ea01b73829ff00   	+LDDB D_GDEEP
   385  469e f01c               	beq @n
   386  46a0 a06607b73829ff00   	+LDDB D_GRAD
   387  46a8 f007               	beq @p
   388  46aa 20ec50             	jsr gradpix			; -> D0, the pixel
   389  46ad a500               	lda d0
   390  46af 8002               	bra @s
   391                          @p:
   392  46b1 a51c               	lda d7
   393                          @s:
   394  46b3 48                 	pha
   395  46b4 a508               	lda d2
   396  46b6 0a                 	asl
   397  46b7 a8                 	tay
   398  46b8 68                 	pla
   399  46b9 9720               	sta [a0],y
   400                          @r:
   401  46bb 60                 	rts
   402                          @n:
   403  46bc a508               	lda d2
   404  46be 4a                 	lsr
   405  46bf a8                 	tay				; carry: the odd pixel
   406  46c0 e220               	+A8
   407  46c2 a9f0               	lda #$f0			; the even pixel is the high nibble
   408  46c4 9002               	bcc @e
   409  46c6 a90f               	lda #$0f
   410                          @e:
   411  46c8 8582               	sta gf_m
   412  46ca b720               	lda [a0],y
   413  46cc 451c               	eor d7
   414  46ce 2582               	and gf_m
   415  46d0 5720               	eor [a0],y
   416  46d2 9720               	sta [a0],y
   417  46d4 c220               	+A16
   418  46d6 60                 	rts
   419                          
   420                          ; the long at X (d2 or d3) at least 0 and the one at X+8 (d4 or d5) at most the word at
   421                          ; D_xx(A6) - 1 (Y = xx: D_GW or D_GH)
   422                          gf_clip:
   423  46d7 b502               	lda 2,x
   424  46d9 1004               	bpl @a
   425  46db 7400               	stz 0,x
   426  46dd 7402               	stz 2,x
   427                          @a:
   428  46df b738               	lda [a6],y
   429  46e1 3a                 	dec
   430  46e2 8540               	sta t0
   431  46e4 d508               	cmp 8,x
   432  46e6 a90000             	lda #0
   433  46e9 f50a               	sbc 10,x
   434  46eb 5003               	bvc @v
   435  46ed 490080             	eor #$8000
   436                          @v:
   437  46f0 1006               	bpl @r
   438  46f2 a540               	lda t0
   439  46f4 9508               	sta 8,x
   440  46f6 740a               	stz 10,x
   441                          @r:
   442  46f8 60                 	rts
   443                          
   444                          ; a horizontal line from D2 to D4 on row D3 (D2 <= D4). keeps D2-D7
   445                          hline:
   446  46f9 a50e               	lda d3+2			; (unsigned: a row above the screen is huge)
   447  46fb d040               	bne @r
   448  46fd a0e601             	ldy #D_GH
   449  4700 a50c               	lda d3
   450  4702 d738               	cmp [a6],y
   451  4704 b037               	bcs @r
   452  4706 d40ad408           	+PUSH32 d2
   453  470a d412d410           	+PUSH32 d4
   454  470e a20800             	ldx #d2
   455  4711 a0e401             	ldy #D_GW
   456  4714 20d746             	jsr gf_clip
   457                          @b:
   458  4717 a510c508a512e50a...	+gf_slt d4,d2
   459  4724 300b               	bmi @e
   460  4726 206446             	jsr pset
   461  4729 e608d002e60a       	+INC32 d2
   462  472f 80e6               	bra @b
   463                          @e:
   464  4731 688510688512       	+POP32 d4
   465  4737 68850868850a       	+POP32 d2
   466                          @r:
   467  473d 60                 	rts
   468                          
   469                          ; carry set if the longs at X and X+8 are both negative, or both at least the word at
   470                          ; D_xx(A6) (Y = xx)
   471                          gf_off:
   472  473e b738               	lda [a6],y
   473  4740 8580               	sta gf_k
   474  4742 b502               	lda 2,x
   475  4744 350a               	and 10,x
   476  4746 3016               	bmi @y
   477  4748 205347             	jsr @ge
   478  474b 9014               	bcc @r
   479  474d 8a                 	txa
   480  474e 18                 	clc
   481  474f 690800             	adc #8
   482  4752 aa                 	tax
   483                          @ge:
   484  4753 b502               	lda 2,x
   485  4755 3009               	bmi @n
   486  4757 d005               	bne @y
   487  4759 b500               	lda 0,x
   488  475b c580               	cmp gf_k
   489  475d 60                 	rts
   490                          @y:
   491  475e 38                 	sec
   492  475f 60                 	rts
   493                          @n:
   494  4760 18                 	clc
   495                          @r:
   496  4761 60                 	rts
   497                          
   498                          ; D0 = the middle of the longs at X and X+8, worked out without overflowing
   499                          gf_mid:
   500  4762 b502               	lda 2,x
   501  4764 c90080             	cmp #$8000
   502  4767 6a                 	ror
   503  4768 8502               	sta d0+2
   504  476a b500               	lda 0,x
   505  476c 6a                 	ror
   506  476d 8500               	sta d0
   507  476f b50a               	lda 10,x
   508  4771 c90080             	cmp #$8000
   509  4774 6a                 	ror
   510  4775 8542               	sta t0+2
   511  4777 b508               	lda 8,x
   512  4779 6a                 	ror
   513  477a 8540               	sta t0
   514  477c b500               	lda 0,x
   515  477e 3508               	and 8,x
   516  4780 290100             	and #1
   517  4783 18                 	clc
   518  4784 6540               	adc t0
   519  4786 8540               	sta t0
   520  4788 9002               	bcc @n
   521  478a e642               	inc t0+2
   522                          @n:
   523  478c 18a50065408500a5...	+ADD32 t0,d0
   524  4799 60                 	rts
   525                          
   526                          ; Z set if the longs at X and X+8 are equal
   527                          gf_eq:
   528  479a b500               	lda 0,x
   529  479c d508               	cmp 8,x
   530  479e d004               	bne @r
   531  47a0 b502               	lda 2,x
   532  47a2 d50a               	cmp 10,x
   533                          @r:
   534  47a4 60                 	rts
   535                          
   536                          ; a line from (D2, D3) to (D4, D5) in color D7 (Bresenham)
   537                          dline:
   538                          	; wholly to one side of the screen: nothing to draw
   539  47a5 a20800             	ldx #d2
   540  47a8 a0e401             	ldy #D_GW
   541  47ab 203e47             	jsr gf_off
   542  47ae b075               	bcs @r
   543  47b0 a20c00             	ldx #d3
   544  47b3 a0e601             	ldy #D_GH
   545  47b6 203e47             	jsr gf_off
   546  47b9 b06a               	bcs @r
   547                          	; short enough to step along (every end within +-16384)?
   548  47bb a20800             	ldx #d2
   549                          @k:
   550  47be b500               	lda 0,x
   551  47c0 18                 	clc
   552  47c1 690040             	adc #16384
   553  47c4 a8                 	tay
   554  47c5 b502               	lda 2,x
   555  47c7 690000             	adc #0
   556  47ca d00f               	bne @split
   557  47cc 98                 	tya
   558  47cd 300c               	bmi @split
   559  47cf e8                 	inx
   560  47d0 e8                 	inx
   561  47d1 e8                 	inx
   562  47d2 e8                 	inx
   563  47d3 e01800             	cpx #d5+4
   564  47d6 d0e6               	bne @k
   565  47d8 4c4848             	jmp dline_raw
   566                          @split:
   567                          	; in two at the middle (worked out without overflowing)
   568  47db d416d414           	+PUSH32 d5
   569  47df d412d410           	+PUSH32 d4
   570  47e3 a20c00             	ldx #d3
   571  47e6 206247             	jsr gf_mid
   572  47e9 a5008514a5028516   	+MOV32 d0,d5			; the middle y
   573  47f1 d402d400           	+PUSH32 d0
   574  47f5 a20800             	ldx #d2
   575  47f8 206247             	jsr gf_mid
   576  47fb a5008510a5028512   	+MOV32 d0,d4			; the middle x
   577  4803 d402d400           	+PUSH32 d0
   578  4807 20a547             	jsr dline			; (x0, y0) to the middle
   579  480a 68850868850a       	+POP32 d2
   580  4810 68850c68850e       	+POP32 d3
   581  4816 688510688512       	+POP32 d4
   582  481c 688514688516       	+POP32 d5
   583  4822 4ca547             	jmp dline			; the middle to (x1, y1)
   584                          @r:
   585  4825 60                 	rts
   586                          
   587                          ; the long at X = its absolute value, the long at X+8 = 1 or -1 (its sign)
   588                          gf_abss:
   589  4826 a90100             	lda #1
   590  4829 9508               	sta 8,x
   591  482b 740a               	stz 10,x
   592  482d b502               	lda 2,x
   593  482f 1016               	bpl @r
   594  4831 a9ffff             	lda #$ffff
   595  4834 9508               	sta 8,x
   596  4836 950a               	sta 10,x
   597  4838 38                 	sec
   598  4839 a90000             	lda #0
   599  483c f500               	sbc 0,x
   600  483e 9500               	sta 0,x
   601  4840 a90000             	lda #0
   602  4843 f502               	sbc 2,x
   603  4845 9502               	sta 2,x
   604                          @r:
   605  4847 60                 	rts
   606                          
   607                          ; a line from (D2, D3) to (D4, D5), every end within +-16384 (Bresenham)
   608                          dline_raw:
   609  4848 38                 	sec
   610  4849 a510               	lda d4
   611  484b e508               	sbc d2
   612  484d 8524               	sta a1
   613  484f a512               	lda d4+2
   614  4851 e50a               	sbc d2+2
   615  4853 8526               	sta a1+2
   616  4855 a22400             	ldx #a1
   617  4858 202648             	jsr gf_abss			; a1 = dx, a3 = sx
   618  485b 38                 	sec
   619  485c a514               	lda d5
   620  485e e50c               	sbc d3
   621  4860 8528               	sta a2
   622  4862 a516               	lda d5+2
   623  4864 e50e               	sbc d3+2
   624  4866 852a               	sta a2+2
   625  4868 a22800             	ldx #a2
   626  486b 202648             	jsr gf_abss			; a4 = sy
   627  486e 38a90000e5288528...	+NEG32 a2			; -dy
   628  487d a5248518a526851a   	+MOV32 a1,d6
   629  4885 18a51865288518a5...	+ADD32 a2,d6			; err
   630                          @l:
   631  4892 206446             	jsr pset
   632  4895 a20800             	ldx #d2
   633  4898 209a47             	jsr gf_eq
   634  489b d008               	bne @s
   635  489d a20c00             	ldx #d3
   636  48a0 209a47             	jsr gf_eq
   637  48a3 f05e               	beq @r
   638                          @s:
   639  48a5 a518               	lda d6
   640  48a7 0a                 	asl
   641  48a8 8500               	sta d0
   642  48aa a51a               	lda d6+2
   643  48ac 2a                 	rol
   644  48ad 8502               	sta d0+2			; e2
   645  48af a500c528a502e52a...	+gf_slt d0,a2
   646  48bc 301a               	bmi @n1
   647  48be 18a51865288518a5...	+ADD32 a2,d6
   648  48cb 18a508652c8508a5...	+ADD32 a3,d2
   649                          @n1:
   650  48d8 a524c500a526e502...	+gf_slt a1,d0
   651  48e5 30ab               	bmi @l
   652  48e7 18a51865248518a5...	+ADD32 a1,d6
   653  48f4 18a50c6530850ca5...	+ADD32 a4,d3
   654  4901 808f               	bra @l
   655                          @r:
   656  4903 60                 	rts
   657                          
   658                          ; d2-d5 = the first four arguments
   659                          gf_ldargs:
   660  4904 a20000             	ldx #0
   661  4907 a0c001             	ldy #D_GARG
   662                          @l:
   663  490a b738               	lda [a6],y
   664  490c 9508               	sta d2,x
   665  490e c8                 	iny
   666  490f c8                 	iny
   667  4910 e8                 	inx
   668  4911 e8                 	inx
   669  4912 e01000             	cpx #16
   670  4915 d0f3               	bne @l
   671  4917 60                 	rts
   672                          
   673                          ; PLOT(x, y [, color])
   674                          st_plot:
   675  4918 a90200             	lda #2
   676  491b a20300             	ldx #3
   677  491e 203049             	jsr gf_gac
   678  4921 4c6446             	jmp pset
   679                          
   680                          ; LINE(x1, y1, x2, y2 [, color])
   681                          st_gline:
   682  4924 202a49             	jsr gfour
   683  4927 4ca547             	jmp dline
   684                          
   685                          ; the four corners and the color of LINE, RECTANGLE and CIRCLE -> D2-D5, D7
   686                          gfour:
   687  492a a90400             	lda #4
   688  492d a20500             	ldx #5
   689                          ; A to X arguments, the last one the color: gsetup, D7 = the color, D2-D5 = the arguments
   690                          gf_gac:
   691  4930 48                 	pha
   692  4931 20b944             	jsr gf_ga
   693  4934 202c45             	jsr gsetup
   694  4937 68                 	pla
   695  4938 8500               	sta d0
   696  493a 20ef45             	jsr gcolor
   697  493d 4c0449             	jmp gf_ldargs
   698                          
   699                          ; put the corners in order: D2 <= D4, D3 <= D5
   700                          gorder:
   701  4940 a20800             	ldx #d2
   702  4943 204949             	jsr gf_ord
   703  4946 a20c00             	ldx #d3
   704                          ; swap the longs at X and X+8 if the one at X+8 is less (signed)
   705                          gf_ord:
   706  4949 b508               	lda 8,x
   707  494b d500               	cmp 0,x
   708  494d b50a               	lda 10,x
   709  494f f502               	sbc 2,x
   710  4951 5003               	bvc @v
   711  4953 490080             	eor #$8000
   712                          @v:
   713  4956 3001               	bmi gf_swap
   714  4958 60                 	rts
   715                          ; swap the longs at X and X+8
   716                          gf_swap:
   717  4959 b500               	lda 0,x
   718  495b b408               	ldy 8,x
   719  495d 9508               	sta 8,x
   720  495f 9400               	sty 0,x
   721  4961 b502               	lda 2,x
   722  4963 b40a               	ldy 10,x
   723  4965 950a               	sta 10,x
   724  4967 9402               	sty 2,x
   725  4969 60                 	rts
   726                          
   727                          ; RECTANGLE(x1, y1, x2, y2 [, color])
   728                          st_rect:
   729  496a 202a49             	jsr gfour
   730  496d 204049             	jsr gorder
   731  4970 20f946             	jsr hline			; top
   732  4973 a20c00             	ldx #d3
   733  4976 205949             	jsr gf_swap
   734  4979 20f946             	jsr hline			; bottom
   735  497c a20c00             	ldx #d3
   736  497f 205949             	jsr gf_swap
   737  4982 d416d414           	+PUSH32 d5
   738  4986 d412d410           	+PUSH32 d4
   739  498a d40ed40c           	+PUSH32 d3
   740  498e d40ad408           	+PUSH32 d2
   741  4992 a5088510a50a8512   	+MOV32 d2,d4
   742  499a 20a547             	jsr dline			; left
   743  499d 68850868850a       	+POP32 d2
   744  49a3 68850c68850e       	+POP32 d3
   745  49a9 688510688512       	+POP32 d4
   746  49af 688514688516       	+POP32 d5
   747  49b5 a5108508a512850a   	+MOV32 d4,d2
   748  49bd 4ca547             	jmp dline			; right
   749                          
   750                          ; FILLRECTANGLE(x1, y1, x2, y2 [, color])
   751                          st_fillrect:
   752  49c0 202a49             	jsr gfour
   753                          fillrect_core:
   754  49c3 204049             	jsr gorder
   755  49c6 a20c00             	ldx #d3				; only the rows on the screen
   756  49c9 a0e601             	ldy #D_GH
   757  49cc 20d746             	jsr gf_clip
   758                          @l:
   759  49cf a514c50ca516e50e...	+gf_slt d5,d3
   760  49dc 300b               	bmi @r
   761  49de 20f946             	jsr hline
   762  49e1 e60cd002e60e       	+INC32 d3
   763  49e7 80e6               	bra @l
   764                          @r:
   765  49e9 60                 	rts
   766                          
   767                          ; CIRCLE(x1, y1, x2, y2 [, color]): the circle (or ellipse) that fits in the rectangle
   768                          st_circle:
   769  49ea 6418               	stz d6
   770  49ec 641a               	stz d6+2
   771  49ee 8007               	bra ellipse
   772                          ; FILLCIRCLE(x1, y1, x2, y2 [, color])
   773                          st_fillcircle:
   774  49f0 a90100             	lda #1
   775  49f3 8518               	sta d6
   776  49f5 641a               	stz d6+2
   777                          
   778                          ; Alois Zingl's ellipse in a rectangle. D6 = 1 to fill. The rectangle can be at most 512
   779                          ; pixels wide and high (to keep the arithmetic in 32 bits)
   780                          ellipse:
   781  49f7 d41ad418           	+PUSH32 d6
   782  49fb 202a49             	jsr gfour
   783  49fe 68851868851a       	+POP32 d6
   784                          ellipse_core:
   785  4a04 204049             	jsr gorder
   786  4a07 a518               	lda d6
   787  4a09 85d8               	sta gf_efill
   788  4a0b 38                 	sec
   789  4a0c a510               	lda d4
   790  4a0e e508               	sbc d2
   791  4a10 85c0               	sta gf_ea			; a
   792  4a12 a512               	lda d4+2
   793  4a14 e50a               	sbc d2+2
   794  4a16 d01f               	bne @big
   795  4a18 a5c0               	lda gf_ea
   796  4a1a c90102             	cmp #513
   797  4a1d b018               	bcs @big
   798  4a1f 38                 	sec
   799  4a20 a514               	lda d5
   800  4a22 e50c               	sbc d3
   801  4a24 85c4               	sta gf_eb			; b
   802  4a26 a516               	lda d5+2
   803  4a28 e50e               	sbc d3+2
   804  4a2a d00b               	bne @big
   805  4a2c 64c2               	stz gf_ea+2
   806  4a2e 64c6               	stz gf_eb+2
   807  4a30 a5c4               	lda gf_eb
   808  4a32 c90102             	cmp #513
   809  4a35 9003               	bcc @ok
   810                          @big:
   811  4a37 4c8171             	jmp bigellipse			; more than 512 across: row by row instead
   812                          @ok:
   813  4a3a 290100             	and #1
   814  4a3d 8518               	sta d6				; b1 = b & 1
   815  4a3f 641a               	stz d6+2
   816                          	; dx = 4*(1-a)*b*b
   817  4a41 a5c4               	lda gf_eb
   818  4a43 8560               	sta rt_x
   819  4a45 8564               	sta rt_y
   820  4a47 200800             	jsr rt_mulu16			; b*b
   821  4a4a a56885c8a56a85ca   	+MOV32 rt_r,gf_eb1
   822  4a52 a5688560a56a8562   	+MOV32 rt_r,rt_x
   823  4a5a a5c0               	lda gf_ea
   824  4a5c 38                 	sec
   825  4a5d e90100             	sbc #1
   826  4a60 8564               	sta rt_y
   827  4a62 a90000             	lda #0
   828  4a65 e90000             	sbc #0
   829  4a68 8566               	sta rt_y+2			; a-1
   830  4a6a 20f600             	jsr rt_mulu32			; (the low 32 bits)
   831  4a6d a56885cca56a85ce   	+MOV32 rt_r,gf_edx
   832  4a75 06cc26ce           	+LSL32 gf_edx
   833  4a79 06cc26ce           	+LSL32 gf_edx
   834  4a7d 38a90000e5cc85cc...	+NEG32 gf_edx
   835                          	; dy = 4*(b1+1)*a*a
   836  4a8c a5c0               	lda gf_ea
   837  4a8e 8560               	sta rt_x
   838  4a90 8564               	sta rt_y
   839  4a92 200800             	jsr rt_mulu16			; a*a
   840  4a95 a56885dca56a85de   	+MOV32 rt_r,gf_eaa
   841  4a9d a56885d0a56a85d2   	+MOV32 rt_r,gf_edy
   842  4aa5 06d026d2           	+LSL32 gf_edy
   843  4aa9 06d026d2           	+LSL32 gf_edy
   844  4aad a518               	lda d6
   845  4aaf f004               	beq @d1
   846  4ab1 06d026d2           	+LSL32 gf_edy
   847                          @d1:
   848                          	; err = dx + dy + b1*a*a
   849  4ab5 a5cc85d4a5ce85d6   	+MOV32 gf_edx,gf_eerr
   850  4abd 18a5d465d085d4a5...	+ADD32 gf_edy,gf_eerr
   851  4aca a518               	lda d6
   852  4acc f00d               	beq @e1
   853  4ace 18a5d465dc85d4a5...	+ADD32 gf_eaa,gf_eerr
   854                          @e1:
   855                          	; y0 += (b+1)/2, y1 = y0 - b1
   856  4adb a5c4               	lda gf_eb
   857  4add 1a                 	inc
   858  4ade 4a                 	lsr
   859  4adf 18                 	clc
   860  4ae0 650c               	adc d3
   861  4ae2 850c               	sta d3
   862  4ae4 a50e               	lda d3+2
   863  4ae6 690000             	adc #0
   864  4ae9 850e               	sta d3+2
   865  4aeb 38                 	sec
   866  4aec a50c               	lda d3
   867  4aee e518               	sbc d6
   868  4af0 8514               	sta d5
   869  4af2 a50e               	lda d3+2
   870  4af4 e90000             	sbc #0
   871  4af7 8516               	sta d5+2
   872                          	; a = 8*a*a, b1 = 8*b*b
   873  4af9 a5dc85c0a5de85c2   	+MOV32 gf_eaa,gf_ea
   874  4b01 a20300             	ldx #3
   875                          @sh:
   876  4b04 06c026c2           	+LSL32 gf_ea
   877  4b08 06c826ca           	+LSL32 gf_eb1
   878  4b0c ca                 	dex
   879  4b0d d0f5               	bne @sh
   880  4b0f a20e00             	ldx #14
   881                          @c:
   882  4b12 b508               	lda d2,x
   883  4b14 95b0               	sta gf_ex0,x
   884  4b16 ca                 	dex
   885  4b17 ca                 	dex
   886  4b18 10f8               	bpl @c
   887                          @loop:
   888  4b1a 201a4c             	jsr gf_eld			; d2 = x0, d3 = y0, d4 = x1
   889  4b1d 20264c             	jsr gf_row
   890  4b20 a5bc850ca5be850e   	+MOV32 gf_ey1,d3
   891  4b28 20264c             	jsr gf_row
   892  4b2b a5d4               	lda gf_eerr
   893  4b2d 0a                 	asl
   894  4b2e 8500               	sta d0
   895  4b30 a5d6               	lda gf_eerr+2
   896  4b32 2a                 	rol
   897  4b33 8502               	sta d0+2			; e2
   898  4b35 a5d0c500a5d2e502...	+gf_slt gf_edy,d0
   899  4b42 3028               	bmi @nx
   900  4b44 e6b4d002e6b6       	+INC32 gf_ey0			; y step
   901  4b4a a5bcd002c6bec6bc   	+DEC32 gf_ey1
   902  4b52 18a5d065c085d0a5...	+ADD32 gf_ea,gf_edy
   903  4b5f 18a5d465d085d4a5...	+ADD32 gf_edy,gf_eerr
   904                          @nx:
   905  4b6c a500c5cca502e5ce...	+gf_slt d0,gf_edx
   906  4b79 1019               	bpl @xs
   907  4b7b a5d4               	lda gf_eerr
   908  4b7d 0a                 	asl
   909  4b7e 8504               	sta d1
   910  4b80 a5d6               	lda gf_eerr+2
   911  4b82 2a                 	rol
   912  4b83 8506               	sta d1+2
   913  4b85 a5d0c504a5d2e506...	+gf_slt gf_edy,d1
   914  4b92 1028               	bpl @ny
   915                          @xs:
   916  4b94 e6b0d002e6b2       	+INC32 gf_ex0			; x step
   917  4b9a a5b8d002c6bac6b8   	+DEC32 gf_ex1
   918  4ba2 18a5cc65c885cca5...	+ADD32 gf_eb1,gf_edx
   919  4baf 18a5d465cc85d4a5...	+ADD32 gf_edx,gf_eerr
   920                          @ny:
   921  4bbc a5b8c5b0a5bae5b2...	+gf_slt gf_ex1,gf_ex0
   922  4bc9 3003               	bmi @tip
   923  4bcb 4c1a4b             	jmp @loop
   924                          	; flat ellipses: finish the tips
   925                          @tip:
   926  4bce 38                 	sec
   927  4bcf a5b4               	lda gf_ey0
   928  4bd1 e5bc               	sbc gf_ey1
   929  4bd3 8500               	sta d0
   930  4bd5 a5b6               	lda gf_ey0+2
   931  4bd7 e5be               	sbc gf_ey1+2
   932  4bd9 8502               	sta d0+2
   933  4bdb a500c5c4a502e5c6...	+gf_slt d0,gf_eb
   934  4be8 102f               	bpl @done
   935  4bea 201a4c             	jsr gf_eld
   936  4bed a508d002c60ac608   	+DEC32 d2
   937  4bf5 e610d002e612       	+INC32 d4
   938  4bfb 20264c             	jsr gf_row
   939  4bfe e6b4d002e6b6       	+INC32 gf_ey0
   940  4c04 a5bc850ca5be850e   	+MOV32 gf_ey1,d3
   941  4c0c 20264c             	jsr gf_row
   942  4c0f a5bcd002c6bec6bc   	+DEC32 gf_ey1
   943  4c17 80b5               	bra @tip
   944                          @done:
   945  4c19 60                 	rts
   946                          
   947                          ; d2-d5 = the ellipse's x0, y0, x1, y1
   948                          gf_eld:
   949  4c1a a20e00             	ldx #14
   950                          @l:
   951  4c1d b5b0               	lda gf_ex0,x
   952  4c1f 9508               	sta d2,x
   953  4c21 ca                 	dex
   954  4c22 ca                 	dex
   955  4c23 10f8               	bpl @l
   956  4c25 60                 	rts
   957                          
   958                          ; row D3: the points D2 and D4, or everything between them
   959                          gf_row:
   960  4c26 a5d8               	lda gf_efill
   961  4c28 f003               	beq @p
   962  4c2a 4cf946             	jmp hline
   963                          @p:
   964  4c2d 206446             	jsr pset
   965  4c30 a20800             	ldx #d2
   966  4c33 205949             	jsr gf_swap
   967  4c36 206446             	jsr pset
   968  4c39 a20800             	ldx #d2
   969  4c3c 4c5949             	jmp gf_swap
   970                          
   971                          ; ---------------------------------------------------------------- FP unit helpers
   972                          
   973                          ; FARG = A (a positive integer)
   974                          gf_argn:
   975  4c3f 8504               	sta d1
   976  4c41 6406               	stz d1+2
   977  4c43 204e4c             	jsr gf_wri
   978  4c46 a96000             	lda #XA
   979  4c49 a24700             	ldx #FP_ILOAD-IO
   980  4c4c 8021               	bra gf_fa
   981                          ; FPINT = D1, sign extended
   982                          gf_wri:
   983  4c4e a504               	lda d1
   984  4c50 8fd8fc1b           	sta FPINT
   985  4c54 a506               	lda d1+2
   986  4c56 8fdafc1b           	sta FPINT+2
   987  4c5a c90080             	cmp #$8000
   988  4c5d a90000             	lda #0
   989  4c60 9001               	bcc @p
   990  4c62 3a                 	dec
   991                          @p:
   992  4c63 8fdcfc1b           	sta FPINT+4
   993  4c67 8fdefc1b           	sta FPINT+6
   994  4c6b 60                 	rts
   995                          
   996                          ; FP command: X = the soft switch (FP_xxx - IO), the command X (gf_fx) or A (gf_fa)
   997                          gf_fx:
   998  4c6c a92000             	lda #X
   999                          gf_fa:
  1000  4c6f e220               	+A8
  1001  4c71 9f00fc1b           	sta IO,x
  1002  4c75 c220               	+A16
  1003  4c77 60                 	rts
  1004                          
  1005                          ; FARG (A = xx) = the float at D_xx(A6)
  1006                          gf_argD:
  1007  4c78 20ac4c             	jsr gf_ptr
  1008  4c7b a91000             	lda #FPARG-FPACC
  1009  4c7e 8006               	bra gf_get
  1010                          ; FACC = the float at D_xx(A6) (A = xx)
  1011                          gf_accD:
  1012  4c80 20ac4c             	jsr gf_ptr
  1013  4c83 a90000             	lda #0
  1014                          ; FACC (A = 0) or FARG (A = 16) = the float at (gf_p)
  1015                          gf_get:
  1016  4c86 8580               	sta gf_k
  1017  4c88 a00800             	ldy #8
  1018                          @l:
  1019  4c8b 98                 	tya
  1020  4c8c 0580               	ora gf_k
  1021  4c8e aa                 	tax
  1022  4c8f b798               	lda [gf_p],y
  1023  4c91 9fe0fc1b           	sta FPACC,x
  1024  4c95 88                 	dey
  1025  4c96 88                 	dey
  1026  4c97 10f2               	bpl @l
  1027  4c99 60                 	rts
  1028                          
  1029                          ; the float at D_xx(A6) (A = xx) = FACC
  1030                          gf_stD:
  1031  4c9a 20ac4c             	jsr gf_ptr
  1032  4c9d a00800             	ldy #8
  1033                          @l:
  1034  4ca0 bb                 	tyx
  1035  4ca1 bfe0fc1b           	lda FPACC,x
  1036  4ca5 9798               	sta [gf_p],y
  1037  4ca7 88                 	dey
  1038  4ca8 88                 	dey
  1039  4ca9 10f5               	bpl @l
  1040  4cab 60                 	rts
  1041                          
  1042                          ; gf_p = the address of D_xx(A6) (A = xx)
  1043                          gf_ptr:
  1044  4cac 18                 	clc
  1045  4cad 6538               	adc a6
  1046  4caf 8598               	sta gf_p
  1047  4cb1 a53a               	lda a6+2
  1048  4cb3 690000             	adc #0
  1049  4cb6 859a               	sta gf_p+2
  1050  4cb8 60                 	rts
  1051                          
  1052                          ; FARG = FACC
  1053                          gf_a2r:
  1054  4cb9 a20800             	ldx #8
  1055                          @l:
  1056  4cbc bfe0fc1b           	lda FPACC,x
  1057  4cc0 9ff0fc1b           	sta FPARG,x
  1058  4cc4 ca                 	dex
  1059  4cc5 ca                 	dex
  1060  4cc6 10f4               	bpl @l
  1061  4cc8 60                 	rts
  1062                          
  1063                          ; Z clear if FACC is negative
  1064                          gf_neg:
  1065  4cc9 a25300             	ldx #FP_CLASS-IO
  1066  4ccc 206c4c             	jsr gf_fx
  1067  4ccf afbffc1b           	lda FPCOND
  1068  4cd3 290200             	and #2
  1069  4cd6 60                 	rts
  1070                          
  1071                          ; ---------------------------------------------------------------- gradients
  1072                          
  1073                          ; DITHER(0 or 1): gradients dithered (1, the start) or in plain bands (0)
  1074                          st_dither:
  1075  4cd7 20c044             	jsr gf_arg1
  1076  4cda a502               	lda d0+2
  1077  4cdc d012               	bne @fc
  1078  4cde a500               	lda d0
  1079  4ce0 c90200             	cmp #2
  1080  4ce3 b00b               	bcs @fc
  1081  4ce5 3a                 	dec				; 0: $ff, no dither
  1082  4ce6 a08207e2209738c2...	+STDB D_NODITHER
  1083  4cef 60                 	rts
  1084                          @fc:
  1085  4cf0 4c8383             	jmp fcerr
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
  1096  4cf3 6418               	stz d6
  1097  4cf5 641a               	stz d6+2
  1098  4cf7 8007               	bra grad
  1099                          st_gradcircle:
  1100  4cf9 a90100             	lda #1
  1101  4cfc 8518               	sta d6
  1102  4cfe 641a               	stz d6+2
  1103                          grad:
  1104  4d00 a518               	lda d6
  1105  4d02 48                 	pha
  1106  4d03 a92800             	lda #'('
  1107  4d06 207c44             	jsr gf_skip
  1108  4d09 48                 	pha				; parentheses?
  1109  4d0a a90000             	lda #0
  1110  4d0d 48                 	pha				; the argument
  1111                          @al:
  1112  4d0e 209644             	jsr gf_int32
  1113  4d11 a301               	lda 1,s
  1114  4d13 c90400             	cmp #4
  1115  4d16 900d               	bcc @st				; a coordinate
  1116  4d18 a506               	lda d1+2			; a color: 12 bits, $RGB
  1117  4d1a d076               	bne @fc
  1118  4d1c a504               	lda d1
  1119  4d1e c90010             	cmp #$1000
  1120  4d21 b06f               	bcs @fc
  1121  4d23 a301               	lda 1,s
  1122                          @st:
  1123  4d25 0a                 	asl
  1124  4d26 0a                 	asl
  1125  4d27 69c001             	adc #D_GARG
  1126  4d2a a8                 	tay
  1127  4d2b 20ae44             	jsr gf_std1
  1128  4d2e a92c00850020fb0f   	+EXPECT ','
  1129  4d36 68                 	pla
  1130  4d37 1a                 	inc
  1131  4d38 48                 	pha
  1132  4d39 c90600             	cmp #6
  1133  4d3c 90d0               	bcc @al
  1134  4d3e 68                 	pla
  1135                          	; the angle: 0-360
  1136  4d3f 204782             	jsr evalnum
  1137  4d42 18a5386980008520...	+LEAD D_VA,a0
  1138  4d51 208b77             	jsr toflt
  1139  4d54 a98400             	lda #D_VA+4
  1140  4d57 20804c             	jsr gf_accD
  1141  4d5a 20c94c             	jsr gf_neg
  1142  4d5d d033               	bne @fc				; negative
  1143  4d5f a96801             	lda #360
  1144  4d62 203f4c             	jsr gf_argn
  1145  4d65 a24f00             	ldx #FP_CMP-IO
  1146  4d68 206c4c             	jsr gf_fx
  1147  4d6b afbffc1b           	lda FPCOND
  1148  4d6f 290400             	and #4
  1149  4d72 d01e               	bne @fc				; over 360
  1150  4d74 68                 	pla
  1151  4d75 f008               	beq @np
  1152  4d77 a92900850020fb0f   	+EXPECT ')'
  1153                          @np:
  1154  4d7f 202c45             	jsr gsetup			; (not a graphics mode: Illegal function call)
  1155  4d82 68                 	pla
  1156  4d83 8518               	sta d6
  1157  4d85 641a               	stz d6+2
  1158  4d87 a0ea01b73829ff00   	+LDDB D_GDEEP
  1159  4d8f d004               	bne @go
  1160  4d91 60                 	rts				; modes 0-2: nothing to do
  1161                          @fc:
  1162  4d92 4c8383             	jmp fcerr
  1163                          @go:
  1164                          	; the direction: the start color at bearing a (0 = up, clockwise) means values grow
  1165                          	; toward the opposite side, along (-sin a, cos a) on the screen (y goes down). In
  1166                          	; fixed point, 4096 = 1
  1167  4d95 a98400             	lda #D_VA+4
  1168  4d98 20804c             	jsr gf_accD
  1169  4d9b a97000             	lda #XA+16			; FARG = pi
  1170  4d9e a24000             	ldx #FP_INIT-IO
  1171  4da1 206f4c             	jsr gf_fa
  1172  4da4 a24200             	ldx #FP_MUL-IO
  1173  4da7 206c4c             	jsr gf_fx
  1174  4daa a9b400             	lda #180
  1175  4dad 203f4c             	jsr gf_argn
  1176  4db0 a24300             	ldx #FP_DIV-IO
  1177  4db3 206c4c             	jsr gf_fx			; radians
  1178  4db6 a9a400             	lda #D_VC+4
  1179  4db9 209a4c             	jsr gf_stD
  1180  4dbc a24a00             	ldx #FP_SIN-IO
  1181  4dbf 206c4c             	jsr gf_fx
  1182  4dc2 207e4f             	jsr @fix
  1183  4dc5 a90000             	lda #0
  1184  4dc8 38                 	sec
  1185  4dc9 e504               	sbc d1
  1186  4dcb a06807             	ldy #D_GDX
  1187  4dce 9738               	sta [a6],y
  1188  4dd0 a9a400             	lda #D_VC+4
  1189  4dd3 20804c             	jsr gf_accD
  1190  4dd6 a24b00             	ldx #FP_COS-IO
  1191  4dd9 206c4c             	jsr gf_fx
  1192  4ddc 207e4f             	jsr @fix
  1193  4ddf a504               	lda d1
  1194  4de1 a06a07             	ldy #D_GDY
  1195  4de4 9738               	sta [a6],y
  1196                          	; the colors: $RGB, each channel 0-15 made 0-255 (so the blend can be dithered)
  1197  4de6 a0d001             	ldy #D_GARG+16
  1198  4de9 b738               	lda [a6],y
  1199  4deb 8592               	sta gf_c0			; start
  1200  4ded a0d401             	ldy #D_GARG+20
  1201  4df0 b738               	lda [a6],y
  1202  4df2 8594               	sta gf_c1			; end
  1203  4df4 a20000             	ldx #0				; red, then green, then blue
  1204                          @cl:
  1205  4df7 a592               	lda gf_c0
  1206  4df9 20a64f             	jsr @n17
  1207  4dfc 8580               	sta gf_k
  1208  4dfe 8a                 	txa
  1209  4dff 18                 	clc
  1210  4e00 697807             	adc #D_GC1
  1211  4e03 a8                 	tay
  1212  4e04 a580               	lda gf_k
  1213  4e06 e220               	+A8
  1214  4e08 9738               	sta [a6],y
  1215  4e0a c220               	+A16
  1216  4e0c a594               	lda gf_c1
  1217  4e0e 20a64f             	jsr @n17
  1218  4e11 38                 	sec
  1219  4e12 e580               	sbc gf_k
  1220  4e14 48                 	pha
  1221  4e15 8a                 	txa
  1222  4e16 0a                 	asl
  1223  4e17 697c07             	adc #D_GDR
  1224  4e1a a8                 	tay
  1225  4e1b 68                 	pla
  1226  4e1c 9738               	sta [a6],y
  1227  4e1e a00400             	ldy #4
  1228                          @c4:
  1229  4e21 0692               	asl gf_c0
  1230  4e23 0694               	asl gf_c1
  1231  4e25 88                 	dey
  1232  4e26 d0f9               	bne @c4
  1233  4e28 e8                 	inx
  1234  4e29 e00300             	cpx #3
  1235  4e2c d0c9               	bne @cl
  1236                          	; the corners, in order
  1237  4e2e 200449             	jsr gf_ldargs
  1238  4e31 204049             	jsr gorder
  1239                          	; x and y parts of the value at the corners, 64 bits each: x0*dx x1*dx y0*dy y1*dy
  1240  4e34 a20800             	ldx #d2
  1241  4e37 a06807             	ldy #D_GDX
  1242  4e3a 20f34f             	jsr gf_m64
  1243  4e3d a2b000             	ldx #gf_p0
  1244  4e40 205e50             	jsr gf_stq
  1245  4e43 a21000             	ldx #d4
  1246  4e46 a06807             	ldy #D_GDX
  1247  4e49 20f34f             	jsr gf_m64
  1248  4e4c a2b800             	ldx #gf_p1
  1249  4e4f 205e50             	jsr gf_stq
  1250  4e52 a20c00             	ldx #d3
  1251  4e55 a06a07             	ldy #D_GDY
  1252  4e58 20f34f             	jsr gf_m64
  1253  4e5b a2c000             	ldx #gf_p2
  1254  4e5e 205e50             	jsr gf_stq
  1255  4e61 a21400             	ldx #d5
  1256  4e64 a06a07             	ldy #D_GDY
  1257  4e67 20f34f             	jsr gf_m64
  1258  4e6a a2c800             	ldx #gf_p3
  1259  4e6d 205e50             	jsr gf_stq
  1260  4e70 a518               	lda d6
  1261  4e72 d016               	bne @ell
  1262                          	; a rectangle: the smallest and largest of the corners' sums
  1263  4e74 6496               	stz gf_mf
  1264  4e76 20b34f             	jsr @mm
  1265  4e79 a2d000             	ldx #gf_mn
  1266  4e7c 205e50             	jsr gf_stq			; the min
  1267  4e7f a90080             	lda #$8000
  1268  4e82 8596               	sta gf_mf
  1269  4e84 20b34f             	jsr @mm				; the max
  1270  4e87 829400             	brl @range
  1271                          @ell:
  1272                          	; an ellipse: the middle +- sqrt(A^2 + B^2), A and B half the x and y spans
  1273  4e8a a2b800             	ldx #gf_p1
  1274  4e8d 204d50             	jsr gf_ldq
  1275  4e90 a2b000             	ldx #gf_p0
  1276  4e93 208950             	jsr gf_subq
  1277  4e96 20ba50             	jsr gf_asrq			; A
  1278  4e99 20d74f             	jsr @sq
  1279  4e9c a9a400             	lda #D_VC+4
  1280  4e9f 209a4c             	jsr gf_stD
  1281  4ea2 a2c800             	ldx #gf_p3
  1282  4ea5 204d50             	jsr gf_ldq
  1283  4ea8 a2c000             	ldx #gf_p2
  1284  4eab 208950             	jsr gf_subq
  1285  4eae 20ba50             	jsr gf_asrq			; B
  1286  4eb1 20d74f             	jsr @sq
  1287  4eb4 a9a400             	lda #D_VC+4
  1288  4eb7 20784c             	jsr gf_argD
  1289  4eba a24400             	ldx #FP_ADD-IO
  1290  4ebd 206c4c             	jsr gf_fx
  1291  4ec0 a92100             	lda #X+1			; sqrt
  1292  4ec3 a25200             	ldx #FP_FUNC-IO
  1293  4ec6 206f4c             	jsr gf_fa
  1294  4ec9 a92700             	lda #X+7			; rounded
  1295  4ecc a25200             	ldx #FP_FUNC-IO
  1296  4ecf 206f4c             	jsr gf_fa
  1297  4ed2 a25400             	ldx #FP_ISAVEC-IO
  1298  4ed5 206c4c             	jsr gf_fx
  1299  4ed8 a20600             	ldx #6
  1300                          @fq:
  1301  4edb bfd8fc1b           	lda FPINT,x
  1302  4edf 95a8               	sta gf_t,x			; e
  1303  4ee1 ca                 	dex
  1304  4ee2 ca                 	dex
  1305  4ee3 10f6               	bpl @fq
  1306  4ee5 a2b000             	ldx #gf_p0			; the middle: the sum of all four, halved
  1307  4ee8 204d50             	jsr gf_ldq
  1308  4eeb a2b800             	ldx #gf_p1
  1309  4eee 206f50             	jsr gf_addq
  1310  4ef1 a2c000             	ldx #gf_p2
  1311  4ef4 206f50             	jsr gf_addq
  1312  4ef7 a2c800             	ldx #gf_p3
  1313  4efa 206f50             	jsr gf_addq
  1314  4efd 20ba50             	jsr gf_asrq
  1315  4f00 a2d800             	ldx #gf_mx
  1316  4f03 205e50             	jsr gf_stq
  1317  4f06 a2a800             	ldx #gf_t
  1318  4f09 208950             	jsr gf_subq			; middle - e
  1319  4f0c a2d000             	ldx #gf_mn
  1320  4f0f 205e50             	jsr gf_stq
  1321  4f12 a2d800             	ldx #gf_mx
  1322  4f15 204d50             	jsr gf_ldq
  1323  4f18 a2a800             	ldx #gf_t
  1324  4f1b 206f50             	jsr gf_addq			; middle + e
  1325                          @range:
  1326                          	; Q = the max: the range is max - min
  1327  4f1e a2d000             	ldx #gf_mn
  1328  4f21 208950             	jsr gf_subq
  1329  4f24 a08c07             	ldy #D_GRANGE
  1330  4f27 a2a000             	ldx #gf_q
  1331  4f2a 20c850             	jsr gf_xput
  1332  4f2d a08407             	ldy #D_GMIN
  1333  4f30 a2d000             	ldx #gf_mn
  1334  4f33 20c850             	jsr gf_xput
  1335  4f36 6480               	stz gf_k			; the shift that brings it under 65536
  1336                          @sh:
  1337  4f38 a5a2               	lda gf_q+2
  1338  4f3a 05a4               	ora gf_q+4
  1339  4f3c 05a6               	ora gf_q+6
  1340  4f3e f00c               	beq @sd
  1341  4f40 46a6               	lsr gf_q+6
  1342  4f42 66a4               	ror gf_q+4
  1343  4f44 66a2               	ror gf_q+2
  1344  4f46 66a0               	ror gf_q
  1345  4f48 e680               	inc gf_k
  1346  4f4a 80ec               	bra @sh
  1347                          @sd:
  1348  4f4c a580               	lda gf_k
  1349  4f4e a07407             	ldy #D_GSHIFT
  1350  4f51 9738               	sta [a6],y
  1351  4f53 a5a0               	lda gf_q
  1352  4f55 a07607             	ldy #D_GRNG16
  1353  4f58 9738               	sta [a6],y
  1354  4f5a a9ff00             	lda #$ff
  1355  4f5d a06607e2209738c2...	+STDB D_GRAD
  1356  4f66 a518               	lda d6
  1357  4f68 d005               	bne @c
  1358  4f6a 20c349             	jsr fillrect_core
  1359  4f6d 8003               	bra @done
  1360                          @c:
  1361  4f6f 20044a             	jsr ellipse_core		; (D6 = 1: filled)
  1362                          @done:
  1363  4f72 a06607e220a90097...	+CLRDB D_GRAD
  1364  4f7d 60                 	rts
  1365                          ; FACC * 4096, rounded -> D1
  1366                          @fix:
  1367  4f7e a90010             	lda #4096
  1368  4f81 203f4c             	jsr gf_argn
  1369  4f84 a24200             	ldx #FP_MUL-IO
  1370  4f87 206c4c             	jsr gf_fx
  1371  4f8a a92700             	lda #X+7
  1372  4f8d a25200             	ldx #FP_FUNC-IO
  1373  4f90 206f4c             	jsr gf_fa
  1374  4f93 a25400             	ldx #FP_ISAVEC-IO
  1375  4f96 206c4c             	jsr gf_fx
  1376  4f99 afd8fc1b           	lda FPINT
  1377  4f9d 8504               	sta d1
  1378  4f9f afdafc1b           	lda FPINT+2
  1379  4fa3 8506               	sta d1+2
  1380  4fa5 60                 	rts
  1381                          ; the channel in bits 8-11 of A, 0-15, made 0-255
  1382                          @n17:
  1383  4fa6 eb                 	xba
  1384  4fa7 290f00             	and #15
  1385  4faa 8584               	sta gf_sg
  1386  4fac 0a                 	asl
  1387  4fad 0a                 	asl
  1388  4fae 0a                 	asl
  1389  4faf 0a                 	asl
  1390  4fb0 0584               	ora gf_sg
  1391  4fb2 60                 	rts
  1392                          ; Q = the min (gf_mf = 0) or max ($8000) of x0*dx and x1*dx, plus that of y0*dy and y1*dy
  1393                          @mm:
  1394  4fb3 a2b000             	ldx #gf_p0
  1395  4fb6 204d50             	jsr gf_ldq
  1396  4fb9 a2b800             	ldx #gf_p1
  1397  4fbc 204550             	jsr gf_mmq
  1398  4fbf a2a800             	ldx #gf_t
  1399  4fc2 205e50             	jsr gf_stq
  1400  4fc5 a2c000             	ldx #gf_p2
  1401  4fc8 204d50             	jsr gf_ldq
  1402  4fcb a2c800             	ldx #gf_p3
  1403  4fce 204550             	jsr gf_mmq
  1404  4fd1 a2a800             	ldx #gf_t
  1405  4fd4 4c6f50             	jmp gf_addq
  1406                          ; Q (a 64 bit integer) squared, as a float in FACC
  1407                          @sq:
  1408  4fd7 a20600             	ldx #6
  1409                          @sl:
  1410  4fda b5a0               	lda gf_q,x
  1411  4fdc 9fd8fc1b           	sta FPINT,x
  1412  4fe0 ca                 	dex
  1413  4fe1 ca                 	dex
  1414  4fe2 10f6               	bpl @sl
  1415  4fe4 a24700             	ldx #FP_ILOAD-IO
  1416  4fe7 206c4c             	jsr gf_fx
  1417  4fea 20b94c             	jsr gf_a2r
  1418  4fed a24200             	ldx #FP_MUL-IO
  1419  4ff0 4c6c4c             	jmp gf_fx
  1420                          
  1421                          ; Q (gf_q, 64 bits) = the long at X (32 bits, signed) * the word at D_yy(A6) (Y = yy,
  1422                          ; signed)
  1423                          gf_m64:
  1424  4ff3 6484               	stz gf_sg
  1425  4ff5 b500               	lda 0,x
  1426  4ff7 8560               	sta rt_x
  1427  4ff9 b502               	lda 2,x
  1428  4ffb 8562               	sta rt_x+2
  1429  4ffd 1011               	bpl @a
  1430  4fff 38a90000e5608560...	+NEG32 rt_x
  1431  500e e684               	inc gf_sg
  1432                          @a:
  1433  5010 6466               	stz rt_y+2
  1434  5012 b738               	lda [a6],y
  1435  5014 1006               	bpl @b
  1436  5016 49ffff             	eor #$ffff
  1437  5019 1a                 	inc
  1438  501a e684               	inc gf_sg
  1439                          @b:
  1440  501c 8564               	sta rt_y
  1441  501e 20f600             	jsr rt_mulu32
  1442  5021 a20600             	ldx #6
  1443                          @c:
  1444  5024 b568               	lda rt_r,x
  1445  5026 95a0               	sta gf_q,x
  1446  5028 ca                 	dex
  1447  5029 ca                 	dex
  1448  502a 10f8               	bpl @c
  1449  502c a584               	lda gf_sg
  1450  502e 4a                 	lsr
  1451  502f 9013               	bcc @r
  1452  5031 a20000             	ldx #0				; Q = -Q
  1453  5034 38                 	sec
  1454                          @n:
  1455  5035 a90000             	lda #0
  1456  5038 f5a0               	sbc gf_q,x
  1457  503a 95a0               	sta gf_q,x
  1458  503c e8                 	inx
  1459  503d e8                 	inx
  1460  503e 8a                 	txa
  1461  503f 290800             	and #8
  1462  5042 f0f1               	beq @n
  1463                          @r:
  1464  5044 60                 	rts
  1465                          
  1466                          ; Q = the smaller (gf_mf = 0) or the larger (gf_mf = $8000) of Q and the 64 bits at X
  1467                          ; (signed)
  1468                          gf_mmq:
  1469  5045 20a350             	jsr gf_cmpq
  1470  5048 4596               	eor gf_mf
  1471  504a 1001               	bpl gf_ldq
  1472  504c 60                 	rts
  1473                          ; Q = the 64 bits at X (direct page)
  1474                          gf_ldq:
  1475  504d b500               	lda 0,x
  1476  504f 85a0               	sta gf_q
  1477  5051 b502               	lda 2,x
  1478  5053 85a2               	sta gf_q+2
  1479  5055 b504               	lda 4,x
  1480  5057 85a4               	sta gf_q+4
  1481  5059 b506               	lda 6,x
  1482  505b 85a6               	sta gf_q+6
  1483  505d 60                 	rts
  1484                          ; the 64 bits at X = Q
  1485                          gf_stq:
  1486  505e a5a0               	lda gf_q
  1487  5060 9500               	sta 0,x
  1488  5062 a5a2               	lda gf_q+2
  1489  5064 9502               	sta 2,x
  1490  5066 a5a4               	lda gf_q+4
  1491  5068 9504               	sta 4,x
  1492  506a a5a6               	lda gf_q+6
  1493  506c 9506               	sta 6,x
  1494  506e 60                 	rts
  1495                          ; Q = Q + the 64 bits at X
  1496                          gf_addq:
  1497  506f 18                 	clc
  1498  5070 a5a0               	lda gf_q
  1499  5072 7500               	adc 0,x
  1500  5074 85a0               	sta gf_q
  1501  5076 a5a2               	lda gf_q+2
  1502  5078 7502               	adc 2,x
  1503  507a 85a2               	sta gf_q+2
  1504  507c a5a4               	lda gf_q+4
  1505  507e 7504               	adc 4,x
  1506  5080 85a4               	sta gf_q+4
  1507  5082 a5a6               	lda gf_q+6
  1508  5084 7506               	adc 6,x
  1509  5086 85a6               	sta gf_q+6
  1510  5088 60                 	rts
  1511                          ; Q = Q - the 64 bits at X
  1512                          gf_subq:
  1513  5089 38                 	sec
  1514  508a a5a0               	lda gf_q
  1515  508c f500               	sbc 0,x
  1516  508e 85a0               	sta gf_q
  1517  5090 a5a2               	lda gf_q+2
  1518  5092 f502               	sbc 2,x
  1519  5094 85a2               	sta gf_q+2
  1520  5096 a5a4               	lda gf_q+4
  1521  5098 f504               	sbc 4,x
  1522  509a 85a4               	sta gf_q+4
  1523  509c a5a6               	lda gf_q+6
  1524  509e f506               	sbc 6,x
  1525  50a0 85a6               	sta gf_q+6
  1526  50a2 60                 	rts
  1527                          ; N set (and bit 15 of A) if Q < the 64 bits at X (signed)
  1528                          gf_cmpq:
  1529  50a3 38                 	sec
  1530  50a4 a5a0               	lda gf_q
  1531  50a6 f500               	sbc 0,x
  1532  50a8 a5a2               	lda gf_q+2
  1533  50aa f502               	sbc 2,x
  1534  50ac a5a4               	lda gf_q+4
  1535  50ae f504               	sbc 4,x
  1536  50b0 a5a6               	lda gf_q+6
  1537  50b2 f506               	sbc 6,x
  1538  50b4 5003               	bvc @v
  1539  50b6 490080             	eor #$8000
  1540                          @v:
  1541  50b9 60                 	rts
  1542                          ; Q = Q / 2 (signed)
  1543                          gf_asrq:
  1544  50ba a5a6               	lda gf_q+6
  1545  50bc c90080             	cmp #$8000
  1546  50bf 66a6               	ror gf_q+6
  1547  50c1 66a4               	ror gf_q+4
  1548  50c3 66a2               	ror gf_q+2
  1549  50c5 66a0               	ror gf_q
  1550  50c7 60                 	rts
  1551                          ; the 64 bits at D_yy(A6) (Y = yy) = the 64 bits at X (direct page)
  1552                          gf_xput:
  1553  50c8 a90400             	lda #4
  1554  50cb 8584               	sta gf_sg
  1555                          @l:
  1556  50cd b500               	lda 0,x
  1557  50cf 9738               	sta [a6],y
  1558  50d1 e8                 	inx
  1559  50d2 e8                 	inx
  1560  50d3 c8                 	iny
  1561  50d4 c8                 	iny
  1562  50d5 c684               	dec gf_sg
  1563  50d7 d0f4               	bne @l
  1564  50d9 60                 	rts
  1565                          ; the 64 bits at X (direct page) = the 64 bits at D_yy(A6) (Y = yy)
  1566                          gf_xget:
  1567  50da a90400             	lda #4
  1568  50dd 8584               	sta gf_sg
  1569                          @l:
  1570  50df b738               	lda [a6],y
  1571  50e1 9500               	sta 0,x
  1572  50e3 e8                 	inx
  1573  50e4 e8                 	inx
  1574  50e5 c8                 	iny
  1575  50e6 c8                 	iny
  1576  50e7 c684               	dec gf_sg
  1577  50e9 d0f4               	bne @l
  1578  50eb 60                 	rts
  1579                          
  1580                          ; the gradient's color at (D2, D3) -> D0 (a 4096 color pixel, not swapped: see the top).
  1581                          ; keeps everything else
  1582                          gradpix:
  1583  50ec a508               	lda d2
  1584  50ee 8560               	sta rt_x
  1585  50f0 a06807             	ldy #D_GDX
  1586  50f3 b738               	lda [a6],y
  1587  50f5 8564               	sta rt_y
  1588  50f7 203100             	jsr rt_muls16
  1589  50fa a56885a0a56a85a2   	+MOV32 rt_r,gf_q
  1590  5102 a50c               	lda d3
  1591  5104 8560               	sta rt_x
  1592  5106 a06a07             	ldy #D_GDY
  1593  5109 b738               	lda [a6],y
  1594  510b 8564               	sta rt_y
  1595  510d 203100             	jsr rt_muls16
  1596  5110 18a5a0656885a0a5...	+ADD32 rt_r,gf_q		; the value here (64 bits)
  1597  511d a5a2               	lda gf_q+2
  1598  511f c90080             	cmp #$8000
  1599  5122 a90000             	lda #0
  1600  5125 9001               	bcc @x
  1601  5127 3a                 	dec
  1602                          @x:
  1603  5128 85a4               	sta gf_q+4
  1604  512a 85a6               	sta gf_q+6
  1605  512c a20000             	ldx #0				; how far along from the start
  1606  512f a08407             	ldy #D_GMIN
  1607  5132 38                 	sec
  1608                          @s:
  1609  5133 b5a0               	lda gf_q,x
  1610  5135 f738               	sbc [a6],y
  1611  5137 95a0               	sta gf_q,x
  1612  5139 c8                 	iny
  1613  513a c8                 	iny
  1614  513b e8                 	inx
  1615  513c e8                 	inx
  1616  513d 8a                 	txa
  1617  513e 290800             	and #8
  1618  5141 f0f0               	beq @s
  1619  5143 a5a6               	lda gf_q+6
  1620  5145 1008               	bpl @p
  1621  5147 64a0               	stz gf_q
  1622  5149 64a2               	stz gf_q+2
  1623  514b 64a4               	stz gf_q+4
  1624  514d 64a6               	stz gf_q+6
  1625                          @p:
  1626  514f a20000             	ldx #0				; no further than the end
  1627  5152 a08c07             	ldy #D_GRANGE
  1628  5155 38                 	sec
  1629                          @c:
  1630  5156 b738               	lda [a6],y
  1631  5158 f5a0               	sbc gf_q,x
  1632  515a c8                 	iny
  1633  515b c8                 	iny
  1634  515c e8                 	inx
  1635  515d e8                 	inx
  1636  515e 8a                 	txa
  1637  515f 290800             	and #8
  1638  5162 f0f2               	beq @c
  1639  5164 b009               	bcs @q
  1640  5166 a08c07             	ldy #D_GRANGE
  1641  5169 a2a000             	ldx #gf_q
  1642  516c 20da50             	jsr gf_xget
  1643                          @q:
  1644  516f 6486               	stz gf_f			; the fraction, 0-256
  1645  5171 a07607             	ldy #D_GRNG16
  1646  5174 b738               	lda [a6],y
  1647  5176 f033               	beq @f
  1648  5178 8564               	sta rt_y
  1649  517a a07407             	ldy #D_GSHIFT			; shift right: then it's under 65536
  1650  517d b738               	lda [a6],y
  1651  517f aa                 	tax
  1652                          @sl:
  1653  5180 ca                 	dex
  1654  5181 300a               	bmi @sd
  1655  5183 46a6               	lsr gf_q+6
  1656  5185 66a4               	ror gf_q+4
  1657  5187 66a2               	ror gf_q+2
  1658  5189 66a0               	ror gf_q
  1659  518b 80f3               	bra @sl
  1660                          @sd:
  1661  518d a5a0               	lda gf_q			; (that, 16 bits) << 8 / the range
  1662  518f eb                 	xba
  1663  5190 aa                 	tax
  1664  5191 2900ff             	and #$ff00
  1665  5194 8560               	sta rt_x
  1666  5196 8a                 	txa
  1667  5197 29ff00             	and #$00ff
  1668  519a 8562               	sta rt_x+2
  1669  519c 206300             	jsr rt_divu16
  1670  519f a568               	lda rt_r
  1671  51a1 c90101             	cmp #257
  1672  51a4 9003               	bcc @fs
  1673  51a6 a90001             	lda #256
  1674                          @fs:
  1675  51a9 8586               	sta gf_f
  1676                          @f:
  1677                          	; the dither for this pixel
  1678  51ab a50c               	lda d3
  1679  51ad 290300             	and #3
  1680  51b0 0a                 	asl
  1681  51b1 0a                 	asl
  1682  51b2 8580               	sta gf_k
  1683  51b4 a508               	lda d2
  1684  51b6 290300             	and #3
  1685  51b9 0580               	ora gf_k
  1686  51bb aa                 	tax
  1687  51bc a90800             	lda #8				; no dither: round to the nearest level
  1688  51bf 8588               	sta gf_dt
  1689  51c1 a08207b73829ff00   	+LDDB D_NODITHER
  1690  51c9 d008               	bne @nd
  1691  51cb bd2252             	lda gf_bayer,x
  1692  51ce 29ff00             	and #$00ff
  1693  51d1 8588               	sta gf_dt
  1694                          @nd:
  1695                          	; each channel: start + (end - start) * f / 256, then 8 bits -> 4
  1696  51d3 6400               	stz d0				; the pixel
  1697  51d5 6402               	stz d0+2
  1698  51d7 a20000             	ldx #0
  1699                          @ch:
  1700  51da da                 	phx
  1701  51db 8a                 	txa
  1702  51dc 0a                 	asl
  1703  51dd 697c07             	adc #D_GDR
  1704  51e0 a8                 	tay
  1705  51e1 b738               	lda [a6],y
  1706  51e3 8560               	sta rt_x
  1707  51e5 a586               	lda gf_f
  1708  51e7 8564               	sta rt_y
  1709  51e9 203100             	jsr rt_muls16
  1710  51ec a569               	lda rt_r+1			; (asr 8, the low word)
  1711  51ee 8580               	sta gf_k
  1712  51f0 a301               	lda 1,s
  1713  51f2 18                 	clc
  1714  51f3 697807             	adc #D_GC1
  1715  51f6 a8                 	tay
  1716  51f7 b738               	lda [a6],y
  1717  51f9 29ff00             	and #$00ff
  1718  51fc 18                 	clc
  1719  51fd 6580               	adc gf_k
  1720  51ff 18                 	clc
  1721  5200 6588               	adc gf_dt			; dither
  1722  5202 4a                 	lsr
  1723  5203 4a                 	lsr
  1724  5204 4a                 	lsr
  1725  5205 4a                 	lsr
  1726  5206 c91000             	cmp #16
  1727  5209 9003               	bcc @cc
  1728  520b a90f00             	lda #15
  1729                          @cc:
  1730  520e 8580               	sta gf_k
  1731  5210 a500               	lda d0
  1732  5212 0a                 	asl
  1733  5213 0a                 	asl
  1734  5214 0a                 	asl
  1735  5215 0a                 	asl
  1736  5216 0580               	ora gf_k
  1737  5218 8500               	sta d0
  1738  521a fa                 	plx
  1739  521b e8                 	inx
  1740  521c e00300             	cpx #3
  1741  521f d0b9               	bne @ch
  1742  5221 60                 	rts
  1743                          gf_bayer:
  1744  5222 0008020a0c040e06...	!byte 0,8,2,10, 12,4,14,6, 3,11,1,9, 15,7,13,5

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
    37  5232 a02800b7388520c8...	+LDD32 D_CURLIN,a0
    38  523f a00200             	ldy #LNUM
    39  5242 b720               	lda [a0],y
    40  5244 c8                 	iny
    41  5245 c8                 	iny
    42  5246 3720               	and [a0],y
    43  5248 1a                 	inc				; DIRECT ($ffffffff)?
    44  5249 d006               	bne +
    45  524b a918004c591e       	+ERROR E_ID
    46  5251 204059             +	jsr df_peek
    47  5254 a2cc00             	ldx #TK_FN
    48  5257 c9cc00             	cmp #TK_FN
    49  525a f00e               	beq @ok
    50  525c a2c000             	ldx #TK_PROC
    51  525f c9c000             	cmp #TK_PROC
    52  5262 f006               	beq @ok
    53                          @sn:
    54  5264 a900004c591e       	+ERROR E_SN
    55                          @ok:
    56  526a 8618               	stx d6
    57  526c 641a               	stz d6+2
    58  526e e634d002e636       	+INC32 a5
    59  5274 d418               	pei (d6)
    60  5276 208d37             	jsr getname
    61  5279 68                 	pla
    62  527a 8518               	sta d6
    63  527c 641a               	stz d6+2
    64  527e c9c000             	cmp #TK_PROC
    65  5281 d007               	bne @k
    66  5283 a90500             	lda #K_PROC
    67  5286 851c               	sta d7
    68  5288 641e               	stz d7+2
    69                          @k:
    70  528a a51c               	lda d7
    71  528c 094000             	ora #$40
    72  528f 851c               	sta d7
    73  5291 d418               	pei (d6)
    74  5293 206a38             	jsr findvar
    75  5296 a5200522           	+TST32 a0
    76  529a f005               	beq @new
    77  529c 201839             	jsr vardata
    78  529f 800d               	bra @set
    79                          @new:
    80  52a1 a908008518a90000...	+LDI32 8,d6
    81  52ab 205539             	jsr newvar
    82                          @set:
    83  52ae 68                 	pla
    84  52af 8518               	sta d6
    85  52b1 641a               	stz d6+2
    86  52b3 a534               	lda a5				; the parameters, then = expression or the body
    87  52b5 8724               	sta [a1]
    88  52b7 a00200             	ldy #2
    89  52ba a536               	lda a5+2
    90  52bc 9724               	sta [a1],y
    91  52be a02800             	ldy #D_CURLIN
    92  52c1 b738               	lda [a6],y
    93  52c3 aa                 	tax
    94  52c4 c8                 	iny
    95  52c5 c8                 	iny
    96  52c6 b738               	lda [a6],y
    97  52c8 a00600             	ldy #6
    98  52cb 9724               	sta [a1],y
    99  52cd 88                 	dey
   100  52ce 88                 	dey
   101  52cf 8a                 	txa
   102  52d0 9724               	sta [a1],y
   103                          	; past the parameters
   104  52d2 204059             	jsr df_peek
   105  52d5 c92800             	cmp #'('
   106  52d8 d014               	bne @np
   107                          @pp:
   108  52da a73429ff00         	+GETC a5
   109  52df aa                 	tax
   110  52e0 e634d002e636       	+INC32 a5
   111  52e6 8a                 	txa
   112  52e7 f028               	beq @sn1
   113  52e9 c92900             	cmp #')'
   114  52ec d0ec               	bne @pp
   115                          @np:
   116  52ee 204059             	jsr df_peek
   117  52f1 c93d00             	cmp #'='
   118  52f4 d021               	bne @multi
   119  52f6 a518               	lda d6
   120  52f8 c9c000             	cmp #TK_PROC
   121  52fb f014               	beq @sn1
   122  52fd a5348520a5368522   	+MOV32 a5,a0			; one line: nothing to run here
   123  5305 205b10             	jsr skipstmt
   124  5308 a5208534a5228536   	+MOV32 a0,a5
   125  5310 60                 	rts
   126                          @sn1:
   127  5311 a900004c591e       	+ERROR E_SN
   128                          @multi:
   129                          	; running into a multi-line definition: go past its END FN / END PROC
   130  5317 a5348520a5368522   	+MOV32 a5,a0
   131  531f a02800b7388524c8...	+LDD32 D_CURLIN,a1
   132  532c 64146416           	+CLR32 d5			; block IF depth
   133  5330 205b10             	jsr skipstmt
   134                          @l:
   135  5333 20ad10             	jsr nextstmt
   136  5336 a500               	lda d0
   137  5338 3077               	bmi @df
   138  533a 204959             	jsr df_pk0
   139  533d c98a00             	cmp #TK_IF
   140  5340 f04a               	beq @if
   141  5342 c9a300             	cmp #TK_ENDIF
   142  5345 f057               	beq @endif
   143  5347 c98000             	cmp #TK_END
   144  534a d060               	bne @n
   145  534c a5140516           	+TST32 d5
   146  5350 d05a               	bne @n
   147  5352 a00100             	ldy #1
   148                          @e:
   149  5355 b720               	lda [a0],y
   150  5357 29ff00             	and #$00ff
   151  535a c8                 	iny
   152  535b c92000             	cmp #' '
   153  535e f0f5               	beq @e
   154  5360 c518               	cmp d6
   155  5362 d048               	bne @n
   156  5364 98                 	tya				; found: carry on after it
   157  5365 18                 	clc
   158  5366 6520               	adc a0
   159  5368 8534               	sta a5
   160  536a a522               	lda a0+2
   161  536c 690000             	adc #0
   162  536f 8536               	sta a5+2
   163  5371 a02800a5249738c8...	+STD32 a1,D_CURLIN
   164  537e a05800e220a90097...	+CLRDB D_SLIF
   165  5389 4cc91c             	jmp after_stmt
   166                          @if:
   167  538c 20932a             	jsr isblockif
   168  538f a500               	lda d0
   169  5391 d006               	bne @ie
   170  5393 e614d002e616       	+INC32 d5
   171                          @ie:
   172  5399 209d10             	jsr skipeol
   173  539c 8095               	bra @l
   174                          @endif:
   175  539e a5140516           	+TST32 d5
   176  53a2 f008               	beq @n
   177  53a4 a514d002c616c614   	+DEC32 d5
   178                          @n:
   179  53ac 205b10             	jsr skipstmt
   180  53af 8082               	bra @l
   181                          @df:
   182  53b1 a91b004c591e       	+ERROR E_DF
   183                          
   184                          ; the definition of FN/PROC D_NAME of kind D7 ($40 set) -> A1 = its data (pointer to the
   185                          ; parameters, line). If it hasn't been DEFined yet, it's looked for in the program
   186                          udef:
   187  53b7 206a38             	jsr findvar
   188  53ba a5200522           	+TST32 a0
   189  53be f003               	beq +
   190  53c0 4c1839             	jmp vardata
   191  53c3 d41ad418           +	+PUSH32 d6
   192  53c7 d41ed41c           	+PUSH32 d7
   193  53cb a9cc00             	lda #TK_FN
   194  53ce a61c               	ldx d7
   195  53d0 e04500             	cpx #$40+K_PROC
   196  53d3 d003               	bne +
   197  53d5 a9c000             	lda #TK_PROC
   198  53d8 8518               +	sta d6
   199  53da 641a               	stz d6+2
   200  53dc 18a5386900408524...	+LEAD D_SIZE,a1
   201                          @l:
   202  53eb a724               	lda [a1]
   203  53ed d012               	bne +
   204  53ef 68851c68851e       	+POP32 d7
   205  53f5 68851868851a       	+POP32 d6
   206  53fb a915004c591e       	+ERROR E_UF
   207  5401 18                 +	clc
   208  5402 a524               	lda a1
   209  5404 690600             	adc #LH
   210  5407 8520               	sta a0
   211  5409 a526               	lda a1+2
   212  540b 690000             	adc #0
   213  540e 8522               	sta a0+2
   214  5410 204959             	jsr df_pk0
   215  5413 c9b800             	cmp #TK_DEF
   216  5416 d018               	bne @nx
   217  5418 e620d002e622       	+INC32 a0
   218  541e 204959             	jsr df_pk0
   219  5421 c518               	cmp d6
   220  5423 d00b               	bne @nx
   221  5425 e620d002e622       	+INC32 a0
   222  542b 204959             	jsr df_pk0
   223  542e 800e               	bra @nm
   224                          @nx:
   225  5430 a724               	lda [a1]
   226  5432 18                 	clc
   227  5433 6524               	adc a1
   228  5435 8524               	sta a1
   229  5437 9002               	bcc +
   230  5439 e626               	inc a1+2
   231  543b 4ceb53             +	jmp @l
   232                          @nm:
   233                          	; the same name? (a3 = a0 - D_NAME, so [a3],y and [a6],y go side by side)
   234  543e 38                 	sec
   235  543f a520               	lda a0
   236  5441 e96000             	sbc #D_NAME
   237  5444 852c               	sta a3
   238  5446 a522               	lda a0+2
   239  5448 e90000             	sbc #0
   240  544b 852e               	sta a3+2
   241  544d a05e00b738         	+LDD D_NAMELEN
   242  5452 18                 	clc
   243  5453 696000             	adc #D_NAME
   244  5456 858e               	sta df_t
   245  5458 a06000             	ldy #D_NAME
   246                          @c:
   247  545b b72c               	lda [a3],y
   248  545d 5738               	eor [a6],y
   249  545f 29ff00             	and #$00ff
   250  5462 d0cc               	bne @nx
   251  5464 c8                 	iny
   252  5465 c48e               	cpy df_t
   253  5467 d0f2               	bne @c
   254  5469 98                 	tya
   255  546a 18                 	clc
   256  546b 652c               	adc a3
   257  546d 8520               	sta a0
   258  546f a52e               	lda a3+2
   259  5471 690000             	adc #0
   260  5474 8522               	sta a0+2
   261  5476 a72029ff00         	+GETC a0			; the name has to end here
   262  547b 8500               	sta d0
   263  547d 201610             	jsr isalpha
   264  5480 90ae               	bcc @nx
   265  5482 a72029ff00         	+GETC a0
   266  5487 8500               	sta d0
   267  5489 203010             	jsr isdigit
   268  548c 90a2               	bcc @nx
   269                          	; and have the same type
   270  548e a72029ff00         	+GETC a0
   271  5493 a20400             	ldx #K_STR
   272  5496 c92400             	cmp #'$'
   273  5499 f015               	beq @s3
   274  549b a20100             	ldx #K_INT
   275  549e c92500             	cmp #'%'
   276  54a1 f00d               	beq @s3
   277  54a3 a20200             	ldx #K_LONG
   278  54a6 c92600             	cmp #'&'
   279  54a9 f005               	beq @s3
   280  54ab a20300             	ldx #K_FLT
   281  54ae 8006               	bra @s4
   282                          @s3:
   283  54b0 e620d002e622       	+INC32 a0			; past the suffix
   284                          @s4:
   285  54b6 a518               	lda d6
   286  54b8 c9c000             	cmp #TK_PROC
   287  54bb d008               	bne @s5
   288  54bd e00300             	cpx #K_FLT			; a PROC name has no suffix
   289  54c0 d00b               	bne @nx2
   290  54c2 a20500             	ldx #K_PROC
   291                          @s5:
   292  54c5 8a                 	txa
   293  54c6 094000             	ora #$40
   294  54c9 c51c               	cmp d7
   295  54cb f003               	beq +
   296                          @nx2:
   297  54cd 4c3054             	jmp @nx
   298                          +	; found: remember it
   299  54d0 d422d420           	+PUSH32 a0
   300  54d4 d426d424           	+PUSH32 a1
   301  54d8 a908008518a90000...	+LDI32 8,d6
   302  54e2 205539             	jsr newvar
   303  54e5 68852868852a       	+POP32 a2
   304  54eb 688520688522       	+POP32 a0
   305  54f1 a520               	lda a0
   306  54f3 8724               	sta [a1]
   307  54f5 a00200             	ldy #2
   308  54f8 a522               	lda a0+2
   309  54fa 9724               	sta [a1],y
   310  54fc c8                 	iny
   311  54fd c8                 	iny
   312  54fe a528               	lda a2
   313  5500 9724               	sta [a1],y
   314  5502 c8                 	iny
   315  5503 c8                 	iny
   316  5504 a52a               	lda a2+2
   317  5506 9724               	sta [a1],y
   318  5508 68851c68851e       	+POP32 d7
   319  550e 68851868851a       	+POP32 d6
   320  5514 60                 	rts
   321                          
   322                          ; FNname[(arg, ...)]: a user function
   323                          fn_user:
   324  5515 208d37             	jsr getname
   325  5518 a51c               	lda d7
   326  551a 094000             	ora #$40
   327  551d 851c               	sta d7
   328  551f a90100             	lda #1
   329  5522 801a               	bra df_uc
   330                          
   331                          ; PROCname[(arg, ...)]: run a procedure
   332                          st_proc:
   333  5524 208d37             	jsr getname
   334  5527 a51c               	lda d7
   335  5529 c90300             	cmp #K_FLT			; no suffix
   336  552c f006               	beq +
   337  552e a900004c591e       	+ERROR E_SN
   338  5534 a94500             +	lda #$40+K_PROC
   339  5537 851c               	sta d7
   340  5539 641e               	stz d7+2
   341  553b a90200             	lda #2
   342                          df_uc:
   343  553e 8514               	sta d5
   344  5540 6416               	stz d5+2
   345                          	; fall into ucall
   346                          
   347                          ; call FN/PROC D_NAME (kind D7, $40 set; D5 = 1 FN, 2 PROC), A5 at its arguments
   348                          ucall:
   349  5542 d414               	pei (d5)
   350  5544 20b753             	jsr udef			; -> A1
   351  5547 68                 	pla
   352  5548 8514               	sta d5
   353  554a 3b                 	tsc				; the frame
   354  554b 38                 	sec
   355  554c e98802             	sbc #FN_XSIZE
   356  554f 1b                 	tcs
   357  5550 207758             	jsr df_setfp
   358  5553 a0d001             	ldy #FN_TYPE
   359  5556 a514               	lda d5
   360  5558 9780               	sta [df_fp],y
   361  555a a00400             	ldy #FN_CNT
   362  555d a90000             	lda #0
   363  5560 9780               	sta [df_fp],y
   364  5562 a51c               	lda d7
   365  5564 293f00             	and #$3f
   366  5567 a00600             	ldy #FN_KIND
   367  556a 9780               	sta [df_fp],y
   368  556c a23400             	ldx #a5
   369  556f a00800             	ldy #FN_CALLER
   370  5572 20a158             	jsr df_putl
   371  5575 a00400             	ldy #4
   372  5578 b724               	lda [a1],y
   373  557a 8540               	sta t0
   374  557c c8                 	iny
   375  557d c8                 	iny
   376  557e b724               	lda [a1],y
   377  5580 8542               	sta t0+2
   378  5582 a24000             	ldx #t0
   379  5585 a0d401             	ldy #FN_LINE
   380  5588 20a158             	jsr df_putl
   381  558b a724               	lda [a1]			; the definition
   382  558d 8534               	sta a5
   383  558f a00200             	ldy #2
   384  5592 b724               	lda [a1],y
   385  5594 8536               	sta a5+2
   386                          	; the parameter names
   387  5596 204059             	jsr df_peek
   388  5599 c92800             	cmp #'('
   389  559c d064               	bne @np
   390  559e e634d002e636       	+INC32 a5
   391                          @pl:
   392  55a4 208558             	jsr df_cnt
   393  55a7 c90800             	cmp #FN_MAX
   394  55aa b078               	bcs @sn
   395  55ac 208d37             	jsr getname
   396  55af 207758             	jsr df_setfp
   397  55b2 208558             	jsr df_cnt
   398  55b5 208b58             	jsr df_ent			; A0 = the entry
   399  55b8 a05e00b738         	+LDD D_NAMELEN
   400  55bd eb                 	xba				; kind.b, namelen.b
   401  55be 051c               	ora d7
   402  55c0 a00400             	ldy #4
   403  55c3 9720               	sta [a0],y
   404  55c5 a05e00b738         	+LDD D_NAMELEN			; the name (padded to even: the pad is before the data)
   405  55ca 18                 	clc
   406  55cb 696000             	adc #D_NAME
   407  55ce 858e               	sta df_t
   408  55d0 18                 	clc
   409  55d1 a520               	lda a0
   410  55d3 69a6ff             	adc #6-D_NAME
   411  55d6 852c               	sta a3
   412  55d8 642e               	stz a3+2
   413  55da a06000             	ldy #D_NAME
   414  55dd b738               -	lda [a6],y
   415  55df 972c               	sta [a3],y
   416  55e1 c8                 	iny
   417  55e2 c8                 	iny
   418  55e3 c48e               	cpy df_t
   419  55e5 90f6               	bcc -
   420  55e7 208558             	jsr df_cnt
   421  55ea 1a                 	inc
   422  55eb 9780               	sta [df_fp],y
   423  55ed 204059             	jsr df_peek
   424  55f0 aa                 	tax
   425  55f1 e634d002e636       	+INC32 a5
   426  55f7 8a                 	txa
   427  55f8 c92c00             	cmp #','
   428  55fb f0a7               	beq @pl
   429  55fd c92900             	cmp #')'
   430  5600 d022               	bne @sn
   431                          @np:
   432  5602 a0d201             	ldy #FN_MULTI
   433  5605 a90000             	lda #0
   434  5608 9780               	sta [df_fp],y
   435  560a 204059             	jsr df_peek
   436  560d c93d00             	cmp #'='
   437  5610 d01e               	bne @mul
   438  5612 a0d001             	ldy #FN_TYPE
   439  5615 b780               	lda [df_fp],y
   440  5617 c90200             	cmp #2
   441  561a f008               	beq @sn
   442  561c e634d002e636       	+INC32 a5
   443  5622 8014               	bra @ex
   444                          @sn:
   445  5624 a900004c591e       	+ERROR E_SN
   446                          @tm:
   447  562a a903004c591e       	+ERROR E_TM
   448                          @mul:
   449  5630 a90100             	lda #1				; the body starts after the DEF statement
   450  5633 a0d201             	ldy #FN_MULTI
   451  5636 9780               	sta [df_fp],y
   452                          @ex:
   453  5638 a23400             	ldx #a5
   454  563b a00c00             	ldy #FN_EXPR
   455  563e 20a158             	jsr df_putl
   456                          	; the arguments, worked out where the function is used
   457  5641 a23400             	ldx #a5
   458  5644 a00800             	ldy #FN_CALLER
   459  5647 20ac58             	jsr df_getl
   460  564a 208558             	jsr df_cnt
   461  564d d003               	bne +
   462  564f 4cd756             	jmp @go
   463  5652 a92800850020fb0f   +	+EXPECT '('
   464  565a a90000             	lda #0
   465                          @al:
   466  565d 48                 	pha				; the argument's number
   467  565e 20123e             	jsr eval
   468  5661 207258             	jsr df_setfp2
   469  5664 a301               	lda 1,s
   470  5666 208b58             	jsr df_ent			; A0 = the parameter
   471  5669 a00400             	ldy #4
   472  566c b720               	lda [a0],y
   473  566e 29ff00             	and #$00ff
   474  5671 851c               	sta d7
   475  5673 641e               	stz d7+2
   476  5675 201839             	jsr vardata			; A1 = the parameter's data
   477  5678 a90000             	lda #0				; (a fresh parameter: nothing to free)
   478  567b a00600             	ldy #6
   479  567e 9724               -	sta [a1],y
   480  5680 88                 	dey
   481  5681 88                 	dey
   482  5682 10fa               	bpl -
   483  5684 a51c               	lda d7
   484  5686 c90400             	cmp #K_STR
   485  5689 d029               	bne @an
   486  568b a08000b738         	+LDD D_VA
   487  5690 c90300             	cmp #T_STR
   488  5693 d095               	bne @tm
   489  5695 38                 	sec				; strings are passed as they are
   490  5696 a524               	lda a1
   491  5698 e98400             	sbc #D_VA+4
   492  569b 852c               	sta a3
   493  569d a526               	lda a1+2
   494  569f e90000             	sbc #0
   495  56a2 852e               	sta a3+2
   496  56a4 a08400             	ldy #D_VA+4
   497  56a7 b738               -	lda [a6],y
   498  56a9 972c               	sta [a3],y
   499  56ab c8                 	iny
   500  56ac c8                 	iny
   501  56ad c08c00             	cpy #D_VA+12
   502  56b0 d0f5               	bne -
   503  56b2 8003               	bra @ad
   504                          @an:
   505  56b4 20153d             	jsr assign
   506                          @ad:
   507  56b7 207258             	jsr df_setfp2
   508  56ba 68                 	pla
   509  56bb 1a                 	inc
   510  56bc a00400             	ldy #FN_CNT
   511  56bf d780               	cmp [df_fp],y
   512  56c1 f00c               	beq @ae
   513  56c3 48                 	pha
   514  56c4 a92c00850020fb0f   	+EXPECT ','
   515  56cc 68                 	pla
   516  56cd 808e               	bra @al
   517                          @ae:
   518  56cf a92900850020fb0f   	+EXPECT ')'
   519                          @go:
   520  56d7 207758             	jsr df_setfp
   521  56da a01407b7388540c8...	+LDD32 D_FNFRAME,t0
   522  56e7 a24000             	ldx #t0
   523  56ea a00000             	ldy #FN_PREV
   524  56ed 20a158             	jsr df_putl
   525  56f0 a01407a5809738c8...	+STD32 df_fp,D_FNFRAME
   526  56fd a23400             	ldx #a5
   527  5700 a00800             	ldy #FN_CALLER
   528  5703 20a158             	jsr df_putl
   529  5706 a0d201             	ldy #FN_MULTI
   530  5709 b780               	lda [df_fp],y
   531  570b d01c               	bne @body
   532                          	; one line: the expression
   533  570d a23400             	ldx #a5
   534  5710 a00c00             	ldy #FN_EXPR
   535  5713 20ac58             	jsr df_getl
   536  5716 20123e             	jsr eval
   537  5719 204059             	jsr df_peek			; the definition has to end there
   538  571c f008               	beq +
   539  571e c93a00             	cmp #':'
   540  5721 f003               	beq +
   541  5723 82fefe             	brl @sn
   542  5726 82a700             +	brl @end
   543                          @body:
   544                          	; run the body like a program, until RETURN value or END PROC
   545  5729 a90000             	lda #0
   546  572c 20f158             	jsr df_xfer			; save the caller's state
   547  572f 200028             	jsr pushframe
   548  5732 a90500             	lda #F_CALL
   549  5735 a00000             	ldy #FR_TYPE
   550  5738 9720               	sta [a0],y
   551  573a 207758             	jsr df_setfp
   552  573d a06007a5809738c8...	+STD32 df_fp,D_CALLFR
   553  574a a22000             	ldx #D_TMPPTR			; the caller's temporaries stay put
   554  574d a05807             	ldy #D_TMPBASE
   555  5750 20b758             	jsr df_dd
   556  5753 a21c00             	ldx #D_STRTOP			; and so do the strings it can see
   557  5756 a05c07             	ldy #D_GCFLOOR
   558  5759 20b758             	jsr df_dd
   559  575c a24000             	ldx #t0
   560  575f a0d401             	ldy #FN_LINE
   561  5762 20ac58             	jsr df_getl
   562  5765 a02800a5409738c8...	+STD32 t0,D_CURLIN
   563  5772 a23400             	ldx #a5
   564  5775 a00c00             	ldy #FN_EXPR
   565  5778 20ac58             	jsr df_getl
   566  577b a05800e220a90097...	+CLRDB D_SLIF
   567  5786 206258             	jsr @run			; comes back at RETURN value / END PROC
   568  5789 207758             	jsr df_setfp
   569  578c a90100             	lda #1
   570  578f 20f158             	jsr df_xfer			; and put it back
   571                          	; string parameters given new values in the body own heap blocks: let them go
   572  5792 a00400             	ldy #FN_CNT
   573  5795 b780               	lda [df_fp],y
   574  5797 850c               	sta d3
   575  5799 18                 	clc
   576  579a a580               	lda df_fp
   577  579c 691000             	adc #FN_ENT
   578  579f 8520               	sta a0
   579  57a1 6422               	stz a0+2
   580                          @fp:
   581  57a3 c60c               	dec d3
   582  57a5 3029               	bmi @end
   583  57a7 a00400             	ldy #4
   584  57aa b720               	lda [a0],y
   585  57ac 29ff00             	and #$00ff
   586  57af c90400             	cmp #K_STR
   587  57b2 d012               	bne @fx
   588  57b4 d40c               	pei (d3)
   589  57b6 d420               	pei (a0)
   590  57b8 201839             	jsr vardata
   591  57bb 203a80             	jsr freestr
   592  57be 68                 	pla
   593  57bf 8520               	sta a0
   594  57c1 6422               	stz a0+2
   595  57c3 68                 	pla
   596  57c4 850c               	sta d3
   597                          @fx:
   598  57c6 18                 	clc
   599  57c7 a520               	lda a0
   600  57c9 693800             	adc #FN_ESIZE
   601  57cc 8520               	sta a0
   602  57ce 80d3               	bra @fp
   603                          @end:
   604  57d0 207758             	jsr df_setfp
   605  57d3 a24000             	ldx #t0
   606  57d6 a00000             	ldy #FN_PREV
   607  57d9 20ac58             	jsr df_getl
   608  57dc a01407a5409738c8...	+STD32 t0,D_FNFRAME
   609  57e9 a23400             	ldx #a5
   610  57ec a00800             	ldy #FN_CALLER
   611  57ef 20ac58             	jsr df_getl
   612  57f2 a00600             	ldy #FN_KIND
   613  57f5 b780               	lda [df_fp],y
   614  57f7 851c               	sta d7
   615  57f9 641e               	stz d7+2
   616  57fb a0d001             	ldy #FN_TYPE
   617  57fe b780               	lda [df_fp],y
   618  5800 8514               	sta d5
   619  5802 6416               	stz d5+2
   620  5804 3b                 	tsc				; drop the frame
   621  5805 18                 	clc
   622  5806 698802             	adc #FN_XSIZE
   623  5809 1b                 	tcs
   624  580a a514               	lda d5
   625  580c c90200             	cmp #2
   626  580f f04a               	beq @rts			; a PROC gives nothing back
   627                          	; the result as the function's type
   628  5811 a08000b738         	+LDD D_VA
   629  5816 a61c               	ldx d7
   630  5818 e00400             	cpx #K_STR
   631  581b d006               	bne @rn
   632  581d c90300             	cmp #T_STR
   633  5820 d03a               	bne @tm2
   634  5822 60                 	rts
   635                          @rn:
   636  5823 c90300             	cmp #T_STR
   637  5826 f034               	beq @tm2
   638  5828 18a5386980008520...	+LEAD D_VA,a0
   639  5837 a51c               	lda d7
   640  5839 c90300             	cmp #K_FLT
   641  583c d003               	bne +
   642  583e 4c8b77             	jmp toflt
   643  5841 d41c               +	pei (d7)
   644  5843 203377             	jsr toint
   645  5846 68                 	pla
   646  5847 c90100             	cmp #K_INT
   647  584a d00f               	bne @rts
   648  584c a90000             	lda #0				; 32 bits
   649  584f a606               	ldx d1+2
   650  5851 1001               	bpl +
   651  5853 3a                 	dec
   652  5854 8500               +	sta d0
   653  5856 8502               	sta d0+2
   654  5858 4c0083             	jmp setint
   655                          @rts:
   656  585b 60                 	rts
   657                          @tm2:
   658  585c a903004c591e       	+ERROR E_TM
   659                          @run:
   660  5862 3b                 	tsc				; each statement in the body starts from here
   661  5863 a05407             	ldy #D_STMTSP
   662  5866 9738               	sta [a6],y
   663  5868 c8                 	iny
   664  5869 c8                 	iny
   665  586a a90000             	lda #0
   666  586d 9738               	sta [a6],y
   667  586f 4c851b             	jmp newstmt
   668                          
   669                          ; df_fp = the frame of the call being set up: called from ucall with nothing else on the
   670                          ; stack (df_setfp), or with one word on it (df_setfp2)
   671                          df_setfp2:
   672  5872 a90500             	lda #5
   673  5875 8003               	bra +
   674                          df_setfp:
   675  5877 a90300             	lda #3
   676  587a 8580               +	sta df_fp
   677  587c 3b                 	tsc
   678  587d 18                 	clc
   679  587e 6580               	adc df_fp
   680  5880 8580               	sta df_fp
   681  5882 6482               	stz df_fp+2
   682  5884 60                 	rts
   683                          
   684                          ; A = FN_CNT of the frame at df_fp (Z set if 0; Y = FN_CNT)
   685                          df_cnt:
   686  5885 a00400             	ldy #FN_CNT
   687  5888 b780               	lda [df_fp],y
   688  588a 60                 	rts
   689                          
   690                          ; A = a parameter's number -> A0 = its entry in the frame at df_fp
   691                          df_ent:
   692  588b 0a                 	asl
   693  588c 0a                 	asl
   694  588d 0a                 	asl
   695  588e 858e               	sta df_t			; * 8
   696  5890 0a                 	asl
   697  5891 0a                 	asl
   698  5892 0a                 	asl				; * 64
   699  5893 38                 	sec
   700  5894 e58e               	sbc df_t			; * 56
   701  5896 18                 	clc
   702  5897 691000             	adc #FN_ENT
   703  589a 6580               	adc df_fp
   704  589c 8520               	sta a0
   705  589e 6422               	stz a0+2
   706  58a0 60                 	rts
   707                          
   708                          ; the long at frame offset Y = the direct page long at X / the other way round
   709                          df_putl:
   710  58a1 b500               	lda 0,x
   711  58a3 9780               	sta [df_fp],y
   712  58a5 c8                 	iny
   713  58a6 c8                 	iny
   714  58a7 b502               	lda 2,x
   715  58a9 9780               	sta [df_fp],y
   716  58ab 60                 	rts
   717                          df_getl:
   718  58ac b780               	lda [df_fp],y
   719  58ae 9500               	sta 0,x
   720  58b0 c8                 	iny
   721  58b1 c8                 	iny
   722  58b2 b780               	lda [df_fp],y
   723  58b4 9502               	sta 2,x
   724  58b6 60                 	rts
   725                          
   726                          ; the long at D_x(A6) (X = x) to D_y(A6) (Y = y)
   727                          df_dd:
   728  58b7 848e               	sty df_t
   729  58b9 9b                 	txy
   730  58ba b738               	lda [a6],y
   731  58bc aa                 	tax
   732  58bd c8                 	iny
   733  58be c8                 	iny
   734  58bf b738               	lda [a6],y
   735  58c1 a48e               	ldy df_t
   736  58c3 c8                 	iny
   737  58c4 c8                 	iny
   738  58c5 9738               	sta [a6],y
   739  58c7 88                 	dey
   740  58c8 88                 	dey
   741  58c9 8a                 	txa
   742  58ca 9738               	sta [a6],y
   743  58cc 60                 	rts
   744                          
   745                          ; what a multi-line call saves: D_xxx offset, frame offset, bytes
   746                          df_xtab:
   747  58cd 2800d8010800       	!word D_CURLIN, FN_SCURL, 8	; D_CURLIN, D_STMT
   748  58d3 5407e0011000       	!word D_STMTSP, FN_SSP, 16	; D_STMTSP, D_TMPBASE, D_GCFLOOR, D_CALLFR
   749  58d9 5800f0010100       	!word D_SLIF, FN_SSLIF, 1
   750  58df 4800f4013800       	!word 72, FN_SAVE1, 56
   751  58e5 c0002c023000       	!word D_SWVAL, FN_SAVE2, 48
   752  58eb 18075c022c00       	!word D_UFMT, FN_SAVE3, 44
   753                          df_xend:
   754                          
   755                          ; A = 0: copy the caller's state (df_xtab) into the frame at df_fp; A <> 0: put it back
   756                          df_xfer:
   757  58f1 858c               	sta df_dir
   758  58f3 a20000             	ldx #0
   759                          @e:
   760  58f6 18                 	clc
   761  58f7 a538               	lda a6
   762  58f9 7dcd58             	adc df_xtab,x
   763  58fc 8584               	sta df_src
   764  58fe a53a               	lda a6+2
   765  5900 690000             	adc #0
   766  5903 8586               	sta df_src+2
   767  5905 18                 	clc
   768  5906 a580               	lda df_fp
   769  5908 7dcf58             	adc df_xtab+2,x
   770  590b 8588               	sta df_dst
   771  590d 648a               	stz df_dst+2
   772  590f a58c               	lda df_dir
   773  5911 f010               	beq @c
   774  5913 a584               	lda df_src			; the other way round
   775  5915 a488               	ldy df_dst
   776  5917 8588               	sta df_dst
   777  5919 8484               	sty df_src
   778  591b a586               	lda df_src+2
   779  591d a48a               	ldy df_dst+2
   780  591f 858a               	sta df_dst+2
   781  5921 8486               	sty df_src+2
   782                          @c:
   783  5923 bcd158             	ldy df_xtab+4,x
   784  5926 e220               	+A8
   785  5928 88                 -	dey
   786  5929 b784               	lda [df_src],y
   787  592b 9788               	sta [df_dst],y
   788  592d c00000             	cpy #0
   789  5930 d0f6               	bne -
   790  5932 c220               	+A16
   791  5934 8a                 	txa
   792  5935 18                 	clc
   793  5936 690600             	adc #6
   794  5939 aa                 	tax
   795  593a e02400             	cpx #df_xend-df_xtab
   796  593d d0b7               	bne @e
   797  593f 60                 	rts
   798                          
   799                          ; peek, with A = the character (high byte 0, Z set if it's 0)
   800                          df_peek:
   801  5940 20ea0f             	jsr peek
   802  5943 a500               	lda d0
   803  5945 29ff00             	and #$00ff
   804  5948 60                 	rts
   805                          
   806                          ; peeka0, the same way
   807                          df_pk0:
   808  5949 20ea10             	jsr peeka0
   809  594c a500               	lda d0
   810  594e 29ff00             	and #$00ff
   811  5951 60                 	rts
   812                          
   813                          ; ---------------------------------------------------------------- SWAP, MID$ =
   814                          
   815                          ; SWAP var, var (the same type)
   816                          st_swap:
   817  5952 207a3b             	jsr target
   818  5955 d426d424           	+PUSH32 a1
   819  5959 d41c               	pei (d7)
   820  595b a92c00850020fb0f   	+EXPECT ','
   821  5963 207a3b             	jsr target
   822  5966 68                 	pla
   823  5967 8518               	sta d6
   824  5969 68852868852a       	+POP32 a2
   825  596f a518               	lda d6
   826  5971 c51c               	cmp d7
   827  5973 d07c               	bne @tm
   828  5975 a61c               	ldx d7
   829  5977 bd3839             	lda ksize,x
   830  597a 29ff00             	and #$00ff
   831  597d aa                 	tax
   832  597e a00000             	ldy #0
   833                          @s:
   834  5981 b724               	lda [a1],y
   835  5983 48                 	pha
   836  5984 b728               	lda [a2],y
   837  5986 9724               	sta [a1],y
   838  5988 68                 	pla
   839  5989 9728               	sta [a2],y
   840  598b c8                 	iny
   841  598c c8                 	iny
   842  598d ca                 	dex
   843  598e ca                 	dex
   844  598f d0f0               	bne @s
   845  5991 a51c               	lda d7
   846  5993 c90400             	cmp #K_STR
   847  5996 d058               	bne @r
   848                          	; the heap blocks know who owns them
   849  5998 a5248520a5268522   	+MOV32 a1,a0
   850  59a0 a528852ca52a852e   	+MOV32 a2,a3
   851  59a8 20bb59             	jsr @own
   852  59ab a5288520a52a8522   	+MOV32 a2,a0
   853  59b3 a524852ca526852e   	+MOV32 a1,a3
   854                          @own:					; A0 now holds what A3 had
   855  59bb a720               	lda [a0]
   856  59bd 8530               	sta a4
   857  59bf a00200             	ldy #2
   858  59c2 b720               	lda [a0],y
   859  59c4 8532               	sta a4+2
   860  59c6 0530               	ora a4
   861  59c8 f026               	beq @r
   862  59ca 38a530e908008530...	+SUBI32 8,a4
   863  59d9 a730               	lda [a4]
   864  59db c52c               	cmp a3
   865  59dd d011               	bne @r
   866  59df a00200             	ldy #2
   867  59e2 b730               	lda [a4],y
   868  59e4 c52e               	cmp a3+2
   869  59e6 d008               	bne @r
   870  59e8 a520               	lda a0
   871  59ea 8730               	sta [a4]
   872  59ec a522               	lda a0+2
   873  59ee 9730               	sta [a4],y
   874                          @r:
   875  59f0 60                 	rts
   876                          @tm:
   877  59f1 a903004c591e       	+ERROR E_TM
   878                          
   879                          ; evalint, which has to fit in 32 bits (D0 = 0) -> D1
   880                          df_eint:
   881  59f7 206982             	jsr evalint
   882  59fa a5000502           	+TST32 d0
   883  59fe d001               	bne df_fc
   884  5a00 60                 	rts
   885                          df_fc:
   886  5a01 a906004c591e       	+ERROR E_FC
   887                          
   888                          ; MID$(var$, start [, n]) = string: replace characters (the length doesn't change)
   889                          st_midset:
   890  5a07 a92800850020fb0f   	+EXPECT '('
   891  5a0f 207a3b             	jsr target
   892  5a12 a51c               	lda d7
   893  5a14 c90400             	cmp #K_STR
   894  5a17 f006               	beq +
   895  5a19 a903004c591e       	+ERROR E_TM
   896  5a1f d426d424           +	+PUSH32 a1
   897  5a23 a92c00850020fb0f   	+EXPECT ','
   898  5a2b 20f759             	jsr df_eint
   899  5a2e a5040506           	+TST32 d1
   900  5a32 f0cd               	beq df_fc
   901  5a34 d406d404           	+PUSH32 d1
   902  5a38 a9ffff8504a90000...	+LDI32 65535,d1
   903  5a42 204059             	jsr df_peek
   904  5a45 c92c00             	cmp #','
   905  5a48 d009               	bne @nn
   906  5a4a e634d002e636       	+INC32 a5
   907  5a50 20f759             	jsr df_eint
   908                          @nn:
   909  5a53 d406d404           	+PUSH32 d1
   910  5a57 a92900850020fb0f   	+EXPECT ')'
   911  5a5f a93d00850020fb0f   	+EXPECT '='
   912  5a67 205882             	jsr evalstr
   913  5a6a 68850868850a       	+POP32 d2			; n
   914  5a70 688504688506       	+POP32 d1			; start
   915  5a76 688524688526       	+POP32 a1			; the variable
   916  5a7c a00400             	ldy #4				; its length
   917  5a7f b724               	lda [a1],y
   918  5a81 850c               	sta d3
   919  5a83 c8                 	iny
   920  5a84 c8                 	iny
   921  5a85 b724               	lda [a1],y
   922  5a87 850e               	sta d3+2
   923  5a89 a50ec506d004a50c...	+CMP32 d1,d3
   924  5a93 b003               	bcs +
   925  5a95 4c015a             	jmp df_fc
   926  5a98 38a50ce504850ca5...+	+SUB32 d1,d3
   927  5aa5 e60cd002e60e       	+INC32 d3			; room from start to the end
   928  5aab a08800b7388500c8...	+LDD32 D_VA+8,d0
   929  5ab8 a502c50ad004a500...	+CMP32 d2,d0
   930  5ac2 9008               	bcc +
   931  5ac4 a5088500a50a8502   	+MOV32 d2,d0
   932  5acc a502c50ed004a500...+	+CMP32 d3,d0
   933  5ad6 9008               	bcc +
   934  5ad8 a50c8500a50e8502   	+MOV32 d3,d0
   935  5ae0 a724               +	lda [a1]
   936  5ae2 18                 	clc
   937  5ae3 6504               	adc d1
   938  5ae5 aa                 	tax
   939  5ae6 a00200             	ldy #2
   940  5ae9 b724               	lda [a1],y
   941  5aeb 6506               	adc d1+2
   942  5aed 8526               	sta a1+2
   943  5aef 8624               	stx a1
   944  5af1 a524d002c626c624   	+DEC32 a1
   945  5af9 a08400b7388520c8...	+LDD32 D_VA+4,a0
   946  5b06 4c095b             	jmp movebytes
   947                          
   948                          ; copy D0 bytes from A0 to A1, the right way round if they overlap
   949                          movebytes:
   950  5b09 a5000502           	+TST32 d0
   951  5b0d f06d               	beq @r
   952  5b0f a526c522d004a524...	+CMP32 a0,a1
   953  5b19 b003               	bcs +
   954  5b1b 4cf57d             	jmp copyb
   955  5b1e f05c               +	beq @r
   956  5b20 18a52065008520a5...	+ADD32 d0,a0
   957  5b2d 18a52465008524a5...	+ADD32 d0,a1
   958                          @c:					; backwards, up to 32K at a time
   959  5b3a a500               	lda d0
   960  5b3c a602               	ldx d0+2
   961  5b3e f003               	beq +
   962  5b40 a90080             	lda #$8000
   963  5b43 8590               +	sta df_n
   964  5b45 38                 	sec
   965  5b46 a520               	lda a0
   966  5b48 e590               	sbc df_n
   967  5b4a 8520               	sta a0
   968  5b4c b002               	bcs +
   969  5b4e c622               	dec a0+2
   970  5b50 38                 +	sec
   971  5b51 a524               	lda a1
   972  5b53 e590               	sbc df_n
   973  5b55 8524               	sta a1
   974  5b57 b002               	bcs +
   975  5b59 c626               	dec a1+2
   976  5b5b 38                 +	sec
   977  5b5c a500               	lda d0
   978  5b5e e590               	sbc df_n
   979  5b60 8500               	sta d0
   980  5b62 b002               	bcs +
   981  5b64 c602               	dec d0+2
   982  5b66 a490               +	ldy df_n
   983  5b68 e220               	+A8
   984  5b6a 88                 -	dey
   985  5b6b b720               	lda [a0],y
   986  5b6d 9724               	sta [a1],y
   987  5b6f c00000             	cpy #0
   988  5b72 d0f6               	bne -
   989  5b74 c220               	+A16
   990  5b76 a5000502           	+TST32 d0
   991  5b7a d0be               	bne @c
   992                          @r:
   993  5b7c 60                 	rts
   994                          
   995                          ; ELSEIF reached by running: the end of a THEN part, go past ENDIF
   996                          st_elseif:
   997  5b7d a90100             	lda #1
   998  5b80 8518               	sta d6
   999  5b82 641a               	stz d6+2
  1000  5b84 4c042a             	jmp skipblock
  1001                          
  1002                          ; ---------------------------------------------------------------- ON ERROR, RESUME, ERROR
  1003                          
  1004                          ; ON ERROR GOTO line (0 = off)
  1005                          st_onerror:
  1006  5b87 e634d002e636       	+INC32 a5
  1007  5b8d 204059             	jsr df_peek
  1008  5b90 c98800             	cmp #TK_GOTO
  1009  5b93 d04a               	bne @sn
  1010  5b95 e634d002e636       	+INC32 a5
  1011  5b9b 202e06             	jsr jumpline
  1012  5b9e a5000502           	+TST32 d0
  1013  5ba2 f01a               	beq @off
  1014  5ba4 a00807a5009738c8...	+STD32 d0,D_ONERR
  1015  5bb1 a9ff00             	lda #$ff
  1016  5bb4 a02e07e2209738c2...	+STDB D_ONERRF
  1017  5bbd 60                 	rts
  1018                          @off:
  1019  5bbe a02e07e220a90097...	+CLRDB D_ONERRF
  1020  5bc9 a02f07b73829ff00   	+LDDB D_INERR
  1021  5bd1 f00b               	beq @r
  1022                          	; inside the handler: stop with the error after all
  1023  5bd3 20e55b             	jsr df_rsm
  1024  5bd6 a02c07b738         	+LDD D_ERRCODE
  1025  5bdb 4c591e             	jmp error
  1026                          @r:
  1027  5bde 60                 	rts
  1028                          @sn:
  1029  5bdf a900004c591e       	+ERROR E_SN
  1030                          
  1031                          ; leave the handler: back in the line of the error -> A0 = its statement
  1032                          df_rsm:
  1033  5be5 a02f07e220a90097...	+CLRDB D_INERR
  1034  5bf0 a20c07             	ldx #D_ERRLIN
  1035  5bf3 a02800             	ldy #D_CURLIN
  1036  5bf6 20b758             	jsr df_dd
  1037  5bf9 a01007b7388520c8...	+LDD32 D_ERRSTMT,a0
  1038  5c06 60                 	rts
  1039                          
  1040                          ; RESUME [0 | NEXT | line]
  1041                          st_resume:
  1042  5c07 a02f07b73829ff00   	+LDDB D_INERR
  1043  5c0f f04c               	beq @rw
  1044  5c11 204059             	jsr df_peek
  1045  5c14 f026               	beq @same
  1046  5c16 c93a00             	cmp #':'
  1047  5c19 f021               	beq @same
  1048  5c1b c9a200             	cmp #TK_ELSE
  1049  5c1e f01c               	beq @same
  1050  5c20 c98200             	cmp #TK_NEXT
  1051  5c23 f01c               	beq @next
  1052  5c25 202e06             	jsr jumpline
  1053  5c28 a5000502           	+TST32 d0
  1054  5c2c f00e               	beq @same
  1055  5c2e a02f07e220a90097...	+CLRDB D_INERR
  1056  5c39 4c441e             	jmp goline
  1057                          @same:
  1058  5c3c 20e55b             	jsr df_rsm
  1059  5c3f 8006               	bra @go
  1060                          @next:
  1061  5c41 20e55b             	jsr df_rsm
  1062  5c44 205b10             	jsr skipstmt
  1063                          @go:
  1064  5c47 a5208534a5228536   	+MOV32 a0,a5
  1065  5c4f a05800e220a90097...	+CLRDB D_SLIF
  1066  5c5a 4c851b             	jmp newstmt
  1067                          @rw:
  1068  5c5d a916004c591e       	+ERROR E_RW
  1069                          
  1070                          ; ERROR n: cause error n (1-255)
  1071                          st_error:
  1072  5c63 a0fc01             	ldy #D_PMWHAT			; ERROR 41 has no range to show
  1073  5c66 a90000             	lda #0
  1074  5c69 9738               	sta [a6],y
  1075  5c6b c8                 	iny
  1076  5c6c c8                 	iny
  1077  5c6d 9738               	sta [a6],y
  1078  5c6f 20f759             	jsr df_eint
  1079  5c72 a506               	lda d1+2
  1080  5c74 d030               	bne @fc
  1081  5c76 a504               	lda d1
  1082  5c78 f02c               	beq @fc
  1083  5c7a c90001             	cmp #256
  1084  5c7d b027               	bcs @fc
  1085  5c7f a20000             	ldx #0
  1086                          @l:
  1087  5c82 bd0323             	lda gwnum,x
  1088  5c85 29ff00             	and #$00ff
  1089  5c88 c504               	cmp d1
  1090  5c8a f016               	beq @e
  1091  5c8c e8                 	inx
  1092  5c8d e02e00             	cpx #E_LAST+1
  1093  5c90 90f0               	bcc @l
  1094  5c92 a02407a5049738c8...	+STD32 d1,D_ERRNUM
  1095  5c9f a21700             	ldx #E_UP
  1096                          @e:
  1097  5ca2 8a                 	txa
  1098  5ca3 4c591e             	jmp error
  1099                          @fc:
  1100  5ca6 4c015a             	jmp df_fc
  1101                          
  1102                          fn_err:
  1103  5ca9 a02407             	ldy #D_ERRNUM
  1104  5cac 8003               	bra +
  1105                          fn_erl:
  1106  5cae a02807             	ldy #D_ERRLINE
  1107  5cb1 b738               +	lda [a6],y
  1108  5cb3 8504               	sta d1
  1109  5cb5 c8                 	iny
  1110  5cb6 c8                 	iny
  1111  5cb7 b738               	lda [a6],y
  1112  5cb9 8506               	sta d1+2
  1113  5cbb 64006402           	+CLR32 d0
  1114  5cbf 4c0083             	jmp setint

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
    24  5cc2 e634d002e636       	+INC32 a5
    25  5cc8 a0f807b73829ff00   	+LDDB D_FOUT			; (as evalp)
    26  5cd0 48                 	pha
    27  5cd1 a0f807e220a90097...	+CLRDB D_FOUT
    28  5cdc 205882             	jsr evalstr
    29  5cdf 68                 	pla
    30  5ce0 a0f807e2209738c2...	+STDB D_FOUT
    31  5ce9 a08400b7388540c8...	+LDD32 D_VA+4, t0
    32  5cf6 a01807a5409738c8...	+STD32 t0, D_UFMT
    33  5d03 a08800b7388540c8...	+LDD32 D_VA+8, t0
    34  5d10 a01c07a5409738c8...	+STD32 t0, D_UFLEN
    35  5d1d a5400542           	+TST32 t0
    36  5d21 d006               	bne +
    37  5d23 a906004c591e       	+ERROR E_FC
    38  5d29 a02007a900009738...+	+CLRD32 D_UPOS
    39  5d35 a03007e220a90097...	+CLRDB D_UNL
    40  5d40 20e15d             	jsr us_peek
    41  5d43 c93b00             	cmp #';'
    42  5d46 f00b               	beq @s
    43  5d48 c92c00             	cmp #','
    44  5d4b f006               	beq @s
    45  5d4d a900004c591e       	+ERROR E_SN
    46                          @s:
    47  5d53 e634d002e636       	+INC32 a5
    48                          @item:
    49  5d59 20e15d             	jsr us_peek
    50  5d5c f06a               	beq @fin
    51  5d5e c93a00             	cmp #':'
    52  5d61 f065               	beq @fin
    53  5d63 c9a200             	cmp #TK_ELSE
    54  5d66 f060               	beq @fin
    55  5d68 a90100             	lda #1				; print up to the next field, going round if need be
    56  5d6b 8500               	sta d0
    57  5d6d 20f35d             	jsr ufield
    58  5d70 205831             	jsr evalp
    59  5d73 a03107b73829ff00   	+LDDB D_UTYPE
    60  5d7b c90100             	cmp #1
    61  5d7e f00f               	beq @num
    62  5d80 a08000b738         	+LDD D_VA
    63  5d85 c90300             	cmp #T_STR
    64  5d88 d051               	bne @tm
    65  5d8a 205660             	jsr ustr
    66  5d8d 800d               	bra @sep
    67                          @num:
    68  5d8f a08000b738         	+LDD D_VA
    69  5d94 c90300             	cmp #T_STR
    70  5d97 f042               	beq @tm
    71  5d99 20d460             	jsr unum
    72                          @sep:
    73  5d9c a03007e220a90097...	+CLRDB D_UNL
    74  5da7 20e15d             	jsr us_peek
    75  5daa c93b00             	cmp #';'
    76  5dad f005               	beq @more
    77  5daf c92c00             	cmp #','
    78  5db2 d014               	bne @fin
    79                          @more:
    80  5db4 e634d002e636       	+INC32 a5
    81  5dba a9ff00             	lda #$ff
    82  5dbd a03007e2209738c2...	+STDB D_UNL
    83  5dc6 8091               	bra @item
    84                          @fin:
    85  5dc8 6400               	stz d0				; the text after the last field
    86  5dca 20f35d             	jsr ufield
    87  5dcd a03007b73829ff00   	+LDDB D_UNL
    88  5dd5 d003               	bne @r
    89  5dd7 20300e             	jsr crlf
    90                          @r:
    91  5dda 60                 	rts
    92                          @tm:
    93  5ddb a903004c591e       	+ERROR E_TM
    94                          
    95                          ; peek, then A = the character (high byte 0), Z set at the end of the line
    96                          us_peek:
    97  5de1 20ea0f             	jsr peek
    98  5de4 a500               	lda d0
    99  5de6 29ff00             	and #$00ff
   100  5de9 60                 	rts
   101                          
   102                          ; D_UPOS = D_UPOS + 1 -> A (the format is at most 65535 bytes: the high word stays 0)
   103                          us_incpos:
   104  5dea a02007             	ldy #D_UPOS
   105  5ded b738               	lda [a6],y
   106  5def 1a                 	inc
   107  5df0 9738               	sta [a6],y
   108  5df2 60                 	rts
   109                          
   110                          ; print the format's text from D_UPOS up to the next field and read that field into D_U...
   111                          ; D0 = 1: go round to the start at the end (there must be a field somewhere); 0: stop at
   112                          ; the end
   113                          ufield:
   114  5df3 a500               	lda d0
   115  5df5 8510               	sta d4
   116  5df7 6414               	stz d5				; went round already
   117  5df9 a01807b7388528c8...	+LDD32 D_UFMT, a2
   118                          @l:
   119  5e06 a02007b738         	+LDD D_UPOS
   120  5e0b 850c               	sta d3
   121  5e0d a01c07             	ldy #D_UFLEN
   122  5e10 d738               	cmp [a6],y
   123  5e12 9018               	bcc @c
   124  5e14 a510               	lda d4
   125  5e16 f052               	beq @none
   126  5e18 a514               	lda d5
   127  5e1a d05a               	bne @fc
   128  5e1c e614               	inc d5
   129  5e1e a02007a900009738...	+CLRD32 D_UPOS
   130  5e2a 80da               	bra @l
   131                          @c:
   132  5e2c 18                 	clc				; A0 = the format + D_UPOS
   133  5e2d a528               	lda a2
   134  5e2f 650c               	adc d3
   135  5e31 8520               	sta a0
   136  5e33 a52a               	lda a2+2
   137  5e35 690000             	adc #0
   138  5e38 8522               	sta a0+2
   139  5e3a 20925e             	jsr ustart			; a field here?
   140  5e3d a03107b73829ff00   	+LDDB D_UTYPE
   141  5e45 d02e               	bne @r
   142  5e47 a72029ff00         	+GETC a0
   143  5e4c c95f00             	cmp #'_'			; _ prints the next character as it is
   144  5e4f d00f               	bne @p
   145  5e51 20ea5d             	jsr us_incpos
   146  5e54 a01c07             	ldy #D_UFLEN
   147  5e57 d738               	cmp [a6],y
   148  5e59 b0ab               	bcs @l
   149  5e5b a00100             	ldy #1
   150  5e5e b720               	lda [a0],y
   151                          @p:
   152  5e60 8500               	sta d0
   153  5e62 20930d             	jsr putc
   154  5e65 20ea5d             	jsr us_incpos
   155  5e68 809c               	bra @l
   156                          @none:
   157  5e6a a03107e220a90097...	+CLRDB D_UTYPE
   158                          @r:
   159  5e75 60                 	rts
   160                          @fc:
   161  5e76 a906004c591e       	+ERROR E_FC
   162                          
   163                          ; D_UTYPE = A, D_UPOS = D_UPOS + Y
   164                          us_settype:
   165  5e7c 8482               	sty us_tmp
   166  5e7e a03107e2209738c2...	+STDB D_UTYPE
   167  5e87 a02007             	ldy #D_UPOS
   168  5e8a b738               	lda [a6],y
   169  5e8c 18                 	clc
   170  5e8d 6582               	adc us_tmp
   171  5e8f 9738               	sta [a6],y
   172  5e91 60                 	rts
   173                          
   174                          ; is there a field at A0 (position D_UPOS)? sets D_UTYPE (0 = no) and moves D_UPOS past it
   175                          ; (Y below is the 68000's A3 - A0, us_rem is A1 - A0)
   176                          ustart:
   177  5e92 a03107e220a90097...	+CLRDB D_UTYPE
   178  5e9d a01c07             	ldy #D_UFLEN
   179  5ea0 b738               	lda [a6],y
   180  5ea2 a02007             	ldy #D_UPOS
   181  5ea5 38                 	sec
   182  5ea6 f738               	sbc [a6],y
   183  5ea8 8580               	sta us_rem
   184  5eaa a72029ff00         	+GETC a0
   185  5eaf c92100             	cmp #'!'
   186  5eb2 d005               	bne @bs
   187  5eb4 a90200             	lda #2
   188  5eb7 8008               	bra @one
   189                          @bs:
   190  5eb9 c92600             	cmp #'&'
   191  5ebc d008               	bne @bk
   192  5ebe a90400             	lda #4
   193                          @one:
   194  5ec1 a00100             	ldy #1
   195  5ec4 80b6               	bra us_settype
   196                          @bk:
   197  5ec6 c95c00             	cmp #92				; backslash
   198  5ec9 d023               	bne @n
   199  5ecb a00100             	ldy #1
   200                          @bl:
   201  5ece 20f95f             	jsr us_chr
   202  5ed1 b01a               	bcs @no				; no closing \: just text
   203  5ed3 c92000             	cmp #' '
   204  5ed6 d003               	bne @be
   205  5ed8 c8                 	iny
   206  5ed9 80f3               	bra @bl
   207                          @be:
   208  5edb c95c00             	cmp #92
   209  5ede d00d               	bne @no
   210  5ee0 c8                 	iny
   211  5ee1 98                 	tya
   212  5ee2 a040079738         	+STD D_UWID
   213  5ee7 a8                 	tay
   214  5ee8 a90300             	lda #3
   215  5eeb 808f               	bra us_settype
   216                          @no:
   217  5eed 60                 	rts
   218                          @n:
   219                          	; a number field? + # . $$ ** **$
   220  5eee a20c00             	ldx #12
   221  5ef1 7484               -	stz us_f,x			; UBEF UDIG UDEC UPT UCOMMA UPLUS UTRAIL USTAR UDOLLAR UEXP
   222  5ef3 ca                 	dex
   223  5ef4 ca                 	dex
   224  5ef5 10fa               	bpl -
   225  5ef7 a00000             	ldy #0
   226  5efa c92b00             	cmp #'+'
   227  5efd d00e               	bne @st
   228                          	; + only starts a field if # or . (then #) or $$ or ** follows
   229  5eff c8                 	iny
   230  5f00 200d60             	jsr us_numahead
   231  5f03 b0e8               	bcs @no
   232  5f05 a28c00             	ldx #us_plus
   233  5f08 200360             	jsr us_setff
   234  5f0b e684               	inc us_bef
   235                          @st:
   236  5f0d 204660             	jsr us_is2star
   237  5f10 d018               	bne @dl
   238  5f12 a28e00             	ldx #us_star
   239  5f15 200360             	jsr us_setff
   240  5f18 e684               	inc us_bef
   241  5f1a e684               	inc us_bef
   242  5f1c c8                 	iny
   243  5f1d c8                 	iny
   244  5f1e 20f95f             	jsr us_chr
   245  5f21 b02c               	bcs @digs
   246  5f23 c92400             	cmp #'$'
   247  5f26 d027               	bne @digs
   248  5f28 8015               	bra @dol1
   249                          @dl:
   250  5f2a 20f95f             	jsr us_chr
   251  5f2d c92400             	cmp #'$'
   252  5f30 d018               	bne @digs0
   253  5f32 c8                 	iny
   254  5f33 20f95f             	jsr us_chr
   255  5f36 b0b5               	bcs @no
   256  5f38 c92400             	cmp #'$'
   257  5f3b d0b0               	bne @no
   258  5f3d e684               	inc us_bef
   259                          @dol1:
   260  5f3f a28f00             	ldx #us_dollar
   261  5f42 200360             	jsr us_setff
   262  5f45 e684               	inc us_bef
   263  5f47 c8                 	iny
   264  5f48 8005               	bra @digs
   265                          @digs0:
   266                          	; it has to start with # or .#
   267  5f4a 200d60             	jsr us_numahead
   268  5f4d b09e               	bcs @no
   269                          @digs:
   270  5f4f 20f95f             	jsr us_chr
   271  5f52 9003               	bcc +
   272  5f54 828700             	brl @end
   273  5f57 c92300             +	cmp #'#'
   274  5f5a d007               	bne @cm
   275  5f5c e684               	inc us_bef
   276  5f5e e686               	inc us_dig
   277  5f60 c8                 	iny
   278  5f61 80ec               	bra @digs
   279                          @cm:
   280  5f63 c92c00             	cmp #','
   281  5f66 d00f               	bne @pt
   282  5f68 a584               	lda us_bef			; a comma only counts inside the digits
   283  5f6a f072               	beq @end
   284  5f6c a28b00             	ldx #us_comma
   285  5f6f 200360             	jsr us_setff
   286  5f72 e684               	inc us_bef
   287  5f74 c8                 	iny
   288  5f75 80d8               	bra @digs
   289                          @pt:
   290  5f77 c92e00             	cmp #'.'
   291  5f7a d016               	bne @ex
   292  5f7c a28a00             	ldx #us_pt
   293  5f7f 200360             	jsr us_setff
   294  5f82 c8                 	iny
   295                          @dd:
   296  5f83 20f95f             	jsr us_chr
   297  5f86 b056               	bcs @end
   298  5f88 c92300             	cmp #'#'
   299  5f8b d005               	bne @ex
   300  5f8d e688               	inc us_dec
   301  5f8f c8                 	iny
   302  5f90 80f1               	bra @dd
   303                          @ex:
   304                          	; ^^^^
   305  5f92 98                 	tya
   306  5f93 18                 	clc
   307  5f94 690400             	adc #4
   308  5f97 c580               	cmp us_rem
   309  5f99 f002               	beq +
   310  5f9b b01c               	bcs @tr
   311  5f9d bb                 +	tyx
   312  5f9e b720               	lda [a0],y
   313  5fa0 c95e5e             	cmp #'^'+'^'*256
   314  5fa3 d013               	bne @tr0
   315  5fa5 c8                 	iny
   316  5fa6 c8                 	iny
   317  5fa7 b720               	lda [a0],y
   318  5fa9 c95e5e             	cmp #'^'+'^'*256
   319  5fac d00a               	bne @tr0
   320  5fae a29000             	ldx #us_exp
   321  5fb1 200360             	jsr us_setff
   322  5fb4 c8                 	iny
   323  5fb5 c8                 	iny
   324  5fb6 8001               	bra @tr
   325                          @tr0:
   326  5fb8 9b                 	txy
   327                          @tr:
   328  5fb9 20f95f             	jsr us_chr
   329  5fbc b020               	bcs @end
   330  5fbe c92d00             	cmp #'-'
   331  5fc1 d005               	bne @tp
   332  5fc3 a90100             	lda #1
   333  5fc6 800f               	bra @tset
   334                          @tp:
   335  5fc8 c92b00             	cmp #'+'
   336  5fcb d011               	bne @end
   337  5fcd a58c               	lda us_plus
   338  5fcf 29ff00             	and #$00ff
   339  5fd2 d00a               	bne @end
   340  5fd4 a90200             	lda #2
   341                          @tset:
   342  5fd7 a28d00             	ldx #us_trail
   343  5fda 200660             	jsr us_setb
   344  5fdd c8                 	iny
   345                          @end:
   346  5fde a20000             	ldx #0				; the field's description to D_UBEF..D_UEXP
   347  5fe1 5a                 	phy
   348  5fe2 a03207             	ldy #D_UBEF
   349  5fe5 b584               -	lda us_f,x
   350  5fe7 9738               	sta [a6],y
   351  5fe9 e8                 	inx
   352  5fea e8                 	inx
   353  5feb c8                 	iny
   354  5fec c8                 	iny
   355  5fed e00e00             	cpx #14
   356  5ff0 d0f3               	bne -
   357  5ff2 7a                 	ply
   358  5ff3 a90100             	lda #1
   359  5ff6 4c7c5e             	jmp us_settype
   360                          
   361                          ; the format byte at A0+Y -> A (carry clear), or carry set at the end of the format
   362                          us_chr:
   363  5ff9 c480               	cpy us_rem
   364  5ffb b005               	bcs +
   365  5ffd b720               	lda [a0],y
   366  5fff 29ff00             	and #$00ff
   367  6002 60                 +	rts
   368                          
   369                          ; the byte at direct page X = $ff (us_setff) or A (us_setb)
   370                          us_setff:
   371  6003 a9ff00             	lda #$ff
   372                          us_setb:
   373  6006 e220               	+A8
   374  6008 9500               	sta 0,x
   375  600a c220               	+A16
   376  600c 60                 	rts
   377                          
   378                          ; does a number field start at A0+Y? (# or .# or $$ or **) carry clear if so. keeps Y
   379                          us_numahead:
   380  600d 5a                 	phy
   381  600e 20f95f             	jsr us_chr
   382  6011 b02d               	bcs @nah
   383  6013 c92300             	cmp #'#'
   384  6016 f02b               	beq @yes
   385  6018 c92e00             	cmp #'.'
   386  601b d00d               	bne @na2
   387  601d c8                 	iny
   388  601e 20f95f             	jsr us_chr
   389  6021 b01d               	bcs @nah
   390  6023 c92300             	cmp #'#'
   391  6026 f01b               	beq @yes
   392  6028 8016               	bra @nah
   393                          @na2:
   394  602a c92400             	cmp #'$'
   395  602d f005               	beq @na3
   396  602f c92a00             	cmp #'*'
   397  6032 d00c               	bne @nah
   398                          @na3:
   399  6034 8582               	sta us_tmp
   400  6036 c8                 	iny
   401  6037 20f95f             	jsr us_chr
   402  603a b004               	bcs @nah
   403  603c c582               	cmp us_tmp
   404  603e f003               	beq @yes
   405                          @nah:
   406  6040 7a                 	ply
   407  6041 38                 	sec
   408  6042 60                 	rts
   409                          @yes:
   410  6043 7a                 	ply
   411  6044 18                 	clc
   412  6045 60                 	rts
   413                          
   414                          ; ** at A0+Y? Z set if so. keeps Y
   415                          us_is2star:
   416  6046 98                 	tya
   417  6047 1a                 	inc
   418  6048 c580               	cmp us_rem
   419  604a b006               	bcs +
   420  604c b720               	lda [a0],y
   421  604e c92a2a             	cmp #'*'+'*'*256
   422  6051 60                 	rts
   423  6052 a90100             +	lda #1
   424  6055 60                 	rts
   425                          
   426                          ; print the string VA in the field just read
   427                          ustr:
   428  6056 a08400b7388520c8...	+LDD32 D_VA+4, a0
   429  6063 a08800b7388504c8...	+LDD32 D_VA+8, d1
   430  6070 a03107b73829ff00   	+LDDB D_UTYPE
   431  6078 c90400             	cmp #4
   432  607b d003               	bne +
   433  607d 4cc70e             	jmp putn			; & all of it
   434  6080 a20100             +	ldx #1				; ! one character
   435  6083 c90200             	cmp #2
   436  6086 f006               	beq @w
   437  6088 a04007b738         	+LDD D_UWID
   438  608d aa                 	tax
   439                          @w:
   440  608e 8608               	stx d2
   441  6090 640a               	stz d2+2
   442  6092 a50ac506d004a508...	+CMP32 d1, d2			; D1 <= D2: all of it
   443  609c b008               	bcs @p
   444  609e a5088504a50a8506   	+MOV32 d2, d1
   445                          @p:
   446  60a6 38a508e5048508a5...	+SUB32 d1, d2			; padding
   447  60b3 d408               	pei (d2)
   448  60b5 20c70e             	jsr putn
   449  60b8 68                 	pla
   450  60b9 8508               	sta d2
   451                          @sp:
   452  60bb a508               	lda d2
   453  60bd f007               	beq @r
   454  60bf 20350e             	jsr space
   455  60c2 c608               	dec d2
   456  60c4 80f5               	bra @sp
   457                          @r:
   458  60c6 60                 	rts
   459                          
   460                          ; A (low byte) to (A1)+, for unum. keeps X and Y
   461                          us_out:
   462  60c7 e220               	+A8
   463  60c9 8724               	sta [a1]
   464  60cb c220               	+A16
   465  60cd e624d002e626       	+INC32 a1
   466  60d3 60                 	rts
   467                          
   468                          ; print the number VA in the field just read
   469                          unum:
   470  60d4 18a5386980008520...	+LEAD D_VA, a0
   471  60e3 208b77             	jsr toflt
   472  60e6 a20000             	ldx #0				; the float to FPACC (both little endian)
   473  60e9 a08400             	ldy #D_VA+4
   474  60ec b738               -	lda [a6],y
   475  60ee 9fe0fc1b           	sta FPACC,x
   476  60f2 c8                 	iny
   477  60f3 c8                 	iny
   478  60f4 e8                 	inx
   479  60f5 e8                 	inx
   480  60f6 e00a00             	cpx #10
   481  60f9 d0f1               	bne -
   482  60fb e220               	+A8
   483  60fd a920               	lda #X
   484  60ff 8f53fc1b           	sta FP_CLASS
   485  6103 c220               	+A16
   486  6105 afbffc1b           	lda FPCOND
   487  6109 290200             	and #2
   488  610c 851c               	sta d7				; D7 = negative
   489  610e 641e               	stz d7+2
   490  6110 e220               	+A8
   491  6112 a922               	lda #X+2			; |x|
   492  6114 8f52fc1b           	sta FP_FUNC
   493  6118 c220               	+A16
   494  611a a03e07b73829ff00   	+LDDB D_UEXP
   495  6122 aa                 	tax
   496  6123 a03607b738         	+LDD D_UDEC
   497  6128 c91400             	cmp #20
   498  612b 9003               	bcc +
   499  612d a91300             	lda #19
   500  6130 092000             +	ora #X
   501  6133 e220               	+A8
   502  6135 e00000             	cpx #0
   503  6138 d006               	bne @e
   504  613a 8f55fc1b           	sta FP_TOAF
   505  613e 8004               	bra @t
   506                          @e:
   507  6140 8f56fc1b           	sta FP_TOAE
   508                          @t:
   509  6144 afbffc1b           	lda FPCOND
   510  6148 c220               	+A16
   511  614a 292000             	and #$20
   512  614d f003               	beq +
   513  614f 824f01             	brl @over
   514                          +	; the digits before the point (or the mantissa's one digit), then the rest
   515  6152 a20000             	ldx #0				; integer digits
   516  6155 a04001             	ldy #D_SCRATCH
   517  6158 e220               	+A8
   518                          @i:
   519  615a bfc0fc1b           	lda FPASCII,x
   520  615e f00e               	beq @ie
   521  6160 c92e               	cmp #'.'
   522  6162 f00a               	beq @ie
   523  6164 c945               	cmp #'E'
   524  6166 f006               	beq @ie
   525  6168 9738               	sta [a6],y
   526  616a e8                 	inx
   527  616b c8                 	iny
   528  616c 80ec               	bra @i
   529                          @ie:
   530  616e c220               	+A16
   531  6170 860c               	stx d3
   532  6172 8a                 	txa				; A4 = the rest: .digits and/or E+nn
   533  6173 18                 	clc
   534  6174 69c0fc             	adc #FPASCII & $ffff
   535  6177 8530               	sta a4
   536  6179 a91b00             	lda #FPASCII >> 16
   537  617c 8532               	sta a4+2
   538                          	; "0" with no # before the point prints nothing there
   539  617e e00100             	cpx #1
   540  6181 d016               	bne @bl
   541  6183 a04001b73829ff00   	+LDDB D_SCRATCH
   542  618b c93000             	cmp #'0'
   543  618e d009               	bne @bl
   544  6190 a03407b738         	+LDD D_UDIG
   545  6195 d002               	bne @bl
   546  6197 640c               	stz d3
   547                          @bl:
   548                          	; build the left part at D_NUMBUF: sign, $, digits with commas
   549  6199 18a5386900018524...	+LEAD D_NUMBUF, a1
   550  61a8 a03a07b73829ff00   	+LDDB D_UPLUS
   551  61b0 f00f               	beq @ns
   552  61b2 a92b00             	lda #'+'
   553  61b5 a61c               	ldx d7
   554  61b7 f003               	beq @ps
   555  61b9 a92d00             	lda #'-'
   556                          @ps:
   557  61bc 20c760             	jsr us_out
   558  61bf 8014               	bra @dol
   559                          @ns:
   560  61c1 a03b07b73829ff00   	+LDDB D_UTRAIL
   561  61c9 d00a               	bne @dol
   562  61cb a51c               	lda d7
   563  61cd f006               	beq @dol
   564  61cf a92d00             	lda #'-'
   565  61d2 20c760             	jsr us_out
   566                          @dol:
   567  61d5 a03d07b73829ff00   	+LDDB D_UDOLLAR
   568  61dd f006               	beq @dg
   569  61df a92400             	lda #'$'
   570  61e2 20c760             	jsr us_out
   571                          @dg:
   572  61e5 a03907b73829ff00   	+LDDB D_UCOMMA
   573  61ed 8544               	sta t1
   574  61ef a50c               	lda d3
   575  61f1 8510               	sta d4				; digits left
   576  61f3 a04001             	ldy #D_SCRATCH
   577  61f6 8020               	bra @de
   578                          @dl:
   579  61f8 b738               	lda [a6],y
   580  61fa c8                 	iny
   581  61fb 20c760             	jsr us_out
   582  61fe c610               	dec d4
   583  6200 f016               	beq @de
   584  6202 a544               	lda t1
   585  6204 f012               	beq @de
   586  6206 a510               	lda d4				; a comma when the digits left are a multiple of 3
   587  6208 38                 	sec
   588  6209 e90300             -	sbc #3
   589  620c f004               	beq +
   590  620e b0f9               	bcs -
   591  6210 8006               	bra @de
   592  6212 a92c00             +	lda #','
   593  6215 20c760             	jsr us_out
   594                          @de:
   595  6218 a510               	lda d4
   596  621a d0dc               	bne @dl
   597                          	; pad to the width
   598  621c a524               	lda a1
   599  621e 38                 	sec
   600  621f e538               	sbc a6
   601  6221 38                 	sec
   602  6222 e90001             	sbc #D_NUMBUF
   603  6225 8540               	sta t0				; length
   604  6227 a90000             	lda #0
   605  622a 20c760             	jsr us_out
   606  622d a03207b738         	+LDD D_UBEF
   607  6232 38                 	sec
   608  6233 e540               	sbc t0
   609  6235 b00b               	bcs @pad
   610  6237 a92500             	lda #'%'			; too wide: % and all of it
   611  623a 8500               	sta d0
   612  623c 20930d             	jsr putc
   613  623f a90000             	lda #0
   614                          @pad:
   615  6242 8508               	sta d2
   616  6244 a22000             	ldx #' '
   617  6247 a03c07b73829ff00   	+LDDB D_USTAR
   618  624f f003               	beq +
   619  6251 a22a00             	ldx #'*'
   620  6254 8600               +	stx d0
   621                          @pl:
   622  6256 a508               	lda d2
   623  6258 f007               	beq @pp
   624  625a 20930d             	jsr putc
   625  625d c608               	dec d2
   626  625f 80f5               	bra @pl
   627                          @pp:
   628  6261 18a5386900018520...	+LEAD D_NUMBUF, a0
   629  6270 207c0e             	jsr puts
   630                          	; the point, the decimals and the exponent
   631  6273 a5308520a5328522   	+MOV32 a4, a0
   632  627b 207c0e             	jsr puts
   633                          	; a trailing sign
   634  627e a03b07b73829ff00   	+LDDB D_UTRAIL
   635  6286 f018               	beq @r
   636  6288 aa                 	tax
   637  6289 a92d00             	lda #'-'
   638  628c a41c               	ldy d7
   639  628e d00b               	bne @tc
   640  6290 a92000             	lda #' '
   641  6293 e00200             	cpx #2
   642  6296 d003               	bne @tc
   643  6298 a92b00             	lda #'+'
   644                          @tc:
   645  629b 8500               	sta d0
   646  629d 4c930d             	jmp putc
   647                          @r:
   648  62a0 60                 	rts
   649                          @over:
   650  62a1 a92500             	lda #'%'			; doesn't fit at all
   651  62a4 8500               	sta d0
   652  62a6 20930d             	jsr putc
   653  62a9 204b7a             	jsr numtext
   654  62ac 4c7c0e             	jmp puts
   655                          
   656                          ; ---------------------------------------------------------------- RENUM
   657                          
   658                          ; RENUM [new [, from [, step]]]: renumber the lines from line "from" on (default: all),
   659                          ; starting at new (default 10), step apart (default 10), and change the line numbers in
   660                          ; GOTO, GOSUB, THEN, ELSE, ON ... GOTO/GOSUB, RESTORE, RUN and RESUME to match
   661                          st_renum:
   662  62af a90000             	lda #0				; D_RNEW, D_RFROM, D_RSTEP
   663  62b2 a04407             	ldy #D_RNEW
   664  62b5 9738               -	sta [a6],y
   665  62b7 c8                 	iny
   666  62b8 c8                 	iny
   667  62b9 c05007             	cpy #D_RNEW+12
   668  62bc d0f7               	bne -
   669  62be a90a00             	lda #10
   670  62c1 a04407             	ldy #D_RNEW
   671  62c4 9738               	sta [a6],y
   672  62c6 a04c07             	ldy #D_RSTEP
   673  62c9 9738               	sta [a6],y
   674  62cb a94407             	lda #D_RNEW
   675  62ce 8508               	sta d2
   676  62d0 201a64             	jsr us_optnum
   677  62d3 d02d               	bne @go
   678  62d5 e634d002e636       	+INC32 a5
   679  62db a94807             	lda #D_RFROM
   680  62de 8508               	sta d2
   681  62e0 201a64             	jsr us_optnum
   682  62e3 d01d               	bne @go
   683  62e5 e634d002e636       	+INC32 a5
   684  62eb 20b505             	jsr linenum
   685  62ee a5000502           	+TST32 d0
   686  62f2 d006               	bne +
   687  62f4 a906004c591e       	+ERROR E_FC
   688  62fa a94c07             +	lda #D_RSTEP
   689  62fd 8508               	sta d2
   690  62ff 203464             	jsr us_stnum
   691                          @go:
   692                          	; the line before "from" has to stay below the new numbers, and the last new number
   693                          	; has to fit
   694  6302 64106412           	+CLR32 d4			; lines being renumbered
   695  6306 a9ffff             	lda #$ffff			; the line before "from" (none)
   696  6309 8514               	sta d5
   697  630b 8516               	sta d5+2
   698  630d 204164             	jsr us_first
   699                          @c:
   700  6310 f020               	beq @ce
   701  6312 206064             	jsr us_cmpfrom
   702  6315 b010               	bcs @in
   703  6317 a00200             	ldy #LNUM
   704  631a b720               	lda [a0],y
   705  631c 8514               	sta d5
   706  631e a00400             	ldy #LNUM+2
   707  6321 b720               	lda [a0],y
   708  6323 8516               	sta d5+2
   709  6325 8006               	bra @cn
   710                          @in:
   711  6327 e610d002e612       	+INC32 d4
   712                          @cn:
   713  632d 205264             	jsr us_next
   714  6330 80de               	bra @c
   715                          @ce:
   716  6332 a5100512           	+TST32 d4
   717  6336 d003               	bne +
   718  6338 82cd00             	brl @done
   719  633b a514               +	lda d5
   720  633d 2516               	and d5+2
   721  633f c9ffff             	cmp #$ffff
   722  6342 f019               	beq @lo
   723  6344 a04407b7388540c8...	+LDD32 D_RNEW, t0
   724  6351 a516c542d004a514...	+CMP32 t0, d5
   725  635b b062               	bcs @fc
   726                          @lo:
   727  635d a5108500a5128502   	+MOV32 d4, d0
   728  6365 a500d002c602c600   	+DEC32 d0
   729  636d a04c07b7388504c8...	+LDD32 D_RSTEP, d1
   730  637a 207c78             	jsr umul32
   731  637d a5000502           	+TST32 d0
   732  6381 d03c               	bne @fc
   733  6383 a04407b7388540c8...	+LDD32 D_RNEW, t0
   734  6390 18a50465408504a5...	+ADD32 t0, d1
   735  639d b020               	bcs @fc
   736  639f a504               	lda d1
   737  63a1 2506               	and d1+2
   738  63a3 c9ffff             	cmp #$ffff			; DIRECT
   739  63a6 f017               	beq @fc
   740                          	; pass 1: the references (the line numbers aren't changed yet)
   741  63a8 204164             	jsr us_first
   742                          @p1:
   743  63ab f018               	beq @p2
   744  63ad d422d420           	+PUSH32 a0
   745  63b1 201465             	jsr rnline
   746  63b4 688520688522       	+POP32 a0
   747  63ba 205264             	jsr us_next
   748  63bd 80ec               	bra @p1
   749                          @fc:
   750  63bf a906004c591e       	+ERROR E_FC
   751                          @p2:
   752                          	; pass 2: the line numbers
   753  63c5 a04407b7388504c8...	+LDD32 D_RNEW, d1
   754  63d2 204164             	jsr us_first
   755                          @q:
   756  63d5 f031               	beq @done
   757  63d7 206064             	jsr us_cmpfrom
   758  63da 9027               	bcc @qn
   759  63dc a00200             	ldy #LNUM
   760  63df a504               	lda d1
   761  63e1 9720               	sta [a0],y
   762  63e3 c8                 	iny
   763  63e4 c8                 	iny
   764  63e5 a506               	lda d1+2
   765  63e7 9720               	sta [a0],y
   766  63e9 a04c07b7388540c8...	+LDD32 D_RSTEP, t0
   767  63f6 18a50465408504a5...	+ADD32 t0, d1
   768                          @qn:
   769  6403 205264             	jsr us_next
   770  6406 80cd               	bra @q
   771                          @done:
   772  6408 200c0d             	jsr clear_all
   773  640b a04000a900009738...	+CLRD32 D_CONTPTR
   774  6417 4c9104             	jmp ready
   775                          
   776                          ; an optional line number at A5 to the long at D2(A6), then Z set if a comma follows
   777                          us_optnum:
   778  641a 20e15d             	jsr us_peek
   779  641d 203010             	jsr isdigit
   780  6420 b009               	bcs +
   781  6422 20b505             	jsr linenum
   782  6425 203464             	jsr us_stnum
   783  6428 20ea0f             	jsr peek
   784  642b a500               +	lda d0
   785  642d 29ff00             	and #$00ff
   786  6430 c92c00             	cmp #','
   787  6433 60                 	rts
   788                          
   789                          ; the long at D2(A6) = D0
   790                          us_stnum:
   791  6434 a408               	ldy d2
   792  6436 a500               	lda d0
   793  6438 9738               	sta [a6],y
   794  643a c8                 	iny
   795  643b c8                 	iny
   796  643c a502               	lda d0+2
   797  643e 9738               	sta [a6],y
   798  6440 60                 	rts
   799                          
   800                          ; A0 = the first program line, then as us_next
   801                          us_first:
   802  6441 18a5386900408520...	+LEAD D_SIZE, a0
   803  6450 800b               	bra +
   804                          ; A0 = the next line; A = its length word, Z set at the end of the program
   805                          us_next:
   806  6452 18                 	clc
   807  6453 a720               	lda [a0]
   808  6455 6520               	adc a0
   809  6457 8520               	sta a0
   810  6459 9002               	bcc +
   811  645b e622               	inc a0+2
   812  645d a720               +	lda [a0]
   813  645f 60                 	rts
   814                          
   815                          ; compare line A0's number with D_RFROM: carry set if LNUM(A0) >= D_RFROM. keeps X
   816                          us_cmpfrom:
   817  6460 a00400             	ldy #LNUM+2
   818  6463 b720               	lda [a0],y
   819  6465 a04a07             	ldy #D_RFROM+2
   820  6468 d738               	cmp [a6],y
   821  646a d00a               	bne +
   822  646c a00200             	ldy #LNUM
   823  646f b720               	lda [a0],y
   824  6471 a04807             	ldy #D_RFROM
   825  6474 d738               	cmp [a6],y
   826  6476 60                 +	rts
   827                          
   828                          ; the new number for old line D0 -> D1, carry set if there's no such line
   829                          rnmap:
   830  6477 d40ad408           	+PUSH32 d2
   831  647b d422d420           	+PUSH32 a0
   832  647f 6408640a           	+CLR32 d2			; index among the renumbered lines
   833  6483 204164             	jsr us_first
   834                          @l:
   835  6486 f064               	beq @no
   836  6488 a00200             	ldy #LNUM
   837  648b b720               	lda [a0],y
   838  648d c500               	cmp d0
   839  648f d04b               	bne @n
   840  6491 a00400             	ldy #LNUM+2
   841  6494 b720               	lda [a0],y
   842  6496 c502               	cmp d0+2
   843  6498 d042               	bne @n
   844  649a a5008504a5028506   	+MOV32 d0, d1			; found; it keeps its number if it's before "from"
   845  64a2 206064             	jsr us_cmpfrom
   846  64a5 9032               	bcc @yes
   847  64a7 a5088500a50a8502   	+MOV32 d2, d0
   848  64af a04c07b7388504c8...	+LDD32 D_RSTEP, d1
   849  64bc 207078             	jsr mul32lo
   850  64bf a04407b7388504c8...	+LDD32 D_RNEW, d1
   851  64cc 18a50465008504a5...	+ADD32 d0, d1
   852                          @yes:
   853  64d9 18                 	clc
   854  64da 8011               	bra +
   855                          @n:
   856  64dc 206064             	jsr us_cmpfrom
   857  64df 9006               	bcc @nx
   858  64e1 e608d002e60a       	+INC32 d2
   859                          @nx:
   860  64e7 205264             	jsr us_next
   861  64ea 809a               	bra @l
   862                          @no:
   863  64ec 38                 	sec
   864  64ed 688520688522       +	+POP32 a0			; (POP32 keeps the carry)
   865  64f3 68850868850a       	+POP32 d2
   866  64f9 60                 	rts
   867                          
   868                          ; (A2)+ -> (A3)+ and A, Z set if it's 0
   869                          us_mv:
   870  64fa a728               	lda [a2]
   871  64fc 29ff00             	and #$00ff
   872  64ff e628d002e62a       	+INC32 a2
   873                          ; A (low byte) -> (A3)+. keeps A and gives Z for it
   874                          us_st3:
   875  6505 aa                 	tax
   876  6506 e220               	+A8
   877  6508 872c               	sta [a3]
   878  650a c220               	+A16
   879  650c e62cd002e62e       	+INC32 a3
   880  6512 8a                 	txa
   881  6513 60                 	rts
   882                          
   883                          ; rewrite the references in line A0 (into D_CRUNCH, then back into the line)
   884                          rnline:
   885  6514 a5208530a5228532   	+MOV32 a0, a4			; the line
   886  651c 18                 	clc				; from
   887  651d a520               	lda a0
   888  651f 690600             	adc #LH
   889  6522 8528               	sta a2
   890  6524 a522               	lda a0+2
   891  6526 690000             	adc #0
   892  6529 852a               	sta a2+2
   893  652b 18a538690003852c...	+LEAD D_CRUNCH, a3		; to
   894                          @l:
   895  653a 20fa64             	jsr us_mv
   896  653d d003               	bne +
   897  653f 82f701             	brl @end
   898  6542 c92200             +	cmp #34
   899  6545 f05a               	beq @str
   900  6547 c98e00             	cmp #TK_REM
   901  654a f064               	beq @raw
   902  654c c9ac00             	cmp #TK_APOS
   903  654f f05f               	beq @raw
   904  6551 c98300             	cmp #TK_DATA
   905  6554 f065               	beq @data
   906  6556 c98800             	cmp #TK_GOTO
   907  6559 f023               	beq @list
   908  655b c98c00             	cmp #TK_GOSUB
   909  655e f01e               	beq @list
   910  6560 c9c100             	cmp #TK_THEN
   911  6563 f014               	beq @one
   912  6565 c9a200             	cmp #TK_ELSE
   913  6568 f00f               	beq @one
   914  656a c98b00             	cmp #TK_RESTORE
   915  656d f00a               	beq @one
   916  656f c98900             	cmp #TK_RUN
   917  6572 f005               	beq @one
   918  6574 c9bb00             	cmp #TK_RESUME
   919  6577 d0c1               	bne @l
   920                          @one:
   921  6579 20e065             	jsr @num
   922  657c 80bc               	bra @l
   923                          @list:
   924  657e 20e065             	jsr @num
   925  6581 b0b7               	bcs @l
   926                          @ll:
   927  6583 a728               	lda [a2]			; , another number (ON ... GOTO)
   928  6585 29ff00             	and #$00ff
   929  6588 c92000             	cmp #' '
   930  658b d005               	bne @lc
   931  658d 20fa64             	jsr us_mv
   932  6590 80f1               	bra @ll
   933                          @lc:
   934  6592 c92c00             	cmp #','
   935  6595 d0a3               	bne @l
   936  6597 20fa64             	jsr us_mv
   937  659a 20e065             	jsr @num
   938  659d 90e4               	bcc @ll
   939  659f 8099               	bra @l
   940                          @str:
   941  65a1 20fa64             	jsr us_mv
   942  65a4 d003               	bne +
   943  65a6 829001             	brl @end
   944  65a9 c92200             +	cmp #34
   945  65ac d0f3               	bne @str
   946  65ae 808a               	bra @l
   947                          @raw:
   948  65b0 20fa64             	jsr us_mv
   949  65b3 d0fb               	bne @raw
   950  65b5 828101             	brl @end
   951                          @tol:
   952  65b8 827fff             	brl @l
   953                          @data:
   954  65bb 6404               	stz d1
   955                          @dl:
   956  65bd a728               	lda [a2]
   957  65bf 29ff00             	and #$00ff
   958  65c2 f0f4               	beq @tol
   959  65c4 c92200             	cmp #34
   960  65c7 d009               	bne @dq
   961  65c9 aa                 	tax
   962  65ca a504               	lda d1
   963  65cc 490100             	eor #1
   964  65cf 8504               	sta d1
   965  65d1 8a                 	txa
   966                          @dq:
   967  65d2 a604               	ldx d1
   968  65d4 d005               	bne @dc
   969  65d6 c93a00             	cmp #':'
   970  65d9 f0dd               	beq @tol
   971                          @dc:
   972  65db 20fa64             	jsr us_mv
   973  65de 80dd               	bra @dl
   974                          ; spaces, then a line number to change. carry set if there was no number
   975                          @num:
   976  65e0 a728               	lda [a2]
   977  65e2 29ff00             	and #$00ff
   978  65e5 c92000             	cmp #' '
   979  65e8 d005               	bne @nd
   980  65ea 20fa64             	jsr us_mv
   981  65ed 80f1               	bra @num
   982                          @nd:
   983  65ef 8500               	sta d0
   984  65f1 203010             	jsr isdigit
   985  65f4 9001               	bcc +
   986  65f6 60                 	rts				; carry set: no number
   987                          +	; read it (an overflowing number is left alone)
   988  65f7 a5288524a52a8526   	+MOV32 a2, a1
   989  65ff 64006402           	+CLR32 d0
   990                          @nr:
   991  6603 a728               	lda [a2]
   992  6605 29ff00             	and #$00ff
   993  6608 38                 	sec
   994  6609 e93000             	sbc #'0'
   995  660c 9055               	bcc @ne
   996  660e c90a00             	cmp #10
   997  6611 b050               	bcs @ne
   998  6613 8504               	sta d1
   999  6615 e628d002e62a       	+INC32 a2
  1000  661b a502c99919d005a5...	+CMPI32 429496730, d0
  1001  6627 b031               	bcs @nbig
  1002  6629 a5008540a5028542   	+MOV32 d0, t0			; D0 = D0 * 10 + the digit
  1003  6631 06002602           	+LSL32 d0
  1004  6635 06002602           	+LSL32 d0
  1005  6639 18a50065408500a5...	+ADD32 t0, d0
  1006  6646 06002602           	+LSL32 d0
  1007  664a 18                 	clc
  1008  664b a500               	lda d0
  1009  664d 6504               	adc d1
  1010  664f 8500               	sta d0
  1011  6651 a502               	lda d0+2
  1012  6653 690000             	adc #0
  1013  6656 8502               	sta d0+2
  1014  6658 90a9               	bcc @nr
  1015                          @nbig:
  1016  665a a9ffff             	lda #$ffff
  1017  665d 8500               	sta d0
  1018  665f 8502               	sta d0+2
  1019  6661 80a0               	bra @nr
  1020                          @ne:
  1021  6663 a5008514a5028516   	+MOV32 d0, d5
  1022  666b 207764             	jsr rnmap
  1023  666e b039               	bcs @nf
  1024                          	; write the new number
  1025  6670 64006402           	+CLR32 d0
  1026  6674 d42ad428           	+PUSH32 a2
  1027  6678 d42ed42c           	+PUSH32 a3
  1028  667c d432d430           	+PUSH32 a4
  1029  6680 20cf79             	jsr itoa
  1030  6683 688530688532       	+POP32 a4
  1031  6689 68852c68852e       	+POP32 a3
  1032  668f 68852868852a       	+POP32 a2
  1033                          @nw:
  1034  6695 a72029ff00         	+GETC a0
  1035  669a f00b               	beq @nok
  1036  669c 200565             	jsr us_st3
  1037  669f e620d002e622       	+INC32 a0
  1038  66a5 80ee               	bra @nw
  1039                          @nok:
  1040  66a7 18                 	clc
  1041  66a8 60                 	rts
  1042                          @nf:
  1043                          	; no such line: leave it, and say so
  1044  66a9 d426d424           	+PUSH32 a1
  1045  66ad d42ad428           	+PUSH32 a2
  1046  66b1 d42ed42c           	+PUSH32 a3
  1047  66b5 d432d430           	+PUSH32 a4
  1048  66b9 204d0e             	jsr pstr
  1049  66bc 556e646566696e65...	!tx "Undefined line ",0
  1050  66cc 64006402           	+CLR32 d0
  1051  66d0 a5148504a5168506   	+MOV32 d5, d1
  1052  66d8 20260f             	jsr pint
  1053  66db 204d0e             	jsr pstr
  1054  66de 20696e2000         	!tx " in ",0
  1055  66e3 a301               	lda 1,s				; A4 again (pint can change it)
  1056  66e5 8530               	sta a4
  1057  66e7 a303               	lda 3,s
  1058  66e9 8532               	sta a4+2
  1059  66eb 64006402           	+CLR32 d0
  1060  66ef a00200             	ldy #LNUM
  1061  66f2 b730               	lda [a4],y
  1062  66f4 8504               	sta d1
  1063  66f6 a00400             	ldy #LNUM+2
  1064  66f9 b730               	lda [a4],y
  1065  66fb 8506               	sta d1+2
  1066  66fd 20260f             	jsr pint
  1067  6700 20300e             	jsr crlf
  1068  6703 688530688532       	+POP32 a4
  1069  6709 68852c68852e       	+POP32 a3
  1070  670f 68852868852a       	+POP32 a2
  1071  6715 688524688526       	+POP32 a1
  1072                          @nc:
  1073  671b a526c52ad004a524...	+CMP32 a2, a1
  1074  6725 b010               	bcs @nok2
  1075  6727 a72429ff00         	+GETC a1
  1076  672c 200565             	jsr us_st3
  1077  672f e624d002e626       	+INC32 a1
  1078  6735 80e4               	bra @nc
  1079                          @nok2:
  1080  6737 18                 	clc
  1081  6738 60                 	rts
  1082                          @end:
  1083                          	; put it back in the line, which may be longer or shorter now
  1084  6739 a52c               	lda a3
  1085  673b 38                 	sec
  1086  673c e538               	sbc a6
  1087  673e 38                 	sec
  1088  673f e90003             	sbc #D_CRUNCH
  1089  6742 8518               	sta d6				; the text with its zero
  1090  6744 641a               	stz d6+2
  1091  6746 c9f501             	cmp #MAXLINE+1
  1092  6749 9006               	bcc +
  1093  674b a914004c591e       	+ERROR E_LL
  1094  6751 18                 +	clc
  1095  6752 690700             	adc #LH+1
  1096  6755 29feff             	and #$fffe
  1097  6758 8514               	sta d5				; the new size
  1098  675a 6416               	stz d5+2
  1099  675c a730               	lda [a4]
  1100  675e 8510               	sta d4				; the old size
  1101  6760 6412               	stz d4+2
  1102  6762 a514               	lda d5
  1103  6764 38                 	sec
  1104  6765 e510               	sbc d4
  1105  6767 8504               	sta d1				; how much longer
  1106  6769 a90000             	lda #0
  1107  676c e90000             	sbc #0
  1108  676f 8506               	sta d1+2
  1109  6771 a504               	lda d1
  1110  6773 d003               	bne +
  1111  6775 824701             	brl @copy
  1112  6778 d406d404           +	+PUSH32 d1
  1113  677c d416d414           	+PUSH32 d5
  1114  6780 d41ad418           	+PUSH32 d6
  1115  6784 d432d430           	+PUSH32 a4
  1116  6788 a506               	lda d1+2
  1117  678a 1003               	bpl +
  1118  678c 829b00             	brl @shrink
  1119  678f a01000b7388524c8...+	+LDD32 D_PRGEND, a1
  1120  679c 18a52465048524a5...	+ADD32 d1, a1
  1121  67a9 18a5246902048524...	+ADDI32 2+1024, a1
  1122  67b8 a00c00b7388540c8...	+LDD32 D_MEMTOP, t0
  1123  67c5 a526c542d004a524...	+CMP32 t0, a1
  1124  67cf 9006               	bcc +
  1125  67d1 a901004c591e       	+ERROR E_OM
  1126  67d7 a5308520a5328522   +	+MOV32 a4, a0			; the rest of the program moves up
  1127  67df 18a52065108520a5...	+ADD32 d4, a0
  1128  67ec a01000b7388524c8...	+LDD32 D_PRGEND, a1
  1129  67f9 18a5246902008524...	+ADDI32 2, a1
  1130  6808 a5048514a5068516   	+MOV32 d1, d5
  1131  6810 a5248504a5268506   	+MOV32 a1, d1
  1132  6818 38a504e5208504a5...	+SUB32 a0, d1
  1133  6825 20b40c             	jsr moveup
  1134  6828 8056               	bra @moved
  1135                          @shrink:
  1136  682a a5308524a5328526   	+MOV32 a4, a1			; the rest of the program moves down
  1137  6832 18a52465108524a5...	+ADD32 d4, a1
  1138  683f a5308528a532852a   	+MOV32 a4, a2
  1139  6847 18a52865148528a5...	+ADD32 d5, a2
  1140  6854 a01000b7388504c8...	+LDD32 D_PRGEND, d1
  1141  6861 18a5046902008504...	+ADDI32 2, d1
  1142  6870 38a504e5248504a5...	+SUB32 a1, d1
  1143  687d 208c0c             	jsr movedown
  1144                          @moved:
  1145  6880 688530688532       	+POP32 a4
  1146  6886 68851868851a       	+POP32 d6
  1147  688c 688514688516       	+POP32 d5
  1148  6892 688504688506       	+POP32 d1
  1149  6898 a01000b7388540c8...	+LDD32 D_PRGEND, t0
  1150  68a5 18a54065048540a5...	+ADD32 d1, t0
  1151  68b2 a01000a5409738c8...	+STD32 t0, D_PRGEND
  1152                          @copy:
  1153  68bf a514               	lda d5
  1154  68c1 8730               	sta [a4]
  1155  68c3 18a53869fa028540...	+LEAD D_CRUNCH-LH, t0		; D_CRUNCH to LH(A4), D6 bytes
  1156  68d2 a518               	lda d6
  1157  68d4 18                 	clc
  1158  68d5 690600             	adc #LH
  1159  68d8 8544               	sta t1
  1160  68da a00600             	ldy #LH
  1161  68dd e220               	+A8
  1162  68df b740               -	lda [t0],y
  1163  68e1 9730               	sta [a4],y
  1164  68e3 c8                 	iny
  1165  68e4 c444               	cpy t1
  1166  68e6 d0f7               	bne -
  1167  68e8 a518               	lda d6				; LH + an odd length: there's a padding byte
  1168  68ea 4a                 	lsr
  1169  68eb 9004               	bcc +
  1170  68ed a900               	lda #0
  1171  68ef 9730               	sta [a4],y
  1172  68f1 c220               +	+A16
  1173  68f3 60                 	rts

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
    12  68f4 200669             	jsr pk_inblk
    13  68f7 a542c91700d005a5...	+CMPI32 BASTOP+1,t0		; ends above BASTOP (the file buffers)?
    14  6903 b04a               	bcs pk_fc
    15  6905 60                 	rts
    16                          
    17                          ; [A1, A1+D4) at or above DEF_LOMEM and not in the block (else Illegal function call).
    18                          ; t0 = A1+D4 afterwards. keeps everything else
    19                          pk_inblk:
    20  6906 a526c90100d005a5...	+CMPI32 DEF_LOMEM,a1
    21  6912 903b               	bcc pk_fc
    22  6914 18                 	clc
    23  6915 a524               	lda a1
    24  6917 6510               	adc d4
    25  6919 8540               	sta t0
    26  691b a526               	lda a1+2
    27  691d 6512               	adc d4+2
    28  691f 8542               	sta t0+2
    29  6921 a00800b7388544c8...	+LDD32 D_HIMEM,t1
    30  692e e644d002e646       	+INC32 t1			; the block is [LOMEM, HIMEM+1)
    31  6934 a526c546d004a524...	+CMP32 t1,a1
    32  693e b00e               	bcs @ok				; starts above it
    33  6940 a542c53ad004a540...	+CMP32 a6,t0
    34  694a f002               	beq @ok
    35  694c b001               	bcs pk_fc			; ends inside or above its start
    36                          @ok:
    37  694e 60                 	rts
    38                          pk_fc:
    39  694f a906004c591e       	+ERROR E_FC
    40                          
    41                          ; A0 = A0 + the word at (A0): the next line
    42                          pk_nxt:
    43  6955 a720               	lda [a0]
    44  6957 18                 	clc
    45  6958 6520               	adc a0
    46  695a 8520               	sta a0
    47  695c 9002               	bcc @r
    48  695e e622               	inc a0+2
    49                          @r:
    50  6960 60                 	rts
    51                          
    52                          ; MLIST address: the program listing (as LIST shows it, each line ending with a line
    53                          ; feed) at address, then a zero byte. Says how long that is, the zero included
    54                          st_mlist:
    55  6961 207e82             	jsr evaladdr
    56  6964 a5048524a5068526   	+MOV32 d1,a1
    57  696c 209769             	jsr mltlen
    58  696f 20f468             	jsr memrange
    59  6972 d412d410           	+PUSH32 d4
    60  6976 d426d424           	+PUSH32 a1
    61  697a 20bb69             	jsr mlistto
    62  697d 204d0e             	jsr pstr
    63  6980 4c69737465642000   	!tx "Listed ",0
    64  6988 688514688516       	+POP32 d5
    65  698e 688510688512       	+POP32 d4
    66  6994 4c036a             	jmp pk_tail
    67                          
    68                          ; the length of the program's listing as MLIST makes it (every line with its line feed,
    69                          ; then a zero) -> D4. Keeps A1
    70                          mltlen:
    71  6997 a90100             	lda #1
    72  699a 8510               	sta d4
    73  699c 6412               	stz d4+2
    74  699e 203e6a             	jsr pk_first
    75                          @n:
    76  69a1 a720               	lda [a0]
    77  69a3 f015               	beq @ne
    78  69a5 20a519             	jsr linelen
    79  69a8 38                 	sec				; + 1
    80  69a9 a510               	lda d4
    81  69ab 6500               	adc d0
    82  69ad 8510               	sta d4
    83  69af a512               	lda d4+2
    84  69b1 6502               	adc d0+2
    85  69b3 8512               	sta d4+2
    86  69b5 205569             	jsr pk_nxt
    87  69b8 80e7               	bra @n
    88                          @ne:
    89  69ba 60                 	rts
    90                          
    91                          ; list the program at A1, as LIST shows it, each line ending with a line feed, then a
    92                          ; zero (the room was checked: mltlen). Keeps D4
    93                          mlistto:
    94  69bb d412d410           	+PUSH32 d4
    95  69bf a0d007a5249738c8...	+STD32 a1,D_OUTPTR		; putc writes there now
    96  69cc 203e6a             	jsr pk_first
    97                          @l:
    98  69cf a720               	lda [a0]
    99  69d1 f008               	beq @e
   100  69d3 20761a             	jsr listline
   101  69d6 205569             	jsr pk_nxt
   102  69d9 80f4               	bra @l
   103                          @e:
   104  69db a0d007b7388520c8...	+LDD32 D_OUTPTR,a0
   105  69e8 e220               	+A8
   106  69ea a900               	lda #0
   107  69ec 8720               	sta [a0]
   108  69ee c220               	+A16
   109  69f0 a0d007a900009738...	+CLRD32 D_OUTPTR		; back on the screen
   110  69fc 688510688512       	+POP32 d4
   111  6a02 60                 	rts
   112                          
   113                          ; print D4 as pdechex does, then " bytes at $" and D5 in 6 hex digits, a new line
   114                          pk_tail:
   115  6a03 d416d414           	+PUSH32 d5
   116  6a07 a5108504a5128506   	+MOV32 d4,d1
   117  6a0f 203e6d             	jsr pdechex
   118  6a12 204d0e             	jsr pstr
   119  6a15 2062797465732061...	!tx " bytes at $",0
   120  6a21 688504688506       	+POP32 d1
   121  6a27 a90600             	lda #6
   122  6a2a 20306a             	jsr pk_hex
   123  6a2d 4c300e             	jmp crlf
   124                          
   125                          ; print D1 in hex, at least A digits
   126                          pk_hex:
   127  6a30 8508               	sta d2
   128  6a32 640a               	stz d2+2
   129  6a34 64006402           	+CLR32 d0
   130  6a38 20768d             	jsr hextext
   131  6a3b 4c7c0e             	jmp puts
   132                          
   133                          ; A0 = the first line (D_SIZE(A6))
   134                          pk_first:
   135  6a3e a90040             	lda #D_SIZE
   136  6a41 a22000             	ldx #a0
   137                          	; fall into pk_lea
   138                          
   139                          ; the pseudo register at X = A6 + A
   140                          pk_lea:
   141  6a44 18                 	clc
   142  6a45 6538               	adc a6
   143  6a47 9500               	sta 0,x
   144  6a49 a53a               	lda a6+2
   145  6a4b 690000             	adc #0
   146  6a4e 9502               	sta 2,x
   147  6a50 60                 	rts
   148                          
   149                          ; INGEST address: the text at address, up to a zero byte, is merged into the program a
   150                          ; line at a time, as if it had been typed: a numbered line goes in (replacing one with
   151                          ; that number), a number on its own deletes that line. Blank lines are skipped; lines
   152                          ; end with a line feed, a carriage return, or both. The variables are cleared afterwards
   153                          st_ingest:
   154  6a51 207e82             	jsr evaladdr
   155  6a54 a5048528a506852a   	+MOV32 d1,a2
   156  6a5c a5048520a5068522   	+MOV32 d1,a0			; find the end
   157                          @z:
   158  6a64 a522c92000d005a5...	+CMPI32 X1CEND,a0
   159  6a70 9003               	bcc @z1
   160  6a72 4c4f69             	jmp pk_fc			; no zero before the end of memory
   161                          @z1:
   162  6a75 a720               	lda [a0]
   163  6a77 e620d002e622       	+INC32 a0
   164  6a7d 29ff00             	and #$00ff
   165  6a80 d0e2               	bne @z
   166  6a82 a5208510a5228512   	+MOV32 a0,d4
   167  6a8a 38a510e5288510a5...	+SUB32 a2,d4			; its length (with the zero)
   168  6a97 a5288524a52a8526   	+MOV32 a2,a1
   169  6a9f 200669             	jsr pk_inblk			; it mustn't be where the program goes (or in low memory)
   170  6aa2 a0d407a5289738c8...	+STD32 a2,D_INGP
   171  6aaf a0d807a900009738...	+CLRD32 D_INGN
   172  6abb a0dc07a900009738...	+CLRD32 D_INGL
   173                          @line:
   174  6ac7 a0dc07             	ldy #D_INGL
   175  6aca 20a56c             	jsr pk_incd
   176  6acd a0d407b7388528c8...	+LDD32 D_INGP,a2
   177  6ada 202f6b             	jsr ingline			; -> A2 at the line's end
   178                          @eol:
   179  6add a728               	lda [a2]			; past the line end: CR, LF or CR LF
   180  6adf 29ff00             	and #$00ff
   181  6ae2 f02b               	beq @done
   182  6ae4 e628d002e62a       	+INC32 a2
   183  6aea c90d00             	cmp #13
   184  6aed d010               	bne @nx
   185  6aef a728               	lda [a2]
   186  6af1 29ff00             	and #$00ff
   187  6af4 c90a00             	cmp #10
   188  6af7 d006               	bne @nx
   189  6af9 e628d002e62a       	+INC32 a2
   190                          @nx:
   191  6aff a0d407a5289738c8...	+STD32 a2,D_INGP
   192  6b0c 4cc76a             	jmp @line
   193                          @done:
   194  6b0f 20b46c             	jsr pk_clr
   195  6b12 204d0e             	jsr pstr
   196  6b15 496e676573746564...	!tx "Ingested ",0
   197  6b1f a0d807b7388504c8...	+LDD32 D_INGN,d1
   198  6b2c 4cc46c             	jmp pk_lines
   199                          
   200                          ; one line of text at A2 (ending with a zero, a CR or a LF) into the program, as if it
   201                          ; had been typed: a numbered line goes in (replacing one with that number), a number on
   202                          ; its own deletes that line, a blank line is skipped (INGEST, LOADTEXT). -> A2 at the
   203                          ; line's end. The variables are cleared (clear_all). A line without a number: a message
   204                          ; ("Line D_INGL of the text ...") and Syntax error; one too long: Line too long. Changes
   205                          ; A5 and every pseudo register but A6
   206                          ingline:
   207                          @sp:
   208  6b2f a728               	lda [a2]			; leading spaces and tabs
   209  6b31 29ff00             	and #$00ff
   210  6b34 c92000             	cmp #' '
   211  6b37 f005               	beq @sk
   212  6b39 c90900             	cmp #9
   213  6b3c d008               	bne @se
   214                          @sk:
   215  6b3e e628d002e62a       	+INC32 a2
   216  6b44 80e9               	bra @sp
   217                          @se:
   218  6b46 c90000             	cmp #0
   219  6b49 d001               	bne @s1
   220  6b4b 60                 	rts
   221                          @s1:
   222  6b4c c90d00             	cmp #13
   223  6b4f f005               	beq @e1				; a blank line
   224  6b51 c90a00             	cmp #10
   225  6b54 d001               	bne @s2
   226                          @e1:
   227  6b56 60                 	rts
   228                          @s2:
   229                          	; the line, up to its end, into a temporary copy (tabs made spaces)
   230  6b57 a00000             	ldy #0
   231                          @ll:
   232  6b5a b728               	lda [a2],y
   233  6b5c 29ff00             	and #$00ff
   234  6b5f f013               	beq @le
   235  6b61 c90d00             	cmp #13
   236  6b64 f00e               	beq @le
   237  6b66 c90a00             	cmp #10
   238  6b69 f009               	beq @le
   239  6b6b c8                 	iny
   240  6b6c d0ec               	bne @ll				; (65536 or more: too long)
   241                          @ls:
   242  6b6e a914004c591e       	+ERROR E_LL
   243                          @le:
   244  6b74 c0ffff             	cpy #$ffff
   245  6b77 f0f5               	beq @ls				; (with the zero, more than 65535)
   246  6b79 840c               	sty d3
   247  6b7b 640e               	stz d3+2
   248  6b7d c8                 	iny
   249  6b7e 8400               	sty d0
   250  6b80 6402               	stz d0+2
   251  6b82 d42ad428           	+PUSH32 a2
   252  6b86 d40ed40c           	+PUSH32 d3
   253  6b8a 20b57d             	jsr talloc			; -> A0
   254  6b8d 68850c68850e       	+POP32 d3
   255  6b93 68852868852a       	+POP32 a2
   256  6b99 a5208534a5228536   	+MOV32 a0,a5
   257  6ba1 a00000             	ldy #0
   258  6ba4 e220               	+A8
   259                          @cl:
   260  6ba6 c40c               	cpy d3
   261  6ba8 f00d               	beq @ce
   262  6baa b728               	lda [a2],y
   263  6bac c909               	cmp #9
   264  6bae d002               	bne @cs
   265  6bb0 a920               	lda #' '
   266                          @cs:
   267  6bb2 9720               	sta [a0],y
   268  6bb4 c8                 	iny
   269  6bb5 80ef               	bra @cl
   270                          @ce:
   271  6bb7 a900               	lda #0
   272  6bb9 9720               	sta [a0],y
   273  6bbb c220               	+A16
   274  6bbd 18a528650c8528a5...	+ADD32 d3,a2
   275  6bca a0d407a5289738c8...	+STD32 a2,D_INGP		; (at the end of this line)
   276  6bd7 a73429ff00         	+GETC a5
   277  6bdc 8500               	sta d0
   278  6bde 6402               	stz d0+2
   279  6be0 203010             	jsr isdigit
   280  6be3 9003               	bcc @dg
   281  6be5 4c4c6c             	jmp @nonum
   282                          @dg:
   283                          	; the same as a line typed in
   284  6be8 20b505             	jsr linenum
   285  6beb a500851ca502851e   	+MOV32 d0,d7
   286  6bf3 20d70f             	jsr skipsp
   287  6bf6 a90003             	lda #D_CRUNCH
   288  6bf9 a22400             	ldx #a1
   289  6bfc 20446a             	jsr pk_lea
   290  6bff 205111             	jsr crunch
   291  6c02 a5248518a526851a   	+MOV32 a1,d6
   292  6c0a a90003             	lda #D_CRUNCH
   293  6c0d a22000             	ldx #a0
   294  6c10 20446a             	jsr pk_lea
   295  6c13 38a518e5208518a5...	+SUB32 a0,d6
   296  6c20 a51ac90000d005a5...	+CMPI32 1,d6
   297  6c2c d004               	bne @ins
   298  6c2e 6418641a           	+CLR32 d6			; just a number: delete that line
   299                          @ins:
   300  6c32 20710b             	jsr edit_line
   301  6c35 200c0d             	jsr clear_all
   302  6c38 a0d807             	ldy #D_INGN
   303  6c3b 20a56c             	jsr pk_incd
   304  6c3e a0d407b7388528c8...	+LDD32 D_INGP,a2
   305  6c4b 60                 	rts
   306                          @nonum:
   307  6c4c 20b46c             	jsr pk_clr
   308  6c4f 204d0e             	jsr pstr
   309  6c52 4c696e652000       	!tx "Line ",0
   310  6c58 64006402           	+CLR32 d0
   311  6c5c a0dc07b7388504c8...	+LDD32 D_INGL,d1
   312  6c69 20260f             	jsr pint
   313  6c6c 204d0e             	jsr pstr
   314  6c6f 206f662074686520...	!tx " of the text has no line number: ",0
   315  6c91 a5348520a5368522   	+MOV32 a5,a0
   316  6c99 207c0e             	jsr puts
   317  6c9c 20300e             	jsr crlf
   318  6c9f a900004c591e       	+ERROR E_SN
   319                          
   320                          ; the long at D_x(A6) (Y = x) plus one
   321                          pk_incd:
   322  6ca5 b738               	lda [a6],y
   323  6ca7 1a                 	inc
   324  6ca8 9738               	sta [a6],y
   325  6caa d007               	bne @r
   326  6cac c8                 	iny
   327  6cad c8                 	iny
   328  6cae b738               	lda [a6],y
   329  6cb0 1a                 	inc
   330  6cb1 9738               	sta [a6],y
   331                          @r:
   332  6cb3 60                 	rts
   333                          
   334                          ; the program has changed: clear the variables, can't CONTinue
   335                          pk_clr:
   336  6cb4 200c0d             	jsr clear_all
   337  6cb7 a04000a900009738...	+CLRD32 D_CONTPTR
   338  6cc3 60                 	rts
   339                          
   340                          ; print D1 (unsigned), then " lines", a new line, and back to Ready
   341                          pk_lines:
   342  6cc4 64006402           	+CLR32 d0
   343  6cc8 20260f             	jsr pint
   344  6ccb 204d0e             	jsr pstr
   345  6cce 206c696e65730d00   	!tx " lines",13,0
   346  6cd6 4c9104             	jmp ready			; (the program has changed: anything running stops)
   347                          
   348                          ; ---------------------------------------------------------------- PACK, UNPACK
   349                          
   350                          ; a big endian long at A0 (any address) -> D0, A0 after it
   351                          getlong:
   352  6cd9 a00200             	ldy #2
   353  6cdc b720               	lda [a0],y
   354  6cde eb                 	xba
   355  6cdf 8500               	sta d0
   356  6ce1 a720               	lda [a0]
   357  6ce3 eb                 	xba
   358  6ce4 8502               	sta d0+2
   359  6ce6 18a5206904008520...	+ADDI32 4,a0
   360  6cf5 60                 	rts
   361                          ; D0 as a big endian long at A1 (any address), A1 after it. keeps D0
   362                          putlong:
   363  6cf6 a502               	lda d0+2
   364  6cf8 eb                 	xba
   365  6cf9 8724               	sta [a1]
   366  6cfb a00200             	ldy #2
   367  6cfe a500               	lda d0
   368  6d00 eb                 	xba
   369  6d01 9724               	sta [a1],y
   370  6d03 18a5246904008524...	+ADDI32 4,a1
   371  6d12 60                 	rts
   372                          
   373                          ; the sum of D1 bytes at A0 -> D0 (a byte sum: the same whichever way round the words
   374                          ; and longs are). changes A0, D1
   375                          cksum:
   376  6d13 64006402           	+CLR32 d0
   377  6d17 a00000             	ldy #0
   378                          @l:
   379  6d1a a5040506           	+TST32 d1
   380  6d1e f01d               	beq @r
   381  6d20 b720               	lda [a0],y
   382  6d22 29ff00             	and #$00ff
   383  6d25 18                 	clc
   384  6d26 6500               	adc d0
   385  6d28 8500               	sta d0
   386  6d2a 9002               	bcc @n
   387  6d2c e602               	inc d0+2
   388                          @n:
   389  6d2e c8                 	iny
   390  6d2f d002               	bne @d
   391  6d31 e622               	inc a0+2			; on to the next 64K
   392                          @d:
   393  6d33 a504d002c606c604   	+DEC32 d1
   394  6d3b 80dd               	bra @l
   395                          @r:
   396  6d3d 60                 	rts
   397                          
   398                          ; print D1 as decimal, then " ($hex)"
   399                          pdechex:
   400  6d3e d406d404           	+PUSH32 d1
   401  6d42 64006402           	+CLR32 d0
   402  6d46 20260f             	jsr pint
   403  6d49 204d0e             	jsr pstr
   404  6d4c 20282400           	!tx " ($",0
   405  6d50 688504688506       	+POP32 d1
   406  6d56 a90100             	lda #1
   407  6d59 20306a             	jsr pk_hex
   408  6d5c a92900             	lda #')'
   409  6d5f 8500               	sta d0
   410  6d61 4c930d             	jmp putc
   411                          
   412                          ; one line header from A0 to A1 with its words and long the other way round (A0 = A1
   413                          ; is fine): little endian <-> big endian. -> X = the length word as it was at A0, A =
   414                          ; that word swapped
   415                          pk_swl:
   416  6d64 a00400             	ldy #4
   417  6d67 b720               	lda [a0],y
   418  6d69 eb                 	xba
   419  6d6a 48                 	pha
   420  6d6b a00200             	ldy #2
   421  6d6e b720               	lda [a0],y
   422  6d70 eb                 	xba
   423  6d71 a00400             	ldy #4
   424  6d74 9724               	sta [a1],y			; (the high and low words change places too)
   425  6d76 68                 	pla
   426  6d77 a00200             	ldy #2
   427  6d7a 9724               	sta [a1],y
   428  6d7c a720               	lda [a0]
   429  6d7e aa                 	tax
   430  6d7f eb                 	xba
   431  6d80 8724               	sta [a1]
   432  6d82 60                 	rts
   433                          
   434                          ; the line headers from A0 to A1 (the text is already there), up to the zero word.
   435                          ; Carry set: A0 is little endian (PACK); clear: A0 is big endian (UNPACK). A0 ends at
   436                          ; the zero word
   437                          pk_conv:
   438  6d83 08                 	php
   439                          @l:
   440  6d84 a720               	lda [a0]
   441  6d86 f01e               	beq @d
   442  6d88 20646d             	jsr pk_swl
   443  6d8b 28                 	plp
   444  6d8c 08                 	php
   445  6d8d 9001               	bcc @a
   446  6d8f 8a                 	txa
   447                          @a:
   448  6d90 48                 	pha
   449  6d91 18                 	clc
   450  6d92 6520               	adc a0
   451  6d94 8520               	sta a0
   452  6d96 9002               	bcc @b
   453  6d98 e622               	inc a0+2
   454                          @b:
   455  6d9a 68                 	pla
   456  6d9b 18                 	clc
   457  6d9c 6524               	adc a1
   458  6d9e 8524               	sta a1
   459  6da0 90e2               	bcc @l
   460  6da2 e626               	inc a1+2
   461  6da4 80de               	bra @l
   462                          @d:
   463  6da6 28                 	plp
   464  6da7 60                 	rts
   465                          
   466                          ; PACK address: the program, packed (see PACKVER) at address
   467                          st_pack:
   468  6da8 207e82             	jsr evaladdr
   469  6dab a5048524a5068526   	+MOV32 d1,a1			; where
   470  6db3 20dc6d             	jsr pklen
   471                          	; it has to be in RAM, not in the stack's low memory, not in BASIC's own block
   472  6db6 20f468             	jsr memrange
   473  6db9 d426d424           	+PUSH32 a1
   474  6dbd 201d6e             	jsr packto
   475  6dc0 688514688516       	+POP32 d5
   476  6dc6 204d0e             	jsr pstr
   477  6dc9 5061636b65642000   	!tx "Packed ",0
   478  6dd1 4c036a             	jmp pk_tail
   479                          pk_sig:
   480  6dd4 494d4c4250524f47   	!tx "IMLBPROG"
   481                          
   482                          ; D3.L = the program's lines' length (with the zero word), D4.L = the length of a pack of
   483                          ; them. Keeps the rest
   484                          pklen:
   485  6ddc a01000b738850cc8...	+LDD32 D_PRGEND,d3
   486  6de9 18a50c6902c0850c...	+ADDI32 2-D_SIZE,d3
   487  6df8 38a50ce538850ca5...	+SUB32 a6,d3
   488  6e05 a50c8510a50e8512   	+MOV32 d3,d4
   489  6e0d 18a5106914008510...	+ADDI32 PK_HDR,d4
   490  6e1c 60                 	rts
   491                          
   492                          ; pack the program (D3 from pklen) at A1: the header, then the lines, their headers big
   493                          ; endian as the 68000 has them. Keeps D3-D7/A2-A6
   494                          packto:
   495  6e1d d426d424           	+PUSH32 a1
   496  6e21 a00600             	ldy #6
   497                          @s:
   498  6e24 b9d46d             	lda pk_sig,y
   499  6e27 9724               	sta [a1],y
   500  6e29 88                 	dey
   501  6e2a 88                 	dey
   502  6e2b 10f7               	bpl @s
   503  6e2d 18a5246908008524...	+ADDI32 8,a1
   504  6e3c a903008500a90000...	+LDI32 PACKVER,d0
   505  6e46 20f66c             	jsr putlong
   506  6e49 a50c8500a50e8502   	+MOV32 d3,d0
   507  6e51 20f66c             	jsr putlong
   508  6e54 203e6a             	jsr pk_first
   509  6e57 a50c8504a50e8506   	+MOV32 d3,d1
   510  6e5f 20136d             	jsr cksum
   511  6e62 20f66c             	jsr putlong
   512  6e65 203e6a             	jsr pk_first			; the lines
   513  6e68 a50c8500a50e8502   	+MOV32 d3,d0
   514  6e70 20f57d             	jsr copyb
   515                          	; their headers big endian, as the 68000 has them
   516  6e73 a301               	lda 1,s
   517  6e75 8524               	sta a1
   518  6e77 a303               	lda 3,s
   519  6e79 8526               	sta a1+2
   520  6e7b 18a5246914008524...	+ADDI32 PK_HDR,a1
   521  6e8a 203e6a             	jsr pk_first
   522  6e8d 38                 	sec
   523  6e8e 20836d             	jsr pk_conv
   524  6e91 68                 	pla
   525  6e92 68                 	pla
   526  6e93 60                 	rts
   527                          
   528                          ; UNPACK address: replace the program with the one packed at address (the variables
   529                          ; are cleared). Everything is checked before the program is touched
   530                          st_unpack:
   531  6e94 207e82             	jsr evaladdr
   532  6e97 a5048528a506852a   	+MOV32 d1,a2			; the pack
   533  6e9f a90000851ca92000...	+LDI32 X1CEND,d7		; (it can be anywhere in memory)
   534  6ea9 20c46e             	jsr unpackfrom
   535  6eac 204d0e             	jsr pstr
   536  6eaf 556e7061636b6564...	!tx "Unpacked ",0
   537  6eb9 a5148504a5168506   	+MOV32 d5,d1
   538  6ec1 4cc46c             	jmp pk_lines
   539                          
   540                          ; replace the program with the pack at A2, which can't go past D7 (the variables are
   541                          ; cleared, the files closed) -> D5.L = the lines. Everything is checked before the program
   542                          ; is touched: Not a packed program, Packed by another BASIC version, Out of memory
   543                          unpackfrom:
   544  6ec4 a5288500a52a8502   	+MOV32 a2,d0
   545  6ecc 18a5006914008500...	+ADDI32 PK_HDR,d0
   546  6edb a502c51ed004a500...	+CMP32 d7,d0
   547  6ee5 f002               	beq +
   548  6ee7 b044               	bcs @np
   549                          +
   550  6ee9 a00600             	ldy #6
   551                          @s:
   552  6eec b728               	lda [a2],y
   553  6eee d9d46d             	cmp pk_sig,y
   554  6ef1 d03a               	bne @np
   555  6ef3 88                 	dey
   556  6ef4 88                 	dey
   557  6ef5 10f5               	bpl @s
   558  6ef7 a5288520a52a8522   	+MOV32 a2,a0
   559  6eff 18a5206908008520...	+ADDI32 8,a0
   560  6f0e 20d96c             	jsr getlong
   561  6f11 a500d002c602c600   	+DEC32 d0			; (1 or 2)
   562  6f19 a502c90000d005a5...	+CMPI32 PACKVER,d0
   563  6f25 9012               	bcc @v
   564  6f27 a91f004c591e       	+ERROR E_PV
   565                          @np:
   566  6f2d a91e004c591e       	+ERROR E_NP
   567                          @om:
   568  6f33 a901004c591e       	+ERROR E_OM
   569                          @v:
   570  6f39 20d96c             	jsr getlong
   571  6f3c a500850ca502850e   	+MOV32 d0,d3			; the lines' length
   572  6f44 20d96c             	jsr getlong
   573  6f47 a5008510a5028512   	+MOV32 d0,d4			; their checksum
   574                          	; a sensible length that fits (with room to spare) in this block
   575  6f4f a50ec90000d005a5...	+CMPI32 2,d3			; (2: an empty program, just the zero word)
   576  6f5b 90d0               	bcc @np
   577  6f5d a50c               	lda d3
   578  6f5f 4a                 	lsr
   579  6f60 b0cb               	bcs @np
   580  6f62 a5288500a52a8502   	+MOV32 a2,d0
   581  6f6a 18a5006914008500...	+ADDI32 PK_HDR,d0
   582  6f79 18a500650c8500a5...	+ADD32 d3,d0
   583  6f86 a502c51ed004a500...	+CMP32 d7,d0
   584  6f90 f002               	beq +
   585  6f92 b099               	bcs @np
   586                          +
   587  6f94 a90044             	lda #D_SIZE+1024
   588  6f97 a22000             	ldx #a0
   589  6f9a 20446a             	jsr pk_lea
   590  6f9d 18a520650c8520a5...	+ADD32 d3,a0
   591  6faa a00c00b7388540c8...	+LDD32 D_MEMTOP,t0
   592  6fb7 a522c542d004a520...	+CMP32 t0,a0
   593  6fc1 9003               	bcc @o1
   594  6fc3 4c336f             	jmp @om
   595                          @o1:
   596  6fc6 20f670             	jsr pk_pkl			; A0 = the pack's lines
   597  6fc9 a50c8504a50e8506   	+MOV32 d3,d1
   598  6fd1 20136d             	jsr cksum
   599  6fd4 a502c512d004a500...	+CMP32 d4,d0
   600  6fde f003               	beq @c1
   601  6fe0 4c2d6f             	jmp @np
   602                          @c1:
   603                          	; the lines: each one's length is even and big enough, the numbers go up, the
   604                          	; text ends with a zero, and the zero word comes right at the end
   605  6fe3 20f670             	jsr pk_pkl			; this line
   606  6fe6 a520852ca522852e   	+MOV32 a0,a3
   607  6fee 18a52c650c852ca5...	+ADD32 d3,a3
   608  6ffb 38a52ce90200852c...	+SUBI32 2,a3			; where the zero word has to be
   609  700a 64146416           	+CLR32 d5			; lines
   610  700e 6418641a           	+CLR32 d6			; the next number has to be at least this
   611                          @ln:
   612  7012 a720               	lda [a0]			; the length (big endian)
   613  7014 eb                 	xba
   614  7015 8500               	sta d0
   615  7017 6402               	stz d0+2
   616  7019 a500               	lda d0				; (xba sets Z from 8 bits only)
   617  701b d003               	bne @nz
   618  701d 4ca970             	jmp @end
   619                          @nz:
   620  7020 4a                 	lsr
   621  7021 b072               	bcs @np2
   622  7023 a500               	lda d0
   623  7025 c90700             	cmp #LH+1
   624  7028 906b               	bcc @np2
   625  702a a5208524a5228526   	+MOV32 a0,a1
   626  7032 18a52465008524a5...	+ADD32 d0,a1			; the next line
   627  703f a526c52ed004a524...	+CMP32 a3,a1
   628  7049 f002               	beq @in
   629  704b b048               	bcs @np2
   630                          @in:
   631  704d a00200             	ldy #2				; the number (big endian)
   632  7050 b720               	lda [a0],y
   633  7052 eb                 	xba
   634  7053 8506               	sta d1+2
   635  7055 a00400             	ldy #4
   636  7058 b720               	lda [a0],y
   637  705a eb                 	xba
   638  705b 8504               	sta d1
   639  705d a506c9ffffd005a5...	+CMPI32 DIRECT,d1
   640  7069 b02a               	bcs @np2
   641  706b a506c51ad004a504...	+CMP32 d6,d1
   642  7075 901e               	bcc @np2
   643  7077 a5048518a506851a   	+MOV32 d1,d6
   644  707f e618d002e61a       	+INC32 d6
   645  7085 a400               	ldy d0				; the text's zero (or the padding after it)
   646  7087 88                 	dey
   647  7088 88                 	dey
   648  7089 b720               	lda [a0],y
   649  708b 8900ff             	bit #$ff00
   650  708e f008               	beq @zok
   651  7090 89ff00             	bit #$00ff
   652  7093 f003               	beq @zok
   653                          @np2:
   654  7095 4c2d6f             	jmp @np
   655                          @zok:
   656  7098 e614d002e616       	+INC32 d5
   657  709e a5248520a5268522   	+MOV32 a1,a0
   658  70a6 4c1270             	jmp @ln
   659                          @end:
   660  70a9 a522c52ed004a520...	+CMP32 a3,a0
   661  70b3 d0e0               	bne @np2
   662                          	; all good: in it goes
   663  70b5 d416d414           	+PUSH32 d5
   664  70b9 20f670             	jsr pk_pkl
   665  70bc a90040             	lda #D_SIZE
   666  70bf a22400             	ldx #a1
   667  70c2 20446a             	jsr pk_lea
   668  70c5 a50c8500a50e8502   	+MOV32 d3,d0
   669  70cd 20095b             	jsr movebytes
   670  70d0 203e6a             	jsr pk_first			; the headers little endian
   671  70d3 a5208524a5228526   	+MOV32 a0,a1
   672  70db 18                 	clc
   673  70dc 20836d             	jsr pk_conv
   674  70df a01000a5209738c8...	+STD32 a0,D_PRGEND		; (the zero word)
   675  70ec 20b46c             	jsr pk_clr
   676  70ef 688514688516       	+POP32 d5
   677  70f5 60                 	rts
   678                          
   679                          ; A0 = the pack's lines (A2 + PK_HDR)
   680                          pk_pkl:
   681  70f6 a5288520a52a8522   	+MOV32 a2,a0
   682  70fe 18a5206914008520...	+ADDI32 PK_HDR,a0
   683  710d 60                 	rts
   684                          
   685                          ; ---------------------------------------------------------------- big ellipses
   686                          
   687                          ; FACC (or FARG) = ((the long at X) op (the long at Y)) / 2, op: carry clear +, set -;
   688                          ; then stored at D_xxx(A6), A = xxx
   689                          pk_eh:
   690  710e 48                 	pha
   691  710f 08                 	php
   692  7110 5a                 	phy
   693  7111 203571             	jsr pk_ldx
   694  7114 202074             	jsr bf_ldi
   695  7117 fa                 	plx
   696  7118 203571             	jsr pk_ldx
   697  711b 202574             	jsr bf_argi
   698  711e a20400             	ldx #FP_ADD-FP_INIT
   699  7121 28                 	plp
   700  7122 9001               	bcc @a
   701  7124 e8                 	inx				; FP_SUB
   702                          @a:
   703  7125 207574             	jsr pk_fx
   704  7128 206974             	jsr bf_half
   705  712b 68                 	pla
   706  712c a22c00             	ldx #a3
   707  712f 20446a             	jsr pk_lea
   708  7132 4c5174             	jmp bf_st
   709                          
   710                          ; D1 = the pseudo register at X
   711                          pk_ldx:
   712  7135 b500               	lda 0,x
   713  7137 8504               	sta d1
   714  7139 b502               	lda 2,x
   715  713b 8506               	sta d1+2
   716  713d 60                 	rts
   717                          
   718                          ; A1-A4 = the four D_E.. addresses from pk_etab+Y (Y = 0 rows, 8 columns)
   719                          pk_ld4:
   720  713e a22400             	ldx #a1
   721                          @l:
   722  7141 b95371             	lda pk_etab,y
   723  7144 20446a             	jsr pk_lea
   724  7147 c8                 	iny
   725  7148 c8                 	iny
   726  7149 e8                 	inx
   727  714a e8                 	inx
   728  714b e8                 	inx
   729  714c e8                 	inx
   730  714d e03400             	cpx #a1+16
   731  7150 d0ef               	bne @l
   732  7152 60                 	rts
   733                          pk_etab:
   734  7153 a007b8079407ac07   	!word D_ECY, D_EB, D_ECX, D_EA	; rows
   735  715b 9407ac07a007b807   	!word D_ECX, D_EA, D_ECY, D_EB	; columns
   736                          
   737                          ; is the loop over: the pseudo register at X (not negative) >= A (the screen size), or
   738                          ; greater than D0 (signed)? carry set if so
   739                          pk_lim:
   740  7163 8540               	sta t0
   741  7165 b502               	lda 2,x
   742  7167 d016               	bne @y
   743  7169 b500               	lda 0,x
   744  716b c540               	cmp t0
   745  716d b010               	bcs @y
   746  716f 38                 	sec
   747  7170 a500               	lda d0
   748  7172 f500               	sbc 0,x
   749  7174 a502               	lda d0+2
   750  7176 f502               	sbc 2,x
   751  7178 5003               	bvc @v
   752  717a 490080             	eor #$8000
   753                          @v:
   754  717d 0a                 	asl				; carry = the sign of D0 - it
   755  717e 60                 	rts
   756                          @y:
   757  717f 38                 	sec
   758  7180 60                 	rts
   759                          
   760                          ; an ellipse in the rectangle D2-D5 (in order) more than 512 pixels across: worked out a
   761                          ; row (and, for the outline, a column) at a time on the screen, with floats. D6 = fill
   762                          ; (stack, after the pushes: D2 at 1,s, D3 5, D4 9, D5 13, D6 17, D7 21)
   763                          bigellipse:
   764  7181 a50ac512d004a508...	+CMP32 d4,d2
   765  718b d003               	bne @w
   766  718d 4ca547             	jmp dline			; no width: a line (D4 = D2 already)
   767                          @w:
   768  7190 a50ec516d004a50c...	+CMP32 d5,d3
   769  719a d003               	bne @h
   770  719c 4cf946             	jmp hline			; no height
   771                          @h:
   772  719f d41ed41c           	+PUSH32 d7
   773  71a3 d41ad418           	+PUSH32 d6
   774  71a7 d416d414           	+PUSH32 d5
   775  71ab d412d410           	+PUSH32 d4
   776  71af d40ed40c           	+PUSH32 d3
   777  71b3 d40ad408           	+PUSH32 d2
   778                          	; the middle and the half sizes
   779  71b7 a20800             	ldx #d2
   780  71ba a01000             	ldy #d4
   781  71bd a99407             	lda #D_ECX
   782  71c0 18                 	clc
   783  71c1 200e71             	jsr pk_eh
   784  71c4 a21000             	ldx #d4
   785  71c7 a00800             	ldy #d2
   786  71ca a9ac07             	lda #D_EA
   787  71cd 38                 	sec
   788  71ce 200e71             	jsr pk_eh
   789  71d1 a20c00             	ldx #d3
   790  71d4 a01400             	ldy #d5
   791  71d7 a9a007             	lda #D_ECY
   792  71da 18                 	clc
   793  71db 200e71             	jsr pk_eh
   794  71de a21400             	ldx #d5
   795  71e1 a00c00             	ldy #d3
   796  71e4 a9b807             	lda #D_EB
   797  71e7 38                 	sec
   798  71e8 200e71             	jsr pk_eh
   799                          	; the rows on the screen: x = middle +- a * sqrt(1 - ((y - middle) / b)^2)
   800  71eb a305               	lda 5,s
   801  71ed 850c               	sta d3
   802  71ef a307               	lda 7,s
   803  71f1 850e               	sta d3+2
   804  71f3 1004               	bpl @rl
   805  71f5 640c640e           	+CLR32 d3
   806                          @rl:
   807  71f9 a30d               	lda 13,s
   808  71fb 8500               	sta d0
   809  71fd a30f               	lda 15,s
   810  71ff 8502               	sta d0+2
   811  7201 a0e601b738         	+LDD D_GH
   812  7206 a20c00             	ldx #d3
   813  7209 206371             	jsr pk_lim
   814  720c b044               	bcs @rd
   815  720e a50c8504a50e8506   	+MOV32 d3,d1
   816  7216 a00000             	ldy #0
   817  7219 203e71             	jsr pk_ld4
   818  721c 20eb72             	jsr bf_span			; -> D2, D4 (or N set: no span)
   819  721f 3029               	bmi @rn
   820  7221 a315               	lda 21,s			; the color
   821  7223 851c               	sta d7
   822  7225 a317               	lda 23,s
   823  7227 851e               	sta d7+2
   824  7229 a311               	lda 17,s			; fill?
   825  722b 0313               	ora 19,s
   826  722d d018               	bne @rf
   827  722f 206446             	jsr pset
   828  7232 a508               	lda d2				; exg d2,d4
   829  7234 a610               	ldx d4
   830  7236 8510               	sta d4
   831  7238 8608               	stx d2
   832  723a a50a               	lda d2+2
   833  723c a612               	ldx d4+2
   834  723e 8512               	sta d4+2
   835  7240 860a               	stx d2+2
   836  7242 206446             	jsr pset
   837  7245 8003               	bra @rn
   838                          @rf:
   839  7247 20f946             	jsr hline
   840                          @rn:
   841  724a e60cd002e60e       	+INC32 d3
   842  7250 80a7               	bra @rl
   843                          @rd:
   844  7252 a311               	lda 17,s
   845  7254 0313               	ora 19,s
   846  7256 d06e               	bne @done
   847                          	; the outline needs the columns too (where it's steep, rows leave gaps)
   848  7258 a301               	lda 1,s
   849  725a 8508               	sta d2
   850  725c a303               	lda 3,s
   851  725e 850a               	sta d2+2
   852  7260 1004               	bpl @cl
   853  7262 6408640a           	+CLR32 d2
   854                          @cl:
   855  7266 a309               	lda 9,s
   856  7268 8500               	sta d0
   857  726a a30b               	lda 11,s
   858  726c 8502               	sta d0+2
   859  726e a0e401b738         	+LDD D_GW
   860  7273 a20800             	ldx #d2
   861  7276 206371             	jsr pk_lim
   862  7279 b04b               	bcs @done
   863  727b a5088504a50a8506   	+MOV32 d2,d1
   864  7283 d40ad408           	+PUSH32 d2
   865  7287 a00800             	ldy #8
   866  728a 203e71             	jsr pk_ld4
   867  728d 20eb72             	jsr bf_span			; -> D2, D4: the top and bottom
   868  7290 3026               	bmi @cn
   869  7292 a508850ca50a850e   	+MOV32 d2,d3
   870  729a a301               	lda 1,s
   871  729c 8508               	sta d2
   872  729e a303               	lda 3,s
   873  72a0 850a               	sta d2+2
   874  72a2 a319               	lda 25,s
   875  72a4 851c               	sta d7
   876  72a6 a31b               	lda 27,s
   877  72a8 851e               	sta d7+2
   878  72aa 206446             	jsr pset
   879  72ad a510850ca512850e   	+MOV32 d4,d3
   880  72b5 206446             	jsr pset
   881                          @cn:
   882  72b8 68850868850a       	+POP32 d2
   883  72be e608d002e60a       	+INC32 d2
   884  72c4 80a0               	bra @cl
   885                          @done:
   886  72c6 68850868850a       	+POP32 d2
   887  72cc 68850c68850e       	+POP32 d3
   888  72d2 688510688512       	+POP32 d4
   889  72d8 688514688516       	+POP32 d5
   890  72de 68851868851a       	+POP32 d6
   891  72e4 68851c68851e       	+POP32 d7
   892  72ea 60                 	rts
   893                          
   894                          ; for row (or column) D1 of an ellipse with middle (A1) and half size (A2) that way,
   895                          ; and middle (A3) and half size (A4) the other way: the two ends of the span across it
   896                          ; -> D2, D4 (clamped to -1..32767). N set (D0 = -1) if it doesn't reach that row. keeps
   897                          ; D3, D5-D7, A1-A4
   898                          bf_span:
   899  72eb d42ed42c           	+PUSH32 a3			; the other middle
   900  72ef 202074             	jsr bf_ldi			; ((D1 - middle) / half) ^ 2
   901  72f2 a5248520a5268522   	+MOV32 a1,a0
   902  72fa 203974             	jsr bf_arg
   903  72fd a20500             	ldx #FP_SUB-FP_INIT
   904  7300 207574             	jsr pk_fx
   905  7303 a5288520a52a8522   	+MOV32 a2,a0
   906  730b 203974             	jsr bf_arg
   907  730e a20300             	ldx #FP_DIV-FP_INIT
   908  7311 207574             	jsr pk_fx
   909  7314 a9e0fc8520a91b00...	+LDI32 FPACC,a0
   910  731e 203974             	jsr bf_arg
   911  7321 a20200             	ldx #FP_MUL-FP_INIT
   912  7324 207574             	jsr pk_fx
   913  7327 200174             	jsr pk_stet
   914  732a a92100             	lda #X+1			; 1 - that
   915  732d a20000             	ldx #0
   916  7330 207874             	jsr pk_fv
   917  7333 200c74             	jsr pk_aret
   918  7336 a20500             	ldx #FP_SUB-FP_INIT
   919  7339 207574             	jsr pk_fx
   920  733c a21300             	ldx #FP_CLASS-FP_INIT
   921  733f 207574             	jsr pk_fx
   922  7342 e220               	+A8
   923  7344 afbffc1b           	lda FPCOND
   924  7348 c220               	+A16
   925  734a 290200             	and #2
   926  734d d047               	bne @none			; negative: the ellipse doesn't reach this far
   927  734f a92100             	lda #X+1			; sqrt * the other half: how far either side
   928  7352 a21200             	ldx #FP_FUNC-FP_INIT
   929  7355 207874             	jsr pk_fv
   930  7358 a5308520a5328522   	+MOV32 a4,a0
   931  7360 203974             	jsr bf_arg
   932  7363 a20200             	ldx #FP_MUL-FP_INIT
   933  7366 207574             	jsr pk_fx
   934  7369 200174             	jsr pk_stet
   935  736c a20500             	ldx #FP_SUB-FP_INIT		; other middle - that
   936  736f 20aa73             	jsr pk_end
   937  7372 a5048508a506850a   	+MOV32 d1,d2
   938  737a a20400             	ldx #FP_ADD-FP_INIT		; other middle + that
   939  737d 20aa73             	jsr pk_end
   940  7380 a5048510a5068512   	+MOV32 d1,d4
   941  7388 68852c68852e       	+POP32 a3
   942  738e 64006402           	+CLR32 d0
   943  7392 a90000             	lda #0
   944  7395 60                 	rts
   945                          @none:
   946  7396 68852c68852e       	+POP32 a3
   947  739c a9ffff8500a9ffff...	+LDI32 -1,d0
   948  73a6 a9ffff             	lda #$ffff
   949  73a9 60                 	rts
   950                          
   951                          ; (bf_span) FACC = the other middle (pushed by bf_span) op D_ET (X = op) -> D1
   952                          pk_end:
   953  73aa da                 	phx
   954  73ab a305               	lda 5,s
   955  73ad 8520               	sta a0
   956  73af a307               	lda 7,s
   957  73b1 8522               	sta a0+2
   958  73b3 a9e0fc852ca91b00...	+LDI32 FPACC,a3
   959  73bd 206376             	jsr fcopy
   960  73c0 200c74             	jsr pk_aret
   961  73c3 fa                 	plx
   962  73c4 207574             	jsr pk_fx
   963                          	; fall into bf_int
   964                          
   965                          ; FACC rounded -> D1, clamped to -1..32767 (off the screen either way)
   966                          bf_int:
   967  73c7 a92700             	lda #X+7
   968  73ca a21200             	ldx #FP_FUNC-FP_INIT
   969  73cd 207874             	jsr pk_fv
   970  73d0 a21400             	ldx #FP_ISAVEC-FP_INIT
   971  73d3 207574             	jsr pk_fx
   972  73d6 20fc76             	jsr rdfpint
   973  73d9 a502               	lda d0+2
   974  73db 300e               	bmi @neg
   975  73dd 0500               	ora d0
   976  73df 0506               	ora d1+2
   977  73e1 d013               	bne @big
   978  73e3 a504               	lda d1
   979  73e5 c90080             	cmp #32768
   980  73e8 b00c               	bcs @big
   981  73ea 60                 	rts
   982                          @neg:
   983  73eb a9ffff8504a9ffff...	+LDI32 -1,d1
   984  73f5 60                 	rts
   985                          @big:
   986  73f6 a9ff7f8504a90000...	+LDI32 32767,d1
   987  7400 60                 	rts
   988                          
   989                          ; D_ET(A6) = FACC; FARG = D_ET(A6)
   990                          pk_stet:
   991  7401 a9c407             	lda #D_ET
   992  7404 a22c00             	ldx #a3
   993  7407 20446a             	jsr pk_lea
   994  740a 8045               	bra bf_st
   995                          pk_aret:
   996  740c a9c407             	lda #D_ET
   997  740f a22000             	ldx #a0
   998  7412 20446a             	jsr pk_lea
   999  7415 8022               	bra bf_arg
  1000                          
  1001                          ; A = the sign of D1 as a word ($0000 or $ffff)
  1002                          pk_sgn:
  1003  7417 a90000             	lda #0
  1004  741a a606               	ldx d1+2
  1005  741c 1001               	bpl @r
  1006  741e 3a                 	dec
  1007                          @r:
  1008  741f 60                 	rts
  1009                          
  1010                          ; D1 (32 bits, signed) -> FACC / FARG (D0 = its sign; keeps D1)
  1011                          bf_ldi:
  1012  7420 a92000             	lda #X
  1013  7423 8003               	bra pk_ild
  1014                          bf_argi:
  1015  7425 a96000             	lda #XA
  1016                          pk_ild:
  1017  7428 48                 	pha
  1018  7429 201774             	jsr pk_sgn
  1019  742c 8500               	sta d0
  1020  742e 8502               	sta d0+2
  1021  7430 20e376             	jsr wrfpint
  1022  7433 68                 	pla
  1023  7434 a20700             	ldx #FP_ILOAD-FP_INIT
  1024  7437 803f               	bra pk_fv
  1025                          ; FARG = the float at A0
  1026                          bf_arg:
  1027  7439 d42ed42c           	+PUSH32 a3
  1028  743d a9f0fc852ca91b00...	+LDI32 FPARG,a3
  1029  7447 206376             	jsr fcopy
  1030  744a 68852c68852e       	+POP32 a3
  1031  7450 60                 	rts
  1032                          ; the float at A3 = FACC
  1033                          bf_st:
  1034  7451 d422d420           	+PUSH32 a0
  1035  7455 a9e0fc8520a91b00...	+LDI32 FPACC,a0
  1036  745f 206376             	jsr fcopy
  1037  7462 688520688522       	+POP32 a0
  1038  7468 60                 	rts
  1039                          ; FACC = FACC / 2
  1040                          bf_half:
  1041  7469 a96200             	lda #XA+2
  1042  746c a20000             	ldx #0
  1043  746f 207874             	jsr pk_fv
  1044  7472 a20300             	ldx #FP_DIV-FP_INIT
  1045                          	; fall into pk_fx
  1046                          
  1047                          ; an FP command: A (8 bits) to FP_INIT+X; pk_fx sends X (FACC, 80 bit)
  1048                          pk_fx:
  1049  7475 a92000             	lda #X
  1050                          pk_fv:
  1051  7478 e220               	+A8
  1052  747a 9f40fc1b           	sta FP_INIT,x
  1053  747e c220               	+A16
  1054  7480 60                 	rts
  1055                          
  1056                          
  1057                          ; ---------------------------------------------------------------- DRAWTEXT, TEXTWIDTH
  1058                          
  1059                          ; A1 = the glyph in "font" of character A (not in the font: the box)
  1060                          pk_glyph:
  1061  7481 38                 	sec
  1062  7482 e92000             	sbc #32
  1063  7485 9005               	bcc @box
  1064  7487 c95f00             	cmp #95
  1065  748a 9003               	bcc @g
  1066                          @box:
  1067  748c a95f00             	lda #95
  1068                          @g:
  1069  748f 8524               	sta a1				; * 10
  1070  7491 0a                 	asl
  1071  7492 0a                 	asl
  1072  7493 6524               	adc a1
  1073  7495 0a                 	asl
  1074  7496 18                 	clc
  1075  7497 6900f7             	adc #font & $ffff
  1076  749a 8524               	sta a1
  1077  749c a91c00             	lda #(font >> 16) & $ffff
  1078  749f 690000             	adc #0
  1079  74a2 8526               	sta a1+2
  1080  74a4 60                 	rts
  1081                          
  1082                          ; a whole number (32 bits) to the long at D_xxx(A6), A = xxx
  1083                          pk_crd:
  1084  74a5 48                 	pha
  1085  74a6 206982             	jsr evalint
  1086  74a9 201774             	jsr pk_sgn
  1087  74ac c500               	cmp d0
  1088  74ae d010               	bne @fc
  1089  74b0 c502               	cmp d0+2
  1090  74b2 d00c               	bne @fc
  1091  74b4 7a                 	ply
  1092  74b5 a504               	lda d1
  1093  74b7 9738               	sta [a6],y
  1094  74b9 c8                 	iny
  1095  74ba c8                 	iny
  1096  74bb a506               	lda d1+2
  1097  74bd 9738               	sta [a6],y
  1098  74bf 60                 	rts
  1099                          @fc:
  1100  74c0 4c8383             	jmp fcerr
  1101                          
  1102                          ; D0 = the next character (peek): A = it, 8 bits
  1103                          pk_peek:
  1104  74c3 20ea0f             	jsr peek
  1105  74c6 a500               	lda d0
  1106  74c8 29ff00             	and #$00ff
  1107  74cb 60                 	rts
  1108                          
  1109                          ; DRAWTEXT(x, y, text$ [, color]): text in BASIC's font (see "font" at the end), the top
  1110                          ; left corner of the first letter at (x, y), in GRCOLOR or the color given. Only the
  1111                          ; letters' pixels are drawn; anything off the screen is left out
  1112                          st_drawtext:
  1113  74cc f40000             	pea 0				; parentheses?
  1114  74cf 20c374             	jsr pk_peek
  1115  74d2 c92800             	cmp #'('
  1116  74d5 d00b               	bne @a
  1117  74d7 e634d002e636       	+INC32 a5
  1118  74dd a90100             	lda #1
  1119  74e0 8301               	sta 1,s
  1120                          @a:
  1121  74e2 a9c001             	lda #D_GARG
  1122  74e5 20a574             	jsr pk_crd
  1123  74e8 a92c00850020fb0f   	+EXPECT ','
  1124  74f0 a9c401             	lda #D_GARG+4
  1125  74f3 20a574             	jsr pk_crd
  1126  74f6 a92c00850020fb0f   	+EXPECT ','
  1127  74fe 205882             	jsr evalstr
  1128  7501 a08600             	ldy #D_VA+6			; the text: pointer, then length (on top)
  1129  7504 b738               	lda [a6],y
  1130  7506 48                 	pha
  1131  7507 a08400             	ldy #D_VA+4
  1132  750a b738               	lda [a6],y
  1133  750c 48                 	pha
  1134  750d a08a00             	ldy #D_VA+10
  1135  7510 b738               	lda [a6],y
  1136  7512 48                 	pha
  1137  7513 a08800             	ldy #D_VA+8
  1138  7516 b738               	lda [a6],y
  1139  7518 48                 	pha
  1140  7519 a90200             	lda #2
  1141  751c a0e0019738         	+STD D_GCNT
  1142  7521 20c374             	jsr pk_peek
  1143  7524 c92c00             	cmp #','
  1144  7527 d014               	bne @nc
  1145  7529 e634d002e636       	+INC32 a5
  1146  752f a9c801             	lda #D_GARG+8
  1147  7532 20a574             	jsr pk_crd
  1148  7535 a90300             	lda #3
  1149  7538 a0e0019738         	+STD D_GCNT
  1150                          @nc:
  1151  753d a309               	lda 9,s
  1152  753f f008               	beq @np
  1153  7541 a92900850020fb0f   	+EXPECT ')'
  1154                          @np:
  1155  7549 202c45             	jsr gsetup			; (not a graphics mode: Illegal function call)
  1156  754c a90200             	lda #2
  1157  754f 8500               	sta d0
  1158  7551 6402               	stz d0+2
  1159  7553 20ef45             	jsr gcolor			; -> D7
  1160  7556 688510688512       	+POP32 d4			; characters
  1161  755c 68852868852a       	+POP32 a2
  1162  7562 68                 	pla
  1163  7563 a0c001b7388514c8...	+LDD32 D_GARG,d5		; x
  1164  7570 a0c401b7388518c8...	+LDD32 D_GARG+4,d6		; y
  1165                          @ch:
  1166  757d a5100512           	+TST32 d4
  1167  7581 f07f               	beq @r
  1168  7583 a510d002c612c610   	+DEC32 d4
  1169  758b a728               	lda [a2]
  1170  758d 29ff00             	and #$00ff
  1171  7590 e628d002e62a       	+INC32 a2
  1172  7596 208174             	jsr pk_glyph
  1173  7599 a724               	lda [a1]			; its width
  1174  759b 29ff00             	and #$00ff
  1175  759e 48                 	pha
  1176  759f e624d002e626       	+INC32 a1
  1177  75a5 a518850ca51a850e   	+MOV32 d6,d3			; row by row
  1178  75ad a90800             	lda #8
  1179  75b0 8530               	sta a4
  1180                          @row:
  1181  75b2 a724               	lda [a1]
  1182  75b4 29ff00             	and #$00ff
  1183  75b7 852c               	sta a3
  1184  75b9 e624d002e626       	+INC32 a1
  1185  75bf a52c               	lda a3
  1186  75c1 f025               	beq @rn				; nothing on this row
  1187  75c3 a5148508a516850a   	+MOV32 d5,d2
  1188                          @col:
  1189  75cb a508               	lda d2
  1190  75cd 38                 	sec
  1191  75ce e514               	sbc d5
  1192  75d0 c301               	cmp 1,s
  1193  75d2 b014               	bcs @rn
  1194  75d4 062c               	asl a3				; bit 7 is the left pixel
  1195  75d6 a52c               	lda a3
  1196  75d8 890001             	bit #$0100
  1197  75db f003               	beq @cn
  1198  75dd 206446             	jsr pset
  1199                          @cn:
  1200  75e0 e608d002e60a       	+INC32 d2
  1201  75e6 80e3               	bra @col
  1202                          @rn:
  1203  75e8 e60cd002e60e       	+INC32 d3
  1204  75ee c630               	dec a4
  1205  75f0 10c0               	bpl @row
  1206  75f2 68                 	pla
  1207  75f3 38                 	sec				; on to the next letter, a pixel further
  1208  75f4 6514               	adc d5
  1209  75f6 8514               	sta d5
  1210  75f8 a516               	lda d5+2
  1211  75fa 690000             	adc #0
  1212  75fd 8516               	sta d5+2
  1213  75ff 4c7d75             	jmp @ch
  1214                          @r:
  1215  7602 60                 	rts
  1216                          
  1217                          ; TEXTWIDTH(text$): how many pixels wide DRAWTEXT draws it (the letters and the 1 pixel
  1218                          ; gaps between them; 0 for "")
  1219                          fn_textwidth:
  1220  7603 20ec82             	jsr pstrarg
  1221  7606 a08400b7388528c8...	+LDD32 D_VA+4,a2
  1222  7613 a08800b7388510c8...	+LDD32 D_VA+8,d4
  1223  7620 64046406           	+CLR32 d1			; the width
  1224  7624 a5100512           	+TST32 d4
  1225  7628 f032               	beq @r
  1226                          @l:
  1227  762a a728               	lda [a2]
  1228  762c 29ff00             	and #$00ff
  1229  762f e628d002e62a       	+INC32 a2
  1230  7635 208174             	jsr pk_glyph
  1231  7638 a724               	lda [a1]
  1232  763a 29ff00             	and #$00ff
  1233  763d 38                 	sec				; and the gap after it
  1234  763e 6504               	adc d1
  1235  7640 8504               	sta d1
  1236  7642 9002               	bcc @n
  1237  7644 e606               	inc d1+2
  1238                          @n:
  1239  7646 a510d002c612c610   	+DEC32 d4
  1240  764e a5100512           	+TST32 d4
  1241  7652 d0d6               	bne @l
  1242  7654 a504d002c606c604   	+DEC32 d1			; (no gap after the last one)
  1243                          @r:
  1244  765c 64006402           	+CLR32 d0
  1245  7660 4c0083             	jmp setint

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
    29  7663 a00800             	ldy #8
    30  7666 b720               -	lda [a0],y
    31  7668 972c               	sta [a3],y
    32  766a 88                 	dey
    33  766b 88                 	dey
    34  766c 10f8               	bpl -
    35  766e 60                 	rts
    36                          
    37                          ; FPACC = the 10 bytes at D_VA+4 / at A0+4; and back. They keep the pseudo registers
    38                          nm_vain:
    39  766f 20a376             	jsr nm_pva
    40                          nm_fin:
    41  7672 a00000             	ldy #0
    42  7675 bb                 -	tyx
    43  7676 b780               	lda [nm_p],y
    44  7678 9fe0fc1b           	sta FPACC,x
    45  767c c8                 	iny
    46  767d c8                 	iny
    47  767e c00a00             	cpy #10
    48  7681 d0f2               	bne -
    49  7683 60                 	rts
    50                          nm_a0in:
    51  7684 20b376             	jsr nm_pa0
    52  7687 80e9               	bra nm_fin
    53                          nm_vaout:
    54  7689 20a376             	jsr nm_pva
    55  768c 8003               	bra nm_fout
    56                          nm_a0out:
    57  768e 20b376             	jsr nm_pa0
    58                          nm_fout:
    59  7691 a00000             	ldy #0
    60  7694 bb                 -	tyx
    61  7695 bfe0fc1b           	lda FPACC,x
    62  7699 9780               	sta [nm_p],y
    63  769b c8                 	iny
    64  769c c8                 	iny
    65  769d c00a00             	cpy #10
    66  76a0 d0f2               	bne -
    67  76a2 60                 	rts
    68                          nm_pva:
    69  76a3 18a5386984008580...	+LEAD D_VA+4,nm_p
    70  76b2 60                 	rts
    71                          nm_pa0:
    72  76b3 18                 	clc
    73  76b4 a520               	lda a0
    74  76b6 690400             	adc #4
    75  76b9 8580               	sta nm_p
    76  76bb a522               	lda a0+2
    77  76bd 690000             	adc #0
    78  76c0 8582               	sta nm_p+2
    79  76c2 60                 	rts
    80                          
    81                          ; FP_CLASS on FACC -> A = FPCOND
    82                          nm_class:
    83  76c3 e220               	+A8
    84  76c5 a920               	lda #X
    85  76c7 8f53fc1b           	sta FP_CLASS
    86  76cb afbffc1b           	lda FPCOND
    87  76cf c220               	+A16
    88  76d1 29ff00             	and #$00ff
    89  76d4 60                 	rts
    90                          
    91                          ; FACC after an operation: infinite -> Overflow, not a number -> Illegal function call
    92                          fcheck:
    93  76d5 20c376             	jsr nm_class
    94  76d8 892000             	bit #$20
    95  76db d038               	bne nm_ov
    96  76dd 891000             	bit #$10
    97  76e0 d039               	bne nm_fc
    98  76e2 60                 	rts
    99                          
   100                          ; D0:D1 to FPINT (little endian). keeps all registers
   101                          wrfpint:
   102  76e3 a504               	lda d1
   103  76e5 8fd8fc1b           	sta FPINT
   104  76e9 a506               	lda d1+2
   105  76eb 8fdafc1b           	sta FPINT+2
   106  76ef a500               	lda d0
   107  76f1 8fdcfc1b           	sta FPINT+4
   108  76f5 a502               	lda d0+2
   109  76f7 8fdefc1b           	sta FPINT+6
   110  76fb 60                 	rts
   111                          
   112                          ; FPINT -> D0:D1
   113                          rdfpint:
   114  76fc afd8fc1b           	lda FPINT
   115  7700 8504               	sta d1
   116  7702 afdafc1b           	lda FPINT+2
   117  7706 8506               	sta d1+2
   118  7708 afdcfc1b           	lda FPINT+4
   119  770c 8500               	sta d0
   120  770e afdefc1b           	lda FPINT+6
   121  7712 8502               	sta d0+2
   122  7714 60                 	rts
   123                          
   124                          nm_ov:
   125  7715 a904004c591e       	+ERROR E_OV
   126                          nm_fc:
   127  771b a906004c591e       	+ERROR E_FC
   128                          nm_tm:
   129  7721 a903004c591e       	+ERROR E_TM
   130                          nm_om:
   131  7727 a901004c591e       	+ERROR E_OM
   132                          nm_ls:
   133  772d a90c004c591e       	+ERROR E_LS
   134                          
   135                          ; the value at A0 to an integer (floats are rounded), in place -> D0:D1. keeps A0-A2
   136                          toint:
   137  7733 a720               	lda [a0]
   138  7735 c90100             	cmp #T_INT
   139  7738 d014               	bne @f
   140  773a a00400             	ldy #4				; D0:D1 = the 8 bytes at A0+4 (high long first)
   141  773d a20000             	ldx #0
   142  7740 b720               -	lda [a0],y
   143  7742 9500               	sta d0,x
   144  7744 c8                 	iny
   145  7745 c8                 	iny
   146  7746 e8                 	inx
   147  7747 e8                 	inx
   148  7748 e00800             	cpx #8
   149  774b d0f3               	bne -
   150  774d 60                 	rts
   151                          @f:
   152  774e c90200             	cmp #T_FLT
   153  7751 d0ce               	bne nm_tm
   154  7753 208476             	jsr nm_a0in
   155  7756 e220               	+A8
   156  7758 a927               	lda #X+7			; round
   157  775a 8f52fc1b           	sta FP_FUNC
   158  775e a920               	lda #X
   159  7760 8f54fc1b           	sta FP_ISAVEC
   160  7764 afbffc1b           	lda FPCOND
   161  7768 c220               	+A16
   162  776a 292000             	and #$20
   163  776d d0a6               	bne nm_ov
   164  776f 20fc76             	jsr rdfpint
   165  7772 a90100             	lda #T_INT
   166  7775 8720               	sta [a0]
   167  7777 a00400             	ldy #4
   168  777a a20000             	ldx #0
   169  777d b500               -	lda d0,x
   170  777f 9720               	sta [a0],y
   171  7781 c8                 	iny
   172  7782 c8                 	iny
   173  7783 e8                 	inx
   174  7784 e8                 	inx
   175  7785 e00800             	cpx #8
   176  7788 d0f3               	bne -
   177  778a 60                 	rts
   178                          
   179                          ; the value at A0 to a float, in place. keeps A0-A2 (and all the others)
   180                          toflt:
   181  778b a720               	lda [a0]
   182  778d c90200             	cmp #T_FLT
   183  7790 f03b               	beq @r
   184  7792 c90100             	cmp #T_INT
   185  7795 d08a               	bne nm_tm
   186  7797 a00800             	ldy #8				; FPINT = the low long, then the high long
   187  779a b720               	lda [a0],y
   188  779c 8fd8fc1b           	sta FPINT
   189  77a0 a00a00             	ldy #10
   190  77a3 b720               	lda [a0],y
   191  77a5 8fdafc1b           	sta FPINT+2
   192  77a9 a00400             	ldy #4
   193  77ac b720               	lda [a0],y
   194  77ae 8fdcfc1b           	sta FPINT+4
   195  77b2 a00600             	ldy #6
   196  77b5 b720               	lda [a0],y
   197  77b7 8fdefc1b           	sta FPINT+6
   198  77bb e220               	+A8
   199  77bd a920               	lda #X
   200  77bf 8f47fc1b           	sta FP_ILOAD
   201  77c3 c220               	+A16
   202  77c5 a90200             	lda #T_FLT
   203  77c8 8720               	sta [a0]
   204  77ca 208e76             	jsr nm_a0out
   205                          @r:
   206  77cd 60                 	rts
   207                          
   208                          ; compare D0:D1 with D2:D3 (signed) -> D4 = 1 equal, 2 less, 4 greater
   209                          cmp64:
   210  77ce a50a               	lda d2+2
   211  77d0 490080             	eor #$8000
   212  77d3 8598               	sta nm_s
   213  77d5 a502               	lda d0+2
   214  77d7 490080             	eor #$8000
   215  77da c598               	cmp nm_s
   216  77dc d012               	bne @ne
   217  77de a500               	lda d0
   218  77e0 c508               	cmp d2
   219  77e2 d00c               	bne @ne
   220  77e4 a506               	lda d1+2
   221  77e6 c50e               	cmp d3+2
   222  77e8 d006               	bne @ne
   223  77ea a504               	lda d1
   224  77ec c50c               	cmp d3
   225  77ee f00c               	beq nm_eq
   226                          @ne:
   227  77f0 9005               	bcc nm_lt
   228                          nm_gt:
   229  77f2 a90400             	lda #4
   230  77f5 8008               	bra nm_d4
   231                          nm_lt:
   232  77f7 a90200             	lda #2
   233  77fa 8003               	bra nm_d4
   234                          nm_eq:
   235  77fc a90100             	lda #1
   236                          nm_d4:
   237  77ff 8510               	sta d4
   238  7801 6412               	stz d4+2
   239  7803 60                 	rts
   240                          
   241                          ; compare the strings VB and VA -> D4 = 1 equal, 2 less, 4 greater
   242                          strcmp:
   243  7804 a09400b7388520c8...	+LDD32 D_VB+4,a0
   244  7811 a09800b7388500c8...	+LDD32 D_VB+8,d0
   245  781e a08400b7388524c8...	+LDD32 D_VA+4,a1
   246  782b a08800b7388504c8...	+LDD32 D_VA+8,d1
   247  7838 a502c506d004a500...	+CMP32 d1,d0			; the shorter length (strings are at most 65535 long)
   248  7842 a600               	ldx d0
   249  7844 9002               	bcc @m
   250  7846 a604               	ldx d1
   251                          @m:
   252  7848 a00000             	ldy #0
   253  784b e00000             	cpx #0
   254  784e f010               	beq @len
   255                          @l:
   256  7850 e220               	+A8
   257  7852 b720               	lda [a0],y
   258  7854 d724               	cmp [a1],y
   259  7856 c220               	+A16
   260  7858 909d               	bcc nm_lt
   261  785a d096               	bne nm_gt
   262  785c c8                 	iny
   263  785d ca                 	dex
   264  785e d0f0               	bne @l
   265                          @len:
   266  7860 a502c506d004a500...	+CMP32 d1,d0
   267  786a 908b               	bcc nm_lt
   268  786c d084               	bne nm_gt
   269  786e 808c               	bra nm_eq
   270                          
   271                          ; D0 = D0 * D1, the low 32 bits. keeps D1-D7
   272                          mul32lo:
   273  7870 209078             	jsr nm_mu
   274  7873 a5688500a56a8502   	+MOV32 rt_r,d0
   275  787b 60                 	rts
   276                          
   277                          ; D0:D1 = D0 * D1 (unsigned 32 x 32 -> 64). keeps D2-D7
   278                          umul32:
   279  787c 209078             	jsr nm_mu
   280  787f a5688504a56a8506   	+MOV32 rt_r,d1
   281  7887 a56c8500a56e8502   	+MOV32 rt_r+4,d0
   282  788f 60                 	rts
   283                          
   284                          nm_mu:
   285  7890 a5008560a5028562   	+MOV32 d0,rt_x
   286  7898 a5048564a5068566   	+MOV32 d1,rt_y
   287  78a0 4cf600             	jmp rt_mulu32
   288                          
   289                          ; D0:D1 = D0:D1 * D2:D3 (the low 64 bits). keeps D2-D7
   290                          mul64:
   291  78a3 a5048560a5068562   	+MOV32 d1,rt_x			; alo*blo, 64 bits
   292  78ab a50c8564a50e8566   	+MOV32 d3,rt_y
   293  78b3 20f600             	jsr rt_mulu32
   294  78b6 a20600             	ldx #6
   295  78b9 b568               -	lda rt_r,x
   296  78bb 9588               	sta nm_w,x
   297  78bd ca                 	dex
   298  78be ca                 	dex
   299  78bf 10f8               	bpl -
   300  78c1 a5008560a5028562   	+MOV32 d0,rt_x			; + ahi*blo << 32
   301  78c9 a50c8564a50e8566   	+MOV32 d3,rt_y
   302  78d1 20f878             	jsr nm_mad
   303  78d4 a5048560a5068562   	+MOV32 d1,rt_x			; + alo*bhi << 32
   304  78dc a5088564a50a8566   	+MOV32 d2,rt_y
   305  78e4 20f878             	jsr nm_mad
   306  78e7 a5888504a58a8506   	+MOV32 nm_w,d1
   307  78ef a58c8500a58e8502   	+MOV32 nm_w+4,d0
   308  78f7 60                 	rts
   309                          
   310                          nm_mad:
   311  78f8 20f600             	jsr rt_mulu32
   312  78fb 18                 	clc
   313  78fc a58c               	lda nm_w+4
   314  78fe 6568               	adc rt_r
   315  7900 858c               	sta nm_w+4
   316  7902 a58e               	lda nm_w+6
   317  7904 656a               	adc rt_r+2
   318  7906 858e               	sta nm_w+6
   319  7908 60                 	rts
   320                          
   321                          ; the 64 bit number at direct page X (high long), X+4 (low long) = -itself
   322                          nm_neg64:
   323  7909 38                 	sec
   324  790a a90000             	lda #0
   325  790d f504               	sbc 4,x
   326  790f 9504               	sta 4,x
   327  7911 a90000             	lda #0
   328  7914 f506               	sbc 6,x
   329  7916 9506               	sta 6,x
   330  7918 a90000             	lda #0
   331  791b f500               	sbc 0,x
   332  791d 9500               	sta 0,x
   333  791f a90000             	lda #0
   334  7922 f502               	sbc 2,x
   335  7924 9502               	sta 2,x
   336  7926 60                 	rts
   337                          
   338                          ; D0:D1 / D2:D3 (signed, rounding toward zero) -> D0:D1 quotient, D2:D3 remainder (with
   339                          ; the sign of the dividend). keeps D4-D7
   340                          divs64:
   341  7927 a508               	lda d2
   342  7929 050a               	ora d2+2
   343  792b 050c               	ora d3
   344  792d 050e               	ora d3+2
   345  792f d006               	bne @go
   346  7931 a905004c591e       	+ERROR E_DZ
   347                          @go:
   348  7937 6498               	stz nm_s
   349  7939 a502               	lda d0+2
   350  793b 100b               	bpl @p1
   351  793d a20000             	ldx #d0
   352  7940 200979             	jsr nm_neg64
   353  7943 a90300             	lda #3
   354  7946 8598               	sta nm_s
   355                          @p1:
   356  7948 a50a               	lda d2+2
   357  794a 100d               	bpl @p2
   358  794c a20800             	ldx #d2
   359  794f 200979             	jsr nm_neg64
   360  7952 a598               	lda nm_s
   361  7954 490100             	eor #1
   362  7957 8598               	sta nm_s
   363                          @p2:
   364  7959 6488               	stz nm_w			; the remainder (little endian)
   365  795b 648a               	stz nm_w+2
   366  795d 648c               	stz nm_w+4
   367  795f 648e               	stz nm_w+6
   368  7961 a24000             	ldx #64
   369                          @l:
   370  7964 0604               	asl d1
   371  7966 2606               	rol d1+2
   372  7968 2600               	rol d0
   373  796a 2602               	rol d0+2
   374  796c 2688               	rol nm_w
   375  796e 268a               	rol nm_w+2
   376  7970 268c               	rol nm_w+4
   377  7972 268e               	rol nm_w+6
   378  7974 a58e               	lda nm_w+6
   379  7976 c50a               	cmp d2+2
   380  7978 d010               	bne @c
   381  797a a58c               	lda nm_w+4
   382  797c c508               	cmp d2
   383  797e d00a               	bne @c
   384  7980 a58a               	lda nm_w+2
   385  7982 c50e               	cmp d3+2
   386  7984 d004               	bne @c
   387  7986 a588               	lda nm_w
   388  7988 c50c               	cmp d3
   389                          @c:
   390  798a 901b               	bcc @nx
   391  798c 38                 	sec
   392  798d a588               	lda nm_w
   393  798f e50c               	sbc d3
   394  7991 8588               	sta nm_w
   395  7993 a58a               	lda nm_w+2
   396  7995 e50e               	sbc d3+2
   397  7997 858a               	sta nm_w+2
   398  7999 a58c               	lda nm_w+4
   399  799b e508               	sbc d2
   400  799d 858c               	sta nm_w+4
   401  799f a58e               	lda nm_w+6
   402  79a1 e50a               	sbc d2+2
   403  79a3 858e               	sta nm_w+6
   404  79a5 e604               	inc d1				; a quotient bit (bit 0 is clear after the shift)
   405                          @nx:
   406  79a7 ca                 	dex
   407  79a8 d0ba               	bne @l
   408  79aa a588850ca58a850e   	+MOV32 nm_w,d3
   409  79b2 a58c8508a58e850a   	+MOV32 nm_w+4,d2
   410  79ba 4698               	lsr nm_s
   411  79bc 9006               	bcc @q
   412  79be a20000             	ldx #d0
   413  79c1 200979             	jsr nm_neg64
   414                          @q:
   415  79c4 4698               	lsr nm_s
   416  79c6 9006               	bcc @r
   417  79c8 a20800             	ldx #d2
   418  79cb 200979             	jsr nm_neg64
   419                          @r:
   420  79ce 60                 	rts
   421                          
   422                          ; D0:D1 as signed decimal text -> A0 (zero terminated, in D_NUMBUF). keeps D0-D7/A1-A6
   423                          itoa:
   424  79cf a5008588a502858a   	+MOV32 d0,nm_w			; nm_w = |D0:D1| (high long first)
   425  79d7 a504858ca506858e   	+MOV32 d1,nm_w+4
   426  79df 6498               	stz nm_s
   427  79e1 a502               	lda d0+2
   428  79e3 1008               	bpl @p
   429  79e5 e698               	inc nm_s
   430  79e7 a28800             	ldx #nm_w
   431  79ea 200979             	jsr nm_neg64
   432                          @p:
   433  79ed a02801             	ldy #D_NUMBUF+40
   434  79f0 a90000             	lda #0
   435                          @l:
   436  79f3 e220               	+A8
   437  79f5 9738               	sta [a6],y
   438  79f7 c220               	+A16
   439  79f9 a90000             	lda #0				; nm_w = nm_w / 10, A = the remainder
   440  79fc a24000             	ldx #64
   441                          @d:
   442  79ff 068c               	asl nm_w+4
   443  7a01 268e               	rol nm_w+6
   444  7a03 2688               	rol nm_w
   445  7a05 268a               	rol nm_w+2
   446  7a07 2a                 	rol
   447  7a08 c90a00             	cmp #10
   448  7a0b 9005               	bcc @n
   449  7a0d e90a00             	sbc #10
   450  7a10 e68c               	inc nm_w+4
   451                          @n:
   452  7a12 ca                 	dex
   453  7a13 d0ea               	bne @d
   454  7a15 093000             	ora #'0'
   455  7a18 88                 	dey
   456  7a19 a688               	ldx nm_w
   457  7a1b d0d6               	bne @l
   458  7a1d a68a               	ldx nm_w+2
   459  7a1f d0d2               	bne @l
   460  7a21 a68c               	ldx nm_w+4
   461  7a23 d0ce               	bne @l
   462  7a25 a68e               	ldx nm_w+6
   463  7a27 d0ca               	bne @l
   464  7a29 e220               	+A8
   465  7a2b 9738               	sta [a6],y
   466  7a2d c220               	+A16
   467  7a2f a598               	lda nm_s
   468  7a31 f00a               	beq nm_a0y
   469  7a33 88                 	dey
   470  7a34 a92d00             	lda #'-'
   471  7a37 e220               	+A8
   472  7a39 9738               	sta [a6],y
   473  7a3b c220               	+A16
   474                          ; A0 = A6 + Y
   475                          nm_a0y:
   476  7a3d 98                 	tya
   477  7a3e 18                 	clc
   478  7a3f 6538               	adc a6
   479  7a41 8520               	sta a0
   480  7a43 a53a               	lda a6+2
   481  7a45 690000             	adc #0
   482  7a48 8522               	sta a0+2
   483  7a4a 60                 	rts
   484                          
   485                          ; VA (a number) as text -> A0 (zero terminated), no spaces added
   486                          numtext:
   487  7a4b a08000b738         	+LDD D_VA
   488  7a50 c90100             	cmp #T_INT
   489  7a53 d01d               	bne @f
   490  7a55 a08400b7388500c8...	+LDD32 D_VA+4,d0
   491  7a62 a08800b7388504c8...	+LDD32 D_VA+8,d1
   492  7a6f 4ccf79             	jmp itoa
   493                          @f:
   494  7a72 206f76             	jsr nm_vain
   495  7a75 e220               	+A8
   496  7a77 a932               	lda #X+18			; 18 significant digits
   497  7a79 8f51fc1b           	sta FP_TOA
   498  7a7d a20000             	ldx #0
   499  7a80 a00001             	ldy #D_NUMBUF
   500  7a83 bfc0fc1b           -	lda FPASCII,x
   501  7a87 9738               	sta [a6],y
   502  7a89 f00b               	beq @z
   503  7a8b e8                 	inx
   504  7a8c c8                 	iny
   505  7a8d e02000             	cpx #32
   506  7a90 d0f1               	bne -
   507  7a92 a900               	lda #0
   508  7a94 9738               	sta [a6],y
   509                          @z:
   510  7a96 c220               	+A16
   511  7a98 a00001             	ldy #D_NUMBUF
   512  7a9b 203d7a             	jsr nm_a0y
   513  7a9e a720               	lda [a0]			; -0 is 0
   514  7aa0 c92d30             	cmp #'-'+'0'*256
   515  7aa3 d010               	bne @r
   516  7aa5 a00200             	ldy #2
   517  7aa8 b720               	lda [a0],y
   518  7aaa 29ff00             	and #$00ff
   519  7aad d006               	bne @r
   520  7aaf e620d002e622       	+INC32 a0
   521                          @r:
   522  7ab5 60                 	rts
   523                          
   524                          ; is the character in A (low byte) a hex digit? -> carry clear and A = its value if so
   525                          nm_hexa:
   526  7ab6 29ff00             	and #$00ff
   527  7ab9 c96100             	cmp #'a'
   528  7abc 9003               	bcc @u
   529  7abe e92000             	sbc #$20
   530                          @u:
   531  7ac1 38                 	sec
   532  7ac2 e93000             	sbc #'0'
   533  7ac5 9014               	bcc @no
   534  7ac7 c90a00             	cmp #10
   535  7aca 900d               	bcc @ok
   536  7acc e90700             	sbc #7
   537  7acf c90a00             	cmp #10
   538  7ad2 9007               	bcc @no
   539  7ad4 c91000             	cmp #16
   540  7ad7 b001               	bcs @r
   541                          @ok:
   542  7ad9 18                 	clc
   543                          @r:
   544  7ada 60                 	rts
   545                          @no:
   546  7adb 38                 	sec
   547  7adc 60                 	rts
   548                          
   549                          ; is the character in A a digit? carry clear if so. keeps A
   550                          nm_dig:
   551  7add c93000             	cmp #'0'
   552  7ae0 9004               	bcc @no
   553  7ae2 c93a00             	cmp #'9'+1
   554  7ae5 60                 	rts
   555                          @no:
   556  7ae6 38                 	sec
   557  7ae7 60                 	rts
   558                          
   559                          ; is D0.B a hex digit? -> D0 = its value, carry clear if so
   560                          hexval:
   561  7ae8 a500               	lda d0
   562  7aea 20b67a             	jsr nm_hexa
   563  7aed b002               	bcs @r
   564  7aef 8500               	sta d0
   565                          @r:
   566  7af1 60                 	rts
   567                          
   568                          ; D0:D1 = D0:D1 << 1
   569                          nm_x2:
   570  7af2 0604               	asl d1
   571  7af4 2606               	rol d1+2
   572  7af6 2600               	rol d0
   573  7af8 2602               	rol d0+2
   574  7afa 60                 	rts
   575                          
   576                          ; hex digits at A0 -> D0:D1, D2 = how many. Overflow if more than 16
   577                          hexnum:
   578  7afb 64006402           	+CLR32 d0
   579  7aff 64046406           	+CLR32 d1
   580  7b03 6408640a           	+CLR32 d2
   581                          @l:
   582  7b07 a720               	lda [a0]
   583  7b09 20b67a             	jsr nm_hexa
   584  7b0c b024               	bcs @e
   585  7b0e 850c               	sta d3
   586  7b10 640e               	stz d3+2
   587  7b12 e620d002e622       	+INC32 a0
   588  7b18 e608               	inc d2
   589  7b1a a508               	lda d2
   590  7b1c c91100             	cmp #17
   591  7b1f b012               	bcs @ov
   592  7b21 a20400             	ldx #4
   593  7b24 20f27a             -	jsr nm_x2
   594  7b27 ca                 	dex
   595  7b28 d0fa               	bne -
   596  7b2a a504               	lda d1
   597  7b2c 050c               	ora d3
   598  7b2e 8504               	sta d1
   599  7b30 80d5               	bra @l
   600                          @e:
   601  7b32 60                 	rts
   602                          @ov:
   603  7b33 4c1577             	jmp nm_ov
   604                          
   605                          ; a number at A0 -> VA, A0 after it. N set (D0 = -1) if there isn't one. Forms: 123 (an
   606                          ; integer), 1.5 or 1E10 (a float), &HFF or 0FFh (hex, 64 bits)
   607                          parsenum:
   608  7b36 a720               	lda [a0]
   609  7b38 29ff00             	and #$00ff
   610  7b3b c92600             	cmp #'&'
   611  7b3e d02b               	bne @h
   612  7b40 a00100             	ldy #1
   613  7b43 b720               	lda [a0],y
   614  7b45 29ff00             	and #$00ff
   615  7b48 c94800             	cmp #'H'
   616  7b4b f005               	beq @amp
   617  7b4d c96800             	cmp #'h'
   618  7b50 d016               	bne @fl
   619                          @amp:
   620  7b52 18a5206902008520...	+ADDI32 2,a0
   621  7b61 20fb7a             	jsr hexnum
   622  7b64 a508               	lda d2
   623  7b66 d02d               	bne @int
   624                          @fl:
   625  7b68 828001             	brl @fail
   626                          @h:
   627  7b6b a00000             	ldy #0				; hex with an h at the end? (it has to start with a digit)
   628                          @hl:
   629  7b6e b720               	lda [a0],y
   630  7b70 20b67a             	jsr nm_hexa
   631  7b73 b003               	bcs @he
   632  7b75 c8                 	iny
   633  7b76 80f6               	bra @hl
   634                          @he:
   635  7b78 c00000             	cpy #0
   636  7b7b f023               	beq @dec
   637  7b7d b720               	lda [a0],y
   638  7b7f 29ff00             	and #$00ff
   639  7b82 c94800             	cmp #'H'
   640  7b85 f005               	beq @hx
   641  7b87 c96800             	cmp #'h'
   642  7b8a d014               	bne @dec
   643                          @hx:
   644  7b8c 20fb7a             	jsr hexnum
   645  7b8f e620d002e622       	+INC32 a0			; the h
   646                          @int:
   647  7b95 200083             	jsr setint
   648  7b98 a90000             	lda #0
   649  7b9b 8500               	sta d0
   650  7b9d 8502               	sta d0+2
   651  7b9f 60                 	rts
   652                          @dec:
   653  7ba0 a00000             	ldy #0				; Y: length so far
   654  7ba3 a20000             	ldx #0				; digits
   655  7ba6 649a               	stz nm_f			; float?
   656                          @d1:
   657  7ba8 b720               	lda [a0],y
   658  7baa 29ff00             	and #$00ff
   659  7bad 20dd7a             	jsr nm_dig
   660  7bb0 b004               	bcs @pt
   661  7bb2 c8                 	iny
   662  7bb3 e8                 	inx
   663  7bb4 80f2               	bra @d1
   664                          @pt:
   665  7bb6 c92e00             	cmp #'.'
   666  7bb9 d011               	bne @ex
   667  7bbb e69a               	inc nm_f
   668  7bbd c8                 	iny
   669                          @d2:
   670  7bbe b720               	lda [a0],y
   671  7bc0 29ff00             	and #$00ff
   672  7bc3 20dd7a             	jsr nm_dig
   673  7bc6 b004               	bcs @ex
   674  7bc8 c8                 	iny
   675  7bc9 e8                 	inx
   676  7bca 80f2               	bra @d2
   677                          @ex:
   678  7bcc 869c               	stx nm_n
   679  7bce 8a                 	txa
   680  7bcf f03b               	beq @chk			; no digits: fails below
   681  7bd1 b720               	lda [a0],y
   682  7bd3 29ff00             	and #$00ff
   683  7bd6 c94500             	cmp #'E'
   684  7bd9 f005               	beq @e1
   685  7bdb c96500             	cmp #'e'
   686  7bde d02c               	bne @chk
   687                          @e1:
   688  7be0 bb                 	tyx				; in case it isn't an exponent
   689  7be1 c8                 	iny
   690  7be2 b720               	lda [a0],y
   691  7be4 29ff00             	and #$00ff
   692  7be7 c92b00             	cmp #'+'
   693  7bea f005               	beq @e2
   694  7bec c92d00             	cmp #'-'
   695  7bef d001               	bne @e3
   696                          @e2:
   697  7bf1 c8                 	iny
   698                          @e3:
   699  7bf2 b720               	lda [a0],y
   700  7bf4 29ff00             	and #$00ff
   701  7bf7 20dd7a             	jsr nm_dig
   702  7bfa 9003               	bcc @e4
   703  7bfc 9b                 	txy				; not an exponent after all
   704  7bfd 800d               	bra @chk
   705                          @e4:
   706  7bff e69a               	inc nm_f
   707                          @e5:
   708  7c01 c8                 	iny
   709  7c02 b720               	lda [a0],y
   710  7c04 29ff00             	and #$00ff
   711  7c07 20dd7a             	jsr nm_dig
   712  7c0a 90f5               	bcc @e5
   713                          @chk:
   714  7c0c 849e               	sty nm_len			; nm_st = the start, A0 after the number
   715  7c0e a52085a0a52285a2   	+MOV32 a0,nm_st
   716  7c16 98                 	tya
   717  7c17 18                 	clc
   718  7c18 6520               	adc a0
   719  7c1a 8520               	sta a0
   720  7c1c a522               	lda a0+2
   721  7c1e 690000             	adc #0
   722  7c21 8522               	sta a0+2
   723  7c23 a59c               	lda nm_n
   724  7c25 d003               	bne @nz
   725  7c27 4ceb7c             	jmp @fail
   726                          @nz:
   727  7c2a a59a               	lda nm_f
   728  7c2c d075               	bne @flt
   729  7c2e a59c               	lda nm_n
   730  7c30 c91400             	cmp #20
   731  7c33 b06e               	bcs @flt
   732                          	; an integer of up to 19 digits (too big for 64 bits signed: a float)
   733  7c35 64006402           	+CLR32 d0
   734  7c39 64046406           	+CLR32 d1
   735  7c3d a00000             	ldy #0
   736                          @il:
   737  7c40 c49e               	cpy nm_len
   738  7c42 f058               	beq @ichk
   739  7c44 20f27a             	jsr nm_x2			; *2
   740  7c47 a5008590a5028592   	+MOV32 d0,nm_t
   741  7c4f a5048594a5068596   	+MOV32 d1,nm_t+4
   742  7c57 20f27a             	jsr nm_x2			; *8
   743  7c5a 20f27a             	jsr nm_x2
   744  7c5d b7a0               	lda [nm_st],y			; + the digit
   745  7c5f 29ff00             	and #$00ff
   746  7c62 38                 	sec
   747  7c63 e93000             	sbc #'0'
   748  7c66 18                 	clc
   749  7c67 6504               	adc d1
   750  7c69 8504               	sta d1
   751  7c6b a506               	lda d1+2
   752  7c6d 690000             	adc #0
   753  7c70 8506               	sta d1+2
   754  7c72 a500               	lda d0
   755  7c74 690000             	adc #0
   756  7c77 8500               	sta d0
   757  7c79 a502               	lda d0+2
   758  7c7b 690000             	adc #0
   759  7c7e 8502               	sta d0+2
   760  7c80 18                 	clc				; + *2
   761  7c81 a504               	lda d1
   762  7c83 6594               	adc nm_t+4
   763  7c85 8504               	sta d1
   764  7c87 a506               	lda d1+2
   765  7c89 6596               	adc nm_t+6
   766  7c8b 8506               	sta d1+2
   767  7c8d a500               	lda d0
   768  7c8f 6590               	adc nm_t
   769  7c91 8500               	sta d0
   770  7c93 a502               	lda d0+2
   771  7c95 6592               	adc nm_t+2
   772  7c97 8502               	sta d0+2
   773  7c99 c8                 	iny
   774  7c9a 80a4               	bra @il
   775                          @ichk:
   776  7c9c a502               	lda d0+2
   777  7c9e 3003               	bmi @flt
   778  7ca0 4c957b             	jmp @int
   779                          @flt:
   780                          	; the driver reads it
   781  7ca3 a59e               	lda nm_len
   782  7ca5 c92000             	cmp #32
   783  7ca8 b041               	bcs @fail
   784  7caa a00000             	ldy #0
   785  7cad e220               	+A8
   786  7caf c49e               -	cpy nm_len
   787  7cb1 f00a               	beq +
   788  7cb3 b7a0               	lda [nm_st],y
   789  7cb5 bb                 	tyx
   790  7cb6 9fc0fc1b           	sta FPASCII,x
   791  7cba c8                 	iny
   792  7cbb 80f2               	bra -
   793  7cbd bb                 +	tyx
   794  7cbe a900               	lda #0
   795  7cc0 9fc0fc1b           	sta FPASCII,x
   796  7cc4 a920               	lda #X
   797  7cc6 8f50fc1b           	sta FP_FROMA
   798  7cca afbffc1b           	lda FPCOND
   799  7cce c220               	+A16
   800  7cd0 294000             	and #$40
   801  7cd3 d016               	bne @fail
   802  7cd5 20d576             	jsr fcheck
   803  7cd8 208976             	jsr nm_vaout
   804  7cdb a90200             	lda #T_FLT
   805  7cde a080009738         	+STD D_VA
   806  7ce3 a90000             	lda #0
   807  7ce6 8500               	sta d0
   808  7ce8 8502               	sta d0+2
   809  7cea 60                 	rts
   810                          @fail:
   811  7ceb a9ffff             	lda #$ffff
   812  7cee 8500               	sta d0
   813  7cf0 8502               	sta d0+2
   814  7cf2 60                 	rts
   815                          
   816                          ; text at A0, length D0, to a number in VA. D0 = 0 if it was all a number (spaces around
   817                          ; it are fine), 1 if a number had other text after it, -1 if there was no number (VA = 0)
   818                          strnum:
   819  7cf3 a502               	lda d0+2
   820  7cf5 d007               	bne @63
   821  7cf7 a500               	lda d0
   822  7cf9 c94000             	cmp #64
   823  7cfc 9003               	bcc @c
   824                          @63:
   825  7cfe a93f00             	lda #63
   826                          @c:
   827  7d01 aa                 	tax
   828  7d02 18a5386940018524...	+LEAD D_SCRATCH,a1
   829  7d11 a00000             	ldy #0
   830  7d14 e220               	+A8
   831  7d16 e00000             	cpx #0
   832  7d19 f008               	beq @z
   833  7d1b b720               -	lda [a0],y
   834  7d1d 9724               	sta [a1],y
   835  7d1f c8                 	iny
   836  7d20 ca                 	dex
   837  7d21 d0f8               	bne -
   838                          @z:
   839  7d23 a900               	lda #0
   840  7d25 9724               	sta [a1],y
   841  7d27 c220               	+A16
   842  7d29 a5248520a5268522   	+MOV32 a1,a0
   843  7d31 20ea10             	jsr peeka0
   844  7d34 641c641e           	+CLR32 d7			; negative
   845  7d38 a500               	lda d0
   846  7d3a 29ff00             	and #$00ff
   847  7d3d c92d00             	cmp #'-'
   848  7d40 d004               	bne @pl
   849  7d42 e61c               	inc d7
   850  7d44 8005               	bra @sg
   851                          @pl:
   852  7d46 c92b00             	cmp #'+'
   853  7d49 d006               	bne @n
   854                          @sg:
   855  7d4b e620d002e622       	+INC32 a0
   856                          @n:
   857  7d51 a720               	lda [a0]
   858  7d53 29ff00             	and #$00ff
   859  7d56 c92e00             	cmp #'.'
   860  7d59 f00a               	beq @p
   861  7d5b c92600             	cmp #'&'
   862  7d5e f005               	beq @p
   863  7d60 20dd7a             	jsr nm_dig
   864  7d63 b02a               	bcs @none
   865                          @p:
   866  7d65 20367b             	jsr parsenum			; (keeps D7)
   867  7d68 a502               	lda d0+2
   868  7d6a 3023               	bmi @none
   869  7d6c a51c               	lda d7
   870  7d6e f00d               	beq @e
   871  7d70 d422d420           	+PUSH32 a0
   872  7d74 20d43f             	jsr negva
   873  7d77 688520688522       	+POP32 a0
   874                          @e:
   875  7d7d 20ea10             	jsr peeka0
   876  7d80 a500               	lda d0
   877  7d82 29ff00             	and #$00ff
   878  7d85 f003               	beq @s
   879  7d87 a90100             	lda #1
   880                          @s:
   881  7d8a 6402               	stz d0+2
   882  7d8c 8500               	sta d0
   883  7d8e 60                 	rts
   884                          @none:
   885  7d8f 64006402           	+CLR32 d0
   886  7d93 64046406           	+CLR32 d1
   887  7d97 200083             	jsr setint
   888  7d9a a9ffff             	lda #$ffff
   889  7d9d 8500               	sta d0
   890  7d9f 8502               	sta d0+2
   891  7da1 60                 	rts
   892                          
   893                          ; ---------------------------------------------------------------- strings
   894                          
   895                          ; D1 = (D0 + 1) and -2
   896                          nm_even:
   897  7da2 18                 	clc
   898  7da3 a500               	lda d0
   899  7da5 690100             	adc #1
   900  7da8 29feff             	and #$fffe
   901  7dab 8504               	sta d1
   902  7dad a502               	lda d0+2
   903  7daf 690000             	adc #0
   904  7db2 8506               	sta d1+2
   905  7db4 60                 	rts
   906                          
   907                          ; room for D0 bytes of temporary string -> A0. keeps D0
   908                          talloc:
   909  7db5 20a27d             	jsr nm_even
   910  7db8 a02000b7388520c8...	+LDD32 D_TMPPTR,a0
   911  7dc5 38a520e5048520a5...	+SUB32 d1,a0
   912  7dd2 a01e00             	ldy #D_STRTOP+2
   913  7dd5 a522               	lda a0+2
   914  7dd7 d738               	cmp [a6],y
   915  7dd9 d007               	bne @c
   916  7ddb a01c00             	ldy #D_STRTOP
   917  7dde a520               	lda a0
   918  7de0 d738               	cmp [a6],y
   919                          @c:
   920  7de2 b003               	bcs @ok
   921  7de4 4c2777             	jmp nm_om
   922                          @ok:
   923  7de7 a02000a5209738c8...	+STD32 a0,D_TMPPTR
   924  7df4 60                 	rts
   925                          
   926                          ; copy D0 bytes from A0 to A1 (A0 and A1 end after them, D0 = 0)
   927                          copyb:
   928  7df5 a500               	lda d0
   929  7df7 0502               	ora d0+2
   930  7df9 f03f               	beq @r
   931  7dfb a00000             	ldy #0
   932  7dfe a600               	ldx d0				; X: the count mod 65536, D0+2: the 64K rounds left
   933  7e00 d002               	bne @l
   934  7e02 c602               	dec d0+2
   935                          @l:
   936  7e04 e220               	+A8
   937  7e06 b720               	lda [a0],y
   938  7e08 9724               	sta [a1],y
   939  7e0a c220               	+A16
   940  7e0c c8                 	iny
   941  7e0d d004               	bne @n
   942  7e0f e622               	inc a0+2
   943  7e11 e626               	inc a1+2
   944                          @n:
   945  7e13 ca                 	dex
   946  7e14 d0ee               	bne @l
   947  7e16 a502               	lda d0+2
   948  7e18 f004               	beq @d
   949  7e1a c602               	dec d0+2
   950  7e1c 80e6               	bra @l
   951                          @d:
   952  7e1e 6400               	stz d0
   953  7e20 98                 	tya
   954  7e21 18                 	clc
   955  7e22 6520               	adc a0
   956  7e24 8520               	sta a0
   957  7e26 a522               	lda a0+2
   958  7e28 690000             	adc #0
   959  7e2b 8522               	sta a0+2
   960  7e2d 98                 	tya
   961  7e2e 18                 	clc
   962  7e2f 6524               	adc a1
   963  7e31 8524               	sta a1
   964  7e33 a526               	lda a1+2
   965  7e35 690000             	adc #0
   966  7e38 8526               	sta a1+2
   967                          @r:
   968  7e3a 60                 	rts
   969                          
   970                          ; VA = a new temporary string of D0 bytes -> A0 = where to put them. keeps D0
   971                          mkstr:
   972  7e3b a502               	lda d0+2
   973  7e3d d026               	bne nm_lsj
   974  7e3f 20b57d             	jsr talloc
   975                          nm_setstr:
   976  7e42 a90300             	lda #T_STR
   977  7e45 a080009738         	+STD D_VA
   978  7e4a a08400a5209738c8...	+STD32 a0,D_VA+4
   979  7e57 a08800a5009738c8...	+STD32 d0,D_VA+8
   980  7e64 60                 	rts
   981                          nm_lsj:
   982  7e65 4c2d77             	jmp nm_ls
   983                          
   984                          ; VA = VB + VA (strings)
   985                          concat:
   986  7e68 a09800b7388500c8...	+LDD32 D_VB+8,d0
   987  7e75 a08800             	ldy #D_VA+8
   988  7e78 18                 	clc
   989  7e79 a500               	lda d0
   990  7e7b 7738               	adc [a6],y
   991  7e7d 8500               	sta d0
   992  7e7f c8                 	iny
   993  7e80 c8                 	iny
   994  7e81 a502               	lda d0+2
   995  7e83 7738               	adc [a6],y
   996  7e85 8502               	sta d0+2
   997  7e87 d0dc               	bne nm_lsj
   998  7e89 20b57d             	jsr talloc
   999  7e8c a5208524a5228526   	+MOV32 a0,a1
  1000  7e94 d422d420           	+PUSH32 a0
  1001  7e98 d402d400           	+PUSH32 d0
  1002  7e9c a09400b7388520c8...	+LDD32 D_VB+4,a0
  1003  7ea9 a09800b7388500c8...	+LDD32 D_VB+8,d0
  1004  7eb6 20f57d             	jsr copyb
  1005  7eb9 a08400b7388520c8...	+LDD32 D_VA+4,a0
  1006  7ec6 a08800b7388500c8...	+LDD32 D_VA+8,d0
  1007  7ed3 20f57d             	jsr copyb
  1008  7ed6 688500688502       	+POP32 d0
  1009  7edc 688520688522       	+POP32 a0
  1010  7ee2 825dff             	brl nm_setstr
  1011                          
  1012                          ; nm_sz = the size of a heap block holding as many characters as the long at direct
  1013                          ; page X (BLKSIZE: ((n + 1) and -2) + 8)
  1014                          nm_bsz:
  1015  7ee5 18                 	clc
  1016  7ee6 b500               	lda 0,x
  1017  7ee8 690900             	adc #9
  1018  7eeb 29feff             	and #$fffe
  1019  7eee 85ac               	sta nm_sz
  1020  7ef0 b502               	lda 2,x
  1021  7ef2 690000             	adc #0
  1022  7ef5 85ae               	sta nm_sz+2
  1023  7ef7 60                 	rts
  1024                          
  1025                          ; D1 = BLKSIZE(D0)
  1026                          nm_blksz:
  1027  7ef8 a20000             	ldx #d0
  1028  7efb 20e57e             	jsr nm_bsz
  1029  7efe a5ac8504a5ae8506   	+MOV32 nm_sz,d1
  1030  7f06 60                 	rts
  1031                          
  1032                          ; A0 = STRTOP, A2 = A0 + D1: carry set if A2 <= TMPPTR (it fits)
  1033                          nm_fit:
  1034  7f07 a01c00b7388520c8...	+LDD32 D_STRTOP,a0
  1035  7f14 18                 	clc
  1036  7f15 a520               	lda a0
  1037  7f17 6504               	adc d1
  1038  7f19 8528               	sta a2
  1039  7f1b a522               	lda a0+2
  1040  7f1d 6506               	adc d1+2
  1041  7f1f 852a               	sta a2+2
  1042  7f21 a02200             	ldy #D_TMPPTR+2
  1043  7f24 b738               	lda [a6],y
  1044  7f26 c52a               	cmp a2+2
  1045  7f28 d007               	bne @r
  1046  7f2a a02000             	ldy #D_TMPPTR
  1047  7f2d b738               	lda [a6],y
  1048  7f2f c528               	cmp a2
  1049                          @r:
  1050  7f31 60                 	rts
  1051                          
  1052                          ; store the string VA in the descriptor at A1 (a string variable)
  1053                          strassign:
  1054  7f32 a08800b7388500c8...	+LDD32 D_VA+8,d0
  1055  7f3f a500               	lda d0
  1056  7f41 0502               	ora d0+2
  1057  7f43 d018               	bne @ne
  1058  7f45 203a80             	jsr freestr			; empty
  1059  7f48 a90000             	lda #0
  1060  7f4b 8724               	sta [a1]
  1061  7f4d a00200             	ldy #2
  1062  7f50 9724               	sta [a1],y
  1063  7f52 a00400             	ldy #4
  1064  7f55 9724               	sta [a1],y
  1065  7f57 a00600             	ldy #6
  1066  7f5a 9724               	sta [a1],y
  1067  7f5c 60                 	rts
  1068                          @ne:
  1069  7f5d 20f87e             	jsr nm_blksz
  1070  7f60 20077f             	jsr nm_fit
  1071  7f63 b045               	bcs @ok
  1072  7f65 d402d400           	+PUSH32 d0
  1073  7f69 d406d404           	+PUSH32 d1
  1074  7f6d d426d424           	+PUSH32 a1
  1075  7f71 18a5386984008540...	+LEAD D_VA+4,t0			; the source can move too
  1076  7f80 a04400a5409738c8...	+STD32 t0,D_GCROOT
  1077  7f8d 20d480             	jsr gc
  1078  7f90 688524688526       	+POP32 a1
  1079  7f96 688504688506       	+POP32 d1
  1080  7f9c 688500688502       	+POP32 d0
  1081  7fa2 20077f             	jsr nm_fit
  1082  7fa5 b003               	bcs @ok
  1083  7fa7 4c2777             	jmp nm_om
  1084                          @ok:
  1085  7faa a01c00a5289738c8...	+STD32 a2,D_STRTOP
  1086  7fb7 a524               	lda a1				; owner
  1087  7fb9 8720               	sta [a0]
  1088  7fbb a00200             	ldy #2
  1089  7fbe a526               	lda a1+2
  1090  7fc0 9720               	sta [a0],y
  1091  7fc2 a00400             	ldy #4				; length
  1092  7fc5 a500               	lda d0
  1093  7fc7 9720               	sta [a0],y
  1094  7fc9 a00600             	ldy #6
  1095  7fcc a502               	lda d0+2
  1096  7fce 9720               	sta [a0],y
  1097  7fd0 18a5206908008520...	+ADDI32 8,a0
  1098  7fdf a520852ca522852e   	+MOV32 a0,a3			; the characters
  1099  7fe7 d402d400           	+PUSH32 d0
  1100  7feb d426d424           	+PUSH32 a1
  1101  7fef d42ed42c           	+PUSH32 a3
  1102  7ff3 a5208524a5228526   	+MOV32 a0,a1
  1103  7ffb a08400b7388520c8...	+LDD32 D_VA+4,a0
  1104  8008 20f57d             	jsr copyb
  1105  800b 68852c68852e       	+POP32 a3
  1106  8011 688524688526       	+POP32 a1
  1107  8017 688500688502       	+POP32 d0
  1108  801d 203a80             	jsr freestr
  1109  8020 a52c               	lda a3
  1110  8022 8724               	sta [a1]
  1111  8024 a00200             	ldy #2
  1112  8027 a52e               	lda a3+2
  1113  8029 9724               	sta [a1],y
  1114  802b a00400             	ldy #4
  1115  802e a500               	lda d0
  1116  8030 9724               	sta [a1],y
  1117  8032 a00600             	ldy #6
  1118  8035 a502               	lda d0+2
  1119  8037 9724               	sta [a1],y
  1120                          nm_rts:
  1121  8039 60                 	rts
  1122                          
  1123                          ; the descriptor at A1 lets go of its heap block. keeps D0/A1/A3
  1124                          freestr:
  1125  803a a724               	lda [a1]
  1126  803c 8508               	sta d2
  1127  803e a00200             	ldy #2
  1128  8041 b724               	lda [a1],y
  1129  8043 850a               	sta d2+2
  1130  8045 0508               	ora d2
  1131  8047 f0f0               	beq nm_rts
  1132  8049 a508               	lda d2				; only a heap block can be let go of (a parameter can
  1133  804b 4a                 	lsr				; point at program text or a temporary string)
  1134  804c b0eb               	bcs nm_rts
  1135  804e a01800b7388540c8...	+LDD32 D_STRBOT,t0
  1136  805b a50ac542d004a508...	+CMP32 t0,d2
  1137  8065 906c               	bcc @r
  1138  8067 a01c00b7388540c8...	+LDD32 D_STRTOP,t0
  1139  8074 a50ac542d004a508...	+CMP32 t0,d2
  1140  807e b053               	bcs @r
  1141  8080 38                 	sec
  1142  8081 a508               	lda d2
  1143  8083 e90800             	sbc #8
  1144  8086 8528               	sta a2
  1145  8088 a50a               	lda d2+2
  1146  808a e90000             	sbc #0
  1147  808d 852a               	sta a2+2
  1148  808f a728               	lda [a2]			; the block's owner must be A1
  1149  8091 c524               	cmp a1
  1150  8093 d03e               	bne @r
  1151  8095 a00200             	ldy #2
  1152  8098 b728               	lda [a2],y
  1153  809a c526               	cmp a1+2
  1154  809c d035               	bne @r
  1155  809e a90000             	lda #0
  1156  80a1 8728               	sta [a2]
  1157  80a3 9728               	sta [a2],y
  1158  80a5 a00400             	ldy #4				; its length
  1159  80a8 b728               	lda [a2],y
  1160  80aa 8540               	sta t0
  1161  80ac a00600             	ldy #6
  1162  80af b728               	lda [a2],y
  1163  80b1 8542               	sta t0+2
  1164  80b3 a24000             	ldx #t0
  1165  80b6 20e57e             	jsr nm_bsz
  1166  80b9 a5ac8504a5ae8506   	+MOV32 nm_sz,d1
  1167  80c1 a02400             	ldy #D_GARBAGE
  1168  80c4 18                 	clc
  1169  80c5 b738               	lda [a6],y
  1170  80c7 6504               	adc d1
  1171  80c9 9738               	sta [a6],y
  1172  80cb c8                 	iny
  1173  80cc c8                 	iny
  1174  80cd b738               	lda [a6],y
  1175  80cf 6506               	adc d1+2
  1176  80d1 9738               	sta [a6],y
  1177                          @r:
  1178  80d3 60                 	rts
  1179                          
  1180                          ; garbage collection: slide the live strings in the heap down over the dead ones. A live
  1181                          ; block's owner still points at it. D_GCROOT, if set, is one more string pointer to update.
  1182                          ; keeps all the pseudo registers
  1183                          gc:
  1184  80d4 a05c07b7388580c8...	+LDD32 D_GCFLOOR,nm_p		; in an FN/PROC call: only what the call made
  1185  80e1 a5800582           	+TST32 nm_p
  1186  80e5 d00d               	bne @fl
  1187  80e7 a01800b7388580c8...	+LDD32 D_STRBOT,nm_p
  1188                          @fl:
  1189  80f4 a5808584a5828586   	+MOV32 nm_p,nm_q		; nm_p: from, nm_q: to
  1190  80fc a01c00b73885a4c8...	+LDD32 D_STRTOP,nm_top
  1191  8109 a04400b73885b4c8...	+LDD32 D_GCROOT,nm_root
  1192                          @l:
  1193  8116 a582c5a6d004a580...	+CMP32 nm_top,nm_p
  1194  8120 9042               	bcc @go
  1195  8122 a01c00a5849738c8...	+STD32 nm_q,D_STRTOP
  1196  812f a02400a900009738...	+CLRD32 D_GARBAGE
  1197  813b a04400a900009738...	+CLRD32 D_GCROOT
  1198  8147 60                 	rts
  1199                          @same:
  1200  8148 18a58465ac8584a5...	+ADD32 nm_sz,nm_q
  1201                          @dead:
  1202  8155 18a58065ac8580a5...	+ADD32 nm_sz,nm_p
  1203  8162 80b2               	bra @l
  1204                          @go:
  1205  8164 a00400             	ldy #4				; the length
  1206  8167 b780               	lda [nm_p],y
  1207  8169 85a8               	sta nm_bl
  1208  816b c8                 	iny
  1209  816c c8                 	iny
  1210  816d b780               	lda [nm_p],y
  1211  816f 85aa               	sta nm_bl+2
  1212  8171 a2a800             	ldx #nm_bl
  1213  8174 20e57e             	jsr nm_bsz
  1214  8177 a780               	lda [nm_p]			; owner
  1215  8179 85b0               	sta nm_own
  1216  817b a00200             	ldy #2
  1217  817e b780               	lda [nm_p],y
  1218  8180 85b2               	sta nm_own+2
  1219  8182 05b0               	ora nm_own
  1220  8184 f0cf               	beq @dead
  1221  8186 18                 	clc				; nm_e = from + 8
  1222  8187 a580               	lda nm_p
  1223  8189 690800             	adc #8
  1224  818c 85bc               	sta nm_e
  1225  818e a582               	lda nm_p+2
  1226  8190 690000             	adc #0
  1227  8193 85be               	sta nm_e+2
  1228  8195 a7b0               	lda [nm_own]
  1229  8197 c5bc               	cmp nm_e
  1230  8199 d0ba               	bne @dead
  1231  819b b7b0               	lda [nm_own],y
  1232  819d c5be               	cmp nm_e+2
  1233  819f d0b4               	bne @dead
  1234  81a1 18                 	clc				; the owner points at the new place
  1235  81a2 a584               	lda nm_q
  1236  81a4 690800             	adc #8
  1237  81a7 87b0               	sta [nm_own]
  1238  81a9 a586               	lda nm_q+2
  1239  81ab 690000             	adc #0
  1240  81ae 97b0               	sta [nm_own],y
  1241  81b0 a5b4               	lda nm_root
  1242  81b2 05b6               	ora nm_root+2
  1243  81b4 f04c               	beq @mv
  1244  81b6 a7b4               	lda [nm_root]			; root pointer
  1245  81b8 85b8               	sta nm_r
  1246  81ba b7b4               	lda [nm_root],y
  1247  81bc 85ba               	sta nm_r+2
  1248  81be a5bac5bed004a5b8...	+CMP32 nm_e,nm_r
  1249  81c8 9038               	bcc @mv
  1250  81ca 18a5bc65a885bca5...	+ADD32 nm_bl,nm_e
  1251  81d7 a5bac5bed004a5b8...	+CMP32 nm_e,nm_r
  1252  81e1 f002               	beq @rt
  1253  81e3 b01d               	bcs @mv
  1254                          @rt:
  1255  81e5 18                 	clc
  1256  81e6 a5b8               	lda nm_r
  1257  81e8 6584               	adc nm_q
  1258  81ea 85b8               	sta nm_r
  1259  81ec a5ba               	lda nm_r+2
  1260  81ee 6586               	adc nm_q+2
  1261  81f0 85ba               	sta nm_r+2
  1262  81f2 38                 	sec
  1263  81f3 a5b8               	lda nm_r
  1264  81f5 e580               	sbc nm_p
  1265  81f7 87b4               	sta [nm_root]
  1266  81f9 a00200             	ldy #2
  1267  81fc a5ba               	lda nm_r+2
  1268  81fe e582               	sbc nm_p+2
  1269  8200 97b4               	sta [nm_root],y
  1270                          @mv:
  1271  8202 a586c582d004a584...	+CMP32 nm_p,nm_q
  1272  820c d003               	bne @cp
  1273  820e 4c4881             	jmp @same
  1274                          @cp:
  1275  8211 a5ae               	lda nm_sz+2			; X = words to move
  1276  8213 4a                 	lsr
  1277  8214 a5ac               	lda nm_sz
  1278  8216 6a                 	ror
  1279  8217 aa                 	tax
  1280  8218 a00000             	ldy #0
  1281                          @c:
  1282  821b b780               	lda [nm_p],y
  1283  821d 9784               	sta [nm_q],y
  1284  821f c8                 	iny
  1285  8220 c8                 	iny
  1286  8221 d004               	bne @cn
  1287  8223 e682               	inc nm_p+2
  1288  8225 e686               	inc nm_q+2
  1289                          @cn:
  1290  8227 ca                 	dex
  1291  8228 d0f1               	bne @c
  1292  822a 98                 	tya
  1293  822b 18                 	clc
  1294  822c 6580               	adc nm_p
  1295  822e 8580               	sta nm_p
  1296  8230 a582               	lda nm_p+2
  1297  8232 690000             	adc #0
  1298  8235 8582               	sta nm_p+2
  1299  8237 98                 	tya
  1300  8238 18                 	clc
  1301  8239 6584               	adc nm_q
  1302  823b 8584               	sta nm_q
  1303  823d a586               	lda nm_q+2
  1304  823f 690000             	adc #0
  1305  8242 8586               	sta nm_q+2
  1306  8244 82cffe             	brl @l
  1307                          
  1308                          ; ---------------------------------------------------------------- evaluation helpers
  1309                          
  1310                          evalnum:
  1311  8247 20123e             	jsr eval
  1312  824a a08000b738         	+LDD D_VA
  1313  824f c90300             	cmp #T_STR
  1314  8252 f001               	beq @tm
  1315  8254 60                 	rts
  1316                          @tm:
  1317  8255 4c2177             	jmp nm_tm
  1318                          
  1319                          evalstr:
  1320  8258 20123e             	jsr eval
  1321  825b a08000b738         	+LDD D_VA
  1322  8260 c90300             	cmp #T_STR
  1323  8263 d001               	bne @tm
  1324  8265 60                 	rts
  1325                          @tm:
  1326  8266 4c2177             	jmp nm_tm
  1327                          
  1328                          ; -> D0:D1
  1329                          evalint:
  1330  8269 204782             	jsr evalnum
  1331  826c 18a5386980008520...	+LEAD D_VA,a0
  1332  827b 4c3377             	jmp toint
  1333                          
  1334                          ; a 24 bit address -> D1
  1335                          evaladdr:
  1336  827e 206982             	jsr evalint
  1337  8281 a506               	lda d1+2
  1338  8283 c90001             	cmp #$0100
  1339  8286 800c               	bra nm_chk
  1340                          
  1341                          ; 0-255 -> D1
  1342                          evalbyte:
  1343  8288 206982             	jsr evalint
  1344  828b a506               	lda d1+2
  1345  828d d00e               	bne nm_fcj
  1346  828f a504               	lda d1
  1347  8291 c90001             	cmp #256
  1348                          nm_chk:					; carry clear and D0 = 0, or Illegal function call
  1349  8294 b007               	bcs nm_fcj
  1350  8296 a500               	lda d0
  1351  8298 0502               	ora d0+2
  1352  829a d001               	bne nm_fcj
  1353  829c 60                 	rts
  1354                          nm_fcj:
  1355  829d 4c1b77             	jmp nm_fc
  1356                          
  1357                          ; a condition -> D0 = 0 if false (Z set if so)
  1358                          evaltruth:
  1359  82a0 204782             	jsr evalnum
  1360  82a3 a08000b738         	+LDD D_VA
  1361  82a8 c90100             	cmp #T_INT
  1362  82ab d021               	bne @f
  1363  82ad a08400b7388500c8...	+LDD32 D_VA+4,d0
  1364  82ba a08800             	ldy #D_VA+8
  1365  82bd b738               	lda [a6],y
  1366  82bf 0500               	ora d0
  1367  82c1 8500               	sta d0
  1368  82c3 c8                 	iny
  1369  82c4 c8                 	iny
  1370  82c5 b738               	lda [a6],y
  1371  82c7 0502               	ora d0+2
  1372  82c9 8502               	sta d0+2
  1373  82cb 0500               	ora d0
  1374  82cd 60                 	rts
  1375                          @f:
  1376  82ce 206f76             	jsr nm_vain
  1377  82d1 20c376             	jsr nm_class
  1378  82d4 290100             	and #1
  1379  82d7 490100             	eor #1
  1380  82da 6402               	stz d0+2
  1381  82dc 8500               	sta d0
  1382  82de 60                 	rts
  1383                          
  1384                          ; ( number ) -> VA
  1385                          pnum:
  1386  82df a92800850020fb0f   	+EXPECT '('
  1387  82e7 204782             	jsr evalnum
  1388  82ea 800b               	bra nm_close
  1389                          
  1390                          ; ( string ) -> VA
  1391                          pstrarg:
  1392  82ec a92800850020fb0f   	+EXPECT '('
  1393  82f4 205882             	jsr evalstr
  1394                          nm_close:
  1395  82f7 a92900850020fb0f   	+EXPECT ')'
  1396  82ff 60                 	rts
  1397                          
  1398                          ; VA = the integer D0:D1
  1399                          setint:
  1400  8300 a90100             	lda #T_INT
  1401  8303 a080009738         	+STD D_VA
  1402  8308 a08400             	ldy #D_VA+4
  1403  830b a20000             	ldx #0
  1404  830e b500               -	lda d0,x
  1405  8310 9738               	sta [a6],y
  1406  8312 c8                 	iny
  1407  8313 c8                 	iny
  1408  8314 e8                 	inx
  1409  8315 e8                 	inx
  1410  8316 e00800             	cpx #8
  1411  8319 d0f3               	bne -
  1412  831b 60                 	rts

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
    16  831c 20df82             	jsr pnum
    17  831f 208983             	jsr fu_vaflt
    18  8322 a08400             	ldy #D_VA+4
    19                          ; the float at D_Y(A6) -> FACC (fu_yarg: -> FARG). changes A, X, Y, t0
    20                          fu_yacc:
    21  8325 a20000             	ldx #0
    22                          fu_yfp:
    23  8328 a90500             	lda #5
    24  832b 8540               	sta t0
    25  832d b738               -	lda [a6],y
    26  832f 9fe0fc1b           	sta FPACC,x
    27  8333 c8                 	iny
    28  8334 c8                 	iny
    29  8335 e8                 	inx
    30  8336 e8                 	inx
    31  8337 c640               	dec t0
    32  8339 d0f2               	bne -
    33  833b 60                 	rts
    34                          fu_yarg:
    35  833c a21000             	ldx #FPARG-FPACC
    36  833f 80e7               	bra fu_yfp
    37                          
    38                          ; FACC -> the float at D_Y(A6). changes A, X, Y
    39                          fu_accy:
    40  8341 a20000             	ldx #0
    41  8344 bfe0fc1b           -	lda FPACC,x
    42  8348 9738               	sta [a6],y
    43  834a c8                 	iny
    44  834b c8                 	iny
    45  834c e8                 	inx
    46  834d e8                 	inx
    47  834e e00a00             	cpx #10
    48  8351 d0f1               	bne -
    49  8353 60                 	rts
    50                          
    51                          ; FP command: write A (8 bits) to the switch at IO+X -> A = FPCOND (16 bits, Z if 0)
    52                          fu_class:
    53  8354 a92000             	lda #X
    54  8357 a25300             	ldx #FP_CLASS-IO
    55                          fu_fp:
    56  835a e220               	+A8
    57  835c 9f00fc1b           	sta IO,x
    58  8360 c220               	+A16
    59  8362 afbffc1b           	lda FPCOND
    60  8366 29ff00             	and #$00ff
    61  8369 60                 	rts
    62                          
    63                          fu_positive:
    64  836a 205483             	jsr fu_class
    65  836d 290300             	and #3
    66  8370 d011               	bne fcerr
    67  8372 60                 	rts
    68                          
    69                          ; A = the byte limit check: D0:D1 must be 0-255 (fu_u8) or 0-65535 (fu_u16)
    70                          fu_u8:
    71  8373 a504               	lda d1
    72  8375 c90001             	cmp #256
    73  8378 b009               	bcs fcerr
    74                          fu_u16:
    75  837a a500               	lda d0
    76  837c 0502               	ora d0+2
    77  837e 0506               	ora d1+2
    78  8380 d001               	bne fcerr
    79  8382 60                 	rts
    80                          
    81                          fcerr:
    82  8383 a906004c591e       	+ERROR E_FC
    83                          
    84                          ; VA to a float / an integer (-> D0:D1), in place
    85                          fu_vaflt:
    86  8389 18a5386980008520...	+LEAD D_VA,a0
    87  8398 4c8b77             	jmp toflt
    88                          fu_vaint:
    89  839b 18a5386980008520...	+LEAD D_VA,a0
    90  83aa 4c3377             	jmp toint
    91                          
    92                          ; VA (a string) -> A0 = its text, D0 = its length
    93                          fu_vastr:
    94  83ad a08400b7388520c8...	+LDD32 D_VA+4,a0
    95  83ba a08800b7388500c8...	+LDD32 D_VA+8,d0
    96  83c7 60                 	rts
    97                          
    98                          ; Z set if the next character at A5 (after spaces) is A. fu_take also takes it
    99                          fu_isnext:
   100  83c8 48                 	pha
   101  83c9 20ea0f             	jsr peek
   102  83cc 68                 	pla
   103  83cd 4500               	eor d0
   104  83cf 29ff00             	and #$00ff
   105  83d2 60                 	rts
   106                          fu_take:
   107  83d3 20c883             	jsr fu_isnext
   108  83d6 d009               	bne +
   109  83d8 e634d002e636       	+INC32 a5
   110  83de a90000             	lda #0
   111  83e1 60                 +	rts
   112                          
   113                          ; VA = an integer: fu_setsx: A (signed 16 bits); fu_set32s: D1 (signed 32 bits);
   114                          ; fu_setb: A.b; fu_setw: A.w; fu_setd1: D1 (unsigned); fu_zero: 0
   115                          fu_setsx:
   116  83e2 8504               	sta d1
   117  83e4 0a                 	asl
   118  83e5 a90000             	lda #0
   119  83e8 9001               	bcc +
   120  83ea 3a                 	dec
   121  83eb 8506               +	sta d1+2
   122  83ed 801a               	bra fu_setd0a
   123                          fu_set32s:
   124  83ef a506               	lda d1+2
   125  83f1 0a                 	asl
   126  83f2 a90000             	lda #0
   127  83f5 9012               	bcc fu_setd0a
   128  83f7 3a                 	dec
   129  83f8 800f               	bra fu_setd0a
   130                          fu_zero:
   131  83fa a90000             	lda #0
   132  83fd 8003               	bra fu_setw
   133                          fu_setb:
   134  83ff 29ff00             	and #$00ff
   135                          fu_setw:
   136  8402 8504               	sta d1
   137  8404 6406               	stz d1+2
   138                          fu_setd1:
   139  8406 a90000             	lda #0
   140                          fu_setd0a:
   141  8409 8500               	sta d0
   142  840b 8502               	sta d0+2
   143  840d 4c0083             	jmp setint
   144                          
   145                          fn_sgn:
   146  8410 20df82             	jsr pnum
   147  8413 a08000b738         	+LDD D_VA
   148  8418 c90100             	cmp #T_INT
   149  841b d01a               	bne @f
   150  841d a08600             	ldy #D_VA+6
   151  8420 b738               	lda [a6],y			; the top word
   152  8422 302c               	bmi @neg
   153  8424 a08400             	ldy #D_VA+4
   154  8427 1738               	ora [a6],y
   155  8429 a08800             	ldy #D_VA+8
   156  842c 1738               	ora [a6],y
   157  842e a08a00             	ldy #D_VA+10
   158  8431 1738               	ora [a6],y
   159  8433 f0ad               	beq fu_setsx
   160  8435 800f               	bra @one
   161                          @f:
   162  8437 a08400             	ldy #D_VA+4
   163  843a 202583             	jsr fu_yacc
   164  843d 205483             	jsr fu_class
   165  8440 4a                 	lsr
   166  8441 b008               	bcs @zero
   167  8443 4a                 	lsr
   168  8444 b00a               	bcs @neg
   169                          @one:
   170  8446 a90100             	lda #1
   171  8449 8097               	bra fu_setsx
   172                          @zero:
   173  844b a90000             	lda #0
   174  844e 8092               	bra fu_setsx
   175                          @neg:
   176  8450 a9ffff             	lda #$ffff
   177  8453 808d               	bra fu_setsx
   178                          
   179                          ; INT(number or string): the largest integer not above it. A string that isn't a number is 0
   180                          ; (fn_round: A = the FP_FUNC command instead of D6)
   181                          fn_int:
   182  8455 a92400             	lda #X+4			; floor
   183                          fn_round:
   184  8458 48                 	pha
   185  8459 20f28a             	jsr pnum0
   186  845c a08000b738         	+LDD D_VA
   187  8461 c90300             	cmp #T_STR
   188  8464 d00f               	bne @n
   189  8466 20ad83             	jsr fu_vastr
   190  8469 20f37c             	jsr strnum
   191  846c a5000502           	+TST32 d0
   192  8470 f003               	beq @n
   193  8472 68                 	pla
   194  8473 8085               	bra fu_zero
   195                          @n:
   196  8475 a08000b738         	+LDD D_VA
   197  847a c90100             	cmp #T_INT
   198  847d f021               	beq @r
   199  847f a08400             	ldy #D_VA+4
   200  8482 202583             	jsr fu_yacc
   201  8485 68                 	pla
   202  8486 a25200             	ldx #FP_FUNC-IO
   203  8489 205a83             	jsr fu_fp
   204  848c a92000             	lda #X
   205  848f a25400             	ldx #FP_ISAVEC-IO
   206  8492 205a83             	jsr fu_fp
   207  8495 292000             	and #$20
   208  8498 d008               	bne @ov
   209  849a 20fc76             	jsr rdfpint
   210  849d 4c0083             	jmp setint
   211                          @r:
   212  84a0 68                 	pla
   213  84a1 60                 	rts
   214                          @ov:
   215  84a2 a904004c591e       	+ERROR E_OV
   216                          
   217                          fn_fix:
   218  84a8 a92600             	lda #X+6			; toward zero
   219  84ab 80ab               	bra fn_round
   220                          fn_cint:
   221  84ad a92700             	lda #X+7			; nearest
   222  84b0 80a6               	bra fn_round
   223                          
   224                          fn_abs:
   225  84b2 20df82             	jsr pnum
   226  84b5 a08000b738         	+LDD D_VA
   227  84ba c90100             	cmp #T_INT
   228  84bd d00a               	bne @f
   229  84bf a08600             	ldy #D_VA+6
   230  84c2 b738               	lda [a6],y
   231  84c4 100d               	bpl @r
   232  84c6 4cd43f             	jmp negva
   233                          @f:
   234  84c9 a08c00             	ldy #D_VA+12			; the sign and exponent word
   235  84cc b738               	lda [a6],y
   236  84ce 29ff7f             	and #$7fff
   237  84d1 9738               	sta [a6],y
   238                          @r:
   239  84d3 60                 	rts
   240                          
   241                          fn_sqr:
   242  84d4 201c83             	jsr pflt
   243  84d7 205483             	jsr fu_class
   244  84da 290200             	and #2
   245  84dd f003               	beq +
   246  84df 4c8383             	jmp fcerr
   247  84e2 a92100             +	lda #X+1
   248  84e5 805f               	bra fu_fpfunc
   249                          
   250                          fn_log:
   251  84e7 201c83             	jsr pflt
   252  84ea 206a83             	+POSITIVE
   253  84ed a92000             	lda #X
   254  84f0 a24600             	ldx #FP_LN-IO
   255  84f3 8054               	bra fu_fpres
   256                          
   257                          fn_log10:
   258  84f5 201c83             	jsr pflt
   259  84f8 206a83             	+POSITIVE
   260  84fb a92000             	lda #X+0
   261  84fe 8046               	bra fu_fpfunc
   262                          
   263                          fn_exp:
   264  8500 a92000             	lda #X
   265  8503 a24900             	ldx #FP_EXP-IO
   266  8506 8035               	bra fu_pfx
   267                          fn_sin:
   268  8508 a92000             	lda #X
   269  850b a24a00             	ldx #FP_SIN-IO
   270  850e 802d               	bra fu_pfx
   271                          fn_cos:
   272  8510 a92000             	lda #X
   273  8513 a24b00             	ldx #FP_COS-IO
   274  8516 8025               	bra fu_pfx
   275                          fn_tan:
   276  8518 a92000             	lda #X
   277  851b a24c00             	ldx #FP_TAN-IO
   278  851e 801d               	bra fu_pfx
   279                          fn_atn:
   280  8520 a92000             	lda #X
   281  8523 a24d00             	ldx #FP_ATN-IO
   282  8526 8015               	bra fu_pfx
   283                          fn_asn:
   284  8528 a92800             	lda #X+8
   285  852b 800d               	bra fu_pffunc
   286                          fn_acs:
   287  852d a92900             	lda #X+9
   288  8530 8008               	bra fu_pffunc
   289                          
   290                          fn_pi:
   291  8532 a93000             	lda #X+16
   292  8535 a24000             	ldx #FP_INIT-IO
   293  8538 800f               	bra fu_fpres
   294                          
   295                          ; ( number ) to FACC, then the FP command A at IO+X, then fresult (fu_pffunc: an FP_FUNC)
   296                          fu_pffunc:
   297  853a a25200             	ldx #FP_FUNC-IO
   298                          fu_pfx:
   299  853d 48                 	pha
   300  853e da                 	phx
   301  853f 201c83             	jsr pflt
   302  8542 fa                 	plx
   303  8543 68                 	pla
   304  8544 8003               	bra fu_fpres
   305                          fu_fpfunc:
   306  8546 a25200             	ldx #FP_FUNC-IO
   307                          fu_fpres:
   308  8549 205a83             	jsr fu_fp
   309                          ; FACC -> VA, after checking it
   310                          fresult:
   311  854c 20d576             	jsr fcheck
   312  854f a08400             	ldy #D_VA+4
   313  8552 204183             	jsr fu_accy
   314  8555 a90200             	lda #T_FLT
   315  8558 a080009738         	+STD D_VA
   316  855d 60                 	rts
   317                          
   318                          ; D0:D1 = 8 random bytes
   319                          fu_rnd8:
   320  855e a20700             	ldx #7
   321  8561 e220               	+A8
   322  8563 8f21fc1b           -	sta IO_RANDBYTE			; makes a new random byte
   323  8567 af21fc1b           	lda IO_RANDBYTE
   324  856b 9500               	sta d0,x
   325  856d ca                 	dex
   326  856e 10f3               	bpl -
   327  8570 c220               	+A16
   328  8572 60                 	rts
   329                          
   330                          ; RND or RND(x): a random number from 0 up to (not including) 1
   331                          fn_rnd:
   332  8573 a92800             	lda #'('
   333  8576 20c883             	jsr fu_isnext
   334  8579 d003               	bne @g
   335  857b 20df82             	jsr pnum
   336                          @g:
   337  857e 205e85             	jsr fu_rnd8
   338  8581 a502               	lda d0+2
   339  8583 29ff3f             	and #$3fff			; 62 bits
   340  8586 8502               	sta d0+2
   341  8588 20e376             	jsr wrfpint
   342  858b a92000             	lda #X
   343  858e a24700             	ldx #FP_ILOAD-IO
   344  8591 205a83             	jsr fu_fp
   345  8594 a900008500a90040...	+LDI32 $40000000,d0		; 2^62
   346  859e 64046406           	+CLR32 d1
   347  85a2 20e376             	jsr wrfpint
   348  85a5 a96000             	lda #XA
   349  85a8 a24700             	ldx #FP_ILOAD-IO
   350  85ab 205a83             	jsr fu_fp
   351  85ae a92000             	lda #X
   352  85b1 a24300             	ldx #FP_DIV-IO
   353  85b4 8093               	bra fu_fpres
   354                          
   355                          ; ---------------------------------------------------------------- time
   356                          
   357                          ; TIMEGET: read the clock. TIME$ and the TIME... variables all describe that moment
   358                          st_timeget:
   359  85b6 e220               	+A8
   360  85b8 8fb2fc1b           	sta IO_CLOCK_UPDATE
   361  85bc c220               	+A16
   362  85be 60                 	rts
   363                          
   364                          ; ---------------------------------------------------------------- SLEEP, BEEP
   365                          
   366                          ; SLEEP ms: wait ms milliseconds (0 to 2^32 - 1), by the clock; Ctrl-Z stops it. It waits
   367                          ; up to 30000 ms at a time (beepnow counts within a minute). t4 = the ms left (32 bits),
   368                          ; t5 = this time's, t2 = when it began
   369                          st_sleep:
   370  85bf 206982             	jsr evalint
   371  85c2 a5000502           	+TST32 d0
   372  85c6 d04c               	bne @fc
   373  85c8 a504               	lda d1
   374  85ca 8550               	sta t4
   375  85cc a506               	lda d1+2
   376  85ce 8552               	sta t4+2
   377                          @chunk:
   378  85d0 a550               	lda t4
   379  85d2 0552               	ora t4+2
   380  85d4 d001               	bne +
   381  85d6 60                 	rts
   382  85d7 a552               +	lda t4+2			; this time's: up to 30000
   383  85d9 d007               	bne @big
   384  85db a550               	lda t4
   385  85dd c93175             	cmp #30001
   386  85e0 9003               	bcc @small
   387                          @big:
   388  85e2 a93075             	lda #30000
   389                          @small:
   390  85e5 8554               	sta t5
   391  85e7 a550               	lda t4
   392  85e9 38                 	sec
   393  85ea e554               	sbc t5
   394  85ec 8550               	sta t4
   395  85ee a552               	lda t4+2
   396  85f0 e90000             	sbc #0
   397  85f3 8552               	sta t4+2
   398  85f5 20c087             	jsr beepnow
   399  85f8 8548               	sta t2
   400                          @w:
   401  85fa 20fa1a             	jsr brkkey			; Ctrl-Z?
   402  85fd f003               	beq @nb
   403  85ff 4c3123             	jmp do_break
   404                          @nb:
   405  8602 20c087             	jsr beepnow
   406  8605 38                 	sec
   407  8606 e548               	sbc t2
   408  8608 b004               	bcs +
   409  860a 18                 	clc
   410  860b 6960ea             	adc #60000			; (past a minute)
   411  860e c554               +	cmp t5
   412  8610 90e8               	bcc @w
   413  8612 80bc               	bra @chunk
   414                          @fc:
   415  8614 4c1b77             	jmp nm_fc
   416                          
   417                          
   418                          ; BEEP frequency, ms [, volume [, pan]]: a sine wave of 1-7000 Hz for 0-30000 ms, at a
   419                          ; volume of 0-65535 (default $B000) and a pan of -32768 (left) to 32767 (right; default
   420                          ; 0, the middle), on voice 31 (docs/audio.md), then silence. It waits (Ctrl-Z stops it). One cycle of the sine plays over and over:
   421                          ; the longest of the tables (64 samples ... 4) that the rate (frequency x samples, up to
   422                          ; 28000 a second) allows. t4 = the frequency, t5 = the time, t4+2 = the volume, t5+2 =
   423                          ; the pan, t6 = the table, t7 = its samples, t3 = the rate, t2 = when it started
   424                          st_beep:
   425  8617 206982             	jsr evalint
   426  861a a5000502           	+TST32 d0
   427  861e d02f               	bne @fc1
   428  8620 a506               	lda d1+2
   429  8622 d02b               	bne @fc1
   430  8624 a504               	lda d1
   431  8626 f027               	beq @fc1
   432  8628 c9591b             	cmp #7001
   433  862b b022               	bcs @fc1
   434  862d 8550               	sta t4
   435  862f a92c00850020fb0f   	+EXPECT ','
   436  8637 206982             	jsr evalint
   437  863a a5000502           	+TST32 d0
   438  863e d00f               	bne @fc1
   439  8640 a506               	lda d1+2
   440  8642 d00b               	bne @fc1
   441  8644 a504               	lda d1
   442  8646 c93175             	cmp #30001
   443  8649 b004               	bcs @fc1
   444  864b 8554               	sta t5
   445  864d 8003               	bra +
   446                          @fc1:
   447  864f 4c1b77             	jmp nm_fc
   448  8652 a900b0             +	lda #$b000			; (the volume and the pan, if they aren't given)
   449  8655 8552               	sta t4+2
   450  8657 6456               	stz t5+2
   451  8659 20ea0f             	jsr peek
   452  865c c92c00             	cmp #','
   453  865f d050               	bne @args
   454  8661 e634d002e636       	+INC32 a5
   455  8667 206982             	jsr evalint			; the volume: 0-65535
   456  866a a5000502           	+TST32 d0
   457  866e d0df               	bne @fc1
   458  8670 a506               	lda d1+2
   459  8672 d0db               	bne @fc1
   460  8674 a504               	lda d1
   461  8676 8552               	sta t4+2
   462  8678 20ea0f             	jsr peek
   463  867b c92c00             	cmp #','
   464  867e d031               	bne @args
   465  8680 e634d002e636       	+INC32 a5
   466  8686 206982             	jsr evalint			; the pan: -32768 to 32767
   467  8689 a500               	lda d0
   468  868b 2502               	and d0+2
   469  868d c9ffff             	cmp #$ffff
   470  8690 f010               	beq @neg
   471  8692 a5000502           	+TST32 d0
   472  8696 d0b7               	bne @fc1
   473  8698 a506               	lda d1+2
   474  869a d0b3               	bne @fc1
   475  869c a504               	lda d1
   476  869e 3039               	bmi @fc				; (32768 and up)
   477  86a0 800b               	bra @pan
   478                          @neg:
   479  86a2 a506               	lda d1+2			; (negative: D0 is -1, D1 at least -32768)
   480  86a4 c9ffff             	cmp #$ffff
   481  86a7 d0a6               	bne @fc1
   482  86a9 a504               	lda d1
   483  86ab 10a2               	bpl @fc1
   484                          @pan:
   485  86ad a504               	lda d1
   486  86af 8556               	sta t5+2
   487                          @args:
   488  86b1 a554               	lda t5
   489  86b3 d001               	bne +
   490  86b5 60                 	rts
   491  86b6 a9eb87             +	lda #beepsine			; the table: 64 samples while they fit
   492  86b9 8558               	sta t6
   493  86bb a94000             	lda #64
   494  86be 855c               	sta t7
   495  86c0 a20000             	ldx #0
   496                          @t:
   497  86c3 a550               	lda t4
   498  86c5 dde187             	cmp beeplim,x
   499  86c8 9012               	bcc @ok
   500  86ca f010               	beq @ok
   501  86cc a558               	lda t6				; (the next table follows)
   502  86ce 18                 	clc
   503  86cf 655c               	adc t7
   504  86d1 8558               	sta t6
   505  86d3 465c               	lsr t7
   506  86d5 e8                 	inx
   507  86d6 e8                 	inx
   508  86d7 80ea               	bra @t
   509                          @fc:
   510  86d9 4c1b77             	jmp nm_fc
   511                          @ok:
   512  86dc a550               	lda t4				; the rate: the frequency x the samples
   513  86de a65c               	ldx t7
   514                          @m:
   515  86e0 e00100             	cpx #1
   516  86e3 f008               	beq @g
   517  86e5 0a                 	asl
   518  86e6 48                 	pha
   519  86e7 8a                 	txa
   520  86e8 4a                 	lsr
   521  86e9 aa                 	tax
   522  86ea 68                 	pla
   523  86eb 80f3               	bra @m
   524                          @g:
   525  86ed 854c               	sta t3
   526  86ef af11fd1b           	lda IO_SND_ON			; the sound on, if it isn't (and then the mix / 1:
   527  86f3 298000             	and #$0080			; BEEP alone at its full level)
   528  86f6 d010               	bne +
   529  86f8 e220               	+A8
   530  86fa a980               	lda #$80
   531  86fc 8f11fd1b           	sta IO_SND_ON
   532  8700 a900               	lda #0
   533  8702 8f28fd1b           	sta IO_SND_MIX
   534  8706 c220               	+A16
   535  8708 a91d00             +	lda #(CB >> 16)			; start, end, loop start, loop end: the cycle
   536  870b 8506               	sta d1+2
   537  870d a558               	lda t6
   538  870f 8504               	sta d1
   539  8711 a20000             	ldx #0
   540  8714 20a187             	jsr beepreg
   541  8717 a558               	lda t6
   542  8719 18                 	clc
   543  871a 655c               	adc t7
   544  871c 3a                 	dec
   545  871d 8504               	sta d1
   546  871f a20100             	ldx #1
   547  8722 20a187             	jsr beepreg
   548  8725 a558               	lda t6
   549  8727 8504               	sta d1
   550  8729 a20200             	ldx #2
   551  872c 20a187             	jsr beepreg
   552  872f a558               	lda t6
   553  8731 18                 	clc
   554  8732 655c               	adc t7
   555  8734 3a                 	dec
   556  8735 8504               	sta d1
   557  8737 a20300             	ldx #3
   558  873a 20a187             	jsr beepreg
   559  873d 6406               	stz d1+2			; the rate
   560  873f a54c               	lda t3
   561  8741 8504               	sta d1
   562  8743 a20400             	ldx #4
   563  8746 20a187             	jsr beepreg
   564  8749 a552               	lda t4+2			; the volume, the pan, no filter
   565  874b 8504               	sta d1
   566  874d a20500             	ldx #5
   567  8750 20a187             	jsr beepreg
   568  8753 a556               	lda t5+2
   569  8755 8504               	sta d1
   570  8757 a20600             	ldx #6
   571  875a 20a187             	jsr beepreg
   572  875d 6404               	stz d1
   573  875f a20700             	ldx #7
   574  8762 20a187             	jsr beepreg
   575  8765 e220               	+A8
   576  8767 a91f               	lda #BEEPVOICE
   577  8769 8f07fd1b           	sta IO_SND_TRIGGER
   578  876d c220               	+A16
   579  876f 20c087             	jsr beepnow			; wait: t5 ms by the clock
   580  8772 8548               	sta t2
   581                          @w:
   582  8774 20fa1a             	jsr brkkey			; Ctrl-Z?
   583  8777 f00d               	beq @nb
   584  8779 e220               	+A8
   585  877b a91f               	lda #BEEPVOICE
   586  877d 8f09fd1b           	sta IO_SND_OFF
   587  8781 c220               	+A16
   588  8783 4c3123             	jmp do_break
   589                          @nb:
   590  8786 20c087             	jsr beepnow
   591  8789 38                 	sec
   592  878a e548               	sbc t2
   593  878c b004               	bcs +
   594  878e 18                 	clc
   595  878f 6960ea             	adc #60000			; (past a minute)
   596  8792 c554               +	cmp t5
   597  8794 90de               	bcc @w
   598  8796 e220               	+A8
   599  8798 a91f               	lda #BEEPVOICE
   600  879a 8f09fd1b           	sta IO_SND_OFF
   601  879e c220               	+A16
   602  87a0 60                 	rts
   603                          
   604                          ; register X of BEEP's voice = d1 (24 bits)
   605                          beepreg:
   606  87a1 a504               	lda d1
   607  87a3 8f02fd1b           	sta IO_SND_REG
   608  87a7 a506               	lda d1+2
   609  87a9 29ff00             	and #$00ff
   610  87ac 8f04fd1b           	sta IO_SND_REG+2
   611  87b0 e220               	+A8
   612  87b2 8a                 	txa
   613  87b3 8f06fd1b           	sta IO_SND_REG_SELECT
   614  87b7 a91f               	lda #BEEPVOICE
   615  87b9 8f01fd1b           	sta IO_SND_REG_WRITE
   616  87bd c220               	+A16
   617  87bf 60                 	rts
   618                          
   619                          ; A = the time within the minute, in ms
   620                          beepnow:
   621  87c0 e220               	+A8
   622  87c2 8fb2fc1b           	sta IO_CLOCK_UPDATE
   623  87c6 c220               	+A16
   624  87c8 afacfc1b           	lda IO_CLOCK_SECOND
   625  87cc 29ff00             	and #$00ff
   626  87cf aa                 	tax
   627  87d0 afa8fc1b           	lda IO_CLOCK_MS
   628  87d4 e00000             -	cpx #0
   629  87d7 f007               	beq +
   630  87d9 18                 	clc
   631  87da 69e803             	adc #1000
   632  87dd ca                 	dex
   633  87de 80f4               	bra -
   634  87e0 60                 +	rts
   635                          
   636                          ; the highest frequency each table can play (28000 / its samples)
   637                          beeplim:
   638  87e1 b5016b03d606ac0d...	!word 437,875,1750,3500,7000
   639                          ; one cycle of a sine wave (8 bit signed), as 64 samples, then 32, 16, 8 and 4
   640                          beepsine:
   641                          	; 64 samples
   642  87eb 000c1925313c4751...	!byte $00,$0c,$19,$25,$31,$3c,$47,$51,$5a,$62,$6a,$70,$75,$7a,$7d,$7e
   643  87fb 7f7e7d7a75706a62...	!byte $7f,$7e,$7d,$7a,$75,$70,$6a,$62,$5a,$51,$47,$3c,$31,$25,$19,$0c
   644  880b 00f4e7dbcfc4b9af...	!byte $00,$f4,$e7,$db,$cf,$c4,$b9,$af,$a6,$9e,$96,$90,$8b,$86,$83,$82
   645  881b 818283868b90969e...	!byte $81,$82,$83,$86,$8b,$90,$96,$9e,$a6,$af,$b9,$c4,$cf,$db,$e7,$f4
   646                          	; 32 samples
   647  882b 001931475a6a757d...	!byte $00,$19,$31,$47,$5a,$6a,$75,$7d,$7f,$7d,$75,$6a,$5a,$47,$31,$19
   648  883b 00e7cfb9a6968b83...	!byte $00,$e7,$cf,$b9,$a6,$96,$8b,$83,$81,$83,$8b,$96,$a6,$b9,$cf,$e7
   649                          	; 16 samples
   650  884b 00315a757f755a31...	!byte $00,$31,$5a,$75,$7f,$75,$5a,$31,$00,$cf,$a6,$8b,$81,$8b,$a6,$cf
   651                          	; 8 samples
   652  885b 005a7f5a00a681a6   	!byte $00,$5a,$7f,$5a,$00,$a6,$81,$a6
   653                          	; 4 samples
   654  8863 007f0081           	!byte $00,$7f,$00,$81
   655                          
   656                          ; a clock byte at A0 -> VA
   657                          tbyte:
   658  8867 a720               	lda [a0]
   659  8869 4cff83             	jmp fu_setb
   660                          ; a 16 bit little endian clock value at A0 -> D1
   661                          tword:
   662  886c a720               	lda [a0]
   663  886e 8504               	sta d1
   664  8870 6406               	stz d1+2
   665  8872 60                 	rts
   666                          
   667                          fn_tyear:
   668  8873 afaffc1b           	lda IO_CLOCK_YEAR
   669  8877 4c0284             	jmp fu_setw
   670                          fn_tms:
   671  887a afa8fc1b           	lda IO_CLOCK_MS
   672  887e 4c0284             	jmp fu_setw
   673                          fn_tmonth:
   674  8881 afadfc1b           	lda IO_CLOCK_MONTH
   675  8885 4cff83             	jmp fu_setb
   676                          fn_tdom:
   677  8888 afaefc1b           	lda IO_CLOCK_DOM
   678  888c 4cff83             	jmp fu_setb
   679                          fn_tdow:
   680  888f afb1fc1b           	lda IO_CLOCK_DOW
   681  8893 4cff83             	jmp fu_setb
   682                          fn_thour:
   683  8896 afaafc1b           	lda IO_CLOCK_HOUR
   684  889a 4cff83             	jmp fu_setb
   685                          fn_tminute:
   686  889d afabfc1b           	lda IO_CLOCK_MINUTE
   687  88a1 4cff83             	jmp fu_setb
   688                          fn_tsecond:
   689  88a4 afacfc1b           	lda IO_CLOCK_SECOND
   690  88a8 4cff83             	jmp fu_setb
   691                          fn_tepoch:
   692  88ab a20200             	ldx #2				; 8 bytes, little endian: low long -> D1, high -> D0
   693  88ae bfa0fc1b           -	lda IO_CLOCK_EPOCH,x
   694  88b2 9504               	sta d1,x
   695  88b4 bfa4fc1b           	lda IO_CLOCK_EPOCH+4,x
   696  88b8 9500               	sta d0,x
   697  88ba ca                 	dex
   698  88bb ca                 	dex
   699  88bc 10f0               	bpl -
   700  88be 4c0083             	jmp setint
   701                          
   702                          ; D1.W as D2.W decimal digits (with leading zeros, more digits if it needs them) at A1
   703                          ; (A1 advances). keeps D0-D3/A0
   704                          tdec:
   705  88c1 a504               	lda d1
   706  88c3 8560               	sta rt_x
   707  88c5 a20000             	ldx #0				; digits (pushed on the stack, last first)
   708                          @l:
   709  88c8 6462               	stz rt_x+2
   710  88ca a90a00             	lda #10
   711  88cd 8564               	sta rt_y
   712  88cf da                 	phx
   713  88d0 206300             	jsr rt_divu16
   714  88d3 fa                 	plx
   715  88d4 a56a               	lda rt_r+2
   716  88d6 093000             	ora #'0'
   717  88d9 48                 	pha
   718  88da e8                 	inx
   719  88db a568               	lda rt_r
   720  88dd 8560               	sta rt_x
   721  88df d0e7               	bne @l
   722                          @z:
   723  88e1 e408               	cpx d2
   724  88e3 b007               	bcs @c
   725  88e5 a93000             	lda #'0'
   726  88e8 48                 	pha
   727  88e9 e8                 	inx
   728  88ea 80f5               	bra @z
   729                          @c:
   730  88ec 68                 	pla
   731  88ed 20f488             	jsr fu_put1
   732  88f0 ca                 	dex
   733  88f1 d0f9               	bne @c
   734  88f3 60                 	rts
   735                          
   736                          ; the byte A at A1, A1 + 1
   737                          fu_put1:
   738  88f4 e220               	+A8
   739  88f6 8724               	sta [a1]
   740  88f8 c220               	+A16
   741  88fa e624d002e626       	+INC32 a1
   742  8900 60                 	rts
   743                          
   744                          ; TIME$: the time in ISO 8601 form, YYYY-MM-DDTHH:MM:SS.mmm (local time)
   745                          fn_time:
   746  8901 18a5386900018524...	+LEAD D_NUMBUF,a1
   747  8910 a20000             	ldx #0
   748                          @l:
   749  8913 da                 	phx
   750  8914 bd7189             	lda fu_ttab+3,x			; added to it
   751  8917 29ff00             	and #$00ff
   752  891a 8504               	sta d1
   753  891c bd6f89             	lda fu_ttab+1,x			; digits
   754  891f 29ff00             	and #$00ff
   755  8922 8508               	sta d2
   756  8924 bd6e89             	lda fu_ttab,x			; the clock field
   757  8927 29ff00             	and #$00ff
   758  892a aa                 	tax
   759  892b bf00fc1b           	lda IO,x
   760  892f a408               	ldy d2
   761  8931 c00200             	cpy #2
   762  8934 d003               	bne @w
   763  8936 29ff00             	and #$00ff			; 2 digits: a byte
   764                          @w:
   765  8939 18                 	clc
   766  893a 6504               	adc d1
   767  893c 8504               	sta d1
   768  893e 20c188             	jsr tdec
   769  8941 fa                 	plx
   770  8942 bd7089             	lda fu_ttab+2,x			; what follows it
   771  8945 29ff00             	and #$00ff
   772  8948 f009               	beq @e
   773  894a 20f488             	jsr fu_put1
   774  894d e8                 	inx
   775  894e e8                 	inx
   776  894f e8                 	inx
   777  8950 e8                 	inx
   778  8951 80c0               	bra @l
   779                          @e:
   780  8953 18a5386900018520...	+LEAD D_NUMBUF,a0
   781  8962 38                 	sec
   782  8963 a524               	lda a1
   783  8965 e520               	sbc a0
   784  8967 8500               	sta d0
   785  8969 6402               	stz d0+2
   786  896b 4cd88d             	jmp copystr
   787                          
   788                          fu_ttab:				; clock field, digits, what follows, added to it
   789  896e af042d00           	!byte IO_CLOCK_YEAR-IO, 4, '-', 0
   790  8972 ad022d01           	!byte IO_CLOCK_MONTH-IO, 2, '-', 1
   791  8976 ae025400           	!byte IO_CLOCK_DOM-IO, 2, 'T', 0
   792  897a aa023a00           	!byte IO_CLOCK_HOUR-IO, 2, ':', 0
   793  897e ab023a00           	!byte IO_CLOCK_MINUTE-IO, 2, ':', 0
   794  8982 ac022e00           	!byte IO_CLOCK_SECOND-IO, 2, '.', 0
   795  8986 a8030000           	!byte IO_CLOCK_MS-IO, 3, 0, 0
   796                          
   797                          ; RNDBYTE or RNDBYTE(): a random byte, 0-255
   798                          fn_rndbyte:
   799  898a a92800             	lda #'('
   800  898d 20d383             	jsr fu_take
   801  8990 d008               	bne @g
   802  8992 a92900850020fb0f   	+EXPECT ')'
   803                          @g:
   804  899a e220               	+A8
   805  899c 8f21fc1b           	sta IO_RANDBYTE
   806  89a0 af21fc1b           	lda IO_RANDBYTE
   807  89a4 c220               	+A16
   808  89a6 4cff83             	jmp fu_setb
   809                          
   810                          ; IRND(limit): a random integer from 0 to limit-1 (limit 1 or more, up to 64 bits)
   811                          fn_irnd:
   812  89a9 20df82             	jsr pnum
   813  89ac 209b83             	jsr fu_vaint
   814  89af a502               	lda d0+2
   815  89b1 3038               	bmi @fc
   816  89b3 0500               	ora d0
   817  89b5 0504               	ora d1
   818  89b7 0506               	ora d1+2
   819  89b9 f030               	beq @fc
   820  89bb a5008508a502850a   	+MOV32 d0,d2			; the limit
   821  89c3 a504850ca506850e   	+MOV32 d1,d3
   822  89cb 205e85             	jsr fu_rnd8			; 64 random bits, top bit cleared (so it's positive)
   823  89ce a502               	lda d0+2
   824  89d0 29ff7f             	and #$7fff
   825  89d3 8502               	sta d0+2
   826  89d5 202779             	jsr divs64			; the remainder
   827  89d8 a5088500a50a8502   	+MOV32 d2,d0
   828  89e0 a50c8504a50e8506   	+MOV32 d3,d1
   829  89e8 4c0083             	jmp setint
   830                          @fc:
   831  89eb 4c8383             	jmp fcerr
   832                          
   833                          ; ROOT(x, n): the nth root of x (an odd root of a negative number is negative)
   834                          fn_root:
   835  89ee a92800850020fb0f   	+EXPECT '('
   836  89f6 204782             	jsr evalnum
   837  89f9 208983             	jsr fu_vaflt
   838  89fc a08e00b738488888...	+PUSHVA
   839  8a09 a92c00850020fb0f   	+EXPECT ','
   840  8a11 204782             	jsr evalnum
   841  8a14 a92900850020fb0f   	+EXPECT ')'
   842  8a1c a09000689738c8c8...	+POPVB				; VB = x, VA = n
   843  8a29 208983             	jsr fu_vaflt
   844                          	; VC = 1/n
   845  8a2c a08400             	ldy #D_VA+4
   846  8a2f 203c83             	jsr fu_yarg
   847  8a32 a96000             	lda #XA
   848  8a35 a25300             	ldx #FP_CLASS-IO
   849  8a38 205a83             	jsr fu_fp
   850  8a3b 4a                 	lsr
   851  8a3c 9003               	bcc +
   852  8a3e 4c8383             	jmp fcerr
   853                          +
   854  8a41 a92100             	lda #X+1
   855  8a44 a24000             	ldx #FP_INIT-IO
   856  8a47 205a83             	jsr fu_fp
   857  8a4a a92000             	lda #X
   858  8a4d a24300             	ldx #FP_DIV-IO
   859  8a50 205a83             	jsr fu_fp
   860  8a53 a0a400             	ldy #D_VC+4
   861  8a56 204183             	jsr fu_accy
   862  8a59 641c               	stz d7				; negate the result?
   863  8a5b a09400             	ldy #D_VB+4
   864  8a5e 202583             	jsr fu_yacc
   865  8a61 205483             	jsr fu_class
   866  8a64 290200             	and #2
   867  8a67 f049               	beq @pos
   868                          	; x < 0: n has to be an odd integer. FACC = n, FARG = n rounded
   869  8a69 a08400             	ldy #D_VA+4
   870  8a6c 202583             	jsr fu_yacc
   871  8a6f a92700             	lda #X+7
   872  8a72 a25200             	ldx #FP_FUNC-IO
   873  8a75 205a83             	jsr fu_fp
   874  8a78 a20800             	ldx #8
   875  8a7b bfe0fc1b           -	lda FPACC,x
   876  8a7f 9ff0fc1b           	sta FPARG,x
   877  8a83 ca                 	dex
   878  8a84 ca                 	dex
   879  8a85 10f4               	bpl -
   880  8a87 a08400             	ldy #D_VA+4
   881  8a8a 202583             	jsr fu_yacc
   882  8a8d a92000             	lda #X
   883  8a90 a24f00             	ldx #FP_CMP-IO
   884  8a93 205a83             	jsr fu_fp
   885  8a96 4a                 	lsr
   886  8a97 9035               	bcc @fc				; not an integer
   887  8a99 209b83             	jsr fu_vaint
   888  8a9c a504               	lda d1
   889  8a9e 4a                 	lsr
   890  8a9f 902d               	bcc @fc				; even
   891  8aa1 a09400             	ldy #D_VB+4
   892  8aa4 202583             	jsr fu_yacc
   893  8aa7 a92200             	lda #X+2			; |x|
   894  8aaa a25200             	ldx #FP_FUNC-IO
   895  8aad 205a83             	jsr fu_fp
   896  8ab0 e61c               	inc d7
   897                          @pos:
   898  8ab2 a0a400             	ldy #D_VC+4
   899  8ab5 203c83             	jsr fu_yarg
   900  8ab8 a92000             	lda #X
   901  8abb a24e00             	ldx #FP_POW-IO
   902  8abe 205a83             	jsr fu_fp
   903  8ac1 a51c               	lda d7
   904  8ac3 d003               	bne +
   905  8ac5 4c4c85             	jmp fresult
   906  8ac8 a92300             +	lda #X+3			; negate
   907  8acb 4c4685             	jmp fu_fpfunc
   908                          @fc:
   909  8ace 4c8383             	jmp fcerr
   910                          
   911                          fn_peek:
   912  8ad1 a92800850020fb0f   	+EXPECT '('
   913  8ad9 207e82             	jsr evaladdr
   914  8adc a92900850020fb0f   	+EXPECT ')'
   915  8ae4 a704               	lda [d1]
   916  8ae6 4cff83             	jmp fu_setb
   917                          
   918                          fn_fre:
   919  8ae9 20f28a             	jsr pnum0
   920  8aec 205b04             	jsr fre
   921  8aef 4c0083             	jmp setint
   922                          
   923                          ; ( anything ), ignored
   924                          pnum0:
   925  8af2 a92800850020fb0f   	+EXPECT '('
   926  8afa 20123e             	jsr eval
   927  8afd a92900850020fb0f   	+EXPECT ')'
   928  8b05 60                 	rts
   929                          
   930                          fn_pos:
   931  8b06 20f28a             	jsr pnum0
   932  8b09 af14fc1b           	lda IO_CON_CURSORH		; 0 = the first column, like LOCATE
   933  8b0d 4cff83             	jmp fu_setb
   934                          
   935                          fn_lomem:
   936  8b10 a5388504a53a8506   	+MOV32 a6,d1
   937  8b18 4c0684             	jmp fu_setd1
   938                          fn_himem:
   939  8b1b a00800b7388504c8...	+LDD32 D_HIMEM,d1
   940  8b28 4c0684             	jmp fu_setd1
   941                          
   942                          ; ---------------------------------------------------------------- CALL
   943                          
   944                          ; CALL address [, A [, X [, Y]]]    (a statement)
   945                          ; CALL(address [, A ...])           (a function: X:A when it returns, X the high word)
   946                          ; JSL to the address in native mode, A/X/Y 16 bits, D = 0, DB = its bank. It returns with RTL
   947                          docall:
   948  8b2b a90000             	lda #0
   949  8b2e 800b               	bra callcore
   950                          fn_call:
   951  8b30 a92800850020fb0f   	+EXPECT '('
   952  8b38 a90100             	lda #1
   953                          callcore:
   954  8b3b 48                 	pha				; the form
   955  8b3c 207e82             	jsr evaladdr
   956  8b3f d406d404           	+PUSH32 d1			; the address
   957  8b43 f40000             	pea 0				; the count (in bytes)
   958  8b46 f40000             	pea 0				; Y
   959  8b49 f40000             	pea 0				; X
   960  8b4c f40000             	pea 0				; A: the frame is S+1: A, X, Y, count, address, form
   961                          @l:
   962  8b4f a92c00             	lda #','
   963  8b52 20d383             	jsr fu_take
   964  8b55 d020               	bne @e
   965  8b57 206982             	jsr evalint
   966  8b5a a307               	lda 7,s
   967  8b5c c90600             	cmp #6
   968  8b5f 9003               	bcc +
   969  8b61 4c8383             	jmp fcerr			; more than three
   970  8b64 3b                 +	tsc
   971  8b65 18                 	clc
   972  8b66 6307               	adc 7,s
   973  8b68 aa                 	tax
   974  8b69 a504               	lda d1
   975  8b6b 9f010000           	sta+3 1,x			; bank 0: the frame
   976  8b6f a307               	lda 7,s
   977  8b71 1a                 	inc
   978  8b72 1a                 	inc
   979  8b73 8307               	sta 7,s
   980  8b75 80d8               	bra @l
   981                          @e:
   982  8b77 a30d               	lda 13,s
   983  8b79 f008               	beq @go
   984  8b7b a92900850020fb0f   	+EXPECT ')'
   985                          @go:
   986  8b83 d436d434           	+PUSH32 a5			; (the frame is now at S+9)
   987  8b87 d43ad438           	+PUSH32 a6
   988  8b8b 4b                 	phk				; the return address (S+12)
   989  8b8c f4ae8b             	pea @ret-1
   990  8b8f e220               	+A8
   991  8b91 a316               	lda 22,s			; the bank of the routine, for the RTL (S+13)
   992  8b93 48                 	pha
   993  8b94 c220               	+A16
   994  8b96 a315               	lda 21,s			; the address - 1 (S+15)
   995  8b98 3a                 	dec
   996  8b99 48                 	pha
   997  8b9a e220               	+A8
   998  8b9c a319               	lda 25,s			; DB = the routine's bank
   999  8b9e 48                 	pha
  1000  8b9f ab                 	plb
  1001  8ba0 c220               	+A16
  1002  8ba2 a90000             	lda #0
  1003  8ba5 5b                 	tcd
  1004  8ba6 a313               	lda 19,s			; Y
  1005  8ba8 a8                 	tay
  1006  8ba9 a311               	lda 17,s			; X
  1007  8bab aa                 	tax
  1008  8bac a30f               	lda 15,s			; A
  1009  8bae 6b                 	rtl				; "JSL" to the routine
  1010                          @ret:
  1011  8baf c238               	rep #$38			; back: 16 bits, binary
  1012  8bb1 4b                 	phk
  1013  8bb2 ab                 	plb
  1014  8bb3 48                 	pha
  1015  8bb4 a90002             	lda #BDP
  1016  8bb7 5b                 	tcd
  1017  8bb8 68                 	pla
  1018  8bb9 8504               	sta d1
  1019  8bbb 8606               	stx d1+2
  1020  8bbd 68853868853a       	+POP32 a6
  1021  8bc3 688534688536       	+POP32 a5
  1022  8bc9 3b                 	tsc
  1023  8bca 18                 	clc
  1024  8bcb 690e00             	adc #14
  1025  8bce 1b                 	tcs
  1026  8bcf 4cef83             	jmp fu_set32s
  1027                          
  1028                          ; ---------------------------------------------------------------- string functions
  1029                          
  1030                          fn_len:
  1031  8bd2 20ec82             	jsr pstrarg
  1032  8bd5 a08800b7388504c8...	+LDD32 D_VA+8,d1
  1033  8be2 4c0684             	jmp fu_setd1
  1034                          
  1035                          fn_asc:
  1036  8be5 20ec82             	jsr pstrarg
  1037  8be8 a08800b738c8c817...	+TSTD32 D_VA+8
  1038  8bf1 d003               	bne +
  1039  8bf3 4c8383             	jmp fcerr
  1040  8bf6 20ad83             +	jsr fu_vastr
  1041  8bf9 a720               	lda [a0]
  1042  8bfb 4cff83             	jmp fu_setb
  1043                          
  1044                          ; VAL(string): the number at the start of it (0 if none)
  1045                          fn_val:
  1046  8bfe 20ec82             	jsr pstrarg
  1047  8c01 20ad83             	jsr fu_vastr
  1048  8c04 4cf37c             	jmp strnum
  1049                          
  1050                          fn_chr:
  1051  8c07 20df82             	jsr pnum
  1052  8c0a 209b83             	jsr fu_vaint
  1053  8c0d 207383             	jsr fu_u8
  1054  8c10 a504               	lda d1
  1055  8c12 8508               	sta d2
  1056  8c14 a90100             	lda #1
  1057  8c17 4c3290             	jmp fu_fill
  1058                          
  1059                          fn_str:
  1060  8c1a 20df82             	jsr pnum
  1061  8c1d 204b7a             	jsr numtext
  1062  8c20 6408               	stz d2				; add a space?
  1063  8c22 a720               	lda [a0]
  1064  8c24 29ff00             	and #$00ff
  1065  8c27 c92d00             	cmp #'-'
  1066  8c2a f002               	beq +
  1067  8c2c e608               	inc d2
  1068  8c2e a00000             +	ldy #0
  1069  8c31 b720               -	lda [a0],y
  1070  8c33 29ff00             	and #$00ff
  1071  8c36 f003               	beq +
  1072  8c38 c8                 	iny
  1073  8c39 80f6               	bra -
  1074  8c3b 98                 +	tya				; (the digits are copied without the 68000's extra zero)
  1075  8c3c 18                 	clc
  1076  8c3d 6508               	adc d2
  1077  8c3f 8500               	sta d0
  1078  8c41 6402               	stz d0+2
  1079  8c43 a5208528a522852a   	+MOV32 a0,a2
  1080  8c4b 203b7e             	jsr mkstr
  1081  8c4e a5208524a5228526   	+MOV32 a0,a1
  1082  8c56 a508               	lda d2
  1083  8c58 f00e               	beq +
  1084  8c5a a92000             	lda #' '
  1085  8c5d 20f488             	jsr fu_put1
  1086  8c60 a500d002c602c600   	+DEC32 d0
  1087  8c68 a5288520a52a8522   +	+MOV32 a2,a0
  1088  8c70 4cf57d             	jmp copyb
  1089                          
  1090                          ; ( string , n ) -> VA = the string, D1 = n (0-65535)
  1091                          strn:
  1092  8c73 a92800850020fb0f   	+EXPECT '('
  1093  8c7b 205882             	jsr evalstr
  1094  8c7e a08e00b738488888...	+PUSHVA
  1095  8c8b a92c00850020fb0f   	+EXPECT ','
  1096  8c93 206982             	jsr evalint
  1097  8c96 207a83             	jsr fu_u16
  1098  8c99 d404               	pei (d1)
  1099  8c9b a92900850020fb0f   	+EXPECT ')'
  1100  8ca3 fa                 	plx
  1101  8ca4 a08000             	ldy #D_VA			; the string back into VA (the 68000 also leaves it in VB)
  1102  8ca7 68                 -	pla
  1103  8ca8 9738               	sta [a6],y
  1104  8caa c8                 	iny
  1105  8cab c8                 	iny
  1106  8cac c09000             	cpy #D_VA+16
  1107  8caf d0f6               	bne -
  1108  8cb1 8604               	stx d1
  1109  8cb3 6406               	stz d1+2
  1110  8cb5 60                 	rts
  1111                          
  1112                          fn_left:
  1113  8cb6 20738c             	jsr strn
  1114  8cb9 a08800             	ldy #D_VA+8
  1115  8cbc a504               	lda d1
  1116  8cbe d738               	cmp [a6],y
  1117  8cc0 b002               	bcs +
  1118  8cc2 9738               	sta [a6],y
  1119  8cc4 60                 +	rts
  1120                          
  1121                          fn_right:
  1122  8cc5 20738c             	jsr strn
  1123  8cc8 a08800             	ldy #D_VA+8
  1124  8ccb a504               	lda d1
  1125  8ccd d738               	cmp [a6],y
  1126  8ccf b00d               	bcs +
  1127  8cd1 b738               	lda [a6],y
  1128  8cd3 38                 	sec
  1129  8cd4 e504               	sbc d1
  1130  8cd6 48                 	pha
  1131  8cd7 a504               	lda d1
  1132  8cd9 9738               	sta [a6],y
  1133  8cdb 68                 	pla
  1134  8cdc 8001               	bra fu_vaadd
  1135  8cde 60                 +	rts
  1136                          
  1137                          ; D_VA+4 (the string pointer) + A
  1138                          fu_vaadd:
  1139  8cdf 18                 	clc
  1140  8ce0 a08400             	ldy #D_VA+4
  1141  8ce3 7738               	adc [a6],y
  1142  8ce5 9738               	sta [a6],y
  1143  8ce7 c8                 	iny
  1144  8ce8 c8                 	iny
  1145  8ce9 b738               	lda [a6],y
  1146  8ceb 690000             	adc #0
  1147  8cee 9738               	sta [a6],y
  1148  8cf0 60                 	rts
  1149                          
  1150                          ; MID$(string, start [, length])
  1151                          fn_mid:
  1152  8cf1 a92800850020fb0f   	+EXPECT '('
  1153  8cf9 205882             	jsr evalstr
  1154  8cfc a08e00b738488888...	+PUSHVA
  1155  8d09 a92c00850020fb0f   	+EXPECT ','
  1156  8d11 206982             	jsr evalint
  1157  8d14 207a83             	jsr fu_u16
  1158  8d17 a504               	lda d1
  1159  8d19 d003               	bne +
  1160  8d1b 4c8383             	jmp fcerr
  1161  8d1e d404               +	pei (d1)			; start
  1162  8d20 a9ffff             	lda #65535			; the length if none is given
  1163  8d23 8504               	sta d1
  1164  8d25 a92c00             	lda #','
  1165  8d28 20d383             	jsr fu_take
  1166  8d2b d006               	bne @nl
  1167  8d2d 206982             	jsr evalint
  1168  8d30 207a83             	jsr fu_u16
  1169                          @nl:
  1170  8d33 d404               	pei (d1)
  1171  8d35 a92900850020fb0f   	+EXPECT ')'
  1172  8d3d 68                 	pla
  1173  8d3e 8514               	sta d5				; length
  1174  8d40 68                 	pla
  1175  8d41 8518               	sta d6				; start
  1176  8d43 a08000             	ldy #D_VA
  1177  8d46 68                 -	pla
  1178  8d47 9738               	sta [a6],y
  1179  8d49 c8                 	iny
  1180  8d4a c8                 	iny
  1181  8d4b c09000             	cpy #D_VA+16
  1182  8d4e d0f6               	bne -
  1183  8d50 a08800             	ldy #D_VA+8
  1184  8d53 a518               	lda d6
  1185  8d55 3a                 	dec
  1186  8d56 d738               	cmp [a6],y
  1187  8d58 9006               	bcc @in
  1188  8d5a a90000             	lda #0				; past the end
  1189  8d5d 9738               	sta [a6],y
  1190  8d5f 60                 	rts
  1191                          @in:
  1192  8d60 8504               	sta d1
  1193  8d62 20df8c             	jsr fu_vaadd
  1194  8d65 a08800             	ldy #D_VA+8
  1195  8d68 b738               	lda [a6],y
  1196  8d6a 38                 	sec
  1197  8d6b e504               	sbc d1				; what's left
  1198  8d6d c514               	cmp d5
  1199  8d6f 9002               	bcc +
  1200  8d71 a514               	lda d5
  1201  8d73 9738               +	sta [a6],y
  1202  8d75 60                 	rts
  1203                          
  1204                          ; D0:D1 as hex digits (at least D2.W of them) -> A0 text, D0 length
  1205                          hextext:
  1206  8d76 a02801             	ldy #D_NUMBUF+40
  1207  8d79 a90000             	lda #0
  1208  8d7c e220               	+A8
  1209  8d7e 9738               	sta [a6],y
  1210  8d80 c220               	+A16
  1211  8d82 640c               	stz d3				; digits
  1212                          @l:
  1213  8d84 88                 	dey
  1214  8d85 a504               	lda d1
  1215  8d87 290f00             	and #15
  1216  8d8a aa                 	tax
  1217  8d8b bdc88d             	lda fu_hexdig,x
  1218  8d8e e220               	+A8
  1219  8d90 9738               	sta [a6],y
  1220  8d92 c220               	+A16
  1221  8d94 e60c               	inc d3
  1222  8d96 a20400             	ldx #4
  1223  8d99 4602               -	lsr d0+2
  1224  8d9b 6600               	ror d0
  1225  8d9d 6606               	ror d1+2
  1226  8d9f 6604               	ror d1
  1227  8da1 ca                 	dex
  1228  8da2 d0f5               	bne -
  1229  8da4 a50c               	lda d3
  1230  8da6 c508               	cmp d2
  1231  8da8 90da               	bcc @l
  1232  8daa a500               	lda d0
  1233  8dac 0502               	ora d0+2
  1234  8dae 0504               	ora d1
  1235  8db0 0506               	ora d1+2
  1236  8db2 d0d0               	bne @l
  1237  8db4 98                 	tya
  1238  8db5 18                 	clc
  1239  8db6 6538               	adc a6
  1240  8db8 8520               	sta a0
  1241  8dba a53a               	lda a6+2
  1242  8dbc 690000             	adc #0
  1243  8dbf 8522               	sta a0+2
  1244  8dc1 a50c               	lda d3
  1245  8dc3 8500               	sta d0
  1246  8dc5 6402               	stz d0+2
  1247  8dc7 60                 	rts
  1248                          fu_hexdig:
  1249  8dc8 3031323334353637...	!tx "0123456789ABCDEF"
  1250                          
  1251                          ; VA = a temporary copy of D0 bytes at A0
  1252                          copystr:
  1253  8dd8 a5208528a522852a   	+MOV32 a0,a2
  1254  8de0 203b7e             	jsr mkstr
  1255  8de3 a5208524a5228526   	+MOV32 a0,a1
  1256  8deb a5288520a52a8522   	+MOV32 a2,a0
  1257  8df3 4cf57d             	jmp copyb
  1258                          
  1259                          ; HEX$(n): hex digits without leading zeros. A negative number is shown as its 64 bit
  1260                          ; two's complement (HEX$(-1) = "FFFFFFFFFFFFFFFF")
  1261                          fn_hex:
  1262  8df6 20df82             	jsr pnum
  1263  8df9 209b83             	jsr fu_vaint
  1264  8dfc a90100             	lda #1
  1265  8dff 8508               	sta d2
  1266  8e01 20768d             	jsr hextext
  1267  8e04 80d2               	bra copystr
  1268                          
  1269                          ; DEC(hex string): its value. A $, 0x or &H in front or an h after are allowed. Anything
  1270                          ; else that isn't hex gives 0
  1271                          fn_dec:
  1272  8e06 20ec82             	jsr pstrarg
  1273  8e09 20ad83             	jsr fu_vastr
  1274  8e0c a500               	lda d0				; (a string is 65535 bytes at most)
  1275  8e0e c93f00             	cmp #63
  1276  8e11 9003               	bcc +
  1277  8e13 a93f00             	lda #63
  1278  8e16 8540               +	sta t0
  1279  8e18 18a5386940018524...	+LEAD D_SCRATCH,a1
  1280  8e27 a00000             	ldy #0
  1281  8e2a e220               	+A8
  1282  8e2c c440               -	cpy t0
  1283  8e2e f007               	beq +
  1284  8e30 b720               	lda [a0],y
  1285  8e32 9724               	sta [a1],y
  1286  8e34 c8                 	iny
  1287  8e35 80f5               	bra -
  1288  8e37 a900               +	lda #0
  1289  8e39 9724               	sta [a1],y
  1290  8e3b c220               	+A16
  1291  8e3d a5248520a5268522   	+MOV32 a1,a0
  1292  8e45 20ea10             	jsr peeka0
  1293  8e48 a500               	lda d0
  1294  8e4a 29ff00             	and #$00ff
  1295  8e4d c92400             	cmp #'$'
  1296  8e50 f02c               	beq @p1
  1297  8e52 c92600             	cmp #'&'
  1298  8e55 f014               	beq @amp
  1299  8e57 c93000             	cmp #'0'
  1300  8e5a d028               	bne @num
  1301  8e5c 20c48e             	jsr fu_dec1
  1302  8e5f c97800             	cmp #'x'
  1303  8e62 f014               	beq @p2
  1304  8e64 c95800             	cmp #'X'
  1305  8e67 f00f               	beq @p2
  1306  8e69 8019               	bra @num
  1307                          @amp:
  1308  8e6b 20c48e             	jsr fu_dec1
  1309  8e6e c94800             	cmp #'H'
  1310  8e71 f005               	beq @p2
  1311  8e73 c96800             	cmp #'h'
  1312  8e76 d049               	bne @zero
  1313                          @p2:
  1314  8e78 e620d002e622       	+INC32 a0
  1315                          @p1:
  1316  8e7e e620d002e622       	+INC32 a0
  1317                          @num:
  1318  8e84 20fb7a             	jsr hexnum
  1319  8e87 a508               	lda d2
  1320  8e89 f036               	beq @zero
  1321  8e8b a720               	lda [a0]
  1322  8e8d 29ff00             	and #$00ff
  1323  8e90 c96800             	cmp #'h'
  1324  8e93 f005               	beq @h
  1325  8e95 c94800             	cmp #'H'
  1326  8e98 d006               	bne @e
  1327                          @h:
  1328  8e9a e620d002e622       	+INC32 a0
  1329                          @e:
  1330  8ea0 d402d400           	+PUSH32 d0
  1331  8ea4 d406d404           	+PUSH32 d1
  1332  8ea8 20ea10             	jsr peeka0
  1333  8eab 688504688506       	+POP32 d1
  1334  8eb1 688500688502       	+POP32 d0
  1335  8eb7 a720               	lda [a0]
  1336  8eb9 29ff00             	and #$00ff
  1337  8ebc d003               	bne @zero
  1338  8ebe 4c0083             	jmp setint
  1339                          @zero:
  1340  8ec1 4cfa83             	jmp fu_zero
  1341                          ; A = the byte at 1(A0)
  1342                          fu_dec1:
  1343  8ec4 a00100             	ldy #1
  1344  8ec7 b720               	lda [a0],y
  1345  8ec9 29ff00             	and #$00ff
  1346  8ecc 60                 	rts
  1347                          
  1348                          ; INSTR([start,] string, find): where find is in string (1 = the first character), or 0
  1349                          fn_instr:
  1350  8ecd a92800850020fb0f   	+EXPECT '('
  1351  8ed5 f40000             	pea 0
  1352  8ed8 f40100             	pea 1				; start
  1353  8edb 20123e             	jsr eval
  1354  8ede a08000b738         	+LDD D_VA
  1355  8ee3 c90300             	cmp #T_STR
  1356  8ee6 f026               	beq @s
  1357  8ee8 209b83             	jsr fu_vaint
  1358  8eeb a500               	lda d0
  1359  8eed 0502               	ora d0+2
  1360  8eef f003               	beq +
  1361  8ef1 4c8383             	jmp fcerr
  1362                          +
  1363  8ef4 a504               	lda d1
  1364  8ef6 0506               	ora d1+2
  1365  8ef8 d003               	bne +
  1366  8efa 4c8383             	jmp fcerr
  1367                          +
  1368  8efd 68                 	pla
  1369  8efe 68                 	pla
  1370  8eff d406d404           	+PUSH32 d1
  1371  8f03 a92c00850020fb0f   	+EXPECT ','
  1372  8f0b 205882             	jsr evalstr
  1373                          @s:
  1374  8f0e a08e00b738488888...	+PUSHVA
  1375  8f1b a92c00850020fb0f   	+EXPECT ','
  1376  8f23 205882             	jsr evalstr
  1377  8f26 a92900850020fb0f   	+EXPECT ')'
  1378  8f2e a09000689738c8c8...	+POPVB
  1379  8f3b 688514688516       	+POP32 d5			; start
  1380  8f41 a09400b7388520c8...	+LDD32 D_VB+4,a0		; string
  1381  8f4e a09800b7388500c8...	+LDD32 D_VB+8,d0
  1382  8f5b a08400b7388524c8...	+LDD32 D_VA+4,a1		; find
  1383  8f68 a08800b7388504c8...	+LDD32 D_VA+8,d1
  1384  8f75 38                 	sec				; last place it could start (0 based)
  1385  8f76 a500               	lda d0
  1386  8f78 e504               	sbc d1
  1387  8f7a 8508               	sta d2
  1388  8f7c a502               	lda d0+2
  1389  8f7e e506               	sbc d1+2
  1390  8f80 850a               	sta d2+2
  1391  8f82 9056               	bcc @no
  1392  8f84 a514850ca516850e   	+MOV32 d5,d3
  1393  8f8c a50cd002c60ec60c   	+DEC32 d3			; place (0 based)
  1394                          @l:
  1395  8f94 a50ac50ed004a508...	+CMP32 d3,d2
  1396  8f9e 903a               	bcc @no
  1397  8fa0 18                 	clc
  1398  8fa1 a520               	lda a0
  1399  8fa3 650c               	adc d3
  1400  8fa5 8528               	sta a2
  1401  8fa7 a522               	lda a0+2
  1402  8fa9 650e               	adc d3+2
  1403  8fab 852a               	sta a2+2
  1404  8fad a00000             	ldy #0
  1405                          @c:
  1406  8fb0 c404               	cpy d1
  1407  8fb2 f00d               	beq @yes
  1408  8fb4 e220               	+A8
  1409  8fb6 b728               	lda [a2],y
  1410  8fb8 d724               	cmp [a1],y
  1411  8fba c220               	+A16
  1412  8fbc d014               	bne @n
  1413  8fbe c8                 	iny
  1414  8fbf 80ef               	bra @c
  1415                          @yes:
  1416  8fc1 a50c8504a50e8506   	+MOV32 d3,d1
  1417  8fc9 e604d002e606       	+INC32 d1
  1418  8fcf 4c0684             	jmp fu_setd1
  1419                          @n:
  1420  8fd2 e60cd002e60e       	+INC32 d3
  1421  8fd8 80ba               	bra @l
  1422                          @no:
  1423  8fda 4cfa83             	jmp fu_zero
  1424                          @fc:
  1425  8fdd 4c8383             	jmp fcerr
  1426                          
  1427                          ; STRING$(n, character code or string)
  1428                          fn_string:
  1429  8fe0 a92800850020fb0f   	+EXPECT '('
  1430  8fe8 206982             	jsr evalint
  1431  8feb 207a83             	jsr fu_u16
  1432  8fee d404               	pei (d1)
  1433  8ff0 a92c00850020fb0f   	+EXPECT ','
  1434  8ff8 20123e             	jsr eval
  1435  8ffb a92900850020fb0f   	+EXPECT ')'
  1436  9003 a08000b738         	+LDD D_VA
  1437  9008 c90300             	cmp #T_STR
  1438  900b d01a               	bne @n
  1439  900d a08800b738c8c817...	+TSTD32 D_VA+8
  1440  9016 d003               	bne +
  1441  9018 4c8383             	jmp fcerr
  1442  901b 20ad83             +	jsr fu_vastr
  1443  901e a720               	lda [a0]
  1444  9020 29ff00             	and #$00ff
  1445  9023 8508               	sta d2
  1446  9025 800a               	bra @m
  1447                          @n:
  1448  9027 209b83             	jsr fu_vaint
  1449  902a 207383             	jsr fu_u8
  1450  902d a504               	lda d1
  1451  902f 8508               	sta d2
  1452                          @m:
  1453  9031 68                 	pla
  1454                          ; VA = A copies of the byte D2
  1455                          fu_fill:
  1456  9032 8500               	sta d0
  1457  9034 6402               	stz d0+2
  1458                          ; VA = D0 copies of the byte D2
  1459                          fillstr:
  1460  9036 203b7e             	jsr mkstr
  1461  9039 a5000502           	+TST32 d0
  1462  903d f010               	beq @r
  1463  903f a00000             	ldy #0
  1464  9042 a508               	lda d2
  1465  9044 e220               	+A8
  1466  9046 9720               -	sta [a0],y
  1467  9048 c8                 	iny
  1468  9049 c400               	cpy d0
  1469  904b d0f9               	bne -
  1470  904d c220               	+A16
  1471                          @r:
  1472  904f 60                 	rts
  1473                          
  1474                          fn_space:
  1475  9050 20df82             	jsr pnum
  1476  9053 209b83             	jsr fu_vaint
  1477  9056 207a83             	jsr fu_u16
  1478  9059 a92000             	lda #' '
  1479  905c 8508               	sta d2
  1480  905e a504               	lda d1
  1481  9060 80d0               	bra fu_fill
  1482                          
  1483                          ; (casestr: D5 = 'a' to make capitals, 'A' for small letters)
  1484                          fn_ucase:
  1485  9062 a96100             	lda #'a'
  1486  9065 8003               	bra casestr
  1487                          fn_lcase:
  1488  9067 a94100             	lda #'A'
  1489                          casestr:
  1490  906a 48                 	pha
  1491  906b 20ec82             	jsr pstrarg
  1492  906e 68                 	pla
  1493  906f 8514               	sta d5
  1494  9071 20ad83             	jsr fu_vastr
  1495  9074 a5208528a522852a   	+MOV32 a0,a2
  1496  907c 203b7e             	jsr mkstr
  1497  907f a5000502           	+TST32 d0
  1498  9083 f020               	beq @r
  1499  9085 a00000             	ldy #0
  1500                          @l:
  1501  9088 b728               	lda [a2],y
  1502  908a 29ff00             	and #$00ff
  1503  908d aa                 	tax
  1504  908e 38                 	sec
  1505  908f e514               	sbc d5
  1506  9091 c91a00             	cmp #26
  1507  9094 8a                 	txa
  1508  9095 b003               	bcs +
  1509  9097 492000             	eor #$20
  1510  909a e220               +	+A8
  1511  909c 9720               	sta [a0],y
  1512  909e c220               	+A16
  1513  90a0 c8                 	iny
  1514  90a1 c400               	cpy d0
  1515  90a3 d0e3               	bne @l
  1516                          @r:
  1517  90a5 60                 	rts
  1518                          
  1519                          ; INKEY$: the key waiting, or "" if there's none
  1520                          fn_inkey:
  1521  90a6 64006402           	+CLR32 d0
  1522  90aa e220               	+A8
  1523  90ac af00fc1b           	lda IO_KEYQ_SIZE
  1524  90b0 c220               	+A16
  1525  90b2 29ff00             	and #$00ff
  1526  90b5 d003               	bne +
  1527  90b7 4c3b7e             	jmp mkstr
  1528  90ba af01fc1b           +	lda IO_KEYQ_WAITING
  1529  90be 29ff00             	and #$00ff
  1530  90c1 8508               	sta d2
  1531  90c3 e220               	+A8
  1532  90c5 8f02fc1b           	sta IO_KEYQ_DEQUEUE
  1533  90c9 c220               	+A16
  1534  90cb a90100             	lda #1
  1535  90ce 4c3290             	jmp fu_fill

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
    24  90d1 6e969197d3976b9a...	!word st_open,st_close,st_write,st_kill,st_name,st_prefix,st_catalog,st_filer
    25  90e1 1d9b3e9b           	!word st_mkdir,st_rmdir
    26                          
    27                          ; call the MLI: A = the call number, the table at FT -> D0 = the ProDOS error, Z set if
    28                          ; none (A = it too). Keeps the other pseudo registers
    29                          mli:
    30  90e5 e220               	+A8
    31  90e7 8ff40f00           	sta+3 FTRAMP+4
    32  90eb c220               	+A16
    33  90ed a92210             	lda #$1022			; JSL $001010
    34  90f0 8ff00f00           	sta+3 FTRAMP
    35  90f4 a91000             	lda #(MLI_ENTRY >> 8) & $ffff
    36  90f7 8ff20f00           	sta+3 FTRAMP+2
    37  90fb a9000f             	lda #FT & $ffff
    38  90fe 8ff50f00           	sta+3 FTRAMP+5
    39  9102 a9006b             	lda #$6b00 | (FT >> 16)		; the bank, RTL
    40  9105 8ff70f00           	sta+3 FTRAMP+7
    41  9109 22f00f00           	jsl FTRAMP
    42  910d 29ff00             	and #$00ff
    43  9110 8500               	sta d0
    44  9112 6402               	stz d0+2
    45  9114 60                 	rts
    46                          
    47                          ; CLOSE with ref_num 0: every file the MLI has open (a cold start: files left open before
    48                          ; a reset). Keeps all but D0
    49                          mliclose0:
    50  9115 a90100             	lda #1				; +0 1, +1 ref_num 0
    51  9118 8f000f00           	sta+3 FT
    52  911c a9cc00             	lda #$cc
    53  911f 80c4               	bra mli
    54                          
    55                          ; store A1 as a 3 byte little endian pointer at FT+X (a parameter table field). Keeps all
    56                          ; but A
    57                          put24:
    58  9121 a524               	lda a1
    59  9123 9f000f00           	sta+3 FT,x
    60  9127 a525               	lda a1+1
    61  9129 9f010f00           	sta+3 FT+1,x
    62  912d 60                 	rts
    63                          
    64                          ; the ProDOS error D0.B as a BASIC error (doesn't return; ON ERROR can trap it)
    65                          ferr:
    66  912e a20000             	ldx #0
    67                          @l:
    68  9131 bd5091             	lda fi_etab,x
    69  9134 29ff00             	and #$00ff
    70  9137 f011               	beq @io
    71  9139 c500               	cmp d0
    72  913b f004               	beq @f
    73  913d e8                 	inx
    74  913e e8                 	inx
    75  913f 80f0               	bra @l
    76                          @f:
    77  9141 bd5191             	lda fi_etab+1,x
    78  9144 29ff00             	and #$00ff
    79  9147 4c591e             	jmp error
    80                          @io:
    81  914a a924004c591e       	+ERROR E_IO			; $27, $52 and anything else
    82                          fi_etab:
    83  9150 4320462150234725...	!byte $43,E_BN,$46,E_FNF,$50,E_AO,$47,E_FE,$48,E_DK,$4c,E_IE,$40,E_NM,$4b,E_NM
    84  9160 42294929282a452a...	!byte $42,E_TF,$49,E_TF,$28,E_DU,$45,E_DU,$2b,E_PD,$4e,E_PD,$44,E_PN,$4d,E_FC
    85  9170 00                 	!byte 0
    86                          
    87                          ; Y = A + D3 (the file's byte in one of the D_F... arrays), A = that byte (Z set if 0)
    88                          fi_at:
    89  9171 18                 	clc
    90  9172 650c               	adc d3
    91  9174 a8                 	tay
    92  9175 b738               	lda [a6],y
    93  9177 29ff00             	and #$00ff
    94  917a 60                 	rts
    95                          
    96                          ; the byte at D_x+D3 (fi_at's Y) = A
    97                          fi_st:
    98  917b e220               	+A8
    99  917d 9738               	sta [a6],y
   100  917f c220               	+A16
   101  9181 60                 	rts
   102                          
   103                          ; A = the ref_num of file index D3 in the high byte, A in the low (+0 pcount, +1 ref_num)
   104                          fi_pref:
   105  9182 48                 	pha
   106  9183 a9e007             	lda #D_FREF
   107  9186 207191             	jsr fi_at
   108  9189 eb                 	xba
   109  918a 0301               	ora 1,s
   110  918c 7a                 	ply
   111  918d 60                 	rts
   112                          
   113                          ; a file number D0:D1 (from evalint) -> D3.L = its index (0-7); Bad file number if it isn't
   114                          ; 1-8. Keeps all but D3
   115                          fnum:
   116  918e a500               	lda d0
   117  9190 0502               	ora d0+2
   118  9192 0506               	ora d1+2
   119  9194 d00d               	bne fi_bn
   120  9196 a504               	lda d1
   121  9198 3a                 	dec
   122  9199 c90800             	cmp #8
   123  919c b005               	bcs fi_bn
   124  919e 850c               	sta d3
   125  91a0 640e               	stz d3+2
   126  91a2 60                 	rts
   127                          fi_bn:
   128  91a3 a920004c591e       	+ERROR E_BN
   129                          
   130                          ; [#]n at A5 -> D3 = the index of file n (not checked for being open)
   131                          fi_hashn:
   132  91a9 20ea0f             	jsr peek
   133  91ac c92300             	cmp #'#'
   134  91af d006               	bne @n
   135  91b1 e634d002e636       	+INC32 a5
   136                          @n:
   137  91b7 206982             	jsr evalint
   138  91ba 80d2               	bra fnum
   139                          
   140                          ; [#]n at A5 -> D3 = the index of file n, which must be open (else Bad file number), and
   141                          ; D2.L = its mode (1 INPUT, 2 OUTPUT)
   142                          fileno:
   143  91bc 20a991             	jsr fi_hashn
   144                          	; fall into fmode
   145                          
   146                          ; file index D3 -> D2.L = its mode (1 INPUT, 2 OUTPUT); Bad file number if it isn't open.
   147                          ; Keeps all but D2
   148                          fmode:
   149  91bf a9e007             	lda #D_FREF
   150  91c2 207191             	jsr fi_at
   151  91c5 f0dc               	beq fi_bn
   152  91c7 a9e807             	lda #D_FMODE
   153  91ca 207191             	jsr fi_at
   154  91cd 290300             	and #3
   155  91d0 8508               	sta d2
   156  91d2 640a               	stz d2+2
   157  91d4 60                 	rts
   158                          
   159                          ; the "#n," of PRINT # and WRITE # at A5: D_FOUT = n (a file open for output, else Bad file
   160                          ; number / Bad file mode). No # there: D_FOUT = 0 (the screen)
   161                          pfile:
   162  91d5 a0f807e220a90097...	+CLRDB D_FOUT
   163  91e0 20ea0f             	jsr peek
   164  91e3 c92300             	cmp #'#'
   165  91e6 d023               	bne @r
   166  91e8 20bc91             	jsr fileno
   167  91eb a508               	lda d2
   168  91ed c90200             	cmp #2
   169  91f0 d01a               	bne fi_bm
   170  91f2 a50c               	lda d3
   171  91f4 1a                 	inc
   172  91f5 a0f807e2209738c2...	+STDB D_FOUT
   173  91fe 20dd92             	jsr stmtend			; a comma, or nothing (PRINT #1: a new line)
   174  9201 f008               	beq @r
   175  9203 a92c00850020fb0f   	+EXPECT ','
   176                          @r:
   177  920b 60                 	rts
   178                          fi_bm:
   179  920c a922004c591e       	+ERROR E_BM
   180                          
   181                          ; the column the output is at (D_FOUT's file, or the screen's cursor) -> D0.L. Keeps the rest
   182                          outcol:
   183  9212 a0f807b73829ff00   	+LDDB D_FOUT
   184  921a f009               	beq @s
   185  921c 18                 	clc
   186  921d 69ef07             	adc #D_FCOL-1
   187  9220 a8                 	tay
   188  9221 b738               	lda [a6],y
   189  9223 8004               	bra @r
   190                          @s:
   191  9225 af14fc1b           	lda IO_CON_CURSORH
   192                          @r:
   193  9229 29ff00             	and #$00ff
   194  922c 8500               	sta d0
   195  922e 6402               	stz d0+2
   196  9230 60                 	rts
   197                          
   198                          ; is the word at X (code bank, upper case, zero terminated) next at A5 (after spaces), as a
   199                          ; whole word? If so A5 goes past it and Z is set, else Z is clear. For AS, OUTPUT and
   200                          ; APPEND, which aren't keywords. Keeps D1-D7/A0-A4
   201                          isword:
   202  9231 da                 	phx
   203  9232 20ea0f             	jsr peek
   204  9235 fa                 	plx
   205  9236 a00000             	ldy #0
   206                          @l:
   207  9239 bd0000             	lda+2 0,x
   208  923c 29ff00             	and #$00ff
   209  923f f00f               	beq @e
   210  9241 8540               	sta t0
   211  9243 b734               	lda [a5],y
   212  9245 29ff00             	and #$00ff
   213  9248 c540               	cmp t0
   214  924a d02b               	bne @no
   215  924c e8                 	inx
   216  924d c8                 	iny
   217  924e 80e9               	bra @l
   218                          @e:
   219  9250 b734               	lda [a5],y			; it mustn't go on as a longer name
   220  9252 29ff00             	and #$00ff
   221  9255 204f10             	jsr cr_islab
   222  9258 901d               	bcc @no
   223  925a c92400             	cmp #'$'
   224  925d f018               	beq @no
   225  925f c92500             	cmp #'%'
   226  9262 f013               	beq @no
   227  9264 c92600             	cmp #'&'
   228  9267 f00e               	beq @no
   229  9269 98                 	tya
   230  926a 18                 	clc
   231  926b 6534               	adc a5
   232  926d 8534               	sta a5
   233  926f 9002               	bcc +
   234  9271 e636               	inc a5+2
   235  9273 a90000             +	lda #0
   236  9276 60                 	rts
   237                          @no:
   238  9277 a90100             	lda #1
   239  927a 60                 	rts
   240                          
   241                          w_as:
   242  927b 415300             	!tx "AS",0
   243                          w_output:
   244  927e 4f555450555400     	!tx "OUTPUT",0
   245                          w_append:
   246  9285 415050454e4400     	!tx "APPEND",0
   247                          
   248                          ; a string expression at A5 -> a counted path (up to 64 characters, else Bad file name) at
   249                          ; A1 (65 bytes). Keeps A1
   250                          getpath:
   251  928c d426d424           	+PUSH32 a1
   252  9290 205882             	jsr evalstr
   253  9293 688524688526       	+POP32 a1
   254  9299 a08800b7388500c8...	+LDD32 D_VA+8, d0
   255  92a6 a502               	lda d0+2
   256  92a8 d02d               	bne @nm
   257  92aa a500               	lda d0
   258  92ac c94100             	cmp #65
   259  92af b026               	bcs @nm
   260  92b1 a08400b7388520c8...	+LDD32 D_VA+4, a0
   261  92be a600               	ldx d0
   262  92c0 a00000             	ldy #0
   263  92c3 e220               	+A8
   264  92c5 a500               	lda d0
   265  92c7 8724               	sta [a1]
   266  92c9 8a                 	txa
   267  92ca f008               	beq @r
   268                          @l:
   269  92cc b720               	lda [a0],y
   270  92ce c8                 	iny
   271  92cf 9724               	sta [a1],y
   272  92d1 ca                 	dex
   273  92d2 d0f8               	bne @l
   274                          @r:
   275  92d4 c220               	+A16
   276  92d6 60                 	rts
   277                          @nm:
   278  92d7 a928004c591e       	+ERROR E_NM
   279                          
   280                          ; at the end of a statement (nothing, : or ELSE)? Z set if so. D0 = A = the next character
   281                          stmtend:
   282  92dd 20ea0f             	jsr peek
   283  92e0 f008               	beq @r
   284  92e2 c93a00             	cmp #':'
   285  92e5 f003               	beq @r
   286  92e7 c9a200             	cmp #TK_ELSE
   287                          @r:
   288  92ea 60                 	rts
   289                          
   290                          ; MLI call A with a 2 parameter table: +1 the ref_num of file index D3, +2 a 3 byte value
   291                          ; D1 -> D1.L = that value after the call (GET_MARK, SET_MARK, GET_EOF, SET_EOF), D0.B = the
   292                          ; ProDOS error, Z set if none. Keeps all but D0-D1
   293                          fcall2:
   294  92eb 48                 	pha
   295  92ec a90200             	lda #2
   296  92ef 208291             	jsr fi_pref
   297  92f2 8f000f00           	sta+3 FT
   298  92f6 a504               	lda d1
   299  92f8 8f020f00           	sta+3 FT+2
   300  92fc a505               	lda d1+1
   301  92fe 8f030f00           	sta+3 FT+3
   302  9302 68                 	pla
   303  9303 20e590             	jsr mli
   304  9306 af020f00           	lda+3 FT+2
   305  930a 8504               	sta d1
   306  930c af040f00           	lda+3 FT+4
   307  9310 29ff00             	and #$00ff
   308  9313 8506               	sta d1+2
   309  9315 a500               	lda d0
   310  9317 60                 	rts
   311                          
   312                          ; CREATE the path at A1 (counted) with file type D1.B and storage type D2.B ($01 a file, $0D
   313                          ; a directory), access $C3, dated now -> D0.B = the ProDOS error, Z set if none. Keeps all
   314                          ; but D0
   315                          create:
   316  9318 a90700             	lda #7
   317  931b 8f000f00           	sta+3 FT
   318  931f a20100             	ldx #1
   319  9322 202191             	jsr put24
   320  9325 a504               	lda d1
   321  9327 eb                 	xba
   322  9328 2900ff             	and #$ff00
   323  932b 09c300             	ora #$c3
   324  932e 8f040f00           	sta+3 FT+4			; +4 access, +5 file_type
   325  9332 a90000             	lda #0
   326  9335 8f060f00           	sta+3 FT+6			; aux_type
   327  9339 8f0a0f00           	sta+3 FT+10
   328  933d 8f0b0f00           	sta+3 FT+11			; the dates
   329  9341 a508               	lda d2
   330  9343 29ff00             	and #$00ff
   331  9346 8f080f00           	sta+3 FT+8			; storage_type, +9 0
   332  934a a9c000             	lda #$c0
   333  934d 4ce590             	jmp mli
   334                          
   335                          ; close file index D3 (if it's open) -> D0.B = the ProDOS error, Z set if none. The number
   336                          ; is free afterwards even if the CLOSE failed. Keeps all but D0
   337                          closef:
   338  9350 6400               	stz d0
   339  9352 6402               	stz d0+2
   340  9354 a9e807             	lda #D_FMODE
   341  9357 207191             	jsr fi_at
   342  935a a90000             	lda #0
   343  935d 207b91             	jsr fi_st
   344  9360 a9e007             	lda #D_FREF
   345  9363 207191             	jsr fi_at
   346  9366 f016               	beq @r
   347  9368 48                 	pha
   348  9369 a90000             	lda #0
   349  936c 207b91             	jsr fi_st
   350  936f 68                 	pla
   351  9370 eb                 	xba
   352  9371 090100             	ora #1
   353  9374 8f000f00           	sta+3 FT
   354  9378 a9cc00             	lda #$cc
   355  937b 20e590             	jsr mli
   356                          @r:
   357  937e a500               	lda d0
   358  9380 60                 	rts
   359                          
   360                          ; close every file (RUN, NEW, CLEAR, END, LOMEM, editing the program); errors are ignored.
   361                          ; Keeps all registers
   362                          closeall:
   363  9381 d402d400           	+PUSH32 d0
   364  9385 d40ed40c           	+PUSH32 d3
   365  9389 a0f807e220a90097...	+CLRDB D_FOUT
   366  9394 a90700             	lda #7
   367  9397 850c               	sta d3
   368  9399 640e               	stz d3+2
   369                          @l:
   370  939b 205093             	jsr closef
   371  939e c60c               	dec d3
   372  93a0 10f9               	bpl @l
   373  93a2 68850c68850e       	+POP32 d3
   374  93a8 688500688502       	+POP32 d0
   375  93ae 60                 	rts
   376                          
   377                          ; write D2.L bytes at A0 to file index D3 (open for output), counting its column (a CR
   378                          ; makes it 0; it stops at 255). ProDOS errors are BASIC errors. Keeps all but D0
   379                          fwrite:
   380  93af d40ad408           	+PUSH32 d2
   381  93b3 d412d410           	+PUSH32 d4
   382  93b7 d422d420           	+PUSH32 a0
   383                          @l:
   384  93bb a508               	lda d2
   385  93bd 050a               	ora d2+2
   386  93bf f07c               	beq @x
   387  93c1 a50a               	lda d2+2			; at most 32K at a time
   388  93c3 d007               	bne @big
   389  93c5 a508               	lda d2
   390  93c7 c90180             	cmp #$8001
   391  93ca 9003               	bcc @c
   392                          @big:
   393  93cc a90080             	lda #$8000
   394                          @c:
   395  93cf 8510               	sta d4
   396  93d1 8f050f00           	sta+3 FT+5
   397  93d5 a90400             	lda #4
   398  93d8 208291             	jsr fi_pref
   399  93db 8f000f00           	sta+3 FT
   400  93df a520               	lda a0
   401  93e1 8f020f00           	sta+3 FT+2
   402  93e5 a521               	lda a0+1
   403  93e7 8f030f00           	sta+3 FT+3
   404  93eb a9cb00             	lda #$cb
   405  93ee 20e590             	jsr mli
   406  93f1 f003               	beq @ok
   407  93f3 4c2e91             	jmp ferr
   408                          @ok:
   409  93f6 a9f007             	lda #D_FCOL			; the column
   410  93f9 207191             	jsr fi_at
   411  93fc 5a                 	phy
   412  93fd 8540               	sta t0
   413  93ff a00000             	ldy #0
   414                          @cl:
   415  9402 b720               	lda [a0],y
   416  9404 29ff00             	and #$00ff
   417  9407 c90d00             	cmp #13
   418  940a d004               	bne @cn
   419  940c 6440               	stz t0
   420  940e 8009               	bra @ce
   421                          @cn:
   422  9410 a540               	lda t0
   423  9412 c9ff00             	cmp #$ff
   424  9415 f002               	beq @ce
   425  9417 e640               	inc t0
   426                          @ce:
   427  9419 c8                 	iny
   428  941a c410               	cpy d4
   429  941c d0e4               	bne @cl
   430  941e 7a                 	ply
   431  941f a540               	lda t0
   432  9421 207b91             	jsr fi_st
   433  9424 18                 	clc
   434  9425 a520               	lda a0
   435  9427 6510               	adc d4
   436  9429 8520               	sta a0
   437  942b 9002               	bcc +
   438  942d e622               	inc a0+2
   439  942f 38                 +	sec
   440  9430 a508               	lda d2
   441  9432 e510               	sbc d4
   442  9434 8508               	sta d2
   443  9436 b083               	bcs @l
   444  9438 c60a               	dec d2+2
   445  943a 827eff             	brl @l
   446                          @x:
   447  943d 688520688522       	+POP32 a0
   448  9443 688510688512       	+POP32 d4
   449  9449 68850868850a       	+POP32 d2
   450  944f 60                 	rts
   451                          
   452                          ; go back D0.L bytes in file index D3 (INPUT # read further than it used), and forget the
   453                          ; CR at the end of the last line (D_FMODE bit 7) -> D0.B = the ProDOS error, Z set if none.
   454                          ; Keeps all but D0-D1
   455                          fback:
   456  9450 d402d400           	+PUSH32 d0
   457  9454 a9cf00             	lda #$cf			; GET_MARK
   458  9457 20eb92             	jsr fcall2
   459  945a d018               	bne @r
   460  945c 38                 	sec
   461  945d a504               	lda d1
   462  945f e301               	sbc 1,s
   463  9461 8504               	sta d1
   464  9463 a506               	lda d1+2
   465  9465 e303               	sbc 3,s
   466  9467 8506               	sta d1+2
   467  9469 a9ce00             	lda #$ce			; SET_MARK
   468  946c 20eb92             	jsr fcall2
   469  946f d003               	bne @r
   470  9471 207994             	jsr fi_nocr
   471                          @r:
   472  9474 68                 	pla
   473  9475 68                 	pla
   474  9476 a500               	lda d0
   475  9478 60                 	rts
   476                          
   477                          ; clear D_FMODE bit 7 of file index D3
   478                          fi_nocr:
   479  9479 a9e807             	lda #D_FMODE
   480  947c 207191             	jsr fi_at
   481  947f 297f00             	and #$7f
   482  9482 4c7b91             	jmp fi_st
   483                          
   484                          ; read the next line of file index D3 (open for INPUT: NEWLINE stops a READ at a CR) into a
   485                          ; temporary string -> A0 = the text (a zero after it), D1.L = its length, D2.L = how many
   486                          ; bytes ended it (1: a CR or a LF; 0: the end of the file). Carry set (D1 = 0) if the file
   487                          ; was already at its end. A LF right after a CR is skipped (D_FMODE bit 7 says the last line
   488                          ; ended with a CR); if a READ went past a LF, the mark goes back to just after it. Lines
   489                          ; can be up to 65535 characters (else String too long). Keeps D3-D7/A1-A4
   490                          ;   D4 the bytes in the buffer, D5 its size, D6 the bytes read, D7 the request, A4 the buffer
   491                          frdline:
   492  9485 d412d410           	+PUSH32 d4
   493  9489 d416d414           	+PUSH32 d5
   494  948d d41ad418           	+PUSH32 d6
   495  9491 d41ed41c           	+PUSH32 d7
   496  9495 d426d424           	+PUSH32 a1
   497  9499 d432d430           	+PUSH32 a4
   498  949d a90001             	lda #256
   499  94a0 8514               	sta d5
   500  94a2 6416               	stz d5+2
   501  94a4 1a                 	inc
   502  94a5 8500               	sta d0
   503  94a7 6402               	stz d0+2
   504  94a9 20b57d             	jsr talloc
   505  94ac a5208530a5228532   	+MOV32 a0, a4
   506  94b4 6410               	stz d4
   507  94b6 6412               	stz d4+2
   508  94b8 641a               	stz d6+2
   509  94ba 641e               	stz d7+2
   510                          @rd:
   511  94bc a90400             	lda #4
   512  94bf 208291             	jsr fi_pref
   513  94c2 8f000f00           	sta+3 FT
   514  94c6 18                 	clc
   515  94c7 a530               	lda a4
   516  94c9 6510               	adc d4
   517  94cb 8f020f00           	sta+3 FT+2
   518  94cf a532               	lda a4+2
   519  94d1 690000             	adc #0
   520  94d4 e220               	+A8
   521  94d6 8f040f00           	sta+3 FT+4
   522  94da c220               	+A16
   523  94dc 38                 	sec
   524  94dd a514               	lda d5
   525  94df e510               	sbc d4
   526  94e1 851c               	sta d7				; the request
   527  94e3 8f050f00           	sta+3 FT+5
   528  94e7 a9ca00             	lda #$ca
   529  94ea 20e590             	jsr mli
   530  94ed f01c               	beq @got
   531  94ef c94c00             	cmp #$4c
   532  94f2 f003               	beq @eof
   533  94f4 4c2e91             	jmp ferr
   534                          @eof:
   535  94f7 6408               	stz d2				; the end of the file
   536  94f9 640a               	stz d2+2
   537  94fb a510               	lda d4
   538  94fd f003               	beq +
   539  94ff 820c01             	brl @fin
   540  9502 6404               +	stz d1				; nothing at all
   541  9504 6406               	stz d1+2
   542  9506 203296             	jsr fi_pop
   543  9509 38                 	sec
   544  950a 60                 	rts
   545                          @got:
   546  950b af070f00           	lda+3 FT+7
   547  950f 8518               	sta d6				; the bytes read
   548  9511 a9e807             	lda #D_FMODE
   549  9514 207191             	jsr fi_at
   550  9517 898000             	bit #$80
   551  951a f037               	beq @nsk
   552  951c 207994             	jsr fi_nocr
   553  951f a730               	lda [a4]
   554  9521 29ff00             	and #$00ff
   555  9524 c90a00             	cmp #10				; the LF of a CR LF: drop it
   556  9527 d02a               	bne @nsk
   557  9529 c618               	dec d6
   558  952b c61c               	dec d7
   559  952d a5308524a5328526   	+MOV32 a4, a1
   560  9535 a5308520a5328522   	+MOV32 a4, a0
   561  953d e620d002e622       	+INC32 a0
   562  9543 a518               	lda d6
   563  9545 8500               	sta d0
   564  9547 6402               	stz d0+2
   565  9549 20f57d             	jsr copyb
   566  954c a518               	lda d6
   567  954e d003               	bne @nsk
   568  9550 8269ff             	brl @rd
   569                          @nsk:
   570  9553 18                 	clc				; a LF in what was read?
   571  9554 a530               	lda a4
   572  9556 6510               	adc d4
   573  9558 8520               	sta a0
   574  955a a532               	lda a4+2
   575  955c 690000             	adc #0
   576  955f 8522               	sta a0+2
   577  9561 a00000             	ldy #0
   578                          @lf:
   579  9564 c418               	cpy d6
   580  9566 b029               	bcs @nolf
   581  9568 b720               	lda [a0],y
   582  956a 29ff00             	and #$00ff
   583  956d c90a00             	cmp #10
   584  9570 f003               	beq @islf
   585  9572 c8                 	iny
   586  9573 80ef               	bra @lf
   587                          @islf:
   588  9575 98                 	tya				; the line ends there
   589  9576 18                 	clc
   590  9577 6510               	adc d4
   591  9579 8510               	sta d4
   592  957b 8440               	sty t0
   593  957d a518               	lda d6
   594  957f 38                 	sec
   595  9580 e540               	sbc t0
   596  9582 3a                 	dec				; the bytes read after the LF: go back
   597  9583 f02f               	beq @one
   598  9585 8500               	sta d0
   599  9587 6402               	stz d0+2
   600  9589 205094             	jsr fback
   601  958c f026               	beq @one
   602  958e 4c2e91             	jmp ferr
   603                          @nolf:
   604  9591 a518               	lda d6
   605  9593 f075               	beq @short
   606  9595 a418               	ldy d6
   607  9597 88                 	dey
   608  9598 b720               	lda [a0],y
   609  959a 29ff00             	and #$00ff
   610  959d c90d00             	cmp #13
   611  95a0 d01b               	bne @nocr
   612  95a2 98                 	tya				; a CR (the NEWLINE stop)
   613  95a3 18                 	clc
   614  95a4 6510               	adc d4
   615  95a6 8510               	sta d4
   616  95a8 a9e807             	lda #D_FMODE
   617  95ab 207191             	jsr fi_at
   618  95ae 098000             	ora #$80
   619  95b1 207b91             	jsr fi_st
   620                          @one:
   621  95b4 a90100             	lda #1
   622  95b7 8508               	sta d2
   623  95b9 640a               	stz d2+2
   624  95bb 8051               	bra @fin
   625                          @nocr:
   626  95bd a510               	lda d4
   627  95bf 18                 	clc
   628  95c0 6518               	adc d6
   629  95c2 8510               	sta d4
   630  95c4 a518               	lda d6
   631  95c6 c51c               	cmp d7
   632  95c8 9040               	bcc @short			; less than asked for: the end of the file
   633  95ca a514               	lda d5				; the buffer is full: twice the size
   634  95cc c9ffff             	cmp #$ffff
   635  95cf b05b               	bcs @ls
   636  95d1 0a                 	asl
   637  95d2 9003               	bcc +
   638  95d4 a9ffff             	lda #$ffff
   639  95d7 8514               +	sta d5
   640  95d9 8500               	sta d0
   641  95db 6402               	stz d0+2
   642  95dd e600d002e602       	+INC32 d0
   643  95e3 20b57d             	jsr talloc
   644  95e6 a5208524a5228526   	+MOV32 a0, a1
   645  95ee a5308520a5328522   	+MOV32 a4, a0
   646  95f6 a5248530a5268532   	+MOV32 a1, a4
   647  95fe a510               	lda d4
   648  9600 8500               	sta d0
   649  9602 6402               	stz d0+2
   650  9604 20f57d             	jsr copyb
   651  9607 82b2fe             	brl @rd
   652                          @short:
   653  960a 6408               	stz d2
   654  960c 640a               	stz d2+2
   655                          @fin:
   656  960e a410               	ldy d4
   657  9610 a90000             	lda #0
   658  9613 e220               	+A8
   659  9615 9730               	sta [a4],y
   660  9617 c220               	+A16
   661  9619 a5308520a5328522   	+MOV32 a4, a0
   662  9621 a510               	lda d4
   663  9623 8504               	sta d1
   664  9625 6406               	stz d1+2
   665  9627 203296             	jsr fi_pop
   666  962a 18                 	clc
   667  962b 60                 	rts
   668                          @ls:
   669  962c a90c004c591e       	+ERROR E_LS
   670                          
   671                          ; frdline's end: pull what it kept (the return address is under them)
   672                          fi_pop:
   673  9632 fa                 	plx				; (this routine's return address)
   674  9633 688530688532       	+POP32 a4
   675  9639 688524688526       	+POP32 a1
   676  963f 68851c68851e       	+POP32 d7
   677  9645 68851868851a       	+POP32 d6
   678  964b 688514688516       	+POP32 d5
   679  9651 688510688512       	+POP32 d4
   680  9657 da                 	phx
   681  9658 60                 	rts
   682                          
   683                          ; S -> A1 (bank 0): the space a statement just took on the stack (tsc, sbc, tcs)
   684                          fi_sa1:
   685  9659 3b                 	tsc
   686  965a 1a                 	inc
   687  965b 1a                 	inc
   688  965c 1a                 	inc				; (above this call's return address)
   689  965d 8524               	sta a1
   690  965f 6426               	stz a1+2
   691  9661 60                 	rts
   692                          
   693                          fi_sn:
   694  9662 a900004c591e       	+ERROR E_SN
   695                          fi_ao:
   696  9668 a923004c591e       	+ERROR E_AO
   697                          
   698                          ; OPEN path$ FOR INPUT|OUTPUT|APPEND AS [#]n
   699                          ;   INPUT: the file must be there. OUTPUT: made if it isn't (TXT), emptied if it is.
   700                          ;   APPEND: made if it isn't, written at its end
   701                          st_open:
   702  966e 3b                 	tsc				; 66 bytes: the path
   703  966f 38                 	sec
   704  9670 e94200             	sbc #66
   705  9673 1b                 	tcs
   706  9674 205996             	jsr fi_sa1
   707  9677 208c92             	jsr getpath
   708  967a a98100850020fb0f   	+EXPECT TK_FOR
   709  9682 a90100             	lda #1				; the mode: 1 INPUT, 2 OUTPUT, 3 APPEND
   710  9685 8510               	sta d4
   711  9687 6412               	stz d4+2
   712  9689 20ea0f             	jsr peek
   713  968c c98400             	cmp #TK_INPUT
   714  968f d008               	bne @o
   715  9691 e634d002e636       	+INC32 a5
   716  9697 8014               	bra @as
   717                          @o:
   718  9699 e610               	inc d4
   719  969b a27e92             	ldx #w_output
   720  969e 203192             	jsr isword
   721  96a1 f00a               	beq @as
   722  96a3 e610               	inc d4
   723  96a5 a28592             	ldx #w_append
   724  96a8 203192             	jsr isword
   725  96ab d0b5               	bne fi_sn
   726                          @as:
   727  96ad a27b92             	ldx #w_as
   728  96b0 203192             	jsr isword
   729  96b3 d0ad               	bne fi_sn
   730  96b5 d410               	pei (d4)
   731  96b7 20a991             	jsr fi_hashn
   732  96ba 68                 	pla
   733  96bb 8510               	sta d4
   734  96bd a9e007             	lda #D_FREF
   735  96c0 207191             	jsr fi_at
   736  96c3 d0a3               	bne fi_ao
   737  96c5 205996             	jsr fi_sa1
   738  96c8 a510               	lda d4
   739  96ca c90100             	cmp #1
   740  96cd f017               	beq @open
   741  96cf a90400             	lda #$04			; OUTPUT, APPEND: make it if it isn't there (TXT)
   742  96d2 8504               	sta d1
   743  96d4 a90100             	lda #$01
   744  96d7 8508               	sta d2
   745  96d9 201893             	jsr create
   746  96dc f008               	beq @open
   747  96de c94700             	cmp #$47			; (it's there already)
   748  96e1 f003               	beq @open
   749  96e3 4c2e91             	jmp ferr
   750                          @open:
   751  96e6 a90300             	lda #3
   752  96e9 8f000f00           	sta+3 FT
   753  96ed a20100             	ldx #1
   754  96f0 202191             	jsr put24			; +1 the path
   755  96f3 a90000             	lda #0
   756  96f6 8f030f00           	sta+3 FT+3
   757  96fa a50c               	lda d3				; +4 the I/O buffer
   758  96fc 0a                 	asl
   759  96fd 0a                 	asl
   760  96fe 698017             	adc #(MLI_FBUFS >> 8) & $ffff
   761  9701 8f050f00           	sta+3 FT+5
   762  9705 a9c800             	lda #$c8
   763  9708 20e590             	jsr mli
   764  970b f003               	beq +
   765  970d 4c2e91             	jmp ferr
   766  9710 af070f00           +	lda+3 FT+7			; +7 the ref_num
   767  9714 29ff00             	and #$00ff
   768  9717 8514               	sta d5
   769  9719 a9e007             	lda #D_FREF
   770  971c 207191             	jsr fi_at
   771  971f a514               	lda d5
   772  9721 207b91             	jsr fi_st
   773  9724 a9f007             	lda #D_FCOL
   774  9727 207191             	jsr fi_at
   775  972a a90000             	lda #0
   776  972d 207b91             	jsr fi_st
   777  9730 a9e807             	lda #D_FMODE
   778  9733 207191             	jsr fi_at
   779  9736 a510               	lda d4
   780  9738 c90100             	cmp #1
   781  973b f026               	beq @in
   782  973d a90200             	lda #2
   783  9740 207b91             	jsr fi_st
   784  9743 6404               	stz d1
   785  9745 6406               	stz d1+2
   786  9747 a9d000             	lda #$d0			; OUTPUT: SET_EOF 0
   787  974a a610               	ldx d4
   788  974c e00200             	cpx #2
   789  974f f00b               	beq @set
   790  9751 a9d100             	lda #$d1			; APPEND: GET_EOF, then SET_MARK there
   791  9754 20eb92             	jsr fcall2
   792  9757 d02d               	bne @cerr
   793  9759 a9ce00             	lda #$ce
   794                          @set:
   795  975c 20eb92             	jsr fcall2
   796  975f d025               	bne @cerr
   797  9761 801c               	bra @done
   798                          @in:
   799  9763 207b91             	jsr fi_st			; INPUT: NEWLINE on, at a CR
   800  9766 a90300             	lda #3
   801  9769 208291             	jsr fi_pref
   802  976c 8f000f00           	sta+3 FT
   803  9770 a9ff0d             	lda #$0dff
   804  9773 8f020f00           	sta+3 FT+2
   805  9777 a9c900             	lda #$c9
   806  977a 20e590             	jsr mli
   807  977d d007               	bne @cerr
   808                          @done:
   809  977f 3b                 	tsc
   810  9780 18                 	clc
   811  9781 694200             	adc #66
   812  9784 1b                 	tcs
   813  9785 60                 	rts
   814                          @cerr:
   815  9786 d400               	pei (d0)			; close it again
   816  9788 205093             	jsr closef
   817  978b 68                 	pla
   818  978c 8500               	sta d0
   819  978e 4c2e91             	jmp ferr
   820                          
   821                          ; CLOSE [[#]n [, [#]n ...]]: no numbers, every file. Closing a number that isn't open is
   822                          ; nothing
   823                          st_close:
   824  9791 20dd92             	jsr stmtend
   825  9794 f01b               	beq @all
   826                          @l:
   827  9796 20a991             	jsr fi_hashn
   828  9799 205093             	jsr closef
   829  979c f003               	beq +
   830  979e 4c2e91             	jmp ferr
   831  97a1 20ea0f             +	jsr peek
   832  97a4 c92c00             	cmp #','
   833  97a7 d029               	bne @r
   834  97a9 e634d002e636       	+INC32 a5
   835  97af 80e5               	bra @l
   836                          @all:
   837  97b1 6410               	stz d4				; the first error
   838  97b3 a90700             	lda #7
   839  97b6 850c               	sta d3
   840  97b8 640e               	stz d3+2
   841                          @a:
   842  97ba 205093             	jsr closef
   843  97bd f006               	beq @an
   844  97bf a610               	ldx d4
   845  97c1 d002               	bne @an
   846  97c3 8510               	sta d4
   847                          @an:
   848  97c5 c60c               	dec d3
   849  97c7 10f1               	bpl @a
   850  97c9 a510               	lda d4
   851  97cb f005               	beq @r
   852  97cd 8500               	sta d0
   853  97cf 4c2e91             	jmp ferr
   854                          @r:
   855  97d2 60                 	rts
   856                          
   857                          ; WRITE [#n,] items: strings in quotes, numbers without spaces, commas between them, then
   858                          ; a CR (to file n, or the screen)
   859                          st_write:
   860  97d3 20d591             	jsr pfile
   861                          @l:
   862  97d6 20dd92             	jsr stmtend
   863  97d9 f059               	beq @end
   864  97db 205831             	jsr evalp
   865  97de a08000b738         	+LDD D_VA
   866  97e3 c90300             	cmp #T_STR
   867  97e6 d02b               	bne @num
   868  97e8 a92200             	lda #'"'
   869  97eb 20380e             	jsr cr_putca
   870  97ee a08400b7388520c8...	+LDD32 D_VA+4, a0
   871  97fb a08800b7388504c8...	+LDD32 D_VA+8, d1
   872  9808 20c70e             	jsr putn
   873  980b a92200             	lda #'"'
   874  980e 20380e             	jsr cr_putca
   875  9811 8006               	bra @sep
   876                          @num:
   877  9813 204b7a             	jsr numtext
   878  9816 207c0e             	jsr puts
   879                          @sep:
   880  9819 20ea0f             	jsr peek
   881  981c c92c00             	cmp #','
   882  981f f005               	beq @c
   883  9821 c93b00             	cmp #';'
   884  9824 d00e               	bne @end
   885                          @c:
   886  9826 e634d002e636       	+INC32 a5
   887  982c a92c00             	lda #','
   888  982f 20380e             	jsr cr_putca
   889  9832 80a2               	bra @l
   890                          @end:
   891  9834 20300e             	jsr crlf
   892  9837 a0f807e220a90097...	+CLRDB D_FOUT
   893  9842 60                 	rts
   894                          
   895                          ; [#]n of INPUT #/LINE INPUT # -> D3: a file open for INPUT (else Bad file mode), then the
   896                          ; comma
   897                          fi_infile:
   898  9843 20bc91             	jsr fileno
   899  9846 a508               	lda d2
   900  9848 c90100             	cmp #1
   901  984b f003               	beq +
   902  984d 4c0c92             	jmp fi_bm
   903  9850 a92c00850020fb0f   +	+EXPECT ','
   904  9858 60                 	rts
   905                          
   906                          fi_ie:
   907  9859 a927004c591e       	+ERROR E_IE
   908                          
   909                          ; INPUT #n, var [, var ...]: fields as INPUT reads them (a quoted string, or text up to a
   910                          ; comma), from as many lines as it takes: a field that ends a line without a comma after
   911                          ; it makes the next one start on a new line, and empty lines are skipped there. An empty
   912                          ; field is "" or 0; one that isn't a number for a numeric variable is a Type mismatch.
   913                          ; What's left of the last line is read by the next INPUT # (the file goes back to it)
   914                          ;   on the stack: 1,s where it is in the line (0: no line yet), 5,s the line's end,
   915                          ;   9,s the bytes that ended it, 13,s the index
   916                          st_finput:
   917  985f 204398             	jsr fi_infile
   918  9862 d40e               	pei (d3+2)
   919  9864 d40c               	pei (d3)
   920  9866 a20600             	ldx #6
   921  9869 f40000             -	pea 0
   922  986c ca                 	dex
   923  986d d0fa               	bne -
   924                          @var:
   925  986f 207a3b             	jsr target			; -> A1, D7
   926  9872 a301               	lda 1,s
   927  9874 0303               	ora 3,s
   928  9876 f01d               	beq @rl
   929  9878 204999             	jsr fi_posa0
   930  987b 20ea10             	jsr peeka0
   931  987e d04b               	bne @fld
   932  9880 204999             	jsr fi_posa0			; the end of the line: after a comma, an empty field
   933  9883 a520d002c622c620   	+DEC32 a0
   934  988b a72029ff00         	+GETC a0
   935  9890 c92c00             	cmp #','
   936  9893 f036               	beq @fld
   937                          @rl:
   938  9895 a30d               	lda 13,s
   939  9897 850c               	sta d3
   940  9899 a30f               	lda 15,s
   941  989b 850e               	sta d3+2
   942  989d 208594             	jsr frdline			; (keeps A1, D7)
   943  98a0 b0b7               	bcs fi_ie
   944  98a2 a520               	lda a0
   945  98a4 8301               	sta 1,s
   946  98a6 a522               	lda a0+2
   947  98a8 8303               	sta 3,s
   948  98aa 18a52065048520a5...	+ADD32 d1, a0
   949  98b7 a520               	lda a0
   950  98b9 8305               	sta 5,s
   951  98bb a522               	lda a0+2
   952  98bd 8307               	sta 7,s
   953  98bf a508               	lda d2
   954  98c1 8309               	sta 9,s
   955  98c3 204999             	jsr fi_posa0
   956  98c6 20ea10             	jsr peeka0
   957  98c9 f0ca               	beq @rl				; an empty line
   958                          @fld:
   959  98cb 204999             	jsr fi_posa0
   960  98ce 202b33             	jsr field			; -> A0, D1, A3 after it
   961  98d1 a52c               	lda a3
   962  98d3 8301               	sta 1,s
   963  98d5 a52e               	lda a3+2
   964  98d7 8303               	sta 3,s
   965  98d9 a51c               	lda d7
   966  98db c90400             	cmp #K_STR
   967  98de f00f               	beq @val
   968  98e0 a504               	lda d1
   969  98e2 0506               	ora d1+2
   970  98e4 d009               	bne @val
   971  98e6 6400               	stz d0				; an empty field: 0
   972  98e8 6402               	stz d0+2
   973  98ea 200083             	jsr setint
   974  98ed 8005               	bra @set
   975                          @val:
   976  98ef 20d632             	jsr io_val
   977  98f2 d04f               	bne @tm
   978                          @set:
   979  98f4 20153d             	jsr assign
   980  98f7 20ea0f             	jsr peek
   981  98fa c92c00             	cmp #','
   982  98fd d009               	bne @done
   983  98ff e634d002e636       	+INC32 a5
   984  9905 8267ff             	brl @var
   985                          @done:
   986  9908 a301               	lda 1,s				; anything left on the line? the file goes back to it
   987  990a 0303               	ora 3,s
   988  990c f02e               	beq @x
   989  990e 204999             	jsr fi_posa0
   990  9911 20ea10             	jsr peeka0
   991  9914 f026               	beq @x
   992  9916 38                 	sec
   993  9917 a305               	lda 5,s
   994  9919 e301               	sbc 1,s
   995  991b 8500               	sta d0
   996  991d a307               	lda 7,s
   997  991f e303               	sbc 3,s
   998  9921 8502               	sta d0+2
   999  9923 18                 	clc
  1000  9924 a500               	lda d0
  1001  9926 6309               	adc 9,s
  1002  9928 8500               	sta d0
  1003  992a 9002               	bcc +
  1004  992c e602               	inc d0+2
  1005  992e a30d               +	lda 13,s
  1006  9930 850c               	sta d3
  1007  9932 640e               	stz d3+2
  1008  9934 205094             	jsr fback
  1009  9937 f003               	beq @x
  1010  9939 4c2e91             	jmp ferr
  1011                          @x:
  1012  993c 3b                 	tsc
  1013  993d 18                 	clc
  1014  993e 691000             	adc #16
  1015  9941 1b                 	tcs
  1016  9942 60                 	rts
  1017                          @tm:
  1018  9943 a903004c591e       	+ERROR E_TM
  1019                          
  1020                          ; A0 = st_finput's position in the line (3,s after this call's return address)
  1021                          fi_posa0:
  1022  9949 a303               	lda 3,s
  1023  994b 8520               	sta a0
  1024  994d a305               	lda 5,s
  1025  994f 8522               	sta a0+2
  1026  9951 60                 	rts
  1027                          
  1028                          ; LINE INPUT #n, var$: the next line, as it is
  1029                          st_flinput:
  1030  9952 204398             	jsr fi_infile
  1031  9955 d40c               	pei (d3)
  1032  9957 207a3b             	jsr target
  1033  995a 68                 	pla
  1034  995b 850c               	sta d3
  1035  995d 640e               	stz d3+2
  1036  995f a51c               	lda d7
  1037  9961 c90400             	cmp #K_STR
  1038  9964 d00e               	bne @tm
  1039  9966 208594             	jsr frdline			; (keeps A1, D7)
  1040  9969 9003               	bcc +
  1041  996b 4c5998             	jmp fi_ie
  1042                          +
  1043  996e 200633             	jsr io_vstr
  1044  9971 4c153d             	jmp assign
  1045                          @tm:
  1046  9974 a903004c591e       	+ERROR E_TM
  1047                          
  1048                          ; ( [#]n ) -> D3 = the index of open file n, D2 = its mode
  1049                          fparen:
  1050  997a a92800850020fb0f   	+EXPECT '('
  1051  9982 20bc91             	jsr fileno
  1052  9985 a92900850020fb0f   	+EXPECT ')'
  1053  998d 60                 	rts
  1054                          
  1055                          fi_ferr:
  1056  998e 4c2e91             	jmp ferr
  1057                          
  1058                          ; EOF(n): -1 if file n is at its end (nothing more to read), else 0
  1059                          fn_eof:
  1060  9991 207a99             	jsr fparen
  1061  9994 a9d100             	lda #$d1			; GET_EOF
  1062  9997 20eb92             	jsr fcall2
  1063  999a d0f2               	bne fi_ferr
  1064  999c a5048510a5068512   	+MOV32 d1, d4
  1065  99a4 a9cf00             	lda #$cf			; GET_MARK
  1066  99a7 20eb92             	jsr fcall2
  1067  99aa d0e2               	bne fi_ferr
  1068  99ac a506c512d004a504...	+CMP32 d4, d1
  1069  99b6 b075               	bcs @yes
  1070  99b8 a9e807             	lda #D_FMODE			; one byte left after a line that ended with a CR: the
  1071  99bb 207191             	jsr fi_at			; end, if it's the LF of a CR LF
  1072  99be 298000             	and #$80
  1073  99c1 f065               	beq @no
  1074  99c3 a5048514a5068516   	+MOV32 d1, d5
  1075  99cb e604d002e606       	+INC32 d1
  1076  99d1 a506c512d004a504...	+CMP32 d4, d1
  1077  99db d04b               	bne @no
  1078  99dd a90400             	lda #4				; READ it (into FBYTE)
  1079  99e0 208291             	jsr fi_pref
  1080  99e3 8f000f00           	sta+3 FT
  1081  99e7 a9e00f             	lda #FBYTE & $ffff
  1082  99ea 8f020f00           	sta+3 FT+2
  1083  99ee a90000             	lda #FBYTE >> 16
  1084  99f1 8f040f00           	sta+3 FT+4
  1085  99f5 a90100             	lda #1
  1086  99f8 8f050f00           	sta+3 FT+5
  1087  99fc a9ca00             	lda #$ca
  1088  99ff 20e590             	jsr mli
  1089  9a02 d08a               	bne fi_ferr
  1090  9a04 afe00f00           	lda+3 FBYTE
  1091  9a08 29ff00             	and #$00ff
  1092  9a0b c90a00             	cmp #10
  1093  9a0e d005               	bne @back
  1094  9a10 207994             	jsr fi_nocr
  1095  9a13 8018               	bra @yes
  1096                          @back:
  1097  9a15 a5148504a5168506   	+MOV32 d5, d1			; not a LF: back to it
  1098  9a1d a9ce00             	lda #$ce
  1099  9a20 20eb92             	jsr fcall2
  1100  9a23 f003               	beq +
  1101  9a25 4c2e91             	jmp ferr
  1102                          +
  1103                          @no:
  1104  9a28 a90000             	lda #0
  1105  9a2b 8003               	bra @set
  1106                          @yes:
  1107  9a2d a9ffff             	lda #$ffff
  1108                          @set:
  1109  9a30 8500               	sta d0
  1110  9a32 8502               	sta d0+2
  1111  9a34 8504               	sta d1
  1112  9a36 8506               	sta d1+2
  1113  9a38 4c0083             	jmp setint
  1114                          
  1115                          ; LOF(n): the length of file n in bytes
  1116                          fn_lof:
  1117  9a3b 207a99             	jsr fparen
  1118  9a3e a9d100             	lda #$d1			; GET_EOF
  1119  9a41 20eb92             	jsr fcall2
  1120  9a44 f003               	beq +
  1121  9a46 4c2e91             	jmp ferr
  1122  9a49 6400               +	stz d0
  1123  9a4b 6402               	stz d0+2
  1124  9a4d 4c0083             	jmp setint
  1125                          
  1126                          ; MLI call D4 with a path from A5 and a 1 parameter table: +1 the path (KILL, PREFIX)
  1127                          pathop:
  1128  9a50 3b                 	tsc				; 66 bytes: the path
  1129  9a51 38                 	sec
  1130  9a52 e94200             	sbc #66
  1131  9a55 1b                 	tcs
  1132  9a56 205996             	jsr fi_sa1
  1133  9a59 d410               	pei (d4)
  1134  9a5b 208c92             	jsr getpath
  1135  9a5e 68                 	pla
  1136  9a5f 8510               	sta d4
  1137  9a61 20b89a             	jsr fi_call1x
  1138                          	; fall into fi_drop
  1139                          
  1140                          ; a statement's end: drop the 66 bytes it took on the stack (reached with a branch)
  1141                          fi_drop:
  1142  9a64 3b                 	tsc
  1143  9a65 18                 	clc
  1144  9a66 694200             	adc #66
  1145  9a69 1b                 	tcs
  1146  9a6a 60                 	rts
  1147                          
  1148                          ; KILL path$: delete a file (or an empty directory)
  1149                          st_kill:
  1150  9a6b a9c100             	lda #$c1			; DESTROY
  1151  9a6e 8510               	sta d4
  1152  9a70 80de               	bra pathop
  1153                          
  1154                          ; PREFIX [path$]: set the prefix (a full path, or partial: from the prefix). Alone: print it
  1155                          st_prefix:
  1156  9a72 20dd92             	jsr stmtend
  1157  9a75 f007               	beq @show
  1158  9a77 a9c600             	lda #$c6			; SET_PREFIX
  1159  9a7a 8510               	sta d4
  1160  9a7c 80d2               	bra pathop
  1161                          @show:
  1162  9a7e 3b                 	tsc				; 66 bytes: the prefix
  1163  9a7f 38                 	sec
  1164  9a80 e94200             	sbc #66
  1165  9a83 1b                 	tcs
  1166  9a84 205996             	jsr fi_sa1
  1167  9a87 a90000             	lda #0
  1168  9a8a e220               	+A8
  1169  9a8c 8724               	sta [a1]
  1170  9a8e c220               	+A16
  1171  9a90 a9c700             	lda #$c7			; GET_PREFIX
  1172  9a93 8510               	sta d4
  1173  9a95 20b89a             	jsr fi_call1x
  1174  9a98 a724               	lda [a1]
  1175  9a9a 29ff00             	and #$00ff
  1176  9a9d 8504               	sta d1
  1177  9a9f 6406               	stz d1+2
  1178  9aa1 a5248520a5268522   	+MOV32 a1, a0
  1179  9aa9 e620d002e622       	+INC32 a0
  1180  9aaf 20c70e             	jsr putn
  1181  9ab2 20300e             	jsr crlf
  1182  9ab5 4c649a             	jmp fi_drop
  1183                          
  1184                          ; the 1 parameter table with A1, MLI call D4 (errors: ferr)
  1185                          fi_call1x:
  1186  9ab8 a90100             	lda #1
  1187  9abb 8f000f00           	sta+3 FT
  1188  9abf a20100             	ldx #1
  1189  9ac2 202191             	jsr put24
  1190  9ac5 a510               	lda d4
  1191  9ac7 20e590             	jsr mli
  1192  9aca f003               	beq +
  1193  9acc 4c2e91             	jmp ferr
  1194  9acf 60                 +	rts
  1195                          
  1196                          ; NAME old$ AS new$: rename a file or directory (in the same directory)
  1197                          st_name:
  1198  9ad0 3b                 	tsc				; 132 bytes: the old path, the new one (+66)
  1199  9ad1 38                 	sec
  1200  9ad2 e98400             	sbc #132
  1201  9ad5 1b                 	tcs
  1202  9ad6 205996             	jsr fi_sa1
  1203  9ad9 208c92             	jsr getpath
  1204  9adc a27b92             	ldx #w_as
  1205  9adf 203192             	jsr isword
  1206  9ae2 f003               	beq +
  1207  9ae4 4c6296             	jmp fi_sn
  1208                          +
  1209  9ae7 205996             	jsr fi_sa1
  1210  9aea a524               	lda a1
  1211  9aec 18                 	clc
  1212  9aed 694200             	adc #66
  1213  9af0 8524               	sta a1
  1214  9af2 208c92             	jsr getpath
  1215  9af5 a90200             	lda #2
  1216  9af8 8f000f00           	sta+3 FT
  1217  9afc a20400             	ldx #4
  1218  9aff 202191             	jsr put24			; +4 the new path
  1219  9b02 205996             	jsr fi_sa1
  1220  9b05 a20100             	ldx #1
  1221  9b08 202191             	jsr put24			; +1 the old one
  1222  9b0b a9c200             	lda #$c2			; RENAME
  1223  9b0e 20e590             	jsr mli
  1224  9b11 f003               	beq +
  1225  9b13 4c2e91             	jmp ferr
  1226  9b16 3b                 +	tsc
  1227  9b17 18                 	clc
  1228  9b18 698400             	adc #132
  1229  9b1b 1b                 	tcs
  1230  9b1c 60                 	rts
  1231                          
  1232                          ; MKDIR path$: make a directory
  1233                          st_mkdir:
  1234  9b1d 3b                 	tsc				; 66 bytes: the path
  1235  9b1e 38                 	sec
  1236  9b1f e94200             	sbc #66
  1237  9b22 1b                 	tcs
  1238  9b23 205996             	jsr fi_sa1
  1239  9b26 208c92             	jsr getpath
  1240  9b29 a90f00             	lda #$0f			; DIR
  1241  9b2c 8504               	sta d1
  1242  9b2e a90d00             	lda #$0d
  1243  9b31 8508               	sta d2
  1244  9b33 201893             	jsr create
  1245  9b36 d003               	bne +
  1246  9b38 4c649a             	jmp fi_drop
  1247  9b3b 4c2e91             +	jmp ferr
  1248                          
  1249                          ; RMDIR path$: delete an empty directory (Path not found if it isn't a directory)
  1250                          st_rmdir:
  1251  9b3e 3b                 	tsc				; 66 bytes: the path
  1252  9b3f 38                 	sec
  1253  9b40 e94200             	sbc #66
  1254  9b43 1b                 	tcs
  1255  9b44 205996             	jsr fi_sa1
  1256  9b47 208c92             	jsr getpath
  1257  9b4a a90a00             	lda #$0a
  1258  9b4d 8f000f00           	sta+3 FT
  1259  9b51 a20100             	ldx #1
  1260  9b54 202191             	jsr put24
  1261  9b57 a9c400             	lda #$c4			; GET_FILE_INFO
  1262  9b5a 20e590             	jsr mli
  1263  9b5d f003               	beq +
  1264  9b5f 4c2e91             	jmp ferr
  1265  9b62 af080f00           +	lda+3 FT+8			; the storage type
  1266  9b66 29ff00             	and #$00ff
  1267  9b69 c90d00             	cmp #$0d
  1268  9b6c d00b               	bne @pn
  1269  9b6e a9c100             	lda #$c1			; DESTROY
  1270  9b71 8510               	sta d4
  1271  9b73 20b89a             	jsr fi_call1x
  1272  9b76 4c649a             	jmp fi_drop
  1273                          @pn:
  1274  9b79 a92c004c591e       	+ERROR E_PN
  1275                          
  1276                          ; CATALOG [path$]: as the filer's C command (the prefix's directory if no path)
  1277                          st_catalog:
  1278  9b7f 3b                 	tsc				; 66 bytes: the path
  1279  9b80 38                 	sec
  1280  9b81 e94200             	sbc #66
  1281  9b84 1b                 	tcs
  1282  9b85 6424               	stz a1
  1283  9b87 6426               	stz a1+2
  1284  9b89 20dd92             	jsr stmtend
  1285  9b8c f006               	beq @p
  1286  9b8e 205996             	jsr fi_sa1
  1287  9b91 208c92             	jsr getpath
  1288                          @p:
  1289  9b94 20430e             	jsr col0
  1290  9b97 a524               	lda a1
  1291  9b99 a626               	ldx a1+2
  1292  9b9b 22201000           	jsl MLI_CATALOG
  1293  9b9f 29ff00             	and #$00ff
  1294  9ba2 8500               	sta d0
  1295  9ba4 6402               	stz d0+2
  1296  9ba6 d003               	bne +
  1297  9ba8 4c649a             	jmp fi_drop
  1298  9bab 4c2e91             +	jmp ferr
  1299                          
  1300                          ; FILER: the ROM filer's command line; back here when it quits
  1301                          st_filer:
  1302  9bae 20430e             	jsr col0
  1303  9bb1 22181000           	jsl MLI_FILER
  1304  9bb5 60                 	rts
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
  1315  9bb6 3b                 	tsc				; 132 bytes: SAVETEMP's path, then the path
  1316  9bb7 38                 	sec
  1317  9bb8 e98400             	sbc #132
  1318  9bbb 1b                 	tcs
  1319  9bbc 205996             	jsr fi_sa1
  1320  9bbf 20769d             	jsr sv_a1p
  1321  9bc2 208c92             	jsr getpath
  1322  9bc5 205996             	jsr fi_sa1			; a final / is allowed
  1323  9bc8 20769d             	jsr sv_a1p
  1324  9bcb a724               	lda [a1]
  1325  9bcd 29ff00             	and #$00ff
  1326  9bd0 c90200             	cmp #2
  1327  9bd3 9014               	bcc +
  1328  9bd5 a8                 	tay
  1329  9bd6 b724               	lda [a1],y
  1330  9bd8 29ff00             	and #$00ff
  1331  9bdb c92f00             	cmp #'/'
  1332  9bde d009               	bne +
  1333  9be0 e220               	+A8
  1334  9be2 a724               	lda [a1]
  1335  9be4 3a                 	dec
  1336  9be5 8724               	sta [a1]
  1337  9be7 c220               	+A16
  1338  9be9 20dc6d             +	jsr pklen			; D3 = the lines' length, D4 the pack's
  1339  9bec 20a8a3             	jsr lsroom
  1340  9bef a01c00b7388524c8...	+LDD32 D_STRTOP,a1		; the pack goes in the free memory
  1341  9bfc 201d6e             	jsr packto
  1342  9bff a9fc00851ca90000...	+LDI32 $fc,d7			; BAS
  1343                          	; fall into savecommon
  1344                          
  1345                          ; (SAVE, SAVETEXT, in their 132 byte frame: SAVETEMP's path, then the path) write the D4
  1346                          ; bytes at D_STRTOP as the file, type D7: through SAVETEMP in the same directory, which
  1347                          ; is then renamed to the name (a file there before is replaced; a directory: File
  1348                          ; already exists)
  1349                          savecommon:
  1350  9c09 a90a00             	lda #$0a			; GET_FILE_INFO: not a directory
  1351  9c0c 8f000f00           	sta+3 FT
  1352  9c10 205996             	jsr fi_sa1
  1353  9c13 20769d             	jsr sv_a1p
  1354  9c16 a20100             	ldx #1
  1355  9c19 202191             	jsr put24
  1356  9c1c a9c400             	lda #$c4
  1357  9c1f 20e590             	jsr mli
  1358  9c22 f008               	beq @gi
  1359  9c24 c94600             	cmp #$46			; (not there is fine)
  1360  9c27 f01e               	beq @tp
  1361  9c29 4c2e91             	jmp ferr
  1362                          @gi:
  1363  9c2c af080f00           	lda+3 FT+8
  1364  9c30 29ff00             	and #$00ff
  1365  9c33 c90d00             	cmp #$0d
  1366  9c36 f005               	beq @fe
  1367  9c38 c90f00             	cmp #$0f
  1368  9c3b d00a               	bne @tp
  1369                          @fe:
  1370  9c3d a94700             	lda #$47			; a directory: File already exists
  1371  9c40 8500               	sta d0
  1372  9c42 6402               	stz d0+2
  1373  9c44 4c2e91             	jmp ferr
  1374                          @tp:
  1375  9c47 205996             	jsr fi_sa1			; SAVETEMP's path: the path's directory (up to its
  1376  9c4a a524               	lda a1				; last /), then the name
  1377  9c4c 18                 	clc
  1378  9c4d 694200             	adc #66
  1379  9c50 8520               	sta a0
  1380  9c52 6422               	stz a0+2
  1381  9c54 a720               	lda [a0]
  1382  9c56 29ff00             	and #$00ff
  1383  9c59 a8                 	tay
  1384                          @ld:
  1385  9c5a c00000             	cpy #0
  1386  9c5d f00d               	beq @ld2
  1387  9c5f b720               	lda [a0],y
  1388  9c61 29ff00             	and #$00ff
  1389  9c64 c92f00             	cmp #'/'
  1390  9c67 f003               	beq @ld2
  1391  9c69 88                 	dey
  1392  9c6a 80ee               	bra @ld
  1393                          @ld2:
  1394  9c6c 8404               	sty d1
  1395  9c6e 98                 	tya
  1396  9c6f 18                 	clc
  1397  9c70 690800             	adc #8
  1398  9c73 c94100             	cmp #65
  1399  9c76 900a               	bcc +
  1400  9c78 a94000             	lda #$40			; too long: Bad file name
  1401  9c7b 8500               	sta d0
  1402  9c7d 6402               	stz d0+2
  1403  9c7f 4c2e91             	jmp ferr
  1404  9c82 8508               +	sta d2
  1405  9c84 a00000             	ldy #0
  1406                          @c0:
  1407  9c87 c404               	cpy d1
  1408  9c89 f00b               	beq @c1
  1409  9c8b c8                 	iny
  1410  9c8c e220               	+A8
  1411  9c8e b720               	lda [a0],y
  1412  9c90 9724               	sta [a1],y
  1413  9c92 c220               	+A16
  1414  9c94 80f1               	bra @c0
  1415                          @c1:
  1416  9c96 a20000             	ldx #0
  1417                          @c2:
  1418  9c99 e00800             	cpx #8
  1419  9c9c f00d               	beq @c3
  1420  9c9e c8                 	iny
  1421  9c9f e220               	+A8
  1422  9ca1 bd7f9d             	lda savetemp,x
  1423  9ca4 9724               	sta [a1],y
  1424  9ca6 c220               	+A16
  1425  9ca8 e8                 	inx
  1426  9ca9 80ee               	bra @c2
  1427                          @c3:
  1428  9cab e220               	+A8
  1429  9cad a508               	lda d2
  1430  9caf 8724               	sta [a1]
  1431  9cb1 c220               	+A16
  1432  9cb3 a90100             	lda #1				; DESTROY one left behind (not there is fine)
  1433  9cb6 8f000f00           	sta+3 FT
  1434  9cba a20100             	ldx #1
  1435  9cbd 202191             	jsr put24
  1436  9cc0 a9c100             	lda #$c1
  1437  9cc3 20e590             	jsr mli
  1438  9cc6 f008               	beq +
  1439  9cc8 c94600             	cmp #$46
  1440  9ccb f003               	beq +
  1441  9ccd 4c2e91             	jmp ferr
  1442  9cd0 205996             +	jsr fi_sa1
  1443  9cd3 a51c               	lda d7				; the file type
  1444  9cd5 8504               	sta d1
  1445  9cd7 6406               	stz d1+2
  1446  9cd9 a901008508a90000...	+LDI32 1,d2
  1447  9ce3 201893             	jsr create
  1448  9ce6 f003               	beq +
  1449  9ce8 4c2e91             	jmp ferr
  1450  9ceb 205996             +	jsr fi_sa1
  1451  9cee 20e2a3             	jsr lsopen
  1452  9cf1 d060               	bne @fail
  1453  9cf3 a01c00b7388528c8...	+LDD32 D_STRTOP,a2
  1454  9d00 a9cb01             	lda #$1cb			; WRITE (and CLOSE), errors back here
  1455  9d03 2016a4             	jsr lsxfer
  1456  9d06 d04b               	bne @fail
  1457  9d08 a90100             	lda #1				; DESTROY the old file (not there is fine)
  1458  9d0b 8f000f00           	sta+3 FT
  1459  9d0f 205996             	jsr fi_sa1
  1460  9d12 20769d             	jsr sv_a1p
  1461  9d15 a20100             	ldx #1
  1462  9d18 202191             	jsr put24
  1463  9d1b a9c100             	lda #$c1
  1464  9d1e 20e590             	jsr mli
  1465  9d21 f005               	beq +
  1466  9d23 c94600             	cmp #$46
  1467  9d26 d02b               	bne @fail
  1468  9d28 a90200             +	lda #2				; RENAME SAVETEMP to the name (if that fails, the
  1469  9d2b 8f000f00           	sta+3 FT			; program is in SAVETEMP)
  1470  9d2f 205996             	jsr fi_sa1
  1471  9d32 a20100             	ldx #1
  1472  9d35 202191             	jsr put24
  1473  9d38 20769d             	jsr sv_a1p
  1474  9d3b a20400             	ldx #4
  1475  9d3e 202191             	jsr put24
  1476  9d41 a9c200             	lda #$c2
  1477  9d44 20e590             	jsr mli
  1478  9d47 f003               	beq +
  1479  9d49 4c2e91             	jmp ferr
  1480  9d4c 3b                 +	tsc
  1481  9d4d 18                 	clc
  1482  9d4e 698400             	adc #132
  1483  9d51 1b                 	tcs
  1484  9d52 60                 	rts
  1485                          @fail:
  1486  9d53 205996             	jsr fi_sa1			; DESTROY SAVETEMP, then the error
  1487  9d56 d402d400           	+PUSH32 d0
  1488  9d5a a90100             	lda #1
  1489  9d5d 8f000f00           	sta+3 FT
  1490  9d61 a20100             	ldx #1
  1491  9d64 202191             	jsr put24
  1492  9d67 a9c100             	lda #$c1
  1493  9d6a 20e590             	jsr mli
  1494  9d6d 688500688502       	+POP32 d0
  1495  9d73 4c2e91             	jmp ferr
  1496                          
  1497                          ; A1 += 66: from SAVETEMP's path to the path (st_save's stack frame)
  1498                          sv_a1p:
  1499  9d76 a524               	lda a1
  1500  9d78 18                 	clc
  1501  9d79 694200             	adc #66
  1502  9d7c 8524               	sta a1
  1503  9d7e 60                 	rts
  1504                          savetemp:
  1505  9d7f 5341564554454d50   	!tx "SAVETEMP"
  1506                          
  1507                          ; SAVETEXT path$: the program as a text file (TXT): as LIST shows it, each line ending
  1508                          ; with a return. Saved as SAVE does (through SAVETEMP)
  1509                          st_savetext:
  1510  9d87 3b                 	tsc				; (the same frame as SAVE's)
  1511  9d88 38                 	sec
  1512  9d89 e98400             	sbc #132
  1513  9d8c 1b                 	tcs
  1514  9d8d 205996             	jsr fi_sa1
  1515  9d90 20769d             	jsr sv_a1p
  1516  9d93 208c92             	jsr getpath
  1517  9d96 205996             	jsr fi_sa1			; a final / is allowed
  1518  9d99 20769d             	jsr sv_a1p
  1519  9d9c a724               	lda [a1]
  1520  9d9e 29ff00             	and #$00ff
  1521  9da1 c90200             	cmp #2
  1522  9da4 9014               	bcc +
  1523  9da6 a8                 	tay
  1524  9da7 b724               	lda [a1],y
  1525  9da9 29ff00             	and #$00ff
  1526  9dac c92f00             	cmp #'/'
  1527  9daf d009               	bne +
  1528  9db1 e220               	+A8
  1529  9db3 a724               	lda [a1]
  1530  9db5 3a                 	dec
  1531  9db6 8724               	sta [a1]
  1532  9db8 c220               	+A16
  1533  9dba 209769             +	jsr mltlen			; D4 = the listing's length, with its zero
  1534  9dbd 20a8a3             	jsr lsroom
  1535  9dc0 a01c00b7388524c8...	+LDD32 D_STRTOP,a1		; the listing goes in the free memory
  1536  9dcd 20bb69             	jsr mlistto
  1537  9dd0 a510d002c612c610   	+DEC32 d4			; (not the zero)
  1538  9dd8 a01c00b7388520c8...	+LDD32 D_STRTOP,a0		; line feeds become returns
  1539  9de5 a5108540a5128542   	+MOV32 d4,t0
  1540  9ded a5400542           -	+TST32 t0
  1541  9df1 f022               	beq +
  1542  9df3 a720               	lda [a0]
  1543  9df5 29ff00             	and #$00ff
  1544  9df8 c90a00             	cmp #10
  1545  9dfb d008               	bne ++
  1546  9dfd e220               	+A8
  1547  9dff a90d               	lda #13
  1548  9e01 8720               	sta [a0]
  1549  9e03 c220               	+A16
  1550  9e05 e620d002e622       ++	+INC32 a0
  1551  9e0b a540d002c642c640   	+DEC32 t0
  1552  9e13 80d8               	bra -
  1553  9e15 a90400851ca90000...+	+LDI32 $04,d7			; TXT
  1554  9e1f 4c099c             	jmp savecommon
  1555                          
  1556                          ; LOADTEXT path$: replace the program with a text file (TXT; SAVETEXT's, or any): it's
  1557                          ; taken in a line at a time as INGEST does (numbered lines go in, blank lines are skipped;
  1558                          ; lines end with a return, a line feed or both). The variables are cleared and the files
  1559                          ; closed; a running program stops. Lines can be up to LTMAX characters (else Line too
  1560                          ; long). A file that isn't TXT: Bad file mode
  1561                          st_loadtext:
  1562  9e22 3b                 	tsc				; 68 bytes: the path, then (67,s) the last line ended
  1563  9e23 38                 	sec				; with a return
  1564  9e24 e94400             	sbc #68
  1565  9e27 1b                 	tcs
  1566  9e28 205996             	jsr fi_sa1
  1567  9e2b 208c92             	jsr getpath
  1568  9e2e a90a00             	lda #$0a			; GET_FILE_INFO: is it a text file?
  1569  9e31 8f000f00           	sta+3 FT
  1570  9e35 a20100             	ldx #1
  1571  9e38 202191             	jsr put24
  1572  9e3b a9c400             	lda #$c4
  1573  9e3e 20e590             	jsr mli
  1574  9e41 f003               	beq +
  1575  9e43 4c2e91             	jmp ferr
  1576  9e46 af050f00           +	lda+3 FT+5
  1577  9e4a 29ff00             	and #$00ff
  1578  9e4d c90400             	cmp #$04
  1579  9e50 d00c               	bne @bm
  1580  9e52 af080f00           	lda+3 FT+8
  1581  9e56 29ff00             	and #$00ff
  1582  9e59 c90d00             	cmp #$0d
  1583  9e5c 9006               	bcc +
  1584                          @bm:
  1585  9e5e a922004c591e       	+ERROR E_BM
  1586  9e64 205996             +	jsr fi_sa1
  1587  9e67 20e2a3             	jsr lsopen
  1588  9e6a f003               	beq +
  1589  9e6c 4c2e91             	jmp ferr
  1590  9e6f a514               +	lda d5
  1591  9e71 a0f907e2209738c2...	+STDB D_LSREF			; (an error now closes it: lsabort)
  1592  9e7a a90300             	lda #3				; NEWLINE: a READ stops at $08-$0F (CR, LF ... tab)
  1593  9e7d 8f000f00           	sta+3 FT
  1594  9e81 e220               	+A8
  1595  9e83 a514               	lda d5
  1596  9e85 8f010f00           	sta+3 FT+1
  1597  9e89 a9f8               	lda #$f8
  1598  9e8b 8f020f00           	sta+3 FT+2
  1599  9e8f a908               	lda #$08
  1600  9e91 8f030f00           	sta+3 FT+3
  1601  9e95 c220               	+A16
  1602  9e97 a9c900             	lda #$c9
  1603  9e9a 20e590             	jsr mli
  1604  9e9d f003               	beq +
  1605  9e9f 4c2e91             	jmp ferr
  1606  9ea2 20ec0c             +	jsr do_new			; the old program goes
  1607  9ea5 a0d807a900009738...	+CLRD32 D_INGN
  1608  9eb1 a0dc07a900009738...	+CLRD32 D_INGL
  1609  9ebd a90000             	lda #0
  1610  9ec0 8343               	sta 67,s
  1611                          @line:
  1612  9ec2 640c               	stz d3				; a line into MLI_LTBUF: its length
  1613                          @rd:
  1614  9ec4 a9ff07             	lda #LTMAX
  1615  9ec7 38                 	sec
  1616  9ec8 e50c               	sbc d3
  1617  9eca d006               	bne +
  1618  9ecc a914004c591e       	+ERROR E_LL			; full, and no end yet
  1619  9ed2 8508               +	sta d2
  1620  9ed4 a90400             	lda #4				; READ (ingline changes D5: the ref is in D_LSREF)
  1621  9ed7 8f000f00           	sta+3 FT
  1622  9edb a0f907b73829ff00   	+LDDB D_LSREF
  1623  9ee3 e220               	+A8
  1624  9ee5 8f010f00           	sta+3 FT+1
  1625  9ee9 a917               	lda #MLI_LTBUF >> 16
  1626  9eeb 8f040f00           	sta+3 FT+4
  1627  9eef c220               	+A16
  1628  9ef1 a900a8             	lda #MLI_LTBUF & $ffff
  1629  9ef4 18                 	clc
  1630  9ef5 650c               	adc d3
  1631  9ef7 8f020f00           	sta+3 FT+2
  1632  9efb a508               	lda d2
  1633  9efd 8f050f00           	sta+3 FT+5
  1634  9f01 a9ca00             	lda #$ca
  1635  9f04 20e590             	jsr mli
  1636  9f07 f00e               	beq @got
  1637  9f09 c94c00             	cmp #$4c
  1638  9f0c f003               	beq +
  1639  9f0e 4c2e91             	jmp ferr
  1640  9f11 a50c               +	lda d3
  1641  9f13 f05f               	beq @eof			; the end, after a whole line
  1642  9f15 8036               	bra @end			; the last line, without an end
  1643                          @got:
  1644  9f17 af070f00           	lda+3 FT+7
  1645  9f1b 18                 	clc
  1646  9f1c 650c               	adc d3
  1647  9f1e 850c               	sta d3
  1648  9f20 aa                 	tax
  1649  9f21 ca                 	dex
  1650  9f22 bf00a817           	lda+3 MLI_LTBUF,x		; what it stopped at
  1651  9f26 29ff00             	and #$00ff
  1652  9f29 c90d00             	cmp #13
  1653  9f2c f016               	beq @cr
  1654  9f2e c90a00             	cmp #10
  1655  9f31 d091               	bne @rd				; a tab or the like (or the end of the file): read on
  1656  9f33 c60c               	dec d3				; a line feed: right after a return it ends nothing
  1657  9f35 a343               	lda 67,s
  1658  9f37 f014               	beq @end
  1659  9f39 a90000             	lda #0
  1660  9f3c 8343               	sta 67,s
  1661  9f3e a50c               	lda d3
  1662  9f40 f080               	beq @line
  1663  9f42 8009               	bra @end
  1664                          @cr:
  1665  9f44 c60c               	dec d3
  1666  9f46 a90100             	lda #1
  1667  9f49 8343               	sta 67,s
  1668  9f4b 8005               	bra @end1
  1669                          @end:
  1670  9f4d a90000             	lda #0
  1671  9f50 8343               	sta 67,s
  1672                          @end1:
  1673  9f52 a60c               	ldx d3
  1674  9f54 e220               	+A8
  1675  9f56 a900               	lda #0
  1676  9f58 9f00a817           	sta+3 MLI_LTBUF,x
  1677  9f5c c220               	+A16
  1678  9f5e a0dc07             	ldy #D_INGL
  1679  9f61 20a56c             	jsr pk_incd
  1680  9f64 a900a88528a91700...	+LDI32 MLI_LTBUF,a2
  1681  9f6e 202f6b             	jsr ingline
  1682  9f71 824eff             	brl @line
  1683                          @eof:
  1684  9f74 a0f907b73829ff00   	+LDDB D_LSREF
  1685  9f7c 8514               	sta d5
  1686  9f7e 6416               	stz d5+2
  1687  9f80 a90000             	lda #0
  1688  9f83 a0f907e2209738c2...	+STDB D_LSREF
  1689  9f8c 20baa4             	jsr lsclose
  1690  9f8f f003               	beq +
  1691  9f91 4c2e91             	jmp ferr
  1692  9f94 20b46c             +	jsr pk_clr
  1693  9f97 3b                 	tsc
  1694  9f98 18                 	clc
  1695  9f99 694400             	adc #68
  1696  9f9c 1b                 	tcs
  1697  9f9d 4c9104             	jmp ready
  1698                          
  1699                          ; EDIT: the program in the screen editor (docs/editor.md), as LIST shows it; when the
  1700                          ; editor ends, the text becomes the program, a line at a time as INGEST takes it (a line
  1701                          ; that has an error: the error is shown, and the next line goes on). The variables are
  1702                          ; cleared and the files closed; a running program stops. The text is in the free memory
  1703                          ; while it's edited (the editor can use all of it), and at the top of memory while it's
  1704                          ; taken in (MEMTOP is lowered below it, so the new program can't reach it)
  1705                          st_edit:
  1706  9fa0 af281000           	lda+3 EDVEC			; is there an editor? (JML to "IMLEDITR" at +8)
  1707  9fa4 29ff00             	and #$00ff
  1708  9fa7 c95c00             	cmp #$5c
  1709  9faa d068               	bne @du
  1710  9fac af291000           	lda+3 EDVEC+1
  1711  9fb0 8520               	sta a0
  1712  9fb2 af2b1000           	lda+3 EDVEC+3
  1713  9fb6 29ff00             	and #$00ff
  1714  9fb9 8522               	sta a0+2
  1715  9fbb a00800             	ldy #8
  1716  9fbe a20000             	ldx #0
  1717  9fc1 e220               	+A8
  1718  9fc3 b720               -	lda [a0],y
  1719  9fc5 dd79a1             	cmp edsig,x
  1720  9fc8 d048               	bne @du8
  1721  9fca c8                 	iny
  1722  9fcb e8                 	inx
  1723  9fcc e00800             	cpx #8
  1724  9fcf 90f2               	bcc -
  1725  9fd1 c220               	+A16
  1726  9fd3 200c0d             	jsr clear_all
  1727  9fd6 209769             	jsr mltlen			; D4 = the listing's length, with its zero
  1728  9fd9 a01c00b7388524c8...	+LDD32 D_STRTOP,a1		; the free memory: the editor's buffer
  1729  9fe6 a00c00b7388514c8...	+LDD32 D_MEMTOP,d5
  1730  9ff3 38a514e5248514a5...	+SUB32 a1,d5			; its size
  1731  a000 a516c512d004a514...	+CMP32 d4,d5
  1732  a00a b00e               	bcs +
  1733  a00c a901004c591e       	+ERROR E_OM
  1734                          @du8:
  1735  a012 c220               	+A16
  1736                          @du:
  1737  a014 a92a004c591e       	+ERROR E_DU
  1738  a01a d426d424           +	+PUSH32 a1
  1739  a01e 20bb69             	jsr mlistto
  1740  a021 688520688522       	+POP32 a0
  1741  a027 d422d420           	+PUSH32 a0
  1742  a02b a720               -	lda [a0]			; line feeds become returns
  1743  a02d 29ff00             	and #$00ff
  1744  a030 f015               	beq +
  1745  a032 c90a00             	cmp #10
  1746  a035 d008               	bne ++
  1747  a037 e220               	+A8
  1748  a039 a90d               	lda #13
  1749  a03b 8720               	sta [a0]
  1750  a03d c220               	+A16
  1751  a03f e620d002e622       ++	+INC32 a0
  1752  a045 80e4               	bra -
  1753  a047 68852868852a       +	+POP32 a2			; the table (at FT): the buffer, its size, the length
  1754  a04d a528               	lda a2
  1755  a04f 8f000f00           	sta+3 FT
  1756  a053 e220               	+A8
  1757  a055 a52a               	lda a2+2
  1758  a057 8f020f00           	sta+3 FT+2
  1759  a05b c220               	+A16
  1760  a05d a514               	lda d5
  1761  a05f 8f030f00           	sta+3 FT+3
  1762  a063 e220               	+A8
  1763  a065 a516               	lda d5+2
  1764  a067 8f050f00           	sta+3 FT+5
  1765  a06b c220               	+A16
  1766  a06d d42ad428           	+PUSH32 a2
  1767  a071 22281000           	jsl EDVEC
  1768  a075 000f00             	!24 FT
  1769  a078 af060f00           	lda+3 FT+6			; the length
  1770  a07c 8510               	sta d4
  1771  a07e af080f00           	lda+3 FT+8
  1772  a082 29ff00             	and #$00ff
  1773  a085 8512               	sta d4+2
  1774  a087 68852868852a       	+POP32 a2			; the text
  1775  a08d 20ec0c             	jsr do_new
  1776  a090 a00c00b738852cc8...	+LDD32 D_MEMTOP,a3		; the text (and its zero) to the top of memory
  1777  a09d 38a52ce510852ca5...	+SUB32 d4,a3
  1778  a0aa a52cd002c62ec62c   	+DEC32 a3
  1779  a0b2 a52c               	lda a3
  1780  a0b4 29feff             	and #$fffe
  1781  a0b7 852c               	sta a3
  1782  a0b9 a52c8524a52e8526   	+MOV32 a3,a1
  1783  a0c1 a5108504a5128506   	+MOV32 d4,d1
  1784  a0c9 e604d002e606       	+INC32 d1
  1785  a0cf a526c52ad004a524...	+CMP32 a2,a1
  1786  a0d9 f002               	beq @dn
  1787  a0db b024               	bcs @up
  1788                          @dn:
  1789  a0dd e220               	+A8
  1790  a0df a728               	lda [a2]
  1791  a0e1 8724               	sta [a1]
  1792  a0e3 c220               	+A16
  1793  a0e5 e628d002e62a       	+INC32 a2
  1794  a0eb e624d002e626       	+INC32 a1
  1795  a0f1 a504d002c606c604   	+DEC32 d1
  1796  a0f9 a5040506           	+TST32 d1
  1797  a0fd d0de               	bne @dn
  1798  a0ff 8040               	bra @moved
  1799                          @up:
  1800  a101 18a52865048528a5...	+ADD32 d1,a2
  1801  a10e 18a52465048524a5...	+ADD32 d1,a1
  1802  a11b a528d002c62ac628   -	+DEC32 a2
  1803  a123 a524d002c626c624   	+DEC32 a1
  1804  a12b e220               	+A8
  1805  a12d a728               	lda [a2]
  1806  a12f 8724               	sta [a1]
  1807  a131 c220               	+A16
  1808  a133 a504d002c606c604   	+DEC32 d1
  1809  a13b a5040506           	+TST32 d1
  1810  a13f d0da               	bne -
  1811                          @moved:
  1812  a141 a0fa07a52c9738c8...	+STD32 a3,D_EDP
  1813  a14e a00c00a52c9738c8...	+STD32 a3,D_MEMTOP		; (the variables and temporaries stay under it)
  1814  a15b 200c0d             	jsr clear_all
  1815  a15e a0d807a900009738...	+CLRD32 D_INGN
  1816  a16a a0dc07a900009738...	+CLRD32 D_INGL
  1817  a176 4c81a1             	jmp edline
  1818                          edsig:
  1819  a179 494d4c4544495452   	!tx "IMLEDITR"
  1820                          
  1821                          ; take in the edited text's lines from D_EDP (an error comes back here, at ederr)
  1822                          edline:
  1823  a181 a0fa07b7388528c8...	+LDD32 D_EDP,a2
  1824  a18e a728               	lda [a2]
  1825  a190 29ff00             	and #$00ff
  1826  a193 f00e               	beq @done
  1827  a195 a0dc07             	ldy #D_INGL
  1828  a198 20a56c             	jsr pk_incd
  1829  a19b 202f6b             	jsr ingline			; -> A2 at the line's end
  1830  a19e 20e0a1             	jsr edeol
  1831  a1a1 80de               	bra edline
  1832                          @done:
  1833  a1a3 a0fa07a900009738...	+CLRD32 D_EDP			; memory as it was
  1834  a1af 20b8a1             	jsr edmemtop
  1835  a1b2 20b46c             	jsr pk_clr
  1836  a1b5 4c9104             	jmp ready
  1837                          
  1838                          ; D_MEMTOP from HIMEM again (HIMEM+1, even)
  1839                          edmemtop:
  1840  a1b8 a00800b7388500c8...	+LDD32 D_HIMEM,d0
  1841  a1c5 e600d002e602       	+INC32 d0
  1842  a1cb a500               	lda d0
  1843  a1cd 29feff             	and #$fffe
  1844  a1d0 8500               	sta d0
  1845  a1d2 a00c00a5009738c8...	+STD32 d0,D_MEMTOP
  1846  a1df 60                 	rts
  1847                          
  1848                          ; past the line's end at A2 (a return, a line feed, or both) -> D_EDP
  1849                          edeol:
  1850  a1e0 a728               	lda [a2]
  1851  a1e2 29ff00             	and #$00ff
  1852  a1e5 f01b               	beq @s
  1853  a1e7 e628d002e62a       	+INC32 a2
  1854  a1ed c90d00             	cmp #13
  1855  a1f0 d010               	bne @s
  1856  a1f2 a728               	lda [a2]
  1857  a1f4 29ff00             	and #$00ff
  1858  a1f7 c90a00             	cmp #10
  1859  a1fa d006               	bne @s
  1860  a1fc e628d002e62a       	+INC32 a2
  1861                          @s:
  1862  a202 a0fa07a5289738c8...	+STD32 a2,D_EDP
  1863  a20f 60                 	rts
  1864                          
  1865                          ; an error (A) in the line of the edited text at D_EDP: shown with the line's number in
  1866                          ; the text, and on to the next line
  1867                          ederr:
  1868  a210 851c               	sta d7
  1869  a212 207d05             	jsr toplevel
  1870  a215 20430e             	jsr col0
  1871  a218 a93f00             	lda #'?'
  1872  a21b 20f51a             	jsr tk_putc
  1873  a21e a51c               	lda d7
  1874  a220 a2f41f             	ldx #errmsgs
  1875  a223 20c113             	jsr tk_putn
  1876  a226 204d0e             	jsr pstr
  1877  a229 206572726f722069...	!tx " error in line ",0
  1878  a239 64006402           	+CLR32 d0
  1879  a23d a0dc07b7388504c8...	+LDD32 D_INGL,d1
  1880  a24a 20260f             	jsr pint
  1881  a24d 204d0e             	jsr pstr
  1882  a250 206f662074686520...	!tx " of the text",0
  1883  a25d 20300e             	jsr crlf
  1884  a260 a0fa07b7388528c8...	+LDD32 D_EDP,a2			; the rest of the line
  1885  a26d a728               -	lda [a2]
  1886  a26f 29ff00             	and #$00ff
  1887  a272 f012               	beq +
  1888  a274 c90d00             	cmp #13
  1889  a277 f00d               	beq +
  1890  a279 c90a00             	cmp #10
  1891  a27c f008               	beq +
  1892  a27e e628d002e62a       	+INC32 a2
  1893  a284 80e7               	bra -
  1894  a286 20e0a1             +	jsr edeol
  1895  a289 4c81a1             	jmp edline
  1896                          
  1897                          ; an error stopped LOADTEXT while it had its file open: close it
  1898                          lsabort:
  1899  a28c a0f907b73829ff00   	+LDDB D_LSREF
  1900  a294 f013               	beq +
  1901  a296 8514               	sta d5
  1902  a298 6416               	stz d5+2
  1903  a29a a90000             	lda #0
  1904  a29d a0f907e2209738c2...	+STDB D_LSREF
  1905  a2a6 20baa4             	jsr lsclose
  1906  a2a9 60                 +	rts
  1907                          
  1908                          ; LOAD path$: replace the program with a BAS file SAVE made (as UNPACK: the variables are
  1909                          ; cleared and the files closed; a running program stops). A file of another type is a Bad
  1910                          ; file mode
  1911                          st_load:
  1912  a2aa 3b                 	tsc				; 66 bytes: the path
  1913  a2ab 38                 	sec
  1914  a2ac e94200             	sbc #66
  1915  a2af 1b                 	tcs
  1916  a2b0 205996             	jsr fi_sa1
  1917  a2b3 208c92             	jsr getpath
  1918  a2b6 a90a00             	lda #$0a			; GET_FILE_INFO: is it a BAS file?
  1919  a2b9 8f000f00           	sta+3 FT
  1920  a2bd a20100             	ldx #1
  1921  a2c0 202191             	jsr put24
  1922  a2c3 a9c400             	lda #$c4
  1923  a2c6 20e590             	jsr mli
  1924  a2c9 f003               	beq +
  1925  a2cb 4c2e91             	jmp ferr
  1926  a2ce af050f00           +	lda+3 FT+5
  1927  a2d2 29ff00             	and #$00ff
  1928  a2d5 c9fc00             	cmp #$fc
  1929  a2d8 f006               	beq +
  1930  a2da a922004c591e       	+ERROR E_BM
  1931  a2e0 205996             +	jsr fi_sa1
  1932  a2e3 20e2a3             	jsr lsopen
  1933  a2e6 f003               	beq +
  1934  a2e8 4c2e91             	jmp ferr
  1935  a2eb a90200             +	lda #2				; GET_EOF: its length -> D4
  1936  a2ee 8f000f00           	sta+3 FT
  1937  a2f2 a514               	lda d5
  1938  a2f4 e220               	+A8
  1939  a2f6 8f010f00           	sta+3 FT+1
  1940  a2fa c220               	+A16
  1941  a2fc a9d100             	lda #$d1
  1942  a2ff 20e590             	jsr mli
  1943  a302 f003               	beq +
  1944  a304 828800             	brl @ce
  1945  a307 af020f00           +	lda+3 FT+2
  1946  a30b 8510               	sta d4
  1947  a30d af040f00           	lda+3 FT+4
  1948  a311 29ff00             	and #$00ff
  1949  a314 8512               	sta d4+2
  1950  a316 a02000b7388540c8...	+LDD32 D_TMPPTR,t0		; room for it in the free memory?
  1951  a323 a01c00b7388544c8...	+LDD32 D_STRTOP,t1
  1952  a330 38a540e5448540a5...	+SUB32 t1,t0
  1953  a33d a542c512d004a540...	+CMP32 d4,t0
  1954  a347 9056               	bcc @om
  1955  a349 a01c00b7388528c8...	+LDD32 D_STRTOP,a2
  1956  a356 a9ca00             	lda #$ca			; READ
  1957  a359 2016a4             	jsr lsxfer
  1958  a35c f003               	beq +
  1959  a35e 4c2e91             	jmp ferr
  1960  a361 a01c00b7388528c8...+	+LDD32 D_STRTOP,a2
  1961  a36e a528851ca52a851e   	+MOV32 a2,d7
  1962  a376 18a51c6510851ca5...	+ADD32 d4,d7			; (the pack can't go past what was read)
  1963  a383 3b                 	tsc
  1964  a384 18                 	clc
  1965  a385 694200             	adc #66
  1966  a388 1b                 	tcs
  1967  a389 20c46e             	jsr unpackfrom
  1968  a38c 4c9104             	jmp ready
  1969                          @ce:
  1970  a38f d402d400           	+PUSH32 d0			; an error with the file open: close it first
  1971  a393 20baa4             	jsr lsclose
  1972  a396 688500688502       	+POP32 d0
  1973  a39c 4c2e91             	jmp ferr
  1974                          @om:
  1975  a39f 20baa4             	jsr lsclose
  1976  a3a2 a901004c591e       	+ERROR E_OM
  1977                          
  1978                          ; is there room for D4.L bytes in the free memory (from D_STRTOP up to the temporary
  1979                          ; strings)? Out of memory if not
  1980                          lsroom:
  1981  a3a8 a02000b7388540c8...	+LDD32 D_TMPPTR,t0
  1982  a3b5 a01c00b7388544c8...	+LDD32 D_STRTOP,t1
  1983  a3c2 38a540e5448540a5...	+SUB32 t1,t0
  1984  a3cf a542c512d004a540...	+CMP32 d4,t0
  1985  a3d9 b006               	bcs +
  1986  a3db a901004c591e       	+ERROR E_OM
  1987  a3e1 60                 +	rts
  1988                          
  1989                          ; OPEN the counted path at A1 with the LOAD/SAVE I/O buffer -> D5 = the ref_num, D0 = the
  1990                          ; error (Z set if none)
  1991                          lsopen:
  1992  a3e2 a90300             	lda #3
  1993  a3e5 8f000f00           	sta+3 FT
  1994  a3e9 a20100             	ldx #1
  1995  a3ec 202191             	jsr put24
  1996  a3ef a900a48524a91700...	+LDI32 MLI_LSBUF,a1
  1997  a3f9 a20400             	ldx #4
  1998  a3fc 202191             	jsr put24
  1999  a3ff a9c800             	lda #$c8
  2000  a402 20e590             	jsr mli
  2001  a405 d00e               	bne +
  2002  a407 af070f00           	lda+3 FT+7
  2003  a40b 29ff00             	and #$00ff
  2004  a40e 8514               	sta d5
  2005  a410 6416               	stz d5+2
  2006  a412 a90000             	lda #0
  2007  a415 60                 +	rts
  2008                          
  2009                          ; READ (A = $CA) or WRITE ($CB) D4.L bytes at A2 with ref_num D5, 32K at a time, then CLOSE
  2010                          ; -> D0 = the CLOSE's error, Z set if none. Another ProDOS error (or a READ that comes up
  2011                          ; short) closes the file and is a BASIC error, or with bit 8 of A set, comes back in D0 (Z
  2012                          ; clear). Keeps D4/D5/A2
  2013                          lsxfer:
  2014  a416 8518               	sta d6
  2015  a418 d412d410           	+PUSH32 d4
  2016  a41c a528852ca52a852e   	+MOV32 a2,a3
  2017                          @l:
  2018  a424 a5100512           	+TST32 d4
  2019  a428 d003               	bne +
  2020  a42a 828700             	brl @c
  2021  a42d a512               +	lda d4+2
  2022  a42f d007               	bne @big
  2023  a431 a510               	lda d4
  2024  a433 c90080             	cmp #$8000
  2025  a436 9003               	bcc @n
  2026                          @big:
  2027  a438 a90080             	lda #$8000
  2028                          @n:
  2029  a43b 8508               	sta d2				; this piece
  2030  a43d a90400             	lda #4
  2031  a440 8f000f00           	sta+3 FT
  2032  a444 a514               	lda d5
  2033  a446 e220               	+A8
  2034  a448 8f010f00           	sta+3 FT+1
  2035  a44c c220               	+A16
  2036  a44e a52c8524a52e8526   	+MOV32 a3,a1
  2037  a456 a20200             	ldx #2
  2038  a459 202191             	jsr put24
  2039  a45c a508               	lda d2
  2040  a45e 8f050f00           	sta+3 FT+5
  2041  a462 a518               	lda d6
  2042  a464 20e590             	jsr mli
  2043  a467 d02b               	bne @e
  2044  a469 af070f00           	lda+3 FT+7
  2045  a46d f01e               	beq @eof
  2046  a46f 8508               	sta d2
  2047  a471 18                 	clc
  2048  a472 652c               	adc a3
  2049  a474 852c               	sta a3
  2050  a476 a52e               	lda a3+2
  2051  a478 690000             	adc #0
  2052  a47b 852e               	sta a3+2
  2053  a47d 38                 	sec
  2054  a47e a510               	lda d4
  2055  a480 e508               	sbc d2
  2056  a482 8510               	sta d4
  2057  a484 a512               	lda d4+2
  2058  a486 e90000             	sbc #0
  2059  a489 8512               	sta d4+2
  2060  a48b 8097               	bra @l
  2061                          @eof:
  2062  a48d a94c00             	lda #$4c			; (shorter than it said)
  2063  a490 8500               	sta d0
  2064  a492 6402               	stz d0+2
  2065                          @e:
  2066  a494 d402d400           	+PUSH32 d0
  2067  a498 20baa4             	jsr lsclose
  2068  a49b 688500688502       	+POP32 d0
  2069  a4a1 a518               	lda d6
  2070  a4a3 290001             	and #$0100
  2071  a4a6 d003               	bne +
  2072  a4a8 4c2e91             	jmp ferr
  2073  a4ab 688510688512       +	+POP32 d4
  2074  a4b1 a500               	lda d0
  2075  a4b3 60                 	rts
  2076                          @c:
  2077  a4b4 688510688512       	+POP32 d4
  2078                          	; fall into lsclose
  2079                          
  2080                          ; CLOSE ref_num D5 -> D0 = the error, Z set if none
  2081                          lsclose:
  2082  a4ba a90100             	lda #1
  2083  a4bd 8f000f00           	sta+3 FT
  2084  a4c1 a514               	lda d5
  2085  a4c3 e220               	+A8
  2086  a4c5 8f010f00           	sta+3 FT+1
  2087  a4c9 c220               	+A16
  2088  a4cb a9cc00             	lda #$cc
  2089  a4ce 4ce590             	jmp mli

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
    11  a4d1 20de44             	jsr textback			; (in a graphics mode the text wouldn't show)
    12  a4d4 2098a7             	jsr pgstart
    13  a4d7 20ea0f             	jsr peek
    14  a4da f00f               	beq @manual
    15  a4dc a500               	lda d0
    16  a4de 29ff00             	and #$00ff
    17  a4e1 c93a00             	cmp #':'
    18  a4e4 f005               	beq @manual
    19  a4e6 c9a200             	cmp #TK_ELSE
    20  a4e9 d00d               	bne @topic
    21                          @manual:
    22  a4eb a9161c8520a91c00...	+LDI32 manual, a0
    23  a4f5 4ca1a7             	jmp pager
    24                          @topic:
    25                          	; the topic: a keyword (a token) or a word
    26  a4f8 18a5386980018524...	+LEAD D_WORD, a1
    27  a507 a500               	lda d0
    28  a509 29ff00             	and #$00ff
    29  a50c c98000             	cmp #$80
    30  a50f 9032               	bcc @word
    31  a511 e634d002e636       	+INC32 a5
    32  a517 c9ff00             	cmp #TK_EXT
    33  a51a d012               	bne @tk
    34  a51c a73429ff00         	+GETC a5
    35  a521 8500               	sta d0
    36  a523 e634d002e636       	+INC32 a5
    37  a529 2078a7             	jsr kwname2
    38  a52c 8003               	bra @cp
    39                          @tk:
    40  a52e 206da7             	jsr kwname
    41                          @cp:
    42  a531 a00000             	ldy #0
    43  a534 e220               	+A8
    44                          @cpl:
    45  a536 b720               	lda [a0],y
    46  a538 9724               	sta [a1],y
    47  a53a f003               	beq @cpe
    48  a53c c8                 	iny
    49  a53d 80f7               	bra @cpl
    50                          @cpe:
    51  a53f c220               	+A16
    52  a541 8062               	bra @find
    53                          @word:
    54  a543 a73429ff00         	+GETC a5
    55  a548 8500               	sta d0
    56  a54a c92400             	cmp #'$'
    57  a54d f014               	beq @wc
    58  a54f c92500             	cmp #'%'
    59  a552 f00f               	beq @wc
    60  a554 c92600             	cmp #'&'
    61  a557 f00a               	beq @wc
    62  a559 204a10             	jsr islabel
    63  a55c b03f               	bcs @we
    64  a55e a500               	lda d0
    65  a560 29ff00             	and #$00ff
    66                          @wc:
    67  a563 c96100             	cmp #'a'
    68  a566 9008               	bcc @wu
    69  a568 c97b00             	cmp #'z'+1
    70  a56b b003               	bcs @wu
    71  a56d e91f00             	sbc #$20-1			; (carry clear)
    72                          @wu:
    73  a570 e220               	+A8
    74  a572 8724               	sta [a1]
    75  a574 c220               	+A16
    76  a576 e624d002e626       	+INC32 a1
    77  a57c e634d002e636       	+INC32 a5
    78  a582 18a53869a8018520...	+LEAD D_WORD+40, a0
    79  a591 a526c522d004a524...	+CMP32 a0, a1
    80  a59b 90a6               	bcc @word
    81                          @we:
    82  a59d e220               	+A8
    83  a59f a900               	lda #0
    84  a5a1 8724               	sta [a1]
    85  a5a3 c220               	+A16
    86                          @find:
    87  a5a5 a5348520a5368522   	+MOV32 a5, a0			; whatever else is on the statement (HELP FNX: FN)
    88  a5ad 205b10             	jsr skipstmt
    89  a5b0 a5208534a5228536   	+MOV32 a0, a5
    90  a5b8 18a5386980018520...	+LEAD D_WORD, a0
    91  a5c7 a72029ff00         	+GETC a0
    92  a5cc f061               	beq @none
    93  a5ce a928a78524a91d00...	+LEAC hp_kws, a1
    94  a5d8 205aa7             	jsr strsame
    95  a5db d003               	bne +
    96  a5dd 82ac00             	brl @list
    97                          +
    98                          	; the help table: names, an empty name, the text
    99  a5e0 2042a9             	jsr sx_htab			; A2 = the help table (in the sprite worker)
   100                          @l:
   101  a5e3 203ba7             	jsr hp_a2b
   102  a5e6 f047               	beq @none			; the end of the table
   103  a5e8 640c               	stz d3				; matched
   104                          @n:
   105  a5ea 203ba7             	jsr hp_a2b
   106  a5ed f026               	beq @ne
   107  a5ef 18a5386980018520...	+LEAD D_WORD, a0
   108  a5fe a5288524a52a8526   	+MOV32 a2, a1
   109  a606 205aa7             	jsr strsame
   110  a609 d005               	bne @ns
   111  a60b a90100             	lda #1
   112  a60e 850c               	sta d3
   113                          @ns:
   114  a610 2041a7             	jsr hp_skip
   115  a613 80d5               	bra @n
   116                          @ne:
   117  a615 e628d002e62a       	+INC32 a2			; the text
   118  a61b a50c               	lda d3
   119  a61d d005               	bne @show
   120  a61f 2041a7             	jsr hp_skip
   121  a622 80bf               	bra @l
   122                          @show:
   123  a624 a5288520a52a8522   	+MOV32 a2, a0
   124  a62c 4ca1a7             	jmp pager
   125                          @none:
   126  a62f 204d0e             	jsr pstr
   127  a632 4e6f2068656c7020...	!tx "No help for ",0
   128  a63f 18a5386980018520...	+LEAD D_WORD, a0
   129  a64e 207c0e             	jsr puts
   130  a651 204d0e             	jsr pstr
   131  a654 2e2048454c50204b...	!tx ". HELP KEYWORDS lists what there is, HELP the manual.",13,0
   132  a68b 60                 	rts
   133                          @list:
   134                          	; HELP KEYWORDS: every name in the help table, in columns
   135  a68c 204d0e             	jsr pstr
   136  a68f 48454c5020697320...	!tx "HELP is there for these (HELP name):",13,0
   137  a6b5 2031a7             	jsr hp_row			; (a row, for the pager)
   138  a6b8 1001               	bpl +
   139  a6ba 60                 	rts
   140  a6bb 2042a9             +	jsr sx_htab			; A2 = the help table (in the sprite worker)
   141  a6be 6410               	stz d4				; column
   142  a6c0 a24200             	ldx #66				; the last column a name can start in
   143  a6c3 204fa7             	jsr hp_vm9
   144  a6c6 f003               	beq +
   145  a6c8 a21a00             	ldx #26
   146  a6cb 861c               +	stx d7
   147                          @ll:
   148  a6cd 203ba7             	jsr hp_a2b
   149  a6d0 f053               	beq @le
   150                          @ln:
   151  a6d2 203ba7             	jsr hp_a2b
   152  a6d5 f043               	beq @lt
   153  a6d7 a5288520a52a8522   	+MOV32 a2, a0
   154  a6df a51c               	lda d7				; a new row?
   155  a6e1 c510               	cmp d4
   156  a6e3 b00b               	bcs @lp
   157  a6e5 20300e             	jsr crlf
   158  a6e8 2031a7             	jsr hp_row			; a pause when the screen is full
   159  a6eb 1001               	bpl +
   160  a6ed 60                 	rts				; (the reader stopped it)
   161  a6ee 6410               +	stz d4
   162                          @lp:
   163  a6f0 207c0e             	jsr puts
   164                          @lsk:
   165  a6f3 e610               	inc d4
   166  a6f5 203ba7             	jsr hp_a2b
   167  a6f8 08                 	php
   168  a6f9 e628d002e62a       	+INC32 a2
   169  a6ff 28                 	plp
   170  a700 d0f1               	bne @lsk
   171                          @lpad:
   172  a702 a510               	lda d4				; to the next 13 column stop
   173                          @lm:
   174  a704 c90d00             	cmp #13
   175  a707 9005               	bcc @lr
   176  a709 e90d00             	sbc #13
   177  a70c 80f6               	bra @lm
   178                          @lr:
   179  a70e c90000             	cmp #0
   180  a711 f0bf               	beq @ln
   181  a713 20350e             	jsr space
   182  a716 e610               	inc d4
   183  a718 80e8               	bra @lpad
   184                          @lt:
   185  a71a e628d002e62a       	+INC32 a2			; skip the text
   186  a720 2041a7             	jsr hp_skip
   187  a723 80a8               	bra @ll
   188                          @le:
   189  a725 4c300e             	jmp crlf
   190                          
   191                          hp_kws:
   192  a728 4b4559574f524453...	!tx "KEYWORDS",0
   193                          
   194                          ; one more row printed (pgrows): N set if the reader wants to stop
   195                          hp_row:
   196  a731 a90100             	lda #1
   197  a734 8500               	sta d0
   198  a736 6402               	stz d0+2
   199  a738 4c8da8             	jmp pgrows
   200                          
   201                          ; A = the byte at A2 (Z set if it's 0)
   202                          hp_a2b:
   203  a73b a728               	lda [a2]
   204  a73d 29ff00             	and #$00ff
   205  a740 60                 	rts
   206                          
   207                          ; move A2 past the zero that ends the string at A2
   208                          hp_skip:
   209  a741 a728               	lda [a2]
   210  a743 e628d002e62a       	+INC32 a2
   211  a749 29ff00             	and #$00ff
   212  a74c d0f3               	bne hp_skip
   213  a74e 60                 	rts
   214                          
   215                          ; Z set if IO_VIDMODE is 9 (80 columns)
   216                          hp_vm9:
   217  a74f e220               	+A8
   218  a751 af20fc1b           	lda IO_VIDMODE
   219  a755 c909               	cmp #9
   220  a757 c220               	+A16
   221  a759 60                 	rts
   222                          
   223                          ; are the zero terminated strings at A0 and A1 the same? Z set if so. keeps A2
   224                          ; (A0 and A1 are kept too)
   225                          strsame:
   226  a75a a00000             	ldy #0
   227  a75d e220               	+A8
   228                          @l:
   229  a75f b720               	lda [a0],y
   230  a761 d724               	cmp [a1],y
   231  a763 d005               	bne @r
   232  a765 c8                 	iny
   233  a766 c900               	cmp #0
   234  a768 d0f5               	bne @l
   235                          @r:
   236  a76a c220               	+A16
   237  a76c 60                 	rts
   238                          
   239                          ; the name of token D0 -> A0
   240                          kwname:
   241  a76d a500               	lda d0
   242  a76f 297f00             	and #$7f
   243  a772 aa                 	tax
   244  a773 a00016             	ldy #kwtab
   245  a776 800a               	bra hp_kwn
   246                          ; the name of two byte token D0 (the TX_ number) -> A0
   247                          kwname2:
   248  a778 a500               	lda d0
   249  a77a 29ff00             	and #$ff
   250  a77d 3a                 	dec
   251  a77e aa                 	tax
   252  a77f a0d913             	ldy #kwtab2
   253                          ; A0 = the address of string X (from 0) of the table at Y (in the code bank)
   254                          hp_kwn:
   255  a782 ca                 	dex
   256  a783 300b               	bmi @d
   257                          @s:
   258  a785 b90000             	lda+2 0,y
   259  a788 c8                 	iny
   260  a789 29ff00             	and #$00ff
   261  a78c d0f7               	bne @s
   262  a78e 80f2               	bra hp_kwn
   263                          @d:
   264  a790 8420               	sty a0
   265  a792 a91d00             	lda #CB >> 16
   266  a795 8522               	sta a0+2
   267  a797 60                 	rts
   268                          
   269                          ; the pager: start counting rows (D_PGROW) for a new piece of text
   270                          pgstart:
   271  a798 a90000             	lda #0
   272  a79b a064079738         	+STD D_PGROW
   273  a7a0 60                 	rts
   274                          
   275                          ; print the text at A0 (lines end with 10, the text with 0), word wrapped to the screen
   276                          ; width (a long line's next lines keep its indent), stopping every screenful for a key:
   277                          ; space goes on, anything else stops
   278                          pager:
   279  a7a1 a5208528a522852a   	+MOV32 a0, a2
   280  a7a9 a24f00             	ldx #79				; the width we fill (one less than the screen's)
   281  a7ac 204fa7             	jsr hp_vm9
   282  a7af f003               	beq +
   283  a7b1 a22700             	ldx #39
   284  a7b4 8614               +	stx d5
   285                          @line:
   286  a7b6 203ba7             	jsr hp_a2b
   287  a7b9 d001               	bne +
   288  a7bb 60                 	rts
   289                          +
   290                          	; the indent
   291  a7bc 6410               	stz d4
   292                          @in:
   293  a7be 203ba7             	jsr hp_a2b
   294  a7c1 c92000             	cmp #' '
   295  a7c4 d00a               	bne @ie
   296  a7c6 e628d002e62a       	+INC32 a2
   297  a7cc e610               	inc d4
   298  a7ce 80ee               	bra @in
   299                          @ie:
   300  a7d0 a514               	lda d5
   301  a7d2 4a                 	lsr
   302  a7d3 c510               	cmp d4				; at most half the width
   303  a7d5 b002               	bcs @is
   304  a7d7 8510               	sta d4
   305                          @is:
   306  a7d9 a510               	lda d4
   307  a7db 850c               	sta d3				; column
   308  a7dd 2073a8             	jsr @indent
   309                          @w:
   310                          	; spaces before the next word
   311  a7e0 6404               	stz d1
   312                          @sp:
   313  a7e2 203ba7             	jsr hp_a2b
   314  a7e5 c92000             	cmp #' '
   315  a7e8 d00a               	bne @wl
   316  a7ea e628d002e62a       	+INC32 a2
   317  a7f0 e604               	inc d1
   318  a7f2 80ee               	bra @sp
   319                          @wl:
   320                          	; the word's length
   321  a7f4 a00000             	ldy #0
   322                          @wlc:
   323  a7f7 b728               	lda [a2],y
   324  a7f9 29ff00             	and #$00ff
   325  a7fc f00d               	beq @wle
   326  a7fe c90a00             	cmp #10
   327  a801 f008               	beq @wle
   328  a803 c92000             	cmp #' '
   329  a806 f003               	beq @wle
   330  a808 c8                 	iny
   331  a809 80ec               	bra @wlc
   332                          @wle:
   333  a80b 8408               	sty d2
   334  a80d 98                 	tya
   335  a80e f04c               	beq @eol			; the end of the line
   336  a810 18                 	clc
   337  a811 650c               	adc d3
   338  a813 6504               	adc d1
   339  a815 c514               	cmp d5
   340  a817 f016               	beq @fit
   341  a819 9014               	bcc @fit
   342  a81b a50c               	lda d3				; doesn't fit: on the next line (unless it's the first word)
   343  a81d c510               	cmp d4
   344  a81f f00e               	beq @fit
   345  a821 2083a8             	jsr @nl
   346  a824 304c               	bmi @stop
   347  a826 a510               	lda d4
   348  a828 850c               	sta d3
   349  a82a 2073a8             	jsr @indent
   350  a82d 6404               	stz d1
   351                          @fit:
   352  a82f a50c               	lda d3
   353  a831 18                 	clc
   354  a832 6504               	adc d1
   355  a834 850c               	sta d3
   356                          @fs:
   357  a836 a504               	lda d1
   358  a838 f007               	beq @fw
   359  a83a c604               	dec d1
   360  a83c 20350e             	jsr space
   361  a83f 80f5               	bra @fs
   362                          @fw:
   363  a841 a50c               	lda d3
   364  a843 18                 	clc
   365  a844 6508               	adc d2
   366  a846 850c               	sta d3
   367                          @fc:
   368  a848 203ba7             	jsr hp_a2b
   369  a84b 8500               	sta d0
   370  a84d e628d002e62a       	+INC32 a2
   371  a853 20930d             	jsr putc
   372  a856 c608               	dec d2
   373  a858 d0ee               	bne @fc
   374  a85a 8084               	bra @w
   375                          @eol:
   376  a85c 203ba7             	jsr hp_a2b
   377  a85f c90a00             	cmp #10
   378  a862 d006               	bne @el
   379  a864 e628d002e62a       	+INC32 a2
   380                          @el:
   381  a86a 2083a8             	jsr @nl
   382  a86d 3003               	bmi @stop
   383  a86f 8244ff             	brl @line
   384                          @stop:
   385  a872 60                 	rts
   386                          ; the indent: D4 spaces
   387                          @indent:
   388  a873 a510               	lda d4
   389  a875 8500               	sta d0
   390                          @ii:
   391  a877 a500               	lda d0
   392  a879 f007               	beq @ir
   393  a87b c600               	dec d0
   394  a87d 20350e             	jsr space
   395  a880 80f5               	bra @ii
   396                          @ir:
   397  a882 60                 	rts
   398                          ; a new line, and a pause when the screen is full. N set if the reader wants to stop
   399                          @nl:
   400  a883 20300e             	jsr crlf
   401  a886 a90100             	lda #1
   402  a889 8500               	sta d0
   403  a88b 6402               	stz d0+2
   404                          	; (falls into pgrows)
   405                          
   406                          ; D0 more rows have been printed: pause if that fills the screen. N set (D0 = -1) if
   407                          ; the reader wants to stop. keeps D1-D7/A0-A6
   408                          pgrows:
   409  a88d a06407b738         	+LDD D_PGROW
   410  a892 18                 	clc
   411  a893 6500               	adc d0
   412  a895 9738               	sta [a6],y
   413  a897 a22100             	ldx #33				; rows before a pause
   414  a89a 204fa7             	jsr hp_vm9
   415  a89d f003               	beq +
   416  a89f a21000             	ldx #16
   417  a8a2 a06407b738         +	+LDD D_PGROW			; (doesn't change X)
   418  a8a7 8600               	stx d0
   419  a8a9 c500               	cmp d0
   420  a8ab 9047               	bcc pg_ok
   421  a8ad a90000             	lda #0
   422  a8b0 9738               	sta [a6],y
   423                          ; "-- press space for more --": N set (D0 = -1) if a key other than space was pressed
   424                          pgpause:
   425  a8b2 d422d420           	+PUSH32 a0
   426  a8b6 a904a98520a91d00...	+LEAC pg_more, a0
   427  a8c0 207c0e             	jsr puts
   428  a8c3 202c0f             	jsr getkey
   429  a8c6 d400               	pei (d0)
   430  a8c8 a904a98520a91d00...	+LEAC pg_more, a0		; rub the prompt out
   431                          @rub:
   432  a8d2 a72029ff00         	+GETC a0
   433  a8d7 f00b               	beq @rd
   434  a8d9 204d0e             	jsr pstr
   435  a8dc 08200800           	!tx 8," ",8,0
   436  a8e0 e620               	inc a0
   437  a8e2 80ee               	bra @rub
   438                          @rd:
   439  a8e4 fa                 	plx
   440  a8e5 688520688522       	+POP32 a0
   441  a8eb 8a                 	txa
   442  a8ec 29ff00             	and #$00ff
   443  a8ef c92000             	cmp #' '
   444  a8f2 d008               	bne pg_no
   445                          pg_ok:
   446  a8f4 6400               	stz d0
   447  a8f6 6402               	stz d0+2
   448  a8f8 a90000             	lda #0
   449  a8fb 60                 	rts
   450                          pg_no:
   451  a8fc a9ffff             	lda #$ffff
   452  a8ff 8500               	sta d0
   453  a901 8502               	sta d0+2
   454  a903 60                 	rts
   455                          pg_more:
   456  a904 2d2d207072657373...	!tx "-- press space for more --",0

; ******** Source: b816.a
    35                          	; HELP

; ******** Source: b816sx.a
     1                          ; IML BASIC 65816: module sx, the sprites' glue in bank $1D (prefix sx_). The sprite
     2                          ; statements and functions are in bank $1E (b816spr.a, the sprite worker at $1E4000): this
     3                          ; calls its entries with JSL, and it calls BASIC's routines through the fx_ stubs below.
     4                          ; LOADSHAPES and SAVESHAPES keep their path and MLI calls here, in st_load's and st_save's
     5                          ; frames, and call the worker for the rest.
     6                          
     7                          SW		= $1e4000		; the sprite worker (b816spr.a)
     8                          SW_STMT		= SW+20
     9                          SW_FN		= SW+24
    10                          SW_CLEAR	= SW+28
    11                          SW_COLD		= SW+32
    12                          SW_BLOCK	= SW+36
    13                          SW_PMSHOW	= SW+40
    14                          SW_LOAD1	= SW+44
    15                          SW_LOAD2	= SW+48
    16                          SW_LOAD3	= SW+52
    17                          SW_SAVE		= SW+56
    18                          SW_TL1		= SW+64
    19                          SW_TL2		= SW+68
    20                          SW_TSAVE	= SW+72
    21                          
    22                          ; is the worker there ("IMLSPRWK" at +8)? Z set if so
    23                          sx_there:
    24  a91f af08401e           	lda+3 SW+8
    25  a923 c9494d             	cmp #$4d49
    26  a926 d019               	bne @r
    27  a928 af0a401e           	lda+3 SW+10
    28  a92c c94c53             	cmp #$534c
    29  a92f d010               	bne @r
    30  a931 af0c401e           	lda+3 SW+12
    31  a935 c95052             	cmp #$5250
    32  a938 d007               	bne @r
    33  a93a af0e401e           	lda+3 SW+14
    34  a93e c9574b             	cmp #$4b57
    35                          @r:
    36  a941 60                 	rts
    37                          
    38                          ; A2 = HELP's table, which is in the worker (+60); without the worker, an empty one
    39                          sx_htab:
    40  a942 201fa9             	jsr sx_there
    41  a945 d00d               	bne @e
    42  a947 af3c401e           	lda+3 SW+60
    43  a94b 8528               	sta a2
    44  a94d af3e401e           	lda+3 SW+62
    45  a951 852a               	sta a2+2
    46  a953 60                 	rts
    47                          @e:
    48  a954 a95fa9             	lda #@z
    49  a957 8528               	sta a2
    50  a959 a91d00             	lda #$1d
    51  a95c 852a               	sta a2+2
    52  a95e 60                 	rts
    53                          @z:
    54  a95f 00                 	!byte 0
    55                          
    56                          ; the worker must be there (else Illegal function call)
    57                          sx_need:
    58  a960 201fa9             	jsr sx_there
    59  a963 f006               	beq +
    60  a965 a906004c591e       	+ERROR E_FC
    61  a96b 60                 +	rts
    62                          
    63                          ; a sprite statement: A = d0 = its TX number
    64                          sx_stmt:
    65  a96c 2060a9             	jsr sx_need
    66  a96f a500               	lda d0
    67  a971 29ff00             	and #$00ff
    68  a974 c92c00             	cmp #TX_LOADSHAPES
    69  a977 f06f               	beq sx_load
    70  a979 c92d00             	cmp #TX_SAVESHAPES
    71  a97c d003               	bne +
    72  a97e 4c8caa             	jmp sx_save
    73  a981 c93900             +	cmp #TX_LOADTILES
    74  a984 f005               	beq +
    75  a986 c93e00             	cmp #TX_LOADMAP
    76  a989 d003               	bne ++
    77  a98b 4cacaa             +	jmp sx_tload
    78  a98e c93f00             ++	cmp #TX_SAVEMAP
    79  a991 d003               	bne +
    80  a993 4c5fab             	jmp sx_tsave
    81  a996 2214401e           +	jsl SW_STMT
    82  a99a 60                 	rts
    83                          
    84                          ; a sprite function: A = its TX number
    85                          sx_fn:
    86  a99b 48                 	pha
    87  a99c 2060a9             	jsr sx_need
    88  a99f 68                 	pla
    89  a9a0 2218401e           	jsl SW_FN
    90  a9a4 60                 	rts
    91                          
    92                          ; RUN, NEW, CLEAR: the sprites hidden and off. Keeps the pseudo registers
    93                          sx_clear:
    94  a9a5 201fa9             	jsr sx_there
    95  a9a8 d005               	bne +
    96  a9aa 221c401e           	jsl SW_CLEAR
    97  a9ae 60                 	rts
    98  a9af e220               +	+A8
    99  a9b1 a900               	lda #0
   100  a9b3 8f7efc1b           	sta IO_SPRON
   101  a9b7 8f84fc1b           	sta IO_LAYER
   102  a9bb 8f85fc1b           	sta IO_LAYER+1
   103  a9bf 8f86fc1b           	sta IO_LAYER+2
   104  a9c3 8f87fc1b           	sta IO_LAYER+3
   105  a9c7 c220               	+A16
   106  a9c9 60                 	rts
   107                          
   108                          ; a cold start: the sprite area empty
   109                          sx_cold:
   110  a9ca 201fa9             	jsr sx_there
   111  a9cd d0d6               	bne sx_clear
   112  a9cf 2220401e           	jsl SW_COLD
   113  a9d3 60                 	rts
   114                          
   115                          ; HIMEM, LOMEM: may the block be D0..D1? (?Protected memory if not). Keeps the pseudo
   116                          ; registers
   117                          sx_block:
   118  a9d4 201fa9             	jsr sx_there
   119  a9d7 d004               	bne +
   120  a9d9 2224401e           	jsl SW_BLOCK
   121  a9dd 60                 +	rts
   122                          
   123                          ; after ?Protected memory: what was in the way
   124                          sx_pmshow:
   125  a9de 201fa9             	jsr sx_there
   126  a9e1 d004               	bne +
   127  a9e3 2228401e           	jsl SW_PMSHOW
   128  a9e7 60                 +	rts
   129                          
   130                          ; LOADSHAPES path$ [, address [, first]] (as st_load: 66 bytes for the path)
   131                          sx_load:
   132  a9e8 3b                 	tsc
   133  a9e9 38                 	sec
   134  a9ea e94200             	sbc #66
   135  a9ed 1b                 	tcs
   136  a9ee 205996             	jsr fi_sa1
   137  a9f1 208c92             	jsr getpath
   138  a9f4 222c401e           	jsl SW_LOAD1			; the rest of the arguments
   139  a9f8 a90a00             	lda #$0a			; GET_FILE_INFO: is it a BIN file?
   140  a9fb 8f000f00           	sta+3 FT
   141  a9ff 205996             	jsr fi_sa1
   142  aa02 a20100             	ldx #1
   143  aa05 202191             	jsr put24
   144  aa08 a9c400             	lda #$c4
   145  aa0b 20e590             	jsr mli
   146  aa0e f003               	beq +
   147  aa10 4c2e91             	jmp ferr
   148  aa13 af050f00           +	lda+3 FT+5
   149  aa17 29ff00             	and #$00ff
   150  aa1a c90600             	cmp #$06
   151  aa1d f006               	beq +
   152  aa1f a922004c591e       	+ERROR E_BM
   153  aa25 205996             +	jsr fi_sa1
   154  aa28 20e2a3             	jsr lsopen
   155  aa2b f003               	beq +
   156  aa2d 4c2e91             	jmp ferr
   157  aa30 a514               +	lda d5
   158  aa32 a0f907e2209738c2...	+STDB D_LSREF			; (an error now closes it)
   159  aa3b a90200             	lda #2				; GET_EOF: its length -> D4
   160  aa3e 8f000f00           	sta+3 FT
   161  aa42 a514               	lda d5
   162  aa44 e220               	+A8
   163  aa46 8f010f00           	sta+3 FT+1
   164  aa4a c220               	+A16
   165  aa4c a9d100             	lda #$d1
   166  aa4f 20e590             	jsr mli
   167  aa52 f003               	beq +
   168  aa54 4c2e91             	jmp ferr
   169  aa57 af020f00           +	lda+3 FT+2
   170  aa5b 8510               	sta d4
   171  aa5d af040f00           	lda+3 FT+4
   172  aa61 29ff00             	and #$00ff
   173  aa64 8512               	sta d4+2
   174  aa66 2230401e           	jsl SW_LOAD2			; -> A2 = where it goes
   175  aa6a a90000             	lda #0
   176  aa6d a0f907e2209738c2...	+STDB D_LSREF			; (lsxfer closes it)
   177  aa76 a9ca00             	lda #$ca			; READ
   178  aa79 2016a4             	jsr lsxfer
   179  aa7c f003               	beq +
   180  aa7e 4c2e91             	jmp ferr
   181  aa81 2234401e           +	jsl SW_LOAD3			; check it, make the shapes
   182  aa85 3b                 	tsc
   183  aa86 18                 	clc
   184  aa87 694200             	adc #66
   185  aa8a 1b                 	tcs
   186  aa8b 60                 	rts
   187                          
   188                          ; SAVESHAPES path$ [, first [, count]] (as st_save: 132 bytes, SAVETEMP's path, the path)
   189                          sx_save:
   190  aa8c 3b                 	tsc
   191  aa8d 38                 	sec
   192  aa8e e98400             	sbc #132
   193  aa91 1b                 	tcs
   194  aa92 205996             	jsr fi_sa1
   195  aa95 20769d             	jsr sv_a1p
   196  aa98 208c92             	jsr getpath
   197  aa9b 2238401e           	jsl SW_SAVE			; the table at D_STRTOP, D4 long
   198  aa9f a90600851ca90000...	+LDI32 $06,d7			; BIN
   199  aaa9 4c099c             	jmp savecommon
   200                          
   201                          ; LOADTILES path$ [, first] / LOADMAP path$ [, address]: A = the TX number (as st_load:
   202                          ; 66 bytes for the path). The file is read to the free memory, and the worker takes it
   203                          ; from there
   204                          sx_tload:
   205  aaac 48                 	pha
   206  aaad 3b                 	tsc
   207  aaae 38                 	sec
   208  aaaf e94200             	sbc #66
   209  aab2 1b                 	tcs
   210  aab3 205996             	jsr fi_sa1
   211  aab6 208c92             	jsr getpath
   212  aab9 a343               	lda 67,s
   213  aabb 2240401e           	jsl SW_TL1			; the rest of the arguments
   214  aabf a90a00             	lda #$0a			; GET_FILE_INFO: is it a BIN file?
   215  aac2 8f000f00           	sta+3 FT
   216  aac6 205996             	jsr fi_sa1
   217  aac9 a20100             	ldx #1
   218  aacc 202191             	jsr put24
   219  aacf a9c400             	lda #$c4
   220  aad2 20e590             	jsr mli
   221  aad5 f003               	beq +
   222  aad7 4c2e91             	jmp ferr
   223  aada af050f00           +	lda+3 FT+5
   224  aade 29ff00             	and #$00ff
   225  aae1 c90600             	cmp #$06
   226  aae4 f006               	beq +
   227  aae6 a922004c591e       	+ERROR E_BM
   228  aaec 205996             +	jsr fi_sa1
   229  aaef 20e2a3             	jsr lsopen
   230  aaf2 f003               	beq +
   231  aaf4 4c2e91             	jmp ferr
   232  aaf7 a514               +	lda d5
   233  aaf9 a0f907e2209738c2...	+STDB D_LSREF			; (an error now closes it)
   234  ab02 a90200             	lda #2				; GET_EOF: its length -> D4
   235  ab05 8f000f00           	sta+3 FT
   236  ab09 a514               	lda d5
   237  ab0b e220               	+A8
   238  ab0d 8f010f00           	sta+3 FT+1
   239  ab11 c220               	+A16
   240  ab13 a9d100             	lda #$d1
   241  ab16 20e590             	jsr mli
   242  ab19 f003               	beq +
   243  ab1b 4c2e91             	jmp ferr
   244  ab1e af020f00           +	lda+3 FT+2
   245  ab22 8510               	sta d4
   246  ab24 af040f00           	lda+3 FT+4
   247  ab28 29ff00             	and #$00ff
   248  ab2b 8512               	sta d4+2
   249  ab2d 20a8a3             	jsr lsroom
   250  ab30 a01c00b7388528c8...	+LDD32 D_STRTOP,a2
   251  ab3d a90000             	lda #0
   252  ab40 a0f907e2209738c2...	+STDB D_LSREF			; (lsxfer closes it)
   253  ab49 a9ca00             	lda #$ca			; READ
   254  ab4c 2016a4             	jsr lsxfer
   255  ab4f f003               	beq +
   256  ab51 4c2e91             	jmp ferr
   257  ab54 2244401e           +	jsl SW_TL2			; the tiles / the map from it
   258  ab58 3b                 	tsc
   259  ab59 18                 	clc
   260  ab5a 694400             	adc #68
   261  ab5d 1b                 	tcs
   262  ab5e 60                 	rts
   263                          
   264                          ; SAVEMAP path$ (as st_save: 132 bytes, SAVETEMP's path, the path)
   265                          sx_tsave:
   266  ab5f 3b                 	tsc
   267  ab60 38                 	sec
   268  ab61 e98400             	sbc #132
   269  ab64 1b                 	tcs
   270  ab65 205996             	jsr fi_sa1
   271  ab68 20769d             	jsr sv_a1p
   272  ab6b 208c92             	jsr getpath
   273  ab6e 2248401e           	jsl SW_TSAVE			; the map file at D_STRTOP, D4 long
   274  ab72 a90600851ca90000...	+LDI32 $06,d7			; BIN
   275  ab7c 4c099c             	jmp savecommon
   276                          
   277                          ; the worker's calls into this bank
   278                          fx_error = error
   279                          fx_break = do_break
   280                          fx_gargs:
   281  ab7f 202944             	jsr gargs
   282  ab82 6b                 	rtl
   283                          fx_gsetup:
   284  ab83 202c45             	jsr gsetup
   285  ab86 6b                 	rtl
   286                          fx_peek:
   287  ab87 20ea0f             	jsr peek
   288  ab8a 6b                 	rtl
   289                          fx_evalint:
   290  ab8b 206982             	jsr evalint
   291  ab8e 6b                 	rtl
   292                          fx_evaladdr:
   293  ab8f 207e82             	jsr evaladdr
   294  ab92 6b                 	rtl
   295                          fx_evalstr:
   296  ab93 205882             	jsr evalstr
   297  ab96 6b                 	rtl
   298                          fx_expect:
   299  ab97 20fb0f             	jsr expect
   300  ab9a 6b                 	rtl
   301                          fx_setint:
   302  ab9b 200083             	jsr setint
   303  ab9e 6b                 	rtl
   304                          fx_stmtend:
   305  ab9f 20dd92             	jsr stmtend
   306  aba2 6b                 	rtl
   307                          fx_puts:
   308  aba3 207c0e             	jsr puts
   309  aba6 6b                 	rtl
   310                          fx_putc:
   311  aba7 20930d             	jsr putc
   312  abaa 6b                 	rtl
   313                          fx_lsroom:
   314  abab 20a8a3             	jsr lsroom
   315  abae 6b                 	rtl

; ******** Source: b816.a
    36                          	; the sprites' glue (the sprites are in bank $1E: b816spr.a)
    37                          
    38                          codeend
    39                          !if codeend > $10000 {
    40                          	!error "the code doesn't fit in bank $1D"
    41                          }
